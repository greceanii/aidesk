import Foundation

/// A stable identifier of one kind of entity.
///
/// `Entity` is only a label: `EntityID<Session>` and `EntityID<Run>` are
/// different types, so the compiler rejects a run ID where a session ID is
/// expected. The value is a UUID that never changes, so renaming a project or
/// a session does not break the link to its history (`DATA-MODEL.md`).
///
/// It is encoded as a plain UUID string, the same text the runtime puts into
/// `AIDESK_SESSION_ID` / `AIDESK_RUN_ID`.
public struct EntityID<Entity>: Hashable, Sendable, Codable, CustomStringConvertible {
    public let uuid: UUID

    public init(_ uuid: UUID) {
        self.uuid = uuid
    }

    /// Parses the text form; returns nil for anything that is not a UUID.
    public init?(_ text: String) {
        guard let uuid = UUID(uuidString: text) else { return nil }
        self.uuid = uuid
    }

    public var description: String { uuid.uuidString }

    public init(from decoder: any Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let uuid = UUID(uuidString: text) else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "not a UUID: \(text)"))
        }
        self.uuid = uuid
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(uuid.uuidString)
    }
}

public typealias ProjectID = EntityID<Project>
public typealias WorkspaceID = EntityID<Workspace>
public typealias SessionID = EntityID<Session>
public typealias RunID = EntityID<Run>
public typealias SessionEventID = EntityID<SessionEvent>

/// The pair that names one launch. Events from hooks are accepted only for a
/// pair that exists and whose run is alive (ADR-005).
public struct RunIdentity: Hashable, Sendable, Codable {
    public let session: SessionID
    public let run: RunID

    public init(session: SessionID, run: RunID) {
        self.session = session
        self.run = run
    }
}

/// A session reference that belongs to the agent CLI, not to AIDesk.
///
/// It is used for provider resume (`claude --resume <id>`, `codex resume <id>`,
/// ADR-002) and is saved only when it was obtained through a verified
/// mechanism. It is never the app's own `SessionID`.
public struct ProviderSessionRef: Hashable, Sendable, Codable {
    public let provider: SessionProvider
    public let value: String

    public init(provider: SessionProvider, value: String) {
        self.provider = provider
        self.value = value
    }
}
