import Darwin
import Foundation

/// What the user searches for (phase 21, F33): the text and the three
/// options of the find bar and Find in Files — Match Case, Words, Regex.
public struct TextQuery: Hashable, Sendable {
    public var text: String
    public var matchCase: Bool
    public var wholeWords: Bool
    public var regex: Bool

    public init(_ text: String, matchCase: Bool = false, wholeWords: Bool = false, regex: Bool = false) {
        self.text = text
        self.matchCase = matchCase
        self.wholeWords = wholeWords
        self.regex = regex
    }

    public var isEmpty: Bool { text.isEmpty }

    /// The expression that finds the query; a regex the user typed that does
    /// not compile is the problem, in words.
    public func expression() throws(TextSearchProblem) -> NSRegularExpression {
        var pattern = regex ? text : NSRegularExpression.escapedPattern(for: text)
        if wholeWords { pattern = "\\b(?:" + pattern + ")\\b" }
        var options: NSRegularExpression.Options = [.anchorsMatchLines]
        if !matchCase { options.insert(.caseInsensitive) }
        do {
            return try NSRegularExpression(pattern: pattern, options: options)
        } catch {
            throw .invalidRegex
        }
    }
}

public enum TextSearchProblem: Error, Hashable, Sendable, CustomStringConvertible {
    case invalidRegex

    public var description: String {
        switch self {
        case .invalidRegex: "Not a valid regular expression"
        }
    }
}

/// Matches in one text: the find bar's (Cmd+F).
public enum TextFind {
    /// The most matches marked in one file.
    public static let limit = 10_000

    /// The ranges (UTF-16, as `NSString`) of the matches, in order; empty
    /// matches (a regex like `a*`) are left out.
    public static func ranges(in text: String, query: TextQuery, limit: Int = limit) throws(TextSearchProblem)
        -> [NSRange]
    {
        guard !query.isEmpty else { return [] }
        let expression = try query.expression()
        var result: [NSRange] = []
        let whole = NSRange(location: 0, length: (text as NSString).length)
        expression.enumerateMatches(in: text, options: [], range: whole) { match, _, stop in
            guard let range = match?.range, range.length > 0 else { return }
            result.append(range)
            if result.count >= limit { stop.pointee = true }
        }
        return result
    }

    /// The match to show after `location` (the caret): the first that starts
    /// at or after it, or the first one, wrapping around.
    public static func next(after location: Int, in ranges: [NSRange]) -> Int? {
        guard !ranges.isEmpty else { return nil }
        return ranges.firstIndex { $0.location >= location } ?? 0
    }
}

/// One line with a match, for Find in Files.
public struct FileContentMatch: Hashable, Sendable, Identifiable {
    /// The file, relative to the searched folder.
    public let path: String
    /// 1-based.
    public let line: Int
    /// The line's text, at most `FileContentSearch.lineLimit` characters, tabs
    /// kept. A longer line whose first match lies past the limit shows the
    /// part around that match, after "…".
    public let text: String
    /// The matches in `text` (UTF-16).
    public let ranges: [NSRange]
    /// The matches in the whole line (UTF-16): where opening the result
    /// selects, also past the part `text` shows.
    public let lineRanges: [NSRange]

    public init(path: String, line: Int, text: String, ranges: [NSRange], lineRanges: [NSRange]) {
        self.path = path
        self.line = line
        self.text = text
        self.ranges = ranges
        self.lineRanges = lineRanges
    }

    public var id: String { "\(path):\(line)" }
}

/// What Find in Files found, and what it left out.
public struct FileContentResult: Hashable, Sendable {
    public var matches: [FileContentMatch] = []
    /// Matches counted, at most `limit`; a line may hold several.
    public var matchCount = 0
    public var filesSearched = 0
    public var filesWithMatches = 0
    /// The search stopped at the limit.
    public var isCapped = false
    public var skippedLarge = 0
    public var skippedBinary = 0
    public var unreadable = 0

    public init() {}
}

/// Find in Files (Shift+Cmd+F) over one folder: off the main thread, stopped
/// by `isCancelled`, without generated folders (`GeneratedFolders`), Git's
/// ignored files (`GitIgnoreRules`), files above `maximumFileBytes` and
/// binary ones; at `limit` matches it stops.
public enum FileContentSearch {
    public static let limit = 2000
    public static let maximumFileBytes: Int64 = 10 * 1024 * 1024
    public static let lineLimit = 300

    public static func search(
        root: String, query: TextQuery, limit: Int = limit, maximumFileBytes: Int64 = maximumFileBytes,
        isCancelled: () -> Bool = { false }
    ) throws(TextSearchProblem) -> FileContentResult {
        var result = FileContentResult()
        guard !query.isEmpty else { return result }
        let expression = try query.expression()
        var pending: [(relative: String, rules: GitIgnoreRules)] = [("", GitIgnoreRules())]
        walk: while let (relative, inherited) = pending.popLast() {
            if isCancelled() { break }
            let directory = relative.isEmpty ? root : LocalFileWorkspace.join(root, relative)
            let rules = inherited.adding(contentsOf: LocalFileWorkspace.join(directory, ".gitignore"), base: relative)
            guard let stream = opendir(directory) else {
                result.unreadable += 1
                continue
            }
            var files: [String] = []
            var folders: [String] = []
            while let record = readdir(stream) {
                let length = Int(record.pointee.d_namlen)
                let name = withUnsafeBytes(of: record.pointee.d_name) {
                    String(decoding: $0.prefix(length), as: UTF8.self)
                }
                if name == "." || name == ".." || name == ".DS_Store" { continue }
                let path = relative.isEmpty ? name : relative + "/" + name
                switch Int32(record.pointee.d_type) {
                case DT_DIR:
                    if !GeneratedFolders.contains(name), !rules.ignores(path, isDirectory: true) {
                        folders.append(path)
                    }
                case DT_REG:
                    if !rules.ignores(path, isDirectory: false) { files.append(path) }
                default:
                    // Links are not followed: a link cannot make the walk loop or leave the folder.
                    break
                }
            }
            closedir(stream)
            for path in files.sorted() {
                if isCancelled() { break walk }
                search(
                    file: path, root: root, expression: expression, limit: limit, maximumFileBytes: maximumFileBytes,
                    into: &result)
                if result.isCapped { break walk }
            }
            // Popped from the end: the first folder in name order goes first.
            for folder in folders.sorted().reversed() { pending.append((folder, rules)) }
        }
        return result
    }

    private static func search(
        file relative: String, root: String, expression: NSRegularExpression, limit: Int, maximumFileBytes: Int64,
        into result: inout FileContentResult
    ) {
        let path = LocalFileWorkspace.join(root, relative)
        var info = stat()
        guard stat(path, &info) == 0 else {
            result.unreadable += 1
            return
        }
        guard Int64(info.st_size) <= maximumFileBytes else {
            result.skippedLarge += 1
            return
        }
        guard let data = FileManager.default.contents(atPath: path) else {
            result.unreadable += 1
            return
        }
        // A NUL byte early in the file: binary.
        if data.prefix(8000).contains(0) {
            result.skippedBinary += 1
            return
        }
        result.filesSearched += 1
        let text = String(decoding: data, as: UTF8.self)
        let string = text as NSString
        var lineStarts: [Int] = [0]
        var lineMatches: [Int: [NSRange]] = [:]
        var order: [Int] = []
        var found = false
        expression.enumerateMatches(in: text, options: [], range: NSRange(location: 0, length: string.length)) {
            match, _, stop in
            guard let range = match?.range, range.length > 0 else { return }
            let line = lineNumber(of: range.location, in: string, starts: &lineStarts)
            if lineMatches[line] == nil { order.append(line) }
            lineMatches[line, default: []].append(range)
            found = true
            result.matchCount += 1
            if result.matchCount >= limit {
                result.isCapped = true
                stop.pointee = true
            }
        }
        guard found else { return }
        result.filesWithMatches += 1
        for line in order {
            let start = lineStarts[line - 1]
            var end = start
            while end < string.length, string.character(at: end) != 0x0A, string.character(at: end) != 0x0D { end += 1 }
            let lineRanges = (lineMatches[line] ?? []).map { NSRange(location: $0.location - start, length: $0.length) }
            let part = shownPart(of: NSRange(location: start, length: end - start), in: string, first: lineRanges.first)
            let shownLength = (part.text as NSString).length
            let ranges = lineRanges.compactMap { range -> NSRange? in
                guard range.location >= part.from else { return nil }
                let location = range.location - part.from + part.prefix
                guard location < shownLength else { return nil }
                return NSRange(location: location, length: min(range.length, shownLength - location))
            }
            result.matches.append(
                FileContentMatch(path: relative, line: line, text: part.text, ranges: ranges, lineRanges: lineRanges))
        }
    }

    /// Characters shown before a match that lies past the limit.
    static let contextBeforeMatch = 40

    /// The text a result shows of `line`: at most `lineLimit` characters, from
    /// the start, or when the first match ends past them, from a little
    /// before it after "…": the line's text from `from` on, after `prefix`
    /// UTF-16 units of that mark.
    private static func shownPart(of line: NSRange, in string: NSString, first: NSRange?)
        -> (text: String, from: Int, prefix: Int)
    {
        guard line.length > lineLimit else { return (string.substring(with: line), 0, 0) }
        var from = 0
        if let first, NSMaxRange(first) > lineLimit {
            let wanted = line.location + max(0, first.location - contextBeforeMatch)
            // Not inside a character made of several UTF-16 units.
            from = string.rangeOfComposedCharacterSequence(at: wanted).location - line.location
        }
        let length = min(lineLimit, line.length - from)
        let text = string.substring(with: NSRange(location: line.location + from, length: length))
        guard from > 0 else { return (text, 0, 0) }
        return ("…" + text, from, 1)
    }

    /// The 1-based line of `offset`, extending the known line starts as far as needed.
    private static func lineNumber(of offset: Int, in string: NSString, starts: inout [Int]) -> Int {
        var scan = starts.last ?? 0
        if offset >= scan {
            while scan < string.length, scan < offset {
                let character = string.character(at: scan)
                scan += 1
                if character == 0x0A
                    || (character == 0x0D && (scan >= string.length || string.character(at: scan) != 0x0A))
                {
                    if scan <= offset { starts.append(scan) }
                }
            }
        }
        // The last start at or before the offset.
        var low = 0
        var high = starts.count - 1
        while low < high {
            let middle = (low + high + 1) / 2
            if starts[middle] <= offset { low = middle } else { high = middle - 1 }
        }
        return low + 1
    }
}

/// The patterns of `.gitignore` files met on the way down, read as Git does
/// for the common cases: a name or a glob matches in any folder below the
/// file, a pattern with a slash matches from the file's folder, a trailing
/// slash matches only folders, `!` takes a file back. Nothing is run.
public struct GitIgnoreRules: Sendable {
    struct Rule: Sendable {
        let pattern: String
        /// The folder of the `.gitignore`, relative to the searched root.
        let base: String
        let anchored: Bool
        let directoryOnly: Bool
        let negated: Bool
    }

    private var rules: [Rule] = []

    public init() {}

    /// These rules and those of the file at `path`, if there is one.
    public func adding(contentsOf path: String, base: String) -> GitIgnoreRules {
        guard let data = FileManager.default.contents(atPath: path), data.count < 1_000_000 else { return self }
        return adding(String(decoding: data, as: UTF8.self), base: base)
    }

    public func adding(_ text: String, base: String) -> GitIgnoreRules {
        var copy = self
        for raw in text.split(whereSeparator: \.isNewline) {
            var line = String(raw)
            while line.hasSuffix(" ") && !line.hasSuffix("\\ ") { line.removeLast() }
            guard !line.isEmpty, !line.hasPrefix("#") else { continue }
            var negated = false
            if line.hasPrefix("!") {
                negated = true
                line.removeFirst()
            }
            var directoryOnly = false
            if line.hasSuffix("/") {
                directoryOnly = true
                line.removeLast()
            }
            let anchored = line.contains("/")
            if line.hasPrefix("/") { line.removeFirst() }
            // `**/name` is a name in any folder; `**/dir/name` keeps its `**`
            // and is matched as a path (`match`), at any depth.
            if line.hasPrefix("**/"), !line.dropFirst(3).contains("/") {
                line.removeFirst(3)
                copy.rules.append(
                    Rule(pattern: line, base: base, anchored: false, directoryOnly: directoryOnly, negated: negated))
                continue
            }
            guard !line.isEmpty else { continue }
            copy.rules.append(
                Rule(pattern: line, base: base, anchored: anchored, directoryOnly: directoryOnly, negated: negated))
        }
        return copy
    }

    /// Whether `path` (relative to the searched root) is ignored; the last
    /// rule that matches decides.
    public func ignores(_ path: String, isDirectory: Bool) -> Bool {
        var ignored = false
        let name = (path as NSString).lastPathComponent
        for rule in rules {
            if rule.directoryOnly && !isDirectory { continue }
            let prefix = rule.base.isEmpty ? "" : rule.base + "/"
            guard rule.base.isEmpty || path.hasPrefix(prefix) else { continue }
            let below = String(path.dropFirst(prefix.count))
            let matches =
                rule.anchored
                ? Self.match(rule.pattern, below, pathname: true)
                : Self.match(rule.pattern, name, pathname: false)
            if matches { ignored = !rule.negated }
        }
        return ignored
    }

    private static func match(_ pattern: String, _ text: String, pathname: Bool) -> Bool {
        let flags: Int32 = pathname ? FNM_PATHNAME : 0
        // `**` in the middle: any folders.
        if pathname, pattern.contains("**") {
            return fnmatch(pattern.replacingOccurrences(of: "**/", with: "*/"), text, 0) == 0
                || fnmatch(pattern.replacingOccurrences(of: "**/", with: ""), text, flags) == 0
        }
        return fnmatch(pattern, text, flags) == 0
    }
}
