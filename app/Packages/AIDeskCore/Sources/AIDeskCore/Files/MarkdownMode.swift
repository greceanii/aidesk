import Foundation

/// How a Markdown file is shown in the editor (phase 21, F32): its text, the
/// text with the preview beside it, or only the preview.
public enum MarkdownViewMode: String, Sendable, Codable, CaseIterable {
    case code, split, preview

    /// A file opened the first time (the board's choice of 2026-11-06).
    public static let firstOpen = MarkdownViewMode.split

    /// The file extensions shown with the switch, in lowercase.
    public static let extensions: Set<String> = ["md", "markdown", "mdown", "mkd"]

    public static func isMarkdown(_ path: String) -> Bool {
        extensions.contains((path as NSString).pathExtension.lowercased())
    }
}

/// The mode the user chose for one file.
public struct SavedMarkdownMode: Hashable, Sendable, Codable {
    /// The file's absolute path.
    public let path: String
    public let mode: MarkdownViewMode

    public init(path: String, mode: MarkdownViewMode) {
        self.path = path
        self.mode = mode
    }
}

/// The modes chosen per file, the most recent last; the oldest beyond
/// `limit` are forgotten (such a file opens in `firstOpen` again).
public struct MarkdownModes: Hashable, Sendable {
    public static let limit = 200

    public private(set) var saved: [SavedMarkdownMode]

    public init(_ saved: [SavedMarkdownMode] = []) {
        var seen: Set<String> = []
        // The last of a path wins; the order of the rest is kept.
        let unique = saved.reversed().filter { seen.insert($0.path).inserted }.reversed()
        self.saved = Array(unique.suffix(Self.limit))
    }

    public func mode(for path: String) -> MarkdownViewMode {
        saved.last { $0.path == path }?.mode ?? .firstOpen
    }

    /// True when something changed.
    @discardableResult
    public mutating func set(_ mode: MarkdownViewMode, for path: String) -> Bool {
        if saved.last?.path == path, saved.last?.mode == mode { return false }
        saved.removeAll { $0.path == path }
        saved.append(SavedMarkdownMode(path: path, mode: mode))
        if saved.count > Self.limit { saved.removeFirst(saved.count - Self.limit) }
        return true
    }
}
