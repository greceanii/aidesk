import CoreServices
import Foundation
import Synchronization

/// One FSEvents stream for the folders the window needs (06.8): the active
/// workspace and the folders of open documents, never every project.
///
/// The system coalesces events for `latency` seconds, but a burst of file
/// events still comes in many callbacks; the watcher gathers them for
/// `coalescing` seconds more and reports them together, once, on the main
/// actor: the changed paths (canonical, as the system gives them), which of
/// them were created, removed or renamed, and whether events were dropped. A burst of more than `pathLimit` paths
/// becomes one "check everything shown". A change of the watched folders
/// replaces the stream; the old one lives on for a moment, because stopping a
/// stream drops the events it still holds (`retire`).
final class FileWatcher: Sendable {
    struct Report: Sendable {
        let paths: [String]
        /// The paths among them that were created, removed or renamed; a
        /// change of content alone keeps a file's name (`FileChangeBatch`).
        let namesChanged: Set<String>
        /// The system dropped events or a watched folder changed as a whole:
        /// everything shown must be checked.
        let mustRescan: Bool
    }

    /// Counted for the side panel and the measurements.
    struct Counters: Sendable {
        var events = 0
        var reports = 0
    }

    private let latency: CFTimeInterval
    private let coalescing: Duration
    static let pathLimit = 10_000
    /// How long a replaced stream outlives its `latency`, for a busy Mac.
    private static let replacedStreamMargin: TimeInterval = 1
    private let queue = DispatchQueue(label: "dev.aidesk.AIDesk.file-watcher")
    private let state = Mutex<State>(State())
    private let onReport: @MainActor @Sendable (Report) -> Void

    /// What the stream's callback reaches: the stream retains it and it holds
    /// the watcher weakly, so a callback already running on `queue` when the
    /// watcher goes away finds nothing instead of freed memory (phase 09).
    private final class Target: Sendable {
        weak let watcher: FileWatcher?
        init(_ watcher: FileWatcher) { self.watcher = watcher }
    }

    private struct State: @unchecked Sendable {
        // FSEventStreamRef is a C pointer used only on `queue` or under the lock.
        var stream: FSEventStreamRef?
        var paths: [String] = []
        var counters = Counters()
        /// What the next report gathers, and whether its delivery is scheduled.
        var pending: [String] = []
        var pendingNames: Set<String> = []
        var pendingRescan = false
        var isScheduled = false
    }

    init(
        latency: CFTimeInterval = 0.3, coalescing: Duration = .milliseconds(250),
        onReport: @escaping @MainActor @Sendable (Report) -> Void
    ) {
        self.latency = latency
        self.coalescing = coalescing
        self.onReport = onReport
    }

    deinit {
        stop()
    }

    var watchedPaths: [String] { state.withLock { $0.paths } }
    var counters: Counters { state.withLock { $0.counters } }

    /// Watches exactly these folders; an empty list stops watching.
    func watch(_ paths: [String]) {
        let wanted = Array(Set(paths)).sorted()
        guard wanted != watchedPaths else { return }
        guard !wanted.isEmpty else {
            stop()
            return
        }
        let replaced = takeStream()
        let target = Target(self)
        var context = FSEventStreamContext(
            version: 0, info: Unmanaged.passUnretained(target).toOpaque(), retain: Self.retainTarget,
            release: Self.releaseTarget, copyDescription: nil)
        let flags = UInt32(
            kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagNoDefer
                | kFSEventStreamCreateFlagWatchRoot)
        let created = withExtendedLifetime(target) {
            FSEventStreamCreate(
                kCFAllocatorDefault, Self.callback, &context, wanted as CFArray,
                FSEventStreamEventId(kFSEventStreamEventIdSinceNow), latency, flags)
        }
        // The old stream ends only after the new one runs: a write in between
        // is seen by at least one of them, and a path reported twice is harmless.
        defer { if let replaced { retire(replaced, after: latency + Self.replacedStreamMargin) } }
        guard let stream = created else { return }
        FSEventStreamSetDispatchQueue(stream, queue)
        FSEventStreamStart(stream)
        state.withLock {
            $0.stream = stream
            $0.paths = wanted
        }
    }

    /// Stops watching. The stream is torn down on its own queue, after the
    /// callback it may be running: a callback holds the watcher, so the
    /// watcher's last release, and with it this stop, can come from inside
    /// one, and the stream must not be released while it delivers (phase 09).
    /// Events still delivered meanwhile find the watcher gone, or are
    /// reported like any other change.
    func stop() {
        if let stream = takeStream() { retire(stream, after: 0) }
    }

    private func takeStream() -> FSEventStreamRef? {
        state.withLock { state in
            defer {
                state.stream = nil
                state.paths = []
            }
            return state.stream
        }
    }

    /// Ends a stream on its own queue after `delay`. Until then it reports as
    /// usual; its target holds the watcher weakly, so it may outlive the watcher.
    private func retire(_ stream: FSEventStreamRef, after delay: TimeInterval) {
        let retired = RetiredStream(stream: stream)
        queue.asyncAfter(deadline: .now() + delay) {
            FSEventStreamStop(retired.stream)
            FSEventStreamInvalidate(retired.stream)
            FSEventStreamRelease(retired.stream)
        }
    }

    /// A stream handed to its queue for the teardown; used only there.
    private struct RetiredStream: @unchecked Sendable {
        let stream: FSEventStreamRef
    }

    private static let retainTarget: CFAllocatorRetainCallBack = { info in
        if let info { _ = Unmanaged<Target>.fromOpaque(info).retain() }
        return info
    }

    private static let releaseTarget: CFAllocatorReleaseCallBack = { info in
        if let info { Unmanaged<Target>.fromOpaque(info).release() }
    }

    private static let callback: FSEventStreamCallback = { _, info, count, paths, flags, _ in
        guard let info, let watcher = Unmanaged<Target>.fromOpaque(info).takeUnretainedValue().watcher else { return }
        let list = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as? [String] ?? []
        let rescan = UInt32(kFSEventStreamEventFlagMustScanSubDirs | kFSEventStreamEventFlagRootChanged)
        let named = UInt32(
            kFSEventStreamEventFlagItemCreated | kFSEventStreamEventFlagItemRemoved | kFSEventStreamEventFlagItemRenamed
        )
        let contentOnly = UInt32(
            kFSEventStreamEventFlagItemModified | kFSEventStreamEventFlagItemInodeMetaMod
                | kFSEventStreamEventFlagItemXattrMod | kFSEventStreamEventFlagItemChangeOwner
                | kFSEventStreamEventFlagItemFinderInfoMod)
        var mustRescan = false
        var namesChanged: Set<String> = []
        for index in 0..<min(count, list.count) {
            if flags[index] & rescan != 0 { mustRescan = true }
            // A name created, removed or renamed, or an event that does not
            // say what changed.
            if flags[index] & named != 0 || flags[index] & contentOnly == 0 { namesChanged.insert(list[index]) }
        }
        watcher.deliver(Report(paths: list, namesChanged: namesChanged, mustRescan: mustRescan))
    }

    /// Gathers a callback's events; the first one of a burst schedules the report.
    private func deliver(_ report: Report) {
        let schedule = state.withLock { state -> Bool in
            state.counters.events += report.paths.count
            state.pendingRescan = state.pendingRescan || report.mustRescan
            if !state.pendingRescan {
                state.pending += report.paths
                state.pendingNames.formUnion(report.namesChanged)
                if state.pending.count > Self.pathLimit {
                    state.pending = []
                    state.pendingNames = []
                    state.pendingRescan = true
                }
            }
            defer { state.isScheduled = true }
            return !state.isScheduled
        }
        guard schedule else { return }
        queue.asyncAfter(deadline: .now() + coalescing.timeInterval) { [weak self] in self?.flush() }
    }

    private func flush() {
        let report = state.withLock { state -> Report in
            defer {
                state.pending = []
                state.pendingNames = []
                state.pendingRescan = false
                state.isScheduled = false
                state.counters.reports += 1
            }
            return Report(
                paths: state.pendingRescan ? [] : state.pending,
                namesChanged: state.pendingRescan ? [] : state.pendingNames,
                mustRescan: state.pendingRescan)
        }
        let onReport = onReport
        Task { @MainActor in onReport(report) }
    }
}

extension Duration {
    /// Seconds, for Dispatch.
    var timeInterval: TimeInterval {
        let (seconds, attoseconds) = components
        return Double(seconds) + Double(attoseconds) / 1e18
    }
}
