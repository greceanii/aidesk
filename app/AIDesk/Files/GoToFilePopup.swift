import AIDeskCore
import AppKit
import SwiftUI

/// Go to File (Shift+Cmd+O; phase 21, F33, as drawn on the board): a popup
/// over the window with Find File's search of the shown workspace's file
/// names (`FileSearch`, the same index and query as the side panel's field,
/// Cmd+P). ↑ / ↓ move, ↩ or a click opens the file and closes the popup,
/// Escape closes it.
struct GoToFilePopup: View {
    let model: AppModel
    @Bindable var search: FileSearch
    static let width: CGFloat = 560
    @State private var highlighted = 0

    var body: some View {
        let results = search.results
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: DesignTokens.space8) {
                Text("Go to File")
                    .font(DesignTokens.bodyStrongFont)
                    .foregroundStyle(DesignTokens.textPrimary)
                if let files = model.files {
                    Text(verbatim: "⇧⌘O · \(files.projectName) · \(files.environment)")
                        .font(DesignTokens.secondaryFont)
                        .foregroundStyle(DesignTokens.textMuted)
                        .lineLimit(1)
                }
                Spacer()
            }
            .padding([.horizontal, .top], DesignTokens.space12)
            FindField(
                text: $search.query, placeholder: "File name", identifier: "go-to-file-field",
                focusRequest: model.shell.goToFileFocusRequest,
                onMove: { delta in
                    highlighted = min(max(0, highlighted + delta), max(0, results.count - 1))
                },
                onSubmit: { _ in open(results.indices.contains(highlighted) ? results[highlighted] : nil) },
                onCancel: close
            )
            .frame(height: DesignTokens.tabHeight)
            .padding(.horizontal, DesignTokens.space12)
            .padding(.vertical, DesignTokens.space8)
            .separatorBelow()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(results.enumerated()), id: \.element.path) { index, match in
                            GoToFileRow(path: match.path, isHighlighted: index == highlighted)
                                .id(match.path)
                                .onTapGesture { open(match) }
                        }
                    }
                    .padding(DesignTokens.rowSelectionInset)
                }
                .onChange(of: highlighted) { _, index in
                    if results.indices.contains(index) { proxy.scrollTo(results[index].path) }
                }
            }
            .frame(height: 300)
            Text(verbatim: status)
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textMuted)
                .padding(.horizontal, DesignTokens.space12)
                .padding(.vertical, DesignTokens.space6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .separatorAbove()
                .accessibilityIdentifier("go-to-file-status")
        }
        .frame(width: Self.width)
        .onChange(of: search.query) { highlighted = 0 }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("go-to-file")
    }

    private var status: String {
        switch search.indexState {
        case .none: return "Type a file’s name · vendor, node_modules and generated folders skipped"
        case .building: return "Listing the files of this folder…"
        case .failed(let reason): return "Not searched: \(reason)"
        case .ready(let files, _, _):
            return "\(search.results.count) of \(files) files · vendor, node_modules and generated folders skipped"
        }
    }

    private func open(_ match: FileSearchIndex.Match?) {
        guard let match else { return }
        model.openFile(LocalFileWorkspace.join(search.root, match.path))
        close()
    }

    private func close() {
        model.shell.showsGoToFile = false
    }
}

private struct GoToFileRow: View {
    let path: String
    let isHighlighted: Bool
    @State private var isHovered = false

    var body: some View {
        let name = (path as NSString).lastPathComponent
        HStack(spacing: DesignTokens.space6) {
            Image(systemName: "doc.text")
                .imageScale(.small)
                .foregroundStyle(DesignTokens.fileTypeColor(of: name))
            Text(verbatim: name)
                .foregroundStyle(DesignTokens.textPrimary)
                .lineLimit(1)
                .layoutPriority(1)
            Text(verbatim: (path as NSString).deletingLastPathComponent)
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textMuted)
                .lineLimit(1)
                .truncationMode(.head)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, DesignTokens.space6)
        .frame(height: DesignTokens.rowHeight)
        .background { RowBackground(isSelected: isHighlighted, isHovered: isHovered) }
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .help(path)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(path)
        .accessibilityAddTraits(isHighlighted ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("go-to-file-row")
    }
}
