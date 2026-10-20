import AIDeskCore
import AIDeskSyntax
import Foundation
import Observation

/// The rows of a unified diff as the view draws them: one text line each.
struct DiffRows: Equatable {
    enum Kind: Equatable {
        /// "@@ -3,4 +3,5 @@ function total()": where a hunk starts.
        case hunk
        /// A file's name, when one diff has more than one file.
        case file
        case context
        case added
        case removed
        /// "No newline at end of file" after the line above.
        case noNewline
    }

    struct Row: Equatable {
        let kind: Kind
        let text: String
        let oldNumber: Int?
        let newNumber: Int?
        /// In a block that both removes and adds lines: a modification.
        var isModification = false
    }

    private(set) var rows: [Row] = []
    /// Every row's text joined with line breaks: the view's string.
    private(set) var text = ""
    /// Each row's first UTF-16 offset in `text`.
    private(set) var starts: [Int] = []

    init(_ files: [GitFileDiff]) {
        var rows: [Row] = []
        for file in files {
            if files.count > 1 {
                rows.append(Row(kind: .file, text: file.newPath ?? file.oldPath ?? "", oldNumber: nil, newNumber: nil))
            }
            for hunk in file.hunks {
                let header =
                    "@@ -\(hunk.oldStart),\(hunk.oldCount) +\(hunk.newStart),\(hunk.newCount) @@"
                    + (hunk.section.isEmpty ? "" : " " + hunk.section)
                rows.append(Row(kind: .hunk, text: header, oldNumber: nil, newNumber: nil))
                var block: [Int] = []
                func endBlock() {
                    let kinds = Set(block.map { rows[$0].kind })
                    if kinds.contains(.added), kinds.contains(.removed) {
                        for index in block { rows[index].isModification = true }
                    }
                    block = []
                }
                for line in hunk.lines {
                    let kind: Kind
                    switch line.kind {
                    case .context: kind = .context
                    case .added: kind = .added
                    case .removed: kind = .removed
                    case .noNewline: kind = .noNewline
                    }
                    if kind == .added || kind == .removed {
                        block.append(rows.count)
                    } else if kind == .context {
                        endBlock()
                    }
                    rows.append(
                        Row(
                            kind: kind, text: Self.oneLine(line.text), oldNumber: line.oldNumber,
                            newNumber: line.newNumber))
                }
                endBlock()
            }
        }
        self.rows = rows
        var offset = 0
        var starts: [Int] = []
        starts.reserveCapacity(rows.count)
        var lines: [String] = []
        lines.reserveCapacity(rows.count)
        for row in rows {
            starts.append(offset)
            lines.append(row.text)
            offset += (row.text as NSString).length + 1
        }
        self.starts = starts
        text = lines.joined(separator: "\n")
    }

    /// A line break inside a line (a lone CR, U+2028) would make two rows
    /// of one: it is shown as "␤", one UTF-16 unit like the character.
    private static func oneLine(_ text: String) -> String {
        guard text.contains(where: \.isNewline) else { return text }
        return String(text.map { $0.isNewline ? "␤" : $0 })
    }

    /// The row of a UTF-16 offset of `text`.
    func row(at offset: Int) -> Int {
        var low = 0
        var high = starts.count - 1
        while low < high {
            let middle = (low + high + 1) / 2
            if starts[middle] <= offset { low = middle } else { high = middle - 1 }
        }
        return max(0, low)
    }

    /// The text of one side of the diff — the old version (context and
    /// removed lines) or the new one (context and added lines) — and where
    /// each of its lines is in `text`, so a side highlighted as code maps
    /// back to the rows.
    func side(old: Bool) -> (text: String, map: [(sideStart: Int, viewStart: Int, length: Int)]) {
        var parts: [String] = []
        var map: [(Int, Int, Int)] = []
        var offset = 0
        for (index, row) in rows.enumerated() {
            let included = row.kind == .context || (old ? row.kind == .removed : row.kind == .added)
            guard included else { continue }
            let length = (row.text as NSString).length
            map.append((offset, starts[index], length))
            parts.append(row.text)
            offset += length + 1
        }
        return (parts.joined(separator: "\n"), map)
    }

    /// Spans of a side's text moved to the rows of `text`; context rows take
    /// the new side's colours only.
    func viewSpans(_ spans: [SyntaxSpan], map: [(sideStart: Int, viewStart: Int, length: Int)], skipContext: Bool)
        -> [SyntaxSpan]
    {
        var result: [SyntaxSpan] = []
        var lineIndex = 0
        for span in spans.sorted(by: { $0.range.location < $1.range.location }) {
            var location = span.range.location
            let end = NSMaxRange(span.range)
            while lineIndex < map.count, map[lineIndex].sideStart + map[lineIndex].length < location {
                lineIndex += 1
            }
            var index = lineIndex
            while index < map.count, location < end {
                let line = map[index]
                let lineEnd = line.sideStart + line.length
                if location < line.sideStart { location = line.sideStart }
                if location >= end { break }
                let pieceEnd = min(end, lineEnd)
                if pieceEnd > location {
                    let row = self.row(at: line.viewStart)
                    if !(skipContext && rows[row].kind == .context) {
                        result.append(
                            SyntaxSpan(
                                range: NSRange(
                                    location: line.viewStart + location - line.sideStart, length: pieceEnd - location),
                                token: span.token))
                    }
                }
                if end <= lineEnd { break }
                location = lineEnd + 1
                index += 1
            }
        }
        return result
    }
}

/// The diff of one change of one workspace, as one group shows it (07.6):
/// loaded off the main thread, within the limits, highlighted in the file's
/// language (ADR-011). The editor island shows one diff per workspace, in a
/// reusable tab, as the IDE's preview.
@MainActor
@Observable
final class DiffDocument: Identifiable {
    struct Key: Hashable {
        let workspace: WorkspaceID
        let path: String
        let group: GitChangeGroup
    }

    enum Content: Equatable {
        case loading
        case rows(DiffRows)
        /// Nothing to show as lines; the notes say what changed.
        case noText
        case tooLarge(Int64)
        /// Git found no difference any more (the change was undone).
        case noDifference
        case failed(String)

        var isFailure: Bool {
            if case .failed = self { true } else { false }
        }
    }

    /// What a diff cannot show as lines, said above it.
    enum Note: Equatable {
        case renamed(from: String, similarity: Int?)
        case newFile
        case deletedFile
        case binary
        case modeChanged(from: String, to: String)
        case truncated
    }

    let key: Key
    private(set) var change: GitChange
    let location: GitLocation
    let language: SyntaxLanguage?
    private(set) var content: Content = .loading
    private(set) var notes: [Note] = []
    /// Syntax spans in the rows' text; empty until highlighted.
    private(set) var spans: [SyntaxSpan] = []
    /// Changes whenever the rows or their colours change.
    private(set) var revision = 0
    /// Loads made, for the tests.
    private(set) var loads = 0
    /// The workspace's status generation this diff was loaded for.
    @ObservationIgnored var seenStatusGeneration = 0

    @ObservationIgnored private let git: any GitService
    @ObservationIgnored private let limits: GitDiffLimits
    @ObservationIgnored private var loading: Task<Void, Never>?
    /// What the last load read: the same again is the same diff.
    @ObservationIgnored private var loadedSource: Source?

    /// What a diff is made of: the change's record (its objects in `HEAD`
    /// and the index) and, for a side in the work tree, the file's size
    /// and date. A status the agent's work elsewhere refreshed leaves it as
    /// it was, and the diff is not read again.
    private struct Source: Equatable {
        let change: GitChange
        let fileSize: Int64?
        let fileDate: Date?
    }

    nonisolated var id: Key { key }
    var fileName: String { change.fileName }
    var group: GitChangeGroup { key.group }

    init(
        workspace: WorkspaceID, change: GitChange, group: GitChangeGroup, location: GitLocation, git: any GitService,
        limits: GitDiffLimits = GitDiffLimits()
    ) {
        key = Key(workspace: workspace, path: change.path, group: group)
        self.change = change
        self.location = location
        self.git = git
        self.limits = limits
        language = SyntaxLanguage.detect(fileName: change.fileName)
    }

    /// The file's path in the work tree.
    var absolutePath: String { LocalFileWorkspace.join(location.topLevel, change.path) }

    /// Reads the diff again: when opened and after a status refresh. The
    /// rows shown stay until the new ones are there.
    func load() {
        loading?.cancel()
        loads += 1
        loadedSource = source()
        let git = git
        let change = change
        let group = key.group
        let location = location
        let limits = limits
        let language = language
        loading = Task { [weak self] in
            let result: Result<GitDiffResult, GitProblem>
            do throws(GitProblem) {
                result = .success(try await git.diff(of: change, in: group, at: location, limits: limits))
            } catch {
                result = .failure(error)
            }
            guard let self, !Task.isCancelled else { return }
            switch result {
            case .failure(let problem): show(.failed(problem.description), notes: [])
            case .success(.noDifference): show(.noDifference, notes: [])
            case .success(.tooLarge(let bytes)): show(.tooLarge(bytes), notes: [])
            case .success(.files(let files, let truncated)):
                let rows = DiffRows(files)
                let notes = Self.notes(files, truncated: truncated)
                if rows.rows.isEmpty {
                    show(.noText, notes: notes)
                    return
                }
                if case .rows(let shown) = content, shown == rows, notes == self.notes { return }
                show(.rows(rows), notes: notes)
                guard let language else { return }
                let spans = await Self.highlight(rows, language: language)
                guard !Task.isCancelled, case .rows(let current) = content, current == rows else { return }
                self.spans = spans
                revision += 1
            }
        }
    }

    private func show(_ content: Content, notes: [Note]) {
        self.content = content
        self.notes = notes
        spans = []
        revision += 1
    }

    /// The status changed: the diff follows its change, or says it is gone.
    func statusChanged(_ status: GitStatus) {
        let current = status.changes(in: key.group).first { $0.path == key.path }
        guard let current else {
            // A load still running would show the change again.
            loading?.cancel()
            loadedSource = nil
            if content != .noDifference { show(.noDifference, notes: []) }
            return
        }
        change = current
        if source() == loadedSource, !content.isFailure { return }
        load()
    }

    private func source() -> Source {
        guard key.group != .staged else { return Source(change: change, fileSize: nil, fileDate: nil) }
        let attributes = try? FileManager.default.attributesOfItem(atPath: absolutePath)
        return Source(
            change: change, fileSize: (attributes?[.size] as? NSNumber)?.int64Value,
            fileDate: attributes?[.modificationDate] as? Date)
    }

    /// Both sides parsed separately, so a hunk's removed and added lines are
    /// each read as code of their own version.
    nonisolated static func highlight(_ rows: DiffRows, language: SyntaxLanguage) async -> [SyntaxSpan] {
        let old = rows.side(old: true)
        let new = rows.side(old: false)
        let oldSpans = await sideSpans(old.text, language: language)
        let newSpans = await sideSpans(new.text, language: language)
        return rows.viewSpans(newSpans, map: new.map, skipContext: false)
            + rows.viewSpans(oldSpans, map: old.map, skipContext: true)
    }

    /// A hunk in the middle of a PHP file has no `<?php`: the grammar would
    /// read it as HTML around PHP. The side is parsed after an opening tag,
    /// and the spans are moved back.
    nonisolated static func sideSpans(_ text: String, language: SyntaxLanguage) async -> [SyntaxSpan] {
        let prefix = language == .php && !text.hasPrefix("<?php") ? "<?php\n" : ""
        let shift = (prefix as NSString).length
        return await SyntaxHighlighter.spans(of: prefix + text, language: language).compactMap { span in
            guard span.range.location >= shift else { return nil }
            return SyntaxSpan(
                range: NSRange(location: span.range.location - shift, length: span.range.length), token: span.token)
        }
    }

    private static func notes(_ files: [GitFileDiff], truncated: Bool) -> [Note] {
        var notes: [Note] = []
        for file in files {
            if let from = file.renamedFrom { notes.append(.renamed(from: from, similarity: file.similarity)) }
            if file.isNewFile { notes.append(.newFile) }
            if file.isDeletedFile { notes.append(.deletedFile) }
            if file.isBinary { notes.append(.binary) }
            if let old = file.oldMode, let new = file.newMode, !file.isNewFile, !file.isDeletedFile {
                notes.append(.modeChanged(from: old, to: new))
            }
        }
        if truncated { notes.append(.truncated) }
        return notes
    }
}
