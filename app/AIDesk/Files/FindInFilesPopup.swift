import AIDeskCore
import AppKit
import SwiftUI

/// The Find in Files popup (Shift+Cmd+F; phase 21, F33, the user's choice
/// A): over the window, for the shown workspace's files. The results are
/// grouped by file, with the selected line's neighbours on the right. A
/// click or ↩ opens the file at the line and closes the popup; ⌘-click or
/// ⌘↩ opens it and keeps the popup; ↑ / ↓ move; Escape closes.
struct FindInFilesPopup: View {
    let model: AppModel
    static let width: CGFloat = 900
    static let height: CGFloat = 540
    @State private var highlighted: FileContentMatch.ID?

    var body: some View {
        @Bindable var find = model.findInFiles
        let root = model.files?.root
        let groups = find.groups
        let rows = groups.flatMap(\.matches)
        let selected = rows.first { $0.id == highlighted }
        VStack(alignment: .leading, spacing: 0) {
            header
            HStack(spacing: DesignTokens.space6) {
                FindField(
                    text: $find.text, placeholder: "Find in the project’s files", identifier: "find-in-files-field",
                    focusRequest: find.focusRequest,
                    onMove: { move(by: $0, in: rows) },
                    onSubmit: { _ in open(selected, keepsOpen: false) },
                    onCommandReturn: { open(selected, keepsOpen: true) },
                    onCancel: close
                )
                FindOptionToggles(matchCase: $find.matchCase, wholeWords: $find.wholeWords, regex: $find.regex)
            }
            .frame(height: DesignTokens.tabHeight)
            .padding(.horizontal, DesignTokens.space12)
            .padding(.top, DesignTokens.space8)
            HStack(spacing: DesignTokens.space6) {
                if find.isSearching { ProgressView().controlSize(.mini) }
                Text(find.summary)
                    .foregroundStyle(find.problem == nil ? DesignTokens.textMuted : DesignTokens.textError)
                    .accessibilityIdentifier("find-in-files-summary")
            }
            .font(DesignTokens.secondaryFont)
            .padding(.horizontal, DesignTokens.space12)
            .padding(.vertical, DesignTokens.space6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .separatorBelow()
            HStack(spacing: 0) {
                FindResultList(
                    groups: groups, highlighted: $highlighted,
                    open: { match, keepsOpen in open(match, keepsOpen: keepsOpen) }
                )
                .frame(width: 420)
                Rectangle().fill(DesignTokens.separator).frame(width: 1)
                if let selected, let resultRoot = find.resultKey?.root {
                    FindResultPreview(root: resultRoot, match: selected, query: find.resultKey?.query ?? find.query)
                } else {
                    Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxHeight: .infinity)
            footer
        }
        .frame(width: Self.width, height: Self.height)
        .task(id: FindInFiles.Key(root: root ?? "", query: find.query)) {
            guard let root else { return }
            await find.search(root: root)
        }
        .onChange(of: find.resultKey, initial: true) { highlighted = rows.first?.id }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("find-in-files")
    }

    private var header: some View {
        HStack(spacing: DesignTokens.space8) {
            Text("Find in Files")
                .font(DesignTokens.bodyStrongFont)
                .foregroundStyle(DesignTokens.textPrimary)
            if let files = model.files {
                Text(
                    verbatim:
                        "\(files.projectName) · \(files.environment) · \((files.root as NSString).abbreviatingWithTildeInPath)"
                )
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textMuted)
                .lineLimit(1)
                .truncationMode(.middle)
                .accessibilityIdentifier("find-in-files-scope")
            }
            Spacer()
            Button(action: close) {
                Image(systemName: "xmark")
                    .frame(width: DesignTokens.iconButtonSize, height: DesignTokens.iconButtonSize)
            }
            .buttonStyle(HoverButtonStyle(radius: DesignTokens.controlRadius))
            .accessibilityLabel("Close")
            .accessibilityIdentifier("popup-close")
        }
        .padding([.horizontal, .top], DesignTokens.space12)
    }

    private var footer: some View {
        let result = model.findInFiles.result
        var skipped = ["vendor, node_modules and ignored files skipped"]
        if result.skippedLarge > 0 { skipped.append("\(result.skippedLarge) over 10 MB") }
        if result.skippedBinary > 0 { skipped.append("\(result.skippedBinary) binary") }
        if result.unreadable > 0 { skipped.append("\(result.unreadable) unreadable") }
        return HStack {
            Text(verbatim: skipped.joined(separator: " · "))
                .lineLimit(1)
                .accessibilityIdentifier("find-in-files-skipped")
            Spacer()
            Text("↩ Open in Editor · ⌘↩ Keep Open · Esc closes")
                .foregroundStyle(DesignTokens.textSecondary)
        }
        .font(DesignTokens.secondaryFont)
        .foregroundStyle(DesignTokens.textMuted)
        .padding(.horizontal, DesignTokens.space12)
        .padding(.vertical, DesignTokens.space6)
        .separatorAbove()
    }

    private func move(by delta: Int, in rows: [FileContentMatch]) {
        guard !rows.isEmpty else { return }
        let index = rows.firstIndex { $0.id == highlighted } ?? -1
        highlighted = rows[min(max(0, index + delta), rows.count - 1)].id
    }

    private func open(_ match: FileContentMatch?, keepsOpen: Bool) {
        guard let match, let root = model.findInFiles.resultKey?.root else { return }
        highlighted = match.id
        if model.openFindResult(match, root: root), !keepsOpen { close() }
    }

    private func close() {
        model.shell.showsFindInFiles = false
    }
}

/// The results, a header per file and a row per line.
private struct FindResultList: View {
    let groups: [FindInFiles.Group]
    @Binding var highlighted: FileContentMatch.ID?
    let open: (FileContentMatch, _ keepsOpen: Bool) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(groups) { group in
                        HStack(spacing: DesignTokens.space6) {
                            Text(verbatim: group.name)
                                .font(DesignTokens.secondaryStrongFont)
                                .foregroundStyle(DesignTokens.textPrimary)
                            Text(verbatim: group.folder)
                                .font(DesignTokens.secondaryFont)
                                .foregroundStyle(DesignTokens.textMuted)
                                .truncationMode(.head)
                            Spacer(minLength: DesignTokens.space4)
                            Text(verbatim: "\(group.matches.count)")
                                .font(DesignTokens.secondaryFont)
                                .foregroundStyle(DesignTokens.textMuted)
                                .monospacedDigit()
                        }
                        .lineLimit(1)
                        .padding(.horizontal, DesignTokens.space12)
                        .padding(.top, DesignTokens.space8)
                        .padding(.bottom, DesignTokens.space2)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("find-in-files-file")
                        ForEach(group.matches) { match in
                            FindResultRow(match: match, isHighlighted: match.id == highlighted, open: open)
                                .id(match.id)
                        }
                    }
                }
                .padding(.bottom, DesignTokens.space8)
            }
            .onChange(of: highlighted) {
                if let highlighted { proxy.scrollTo(highlighted) }
            }
        }
    }
}

private struct FindResultRow: View {
    let match: FileContentMatch
    let isHighlighted: Bool
    let open: (FileContentMatch, _ keepsOpen: Bool) -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DesignTokens.space8) {
            Text(verbatim: "\(match.line)")
                .foregroundStyle(DesignTokens.textMuted)
                .monospacedDigit()
                .frame(minWidth: 32, alignment: .trailing)
            Text(FindMarks.marked(match.text, ranges: match.ranges, trimsIndent: true))
                .foregroundStyle(DesignTokens.textPrimary)
                .lineLimit(1)
        }
        .font(DesignTokens.factFont)
        .padding(.horizontal, DesignTokens.space8)
        .padding(.vertical, DesignTokens.space2)
        .frame(maxWidth: .infinity, minHeight: DesignTokens.rowHeight, alignment: .leading)
        .background(RowBackground(isSelected: isHighlighted, isHovered: isHovered))
        .contentShape(Rectangle())
        .padding(.horizontal, DesignTokens.rowSelectionInset)
        .onHover { isHovered = $0 }
        .onTapGesture {
            open(match, NSApp.currentEvent?.modifierFlags.contains(.command) == true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("find-in-files-row")
    }
}

/// The lines around the selected result, its matches marked; read from
/// disk off the main actor, once for the results of the same file.
private struct FindResultPreview: View {
    let root: String
    let match: FileContentMatch
    let query: TextQuery
    @State private var lines: [(number: Int, text: String)] = []
    /// The file read last: ↑ / ↓ through its results do not read it again.
    @State private var file: (path: String, lines: [Substring])?

    private nonisolated static let around = 7

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: match.path)
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textMuted)
                .lineLimit(1)
                .truncationMode(.head)
                .padding(.horizontal, DesignTokens.space12)
                .padding(.vertical, DesignTokens.space6)
            ScrollView([.horizontal, .vertical]) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(lines, id: \.number) { line in
                        HStack(alignment: .firstTextBaseline, spacing: DesignTokens.space8) {
                            Text(verbatim: "\(line.number)")
                                .foregroundStyle(
                                    line.number == match.line
                                        ? DesignTokens.editorLineNumberCurrent : DesignTokens.editorLineNumber
                                )
                                .monospacedDigit()
                                .frame(minWidth: 32, alignment: .trailing)
                            Text(FindMarks.marked(line.text, query: query))
                                .foregroundStyle(DesignTokens.editorForeground)
                                .fixedSize()
                        }
                        .padding(.horizontal, DesignTokens.space8)
                        .padding(.vertical, 1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            line.number == match.line
                                ? AnyShapeStyle(DesignTokens.editorCaretRow) : AnyShapeStyle(.clear))
                    }
                }
                .font(DesignTokens.factFont)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(DesignTokens.editorBackground)
        .task(id: match.id) {
            let path = LocalFileWorkspace.join(root, match.path)
            let all: [Substring]
            if let file, file.path == path {
                all = file.lines
            } else {
                all = await Task.detached(priority: .userInitiated) { Self.read(path) }.value
                guard !Task.isCancelled else { return }
                file = (path, all)
            }
            lines = Self.lines(of: all, around: match.line)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("find-in-files-preview")
    }

    nonisolated static func read(_ path: String) -> [Substring] {
        let size = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? NSNumber)?.int64Value ?? 0
        guard size <= FileContentSearch.maximumFileBytes, let data = FileManager.default.contents(atPath: path)
        else { return [] }
        var all: [Substring] = []
        String(decoding: data, as: UTF8.self).enumerateLines { line, _ in all.append(Substring(line)) }
        return all
    }

    static func lines(of all: [Substring], around line: Int) -> [(number: Int, text: String)] {
        let first = max(1, line - around)
        let last = min(all.count, line + around)
        guard first <= last else { return [] }
        return (first...last).map { number in
            let text = String(all[number - 1])
            let shown = (text as NSString).length > 400 ? (text as NSString).substring(to: 400) : text
            return (number, shown)
        }
    }
}

/// A line with its matches on the search colour.
enum FindMarks {
    /// Characters a row shows before its first match at most, and how many
    /// it keeps when it starts later.
    static let leadLimit = 40
    static let leadContext = 16

    static func marked(_ text: String, query: TextQuery) -> AttributedString {
        marked(text, ranges: (try? TextFind.ranges(in: text, query: query, limit: 50)) ?? [], trimsIndent: false)
    }

    static func marked(_ text: String, ranges: [NSRange], trimsIndent: Bool) -> AttributedString {
        let string = text as NSString
        var cursor = 0
        if trimsIndent {
            while cursor < string.length, string.character(at: cursor) == 0x20 || string.character(at: cursor) == 0x09 {
                cursor += 1
            }
        }
        var result = AttributedString()
        // A match far into a long line: the row starts shortly before it,
        // so the match is never cut off at the row's end.
        let sorted = ranges.sorted(by: { $0.location < $1.location })
        if trimsIndent, let first = sorted.first, first.location - cursor > leadLimit {
            cursor = first.location - leadContext
            result += AttributedString("…")
        }
        for range in sorted where NSMaxRange(range) > cursor {
            let start = max(range.location, cursor)
            guard NSMaxRange(range) <= string.length else { break }
            if start > cursor {
                result += AttributedString(string.substring(with: NSRange(location: cursor, length: start - cursor)))
            }
            var mark = AttributedString(
                string.substring(with: NSRange(location: start, length: NSMaxRange(range) - start)))
            mark.backgroundColor = DesignTokens.searchMatch.color
            result += mark
            cursor = NSMaxRange(range)
        }
        if cursor < string.length { result += AttributedString(string.substring(from: cursor)) }
        return result
    }
}
