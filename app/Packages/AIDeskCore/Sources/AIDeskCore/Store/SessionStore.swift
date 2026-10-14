/// Durable metadata and the event log (SQLite, phase 05; wrapper — ADR-004).
///
/// Never stores the full environment, tokens or raw terminal input. The
/// database location comes from `AppPaths`, so tests use a temporary one.
public protocol SessionStore: Sendable {
    func projects() async throws -> [Project]
    func workspaces(of project: ProjectID) async throws -> [Workspace]
    func sessions(of project: ProjectID) async throws -> [Session]
    func runs(of session: SessionID) async throws -> [Run]

    func save(_ project: Project) async throws
    func save(_ workspace: Workspace) async throws
    func save(_ session: Session) async throws
    func save(_ run: Run) async throws

    /// Appends events in one transaction; sequence numbers must be new.
    func append(_ events: [SessionEvent]) async throws

    /// Events of a session with a sequence greater than `sequence`, oldest first.
    func events(of session: SessionID, after sequence: Int64?, limit: Int) async throws -> [SessionEvent]
}
