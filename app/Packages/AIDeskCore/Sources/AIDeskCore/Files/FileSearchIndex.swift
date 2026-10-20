import Darwin
import Foundation

/// The relative paths of one workspace's files, for "Find File" (06.2).
///
/// It is built when the user searches, for the workspace of the active
/// session only, from file names alone (no file is opened), and thrown away
/// when the files change: there is no background indexing of projects
/// (`PERFORMANCE.md`, "Architectural measures"). Generated folders and links
/// to directories are skipped, so a link cannot make the walk loop.
public struct FileSearchIndex: Sendable {
    public static let defaultLimit = 200_000

    public let root: String
    public let paths: [String]
    /// False when the limit stopped the walk: the search says so.
    public let isComplete: Bool
    /// Directories that could not be read (no permission), counted.
    public let unreadableDirectories: Int
    /// Lower-case UTF-8 of each path, and where its file name starts.
    private let lowered: [[UInt8]]
    private let nameStarts: [Int]

    init(root: String, paths: [String], isComplete: Bool, unreadableDirectories: Int) {
        self.root = root
        self.paths = paths
        self.isComplete = isComplete
        self.unreadableDirectories = unreadableDirectories
        lowered = paths.map { Array($0.lowercased().utf8) }
        nameStarts = lowered.map { bytes in (bytes.lastIndex(of: UInt8(ascii: "/")).map { $0 + 1 }) ?? 0 }
    }

    /// Walks the workspace once. `isCancelled` is asked between directories,
    /// so a search for another workspace stops this one at once.
    public static func build(
        root: String, limit: Int = defaultLimit, isCancelled: () -> Bool = { false }
    ) throws(FileProblem) -> FileSearchIndex {
        var paths: [String] = []
        var unreadable = 0
        var pending: [String] = [""]
        var isComplete = true
        // The root itself must be readable; below it a folder without
        // permission is counted and skipped.
        guard let first = opendir(root) else { throw FileProblem.from(errno: errno, path: root) }
        closedir(first)
        walk: while let relative = pending.popLast() {
            if isCancelled() { throw FileProblem.failed(path: root, reason: "cancelled") }
            let directory = relative.isEmpty ? root : LocalFileWorkspace.join(root, relative)
            guard let stream = opendir(directory) else {
                unreadable += 1
                continue
            }
            defer { closedir(stream) }
            while let record = readdir(stream) {
                let length = Int(record.pointee.d_namlen)
                let name = withUnsafeBytes(of: record.pointee.d_name) {
                    String(decoding: $0.prefix(length), as: UTF8.self)
                }
                if name == "." || name == ".." || name == ".DS_Store" { continue }
                let path = relative.isEmpty ? name : relative + "/" + name
                switch Int32(record.pointee.d_type) {
                case DT_DIR:
                    if !GeneratedFolders.contains(name) { pending.append(path) }
                case DT_LNK:
                    // A link to a file is listed; a link to a directory is not followed.
                    var info = stat()
                    if stat(LocalFileWorkspace.join(root, path), &info) == 0, info.st_mode & S_IFMT == S_IFREG {
                        paths.append(path)
                    }
                default:
                    paths.append(path)
                }
                if paths.count >= limit {
                    isComplete = false
                    break walk
                }
            }
        }
        return FileSearchIndex(root: root, paths: paths, isComplete: isComplete, unreadableDirectories: unreadable)
    }

    /// One result of a search.
    public struct Match: Hashable, Sendable {
        public let path: String
        public let score: Int
    }

    /// The best `limit` paths for `query`, best first. Each word of the
    /// query must match: a file name that equals, starts with or contains
    /// it ranks above a match elsewhere in the path, which ranks above the
    /// letters in order with gaps ("bctl" finds "BillingController").
    public func search(_ query: String, limit: Int = 100) -> [Match] {
        let words = query.lowercased().split(whereSeparator: \.isWhitespace).map { Array($0.utf8) }
        guard !words.isEmpty else { return [] }
        var matches: [Match] = []
        for index in lowered.indices {
            var total = 0
            var matchedAll = true
            for word in words {
                guard let score = Self.score(word, in: lowered[index], nameStart: nameStarts[index]) else {
                    matchedAll = false
                    break
                }
                total += score
            }
            if matchedAll { matches.append(Match(path: paths[index], score: total - lowered[index].count)) }
        }
        matches.sort { $0.score != $1.score ? $0.score > $1.score : $0.path < $1.path }
        return Array(matches.prefix(limit))
    }

    /// How well one word matches a path; nil when it does not.
    static func score(_ word: [UInt8], in path: [UInt8], nameStart: Int) -> Int? {
        let name = path[nameStart...]
        let hasSlash = word.contains(UInt8(ascii: "/"))
        if !hasSlash {
            if name.elementsEqual(word) { return 10_000 }
            if name.starts(with: word) {
                // The name without its extension ("BillingController" of "BillingController.php").
                let next = name.index(name.startIndex, offsetBy: word.count)
                return name[next] == UInt8(ascii: ".") ? 9000 : 8000
            }
            if let offset = firstOffset(of: word, in: name) { return 6000 - min(offset, 1000) }
        }
        if let offset = firstOffset(of: word, in: path[...]) { return 3000 - min(offset, 1000) }
        if !hasSlash, let gaps = subsequenceGaps(word, in: name) { return 2000 - min(gaps, 1000) }
        if let gaps = subsequenceGaps(word, in: path[...]) { return 1000 - min(gaps, 900) }
        return nil
    }

    private static func firstOffset(of word: [UInt8], in text: ArraySlice<UInt8>) -> Int? {
        guard !word.isEmpty, word.count <= text.count else { return nil }
        let first = word[0]
        var start = text.startIndex
        let last = text.endIndex - word.count
        while start <= last {
            if text[start] == first && text[start..<(start + word.count)].elementsEqual(word) {
                return start - text.startIndex
            }
            start += 1
        }
        return nil
    }

    /// The letters of `word` in order inside `text`: the number of letters
    /// skipped between the first and the last one, or nil.
    private static func subsequenceGaps(_ word: [UInt8], in text: ArraySlice<UInt8>) -> Int? {
        var position = text.startIndex
        var firstMatch: Int?
        for letter in word {
            while position < text.endIndex && text[position] != letter { position += 1 }
            guard position < text.endIndex else { return nil }
            if firstMatch == nil { firstMatch = position }
            position += 1
        }
        guard let firstMatch else { return nil }
        return position - firstMatch - word.count
    }
}
