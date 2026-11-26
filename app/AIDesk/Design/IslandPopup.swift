import AppKit
import SwiftUI

extension View {
    /// Shows `content` in an Islands popup next to this view (14.8): a
    /// borderless panel on `popupBackground` with a 1 pt `popupBorder`, the
    /// popup radius and the system shadow, without the arrow of a popover.
    ///
    /// It behaves as the popover of phase 03 did: it takes the keyboard
    /// focus, a click anywhere outside it closes it (`onClose`), and the
    /// window under it gets the focus back when it closes.
    ///
    /// `alignsLeading` puts a popup below its anchor from the anchor's left
    /// edge (it grows to the right); `drawsChrome` false leaves the look to
    /// the content (the branch popup draws two boxes side by side). The
    /// panel follows the content's size while it is shown. `point`, a place
    /// on the screen, stands for the anchor: a menu at the pointer. A new
    /// `contentID` while shown replaces the panel: another request's menu.
    func islandPopup(
        isPresented: Bool, edge: Edge, alignsLeading: Bool = false, drawsChrome: Bool = true,
        at point: CGPoint? = nil, contentID: AnyHashable? = nil, onClose: @escaping () -> Void,
        @ViewBuilder content: @escaping () -> some View
    ) -> some View {
        background(
            IslandPopupAnchor(
                isPresented: isPresented, edge: edge, alignsLeading: alignsLeading, drawsChrome: drawsChrome,
                point: point, contentID: contentID, onClose: onClose, content: content))
    }
}

/// The look of a popup's content, also used for its window pictures.
struct IslandPopupChrome<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DesignTokens.popupRadius, style: .continuous)
        content
            .background(DesignTokens.popupBackground)
            .clipShape(shape)
            .overlay(shape.strokeBorder(DesignTokens.popupBorder, lineWidth: 1))
    }
}

/// An empty view in the anchor's place: it knows where the anchor is on the
/// screen and owns the panel while the popup is shown.
private struct IslandPopupAnchor<Content: View>: NSViewRepresentable {
    let isPresented: Bool
    let edge: Edge
    let alignsLeading: Bool
    let drawsChrome: Bool
    let point: CGPoint?
    let contentID: AnyHashable?
    let onClose: () -> Void
    let content: () -> Content

    func makeCoordinator() -> IslandPopupPresenter {
        IslandPopupPresenter()
    }

    func makeNSView(context: Context) -> IslandPopupAnchorView {
        let anchor = IslandPopupAnchorView()
        anchor.onWindow = { [weak presenter = context.coordinator] in presenter?.showPending() }
        return anchor
    }

    func updateNSView(_ anchor: IslandPopupAnchorView, context: Context) {
        let presenter = context.coordinator
        presenter.onClose = onClose
        if isPresented {
            // The content watches the model itself; a shown popup keeps its
            // view, so its search text and filter survive model changes. Only
            // another request (a right click on another row) replaces it.
            presenter.closeIfShowing(otherThan: contentID)
            if !presenter.isShown {
                presenter.alignsLeading = alignsLeading
                presenter.point = point
                if drawsChrome {
                    presenter.show(IslandPopupChrome { content() }, at: anchor, edge: edge)
                } else {
                    presenter.show(content(), at: anchor, edge: edge)
                }
            }
        } else {
            presenter.close()
        }
    }

    static func dismantleNSView(_ anchor: IslandPopupAnchorView, coordinator: IslandPopupPresenter) {
        coordinator.close()
    }
}

/// The anchor's view. It tells when it joins a window: a popup asked for
/// in the same update that made the anchor (Cmd+K showing the hidden
/// sidebar, the split moving the tab row) can only be placed then.
final class IslandPopupAnchorView: NSView {
    var onWindow: (() -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        // After SwiftUI has laid the new view out, so the popup goes next to
        // its final frame.
        Task { @MainActor [weak self] in self?.onWindow?() }
    }
}

/// Puts a popup panel next to an anchor view and takes it away again.
@MainActor
final class IslandPopupPresenter {
    /// Called when the popup closes by itself: a click outside it, Escape
    /// with nothing focused that handles it, or the app going to the background.
    var onClose: (() -> Void)?
    private var panel: IslandPopupPanel?
    /// Below the anchor from its left edge, instead of from its right one.
    var alignsLeading = false
    /// A place on the screen instead of the anchor's frame.
    var point: CGPoint?
    private weak var anchor: NSView?
    private var edge: Edge = .bottom
    private var observers: [NSObjectProtocol] = []
    /// A popup asked for while its anchor was not in a window yet; it is
    /// shown when the anchor joins one (`IslandPopupAnchorView`).
    private var pending: (() -> Void)?
    /// What the panel shows, as its caller names it.
    private var contentID: AnyHashable?
    /// The content's own size, as it last reported it.
    private var contentSize = CGSize.zero
    /// Owns the panel's content view while it is shown.
    private var hostController: NSViewController?
    /// Where the shown content reports its size; cut off at `close()`, so a
    /// report the closed content queued never resizes the next popup.
    private var sizeChanged: IslandPopupSizeChange?

    /// The space between the anchor and the popup.
    private static let offset: CGFloat = 4

    var isShown: Bool { panel != nil }
    /// The shown panel, for the tests.
    var shownPanel: IslandPopupPanel? { panel }

    func show(_ content: some View, at anchor: NSView, edge: Edge) {
        guard panel == nil else { return }
        guard let parent = anchor.window else {
            pending = { [weak self, weak anchor] in
                if let self, let anchor { self.show(content, at: anchor, edge: edge) }
            }
            return
        }
        pending = nil
        self.anchor = anchor
        self.edge = edge
        let sizeChanged = IslandPopupSizeChange()
        // No size constraints of the hosting view's own, from the start (F34):
        // the first size is measured, later ones the content reports.
        let host = NSHostingController(rootView: IslandPopupContent(content: content, sizeChanged: sizeChanged))
        host.sizingOptions = []
        let size = host.sizeThatFits(
            in: CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude))
        contentSize = size
        hostController = host
        sizeChanged.action = { [weak self] size in
            self?.contentSize = size
            self?.fitToContent()
        }
        self.sizeChanged = sizeChanged
        let panel = IslandPopupPanel(
            contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: true)
        panel.sizing = sizeChanged
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = true
        // Inside a plain view, not as the window's content view: a hosting
        // view that is one resizes its window itself when the window is laid
        // out (`updateAnimatedWindowSize`), a second sizer in that layout.
        let container = NSView(frame: NSRect(origin: .zero, size: size))
        host.view.frame = container.bounds
        host.view.autoresizingMask = [.width, .height]
        container.addSubview(host.view)
        panel.contentView = container
        panel.onCancel = { [weak self] in self?.closeByItself() }
        panel.setFrame(
            Self.frame(for: size, at: anchor, point: point, edge: edge, alignsLeading: alignsLeading, in: parent),
            display: false)
        parent.addChildWindow(panel, ordered: .above)
        panel.makeKeyAndOrderFront(nil)
        self.panel = panel
        // A click in another window of the app, or in another app, takes
        // the key status from the panel: the popover closed then too.
        observers.append(
            NotificationCenter.default.addObserver(
                forName: NSWindow.didResignKeyNotification, object: panel, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.closeByItself() }
            })
    }

    /// The content grew or shrank (a list read, a section opened): the
    /// panel takes its new size and stays at its anchor.
    private func fitToContent() {
        guard let panel, let anchor, let parent = panel.parent, contentSize.width > 0, contentSize.height > 0
        else { return }
        let size = contentSize
        // The place from the corner kept (a menu's submenu opening) or the anchor.
        var frame =
            panel.corner.map { corner in
                NSRect(
                    x: panel.growsLeading ? corner.x - size.width : corner.x, y: corner.y - size.height,
                    width: size.width, height: size.height)
            } ?? Self.frame(for: size, at: anchor, point: point, edge: edge, alignsLeading: alignsLeading, in: parent)
        // Whatever grew, the panel stays on the screen (the user's look,
        // 2026-10-28: a menu at the right edge went past it); the corner
        // kept moves with it.
        if let visible = Self.screen(at: point, anchor: anchor, in: parent)?.visibleFrame {
            let kept = Self.keep(frame, in: visible)
            if kept.origin != frame.origin, panel.corner != nil {
                panel.corner = NSPoint(x: panel.growsLeading ? kept.maxX : kept.minX, y: kept.maxY)
            }
            frame = kept
        }
        guard !NSEqualRects(frame.integral, panel.frame.integral) else { return }
        panel.setFrame(frame, display: true)
        panel.invalidateShadow()
    }

    /// The screen of the place asked for (the pointer's, or the anchor's),
    /// not the window's: a window can be across two screens.
    static func screen(at point: CGPoint?, anchor: NSView, in window: NSWindow) -> NSScreen? {
        let place = point ?? window.convertToScreen(anchor.convert(anchor.bounds, to: nil)).origin
        return NSScreen.screens.first { NSMouseInRect(place, $0.frame, false) } ?? window.screen ?? NSScreen.main
    }

    /// `frame` moved onto `visible`, as much of it as fits.
    private static func keep(_ frame: NSRect, in visible: NSRect) -> NSRect {
        var origin = frame.origin
        origin.x = max(min(origin.x, visible.maxX - frame.width), visible.minX)
        origin.y = min(max(origin.y, visible.minY), visible.maxY - frame.height)
        return NSRect(origin: origin, size: frame.size)
    }

    func showPending() {
        let pending = pending
        self.pending = nil
        pending?()
    }

    /// Takes the panel away when it shows something else than `id`.
    func closeIfShowing(otherThan id: AnyHashable?) {
        if contentID != id { close() }
        contentID = id
    }

    func close() {
        pending = nil
        guard let panel else { return }
        self.panel = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        sizeChanged?.action = nil
        sizeChanged = nil
        hostController = nil
        let parent = panel.parent
        let wasKey = panel.isKeyWindow
        parent?.removeChildWindow(panel)
        panel.orderOut(nil)
        // The focus goes back to where it was in the window: the terminal
        // after Cmd+E, for example.
        if wasKey { parent?.makeKey() }
    }

    private func closeByItself() {
        guard panel != nil else { return }
        close()
        onClose?()
    }

    /// Below the anchor (`.bottom`) or beside it (`.trailing`), kept on the
    /// anchor's screen.
    private static func frame(
        for size: NSSize, at anchor: NSView, point: CGPoint?, edge: Edge, alignsLeading: Bool, in window: NSWindow
    ) -> NSRect {
        let anchorRect =
            point.map { NSRect(origin: $0, size: .zero) }
            ?? window.convertToScreen(anchor.convert(anchor.bounds, to: nil))
        var origin: NSPoint
        switch edge {
        case .trailing:
            origin = NSPoint(x: anchorRect.maxX + offset, y: anchorRect.maxY - size.height)
        case .leading:
            origin = NSPoint(x: anchorRect.minX - offset - size.width, y: anchorRect.maxY - size.height)
        case .top:
            origin = NSPoint(x: anchorRect.minX, y: anchorRect.maxY + offset)
        case .bottom:
            origin = NSPoint(
                x: alignsLeading ? anchorRect.minX : anchorRect.maxX - size.width,
                y: anchorRect.minY - offset - size.height)
        }
        let frame = NSRect(origin: origin, size: size)
        guard let visible = screen(at: point, anchor: anchor, in: window)?.visibleFrame else { return frame }
        return keep(frame, in: visible)
    }
}

/// The popup's content is hosted without size constraints of its own and
/// not as the panel's content view; the presenter alone sizes the panel
/// (`fitToContent`, F34). Before, the hosting view also sized it: it asked
/// for another constraints pass when the content's size changed while a
/// window was laid out, and resized its window in that layout. AppKit ended
/// the app with `_postWindowNeedsUpdateConstraints` once the passes
/// outnumbered the panel's few views (the crashes of 2026-11-03 and
/// 2026-11-05; the second one's log names the `IslandPopupPanel`).
/// What the content reports its size to; set once the presenter exists.
@MainActor
@Observable
final class IslandPopupSizeChange {
    @ObservationIgnored var action: ((CGSize) -> Void)?
    /// The panel keeps its top-right corner (a menu near the screen's right
    /// edge, its submenus opening to the left), not its top-left one.
    var growsLeading = false
}

/// The content at its own size, reporting each new size after the update
/// that changed it — never inside a layout pass.
///
/// F37 (the user's recording of 2026-11-26): the panel takes a new size only
/// after the content reported it, so for a moment the content has its new
/// size in the panel's old frame. Centred there (SwiftUI's default), a menu
/// jumped sideways by half a submenu's width each time a submenu opened or
/// closed. It is drawn from the corner the panel keeps instead, so the rows
/// under the pointer never move.
struct IslandPopupContent<Content: View>: View {
    let content: Content
    let sizeChanged: IslandPopupSizeChange

    var body: some View {
        PopupCornerLayout(fromTrailing: sizeChanged.growsLeading) {
            content
                .fixedSize()
                .onGeometryChange(for: CGSize.self) {
                    $0.size
                } action: { size in
                    Task { @MainActor in sizeChanged.action?(size) }
                }
        }
    }
}

/// Its one view at the view's own size, from the top-left corner of the
/// space given (or the top-right one), whatever that space is. It takes the
/// whole space it is given (the panel's frame), so the hosting view never
/// centres it; asked without bounds (the presenter's first measure) it is
/// the view's own size.
struct PopupCornerLayout: Layout {
    var fromTrailing: Bool
    /// Larger than any screen: a proposal this large is no bound.
    private static let unbounded: CGFloat = 1_000_000

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let own = subviews.first?.sizeThatFits(.unspecified) ?? .zero
        func given(_ value: CGFloat?, else fallback: CGFloat) -> CGFloat {
            guard let value, value.isFinite, value < Self.unbounded else { return fallback }
            return value
        }
        return CGSize(width: given(proposal.width, else: own.width), height: given(proposal.height, else: own.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let content = subviews.first else { return }
        let size = content.sizeThatFits(.unspecified)
        content.place(
            at: CGPoint(x: fromTrailing ? bounds.maxX : bounds.minX, y: bounds.minY),
            anchor: fromTrailing ? .topTrailing : .topLeading, proposal: ProposedViewSize(size))
    }
}

/// A borderless panel that can take the keyboard focus (a borderless window
/// cannot by default).
final class IslandPopupPanel: NSPanel {
    var onCancel: (() -> Void)?
    /// A menu's panel keeps its top corner while it grows (a submenu opens):
    /// the rows under the pointer stay where they are. On the screen: the
    /// top-left, or the top-right when it grows to the left.
    var corner: NSPoint?
    var growsLeading = false
    /// The content's side of the corner kept (`IslandPopupContent`).
    weak var sizing: IslandPopupSizeChange?

    /// Keeps the panel's top-left corner, or its top-right one.
    func keepCorner(growingLeading: Bool) {
        growsLeading = growingLeading
        if sizing?.growsLeading != growingLeading { sizing?.growsLeading = growingLeading }
        corner = NSPoint(x: growingLeading ? frame.maxX : frame.minX, y: frame.maxY)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// Escape when no control of the popup handles it.
    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }
}
