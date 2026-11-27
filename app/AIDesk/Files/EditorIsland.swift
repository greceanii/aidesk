import AIDeskCore
import AppKit
import SwiftUI

/// The editor island above the terminals (`UX.md`, "Files"; the mockup's
/// file editor): the shown workspace's file tabs, the open file's path and
/// actions, what is wrong with it, its text and its format.
///
/// A text file opens editable and is saved as you type (phase 10, ADR-013);
/// the limited files of 06.7 are read-only. Every save is atomic and refuses
/// to overwrite a file changed on disk; the banner then offers to reload it
/// or to overwrite it, explicitly (06.5), and the file's autosave waits.
struct EditorIsland: View {
    let model: AppModel
    let workspace: WorkspaceID

    var body: some View {
        let tabs = model.documents.tabs(of: workspace)
        let diff = model.documents.diffs[workspace]
        let showsDiff = model.documents.selectedDiff(of: workspace) != nil
        let document = showsDiff ? nil : model.documents.selectedDocument(of: workspace)
        VStack(spacing: 0) {
            FileTabRow(model: model, tabs: tabs, selected: document, diff: diff, isDiffSelected: showsDiff)
            if showsDiff, let diff {
                DiffPane(model: model, diff: diff)
            } else if let document {
                EditorToolbar(model: model, document: document)
                if document.find.isShown, document.content == .text, !document.showsPicture {
                    EditorFindBar(document: document)
                }
                EditorBanners(model: model, document: document)
                EditorContent(model: model, document: document)
                EditorStatusLine(document: document, autosave: model.editorSettings.autosave)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("editor")
    }
}

/// The file tabs of the shown workspace: pills like the session tabs, with
/// a dot for unsaved changes and a close button.
private struct FileTabRow: View {
    let model: AppModel
    let tabs: [TextDocument]
    let selected: TextDocument?
    /// The workspace's diff tab (phase 07), after the files.
    let diff: DiffDocument?
    let isDiffSelected: Bool

    var body: some View {
        HStack(spacing: 2) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(tabs) { document in
                        FileTab(model: model, document: document, isSelected: document === selected)
                    }
                    if let diff {
                        DiffTab(model: model, diff: diff, isSelected: isDiffSelected)
                    }
                }
            }
            Button {
                if let workspace = model.files?.workspace { model.documents.hiddenEditors.insert(workspace) }
                model.shell.terminalFocusRequest += 1
            } label: {
                Image(systemName: "chevron.down")
                    .frame(width: 24, height: DesignTokens.tabHeight)
            }
            .buttonStyle(HoverButtonStyle())
            .help("Hide the editor; the files stay open (Show Editor in the View menu)")
            .accessibilityLabel("Hide Editor")
            .accessibilityIdentifier("hide-editor")
        }
        .padding(.horizontal, 4)
        .frame(height: DesignTokens.tabRowHeight)
        .separatorBelow()
    }
}

private struct FileTab: View {
    let model: AppModel
    let document: TextDocument
    let isSelected: Bool
    @State private var isHovered = false
    @Environment(\.appearsActive) private var windowIsKey

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: document.viewKind == .picture || document.viewKind == .svg ? "photo" : "doc.text")
                .imageScale(.small)
                .foregroundStyle(DesignTokens.textMuted)
            Text(document.fileName)
                .lineLimit(1)
                .foregroundStyle(DesignTokens.textPrimary)
                .opacity(isSelected ? 1 : DesignTokens.tabUnselectedTitleOpacity)
            if document.isDirty && !isHovered {
                Circle()
                    .fill(DesignTokens.accent)
                    .frame(width: DesignTokens.statusDotSize, height: DesignTokens.statusDotSize)
                    .accessibilityLabel("unsaved changes")
            } else {
                Button {
                    model.requestClose(document)
                } label: {
                    Image(systemName: "xmark")
                        .imageScale(.small)
                        .frame(width: 14, height: 14)
                }
                .buttonStyle(HoverButtonStyle(radius: DesignTokens.controlRadius))
                .opacity(isHovered || isSelected ? 1 : 0)
                .help("Close the file")
                .accessibilityLabel("Close \(document.fileName)")
            }
        }
        .padding(.horizontal, 10)
        .frame(minWidth: 80, maxWidth: 220, minHeight: DesignTokens.tabHeight, alignment: .leading)
        .background { TabShape(fill: fill, border: border) }
        .contentShape(Rectangle())
        .padding(.horizontal, DesignTokens.tabSpacing)
        .onTapGesture { model.documents.select(document) }
        .onHover { isHovered = $0 }
        .help("\(document.relativePath)\(document.isDirty ? " · unsaved changes" : "")")
        .islandContextMenu(model: model) { DocumentActions.entries(model: model, document: document) }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("file-tab")
        .accessibilityLabel(document.fileName)
        .accessibilityValue((document.isDirty ? "unsaved changes" : "saved") + (isSelected ? ", selected" : ""))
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

/// The path of the open file, its mode and its actions.
private struct EditorToolbar: View {
    let model: AppModel
    let document: TextDocument

    var body: some View {
        HStack(spacing: 8) {
            Text(document.relativePath)
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textMuted)
                .lineLimit(1)
                .truncationMode(.head)
                .help(document.openedPath)
                .textSelection(.enabled)
                .accessibilityIdentifier("editor-path")
            if let reason = document.readOnlyReason, !document.showsPicture {
                FeedbackChip(kind: .info, text: "Read-only")
                    .help(reason)
                    .accessibilityIdentifier("editor-mode")
            } else if !model.editorSettings.autosave && document.isDirty {
                FeedbackChip(kind: .warning, text: "Unsaved")
                    .accessibilityIdentifier("editor-mode")
            }
            Spacer(minLength: 4)
            if showsZoom {
                // A picture's or an SVG preview's size and zoom (phase 22, F38).
                ImageZoomBar(document: document)
            }
            if document.viewKind == .picture, document.showsImageAsText {
                Button("Show Picture") { document.showsImageAsText = false }
                    .accessibilityIdentifier("picture-show")
            }
            if document.viewKind.hasViewModes, case .text = document.content {
                // Code / Split / Preview (phase 21, F32; the user's choice A);
                // SVG the same (phase 22, F38).
                Picker(
                    document.viewKind == .svg ? "SVG view" : "Markdown view",
                    selection: Binding(
                        get: { model.markdownMode(of: document) },
                        set: { model.setMarkdownMode($0, of: document) })
                ) {
                    Text("Code").tag(MarkdownViewMode.code)
                    Text("Split").tag(MarkdownViewMode.split)
                    Text("Preview").tag(MarkdownViewMode.preview)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .help("Show the text, the text and its preview, or the preview")
                .accessibilityIdentifier(document.viewKind == .svg ? "svg-mode" : "markdown-mode")
            }
            if !model.editorSettings.autosave && document.isEditable {
                // Save as you type is off (Settings → Editor): saving is the user's.
                Button("Save") { Task { await document.save() } }
                    .buttonStyle(.borderedProminent)
                    .disabled(!document.isDirty)
                    .help("Save the file (⌘S while the text has the focus)")
                    .accessibilityIdentifier("editor-save")
            }
            IslandMenuButton {
                DocumentActions.entries(model: model, document: document)
            } label: {
                Image(systemName: "ellipsis")
                    .frame(
                        width: DesignTokens.iconButtonSize + DesignTokens.space2, height: DesignTokens.iconButtonSize
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(HoverButtonStyle(radius: DesignTokens.controlRadius))
            .help("File actions")
            .accessibilityLabel("File Actions")
            .accessibilityIdentifier("file-actions")
        }
        .controlSize(.small)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .frame(minHeight: DesignTokens.barHeight)
        .separatorBelow()
    }

    private var showsZoom: Bool {
        // Only over a drawn picture: not over "could not read" (as `EditorContent`).
        if document.showsPicture { return document.content == .binary || document.content == .text }
        return document.viewKind == .svg && document.content == .text && model.markdownMode(of: document) != .code
    }
}

/// What can be done to an open file: the tab's context menu and the ⋯ menu.
@MainActor
enum DocumentActions {
    @MenuBuilder static func entries(model: AppModel, document: TextDocument) -> [MenuEntry] {
        let target = model.pathTarget
        MenuEntry.button(
            target.map { "Insert @Path in “\($0.title)”" } ?? "Insert @Path in Terminal", isEnabled: target != nil
        ) { model.insertPath(document.openedPath, asMention: true) }
        MenuEntry.button(
            target.map { "Insert Path in “\($0.title)”" } ?? "Insert Path in Terminal", isEnabled: target != nil
        ) { model.insertPath(document.openedPath, asMention: false) }
        MenuEntry.divider
        MenuEntry.button("Copy Path") { FileActions.copy(document.openedPath) }
        MenuEntry.button("Copy Relative Path") { FileActions.copy(document.relativePath) }
        MenuEntry.button("Show in Finder") { FileActions.reveal(document.openedPath) }
        MenuEntry.divider
        MenuEntry.button("Save Now", isEnabled: document.isEditable && document.isDirty) {
            Task { await document.save() }
        }
        MenuEntry.button("Revert to Opened Version…", isEnabled: document.openedText != nil && document.isEditable) {
            model.shell.revertingDocument = document
        }
        if !model.editorSettings.autosave {
            // Save as you type is off: unsaved changes can go without a write.
            MenuEntry.button("Discard Unsaved Changes…", isEnabled: document.isEditable && document.isDirty) {
                model.shell.discardingDocument = document
            }
        }
        MenuEntry.button("Reload from Disk", isEnabled: !document.isDirty) { Task { await document.load() } }
        MenuEntry.button("Close File") { model.requestClose(document) }
    }
}

/// The states of 06.5, 06.7 and 06.10, each with what can be done.
private struct EditorBanners: View {
    let model: AppModel
    let document: TextDocument

    var body: some View {
        VStack(spacing: 4) {
            if document.offersEditAnyway {
                banner(
                    .warning, "link", "A link outside this project",
                    "It leads to \(document.realPath). Typing here would change that file, so editing is off.",
                    id: "editor-outside-link"
                ) {
                    Button("Edit Anyway") { document.allowEditingOutsideTheProject() }
                        .help("Turn editing on for this file for as long as it is open")
                        .accessibilityIdentifier("outside-link-edit")
                    Button("Show in Finder") { FileActions.reveal(document.realPath) }
                }
            }
            if let recovered = document.recoveredDraft {
                banner(
                    recovered.fileChanged ? .warning : .info, "arrow.uturn.backward.circle",
                    recovered.fileChanged
                        ? "Unsaved changes recovered · the file changed since" : "Unsaved changes recovered",
                    recoveredDetail(recovered), id: "editor-recovered"
                ) {
                    Button("Restore Changes") { document.restoreDraft() }
                        .help("Keep the recovered text and save it")
                        .accessibilityIdentifier("draft-restore")
                    Button("Discard") { document.discardDraft() }
                        .help("Show the file as it is on disk; the recovered text is deleted")
                        .accessibilityIdentifier("draft-discard")
                }
            }
            switch document.diskState {
            case .changed:
                banner(
                    .warning, "exclamationmark.triangle", "The file changed on disk",
                    "Another program changed it after it was opened. Your changes are kept here, and the file "
                        + "keeps the other version: nothing is saved until you choose.", id: "editor-conflict"
                ) {
                    Button("Reload from Disk") { Task { await document.load() } }
                        .help("Discard your changes and show the file as it is on disk")
                        .accessibilityIdentifier("conflict-reload")
                    Button("Overwrite") { Task { await document.overwrite() } }
                        .help("Save your text over the other version")
                        .accessibilityIdentifier("conflict-overwrite")
                }
            case .deleted:
                banner(
                    .warning, "trash", "The file was deleted on disk",
                    document.isDirty
                        ? "Your changes are kept here; saving writes the file again."
                        : document.showsPicture
                            ? "The picture shown is what it had." : "The text shown is what it had.",
                    id: "editor-deleted"
                ) {
                    Button("Save to Recreate") { Task { await document.saveRecreating() } }
                        .disabled(document.content != .text)
                        .accessibilityIdentifier("deleted-recreate")
                    // Unsaved changes are asked about, as every other close.
                    Button("Close") { model.requestClose(document) }
                }
            case .inSync:
                EmptyView()
            }
            if let problem = document.problem {
                banner(.error, "xmark.octagon", "Not saved", problem, id: "editor-problem") {
                    Button("Try Again") { Task { await document.save() } }
                        .accessibilityIdentifier("problem-retry")
                    Button("Dismiss") { document.problem = nil }
                }
            }
            // A picture is read whole by ImageIO, whatever the text preview's limit.
            if document.isTruncated, !document.showsPicture {
                banner(
                    .info, "doc.text.magnifyingglass", "Large file: only the start is shown",
                    "\(size(document.fileSize)) — the first \(size(Int64(FileOpenPolicy.previewLimit))) is shown, "
                        + "read-only. Open it in another app to see all of it.", id: "editor-truncated"
                ) {
                    Button("Show in Finder") { FileActions.reveal(document.openedPath) }
                }
            }
            if document.showsPicture, let facts = document.image.shownFacts, facts.isReduced {
                banner(
                    .info, "info.circle", "Shown as a reduced copy",
                    "The picture is \(facts.width) × \(facts.height) "
                        + "(\(size(ImageLimits.decodedBytes(width: facts.width, height: facts.height))) decoded).",
                    id: "picture-reduced"
                ) { EmptyView() }
            }
            if document.format?.encoding == .unknown8Bit {
                banner(
                    .warning, "textformat", "Not UTF-8 or UTF-16 text",
                    "Shown as ISO Latin 1, so some characters may look wrong; editing is off.", id: "editor-encoding"
                ) { EmptyView() }
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, hasBanner ? 6 : 0)
    }

    private func recoveredDetail(_ recovered: TextDocument.RecoveredDraft) -> String {
        let time = recovered.savedAt.formatted(date: .abbreviated, time: .standard)
        if recovered.fileChanged {
            return "AIDesk kept these changes at \(time), before they were saved, and the file changed on disk "
                + "since. Restore Changes keeps your text as a conflict to resolve; Discard shows the file as it is."
        }
        return "AIDesk kept these changes at \(time), before they were saved. Restore Changes keeps and saves "
            + "them; Discard shows the file as it is on disk."
    }

    private var hasBanner: Bool {
        document.offersEditAnyway || document.recoveredDraft != nil || document.diskState != .inSync
            || document.problem != nil
            || (document.isTruncated && !document.showsPicture)
            || document.format?.encoding == .unknown8Bit
            || (document.showsPicture && document.image.shownFacts?.isReduced == true)
    }

    private func size(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private func banner(
        _ kind: FeedbackKind, _ symbol: String, _ title: String, _ detail: String, id: String,
        @ViewBuilder actions: () -> some View
    ) -> some View {
        FeedbackBanner(kind: kind) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: symbol)
                    .foregroundStyle(kind.foreground)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(DesignTokens.secondaryFont.weight(.semibold))
                        .foregroundStyle(DesignTokens.textPrimary)
                    Text(detail)
                        .font(DesignTokens.secondaryFont)
                        .foregroundStyle(DesignTokens.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .textSelection(.enabled)
                Spacer(minLength: 8)
                HStack(spacing: 6) { actions() }
                    .controlSize(.small)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(id)
    }
}

/// The text, or why there is none.
private struct EditorContent: View {
    let model: AppModel
    let document: TextDocument

    var body: some View {
        if document.showsPicture, document.content == .binary || document.content == .text {
            // A picture, whatever its bytes decode as (phase 22, F38).
            PictureView(model: model, document: document)
                // Its state (the decoded picture, the frame) is one file's:
                // switching tabs must not keep the other file's picture.
                .id(document.key)
        } else {
            content
        }
    }

    @ViewBuilder private var content: some View {
        switch document.content {
        case .loading:
            message("Reading \(document.fileName)…", symbol: "hourglass")
        case .binary:
            message(
                "\(document.fileName) is a binary file (\(ByteCountFormatter.string(fromByteCount: document.fileSize, countStyle: .file))). It is not shown as text.",
                symbol: "doc.zipper")
        case .failed(let reason):
            message("\(reason) Nothing was changed on disk.", symbol: "exclamationmark.triangle")
        case .text:
            if document.viewKind.hasViewModes {
                switch model.markdownMode(of: document) {
                case .code: code
                case .split:
                    HStack(spacing: 0) {
                        code
                        Rectangle().fill(DesignTokens.separator).frame(width: 1)
                        preview
                    }
                case .preview: preview
                }
            } else {
                code
            }
        }
    }

    @ViewBuilder private var preview: some View {
        if document.viewKind == .svg {
            SVGPreview(model: model, document: document)
        } else {
            MarkdownPreview(model: model, document: document)
        }
    }

    private var code: some View {
        CodeTextView(
            document: document, isEditable: document.isEditable, highlightRevision: document.highlightRevision,
            highlight: document.highlight, findRevision: document.find.drawRevision, reveal: document.reveal,
            onFocusChange: { focused in model.editorFocusChanged(focused, document: document) }
        )
        .clipped()
        .id(document.key)
    }

    private func message(_ text: String, symbol: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(DesignTokens.textMuted)
            Text(text)
                .foregroundStyle(DesignTokens.textMuted)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("editor-message")
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Language · encoding · line endings · highlighting · whether it is saved.
private struct EditorStatusLine: View {
    let document: TextDocument
    let autosave: Bool

    var body: some View {
        HStack(spacing: 12) {
            Text(parts.joined(separator: " · "))
                .accessibilityIdentifier("editor-format")
            if case .plain(let reason?) = document.highlight {
                Text(reason)
                    .foregroundStyle(DesignTokens.textWarning)
                    .accessibilityIdentifier("editor-highlight-note")
            }
            Spacer(minLength: 4)
            if let state = saveState {
                Text(state.text)
                    .foregroundStyle(state.isProblem ? DesignTokens.textWarning : DesignTokens.textMuted)
                    .accessibilityIdentifier("editor-saved")
            }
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

    /// "Saving…", "Saved 12:04:05" or "Not saved — <reason>" (10.11).
    private var saveState: (text: String, isProblem: Bool)? {
        if document.isSaving { return ("Saving…", false) }
        if document.recoveredDraft != nil { return ("Not saved — recovered changes", true) }
        if document.isDirty {
            switch document.diskState {
            case .changed: return ("Not saved — the file changed on disk", true)
            case .deleted: return ("Not saved — the file was deleted on disk", true)
            case .inSync: break
            }
            if let error = document.writeError, document.problem != nil { return ("Not saved — \(error)", true) }
            if !autosave { return ("Not saved", false) }
        }
        return document.savedAt.map { ("Saved \($0.formatted(date: .omitted, time: .standard))", false) }
    }

    private var parts: [String] {
        if document.showsPicture { return ["\(FileViewKind.formatName(of: document.openedPath)) image"] }
        var parts = [document.language?.displayName ?? (document.viewKind == .svg ? "SVG" : "Plain text")]
        if let format = document.format { parts.append(format.displayName) }
        parts.append("\(document.lines.count) lines")
        return parts
    }
}

/// Finder and the pasteboard, for the file menus.
@MainActor
enum FileActions {
    /// The general pasteboard; a pasteboard of its own in a measurement.
    static var pasteboard = NSPasteboard.general

    static func copy(_ text: String) {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    static func reveal(_ path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(filePath: path)])
    }
}
