import AIDeskCore
import Foundation
import GRDB

/// Test data for the scale of `PERFORMANCE.md` P-A: projects with sessions,
/// one finished run and a few events each, no recordings. Used by the store
/// tests and by the app's launch measurement (`--seed-store`), always in a
/// directory of their own, never the user's database.
public enum StoreSeed {
    public struct Seeded: Hashable, Sendable {
        public var projects: Int
        public var sessions: Int
        public var eventsPerSession: Int
    }

    /// Writes `projects` × `sessionsPerProject` sessions in one transaction.
    /// - Parameter root: the projects' folders are `<root>/project-NN`
    ///   (not created).
    @discardableResult
    public static func fill(
        _ store: SQLiteSessionStore, projects: Int, sessionsPerProject: Int, eventsPerSession: Int = 6,
        root: String = "/private/tmp/aidesk-seed", ids: any IDSource = RandomIDSource(),
        time: any TimeSource = SystemTimeSource()
    ) async throws -> Seeded {
        let now = time.now().wall
        let providers: [SessionProvider] = [.claude, .codex, .shell]
        try await store.pool.write { db in
            for number in 1...max(1, projects) {
                let created = now.addingTimeInterval(-Double(projects - number) * 3600)
                let path = "\(root)/project-\(String(format: "%02d", number)) проект"
                let project = Project(
                    id: ids.makeID(), name: "Project \(String(format: "%02d", number)) — проект", rootPath: path,
                    group: number.isMultiple(of: 5) ? "Clients" : nil, isFavorite: number <= 3, sortOrder: number,
                    createdAt: created, lastOpenedAt: number == 1 ? now : nil)
                try ProjectRow(project).insert(db)
                let workspace = Workspace(
                    id: ids.makeID(), projectID: project.id, kind: .shared, workingDirectory: path)
                try WorkspaceRow(workspace).insert(db)
                for index in 1...max(1, sessionsPerProject) {
                    let started = created.addingTimeInterval(Double(index) * 60)
                    var session = Session(
                        id: ids.makeID(), projectID: project.id, workspaceID: workspace.id,
                        provider: providers[index % providers.count], title: "Task \(number)-\(index) задача",
                        createdAt: started)
                    session.presentation.visibility =
                        index <= 4 ? .visible : index.isMultiple(of: 3) ? .archived : .hidden
                    if session.presentation.visibility == .archived {
                        session.archivedAt = started.addingTimeInterval(600)
                    }
                    if session.provider == .claude {
                        session.providerSessionRef = ProviderSessionRef(
                            provider: .claude, value: ids.makeUUID().uuidString.lowercased())
                    }
                    try SessionRow(session).insert(db)
                    var run = Run(
                        id: ids.makeID(), sessionID: session.id, startedAt: started, workingDirectory: path,
                        size: TerminalSize(columns: 120, rows: 40))
                    try run.lifecycle.apply(.launchRequested)
                    try run.lifecycle.apply(
                        .started(ProcessIdentity(pid: 1000 + Int32(index), startTimeMicroseconds: 1)))
                    try run.lifecycle.apply(.exited(code: 0))
                    run.endedAt = started.addingTimeInterval(300)
                    run.providerSessionRef = session.providerSessionRef
                    try RunRow(run).insert(db)
                    for sequence in 1...max(1, eventsPerSession) {
                        let event = SessionEvent(
                            id: ids.makeID(), sessionID: session.id, runID: run.id, sequence: Int64(sequence),
                            kind: sequence == 1 ? .runStarted : .agentStateReported,
                            occurredAt: started.addingTimeInterval(Double(sequence)),
                            receivedAt: started.addingTimeInterval(Double(sequence)), source: .runtime,
                            confidence: .confirmed, metadata: ["seed": "\(sequence)"])
                        try EventRow(event).insert(db)
                    }
                }
            }
        }
        return Seeded(
            projects: max(1, projects), sessions: max(1, projects) * max(1, sessionsPerProject),
            eventsPerSession: max(1, eventsPerSession))
    }
}
