import AIDeskCore
import AppKit
import OSLog

/// App lifecycle: launch, Quit and the routing of key presses to terminals.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let options = LaunchOptions.current
    let model: AppModel
    private var keyMonitor: Any?
    private let logger = Logger(subsystem: AppModel.bundleIdentifier, category: "lifecycle")

    override init() {
        model = AppModel(
            projectStore: options.projectStore(),
            appearance: AppearanceSetting(store: options.preferenceStore(), forced: options.appearance))
        super.init()
    }

    /// The theme is set before SwiftUI makes the window, so it never shows
    /// the other theme first.
    func applicationWillFinishLaunching(_ notification: Notification) {
        model.appearance.start()
        model.runtime.palette = TerminalPalette.current()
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
            Task {
                await model.loadProjects()
                options.seed(model)
                await options.applyWindowSize(model)
            }
        }
        // SwiftTerm's keyDown is not overridable, so key handlers of the app
        // run in a local monitor before the engine sees the key (phase 02.6).
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            TerminalKeyRouting.route(event) ? nil : event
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
        switch QuitPolicy.decide(liveRuns: model.liveRunCount) {
        case .quitNow:
            guard model.projects.isWriting else { return .terminateNow }
            // The last change of the project list is written before the app ends.
            Task {
                await model.projects.flush()
                NSApp.reply(toApplicationShouldTerminate: true)
            }
            return .terminateLater
        case .confirmStopping(let runs):
            // ADR-002: the app owns the processes, so Quit ends them, but only
            // after the user agreed. Cancel keeps everything running; it also
            // cancels a logout, restart or shutdown, where macOS names only the app.
            guard confirmStopping(liveRuns: runs) else {
                logger.notice("Quit cancelled with \(runs, privacy: .public) live runs")
                return .terminateCancel
            }
            logger.notice("Quit: stopping \(runs, privacy: .public) live runs")
            Task {
                await model.stopAll(mode: .graceful(timeout: .seconds(4), then: .standard))
                await model.projects.flush()
                NSApp.reply(toApplicationShouldTerminate: true)
            }
            return .terminateLater
        }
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
