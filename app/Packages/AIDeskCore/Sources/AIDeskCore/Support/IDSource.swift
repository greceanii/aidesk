import Foundation

/// Makes new identifiers. Injected, so tests get predictable IDs.
public protocol IDSource: Sendable {
    func makeUUID() -> UUID
}

extension IDSource {
    public func makeID<Entity>() -> EntityID<Entity> {
        EntityID(makeUUID())
    }
}

/// Random version 4 UUIDs.
public struct RandomIDSource: IDSource {
    public init() {}

    public func makeUUID() -> UUID {
        UUID()
    }
}
