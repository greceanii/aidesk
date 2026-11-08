import AIDeskCore
import AppKit
import SwiftUI

/// The preview of a Markdown file (phase 21, F32): headings, lists, tables,
/// code, links and the project's images, read-only, redrawn shortly after
/// the text changes. Nothing in it runs and nothing is loaded from the
/// network on its own: a remote image is a box naming its host; a link to a
/// web page opens in the browser only on a click (`SECURITY.md`).
struct MarkdownPreview: View {
    let model: AppModel
    let document: TextDocument
    @State private var blocks: [MarkdownBlockAt] = []
    /// The document `blocks` were parsed from.
    @State private var parsed: DocumentKey?
    @State private var refused: String?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: DesignTokens.space10) {
                ForEach(blocks) { entry in
                    MarkdownBlockView(document: document, block: entry.block)
                }
            }
            .padding(DesignTokens.space16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .textSelection(.enabled)
        }
        .background(DesignTokens.islandBackground)
        .overlay(alignment: .bottom) {
            if let refused {
                FeedbackChip(kind: .warning, text: refused)
                    .padding(DesignTokens.space8)
                    .onTapGesture { self.refused = nil }
                    .accessibilityIdentifier("markdown-link-refused")
            }
        }
        .environment(
            \.openURL,
            OpenURLAction { url in
                refused = model.openMarkdownLink(url.absoluteString, from: document)
                return .handled
            }
        )
        // Parsed off the main actor, a moment after the last change. The
        // document is part of the key: two loaded files share a generation.
        .task(id: ParseKey(document: document.key, generation: document.textGeneration)) {
            // Typing waits for a pause; another document shows at once.
            if parsed == document.key { try? await Task.sleep(for: .milliseconds(250)) }
            guard !Task.isCancelled else { return }
            let key = document.key
            let text = document.storage.string
            let result = await Task.detached(priority: .userInitiated) { MarkdownBlocks.parse(text) }.value
            guard !Task.isCancelled else { return }
            blocks = result
            parsed = key
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("markdown-preview")
    }
}

private struct ParseKey: Hashable {
    let document: DocumentKey
    let generation: Int
}

private struct MarkdownBlockView: View {
    let document: TextDocument
    let block: MarkdownBlock

    var body: some View {
        switch block {
        case .heading(let level, let text):
            VStack(alignment: .leading, spacing: DesignTokens.space4) {
                Text(Self.inline(text)).font(Self.headingFont(level))
                if level <= 2 { Rectangle().fill(DesignTokens.separator).frame(height: 1) }
            }
            .padding(.top, level <= 2 ? DesignTokens.space6 : 0)
            .accessibilityAddTraits(.isHeader)
        case .paragraph(let text):
            Text(Self.inline(text)).font(DesignTokens.bodyFont)
        case .listItem(let depth, let marker, let text, let checked):
            HStack(alignment: .firstTextBaseline, spacing: DesignTokens.space6) {
                if let checked {
                    Image(systemName: checked ? "checkmark.square" : "square")
                        .foregroundStyle(DesignTokens.textMuted)
                } else {
                    Text(marker).foregroundStyle(DesignTokens.textMuted).monospacedDigit()
                }
                Text(Self.inline(text))
            }
            .font(DesignTokens.bodyFont)
            .padding(.leading, CGFloat(depth) * DesignTokens.space16 + DesignTokens.space4)
        case .quote(let text):
            Text(Self.inline(text))
                .font(DesignTokens.bodyFont)
                .foregroundStyle(DesignTokens.textSecondary)
                .padding(.leading, DesignTokens.space10)
                .overlay(alignment: .leading) {
                    Rectangle().fill(DesignTokens.separator).frame(width: 3)
                }
        case .code(_, let text):
            ScrollView(.horizontal, showsIndicators: false) {
                Text(verbatim: text)
                    .font(DesignTokens.factFont)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(DesignTokens.space8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                DesignTokens.insetBackground,
                in: RoundedRectangle(cornerRadius: DesignTokens.controlRadius, style: .continuous))
        case .table(let header, let rows):
            MarkdownTable(header: header, rows: rows)
        case .rule:
            Rectangle().fill(DesignTokens.separator).frame(height: 1)
        case .image(let alt, let source):
            MarkdownImageView(
                alt: alt, image: MarkdownImage.resolve(source, from: document.openedPath, root: document.root))
        }
    }

    static func headingFont(_ level: Int) -> Font {
        switch level {
        case 1: DesignTokens.markdownH1Font
        case 2: DesignTokens.markdownH2Font
        case 3: DesignTokens.markdownH3Font
        default: DesignTokens.bodyStrongFont
        }
    }

    /// Emphasis, code and links of one block; HTML stays text. Unparsable
    /// Markdown is shown as written.
    static func inline(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(
            allowsExtendedAttributes: false, interpretedSyntax: .inlineOnlyPreservingWhitespace,
            failurePolicy: .returnPartiallyParsedIfPossible)
        guard var parsed = try? AttributedString(markdown: text, options: options) else {
            return AttributedString(text)
        }
        // An image inside text is its alt text: images load only on a line of their own.
        for run in parsed.runs where run.imageURL != nil {
            parsed[run.range].imageURL = nil
        }
        return parsed
    }
}

private struct MarkdownTable: View {
    let header: [String]
    let rows: [[String]]

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
            GridRow {
                ForEach(Array(header.enumerated()), id: \.offset) { _, cell in
                    cellView(cell).font(DesignTokens.bodyStrongFont)
                }
            }
            .background(DesignTokens.insetBackground)
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                GridRow {
                    ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                        cellView(cell).font(DesignTokens.bodyFont)
                    }
                }
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.controlRadius, style: .continuous)
                .strokeBorder(DesignTokens.separator)
        )
        .accessibilityElement(children: .contain)
    }

    private func cellView(_ text: String) -> some View {
        Text(MarkdownBlockView.inline(text))
            .padding(.horizontal, DesignTokens.space8)
            .padding(.vertical, DesignTokens.space4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .border(DesignTokens.separator, width: 0.5)
    }
}

/// A project image, read from disk off the main actor and shown at most at
/// its own size; a remote one is never fetched.
private struct MarkdownImageView: View {
    let alt: String
    let image: MarkdownImage
    @State private var loaded: NSImage?
    @State private var problem: String?

    var body: some View {
        switch image {
        case .local(let path):
            Group {
                if let loaded {
                    Image(nsImage: loaded)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: min(loaded.size.width, 900), alignment: .leading)
                        .accessibilityLabel(alt.isEmpty ? (path as NSString).lastPathComponent : alt)
                } else {
                    box(
                        symbol: "photo", title: problem ?? (path as NSString).lastPathComponent,
                        detail: problem == nil ? nil : alt)
                }
            }
            .task(id: path) {
                let result = await Task.detached(priority: .utility) { Self.read(path) }.value
                switch result {
                case .success(let data): loaded = NSImage(data: data)
                case .failure(let error): problem = error.message
                }
                if loaded == nil, problem == nil { problem = "The image could not be read." }
            }
        case .remote(let host):
            box(
                symbol: "photo", title: "Not loaded: an image from the internet · \(host)",
                detail: "AIDesk never loads a remote image on its own.")
        case .refused(let reason):
            box(symbol: "exclamationmark.triangle", title: alt.isEmpty ? "Image not shown" : alt, detail: reason)
        }
    }

    private func box(symbol: String, title: String, detail: String?) -> some View {
        HStack(alignment: .top, spacing: DesignTokens.space8) {
            Image(systemName: symbol).foregroundStyle(DesignTokens.textMuted)
            VStack(alignment: .leading, spacing: DesignTokens.space2) {
                Text(title).foregroundStyle(DesignTokens.textPrimary)
                if let detail { Text(detail).foregroundStyle(DesignTokens.textSecondary) }
            }
        }
        .font(DesignTokens.secondaryFont)
        .padding(DesignTokens.space8)
        .background(
            DesignTokens.insetBackground,
            in: RoundedRectangle(cornerRadius: DesignTokens.controlRadius, style: .continuous)
        )
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("markdown-image-box")
    }

    struct ReadProblem: Error {
        let message: String
    }

    nonisolated static func read(_ path: String) -> Result<Data, ReadProblem> {
        let size = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? NSNumber)?.int64Value
        guard let size else {
            return .failure(ReadProblem(message: "\((path as NSString).lastPathComponent) is missing."))
        }
        guard size <= MarkdownImage.maximumBytes else {
            return .failure(ReadProblem(message: "\((path as NSString).lastPathComponent) is larger than 20 MB."))
        }
        guard let data = FileManager.default.contents(atPath: path) else {
            return .failure(ReadProblem(message: "\((path as NSString).lastPathComponent) could not be read."))
        }
        return .success(data)
    }
}
