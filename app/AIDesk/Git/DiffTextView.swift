import AIDeskSyntax
import AppKit
import SwiftUI

/// A unified diff (07.6): one row per line, read-only and selectable, in the
/// editor's font, with the line backgrounds of `DESIGN-SYSTEM.md` ("Git
/// changes and diff") and the old and new line numbers in the gutter.
///
/// The colours are dynamic, so a theme switch only redraws.
struct DiffTextView: NSViewRepresentable {
    let rows: DiffRows
    let spans: [SyntaxSpan]
    /// Read so that SwiftUI updates the view when the rows or colours change.
    let revision: Int

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let textView = DiffNSTextView(frame: .zero)
        textView.configure()
        let scroll = NSScrollView()
        scroll.drawsBackground = true
        scroll.backgroundColor = DesignTokens.editorBackground.nsColor
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        scroll.documentView = textView
        let gutter = DiffGutter(textView: textView)
        scroll.verticalRulerView = gutter
        scroll.hasVerticalRuler = true
        scroll.rulersVisible = true
        scroll.setAccessibilityIdentifier("diff-scroll")
        scroll.contentView.postsBoundsChangedNotifications = true
        context.coordinator.gutter = gutter
        NotificationCenter.default.addObserver(
            context.coordinator, selector: #selector(Coordinator.visibleAreaChanged),
            name: NSView.boundsDidChangeNotification, object: scroll.contentView)
        context.coordinator.show(rows, spans: spans, revision: revision, in: textView, gutter: gutter)
        return scroll
    }

    static func dismantleNSView(_ scroll: NSScrollView, coordinator: Coordinator) {
        NotificationCenter.default.removeObserver(coordinator)
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let textView = scroll.documentView as? DiffNSTextView,
            let gutter = scroll.verticalRulerView as? DiffGutter
        else { return }
        context.coordinator.show(rows, spans: spans, revision: revision, in: textView, gutter: gutter)
    }

    @MainActor
    final class Coordinator: NSObject {
        private var shownRevision = -1
        weak var gutter: DiffGutter?

        /// The gutter follows a scroll.
        @objc func visibleAreaChanged(_ notification: Notification) {
            gutter?.needsDisplay = true
        }

        func show(_ rows: DiffRows, spans: [SyntaxSpan], revision: Int, in textView: DiffNSTextView, gutter: DiffGutter)
        {
            guard revision != shownRevision else { return }
            let sameRows = textView.rows == rows
            shownRevision = revision
            textView.rows = rows
            gutter.rows = rows
            let storage = textView.textStorage ?? NSTextStorage()
            if !sameRows {
                storage.setAttributedString(Self.attributed(rows))
            } else {
                // Only the colours changed: the scroll position stays.
                storage.addAttribute(
                    .foregroundColor, value: DesignTokens.editorForeground.nsColor,
                    range: NSRange(location: 0, length: storage.length))
                Self.colourMeta(rows, in: storage)
            }
            storage.beginEditing()
            for span in spans where NSMaxRange(span.range) <= storage.length {
                storage.addAttribute(
                    .foregroundColor, value: DesignTokens.syntaxColor(for: span.token).nsColor, range: span.range)
            }
            storage.endEditing()
            textView.needsDisplay = true
            gutter.needsDisplay = true
        }

        static func attributed(_ rows: DiffRows) -> NSAttributedString {
            let text = NSMutableAttributedString(
                string: rows.text,
                attributes: [.font: DesignTokens.editorFont, .foregroundColor: DesignTokens.editorForeground.nsColor])
            colourMeta(rows, in: text)
            return text
        }

        /// Hunk headers, file names and "No newline" in the muted text colour.
        static func colourMeta(_ rows: DiffRows, in text: NSMutableAttributedString) {
            for (index, row) in rows.rows.enumerated() where [.hunk, .file, .noNewline].contains(row.kind) {
                let range = NSRange(location: rows.starts[index], length: (row.text as NSString).length)
                text.addAttribute(.foregroundColor, value: DesignTokens.textMuted.nsColor, range: range)
            }
        }
    }
}

/// The diff's text view: read-only, no wrapping, the line backgrounds drawn
/// behind the text.
final class DiffNSTextView: NSTextView {
    var rows = DiffRows([])

    func configure() {
        isEditable = false
        isSelectable = true
        isRichText = false
        importsGraphics = false
        usesFindBar = true
        isIncrementalSearchingEnabled = true
        font = DesignTokens.editorFont
        backgroundColor = DesignTokens.editorBackground.nsColor
        selectedTextAttributes = [.backgroundColor: DesignTokens.editorSelection.nsColor]
        textContainerInset = NSSize(width: 4, height: 4)
        isHorizontallyResizable = true
        isVerticallyResizable = true
        maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        autoresizingMask = [.width]
        textContainer?.widthTracksTextView = false
        textContainer?.containerSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        layoutManager?.allowsNonContiguousLayout = true
        setAccessibilityIdentifier("diff-text")
    }

    /// The background of a row in the text area.
    static func background(for row: DiffRows.Row) -> ThemeColor? {
        switch row.kind {
        case .added: DesignTokens.diffInsertedBackground
        case .removed: DesignTokens.diffDeletedBackground
        case .hunk, .file: DesignTokens.diffSeparatorBackground
        case .context, .noNewline: nil
        }
    }

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        enumerateVisibleRows(in: rect) { row, fragment in
            guard let colour = Self.background(for: row) else { return }
            colour.nsColor.setFill()
            NSRect(x: rect.minX, y: fragment.minY, width: rect.width, height: fragment.height).fill()
        }
    }

    /// Every visible row with its line rectangle in this view's coordinates.
    func enumerateVisibleRows(in rect: NSRect, _ body: (DiffRows.Row, NSRect) -> Void) {
        guard let layoutManager, let textContainer, !rows.rows.isEmpty else { return }
        let glyphs = layoutManager.glyphRange(forBoundingRect: rect, in: textContainer)
        var lines: [(Int, NSRect)] = []
        var lastRow = -1
        layoutManager.enumerateLineFragments(forGlyphRange: glyphs) { fragment, _, _, glyphRange, _ in
            let character = layoutManager.characterIndexForGlyph(at: glyphRange.location)
            let index = self.rows.row(at: character)
            guard index != lastRow, self.rows.rows.indices.contains(index) else { return }
            lastRow = index
            lines.append((index, fragment))
        }
        for (index, fragment) in lines {
            var line = fragment
            line.origin.y += textContainerOrigin.y
            body(rows.rows[index], line)
        }
    }
}

/// The old and new line numbers beside a diff, on the row's background; a
/// modification block's numbers on `diffModifiedBackground`.
final class DiffGutter: NSRulerView {
    var rows = DiffRows([])

    init(textView: DiffNSTextView) {
        super.init(scrollView: textView.enclosingScrollView, orientation: .verticalRuler)
        clientView = textView
        ruleThickness = 72
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var isOpaque: Bool { true }

    override func drawHashMarksAndLabels(in rect: NSRect) {
        guard let textView = clientView as? DiffNSTextView else { return }
        DesignTokens.editorBackground.nsColor.setFill()
        bounds.fill()
        let font = DesignTokens.lineNumberFont
        let largest = rows.rows.reduce(0) { max($0, $1.oldNumber ?? 0, $1.newNumber ?? 0) }
        let digits = max(3, String(largest).count)
        let column = CGFloat(digits) * font.maximumAdvancement.width + 8
        let thickness = column * 2 + 8
        if abs(ruleThickness - thickness) > 0.5 {
            ruleThickness = thickness
            return
        }
        textView.enumerateVisibleRows(in: textView.visibleRect) { row, fragment in
            let top = convert(NSPoint(x: 0, y: fragment.minY), from: textView).y
            let line = NSRect(x: 0, y: top, width: ruleThickness, height: fragment.height)
            let background =
                row.isModification ? DesignTokens.diffModifiedBackground : DiffNSTextView.background(for: row)
            if let background {
                background.nsColor.setFill()
                line.fill()
            }
            // A changed row's numbers stand out from its background, as the caret line's do.
            let changed = row.kind == .added || row.kind == .removed
            let colour = changed ? DesignTokens.editorLineNumberCurrent : DesignTokens.editorLineNumber
            func number(_ value: Int?, right: CGFloat) {
                guard let value else { return }
                let label = NSAttributedString(
                    string: String(value), attributes: [.font: font, .foregroundColor: colour.nsColor])
                let size = label.size()
                label.draw(at: NSPoint(x: right - size.width, y: top + (fragment.height - size.height) / 2))
            }
            number(row.oldNumber, right: column)
            number(row.newNumber, right: column * 2)
        }
    }
}
