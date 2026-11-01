import Foundation

/// One event from the hook command `aidesk-hook` (ADR-005): one JSON line on
/// the app's event socket.
///
/// The CLI runs `"$AIDESK_HOOK" <provider> <Event>` with the hook's JSON on
/// stdin. The hook command adds the run's IDs from its environment
/// (`AIDESK_SESSION_ID`, `AIDESK_RUN_ID`), keeps only the short fields in
/// `payloadFields`, never the prompt, the reply or a tool's input, and sends:
///
///     {"v":1,"id":"<uuid>","session":"<uuid>","run":"<uuid>","provider":"claude",
///      "event":"Stop","sentAt":1760000000.25,"fields":{"session_id":"…"}}
///
/// The app checks the line again here, so a hook command of another version
/// cannot bring in more than this.
public struct HookMessage: Hashable, Sendable {
    public static let version = 1
    /// A message is a few hundred bytes; anything longer is not one.
    public static let maximumLineBytes = 64 * 1024
    /// The payload fields kept, each cut to `maximumFieldLength`. They name
    /// what happened, never what was said; the hook command keeps the same
    /// ones (`HookWire`).
    public static let payloadFields = HookWire.payloadFields
    public static let maximumFieldLength = HookWire.maximumFieldLength

    /// New for every run of the hook command: a message delivered twice is a duplicate.
    public let id: UUID
    public let run: RunIdentity
    public let provider: SessionProvider
    /// The event the app configured, such as `Stop`.
    public let event: String
    /// When the hook command ran, by the Mac's clock.
    public let sentAt: Date
    public let fields: [String: String]

    public init(
        id: UUID, run: RunIdentity, provider: SessionProvider, event: String, sentAt: Date,
        fields: [String: String] = [:]
    ) {
        self.id = id
        self.run = run
        self.provider = provider
        self.event = event
        self.sentAt = sentAt
        self.fields = Self.allowed(fields)
    }

    public enum Problem: Error, Hashable, Sendable {
        case tooLong
        case notAMessage
        case unsupportedVersion(Int)
        /// The hook ran outside an AIDesk run: no or invalid IDs.
        case missingRun
        case unknownProvider(String)
        case invalidEvent(String)
        /// A time no hook command could have read from the Mac's clock (SEC-02).
        case implausibleTime
    }

    /// The times a report can hold: outside them it is forged, and a date
    /// far enough away cannot even be written to the database (SEC-02).
    public static let plausibleTimes: ClosedRange<TimeInterval> = 946_684_800...4_102_444_800  // 2000 to 2100
    /// How far ahead of the arrival a hook's own time may be: a hook command
    /// runs on this Mac, so only a change of the clock explains any of it.
    public static let futureTolerance: TimeInterval = 60

    /// This message for the order of reports: a time ahead of its arrival
    /// counts as the arrival. It would otherwise make every real report older
    /// and so stale until the app restarts (SEC-07).
    public func arrived(at now: Date) -> HookMessage {
        guard sentAt.timeIntervalSince(now) > Self.futureTolerance else { return self }
        return HookMessage(id: id, run: run, provider: provider, event: event, sentAt: now, fields: fields)
    }

    public static func parse(_ line: Data) throws(Problem) -> HookMessage {
        guard line.count <= maximumLineBytes else { throw .tooLong }
        let wire: Wire
        do {
            wire = try JSONDecoder().decode(Wire.self, from: line)
        } catch {
            throw .notAMessage
        }
        guard wire.v == version else { throw .unsupportedVersion(wire.v) }
        guard let session = SessionID(wire.session), let run = RunID(wire.run), let id = UUID(uuidString: wire.id)
        else { throw .missingRun }
        guard let provider = SessionProvider(rawValue: wire.provider) else { throw .unknownProvider(wire.provider) }
        guard isEventName(wire.event) else { throw .invalidEvent(String(wire.event.prefix(40))) }
        guard plausibleTimes.contains(wire.sentAt) else { throw .implausibleTime }
        return HookMessage(
            id: id, run: RunIdentity(session: session, run: run), provider: provider, event: wire.event,
            sentAt: Date(timeIntervalSince1970: wire.sentAt), fields: wire.fields ?? [:])
    }

    /// The line the hook command sends, without the newline. Tests and the
    /// fixtures use it to play the hook command.
    public func encoded() -> Data {
        let wire = Wire(
            v: Self.version, id: id.uuidString, session: run.session.description, run: run.run.description,
            provider: provider.rawValue, event: event, sentAt: sentAt.timeIntervalSince1970, fields: fields)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return (try? encoder.encode(wire)) ?? Data()
    }

    /// Letters only, as the hook events are named (`Stop`, `PermissionRequest`).
    static func isEventName(_ text: String) -> Bool {
        !text.isEmpty && text.count <= 40 && text.unicodeScalars.allSatisfy { $0.isASCII && $0.properties.isAlphabetic }
    }

    private static func allowed(_ fields: [String: String]) -> [String: String] {
        fields.filter { payloadFields.contains($0.key) }.mapValues { String($0.prefix(maximumFieldLength)) }
    }

    private struct Wire: Codable {
        let v: Int
        let id: String
        let session: String
        let run: String
        let provider: String
        let event: String
        let sentAt: Double
        let fields: [String: String]?
    }
}
