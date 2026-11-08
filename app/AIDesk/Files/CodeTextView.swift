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
    /// Read so that SwiftUI calls `updateNSView` when the find bar's
    /// matches or a reveal change (phase 21, F33).
    let findRevision: Int
    let reveal: TextReveal?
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
            coordinator.becameReady()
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
        context.coordinator.findChanged()
        context.coordinator.showReveal()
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

        /// The find bar's matches are marked as of this revision.
        private var drawnFindRevision = -1
        private var findWasShown = false
        /// The saved scroll position is restored; a reveal waits for it.
        private var isReady = false

        func attach(textView: EditorTextView, ruler: LineNumberRuler, document: TextDocument) {
            self.textView = textView
            self.ruler = ruler
            self.document = document
            layoutManager = textView.layoutManager
            textView.onFindCommand = { [weak self] command in self?.perform(command) }
            document.find.caret = textView.selectedRange().location
        }

        func becameReady() {
            isReady = true
            findChanged()
            showReveal()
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
            textView?.onFindCommand = nil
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
            if let textView { document?.find.selectionChanged(textView.selectedRange()) }
        }

        // MARK: Find (phase 21, F33)

        /// The Edit menu's Find items while the text has the focus: they
        /// go to the file's find bar, not to AppKit's.
        private func perform(_ command: EditorFind.Command) {
            guard let textView, let document else { return }
            let find = document.find
            let selected = (textView.string as NSString).substring(with: textView.selectedRange())
            switch command {
            case .show:
                find.show(selection: selected)
            case .useSelection:
                guard !selected.isEmpty else { return }
                find.text = selected
                find.show(selection: selected)
            case .next, .previous:
                if !find.isShown || find.text.isEmpty {
                    find.show(selection: nil)
                } else if let range = find.step(forward: command == .next) {
                    document.reveal(range)
                }
            }
        }

        /// Marks the matches again when they changed; the bar closed gives
        /// the focus back to the text.
        func findChanged() {
            guard isReady, let document, let layoutManager else { return }
            let find = document.find
            if findWasShown, !find.isShown, let textView {
                // After the update: the focus change is reported to the model.
                DispatchQueue.main.async { [weak textView] in textView?.window?.makeFirstResponder(textView) }
            }
            findWasShown = find.isShown
            guard find.drawRevision != drawnFindRevision else { return }
            drawnFindRevision = find.drawRevision
            let length = document.storage.length
            // Over the whole text, not the ranges drawn: an edit since moved
            // or stretched the marks, and only the find draws these.
            let whole = NSRange(location: 0, length: length)
            for attribute in [NSAttributedString.Key.backgroundColor, .underlineStyle, .underlineColor] {
                layoutManager.removeTemporaryAttribute(attribute, forCharacterRange: whole)
            }
            let drawnMatches = find.isShown ? find.matches.filter { NSMaxRange($0) <= length } : []
            let drawnCurrent = find.current.flatMap { $0 < drawnMatches.count ? drawnMatches[$0] : nil }
            let match = DesignTokens.searchMatch.nsColor
            for range in drawnMatches where range != drawnCurrent {
                layoutManager.addTemporaryAttribute(.backgroundColor, value: match, forCharacterRange: range)
            }
            if let current = drawnCurrent {
                layoutManager.addTemporaryAttributes(
                    [
                        .backgroundColor: DesignTokens.searchMatchCurrent.nsColor,
                        .underlineStyle: NSUnderlineStyle.single.rawValue,
                        .underlineColor: DesignTokens.searchMatchBorder.nsColor,
                    ], forCharacterRange: current)
            }
        }

        /// Selects a match or a line asked for and scrolls it to the middle.
        func showReveal() {
            guard isReady, let textView, let document, let layoutManager, let container = textView.textContainer,
                let reveal = document.reveal, reveal.serial > document.shownRevealSerial
            else { return }
            document.shownRevealSerial = reveal.serial
            let range = reveal.range.clamped(to: document.storage.length)
            textView.setSelectedRange(range)
            layoutManager.ensureLayout(forCharacterRange: range)
            let glyphs = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            var rect = layoutManager.boundingRect(forGlyphRange: glyphs, in: container)
            rect = rect.offsetBy(dx: textView.textContainerOrigin.x, dy: textView.textContainerOrigin.y)
            let visible = textView.visibleRect
            if !visible.insetBy(dx: 0, dy: rect.height).contains(rect) {
                textView.scrollToVisible(
                    NSRect(
                        x: rect.minX, y: rect.midY - visible.height / 2, width: max(rect.width, 1),
                        height: visible.height))
            }
            if range.length > 0 { textView.showFindIndicator(for: range) }
            if reveal.focuses {
                DispatchQueue.main.async { [weak textView] in textView?.window?.makeFirstResponder(textView) }
            }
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
    /// The Edit menu's Find items (phase 21, F33): the file's own find bar.
    var onFindCommand: ((EditorFind.Command) -> Void)?

    func configure() {
        isRichText = false
        importsGraphics = false
        allowsUndo = true
        // The find bar is AIDesk's (`EditorFindBar`), with Aa / W / .* (F33).
        usesFindBar = false
        usesFindPanel = false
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

    @objc override func performFindPanelAction(_ sender: Any?) {
        guard let tag = (sender as? NSValidatedUserInterfaceItem)?.tag,
            let command = Self.command(findPanelTag: tag)
        else { return }
        onFindCommand?(command)
    }

    @objc override func performTextFinderAction(_ sender: Any?) {
        guard let tag = (sender as? NSValidatedUserInterfaceItem)?.tag,
            let command = Self.command(textFinderTag: tag)
        else { return }
        onFindCommand?(command)
    }

    override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        switch item.action {
        case #selector(performFindPanelAction(_:)):
            return onFindCommand != nil && Self.command(findPanelTag: item.tag) != nil
        case #selector(performTextFinderAction(_:)):
            return onFindCommand != nil && Self.command(textFinderTag: item.tag) != nil
        default:
            return super.validateUserInterfaceItem(item)
        }
    }

    static func command(findPanelTag tag: Int) -> EditorFind.Command? {
        switch NSFindPanelAction(rawValue: UInt(bitPattern: tag)) {
        case .showFindPanel: .show
        case .next: .next
        case .previous: .previous
        case .setFindString: .useSelection
        default: nil
        }
    }

    static func command(textFinderTag tag: Int) -> EditorFind.Command? {
        switch NSTextFinder.Action(rawValue: tag) {
        case .showFindInterface: .show
        case .nextMatch: .next
        case .previousMatch: .previous
        case .setSearchString: .useSelection
        default: nil
        }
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
