import AIDeskCore
import Foundation
import Observation

/// Find in Files (Shift+Cmd+F; phase 21, F33, the user's choice A: a popup
/// over the window). The query and its options stay between openings; the
/// search runs off the main actor 250 ms after the last change, in the
/// shown workspace's folder, and a newer query cancels it
/// (`FileContentSearch`: generated and ignored folders, files above 10 MB
/// and binary files skipped, at most 2000 matches).
@MainActor
@Observable
final class FindInFiles {
    var text = ""
    var matchCase = false
    var wholeWords = false
    var regex = false
    /// The result shown and the folder and query it answers.
    private(set) var result = FileContentResult()
    private(set) var resultKey: Key?
    private(set) var problem: String?
    private(set) var isSearching = false
    /// Increased when the field should take the keyboard focus.
    private(set) var focusRequest = 0

    struct Key: Hashable {
        let root: String
        let query: TextQuery
    }

    var query: TextQuery { TextQuery(text, matchCase: matchCase, wholeWords: wholeWords, regex: regex) }

    /// The popup opens: the field takes the focus; a selection on one line
    /// becomes the query.
    func opened(selection: String?) {
        if let selection, !selection.isEmpty, !selection.contains(where: \.isNewline) { text = selection }
        // The files may have changed since: searched again.
        resultKey = nil
        focusRequest += 1
    }

    /// Searches `root` for the current query after a pause in typing;
    /// cancelled with the task that calls it.
    func search(root: String, debounce: Duration = .milliseconds(250)) async {
        let key = Key(root: root, query: query)
        // The result shown already answers it. A cancelled search for
        // another query may have left the flag set: nothing searches now.
        guard key != resultKey else {
            isSearching = false
            return
        }
        guard !key.query.isEmpty else {
            result = FileContentResult()
            problem = nil
            isSearching = false
            resultKey = key
            return
        }
        isSearching = true
        try? await Task.sleep(for: debounce)
        guard !Task.isCancelled else { return }
        let worker = Task.detached(priority: .userInitiated) { () -> Result<FileContentResult, TextSearchProblem> in
            do throws(TextSearchProblem) {
                var found = try FileContentSearch.search(
                    root: key.root, query: key.query, isCancelled: { Task.isCancelled })
                found.matches.sort { ($0.path, $0.line) < ($1.path, $1.line) }
                return .success(found)
            } catch {
                return .failure(error)
            }
        }
        let outcome = await withTaskCancellationHandler {
            await worker.value
        } onCancel: {
            worker.cancel()
        }
        guard !Task.isCancelled else { return }
        switch outcome {
        case .success(let found):
            result = found
            problem = nil
        case .failure(let error):
            result = FileContentResult()
            problem = error.description
        }
        resultKey = key
        isSearching = false
    }

    /// "23 matches in 6 files", with the limit when the search stopped there.
    var summary: String {
        if let problem { return problem }
        if text.isEmpty { return "Type to search the files" }
        if resultKey?.query != query { return "Searching…" }
        if result.matchCount == 0 { return isSearching ? "Searching…" : "No matches" }
        let matches = result.matchCount == 1 ? "1 match" : "\(result.matchCount) matches"
        let files = result.filesWithMatches == 1 ? "1 file" : "\(result.filesWithMatches) files"
        return result.isCapped ? "The first \(matches) in \(files)" : "\(matches) in \(files)"
    }

    /// The results by file, in the order of the paths.
    var groups: [Group] {
        var groups: [Group] = []
        for match in result.matches {
            if groups.last?.path == match.path {
                groups[groups.count - 1].matches.append(match)
            } else {
                groups.append(Group(path: match.path, matches: [match]))
            }
        }
        return groups
    }

    struct Group: Identifiable {
        let path: String
        var matches: [FileContentMatch]
        var id: String { path }
        var name: String { (path as NSString).lastPathComponent }
        var folder: String { (path as NSString).deletingLastPathComponent }
    }
}
