import Foundation

/// The blocks of a Markdown file for the preview (phase 21, F32): headings,
/// paragraphs, lists, block quotes, code blocks, tables, rules and images on
/// a line of their own. Inline text (emphasis, code, links) stays Markdown
/// for the app to draw. HTML in the file is never interpreted: it is text.
public enum MarkdownBlock: Hashable, Sendable {
    case heading(level: Int, text: String)
    case paragraph(String)
    /// One list item; `depth` 0 is the outer list, `marker` "•" or "3.".
    case listItem(depth: Int, marker: String, text: String, checked: Bool?)
    case quote(String)
    case code(language: String?, text: String)
    case table(header: [String], rows: [[String]])
    case rule
    case image(alt: String, source: String)
}

/// A block and the line of the file it starts on (0-based).
public struct MarkdownBlockAt: Hashable, Sendable, Identifiable {
    public let line: Int
    public let block: MarkdownBlock
    public var id: Int { line }
}

public enum MarkdownBlocks {
    /// The longest file previewed; a longer one shows its first part.
    public static let maximumCharacters = 2_000_000

    public static func parse(_ text: String) -> [MarkdownBlockAt] {
        let lines = String(text.prefix(maximumCharacters))
            .replacingOccurrences(of: "\r\n", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var blocks: [MarkdownBlockAt] = []
        var index = 0
        var paragraph: [String] = []
        var paragraphStart = 0

        func flushParagraph() {
            guard !paragraph.isEmpty else { return }
            let joined = paragraph.map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n")
            if let image = soleImage(joined) {
                blocks.append(MarkdownBlockAt(line: paragraphStart, block: image))
            } else {
                blocks.append(MarkdownBlockAt(line: paragraphStart, block: .paragraph(joined)))
            }
            paragraph = []
        }

        while index < lines.count {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            // A fenced code block runs to its closing fence or the file's end.
            if let fence = fenceOpening(trimmed) {
                flushParagraph()
                let start = index
                var code: [String] = []
                index += 1
                while index < lines.count, !closes(fence.marker, lines[index].trimmingCharacters(in: .whitespaces)) {
                    code.append(lines[index])
                    index += 1
                }
                index += 1
                blocks.append(
                    MarkdownBlockAt(
                        line: start, block: .code(language: fence.language, text: code.joined(separator: "\n"))))
                continue
            }
            if trimmed.isEmpty {
                flushParagraph()
                index += 1
                continue
            }
            if let heading = heading(trimmed) {
                flushParagraph()
                blocks.append(MarkdownBlockAt(line: index, block: heading))
                index += 1
                continue
            }
            // A setext heading: text, then a line of = or -.
            if !paragraph.isEmpty, paragraph.count == 1, let level = setextLevel(trimmed) {
                blocks.append(
                    MarkdownBlockAt(
                        line: paragraphStart,
                        block: .heading(level: level, text: paragraph[0].trimmingCharacters(in: .whitespaces))))
                paragraph = []
                index += 1
                continue
            }
            if isRule(trimmed) {
                flushParagraph()
                blocks.append(MarkdownBlockAt(line: index, block: .rule))
                index += 1
                continue
            }
            if trimmed.hasPrefix(">") {
                flushParagraph()
                let start = index
                var quoted: [String] = []
                while index < lines.count {
                    let next = lines[index].trimmingCharacters(in: .whitespaces)
                    guard next.hasPrefix(">") else { break }
                    quoted.append(String(next.dropFirst()).trimmingCharacters(in: .whitespaces))
                    index += 1
                }
                blocks.append(MarkdownBlockAt(line: start, block: .quote(quoted.joined(separator: "\n"))))
                continue
            }
            if case .listItem(let depth, let marker, var text, let checked) = listItem(line) {
                flushParagraph()
                let start = index
                index += 1
                // Indented lines without a marker of their own go on the item.
                while index < lines.count {
                    let next = lines[index]
                    let nextTrimmed = next.trimmingCharacters(in: .whitespaces)
                    guard !nextTrimmed.isEmpty, listItem(next) == nil, fenceOpening(nextTrimmed) == nil,
                        heading(nextTrimmed) == nil, next.first == " " || next.first == "\t"
                    else { break }
                    text += " " + nextTrimmed
                    index += 1
                }
                blocks.append(
                    MarkdownBlockAt(
                        line: start, block: .listItem(depth: depth, marker: marker, text: text, checked: checked)))
                continue
            }
            if trimmed.hasPrefix("|"), index + 1 < lines.count, isTableSeparator(lines[index + 1]) {
                flushParagraph()
                let start = index
                let header = cells(trimmed)
                index += 2
                var rows: [[String]] = []
                while index < lines.count {
                    let next = lines[index].trimmingCharacters(in: .whitespaces)
                    guard next.hasPrefix("|") else { break }
                    let row = cells(next)
                    rows.append(Array((row + Array(repeating: "", count: header.count)).prefix(header.count)))
                    index += 1
                }
                blocks.append(MarkdownBlockAt(line: start, block: .table(header: header, rows: rows)))
                continue
            }
            if paragraph.isEmpty { paragraphStart = index }
            paragraph.append(line)
            index += 1
        }
        flushParagraph()
        return blocks
    }

    /// The opening fence: three or more backticks or tildes, all of them
    /// the marker, then the language.
    private static func fenceOpening(_ trimmed: String) -> (marker: String, language: String?)? {
        guard let character = trimmed.first, character == "`" || character == "~" else { return nil }
        let marker = String(trimmed.prefix { $0 == character })
        guard marker.count >= 3 else { return nil }
        let info = trimmed.dropFirst(marker.count).trimmingCharacters(in: .whitespaces)
        return (marker, info.isEmpty ? nil : String(info.split(separator: " ").first ?? ""))
    }

    /// The closing fence: only the marker's character, at least as many,
    /// nothing after it. A ```` ```bash ```` line inside a ```` ```` ```` block
    /// is code.
    private static func closes(_ marker: String, _ trimmed: String) -> Bool {
        guard let character = marker.first, trimmed.count >= marker.count else { return false }
        return trimmed.allSatisfy { $0 == character }
    }

    private static func heading(_ trimmed: String) -> MarkdownBlock? {
        let hashes = trimmed.prefix { $0 == "#" }.count
        guard (1...6).contains(hashes) else { return nil }
        let rest = trimmed.dropFirst(hashes)
        guard rest.isEmpty || rest.first == " " else { return nil }
        var text = rest.trimmingCharacters(in: .whitespaces)
        // Closing hashes are not part of the text.
        while text.hasSuffix("#") { text.removeLast() }
        return .heading(level: hashes, text: text.trimmingCharacters(in: .whitespaces))
    }

    private static func isRule(_ trimmed: String) -> Bool {
        let compact = trimmed.replacingOccurrences(of: " ", with: "")
        guard compact.count >= 3, let first = compact.first, "-*_".contains(first) else { return false }
        return compact.allSatisfy { $0 == first }
    }

    private static func setextLevel(_ trimmed: String) -> Int? {
        guard trimmed.count >= 2 else { return nil }
        if trimmed.allSatisfy({ $0 == "=" }) { return 1 }
        if trimmed.allSatisfy({ $0 == "-" }) { return 2 }
        return nil
    }

    private static func listItem(_ line: String) -> MarkdownBlock? {
        let indent = line.prefix { $0 == " " || $0 == "\t" }.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
        let body = line.drop { $0 == " " || $0 == "\t" }
        var marker: String
        var rest: Substring
        if let first = body.first, "-*+".contains(first), body.dropFirst().first == " " {
            marker = "•"
            rest = body.dropFirst(2)
        } else {
            let digits = body.prefix { $0.isNumber }
            guard (1...9).contains(digits.count) else { return nil }
            let after = body.dropFirst(digits.count)
            guard let dot = after.first, dot == "." || dot == ")", after.dropFirst().first == " " else { return nil }
            marker = digits + "."
            rest = after.dropFirst(2)
        }
        var checked: Bool?
        let text = rest.trimmingCharacters(in: .whitespaces)
        var shown = text
        for (box, value) in [("[ ] ", false), ("[x] ", true), ("[X] ", true)] where text.hasPrefix(box) {
            checked = value
            shown = String(text.dropFirst(box.count))
        }
        if marker == "•", checked != nil { marker = "" }
        return .listItem(depth: min(indent / 2, 6), marker: marker, text: shown, checked: checked)
    }

    private static func isTableSeparator(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.contains("-"), trimmed.contains("|") || trimmed.hasPrefix("-") else { return false }
        return trimmed.allSatisfy { "|-: ".contains($0) }
    }

    private static func cells(_ row: String) -> [String] {
        var text = row
        if text.hasPrefix("|") { text.removeFirst() }
        if text.hasSuffix("|") { text.removeLast() }
        return text.split(separator: "|", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }

    /// A paragraph that is one image and nothing else: `![alt](source)`.
    private static func soleImage(_ text: String) -> MarkdownBlock? {
        guard text.hasPrefix("!["), text.hasSuffix(")"), !text.contains("\n"),
            let close = text.range(of: "](")
        else { return nil }
        let alt = String(text[text.index(text.startIndex, offsetBy: 2)..<close.lowerBound])
        var source = String(text[close.upperBound..<text.index(before: text.endIndex)])
        guard !alt.contains("]"), !source.contains("(") else { return nil }
        // An optional title after the address: `![a](x.png "Title")`.
        if let space = source.firstIndex(of: " ") { source = String(source[..<space]) }
        if source.hasPrefix("<"), source.hasSuffix(">") { source = String(source.dropFirst().dropLast()) }
        return .image(alt: alt, source: source)
    }
}

/// Where a link or an image of the preview points, and what a click or the
/// preview may do with it (`SECURITY.md`, F32). Nothing is ever loaded from
/// the network on its own; a web page opens in the browser only on a click.
public enum MarkdownTarget: Hashable, Sendable {
    /// An http or https address.
    case web(URL)
    /// A file inside the project's folder, by its absolute path.
    case projectFile(String)
    /// Anything else, with why.
    case refused(String)

    /// - Parameters:
    ///   - target: the address as written in the file.
    ///   - document: the Markdown file's absolute path; relative targets
    ///     are read from its folder.
    ///   - root: the project's folder; a file outside it is refused.
    public static func resolve(_ target: String, from document: String, root: String) -> MarkdownTarget {
        let trimmed = target.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return .refused("The link is empty.") }
        if let scheme = URLComponents(string: trimmed)?.scheme?.lowercased() {
            switch scheme {
            case "http", "https":
                guard let url = URL(string: trimmed), url.host() != nil else {
                    return .refused("The address is not a valid web address.")
                }
                return .web(url)
            case "file":
                guard let url = URL(string: trimmed) else { return .refused("The address is not valid.") }
                return inside(url.path(percentEncoded: false), root: root)
            default:
                return .refused("AIDesk opens only web pages and the project's files; this link is \(scheme):.")
            }
        }
        if trimmed.hasPrefix("#") { return .refused("A link inside the page is not followed.") }
        // A relative path, without its #fragment or ?query.
        var path = trimmed
        if let cut = path.firstIndex(where: { $0 == "#" || $0 == "?" }) { path = String(path[..<cut]) }
        path = path.removingPercentEncoding ?? path
        let base =
            path.hasPrefix("/")
            ? path
            : ((document as NSString).deletingLastPathComponent as NSString)
                .appendingPathComponent(path)
        return inside(base, root: root)
    }

    private static func inside(_ path: String, root: String) -> MarkdownTarget {
        let resolved = URL(filePath: path).standardizedFileURL.resolvingSymlinksInPath().path(percentEncoded: false)
        let folder = URL(filePath: root).standardizedFileURL.resolvingSymlinksInPath().path(percentEncoded: false)
        let prefix = folder.hasSuffix("/") ? folder : folder + "/"
        guard resolved.hasPrefix(prefix) else {
            return .refused("The file is outside the project's folder.")
        }
        return .projectFile(resolved)
    }
}

/// An image of the preview: a project file it may show, or a box saying why not.
public enum MarkdownImage: Hashable, Sendable {
    case local(String)
    /// From the internet: never loaded on its own; the box names the host.
    case remote(host: String)
    case refused(String)

    /// The image types the preview draws.
    public static let extensions: Set<String> = [
        "png", "jpg", "jpeg", "gif", "webp", "heic", "tiff", "tif", "bmp", "svg",
    ]
    /// The largest image file drawn.
    public static let maximumBytes: Int64 = 20 * 1024 * 1024

    public static func resolve(_ source: String, from document: String, root: String) -> MarkdownImage {
        switch MarkdownTarget.resolve(source, from: document, root: root) {
        case .web(let url):
            return .remote(host: url.host() ?? url.absoluteString)
        case .refused(let reason):
            return .refused(reason)
        case .projectFile(let path):
            guard extensions.contains((path as NSString).pathExtension.lowercased()) else {
                return .refused("Not an image file.")
            }
            return .local(path)
        }
    }
}
