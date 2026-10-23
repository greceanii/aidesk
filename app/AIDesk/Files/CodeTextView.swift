import AIDeskSyntax
import AppKit
import SwiftUI

/// The text of a document (06.3): an `NSTextView` on the document's own text
/// storage, editable unless the file is one of the limited ones (phase 10),
/// in SF Mono with line numbers and without wrapping.
///
/// Highlighting (06.11) asks the document for the spans of the visible part
/// (plus a margin) whenever it scrolls or a parse finishes, and draws them
/// as temporary colour attributes: the text, its fonts and its undo history
/// are never touched, and the colours are dynamic, so a theme switch only
/// redraws.
struct CodeTextView: NSViewRepresentable {
    let document: TextDocument
    let isEditable: Bool
    /// Read so that SwiftUI calls `updateNSView` when a parse finishes.
    let highlightRevision: Int
    let highlight: TextDocument.Highlight
    let onFocusChange: (Bool) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSScrollView {
        let layoutManager = NSLayoutManager()
        // Large files lay out only what is shown.
        layoutManager.allowsNonContiguousLayout = true
        let container = NSTextContainer(
            size: NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = false
        layoutManager.addTextContainer(container)
        document.storage.addLayoutManager(layoutManager)

        let textView = EditorTextView(frame: .zero, textContainer: container)
        textView.configure()
        textView.onFocusChange = onFocusChange
        textView.delegate = context.coordinator
        textView.isEditable = isEditable
        textView.setSelectedRange(document.viewState.selection.clamped(to: document.storage.length))

        let scroll = NSScrollView()
        scroll.drawsBackground = true
        scroll.backgroundColor = DesignTokens.editorBackground.nsColor
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        scroll.documentView = textView
        let ruler = LineNumberRuler(textView: textView, document: document)
        scroll.verticalRulerView = ruler
        scroll.hasVerticalRuler = true
        scroll.rulersVisible = true

        let coordinator = context.coordinator
        coordinator.attach(textView: textView, ruler: ruler, document: document)
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            coordinator, selector: #selector(Coordinator.visibleAreaChanged),
            name: NSView.boundsDidChangeNotification, object: scroll.contentView)
        document.viewAppeared()
        DispatchQueue.main.async {
            // The saved origin is the clip view's (`dismantleNSView`). With the
            // ruler the left edge of the text is at minus its width, so a new
            // document starts there, not at zero, which put the first
            // characters under the line numbers.
            let clip = scroll.contentView
            var origin = document.viewState.origin
            if origin == .zero { origin.x = -(scroll.verticalRulerView?.ruleThickness ?? 0) }
            let bounds = clip.constrainBoundsRect(NSRect(origin: origin, size: clip.bounds.size))
            clip.scroll(to: bounds.origin)
            scroll.reflectScrolledClipView(clip)
            coordinator.requestHighlights()
        }
        scroll.setAccessibilityIdentifier("editor-text-scroll")
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let textView = scroll.documentView as? EditorTextView else { return }
        if textView.isEditable != isEditable {
            textView.isEditable = isEditable
            textView.needsDisplay = true
        }
        textView.onFocusChange = onFocusChange
        context.coordinator.highlightChanged(highlight)
    }

    static func dismantleNSView(_ scroll: NSScrollView, coordinator: Coordinator) {
        NotificationCenter.default.removeObserver(coordinator)
        coordinator.detach(visibleOrigin: scroll.contentView.bounds.origin)
    }

    /// Follows scrolling and parses; applies the spans of the visible part.
    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        private weak var textView: EditorTextView?
        private weak var ruler: LineNumberRuler?
        private var document: TextDocument?
        private var layoutManager: NSLayoutManager?
        /// The parse whose spans are drawn, and the characters drawn from it.
        private var appliedRevision = -1
        private var applied = IndexSet()
        private var pending: Task<Void, Never>?
        /// Characters around the visible part that are highlighted too, so a
        /// short scroll shows colours at once.
        private static let margin = 6000

        func attach(textView: EditorTextView, ruler: LineNumberRuler, document: TextDocument) {
            self.textView = textView
            self.ruler = ruler
            self.document = document
            layoutManager = textView.layoutManager
        }

        func detach(visibleOrigin: NSPoint) {
            pending?.cancel()
            if let textView, let document {
                document.viewState = .init(selection: textView.selectedRange(), origin: visibleOrigin)
            }
            if let layoutManager, let document {
                // The storage outlives the view; the view's layout leaves it.
                document.storage.removeLayoutManager(layoutManager)
                document.viewDisappeared()
            }
            textView = nil
            document = nil
        }

        func undoManager(for view: NSTextView) -> UndoManager? {
            document?.undoManager
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            // The caret line and its number are drawn differently.
            textView?.needsDisplay = true
            ruler?.needsDisplay = true
        }

        func textDidChange(_ notification: Notification) {
            ruler?.needsDisplay = true
        }

        @objc func visibleAreaChanged(_ notification: Notification) {
            ruler?.needsDisplay = true
            requestHighlights()
        }

        func highlightChanged(_ highlight: TextDocument.Highlight) {
            guard let document else { return }
            if case .plain = highlight, appliedRevision != -2 {
                // Too large now, or not a highlighted language: plain text.
                clearAll()
                appliedRevision = -2
                return
            }
            if document.highlightRevision != appliedRevision { requestHighlights() }
        }

        /// Asks for the spans of the visible part not yet drawn from the
        /// newest parse.
        func requestHighlights() {
            guard let textView, let document, let layoutManager, let container = textView.textContainer,
                document.highlight == .ready
            else { return }
            let revision = document.highlightRevision
            if revision != appliedRevision {
                // The old colours stay until the new ones arrive.
                appliedRevision = revision
                applied = IndexSet()
            }
            let glyphs = layoutManager.glyphRange(forBoundingRect: textView.visibleRect, in: container)
            let visible = layoutManager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
            let length = document.storage.length
            let start = max(0, visible.location - Self.margin)
            let end = min(length, NSMaxRange(visible) + Self.margin)
            guard end > start else { return }
            let missing = IndexSet(integersIn: start..<end).subtracting(applied)
            guard let first = missing.first, let last = missing.last else { return }
            let range = NSRange(location: first, length: last - first + 1)
            pending?.cancel()
            pending = Task { [weak self] in
                guard let spans = await document.spans(in: range) else { return }
                guard let self, !Task.isCancelled, revision == appliedRevision else { return }
                apply(spans, in: range)
                applied.insert(integersIn: range.location..<NSMaxRange(range))
            }
        }

        private func apply(_ spans: [SyntaxSpan], in range: NSRange) {
            guard let layoutManager, let document else { return }
            let clipped = NSIntersectionRange(range, NSRange(location: 0, length: document.storage.length))
            layoutManager.removeTemporaryAttribute(.foregroundColor, forCharacterRange: clipped)
            for span in spans where NSMaxRange(span.range) <= document.storage.length {
                layoutManager.addTemporaryAttribute(
                    .foregroundColor, value: DesignTokens.syntaxColor(for: span.token).nsColor,
                    forCharacterRange: span.range)
            }
        }

        private func clearAll() {
            guard let layoutManager, let document else { return }
            layoutManager.removeTemporaryAttribute(
                .foregroundColor, forCharacterRange: NSRange(location: 0, length: document.storage.length))
            applied = IndexSet()
        }
    }
}

/// Where a document's view was, kept while the view is gone (a tab switch).
struct DocumentViewState {
    var selection = NSRange(location: 0, length: 0)
    var origin = NSPoint.zero
}

extension NSRange {
    func clamped(to length: Int) -> NSRange {
        let location = min(self.location, length)
        return NSRange(location: location, length: min(self.length, length - location))
    }
}

/// The editor's text view: code settings, the caret line and the focus
/// report that lets Cmd+S save only from here (`UX.md`, "Hotkeys").
final class EditorTextView: NSTextView {
    var onFocusChange: ((Bool) -> Void)?

    func configure() {
        isRichText = false
        importsGraphics = false
        allowsUndo = true
        usesFindBar = true
        isIncrementalSearchingEnabled = true
        isAutomaticQuoteSubstitutionEnabled = false
        isAutomaticDashSubstitutionEnabled = false
        isAutomaticTextReplacementEnabled = false
        isAutomaticSpellingCorrectionEnabled = false
        isContinuousSpellCheckingEnabled = false
        isGrammarCheckingEnabled = false
        isAutomaticLinkDetectionEnabled = false
        isAutomaticDataDetectionEnabled = false
        smartInsertDeleteEnabled = false
        isSelectable = true
        font = DesignTokens.editorFont
        backgroundColor = DesignTokens.editorBackground.nsColor
        insertionPointColor = DesignTokens.editorCaret.nsColor
        // The selection keeps each character's colour, as in the IDE.
        selectedTextAttributes = [.backgroundColor: DesignTokens.editorSelection.nsColor]
        typingAttributes = [.font: DesignTokens.editorFont, .foregroundColor: DesignTokens.editorForeground.nsColor]
        textContainerInset = NSSize(width: 4, height: 4)
        isHorizontallyResizable = true
        isVerticallyResizable = true
        maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        autoresizingMask = [.width]
        setAccessibilityIdentifier("editor-text")
    }

    override func becomeFirstResponder() -> Bool {
        let became = super.becomeFirstResponder()
        if became { onFocusChange?(true) }
        return became
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned { onFocusChange?(false) }
        return resigned
    }

    /// The line with the caret, while editing (`editorCaretRow`).
    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        guard isEditable, let line = caretLineRect() else { return }
        DesignTokens.editorCaretRow.nsColor.setFill()
        line.intersection(rect).fill()
    }

    func caretLineRect() -> NSRect? {
        guard let layoutManager, let textContainer, selectedRange().length == 0 else { return nil }
        let length = textStorage?.length ?? 0
        let index = min(selectedRange().location, length)
        var lineRect: NSRect
        if index == length, layoutManager.extraLineFragmentTextContainer != nil {
            lineRect = layoutManager.extraLineFragmentRect
        } else {
            let glyph = layoutManager.glyphIndexForCharacter(at: max(0, min(index, max(0, length - 1))))
            lineRect = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        }
        _ = textContainer
        lineRect.origin.x = 0
        lineRect.size.width = bounds.width
        lineRect.origin.y += textContainerOrigin.y
        return lineRect
    }
}

/// Line numbers beside the text (`editorLineNumber`, the caret line's in
/// `editorLineNumberCurrent`), from the document's line index.
final class LineNumberRuler: NSRulerView {
    private weak var document: TextDocument?

    init(textView: NSTextView, document: TextDocument) {
        self.document = document
        super.init(scrollView: textView.enclosingScrollView, orientation: .verticalRuler)
        clientView = textView
        // The right width from the start: a change while drawing takes one
        // more pass, and a picture taken before it shows the text under the numbers.
        ruleThickness = Self.thickness(lines: document.lines.count)
    }

    /// Room for the widest line number (at least three digits) and its margins.
    static func thickness(lines: Int) -> CGFloat {
        let digits = max(3, String(lines).count)
        return CGFloat(digits) * DesignTokens.lineNumberFont.maximumAdvancement.width + DesignTokens.space16
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var isOpaque: Bool { true }

    override func drawHashMarksAndLabels(in rect: NSRect) {
        guard let textView = clientView as? NSTextView, let layoutManager = textView.layoutManager,
            let container = textView.textContainer, let document
        else { return }
        DesignTokens.editorBackground.nsColor.setFill()
        bounds.fill()
        let font = DesignTokens.lineNumberFont
        let thickness = Self.thickness(lines: document.lines.count)
        if abs(ruleThickness - thickness) > 0.5 {
            ruleThickness = thickness
            return
        }
        let length = document.storage.length
        let caretLine =
            textView.selectedRange().length == 0 && textView.isEditable
            ? document.lines.line(at: min(textView.selectedRange().location, length)) : -1
        let visible = textView.visibleRect
        let glyphs = layoutManager.glyphRange(forBoundingRect: visible, in: container)
        var lastLine = -1
        func draw(_ line: Int, at fragment: NSRect) {
            let color = line == caretLine ? DesignTokens.editorLineNumberCurrent : DesignTokens.editorLineNumber
            let label = NSAttributedString(
                string: String(line + 1), attributes: [.font: font, .foregroundColor: color.nsColor])
            let y = convert(NSPoint(x: 0, y: fragment.minY + textView.textContainerOrigin.y), from: textView).y
            let size = label.size()
            label.draw(at: NSPoint(x: ruleThickness - size.width - 8, y: y + (fragment.height - size.height) / 2))
        }
        layoutManager.enumerateLineFragments(forGlyphRange: glyphs) { fragment, _, _, glyphRange, _ in
            let character = layoutManager.characterIndexForGlyph(at: glyphRange.location)
            let line = document.lines.line(at: character)
            guard line != lastLine else { return }
            lastLine = line
            draw(line, at: fragment)
        }
        if layoutManager.extraLineFragmentTextContainer != nil, NSMaxRange(glyphs) >= layoutManager.numberOfGlyphs {
            draw(document.lines.count - 1, at: layoutManager.extraLineFragmentRect)
        }
    }
}
