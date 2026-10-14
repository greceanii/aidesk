import AIDeskCore
import AppKit
import OSLog

/// App lifecycle: launch, Quit and the routing of key presses to terminals.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    private var keyMonitor: Any?
    private let logger = Logger(subsystem: AppModel.bundleIdentifier, category: "lifecycle")

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.logLaunchDiagnostics()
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

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        switch QuitPolicy.decide(liveRuns: model.liveRunCount) {
        case .quitNow:
            return .terminateNow
        case .confirmStopping(let runs):
            // The confirmation and the stop of the runs come with the runtime
            // (phase 02, ADR-002). Until then Quit is refused rather than
            // ending live runs silently.
            logger.error("Quit refused: \(runs, privacy: .public) live runs and no stop confirmation yet")
            return .terminateCancel
        }
    }
}
