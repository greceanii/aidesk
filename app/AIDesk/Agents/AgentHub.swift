import AIDeskCore
import Foundation
import OSLog

/// The app's side of the agent events (phase 04, ADR-005): the event socket,
/// the hook command's path and what was refused.
///
/// A hook message arrives on a background queue, is parsed there and handed
/// to the main actor in arrival order. `AppModel` then checks that its
/// SessionID / RunID pair names a run of this launch that is alive and of the
/// same provider, and gives it to the session; anything else is refused and
/// counted here, never shown as a status.
@MainActor
final class AgentHub {
    let adapters: AgentAdapters
    /// Set while the socket listens and the hook command is in the bundle.
    private(set) var endpoint: HookEndpoint?
    /// Why there is no endpoint: shown with an unknown status.
    private(set) var problem: String?
    /// Messages given to sessions, and refused ones with the last reason.
    private(set) var accepted = 0
    private(set) var refused = 0
    private(set) var lastRefusal: String?
    /// Called on the main actor for every message that parsed.
    var onMessage: ((HookMessage) -> Void)?

    private var server: EventSocketServer?
    private let logger = Logger(subsystem: AppModel.bundleIdentifier, category: "agent-events")

    init(adapters: AgentAdapters = AgentAdapters()) {
        self.adapters = adapters
        problem = "agent events are off for this launch"
    }

    /// The hook command inside the app bundle (`Contents/MacOS/aidesk-hook`),
    /// next to the app's executable.
    static var bundledHookCommand: String? {
        guard let executable = Bundle.main.executableURL else { return nil }
        let hook = executable.deletingLastPathComponent().appending(path: "aidesk-hook").path(percentEncoded: false)
        return FileManager.default.isExecutableFile(atPath: hook) ? hook : nil
    }

    /// Starts listening under `root` (the app's data directory). Without a
    /// hook command or a socket, sessions start without hooks and say why.
    func start(root: URL, hookCommand: String? = AgentHub.bundledHookCommand) {
        guard server == nil else { return }
        guard let hookCommand, FileManager.default.isExecutableFile(atPath: hookCommand) else {
            problem = "the hook command is missing from the app bundle (\(Bundle.main.bundlePath))"
            logger.error("no aidesk-hook in the bundle; agent statuses come from terminal signals only")
            return
        }
        do throws(EventSocketServer.Problem) {
            let path = try EventSocketLocation.path(root: root)
            let server = EventSocketServer(path: path) { [weak self] line in
                let message = Result { () throws(HookMessage.Problem) in try HookMessage.parse(line) }
                // The main queue keeps the arrival order; a Task would not promise it.
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self?.receive(message) }
                }
            }
            // Out of descriptors: hook commands time out silently, so it is
            // counted and shown with the refusals.
            server.onAcceptFailure = { [weak self] reason in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self?.refuse("the event socket: \(reason)") }
                }
            }
            try server.start()
            self.server = server
            endpoint = HookEndpoint(command: hookCommand, socket: path)
            problem = nil
            logger.notice("agent events: listening on \(path, privacy: .public)")
        } catch {
            problem = "the event socket failed: \(error.description)"
            logger.error("agent events: \(error.description, privacy: .public)")
        }
    }

    /// Stops listening and removes the socket file (Quit).
    func stop() {
        server?.stop()
        server = nil
        endpoint = nil
        problem = "agent events stopped"
    }

    func refuse(_ reason: String) {
        refused += 1
        lastRefusal = reason
        logger.notice("agent event refused: \(reason, privacy: .public)")
    }

    func countAccepted() {
        accepted += 1
    }

    private func receive(_ message: Result<HookMessage, HookMessage.Problem>) {
        switch message {
        case .success(let message): onMessage?(message)
        case .failure(let problem): refuse("not a hook message (\(problem))")
        }
    }
}
