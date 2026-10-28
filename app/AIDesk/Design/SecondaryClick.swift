import AppKit
import SwiftUI

extension View {
    /// A right click or a Control-click on this view calls `action` with the
    /// pointer's place on the screen, instead of a native context menu: the
    /// repository row's menu is an Islands popup (phase 11, the user's
    /// request of 2026-10-28: one look for the branches everywhere).
    func onSecondaryClick(_ action: @escaping (CGPoint) -> Void) -> some View {
        background(SecondaryClickCatcher(action: action))
    }
}

private struct SecondaryClickCatcher: NSViewRepresentable {
    let action: (CGPoint) -> Void

    func makeNSView(context: Context) -> SecondaryClickView {
        let view = SecondaryClickView()
        view.action = action
        return view
    }

    func updateNSView(_ view: SecondaryClickView, context: Context) {
        view.action = action
    }
}

/// A view in the clicked view's place. It takes no click itself: while it is
/// in a window, a local event monitor sees the window's secondary clicks and
/// keeps those that land in its visible part, so SwiftUI's own gestures
/// (the row's click, hover) stay as they are.
final class SecondaryClickView: NSView {
    var action: ((CGPoint) -> Void)?
    private var monitor: Any?

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        guard window != nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown, .leftMouseDown]) { [weak self] event in
            let isTaken = MainActor.assumeIsolated { self?.handle(event) ?? false }
            return isTaken ? nil : event
        }
    }

    /// Calls the action for a secondary click inside the view; true when it did.
    func handle(_ event: NSEvent) -> Bool {
        let isSecondary =
            event.type == .rightMouseDown
            || (event.type == .leftMouseDown && event.modifierFlags.contains(.control))
        guard isSecondary, let window, event.window === window, !isHiddenOrHasHiddenAncestor else { return false }
        let point = convert(event.locationInWindow, from: nil)
        guard bounds.intersection(visibleRect).contains(point) else { return false }
        action?(window.convertPoint(toScreen: event.locationInWindow))
        return true
    }
}
