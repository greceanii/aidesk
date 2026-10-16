import AIDeskCore
import OSLog

/// The one ordered write queue of the app's store (phase 05, "writer
/// ownership" of `DATA-MODEL.md`).
///
/// Every write of the projects, sessions, runs, events and recordings goes
/// through here: each waits for the one before, so a session is never
/// written before its project, nor an event before its session. Each write is
/// one short transaction of the store; the store itself serializes them too
/// (one writer of the database pool). A failed write is reported, never
/// retried silently, and the later writes still run.
@MainActor
final class StoreWriter {
    let store: any SessionStore
    /// Writes queued or running; Quit waits for them.
    private(set) var pending = 0
    /// A write failed: what the window shows.
    var onProblem: ((String) -> Void)?
    private var last: Task<Void, Never>?
    private let logger = Logger(subsystem: AppModel.bundleIdentifier, category: "store")

    init(store: any SessionStore) {
        self.store = store
    }

    var isWriting: Bool { pending > 0 }

    /// Queues a write after every write queued before it.
    func enqueue(_ what: String, _ write: @escaping @Sendable (any SessionStore) async throws -> Void) {
        let previous = last
        let store = store
        pending += 1
        last = Task { [weak self] in
            await previous?.value
            do {
                try await write(store)
            } catch {
                self?.logger.error(
                    "\(what, privacy: .public) not saved: \(String(describing: error), privacy: .public)")
                self?.onProblem?("\(what.prefix(1).uppercased() + what.dropFirst()) could not be saved: \(error)")
            }
            self?.pending -= 1
        }
    }

    /// Waits until every write queued so far has run (tests, Quit).
    func flush() async {
        await last?.value
    }
}
