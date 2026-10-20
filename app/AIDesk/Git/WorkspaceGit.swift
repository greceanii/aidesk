import AIDeskCore
import Foundation
import Observation

/// The Git state of one workspace the window has shown (07.3, 07.9): where
/// its folder is in Git, what it has checked out, and — while the Changes
/// tab or a diff shows it — its status.
///
/// Nothing here runs in the background for a workspace that is not shown:
/// the app gives watcher reports only to the shown workspace's state, and a
/// status runs only while someone looks at it. Changes that arrive while
/// nobody looks only mark the status stale; it is read again when shown.
///
/// The status refresh is debounced and throttled: the first change waits
/// `debounce`, and while an agent keeps writing, a new status starts at most
/// once per `minimumInterval` (longer when a status of this repository is
/// slow: ten times its last duration). Only one runs at a time. A status
/// takes no lock (`GitTool`), so it never gets in the agents' way.
@MainActor
@Observable
final class WorkspaceGit {
    enum State: Equatable {
        case unknown
        case checking
        /// The folder is in no Git repository.
        case noRepository
        case repository
        /// The folder is gone: a worktree removed or moved outside AIDesk.
        /// Nothing is recreated and no session moves elsewhere.
        case folderMissing
        /// No `git` executable on this Mac.
        case gitMissing
        case failed(String)
    }

    struct Policy {
        var debounce: Duration = .milliseconds(400)
        /// perf-git (40 000 files, an agent writing): one status a second cost
        /// Git 42% of a core; one every two seconds about half that.
        var minimumInterval: Duration = .seconds(2)
        /// A slow status spaces the next one by this many times its duration.
        var durationFactor = 10.0
    }

    let workspace: WorkspaceID
    let folder: String
    private(set) var state: State = .unknown
    private(set) var location: GitLocation?
    private(set) var head: GitHead?
    private(set) var status: GitStatus?
    private(set) var statusProblem: String?
    private(set) var isRefreshing = false
    /// The status is older than the newest change seen.
    private(set) var isStale = true
    /// Statuses run for this workspace, for the side panel and the measurements.
    private(set) var statusRuns = 0
    /// Statuses read successfully; an open diff reloads once per new one.
    private(set) var statusGeneration = 0
    private(set) var lastStatusDuration: Duration?
    private(set) var lastStatusAt: Date?
    /// The common directory the workspace was saved with; another one now
    /// means the folder belongs to another repository (07.3).
    private(set) var otherRepository: String?

    /// Someone looks at the status: the Changes tab or a diff of this workspace.
    var wantsStatus = false {
        didSet {
            if wantsStatus, !oldValue, isStale { scheduleStatus(after: .zero) }
            if !wantsStatus { hidden() }
        }
    }

    /// A probe or a status finished; the model saves the branch and reloads an open diff.
    @ObservationIgnored var onChange: ((WorkspaceGit) -> Void)?
    @ObservationIgnored let policy: Policy
    @ObservationIgnored private let git: (any GitService)?
    @ObservationIgnored private let expectedCommonDirectory: String?
    @ObservationIgnored private var scheduled: Task<Void, Never>?
    @ObservationIgnored private var running: Task<Void, Never>?
    @ObservationIgnored private var runAgain = false
    @ObservationIgnored private var lastStart: ContinuousClock.Instant?
    @ObservationIgnored private var probing: Task<Void, Never>?
    /// Probes started, for the tests: a folder's ordinary changes start none.
    @ObservationIgnored private(set) var probes = 0

    init(
        workspace: WorkspaceID, folder: String, git: (any GitService)?, expectedCommonDirectory: String?,
        policy: Policy = Policy()
    ) {
        self.workspace = workspace
        self.folder = folder
        self.git = git
        self.expectedCommonDirectory = expectedCommonDirectory
        self.policy = policy
    }

    /// Finds the folder's place in Git again: when the workspace is shown,
    /// and when the window comes back to it.
    func probe() {
        guard probing == nil else { return }
        probes += 1
        guard let git else {
            state = .gitMissing
            return
        }
        // Without a folder, or without `.git` above it, no process is needed:
        // the answer is known at once.
        var isDirectory: ObjCBool = false
        if !FileManager.default.fileExists(atPath: folder, isDirectory: &isDirectory) || !isDirectory.boolValue {
            markMissing()
            return
        }
        if GitDotEntry.nearest(from: folder) == nil {
            if state != .noRepository || location != nil {
                apply(nil)
                onChange?(self)
            }
            return
        }
        if state == .unknown { state = .checking }
        let folder = folder
        probing = Task {
            defer { probing = nil }
            do throws(GitProblem) {
                let found = try await git.location(of: folder)
                apply(found)
            } catch {
                switch error {
                case .folderMissing:
                    markMissing()
                    return
                default:
                    state = .failed(error.description)
                }
            }
            onChange?(self)
            if wantsStatus { scheduleStatus(after: .zero) }
        }
    }

    /// Every property is set only when it changes: a set of an observed
    /// property redraws the views that read it, even with the same value.
    private func apply(_ found: GitLocation?) {
        if location != found { location = found }
        guard let found else {
            if head != nil { head = nil }
            if status != nil { status = nil }
            if statusProblem != nil { statusProblem = nil }
            if state != .noRepository { state = .noRepository }
            return
        }
        if state != .repository { state = .repository }
        let newHead = found.readHead() ?? head
        if newHead != head { head = newHead }
        var other: String?
        if let expected = expectedCommonDirectory, !GitPaths.same(expected, found.commonDirectory) {
            other = found.commonDirectory
        }
        if otherRepository != other { otherRepository = other }
    }

    private func markMissing() {
        guard state != .folderMissing else { return }
        location = nil
        head = nil
        status = nil
        state = .folderMissing
        onChange?(self)
    }

    /// Folders the watcher should follow besides the workspace's own.
    ///
    /// The Git directory when it is outside the folder: a linked worktree's,
    /// or the repository's above a project that is one folder of it. Its
    /// `HEAD` and index tell a commit, a checkout or a `git add`. While the
    /// status is looked at, also the whole work tree above such a project:
    /// the status lists the changes of all of it.
    var watchedGitFolders: [String] {
        guard let location else { return [] }
        let own = GitPaths.canonical(folder)
        var folders: [String] = []
        if !GitPaths.contains(own, location.gitDirectory) { folders.append(location.gitDirectory) }
        if wantsStatus, !GitPaths.contains(own, location.topLevel) { folders.append(location.topLevel) }
        return folders
    }

    /// One watcher report: a change in the work tree or its Git directory
    /// makes the status stale; `HEAD` is read again at once (no process).
    func filesChanged(_ paths: [String], rescan: Bool) {
        guard let location else {
            // A repository made in the folder (`git init`, a clone), or a
            // folder that comes back; other changes need no new probe.
            let gitAppeared = paths.contains { $0.hasSuffix("/.git") || $0.contains("/.git/") }
            if state == .noRepository, rescan || gitAppeared { probe() }
            if state == .folderMissing, rescan || FileManager.default.fileExists(atPath: folder) { probe() }
            return
        }
        let relevant =
            rescan
            || paths.contains {
                GitPaths.contains(location.topLevel, $0) || GitPaths.contains(location.gitDirectory, $0)
            }
        guard relevant else { return }
        if !FileManager.default.fileExists(atPath: location.topLevel) {
            probe()
            return
        }
        let newHead = location.readHead() ?? head
        if newHead != head {
            head = newHead
            onChange?(self)
        }
        isStale = true
        if wantsStatus { scheduleStatus(after: policy.debounce) }
    }

    /// The user asked for a refresh.
    func refreshNow() {
        isStale = true
        if location == nil { probe() } else { scheduleStatus(after: .zero) }
    }

    /// Starts a status after `delay`, but not sooner than the throttle
    /// allows; a request while one runs makes one more run after it.
    func scheduleStatus(after delay: Duration) {
        guard location != nil, git != nil else { return }
        if running != nil {
            runAgain = true
            return
        }
        guard scheduled == nil else { return }
        var wait = delay
        if let lastStart {
            let spacing = max(policy.minimumInterval, (lastStatusDuration ?? .zero) * policy.durationFactor)
            let earliest = lastStart + spacing
            let now = ContinuousClock.now
            if earliest > now + wait { wait = earliest - now }
        }
        scheduled = Task { [weak self] in
            if wait > .zero { try? await Task.sleep(for: wait) }
            guard let self, !Task.isCancelled else { return }
            scheduled = nil
            runStatus()
        }
    }

    private func runStatus() {
        guard let git, let location, running == nil else { return }
        isRefreshing = true
        isStale = false
        runAgain = false
        let start = ContinuousClock.now
        lastStart = start
        statusRuns += 1
        running = Task { [weak self] in
            let result: Result<GitStatus, GitProblem>
            do throws(GitProblem) {
                result = .success(try await git.status(of: location, limit: 10_000))
            } catch {
                result = .failure(error)
            }
            guard let self else { return }
            lastStatusDuration = ContinuousClock.now - start
            lastStatusAt = Date()
            running = nil
            isRefreshing = false
            switch result {
            case .success(let status):
                self.status = status
                statusGeneration += 1
                statusProblem = nil
                head = status.head
            case .failure(.folderMissing):
                markMissing()
                return
            case .failure(.notARepository):
                // `.git` was removed or moved: the folder's place in Git is
                // found again, and the probe says what it is now.
                statusProblem = GitProblem.notARepository.description
                probe()
            case .failure(let problem):
                statusProblem = problem.description
            }
            onChange?(self)
            if runAgain, wantsStatus { scheduleStatus(after: policy.debounce) }
        }
    }

    /// The workspace is no longer shown: nothing scheduled runs.
    func hidden() {
        scheduled?.cancel()
        scheduled = nil
        runAgain = false
    }

    // MARK: Test support

    /// Waits until no probe or status runs and none is scheduled.
    func settled() async {
        while probing != nil || running != nil || scheduled != nil {
            try? await Task.sleep(for: .milliseconds(20))
        }
    }
}
