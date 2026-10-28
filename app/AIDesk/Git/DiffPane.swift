import AIDeskCore
import SwiftUI

/// The diff tab of the editor island (phase 07): one per workspace, reused
/// for the next change opened, as the IDE's preview.
struct DiffTab: View {
    let model: AppModel
    let diff: DiffDocument
    let isSelected: Bool
    @State private var isHovered = false
    @Environment(\.appearsActive) private var windowIsKey

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "plus.forwardslash.minus")
                .imageScale(.small)
                .foregroundStyle(DesignTokens.textMuted)
            Text("\(diff.fileName) · \(diff.group.title)")
                .lineLimit(1)
                .foregroundStyle(DesignTokens.textPrimary)
                .opacity(isSelected ? 1 : DesignTokens.tabUnselectedTitleOpacity)
            Button {
                model.closeDiff()
            } label: {
                Image(systemName: "xmark")
                    .imageScale(.small)
                    .frame(width: 14, height: 14)
            }
            .buttonStyle(HoverButtonStyle(radius: DesignTokens.controlRadius))
            .opacity(isHovered || isSelected ? 1 : 0)
            .help("Close the diff")
            .accessibilityLabel("Close Diff")
            .accessibilityIdentifier("close-diff")
        }
        .padding(.horizontal, 10)
        .frame(minWidth: 80, maxWidth: 260, minHeight: DesignTokens.tabHeight, alignment: .leading)
        .background { TabShape(fill: fill, border: border) }
        .contentShape(Rectangle())
        .padding(.horizontal, DesignTokens.tabSpacing)
        .onTapGesture { model.documents.selectDiff(of: diff.key.workspace) }
        .onHover { isHovered = $0 }
        .help("\(diff.change.path) · \(diff.group.title) · read-only diff")
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("diff-tab")
        .accessibilityLabel("Diff of \(diff.fileName)")
        .accessibilityValue(diff.group.title + (isSelected ? ", selected" : ""))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var fill: AnyShapeStyle? {
        if isSelected {
            return AnyShapeStyle(
                windowIsKey ? DesignTokens.tabSelectedBackground : DesignTokens.tabSelectedInactiveBackground)
        }
        return isHovered ? AnyShapeStyle(DesignTokens.tabHoverBackground) : nil
    }

    private var border: AnyShapeStyle? {
        guard isSelected else { return nil }
        return AnyShapeStyle(windowIsKey ? DesignTokens.tabSelectedBorder : DesignTokens.tabSelectedInactiveBorder)
    }
}

/// A read-only diff: its path and group, what it cannot show as lines, the
/// rows, and a summary. Viewing a diff never changes the repository.
struct DiffPane: View {
    let model: AppModel
    let diff: DiffDocument

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            notes
            content
            statusLine
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("diff")
    }

    private var toolbar: some View {
        HStack(spacing: 8) {
            Text(diff.change.originalPath.map { "\($0) → \(diff.change.path)" } ?? diff.change.path)
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textMuted)
                .lineLimit(1)
                .truncationMode(.head)
                .help(diff.absolutePath)
                .textSelection(.enabled)
                .accessibilityIdentifier("diff-path")
            FeedbackChip(kind: .info, text: "\(diff.group.title) · read-only")
                .accessibilityIdentifier("diff-group")
            Spacer(minLength: 4)
            Button("Open File") { model.openChangedFile(diff.change) }
                .disabled(!FileManager.default.fileExists(atPath: diff.absolutePath))
                .help("Open the file as it is in the work tree, read-only")
                .accessibilityIdentifier("diff-open-file")
            IslandMenuButton {
                MenuEntry.button("Copy Path") { FileActions.copy(diff.absolutePath) }
                MenuEntry.button("Copy Relative Path") { FileActions.copy(diff.change.path) }
                MenuEntry.button(
                    "Show in Finder", isEnabled: FileManager.default.fileExists(atPath: diff.absolutePath)
                ) { FileActions.reveal(diff.absolutePath) }
                MenuEntry.divider
                MenuEntry.button("Reload Diff") { diff.load() }
                MenuEntry.button("Close Diff") { model.closeDiff() }
            } label: {
                Image(systemName: "ellipsis")
                    .frame(
                        width: DesignTokens.iconButtonSize + DesignTokens.space2, height: DesignTokens.iconButtonSize
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(HoverButtonStyle(radius: DesignTokens.controlRadius))
            .help("Diff actions")
            .accessibilityLabel("Diff Actions")
            .accessibilityIdentifier("diff-actions")
        }
        .controlSize(.small)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .frame(minHeight: DesignTokens.barHeight)
        .separatorBelow()
    }

    @ViewBuilder
    private var notes: some View {
        let items = diff.notes.map(Self.describe)
        if !items.isEmpty {
            VStack(spacing: 4) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    DiffNotice(kind: item.kind, symbol: item.symbol, title: item.title, detail: item.detail)
                }
            }
            .padding(.horizontal, 8)
            .padding(.top, 6)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("diff-notes")
        }
    }

    @ViewBuilder
    private var content: some View {
        switch diff.content {
        case .loading:
            message("Reading the diff of \(diff.fileName)…", symbol: "hourglass")
        case .rows(let rows):
            DiffTextView(rows: rows, spans: diff.spans, revision: diff.revision)
                .clipped()
                .id(diff.key)
        case .noText:
            message(noTextMessage, symbol: "doc")
        case .tooLarge(let bytes):
            VStack(spacing: 8) {
                message(
                    "\(diff.fileName) is \(size(bytes)): a diff above \(size(GitDiffLimits().maxFileBytes)) is not "
                        + "shown.", symbol: "doc.text.magnifyingglass")
                Button("Open File") { model.openChangedFile(diff.change) }
                    .disabled(!FileManager.default.fileExists(atPath: diff.absolutePath))
            }
        case .noDifference:
            message(
                "\(diff.change.path) has no \(diff.group.title.lowercased()) difference any more.",
                symbol: "checkmark.circle")
        case .failed(let reason):
            message("The diff could not be read: \(reason)", symbol: "exclamationmark.triangle")
        }
    }

    private var noTextMessage: String {
        if diff.notes.contains(.binary) { return "A binary file: no text diff." }
        if diff.notes.contains(.newFile) { return "A new empty file." }
        if diff.notes.contains(.deletedFile) { return "An empty file was deleted." }
        return "No line changed."
    }

    private var statusLine: some View {
        HStack(spacing: 12) {
            Text(summary)
                .accessibilityIdentifier("diff-summary")
            Spacer(minLength: 4)
            Text("Viewing a diff never stages or commits")
        }
        .font(DesignTokens.secondaryFont)
        .foregroundStyle(DesignTokens.textMuted)
        .lineLimit(1)
        .padding(.horizontal, 10)
        .frame(height: DesignTokens.statusBarHeight)
        .overlay(alignment: .top) {
            Rectangle().fill(DesignTokens.separator).frame(height: 1)
        }
    }

    private var summary: String {
        var parts = [diff.language?.displayName ?? "Plain text"]
        if case .rows(let rows) = diff.content {
            let added = rows.rows.filter { $0.kind == .added }.count
            let removed = rows.rows.filter { $0.kind == .removed }.count
            parts.append("+\(added) −\(removed) lines")
        }
        return parts.joined(separator: " · ")
    }

    private func message(_ text: String, symbol: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(DesignTokens.textMuted)
            Text(text)
                .foregroundStyle(DesignTokens.textMuted)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("diff-message")
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func size(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private static func describe(_ note: DiffDocument.Note) -> (
        kind: FeedbackKind, symbol: String, title: String, detail: String
    ) {
        switch note {
        case .renamed(let from, let similarity):
            (.info, "arrow.right", "Renamed", "From \(from)" + (similarity.map { ", \($0)% similar" } ?? ""))
        case .newFile: (.info, "doc.badge.plus", "New file", "The whole file is added.")
        case .deletedFile: (.info, "trash", "Deleted file", "The whole file is removed.")
        case .binary: (.info, "doc.zipper", "Binary file", "Its contents differ; there is no text diff.")
        case .modeChanged(let from, let to): (.info, "lock.open", "Mode changed", "\(from) → \(to)")
        case .truncated:
            (
                .warning, "scissors", "Diff cut",
                "Only the first \(GitDiffLimits().maxLines) lines are shown; open the file or a terminal for the rest."
            )
        }
    }
}

/// One line of what a diff cannot show as text.
private struct DiffNotice: View {
    let kind: FeedbackKind
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        FeedbackBanner(kind: kind, padding: EdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8)) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .foregroundStyle(kind.foreground)
                Text(title)
                    .font(DesignTokens.secondaryFont.weight(.semibold))
                    .foregroundStyle(DesignTokens.textPrimary)
                Text(detail)
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(DesignTokens.textMuted)
                    .lineLimit(2)
                Spacer(minLength: 0)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
