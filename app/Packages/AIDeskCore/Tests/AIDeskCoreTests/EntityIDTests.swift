import AIDeskCore
import AIDeskTestSupport
import Foundation
import Testing

struct EntityIDTests {
    @Test func textFormRoundTrips() throws {
        let id: SessionID = SequentialIDSource().makeID()
        #expect(id.description == "00000000-0000-0000-0000-000000000001")
        #expect(SessionID(id.description) == id)
        #expect(SessionID(id.description.lowercased()) == id)
    }

    @Test func rejectsTextThatIsNotAUUID() {
        #expect(SessionID("session-1") == nil)
        #expect(RunID("") == nil)
    }

    @Test func encodesAsAPlainString() throws {
        let id: RunID = SequentialIDSource().makeID()
        let data = try JSONEncoder().encode(id)
        #expect(String(decoding: data, as: UTF8.self) == "\"00000000-0000-0000-0000-000000000001\"")
        #expect(try JSONDecoder().decode(RunID.self, from: data) == id)
    }

    @Test func decodingRejectsAnInvalidValue() {
        let data = Data("\"not-a-uuid\"".utf8)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(RunID.self, from: data) }
    }

    @Test func sequentialSourceGivesDistinctIDsInOrder() {
        let source = SequentialIDSource()
        let first: ProjectID = source.makeID()
        let second: ProjectID = source.makeID()
        #expect(first != second)
        #expect(second.description.hasSuffix("000000000002"))
    }

    @Test func runIdentityNamesSessionAndRun() throws {
        let source = SequentialIDSource()
        let identity = RunIdentity(session: source.makeID(), run: source.makeID())
        let decoded = try JSONDecoder().decode(RunIdentity.self, from: JSONEncoder().encode(identity))
        #expect(decoded == identity)
        #expect(identity.session.uuid != identity.run.uuid)
    }
}
