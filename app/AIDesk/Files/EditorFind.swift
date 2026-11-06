import AIDeskCore
import AppKit
import Observation

/// The find bar of one open file (phase 21, F33; the user's choice A): the
/// text, Aa (match case), W (whole words) and .* (a regular expression),
/// the matches marked in the text and "2 of 3".
///
/// The matches are found off the main actor, a moment after the text or the
/// query changes, and only while the bar is shown; at most
/// `TextFind.limit` are marked. Nothing is replaced in this phase.
@MainActor
@Observable
final class EditorFind {
    enum Command {
        case show
        case next
        case previous
        case useSelection
    }

    private(set) var isShown = false
    var text = ""
    var matchCase = false
    var wholeWords = false
    var regex = false
    private(set) var matches: [NSRange] = []
    /// The match shown; nil once the caret moved elsewhere.
    private(set) var current: Int?
    /// The regular expression could not be read.
    private(set) var problem: String?
    /// Increased when the field should take the keyboard focus.
    private(set) var focusRequest = 0
    /// Increased when the marks in the text change.
    private(set) var drawRevision = 0
    /// Where the caret is, from the text view, without redrawing anything.
    @ObservationIgnored var caret = 0
    /// The query the matches were found for: a new one shows its first match.
    @ObservationIgnored private var foundQuery: TextQuery?

    var query: TextQuery { TextQuery(text, matchCase: matchCase, wholeWords: wholeWords, regex: regex) }

    /// "2 of 3", "3 matches", "No matches"; empty without a query.
    var counter: String {
        if problem != nil { return "Invalid pattern" }
        if text.isEmpty { return "" }
        if matches.isEmpty { return "No matches" }
        let total = matches.count >= TextFind.limit ? "\(TextFind.limit)+" : "\(matches.count)"
        if let current { return "\(current + 1) of \(total)" }
        return matches.count == 1 ? "1 match" : "\(total) matches"
    }

    /// Shows the bar with the focus in its field; a selection on one line
    /// becomes the text to find.
    func show(selection: String?) {
        if let selection, !selection.isEmpty, !selection.contains(where: \.isNewline) { text = selection }
        isShown = true
        focusRequest += 1
    }

    func hide() {
        isShown = false
        matches = []
        current = nil
        problem = nil
        foundQuery = nil
        drawRevision += 1
    }

    /// Finds the matches of the query in `text`. A new query selects its
    /// first match from the caret on; an edit of the text only marks again.
    func refresh(in text: String) async -> NSRange? {
        let query = self.query
        guard isShown, !query.isEmpty else {
            if !matches.isEmpty || problem != nil || current != nil {
                matches = []
                current = nil
                problem = nil
                drawRevision += 1
            }
            foundQuery = query
            return nil
        }
        let found = await Task.detached(priority: .userInitiated) { () -> Result<[NSRange], TextSearchProblem> in
            do throws(TextSearchProblem) {
                return .success(try TextFind.ranges(in: text, query: query))
            } catch {
                return .failure(error)
            }
        }.value
        guard !Task.isCancelled, query == self.query else { return nil }
        let isNewQuery = foundQuery != query
        foundQuery = query
        switch found {
        case .success(let ranges):
            problem = nil
            matches = ranges
        case .failure(let error):
            problem = error.description
            matches = []
        }
        if isNewQuery {
            current = TextFind.next(after: caret, in: matches)
        } else if let shown = current, shown >= matches.count {
            current = nil
        }
        drawRevision += 1
        return isNewQuery ? current.map { matches[$0] } : nil
    }

    /// The next or the previous match, wrapping around; from the caret
    /// when no match is shown.
    func step(forward: Bool) -> NSRange? {
        guard !matches.isEmpty else { return nil }
        let index: Int
        if let current {
            index = (current + (forward ? 1 : -1) + matches.count) % matches.count
        } else if forward {
            index = TextFind.next(after: caret, in: matches) ?? 0
        } else {
            index = matches.lastIndex { $0.location < caret } ?? matches.count - 1
        }
        current = index
        drawRevision += 1
        return matches[index]
    }

    /// The selection moved: a match still selected stays the current one.
    func selectionChanged(_ selection: NSRange) {
        caret = selection.location
        guard let shown = current, shown < matches.count, matches[shown] != selection else { return }
        current = nil
        drawRevision += 1
    }
}
