import AppKit
import SwiftUI

/// Shows a terminal surface inside SwiftUI.
///
/// SwiftUI creates and dismantles this bridge whenever it likes; the bridge
/// only moves the surface's view in and out of its container. The surface and
/// its view stay with their owner.
struct TerminalHostView: NSViewRepresentable {
    let surface: TerminalSurface

    func makeNSView(context: Context) -> TerminalContainerView {
        let container = TerminalContainerView()
        container.attach(surface)
        return container
    }

    func updateNSView(_ container: TerminalContainerView, context: Context) {
        container.attach(surface)
    }

    static func dismantleNSView(_ container: TerminalContainerView, coordinator: ()) {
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

    override init(frame: NSRect) {
        super.init(frame: frame)
        // SwiftTerm 1.99.0 exposes nothing to accessibility on macOS, so the
        // container is the element that VoiceOver and UI tests can find.
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Terminal")
        setAccessibilityIdentifier("terminal-host")
        updateAccessibilityValue()
        // SwiftTerm's view does not accept drops itself; the container does.
        registerForDraggedTypes([.fileURL])
    }

    convenience init() {
        self.init(frame: NSRect(x: 0, y: 0, width: 640, height: 400))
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
        view.frame = bounds
        view.autoresizingMask = [.width, .height]
        addSubview(view)
        self.surface = surface
        updateAccessibilityValue()
    }

    func detach() {
        if let view = surface?.view, view.superview === self {
            view.removeFromSuperview()
        }
        surface = nil
        updateAccessibilityValue()
    }

    /// "attached" while a surface's view is shown here, "empty" otherwise.
    private func updateAccessibilityValue() {
        let attached = surface.map { $0.view.superview === self } ?? false
        setAccessibilityValue(attached ? "attached" : "empty")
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
