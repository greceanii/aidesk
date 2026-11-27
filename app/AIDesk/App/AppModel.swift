import AIDeskCore
import Foundation
import OSLog
import Observation
import SwiftTerm
import SwiftUI

/// The state that lives as long as the app process, independent of windows.
///
/// Views read it but never create it: closing and reopening the window makes
/// new views, not new sessions or runs (ADR-002). The runtime it owns holds
/// every PTY until the app quits.
///
/// Sessions belong to projects. Which session each project shows, the split
/// and the tabs are navigation state here (`AppModel+Navigation.swift`):
/// switching projects or tabs only changes which terminal is attached to the
/// window, never a process (03.7).
@MainActor
@Observable
final class AppModel {
    nonisolated static let bundleIdentifier = Bundle.main.bundleIdentifier ?? "dev.aidesk.AIDesk"

    let diagnostics: LaunchDiagnostics
    /// What the launch profile found: the login shell's PATH, LANG and the
    /// CLIs. Filled after the first probe.
    private(set) var profileDiagnostics: [LaunchDiagnostics.Item] = []
    let runtime: PTYSessionRuntime
    let projects: ProjectList
    /// Sessions, runs, events, recordings and the layout saved between
    /// launches (phase 05), through the one write queue shared with `projects`.
    let persistence: SessionPersistence
    /// Read-only replays of saved runs, by session (phase 05): only those the
    /// panes show are kept (`keepShownHistories`).
    var histories: [SessionID: HistoryTerminal] = [:]
    /// The timeline the side panel's Timeline tab shows, of the shown
    /// session (phase 08); nil while the tab is not shown.
    var timeline: SessionTimelineModel?
    /// A session's history opened at a moment of its timeline (phase 08):
    /// the pane shows that run's recording until the user closes it.
    var historyFocus: [SessionID: HistoryFocus] = [:]
    /// Window state that commands change too: panels, the popup, dialogs.
    let shell = ShellState()
    /// System / Light / Dark (14.4); a theme change recolours every terminal.
    let appearance: AppearanceSetting
    /// Agent events: the event socket, the hook command and the adapters (phase 04).
    let hub: AgentHub
    /// Sessions that need the user, for badges, the banner and the Dock (phase 04).
    let attention = AttentionModel()
    let usage = UsageBoard()
    let attentionSettings: AttentionSettings
    /// The terminal font size (phase 15).
    let terminalFont: TerminalFontSetting
    /// Hidden projects and worktrees of the projects island (phase 15).
    let sidebarVisibility: SidebarVisibility
    /// The recordings' total limit (phase 05).
    let recordingSettings: RecordingSettings
    /// Open files of every workspace (phase 06, `AppModel+Files.swift`).
    let documents = DocumentStore()
    /// The workspace whose files the window shows; set by the navigation.
    var files: FilesContext?
    /// The lazy tree and the file search of each workspace shown so far.
    var fileTrees: [WorkspaceID: FileTree] = [:]
    var fileSearches: [WorkspaceID: FileSearch] = [:]
    /// The one watcher of the shown workspace and the open documents (06.8).
    @ObservationIgnored var fileWatcher: FileWatcher?
    /// The beta's activity log; nil in the tests and the measurements.
    @ObservationIgnored var activityLog: ActivityLog?
    /// Reports of the watcher handled, for the side panel and the measurements.
    var fileChangeReports = 0
    /// Reports that held a save of the app's own (10.11), for the measurements.
    var ownWriteReports = 0
    /// Files opened at launch with a draft of an earlier launch (10.7).
    var recoveredDrafts = 0
    /// Save as you type and its delay (Settings → Editor, phase 10).
    let editorSettings: EditorSettings
    /// Arguments and variables added to every launch of a provider, resumes
    /// included. Empty in the app; the real-CLI tests turn the CLIs' own
    /// update checks off with them, so their typed input never answers an
    /// update prompt (phase 11: a Return of a test chose "Update now").
    @ObservationIgnored var launchAdditions: [SessionProvider: ProviderLaunchAdditions] = [:]
    /// Where the file tree's Delete… moves an item: the system's Trash; the
    /// tests pass a folder of their own, so they never fill the user's Trash.
    @ObservationIgnored var trash: (URL) throws -> Void = {
        try FileManager.default.trashItem(at: $0, resultingItemURL: nil)
    }
    /// Every workspace: each project's shared folder and the worktrees
    /// attached to it (phase 07), saved with the sessions.
    var workspaces: [WorkspaceID: Workspace] = [:]
    /// The Git state of each workspace shown so far (`AppModel+Git.swift`);
    /// only the shown one ever runs Git.
    var gitStates: [WorkspaceID: WorkspaceGit] = [:]
    /// The worktrees of the shown project's repository, for the projects
    /// island's tree (phase 15, `WorktreeTree.swift`).
    let worktreeLists = WorktreeLists()
    /// The repositories inside the shown project's folder (phase 11, `ProjectRepositories.swift`).
    let projectRepositories = ProjectRepositories()
    /// The Git state of a repository inside a workspace's folder whose
    /// changes the Changes tab shows (phase 11), by workspace and folder.
    var nestedGitStates: [NestedGitKey: WorkspaceGit] = [:]
    /// The repository inside its folder each workspace's Changes tab shows;
    /// none: the repository of the workspace's folder.
    var changesRepositoryByWorkspace: [WorkspaceID: String] = [:]
    /// How long the agent's background work stays "working" without a report.
    @ObservationIgnored var backgroundSilenceLimit: Duration = .seconds(15 * 60)
    /// The projects whose Changes tab is grouped by directory (phase 15).
    var changesGrouping: ChangesGrouping
    /// Each project's mark colour (phase 11, P4.A).
    let projectColors: ProjectColors
    /// Git through its command line, or nil when this Mac has no `git`.
    @ObservationIgnored let git: (any GitService)?
    /// The `git` executable, for the side panel.
    let gitExecutable: String?
    /// Every Git command run since launch, for the side panel and the measurements.
    @ObservationIgnored let gitCommands = GitCommandCounter()
    @ObservationIgnored let notifier: any AttentionNotifier
    /// Notices waiting a moment before they are posted (`scheduleNotice`).
    @ObservationIgnored var pendingNotices: [SessionID: Task<Void, Never>] = [:]
    /// Sessions with a posted notice: an escalation does not post again.
    @ObservationIgnored var postedNotices: Set<SessionID> = []
    /// The last notifications posted, newest first (phase 21, F28).
    var notificationHistory = NotificationHistory()
    /// Sessions the user marked unread while looking at them (`markUnread`).
    @ObservationIgnored var markedWhileShown: Set<SessionID> = []
    /// Opens the main window again; set by `AppCommands` from SwiftUI's
    /// `openWindow` (`MainWindow`).
    @ObservationIgnored var openMainWindow: (() -> Void)?
    /// Every session, restored ones first, in creation order (saved since phase 05).
    /// Changed only through `appendSession` and `removeSession`, which keep
    /// `sessionIndex` with it: an observer of the whole list (`didSet` with
    /// `oldValue`) copied it at every append, 1000 times at a restore.
    private(set) var sessions: [SessionItem] = []
    /// `sessions` by ID and by project; read through `sessions`, so views
    /// still follow changes of the list (`AppModel+Navigation`).
    @ObservationIgnored private(set) var sessionIndex = SessionIndex()
    /// Runs started in this launch: a switch must never add one (03.7).
    private(set) var runsStarted = 0
    var optionAsMeta: Bool {
        didSet {
            runtime.optionAsMeta = optionAsMeta
            UserDefaults.standard.set(optionAsMeta, forKey: Self.optionAsMetaKey)
        }
    }

    // Navigation (`AppModel+Navigation.swift`).
    /// Changed last by every navigation action, and read by every navigation
    /// query. SwiftUI was seen to update a view in the middle of an action
    /// (between two of these properties' changes) and then to miss the rest
    /// of it, leaving a pane on another tab's terminal or the split closed
    /// (`WindowLayoutTests.panesFollowEverySwitch`). A view that read the
    /// state too early still watches this value, so the final change brings
    /// it up to date.
    private(set) var navigationRevision = 0
    var selectedProjectID: ProjectID? {
        didSet {
            // "All N" lists the project it was opened in: it closes when
            // another project is selected, or it would open again by itself
            // on the way back.
            if case .project(let id) = shell.sessionList, id != selectedProjectID { shell.sessionList = nil }
        }
    }
    /// The session each project shows in its main pane, kept while another
    /// project is selected (03.7).
    var activeSessionByProject: [ProjectID: SessionID] = [:]
    /// The environment each project shows (phase 15): the main folder or a
    /// worktree chosen in the projects island's tree, else the active
    /// session's. With no session of its own there, the main pane offers to
    /// start one in it.
    var chosenWorkspaceByProject: [ProjectID: WorkspaceID] = [:]
    /// Projects with the split open, and the session of each one's second pane.
    var splitProjects: Set<ProjectID> = []
    var secondarySessionByProject: [ProjectID: SessionID] = [:]
    /// The order of the tabs where the user changed it (phase 16, F17).
    var tabOrderByProject: [ProjectID: [SessionID]] = [:]
    /// Each project's tab groups (phase 21, F29).
    var tabGroupsByProject: [ProjectID: TabGrouping] = [:]
    /// The view of each Markdown file the user chose (phase 21, F32), and
    /// of each SVG file (phase 22, F38).
    var markdownModes = MarkdownModes()
    /// The picture or SVG preview with the keyboard focus: View → Zoom In,
    /// Zoom Out and Actual Size (⌘+ ⌘− ⌘0) zoom it instead of the terminal's
    /// font (F38).
    var focusedImage: ImageViewState?
    /// Find in Files' query, options and last result (phase 21, F33).
    let findInFiles = FindInFiles()
    /// The folded trees of the projects island, kept in the store (phase 20, F25).
    var foldedTrees: Set<SavedFoldedTree> = []
    /// The last tab moved by Move Tab Left / Right: the row keeps it in view.
    var keyboardTabMove: KeyboardTabMove?
    /// Sleeps until the next Hide Until… moment (phase 16, F10).
    @ObservationIgnored var hideUntilTimer: any HideUntilTimer = SleepingHideUntilTimer()

    @ObservationIgnored private let resolver: LoginShellLaunchProfileResolver
    @ObservationIgnored private let pathProbe: LoginShellPathProbe
    @ObservationIgnored let ids: any IDSource
    @ObservationIgnored let time: any TimeSource
    @ObservationIgnored private var eventsTask: Task<Void, Never>?
    /// Runs whose leftovers are being followed (`followLeftovers`).
    @ObservationIgnored private var followedLeftovers: Set<RunIdentity> = []
    /// The shared-folder workspace of each project (worktrees are in `workspaces`).
    @ObservationIgnored var workspaceIDs: [ProjectID: WorkspaceID] = [:]
    @ObservationIgnored private let logger = Logger(subsystem: AppModel.bundleIdentifier, category: "sessions")

    private static let optionAsMetaKey = "optionAsMeta"

    /// What Quit asks about: the runs the runtime holds, including finished
    /// runs with leftovers, and the launches still being resolved.
    var liveRunCount: Int { runtime.liveRuns.count + sessions.filter(\.isResolving).count }

    /// - Parameters:
    ///   - store: where projects, sessions and events are saved; the default
    ///     keeps them in memory (tests).
    ///   - recordings: where the terminal recordings go; nil records nothing.
    ///   - agentEventsRoot: where the event socket goes (the app's data
    ///     directory); nil starts sessions without hooks (most tests).
    ///   - notifier: notifications and the Dock counter; the default only
    ///     records them, so tests never ask macOS for a permission.
    init(
        diagnostics: LaunchDiagnostics = .current(extra: AppModel.buildFacts),
        host: LoginShellLaunchProfileResolver.Host = .current(),
        store: any SessionStore = InMemorySessionStore(), recordings: AppPaths? = nil,
        recordingSettings: RecordingSettings = RecordingSettings(store: nil), ids: any IDSource = RandomIDSource(),
        time: any TimeSource = SystemTimeSource(), appearance: AppearanceSetting = AppearanceSetting(store: nil),
        attentionSettings: AttentionSettings = AttentionSettings(store: nil),
        terminalFont: TerminalFontSetting = TerminalFontSetting(store: nil),
        sidebarVisibility: SidebarVisibility = SidebarVisibility(store: nil),
        changesGrouping: ChangesGrouping = ChangesGrouping(store: nil),
        projectColors: ProjectColors = ProjectColors(store: nil),
        editorSettings: EditorSettings = EditorSettings(store: nil),
        notifier: any AttentionNotifier = RecordingAttentionNotifier(), agentEventsRoot: URL? = nil,
        agents: AgentAdapters = AgentAdapters(), gitTool: GitTool? = GitTool.locate(),
        runtime: PTYSessionRuntime? = nil
    ) {
        self.diagnostics = diagnostics
        self.appearance = appearance
        self.attentionSettings = attentionSettings
        self.terminalFont = terminalFont
        self.sidebarVisibility = sidebarVisibility
        self.changesGrouping = changesGrouping
        self.projectColors = projectColors
        self.editorSettings = editorSettings
        self.recordingSettings = recordingSettings
        self.notifier = notifier
        self.ids = ids
        self.time = time
        hub = AgentHub(adapters: agents)
        gitExecutable = gitTool?.executable
        let counter = gitCommands
        git = gitTool.map { tool in
            var counted = tool
            let previous = tool.observer
            counted.observer = { arguments, directory in
                counter.count(arguments)
                previous?(arguments, directory)
            }
            return CommandLineGit(tool: counted)
        }
        if let agentEventsRoot { hub.start(root: agentEventsRoot) }
        self.runtime = runtime ?? PTYSessionRuntime(time: time)
        let writer = StoreWriter(store: store)
        projects = ProjectList(writer: writer, ids: ids, time: time)
        persistence = SessionPersistence(
            writer: writer, paths: recordings, policy: recordingSettings.policy, time: time)
        let shell = host.loginShell?.commandWrapper ?? "/bin/zsh"
        // The probe shell sees what a session sees, so startup files that
        // look at TERM or LANG set the same PATH.
        let probeEnvironment = ChildEnvironment.make(
            appEnvironment: host.appEnvironment, path: host.appEnvironment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin",
            lang: host.lang, run: nil)
        pathProbe = LoginShellPathProbe(shell: shell, environment: probeEnvironment)
        resolver = LoginShellLaunchProfileResolver(host: host, pathSource: pathProbe, ids: ids, agents: agents)
        let optionAsMeta = UserDefaults.standard.object(forKey: Self.optionAsMetaKey) as? Bool ?? true
        self.optionAsMeta = optionAsMeta
        self.runtime.optionAsMeta = optionAsMeta
        appearance.onThemeChange = { [weak self] dark in self?.themeChanged(dark: dark) }
        self.runtime.fontSize = terminalFont.size
        terminalFont.onChange = { [weak self] size in self?.terminalFontChanged(size) }
        let events = self.runtime.events()
        eventsTask = Task { [weak self] in
            for await event in events {
                self?.handle(event)
            }
        }
        hub.onMessage = { [weak self] message in self?.receiveHook(message) }
        projectRepositories.onListRead = { [weak self] project in
            self?.dropMissingChangesRepositories(of: project)
            self?.dropMissingFoldedRepositories(of: project)
        }
        attentionSettings.onChange = { [weak self] in self?.updateBadge() }
        writer.onProblem = { [weak self] problem in self?.persistence.problem = problem }
        projects.saveGroupOrder = { [weak self] names in self?.persistence.save(projectGroups: names) }
        projects.saveInWork = { [weak self] inWork in self?.persistence.save(inWork) }
        recordingSettings.onChange = { [weak self] in
            guard let self else { return }
            persistence.policy = self.recordingSettings.policy
            persistence.enforceRetention()
        }
        persistence.onRecordingRemoved = { [weak self] run, date, problem in
            self?.recordingRemoved(run, at: date, problem: problem)
        }
        self.shell.onLayoutChange = { [weak self] in self?.persistLayout() }
        documents.onDiffVisibilityChange = { [weak self] in self?.updateGitInterest() }
        documents.settings = editorSettings
        documents.drafts = recordings.map { DraftStore(folder: $0.drafts) }
        fileWatcher = FileWatcher { [weak self] report in self?.filesChanged(report) }
    }

    /// Keeps SwiftUI's window opener for code outside the views (`MainWindow`).
    func keepOpenMainWindow(_ openWindow: OpenWindowAction) {
        openMainWindow = { openWindow(id: "main") }
    }

    /// Ends every navigation action (`navigationRevision`); call it in a
    /// `defer` at the start, so it is the action's last change.
    func navigationChanged() {
        navigationRevision &+= 1
        // A session the window shows now is read (phase 04).
        markSeenSessionsRead()
        persistNavigation()
        keepShownHistories()
        updateFiles()
        updateWorktreeList()
        updateRepositoryList()
    }

    /// Restores what was saved (`AppModel+Persistence.swift`) and selects the
    /// project opened last. Nothing starts: a restored session shows its
    /// history until the user resumes it or starts a new run (05.8).
    func loadProjects() async {
        await restoreSavedState()
        await restoreDrafts()
        defer { navigationChanged() }
        if selectedProjectID == nil {
            let opened = projects.projects.filter { $0.lastOpenedAt != nil }
                .max { ($0.lastOpenedAt ?? .distantPast) < ($1.lastOpenedAt ?? .distantPast) }
            selectedProjectID = opened?.id ?? projects.sidebarOrder.first
        }
        keepShownMarks()
    }

    // MARK: Sessions

    /// Starts a new session with one run in the project's directory and
    /// shows it in the given pane. Nil when there is no such project.
    ///
    /// `workspace` is a worktree attached to the project (phase 07); the
    /// session then starts in its folder. Without one it starts in the
    /// project's shared folder. Nil for a worktree whose folder is gone or
    /// is being removed.
    @discardableResult
    func newSession(
        _ provider: SessionProvider, in projectID: ProjectID? = nil, workspace: WorkspaceID? = nil,
        pane: TerminalPaneRole = .primary, arguments: [String] = [], fullAccess: Bool = false
    ) -> SessionItem? {
        defer { navigationChanged() }
        guard let project = projects.project(projectID ?? selectedProjectID) else { return nil }
        let environment = workspace.flatMap { workspaces[$0] }.flatMap { $0.projectID == project.id ? $0 : nil }
        if isMissingWorktree(environment?.id) { return nil }
        if isBeingRemoved(environment?.workingDirectory ?? project.rootPath) { return nil }
        let session = makeSession(
            provider, title: Self.defaultTitle(provider), in: project.id, workspace: environment?.id)
        let run = RunIdentity(session: session.id, run: ids.makeID())
        let item = SessionItem(
            session: session, run: run, workingDirectory: environment?.workingDirectory ?? project.rootPath,
            requestedAt: time.now().wall)
        // Only a Codex tab the user started so; Cmd+T from it starts a plain one.
        item.fullAccess = fullAccess && provider == .codex
        add(item)
        if item.fullAccess { persistFullAccess() }
        if pane == .secondary { showInSecondPane(item) } else { activate(item) }
        Task { await launch(item, request(for: item, arguments: arguments)) }
        return item
    }

    /// The launch of the session's current run: hooks only while the user
    /// wants them and the app can receive them (ADR-005).
    func request(for item: SessionItem, arguments: [String] = [], resume: ProviderSessionRef? = nil) -> LaunchRequest {
        let wantsHooks = attentionSettings.hooksEnabled(for: item.provider)
        let additions = launchAdditions[item.provider]
        return LaunchRequest(
            provider: item.provider, workingDirectory: item.workingDirectory,
            arguments: (additions?.arguments ?? []) + arguments, environmentOverrides: additions?.environment ?? [:],
            hooks: wantsHooks ? hub.endpoint : nil, hooksUnavailable: wantsHooks ? hub.problem : nil, resume: resume,
            fullAccess: item.fullAccess)
    }

    func launch(_ item: SessionItem, _ request: LaunchRequest) async {
        persistRun(item)
        // The run this launch is for: after a Stop while it was resolved, a
        // New Run may already have made the session's next one.
        let run = item.run
        do throws(LaunchProblem) {
            let launch = try await resolver.resolve(request, for: run)
            // Stopped while the launch was resolved, or replaced. No await
            // from here to the start, so a Stop cannot slip in between.
            guard item.isResolving, item.run == run else { return }
            item.adoptLaunchReference(launch.providerSessionRef)
            item.hooks = launch.hooks
            try start(launch, for: item)
            item.isResolving = false
            copyLifecycle(to: item)
            followSignals(of: item)
        } catch {
            guard item.isResolving, item.run == run else { return }
            // The run never started; nothing pretends that it runs (02.12).
            item.isResolving = false
            item.problem = error.description
            logger.error("launch failed: \(error.description, privacy: .public)")
            persistRun(item)
        }
    }

    /// Titles, notifications, bells and program statuses of the run's
    /// terminal, for as long as it lives (04.6, 04.10).
    private func followSignals(of item: SessionItem) {
        guard let terminal = runtime.terminal(for: item.run) else { return }
        terminal.onOpenLink = { [weak self, weak item] link in
            guard let self, let item else { return }
            openTerminalLink(link, from: item)
        }
        let signals = terminal.signals()
        Task { [weak self, weak item] in
            for await timed in signals {
                guard let self, let item else { return }
                receiveTerminalSignal(timed.signal, at: timed.at, for: item)
            }
        }
    }

    private func start(_ launch: ResolvedLaunch, for item: SessionItem) throws(LaunchProblem) {
        let recorder = persistence.makeRecorder(for: item.run) { [weak self] run, recording in
            self?.recordingChanged(of: run, to: recording)
        }
        item.recorder = recorder
        item.recording = recorder?.recording ?? RunRecording()
        do {
            try runtime.start(launch, as: item.run, size: TerminalSize(columns: 100, rows: 30), recorder: recorder)
        } catch {
            // Nothing ran, so nothing was recorded.
            recorder?.finish()
            item.recorder = nil
            item.recording = RunRecording()
            throw error
        }
        // Counted once it started: a launch that failed is not a run.
        runsStarted += 1
        // Return pressed in its terminal is the timeline's input (phase 08).
        runtime.terminal(for: item.run)?.surface.keyInterceptors.append(
            ReturnKeyObserver { [weak self, weak item] in
                guard let self, let item else { return }
                inputSubmitted(item)
            })
    }

    /// A session whose launch needs no launch profile, such as the fixtures
    /// of perf-smoke and the tests. `launch` gets the run's identity for the
    /// environment. The session gets a tab but does not become active.
    ///
    /// `resuming` makes the run a provider resume of that conversation, as
    /// `startNewRun(resuming:)` would (phase 08 tests of a refused resume).
    @discardableResult
    func addResolvedSession(
        title: String, in projectID: ProjectID, provider: SessionProvider = .shell, workspace: WorkspaceID? = nil,
        resuming: ProviderSessionRef? = nil, launch: (RunIdentity) -> ResolvedLaunch
    ) throws(LaunchProblem) -> SessionItem {
        defer { navigationChanged() }
        let session = makeSession(provider, title: title, in: projectID, workspace: workspace)
        let run = RunIdentity(session: session.id, run: ids.makeID())
        let resolved = launch(run)
        let item = SessionItem(
            session: session, run: run, workingDirectory: resolved.workingDirectory, requestedAt: time.now().wall)
        if let resuming { item.beginRun(run, at: time.now().wall, resuming: resuming) }
        add(item)
        persistRun(item)
        if activeSessionByProject[projectID] == nil { activeSessionByProject[projectID] = item.id }
        do throws(LaunchProblem) {
            try start(resolved, for: item)
        } catch {
            item.isResolving = false
            item.problem = error.description
            persistRun(item)
            throw error
        }
        item.isResolving = false
        item.hooks = resolved.hooks
        copyLifecycle(to: item)
        followSignals(of: item)
        return item
    }

    /// A session record without a run (test data of 1000 records; saved
    /// sessions in phase 05). It has no terminal and never starts by itself.
    @discardableResult
    func addRecord(
        title: String, provider: SessionProvider, in projectID: ProjectID, visibility: SessionPresentation.Visibility
    )
        -> SessionItem?
    {
        guard let project = projects.project(projectID) else { return nil }
        let session = makeSession(provider, title: title, in: project.id)
        let item = SessionItem(
            record: session, run: RunIdentity(session: session.id, run: ids.makeID()),
            workingDirectory: project.rootPath)
        item.setVisibility(visibility, at: time.now().wall)
        add(item)
        return item
    }

    /// A new session of a project, in its shared folder or in `workspace`.
    private func makeSession(
        _ provider: SessionProvider, title: String, in projectID: ProjectID, workspace: WorkspaceID? = nil
    ) -> Session {
        let workspace = workspace ?? projects.project(projectID).map(sharedWorkspace) ?? ids.makeID()
        return Session(
            id: ids.makeID(), projectID: projectID, workspaceID: workspace, provider: provider, title: title,
            createdAt: time.now().wall)
    }

    func appendSession(_ item: SessionItem) {
        sessions.append(item)
        sessionIndex.add(item)
    }

    private func removeSession(_ item: SessionItem) {
        sessions.removeAll { $0 === item }
        sessionIndex.remove(item)
        if item.fullAccess { persistFullAccess() }
        if tabGroupsByProject[item.projectID]?.group(of: item.id) != nil { persistTabGroups() }
    }

    /// The Full Access tabs (phase 21, F31), saved with the next batch.
    func persistFullAccess() {
        persistence.save(
            sessions.filter(\.fullAccess).map { SavedFullAccess(session: $0.id) }
                .sorted { $0.session.description < $1.session.description })
    }

    /// A new session joins the list and the log.
    private func add(_ item: SessionItem) {
        appendSession(item)
        watch(item)
        persistence.save(item.session)
        log(
            item.makeEvent(
                .sessionCreated, id: ids.makeID(), at: item.session.createdAt,
                metadata: [
                    "provider": item.provider.rawValue
                ]))
    }

    /// The graceful stop: the program's own exit, then the forced stop if it
    /// is still alive after a few seconds (ADR-002).
    func stop(_ item: SessionItem) {
        stop(item, mode: .graceful(timeout: .seconds(4), then: .standard))
    }

    func forceStop(_ item: SessionItem) {
        stop(item, mode: .forced(.standard))
    }

    private func stop(_ item: SessionItem, mode: StopMode) {
        if item.isResolving {
            cancelLaunch(item)
            return
        }
        Task {
            _ = await runtime.stop(item.run, mode: mode)
            // What survived the stop stays visible.
            followLeftovers(of: item)
            // The end's event may have come while the stop still recorded
            // the survivors, when the runtime keeps the run.
            releaseTerminalIfUnshown(item)
        }
    }

    /// Archive for a live session, after the user agreed to stop it: the
    /// graceful stop, then the archive once nothing of it runs. If something
    /// survives, the session stays live and unarchived, with Stop offered.
    func stopAndArchive(_ item: SessionItem) {
        if item.isResolving {
            cancelLaunch(item)
            archive(item)
            return
        }
        Task {
            _ = await runtime.stop(item.run, mode: .graceful(timeout: .seconds(4), then: .standard))
            copyLifecycle(to: item)
            followLeftovers(of: item)
            archive(item)
        }
    }

    /// Stops every live session, for Quit after the user confirmed it:
    /// launches being resolved never start, runs and their leftovers stop.
    func stopAll(mode: StopMode) async {
        for item in sessions where item.isResolving {
            cancelLaunch(item)
        }
        await runtime.stopAll(mode: mode)
    }

    private func cancelLaunch(_ item: SessionItem) {
        item.isResolving = false
        item.launchWasCancelled = true
        logger.notice("launch of run \(item.run.run, privacy: .public) cancelled before the start")
    }

    /// Deletes a finished session: removes it from every list and releases
    /// its terminal with the output kept in memory. A live session is never
    /// deleted: stopping it is a separate action (`UX.md`, "Closing,
    /// archiving, stopping"). Returns false when nothing was deleted.
    @discardableResult
    func delete(_ item: SessionItem) -> Bool {
        defer { navigationChanged() }
        guard canDelete(item) else { return false }
        if runtime.lifecycle(of: item.run) != nil { runtime.discard(item.run) }
        leaveNavigation(item)
        removeSession(item)
        histories[item.id] = nil
        historyFocus[item.id] = nil
        if timeline?.session == item.id { timeline = nil }
        attentionChanged(attention.remove(item.id))
        // Its rows and its recordings: deleting the history is what the user asked.
        persistence.deleteSession(item.id)
        return true
    }

    /// Whether `delete` would remove the session. The runtime decides too:
    /// the item's copy of the state may lag behind it.
    private func canDelete(_ item: SessionItem) -> Bool {
        guard !item.isLive else { return false }
        return runtime.lifecycle(of: item.run) == nil || runtime.canDiscard(item.run)
    }

    /// Removes a project from the list with its finished sessions. Refused
    /// while any of its sessions is live, so no session outlives its
    /// project. The directory is not touched.
    @discardableResult
    func removeProject(_ id: ProjectID) -> Bool {
        defer { navigationChanged() }
        let own = sessions(of: id)
        // Running sessions and unsaved files keep the project in the list.
        guard own.allSatisfy(canDelete), unsavedDocuments(of: id).isEmpty else { return false }
        closeDocuments(of: id)
        for item in own { delete(item) }
        if selectedProjectID == id {
            let order = projects.sidebarOrder
            selectedProjectID = order.firstIndex(of: id).flatMap { index in
                order.indices.contains(index + 1) ? order[index + 1] : index > 0 ? order[index - 1] : nil
            }
        }
        activeSessionByProject[id] = nil
        secondarySessionByProject[id] = nil
        splitProjects.remove(id)
        workspaceIDs[id] = nil
        for workspace in workspaces.values where workspace.projectID == id {
            gitStates[workspace.id]?.hidden()
            gitStates[workspace.id] = nil
            for (key, state) in nestedGitStates where key.workspace == workspace.id {
                state.hidden()
                nestedGitStates[key] = nil
            }
            changesRepositoryByWorkspace[workspace.id] = nil
            workspaces[workspace.id] = nil
        }
        // Its view and every write waiting go to the queue before its delete.
        persistence.projectRemoved(id)
        projects.remove(id)
        sidebarVisibility.forget(id)
        hiddenUntilChanged()
        if foldedTrees.contains(where: { $0.project == id }) {
            foldedTrees = foldedTrees.filter { $0.project != id }
            foldedTreesChanged()
        }
        return true
    }

    func surface(for item: SessionItem) -> TerminalSurface? {
        runtime.terminal(for: item.run)?.surface
    }

    /// Probes the login shell at launch, so the first session does not wait
    /// for it and the diagnostics show the session PATH at once.
    func prefetchLaunchProfile() {
        Task { await refreshProfileDiagnostics() }
    }

    /// The next session probes the login shell again (after the user changed
    /// the startup files).
    func refreshLoginShellPath() {
        Task {
            await pathProbe.forget()
            await refreshProfileDiagnostics()
        }
    }

    private func handle(_ event: RunEvent) {
        guard let item = sessions.first(where: { $0.run == event.run }) else { return }
        switch event.change {
        case .started: item.startedAt = event.at.wall
        case .exited, .terminated, .lost, .failedToStart: item.endedAt = event.at.wall
        case .launchRequested: break
        }
        item.lifecycle = Self.lifecycle(item.lifecycle, after: event.change, runtime: runtime.lifecycle(of: item.run))
        logRunEvent(event, of: item)
        if !item.lifecycle.state.isLive {
            followLeftovers(of: item)
            agentRunEnded(item, at: event.at.wall)
            finishRecording(of: item)
            // A run that ended without a tab (closed while live).
            releaseTerminalIfUnshown(item)
        }
        persistRun(item)
    }

    /// The session's state after handling `change`: the event's own change,
    /// not the runtime's current state. The events come a moment after the
    /// state, so a late start would otherwise show an end before the end's
    /// own event, which brings its time and length (phase 09: a refused
    /// resume was not told as one in between), or no leader at all.
    ///
    /// The session's copy may be ahead of an event (`copyLifecycle` after a
    /// start or a stop): the runtime refuses nothing it accepted, so the
    /// event was shown already. The stream keeps only the newest events, so
    /// an earlier one may be lost: an end then shows the runtime's end, which
    /// never changes once reached.
    static func lifecycle(
        _ shown: RunLifecycle, after change: RunLifecycleEvent, runtime current: RunLifecycle?
    ) -> RunLifecycle {
        var next = shown
        do {
            try next.apply(change)
            return next
        } catch {
            guard !shown.state.isFinal, let current, current.state.isFinal else { return shown }
            switch change {
            case .exited, .terminated, .failedToStart: return current
            case .launchRequested, .started, .lost: return shown
            }
        }
    }

    func copyLifecycle(to item: SessionItem) {
        if let lifecycle = runtime.lifecycle(of: item.run) { item.lifecycle = lifecycle }
    }

    /// Shows what a finished run left running and follows it until it ends,
    /// so the session offers Stop instead of Close meanwhile.
    private func followLeftovers(of item: SessionItem) {
        item.leftoverProcesses = runtime.leftovers(of: item.run).count
        guard item.leftoverProcesses > 0, followedLeftovers.insert(item.run).inserted else { return }
        Task { [weak self, weak item] in
            while true {
                try? await Task.sleep(for: .seconds(1))
                guard let self, let item else { return }
                item.leftoverProcesses = runtime.leftovers(of: item.run).count
                if item.leftoverProcesses == 0 {
                    followedLeftovers.remove(item.run)
                    // Closed or archived while its leftovers ran.
                    releaseTerminalIfUnshown(item)
                    return
                }
            }
        }
    }

    private static func defaultTitle(_ provider: SessionProvider) -> String {
        provider.displayName
    }

    // MARK: Diagnostics

    private func refreshProfileDiagnostics() async {
        let home = resolver.host.homeDirectory
        func shown(_ path: String) -> String {
            path.split(separator: ":", omittingEmptySubsequences: false)
                .map { $0 == home ? "~" : $0.hasPrefix(home + "/") ? "~" + $0.dropFirst(home.count) : String($0) }
                .joined(separator: ":")
        }
        var items: [LaunchDiagnostics.Item] = []
        do throws(LaunchProblem) {
            let probe = try await pathProbe.probe()
            items.append(.init(name: "session PATH", value: shown(probe.path)))
            items.append(
                .init(
                    name: "PATH probe", value: "\(probe.duration.formatted(.units(allowed: [.seconds, .milliseconds])))"
                ))
            for (name, provider) in [("claude", SessionProvider.claude), ("codex", .codex)] {
                let value: String
                do throws(LaunchProblem) {
                    value = shown(
                        try ExecutableLocator.locate(
                            name, for: provider, path: probe.path, extraDirectories: resolver.host.extraDirectories))
                } catch {
                    value = "not found"
                }
                items.append(.init(name: name, value: value))
            }
        } catch {
            items.append(.init(name: "session PATH", value: error.description))
        }
        items.append(.init(name: "session LANG", value: resolver.host.lang))
        profileDiagnostics = items
        for item in items {
            logger.notice("\(item.name, privacy: .public): \(item.value, privacy: .public)")
        }
    }

    /// Writes the launch diagnostics to the unified log. They hold only
    /// allow-listed values with the home directory shown as `~`, so they are
    /// logged as public:
    /// `/usr/bin/log show --last 5m --info --predicate 'subsystem == "dev.aidesk.AIDesk"'`.
    func logLaunchDiagnostics() {
        let logger = Logger(subsystem: Self.bundleIdentifier, category: "launch")
        for item in diagnostics.items {
            logger.notice("\(item.name, privacy: .public): \(item.value, privacy: .public)")
        }
    }

    static var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }

    static var buildFacts: [LaunchDiagnostics.Item] {
        #if DEBUG
            let configuration = "Debug"
        #else
            let configuration = "Release"
        #endif
        return [
            .init(name: "AIDesk", value: "\(appVersion), \(configuration)"),
            .init(name: "terminal engine", value: "SwiftTerm \(SwiftTermBuildInfo.version)"),
        ]
    }
}

/// What `AppModel.launchAdditions` adds to a provider's launches.
struct ProviderLaunchAdditions {
    var arguments: [String] = []
    var environment: [String: String] = [:]
}
