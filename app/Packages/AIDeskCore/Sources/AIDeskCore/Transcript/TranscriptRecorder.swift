import Darwin
import Foundation
import Synchronization

/// Writes the output of one run into its segment files (phase 05,
/// `TranscriptFormat`).
///
/// `record` is called on the terminal engine's IO thread with each batch of
/// output, right before the engine parses it. It encodes the batch into a
/// buffer and writes the buffer when it is large (`TranscriptPolicy.flushBytes`)
/// or a moment later (`flushInterval`), so a crash loses at most that moment;
/// there is no fsync per write. Writing on the IO thread keeps the PTY's own
/// backpressure: a slow disk slows the program, it never fills memory.
///
/// The segment file is open only while a buffer is written: a run holds no
/// descriptor between writes, so 30 live runs do not take 30 more of the
/// app's 256 (the hook socket needs them).
///
/// Only what the PTY sends to the terminal is recorded (output, and the
/// echo the screen shows), never the input the app writes to the PTY. Files are created for
/// the user only (directories 0700, files 0600). A failed write stops the
/// recording, never the run: the loss is counted and reported (`Event`).
///
/// The events arrive in the order they happened: a report of an older state
/// never follows a newer one, so the receiver applies each as it comes.
public final class TranscriptRecorder: Sendable {
    public enum Event: Hashable, Sendable {
        /// A new segment file was created.
        case segmentOpened(TranscriptSegment)
        /// A segment is complete; its compressed copy follows.
        case segmentClosed(TranscriptSegment)
        /// The compressed copy replaced the raw file.
        case segmentCompressed(TranscriptSegment)
        /// The recording's state or counts changed in a way the user must see:
        /// the limit was reached, writing failed, the run ended.
        case recordingChanged(RunRecording)
        /// Output was written: the recorded bytes grew. At most once per
        /// flush interval while the run records, never after `finish`.
        case recordingWritten(RunRecording)
        /// The recording is finished and every file of it is written and
        /// compressed: no event follows.
        case finished
    }

    public let run: RunIdentity
    public let directory: URL
    private let policy: TranscriptPolicy
    private let time: any TimeSource
    private let onEvent: @Sendable (Event) -> Void
    private let state: Mutex<State>

    private struct State {
        var recording: RunRecording
        var segment: TranscriptSegment?
        /// Encoded records not written yet.
        var buffer: [UInt8] = []
        /// Output bytes inside `buffer`: lost if the write fails.
        var bufferedOutput: Int64 = 0
        var flushScheduled = false
        /// Output bytes recorded so far: the next byte's offset.
        var offset: Int64 = 0
        var nextIndex = 1
        var size: TerminalSize?
        var lastOutputAt: Date?
        var isFinished = false
        /// The recorded bytes the last `recordingWritten` reported.
        var reportedBytes: Int64 = 0
    }

    /// - Parameters:
    ///   - directory: the run's directory, `AppPaths.transcriptDirectory(for:)`;
    ///     created when the first output arrives.
    ///   - onEvent: called in the order the events happen, on the IO thread,
    ///     the caller's thread or a utility queue, and mostly under the
    ///     recorder's lock (that keeps the order): it must return at once and
    ///     never call the recorder.
    public init(
        run: RunIdentity, directory: URL, policy: TranscriptPolicy = .standard, time: any TimeSource,
        onEvent: @escaping @Sendable (Event) -> Void = { _ in }
    ) {
        self.run = run
        self.directory = directory
        self.policy = policy
        self.time = time
        self.onEvent = onEvent
        state = Mutex(State(recording: RunRecording(state: .recording, changedAt: time.now().wall)))
    }

    public var recording: RunRecording { state.withLock { $0.recording } }
    public var lastOutputAt: Date? { state.withLock { $0.lastOutputAt } }

    // MARK: Recording

    /// One batch of the program's output, on the engine's IO thread.
    public func record(_ bytes: ArraySlice<UInt8>) {
        guard !bytes.isEmpty else { return }
        let now = time.now().wall
        state.withLock { state in
            var events: [Event] = []
            defer { deliver(events) }
            state.lastOutputAt = now
            let count = Int64(bytes.count)
            guard state.recording.state == .recording, !state.isFinished else {
                if !state.isFinished { state.recording.lostBytes += count }
                return
            }
            if state.offset + count > policy.runLimitBytes {
                let limit = ByteCountFormatter.string(fromByteCount: policy.runLimitBytes, countStyle: .file)
                stop(
                    &state, as: .stoppedAtLimit, lost: count, at: now,
                    reason: "the run printed more than the recording limit of \(limit)", events: &events)
                return
            }
            guard openSegmentIfNeeded(&state, at: now, events: &events) else {
                state.recording.lostBytes += count
                return
            }
            TranscriptFormat.appendOutput(bytes, at: now, to: &state.buffer)
            state.bufferedOutput += count
            state.offset += count
            if state.buffer.count >= policy.flushBytes {
                flush(&state, at: now, events: &events)
            } else {
                scheduleFlush(&state)
            }
            if let segment = state.segment, segment.outputBytes + state.bufferedOutput >= policy.segmentBytes {
                closeSegment(&state, at: now, events: &events)
            }
        }
    }

    /// The terminal's grid changed: replay needs it to lay the output out
    /// the same way. Each segment also starts with the current size.
    public func recordSize(_ size: TerminalSize) {
        let now = time.now().wall
        state.withLock { state in
            guard state.size != size else { return }
            state.size = size
            guard state.segment != nil, state.recording.state == .recording, !state.isFinished else { return }
            TranscriptFormat.append(.size(size, at: now), to: &state.buffer)
            scheduleFlush(&state)
        }
    }

    /// The run ended: writes what waits, closes the segment and returns the
    /// final recording. Later output is ignored.
    @discardableResult
    public func finish() -> RunRecording {
        let now = time.now().wall
        return state.withLock { state -> RunRecording in
            guard !state.isFinished else { return state.recording }
            var events: [Event] = []
            defer { deliver(events) }
            if state.segment != nil {
                flush(&state, at: now, events: &events)
                closeSegment(&state, at: now, events: &events)
            }
            if state.recording.state == .recording {
                state.recording.state = .complete
                state.recording.changedAt = now
            }
            state.isFinished = true
            events.append(.recordingChanged(state.recording))
            // One serial queue: this runs after the compression of the last
            // segment, queued above.
            let onEvent = onEvent
            Self.queue.async { onEvent(.finished) }
            return state.recording
        }
    }

    /// Writes what waits now (tests, Quit). Not needed for correctness:
    /// pending output is written within the flush interval.
    public func flushNow() {
        let now = time.now().wall
        state.withLock { state in
            var events: [Event] = []
            defer { deliver(events) }
            flush(&state, at: now, events: &events)
        }
    }

    // MARK: Files

    private func openSegmentIfNeeded(_ state: inout State, at now: Date, events: inout [Event]) -> Bool {
        if state.segment != nil { return true }
        let segment = TranscriptSegment(
            run: run, index: state.nextIndex, firstOffset: state.offset, storedBytes: 0, startedAt: now)
        let path = directory.appending(path: segment.fileName).path
        do {
            try Self.makeDirectory(directory)
        } catch {
            stop(&state, as: .failed, lost: 0, at: now, reason: Self.reason(error), events: &events)
            return false
        }
        // Created for the user only; written by `flush`, which opens it to append.
        let descriptor = open(path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else {
            stop(&state, as: .failed, lost: 0, at: now, reason: Self.errnoReason(), events: &events)
            return false
        }
        close(descriptor)
        state.nextIndex += 1
        state.segment = segment
        state.buffer.append(contentsOf: TranscriptFormat.header(firstOffset: state.offset))
        if let size = state.size { TranscriptFormat.append(.size(size, at: now), to: &state.buffer) }
        events.append(.segmentOpened(segment))
        return true
    }

    /// Appends the buffer to the open segment's file, opened for this write
    /// only. A failure stops the recording.
    private func flush(_ state: inout State, at now: Date, events: inout [Event]) {
        guard !state.buffer.isEmpty, let segment = state.segment else { return }
        let path = directory.appending(path: segment.fileName).path
        var failure: Int32 = 0
        let descriptor = open(path, O_WRONLY | O_APPEND | O_CLOEXEC)
        if descriptor < 0 {
            failure = errno
        } else {
            if !state.buffer.withUnsafeBytes({ Self.writeAll(descriptor, $0) }) { failure = errno }
            close(descriptor)
        }
        if failure == 0 {
            state.segment?.storedBytes += Int64(state.buffer.count)
            state.segment?.outputBytes += state.bufferedOutput
            state.recording.recordedBytes += state.bufferedOutput
        } else {
            let reason = String(cString: strerror(failure))
            let lost = state.bufferedOutput
            state.buffer.removeAll(keepingCapacity: true)
            state.bufferedOutput = 0
            stop(&state, as: .failed, lost: lost, at: now, reason: reason, events: &events)
            return
        }
        state.buffer.removeAll(keepingCapacity: true)
        state.bufferedOutput = 0
    }

    private func scheduleFlush(_ state: inout State) {
        guard !state.flushScheduled else { return }
        state.flushScheduled = true
        let (seconds, attoseconds) = policy.flushInterval.components
        let delay = Double(seconds) + Double(attoseconds) / 1e18
        Self.queue.asyncAfter(deadline: .now() + delay) { [self] in
            flushScheduledOutput()
        }
    }

    /// The delayed write; it also reports the recorded bytes, so the window
    /// shows them growing without an event per write.
    private func flushScheduledOutput() {
        let now = time.now().wall
        state.withLock { state in
            var events: [Event] = []
            defer { deliver(events) }
            state.flushScheduled = false
            flush(&state, at: now, events: &events)
            guard !state.isFinished, state.recording.state == .recording,
                state.recording.recordedBytes != state.reportedBytes
            else { return }
            state.reportedBytes = state.recording.recordedBytes
            events.append(.recordingWritten(state.recording))
        }
    }

    private func closeSegment(_ state: inout State, at now: Date, events: inout [Event]) {
        guard state.segment != nil else { return }
        flush(&state, at: now, events: &events)
        // A failed write stops the recording, which closes the segment.
        guard var segment = state.segment else { return }
        segment.isClosed = true
        state.segment = nil
        events.append(.segmentClosed(segment))
        let directory = directory
        let onEvent = onEvent
        let closed = segment
        Self.queue.async {
            if let compressed = try? TranscriptArchive.compress(closed, in: directory) {
                onEvent(.segmentCompressed(compressed))
            }
        }
    }

    /// Stops recording for good: the rest of the run's output is counted as lost.
    private func stop(
        _ state: inout State, as end: RunRecording.State, lost: Int64, at now: Date, reason: String,
        events: inout [Event]
    ) {
        state.recording.lostBytes += lost
        // Stopped once only: a failed write while stopping comes back here.
        guard state.recording.state == .recording else { return }
        state.recording.state = end
        state.recording.problem = reason
        state.recording.changedAt = now
        events.append(.recordingChanged(state.recording))
        guard state.segment != nil else { return }
        if end != .failed {
            // Say where the recording stops, so a replay shows the gap. A
            // disk that failed is not asked again.
            TranscriptFormat.append(.gap(lostBytes: lost, reason: reason, at: now), to: &state.buffer)
        }
        closeSegment(&state, at: now, events: &events)
    }

    private func deliver(_ events: [Event]) {
        for event in events { onEvent(event) }
    }

    /// Compression and delayed flushes; one serial queue for every run, so
    /// they never run in parallel with each other. Each work item drains its
    /// autorelease pool: Foundation's compression returns autoreleased data
    /// of a segment's size, which would otherwise stay until the thread ends.
    static let queue = DispatchQueue(label: "dev.aidesk.transcripts", qos: .utility, autoreleaseFrequency: .workItem)

    /// Runs `work` on the recordings' queue, after everything queued there:
    /// removing or reconciling a recording never overlaps a compression of
    /// its files, which would leave a file behind or read a half-written one.
    public static func performFileWork<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: work()) }
        }
    }

    static func makeDirectory(_ url: URL) throws {
        try FileManager.default.createDirectory(
            at: url, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }

    private static func writeAll(_ descriptor: Int32, _ bytes: UnsafeRawBufferPointer) -> Bool {
        guard var pointer = bytes.baseAddress else { return true }
        var remaining = bytes.count
        while remaining > 0 {
            let count = write(descriptor, pointer, remaining)
            if count < 0 {
                if errno == EINTR { continue }
                return false
            }
            remaining -= count
            pointer += count
        }
        return true
    }

    private static func errnoReason() -> String {
        String(cString: strerror(errno))
    }

    private static func reason(_ error: any Error) -> String {
        (error as NSError).localizedDescription
    }
}
