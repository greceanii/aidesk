import Foundation

/// One line of a diff, without its `+` / `-` / space prefix and line break.
public struct GitDiffLine: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case context, added, removed
        /// "\ No newline at end of file" after the line before it.
        case noNewline
    }

    public let kind: Kind
    public let text: String
    /// The line's number in the old and in the new version.
    public let oldNumber: Int?
    public let newNumber: Int?

    public init(kind: Kind, text: String, oldNumber: Int?, newNumber: Int?) {
        self.kind = kind
        self.text = text
        self.oldNumber = oldNumber
        self.newNumber = newNumber
    }
}

/// A `@@ -a,b +c,d @@ section` block and its lines.
public struct GitDiffHunk: Hashable, Sendable {
    public let oldStart: Int
    public let oldCount: Int
    public let newStart: Int
    public let newCount: Int
    /// The text after the second `@@` (often the enclosing function).
    public let section: String
    public var lines: [GitDiffLine]
}

/// The diff of one file (07.6, 07.7).
public struct GitFileDiff: Hashable, Sendable {
    public var oldPath: String?
    public var newPath: String?
    public var isNewFile = false
    public var isDeletedFile = false
    public var isBinary = false
    /// The rename's similarity in percent.
    public var similarity: Int?
    public var renamedFrom: String?
    public var renamedTo: String?
    public var oldMode: String?
    public var newMode: String?
    public var hunks: [GitDiffHunk] = []

    public init() {}

    public var lineCount: Int { hunks.reduce(0) { $0 + $1.lines.count } }

    /// A diff with no line to show: an empty new or deleted file, a mode change.
    public var hasNoText: Bool { hunks.isEmpty && !isBinary }
}

/// What a diff request gives.
public enum GitDiffResult: Hashable, Sendable {
    case files([GitFileDiff], truncated: Bool)
    /// A side is larger than the limit: the diff is not made.
    case tooLarge(bytes: Int64)
    /// Git found no difference (an untracked empty file, a change undone meanwhile).
    case noDifference
}

/// The limits of a diff shown in the window (07.6).
public struct GitDiffLimits: Hashable, Sendable {
    /// A side larger than this is not diffed.
    public var maxFileBytes: Int64
    /// Git's output is read only up to this.
    public var maxOutputBytes: Int
    /// Lines kept for the view.
    public var maxLines: Int

    public init(maxFileBytes: Int64 = 4 << 20, maxOutputBytes: Int = 16 << 20, maxLines: Int = 30_000) {
        self.maxFileBytes = maxFileBytes
        self.maxOutputBytes = maxOutputBytes
        self.maxLines = maxLines
    }
}

/// Parses the unified diff Git prints (`diff --git` sections).
public enum GitDiffParser {
    /// The files of `output`; `truncated` when lines were left out above
    /// `maxLines` (the caller adds Git's own output limit).
    public static func parse(_ output: String, maxLines: Int = .max) -> (files: [GitFileDiff], truncated: Bool) {
        var files: [GitFileDiff] = []
        var file: GitFileDiff?
        var hunk: GitDiffHunk?
        var oldLine = 0
        var newLine = 0
        var kept = 0
        var truncated = false

        func endHunk() {
            if let current = hunk { file?.hunks.append(current) }
            hunk = nil
        }
        func endFile() {
            endHunk()
            if let current = file { files.append(current) }
            file = nil
        }

        // "\r\n" is one Character in Swift: it ends a line as "\n" does.
        for raw in output.split(omittingEmptySubsequences: false, whereSeparator: { $0 == "\n" || $0 == "\r\n" }) {
            // A CRLF file's lines keep their CR; the view never shows it.
            let line = raw.last == "\r" ? raw.dropLast() : raw
            if line.hasPrefix("diff --git ") {
                endFile()
                file = GitFileDiff()
                continue
            }
            guard file != nil else { continue }
            if var current = hunk {
                let kind: GitDiffLine.Kind?
                switch line.first {
                case " ": kind = .context
                case "+": kind = .added
                case "-": kind = .removed
                case "\\": kind = .noNewline
                case nil:
                    // An empty context line whose space a tool trimmed.
                    kind = oldLine < current.oldStart + current.oldCount ? .context : nil
                default: kind = nil
                }
                if let kind {
                    if kept >= maxLines {
                        truncated = true
                    } else {
                        let text = kind == .noNewline ? "No newline at end of file" : String(line.dropFirst())
                        current.lines.append(
                            GitDiffLine(
                                kind: kind, text: text,
                                oldNumber: kind == .context || kind == .removed ? oldLine : nil,
                                newNumber: kind == .context || kind == .added ? newLine : nil))
                        kept += 1
                    }
                    if kind == .context || kind == .removed { oldLine += 1 }
                    if kind == .context || kind == .added { newLine += 1 }
                    hunk = current
                    continue
                }
                endHunk()
            }
            if line.hasPrefix("@@ "), let header = parseHunkHeader(line) {
                hunk = header
                oldLine = header.oldStart
                newLine = header.newStart
            } else if line.hasPrefix("new file mode ") {
                file?.isNewFile = true
                file?.newMode = String(line.dropFirst(14))
            } else if line.hasPrefix("deleted file mode ") {
                file?.isDeletedFile = true
                file?.oldMode = String(line.dropFirst(18))
            } else if line.hasPrefix("old mode ") {
                file?.oldMode = String(line.dropFirst(9))
            } else if line.hasPrefix("new mode ") {
                file?.newMode = String(line.dropFirst(9))
            } else if line.hasPrefix("similarity index ") {
                file?.similarity = Int(line.dropFirst(17).dropLast())
            } else if line.hasPrefix("rename from ") {
                file?.renamedFrom = unquote(line.dropFirst(12))
            } else if line.hasPrefix("rename to ") {
                file?.renamedTo = unquote(line.dropFirst(10))
            } else if line.hasPrefix("Binary files ") {
                file?.isBinary = true
            } else if line.hasPrefix("--- ") {
                file?.oldPath = path(line.dropFirst(4), prefix: "a/")
            } else if line.hasPrefix("+++ ") {
                file?.newPath = path(line.dropFirst(4), prefix: "b/")
            }
        }
        endFile()
        return (files, truncated)
    }

    /// "@@ -1,2 +1,3 @@ section"; a count left out is 1.
    static func parseHunkHeader(_ line: Substring) -> GitDiffHunk? {
        let parts = line.split(separator: " ", maxSplits: 4, omittingEmptySubsequences: false)
        guard parts.count >= 4, parts[0] == "@@", parts[3] == "@@" || parts[3].hasPrefix("@@"),
            let old = range(parts[1], sign: "-"), let new = range(parts[2], sign: "+")
        else { return nil }
        let section = parts.count == 5 ? String(parts[4]) : ""
        return GitDiffHunk(
            oldStart: old.start, oldCount: old.count, newStart: new.start, newCount: new.count, section: section,
            lines: [])
    }

    private static func range(_ text: Substring, sign: Character) -> (start: Int, count: Int)? {
        guard text.first == sign else { return nil }
        let numbers = text.dropFirst().split(separator: ",")
        guard let start = numbers.first.flatMap({ Int($0) }) else { return nil }
        let count = numbers.count > 1 ? Int(numbers[1]) ?? 1 : 1
        return (start, count)
    }

    /// The path of a `---` / `+++` line: `/dev/null` is none; Git adds a tab
    /// after a name with a space and quotes a name with special characters.
    private static func path(_ text: Substring, prefix: String) -> String? {
        var value = text
        if value.last == "\t" { value = value.dropLast() }
        guard value != "/dev/null" else { return nil }
        let name = unquote(value)
        return name.hasPrefix(prefix) ? String(name.dropFirst(prefix.count)) : name
    }

    /// Git's C-style quoting: `"a\"b\303\251"` → `a"bé`. A name without
    /// quotes is returned as it is.
    public static func unquote(_ text: Substring) -> String {
        guard text.count >= 2, text.first == "\"", text.last == "\"" else { return String(text) }
        var bytes: [UInt8] = []
        var iterator = Array(text.dropFirst().dropLast().utf8).makeIterator()
        while let byte = iterator.next() {
            guard byte == UInt8(ascii: "\\"), let next = iterator.next() else {
                bytes.append(byte)
                continue
            }
            switch next {
            case UInt8(ascii: "n"): bytes.append(0x0A)
            case UInt8(ascii: "t"): bytes.append(0x09)
            case UInt8(ascii: "r"): bytes.append(0x0D)
            case UInt8(ascii: "a"): bytes.append(0x07)
            case UInt8(ascii: "b"): bytes.append(0x08)
            case UInt8(ascii: "f"): bytes.append(0x0C)
            case UInt8(ascii: "v"): bytes.append(0x0B)
            case UInt8(ascii: "0")...UInt8(ascii: "7"):
                // Three octal digits: one byte of a UTF-8 sequence.
                var value = Int(next - UInt8(ascii: "0"))
                for _ in 0..<2 {
                    guard let digit = iterator.next() else { break }
                    value = value * 8 + Int(digit) - Int(UInt8(ascii: "0"))
                }
                bytes.append(UInt8(truncatingIfNeeded: value))
            default: bytes.append(next)
            }
        }
        return String(decoding: bytes, as: UTF8.self)
    }
}
