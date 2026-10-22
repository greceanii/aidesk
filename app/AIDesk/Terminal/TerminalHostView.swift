import AppKit
import SwiftUI

/// Shows a terminal surface inside SwiftUI.
///
/// SwiftUI creates and dismantles this bridge whenever it likes; the bridge
/// only moves the surface's view in and out of its container. The surface and
/// its view stay with their owner.
///
/// With a split there are two hosts, one per pane (`role`). The app never
/// gives both the same surface (03.9); if it did, the later attach would take
/// the view, because a view has one superview.
struct TerminalHostView: NSViewRepresentable {
    let surface: TerminalSurface
    var role: TerminalPaneRole = .primary
    /// What VoiceOver and UI tests read: the session shown.
    var caption = "Terminal"
    /// The terminal takes the keyboard focus when it is shown here.
    var focusesOnAttach = true
    /// Each new value moves the keyboard focus to this terminal (Cmd+J, a
    /// chosen tab); nil never does.
    var focusRequest: Int?

    final class Coordinator {
        var focusRequest: Int?
    }

    func makeCoordinator() -> Coordinator {
        let coordinator = Coordinator()
        coordinator.focusRequest = focusRequest
        return coordinator
    }

    func makeNSView(context: Context) -> TerminalContainerView {
        let container = TerminalContainerView()
        container.role = role
        container.setAccessibilityLabel(caption)
        container.attach(surface)
        if focusesOnAttach { container.focusTerminalSoon() }
        return container
    }

    func updateNSView(_ container: TerminalContainerView, context: Context) {
        container.role = role
        container.setAccessibilityLabel(caption)
        Self.update(container, to: surface, focus: focusesOnAttach)
        if let focusRequest, focusRequest != context.coordinator.focusRequest {
            context.coordinator.focusRequest = focusRequest
            container.focusTerminalSoon()
        }
    }

    /// Attaches only a different surface. Attaching the same one on every
    /// SwiftUI update would let two hosts of one surface take its view from
    /// each other in update order; a host takes a surface's view when it is
    /// created or switches to that surface.
    static func update(_ container: TerminalContainerView, to surface: TerminalSurface, focus: Bool = true) {
        if container.surface !== surface {
            container.attach(surface)
            if focus { container.focusTerminalSoon() }
        }
    }

    static func dismantleNSView(_ container: TerminalContainerView, coordinator: Coordinator) {
        container.detach()
    }
}

/// A slot in a window that shows at most one surface's view.
///
/// Attaching moves the surface's view here, out of any other container;
/// detaching removes it from the window. Neither creates, destroys or stops
/// anything (spike `TerminalPane`).
@MainActor
final class TerminalContainerView: NSView {
    private(set) weak var surface: TerminalSurface?
    /// The pane this container is in; the focus observer reads it.
    var role: TerminalPaneRole = .primary {
        didSet { setAccessibilityIdentifier(role == .primary ? "terminal-host" : "terminal-host.secondary") }
    }
    /// The view attached here, kept apart from `surface`: a surface released
    /// while attached leaves its view among the subviews, and `detach` must
    /// still remove it.
    private weak var attachedView: NSView?

    override init(frame: NSRect) {
        super.init(frame: frame)
        // SwiftTerm 1.99.0 exposes nothing to accessibility on macOS, so the
        // container is the element that VoiceOver and UI tests can find.
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Terminal")
        setAccessibilityIdentifier("terminal-host")
        // SwiftTerm's view does not accept drops itself; the container does.
        registerForDraggedTypes([.fileURL])
        // The terminal fills the bottom of its island, so the island's
        // rounded corners clip it here, at the layer: SwiftUI's clip shape
        // does not reach into an AppKit view (14.10).
        wantsLayer = true
        layer?.cornerRadius = DesignTokens.islandRadius
        layer?.cornerCurve = .continuous
        layer?.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        layer?.masksToBounds = true
        paintMargin()
    }

    /// A container has no size of its own until SwiftUI lays it out.
    convenience init() {
        self.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("not created from a nib")
    }

    func attach(_ surface: TerminalSurface) {
        if self.surface === surface, surface.view.superview === self { return }
        detach()
        let view = surface.view
        // A view has one superview: this takes it from its previous container.
        view.removeFromSuperview()
        // Every frame change resizes the terminal grid (and, with a program,
        // its PTY). A container that is not laid out yet leaves the view at its
        // own size, so the grid changes once, to the real size.
        if !bounds.isEmpty {
            view.frame = contentFrame
        }
        addSubview(view)
        self.surface = surface
        attachedView = view
    }

    /// Gives the shown terminal the keyboard focus once the view is in a
    /// window. Deferred, because SwiftUI attaches it during an update.
    func focusTerminalSoon() {
        DispatchQueue.main.async { [weak self] in
            guard let self, let view = self.attachedView, view.superview === self, let window = self.window else {
                return
            }
            window.makeFirstResponder(view)
        }
    }

    func detach() {
        if let attachedView, attachedView.superview === self {
            attachedView.removeFromSuperview()
        }
        attachedView = nil
        surface = nil
    }

    /// The terminal fills the container. Its frame is set directly, not by
    /// autoresizing, which applies size differences and would go wrong for a
    /// container that starts with no size. A container with no size, such as
    /// a collapsed pane, leaves the terminal at its last grid.
    override func resizeSubviews(withOldSize oldSize: NSSize) {
        guard let attachedView, attachedView.superview === self, !bounds.isEmpty else { return }
        attachedView.frame = contentFrame
    }

    /// The terminal's room: the container less a margin (phase 15, the
    /// user's request at gate 3), `space8` at the sides and `space6` at the
    /// top and bottom, on the terminal's own background.
    static let margin = NSEdgeInsets(
        top: DesignTokens.space6, left: DesignTokens.space8, bottom: DesignTokens.space6, right: DesignTokens.space8)

    var contentFrame: NSRect {
        let margin = Self.margin
        return NSRect(
            x: margin.left, y: margin.bottom, width: max(0, bounds.width - margin.left - margin.right),
            height: max(0, bounds.height - margin.top - margin.bottom))
    }

    /// The margin is the terminal's background, in the current theme.
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        paintMargin()
    }

    private func paintMargin() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = DesignTokens.terminalBackground.nsColor.cgColor
        }
    }

    /// "attached" while a surface's view is shown here, "empty" otherwise,
    /// including after another container took the view.
    override func accessibilityValue() -> Any? {
        attachedView?.superview === self ? "attached" : "empty"
    }

    // MARK: Drag and drop

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        surface?.fileDropHandler == nil ? [] : .copy
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        guard let surface,
            let files = sender.draggingPasteboard.readObjects(
                forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
            !files.isEmpty
        else { return false }
        return surface.handleDroppedFiles(files)
    }
}
