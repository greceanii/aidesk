import Foundation

/// A note the user wrote about a session's work (phase 08, 08.5): what a
/// task was for, what to check later. User data, stored in SQLite with the
/// time it was written and last changed, never in the terminal stream.
///
/// A note belongs to its session; it can name the task it is about (the
/// sequence of the task's start event) and the event it was written at, so
/// the timeline shows it next to that task.
public struct SessionNote: Identifiable, Hashable, Sendable, Codable {
    public let id: NoteID
    public let sessionID: SessionID
    /// The run the note's task or event belongs to.
    public let runID: RunID?
    /// The start event of the task the note is about.
    public let taskSequence: Int64?
    /// The event the note was written at (the one selected in the timeline).
    public let eventSequence: Int64?
    public private(set) var text: String
    /// When the note was written (UTC; displayed in the system time zone).
    public let createdAt: Date
    public private(set) var updatedAt: Date

    /// The longest note kept: a note is a reminder, not a document.
    public static let maximumLength = 4000

    public init(
        id: NoteID, sessionID: SessionID, runID: RunID? = nil, taskSequence: Int64? = nil,
        eventSequence: Int64? = nil, text: String, createdAt: Date, updatedAt: Date? = nil
    ) {
        self.id = id
        self.sessionID = sessionID
        self.runID = runID
        self.taskSequence = taskSequence
        self.eventSequence = eventSequence
        self.text = Self.cleaned(text)
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? createdAt
    }

    /// The user changed the text.
    public mutating func edit(_ text: String, at date: Date) {
        self.text = Self.cleaned(text)
        updatedAt = date
    }

    /// Without the blank lines and spaces around it, at most `maximumLength` characters.
    public static func cleaned(_ text: String) -> String {
        String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maximumLength))
    }
}

public typealias NoteID = EntityID<SessionNote>

/// A session found by the text of its title or of one of its notes (08.5).
public struct SessionTextMatch: Hashable, Sendable {
    public enum Field: String, Hashable, Sendable {
        case title
        case note
    }

    public let session: SessionID
    public let field: Field
    /// The matched title or note, cut to a line for a list.
    public let text: String

    public init(session: SessionID, field: Field, text: String) {
        self.session = session
        self.field = field
        self.text = text
    }
}

/// The search of titles and notes: every word of the query, in any order,
/// ignoring case and diacritics, as the session popup searches (`SessionSearch`).
public enum TextSearch {
    public static func matches(_ text: String, query: String) -> Bool {
        let words = query.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return false }
        return words.allSatisfy { text.localizedStandardContains($0) }
    }

    /// The first line of a text, at most `limit` characters.
    public static func snippet(_ text: String, limit: Int = 120) -> String {
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        return line.count > limit ? String(line.prefix(limit - 1)) + "…" : line
    }
}
