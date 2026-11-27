import AIDeskCore
import AIDeskStore
import AppKit
import OSLog
import UserNotifications

/// App lifecycle: launch, Quit, the routing of key presses to terminals, and
/// the clicks on notifications (phase 04).
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    private let options = LaunchOptions.current
    let model: AppModel
    /// The database of this launch (phase 05); nil when it keeps everything in memory.
    private let opened: LaunchOptions.OpenedStore
    private var keyMonitor: Any?
    private var focusObservers: [any NSObjectProtocol] = []
    private let logger = Logger(subsystem: AppModel.bundleIdentifier, category: "lifecycle")
    /// The lock of the data directory, held for the life of the process
    /// (phase 10, RISKS Q34); nil when the launch keeps no data.
    private let dataLock: DataDirectoryLock?
    /// Another AIDesk holds the data directory: this copy hands over and
    /// quits before it writes anything (`AlreadyRunning`).
    private let runningCopy: (pid: Int32?, root: URL)?

    override init() {
        let locked = options.lockDataDirectory()
        if let locked, case .heldByAnother(let pid) = locked.lock {
            // Nothing is opened: no store, no event socket, no preferences.
            dataLock = nil
            runningCopy = (pid, locked.root)
            opened = LaunchOptions.OpenedStore(store: InMemorySessionStore(), paths: nil, database: nil, problem: nil)
            model = AppModel()
            super.init()
            return
        }
        runningCopy = nil
        // Without the lock another copy may hold the data: nothing of it is
        // opened (no store, recordings, drafts, preferences file or event
        // socket); the launch keeps everything in memory and says so.
        var unlocked: String?
        switch locked?.lock {
        case .acquired(let lock):
            dataLock = lock
        case .unavailable(let reason):
            dataLock = nil
            unlocked = reason
            logger.error("the data folder is not locked: \(reason, privacy: .public)")
        case .heldByAnother, nil:
            dataLock = nil
        }
        let preferences = unlocked == nil ? options.preferenceStore() : nil
        let opened =
            unlocked.map {
                LaunchOptions.OpenedStore(
                    store: InMemorySessionStore(), paths: nil, database: nil,
                    problem: "\($0) This launch saves nothing, so it cannot overwrite another AIDesk's data.")
            } ?? options.openStore()
        self.opened = opened
        model = AppModel(
            store: opened.store, recordings: opened.paths,
            recordingSettings: RecordingSettings(store: preferences),
            appearance: AppearanceSetting(store: preferences, forced: options.appearance),
            attentionSettings: AttentionSettings(store: preferences),
            terminalFont: TerminalFontSetting(store: preferences),
            sidebarVisibility: SidebarVisibility(store: preferences),
            changesGrouping: ChangesGrouping(store: preferences),
            projectColors: ProjectColors(store: preferences),
            editorSettings: EditorSettings(store: preferences),
            notifier: options.usesSystemNotifications ? SystemAttentionNotifier() : RecordingAttentionNotifier(),
            agentEventsRoot: unlocked == nil ? options.agentEventsRoot() : nil)
        if let problem = opened.problem { model.persistence.problem = problem }
        if let tab = options.sidePanelTab { model.shell.sidePanelTab = tab }
        super.init()
    }

    /// Before the saved state is read: the test database of `--seed-store`
    /// and the one import of the phase 03 project list (05.12).
    private func prepareStore() async {
        guard let database = opened.database, let paths = opened.paths else { return }
        if let seed = options.seedStore, (try? await database.projects().isEmpty) == true {
            do {
                try await StoreSeed.fill(
                    database, projects: seed.projects, sessionsPerProject: seed.sessions,
                    root: paths.root.appending(path: "seed").path)
            } catch {
                model.persistence.problem = "The test data could not be written: \(error)."
            }
        }
        let outcome = await ProjectListImport.run(into: database, file: paths.projectList, time: SystemTimeSource())
        logger.notice("project list import: \(String(describing: outcome), privacy: .public)")
        if let message = outcome.message { model.projects.problem = message }
    }

    /// The theme is set before SwiftUI makes the window, so it never shows
    /// the other theme first. The notification delegate is set before the
    /// launch ends, so a click that launched the app is not lost.
    func applicationWillFinishLaunching(_ notification: Notification) {
        if let runningCopy {
            AlreadyRunning.handOver(
                to: runningCopy.pid, dataRoot: runningCopy.root, quietly: options.quitsQuietlyWhenRunning)
        }
        // Before any run: 256 open files last about 40 runs (RISKS Q33).
        FileLimit.raise()
        model.appearance.start()
        model.runtime.palette = TerminalPalette.current()
        if options.usesSystemNotifications { UNUserNotificationCenter.current().delegate = self }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.logLaunchDiagnostics()
        if let perfOptions = PerfSmoke.Options(arguments: CommandLine.arguments) {
            // perf-smoke runs fixtures only: no login shell probe, no user
            // startup files, and its project list is not saved.
            let perfSmoke = PerfSmoke(model: model, options: perfOptions)
            Task { await perfSmoke.run() }
        } else {
            if !options.isTestHost {
                // Unit tests are hosted in the app; they bring their own
                // environment and must not run the user's shell startup files.
                model.prefetchLaunchProfile()
            }
            let options = options
            let perfLaunch = PerfLaunch(arguments: CommandLine.arguments)
            // The file measurements of phase 06 need a data directory of their own.
            let perfFiles = options.dataRoot == nil ? nil : PerfFiles.Options(arguments: CommandLine.arguments)
            // The Git measurements of phase 07, likewise.
            let perfGit = options.dataRoot == nil ? nil : PerfGit.Options(arguments: CommandLine.arguments)
            // The timeline measurements of phase 08, likewise.
            let perfTimeline = options.dataRoot == nil ? nil : PerfTimeline.Options(arguments: CommandLine.arguments)
            // The full-scale measurements of phase 09, likewise.
            let perfScale = options.dataRoot == nil ? nil : PerfScale.Options(arguments: CommandLine.arguments)
            // The typing measurement of phase 10, likewise.
            let perfTyping = options.dataRoot == nil ? nil : PerfTyping.Options(arguments: CommandLine.arguments)
            Task {
                await prepareStore()
                let clock = ContinuousClock()
                let start = clock.now
                await model.loadProjects()
                if let perfLaunch {
                    await perfLaunch.finish(model: model, restore: clock.now - start)
                    return
                }
                if let perfFiles {
                    await PerfFiles(model: model, options: perfFiles).run()
                    return
                }
                if let perfGit {
                    await PerfGit(model: model, options: perfGit).run()
                    return
                }
                if let perfTimeline {
                    await PerfTimeline(model: model, options: perfTimeline).run()
                    return
                }
                if let perfTyping {
                    await PerfTyping(model: model, options: perfTyping).run()
                    return
                }
                if let perfScale, let dataRoot = options.dataRoot {
                    await PerfScale(model: model, options: perfScale, dataRoot: dataRoot).run()
                    return
                }
                options.seed(model)
                await options.applyWindowSize(model)
                // The beta's load and counts, from the launch on (phase 11, the user, 2026-10-28).
                if options.keepsActivityLog, let folder = ActivityLog.standardFolder() {
                    let log = ActivityLog(model: model, folder: folder)
                    model.activityLog = log
                    log.start()
                }
            }
        }
        // SwiftTerm's keyDown is not overridable, so key handlers of the app
        // run in a local monitor before the engine sees the key (phase 02.6).
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [model] event in
            // ⌘= is View → Bigger (⌘+) without Shift, while that item is
            // enabled. A text field being typed in (Settings, a dialog, a
            // search) gets the key as it would without the shortcut.
            if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
                event.charactersIgnoringModifiers == "=",
                (event.window?.firstResponder as? NSTextView)?.isFieldEditor != true
            {
                // A picture with the focus is zoomed in instead (phase 22, F38).
                if let image = model.focusedImage {
                    if image.canZoomIn { image.zoomIn() }
                    return nil
                }
                if model.terminalFont.canGrow {
                    model.terminalFont.bigger()
                    return nil
                }
            }
            return TerminalKeyRouting.route(event) ? nil : event
        }
        observeFocus()
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.activityLog?.stop()
        model.hub.stop()
    }

    /// A session shown in the key window of the active app is read
    /// (`UX.md`, "Attention and notifications").
    private func observeFocus() {
        let center = NotificationCenter.default
        let appChanges: [(Notification.Name, Bool)] = [
            (NSApplication.didBecomeActiveNotification, true), (NSApplication.didResignActiveNotification, false),
        ]
        for (name, active) in appChanges {
            focusObservers.append(
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.model.focusChanged(appIsActive: active) }
                })
        }
        // After sleep the watcher may have missed changes (10.8).
        focusObservers.append(
            NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.logger.notice("the Mac woke: open files, the tree and Git are checked again")
                    self?.model.systemDidWake()
                }
            })
        // A moment of Hide Until… may have come when the clock is set (F10).
        focusObservers.append(
            center.addObserver(forName: .NSSystemClockDidChange, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.model.checkHiddenUntil() }
            })
        // Closing the main window writes what the editor has waiting (10.11);
        // an alert, a panel or Settings closing is no reason to.
        focusObservers.append(
            center.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) {
                [weak self] notification in
                let closing = (notification.object as AnyObject?).map(ObjectIdentifier.init)
                MainActor.assumeIsolated {
                    let window = NSApp.windows.first { ObjectIdentifier($0) == closing }
                    guard let model = self?.model, window?.title == MainWindow.title else { return }
                    Task { await model.documents.flushAll() }
                }
            })
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
            focusObservers.append(
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated {
                        self?.model.focusChanged(windowIsKey: MainWindow.current?.isKeyWindow ?? false)
                    }
                })
        }
        model.focusChanged(windowIsKey: MainWindow.current?.isKeyWindow ?? false, appIsActive: NSApp.isActive)
    }

    // MARK: Notifications

    /// While the app is in front, a notice still shows: it is about a
    /// session the window does not show (seen sessions are never notified).
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    /// A click opens the session's project and the session.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        guard let session = SystemAttentionNotifier.session(from: response.notification.request.content.userInfo)
        else { return }
        await MainActor.run {
            guard let item = model.session(session) else { return }
            NSApp.activate()
            model.open(item)
        }
    }

    /// Closing the window is not Quit: runs keep going without a window (ADR-002).
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// A click on the Dock icon with no window open brings the window back.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows, MainWindow.current == nil { model.openMainWindow?() }
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Task { NSApp.reply(toApplicationShouldTerminate: await mayQuit()) }
        return .terminateLater
    }

    /// The questions of Quit, each only when it applies, then the last writes.
    private func mayQuit() async -> Bool {
        // What the editor has waiting is written first (10.11); only files
        // that could not be written are asked about: a buffer is never lost
        // without a choice (06.6).
        await model.documents.flushAll()
        let unwritten = model.documents.dirtyDocuments
        if !unwritten.isEmpty {
            guard confirmDiscarding(unwritten) else {
                logger.notice("Quit cancelled with \(unwritten.count, privacy: .public) unwritten files")
                return false
            }
        }
        let decision = QuitPolicy.decide(liveRuns: model.liveRunCount)
        // ADR-002: the app owns the processes, so Quit ends them, but only
        // after the user agreed. Cancel keeps everything running; it also
        // cancels a logout, restart or shutdown, where macOS names only the app.
        if case .confirmStopping(let runs) = decision, !confirmStopping(liveRuns: runs) {
            logger.notice("Quit cancelled with \(runs, privacy: .public) live runs")
            return false
        }
        // Every question answered: only now do the unwritten files lose
        // their drafts. A Cancel above keeps the buffers and their drafts.
        for document in unwritten { document.discardForClose() }
        for document in model.documents.documents.values { await document.draftsWritten() }
        if case .confirmStopping(let runs) = decision {
            logger.notice("Quit: stopping \(runs, privacy: .public) live runs")
            await model.stopAll(mode: .graceful(timeout: .seconds(4), then: .standard))
        }
        // The last changes and recordings are written before the app ends.
        await finishSaving()
        return true
    }

    /// Closes the recordings of ended runs, writes every pending change and
    /// leaves a small WAL (phase 05).
    private func finishSaving() async {
        await model.finishSavingForQuit()
        do {
            try opened.database?.checkpoint()
        } catch {
            logger.error("WAL checkpoint at Quit failed: \(String(describing: error), privacy: .public)")
        }
    }

    /// Quit with files that could not be written (a conflict, a failed
    /// write): Cancel is the default; the files are named.
    private func confirmDiscarding(_ documents: [TextDocument]) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        let names = documents.prefix(6).map { "• \($0.relativePath)" }
        let more = documents.count > 6 ? ["and \(documents.count - 6) more"] : []
        if model.editorSettings.autosave {
            alert.messageText =
                documents.count == 1 ? "1 file could not be saved" : "\(documents.count) files could not be saved"
            alert.informativeText =
                (names + more).joined(separator: "\n")
                + "\n\nThe file changed on disk or the write failed. Quitting now loses these changes; "
                + "Cancel keeps them, so you can choose in the editor."
        } else {
            // Save as you type is off: the phase 06 question.
            alert.messageText =
                documents.count == 1 ? "1 file has unsaved changes" : "\(documents.count) files have unsaved changes"
            alert.informativeText =
                (names + more).joined(separator: "\n") + "\n\nQuitting now loses these changes. Cancel, then save them."
        }
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Discard Changes and Quit")
        NSApp.activate()
        return alert.runModal() == .alertSecondButtonReturn
    }

    private func confirmStopping(liveRuns: Int) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        let sessions = liveRuns == 1 ? "1 session is" : "\(liveRuns) sessions are"
        alert.messageText = "\(sessions) still running"
        alert.informativeText =
            "Quitting stops the shells and agents in them and everything they started. "
            + "An agent conversation can be continued later with the CLI's resume."
        alert.addButton(withTitle: "Stop and Quit")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate()
        return alert.runModal() == .alertFirstButtonReturn
    }
}
