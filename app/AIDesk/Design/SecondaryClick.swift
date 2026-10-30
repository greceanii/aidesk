import AppKit
import SwiftUI

extension View {
    /// A right click or a Control-click on this view calls `action` with the
    /// pointer's place on the screen, instead of a native context menu: the
    /// menus are Islands popups (phase 11, the user's request of
    /// 2026-10-28: one look for every menu).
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

/// A view in the clicked view's place. It takes no click itself (SwiftUI's
/// own gestures stay as they are); while it is in a window, `SecondaryClicks`
/// gives it the secondary clicks that land in its visible part.
final class SecondaryClickView: NSView {
    var action: ((CGPoint) -> Void)?

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { SecondaryClicks.shared.remove(self) } else { SecondaryClicks.shared.add(self) }
    }

    /// The event is in this view's visible part of its own window.
    func contains(_ event: NSEvent) -> Bool {
        guard let window, event.window === window, !isHiddenOrHasHiddenAncestor else { return false }
        let point = convert(event.locationInWindow, from: nil)
        return bounds.intersection(visibleRect).contains(point)
    }

    var visibleArea: CGFloat {
        let rect = bounds.intersection(visibleRect)
        return rect.width * rect.height
    }
}

/// One local event monitor for every `SecondaryClickView`: a secondary
/// click goes to the innermost one under the pointer (a row inside a
/// panel that has a menu of its own), and is then taken from the window.
@MainActor
final class SecondaryClicks {
    static let shared = SecondaryClicks()
    private let views = NSHashTable<SecondaryClickView>.weakObjects()
    private var monitor: Any?

    func add(_ view: SecondaryClickView) {
        views.add(view)
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown, .leftMouseDown]) { event in
            let isTaken = MainActor.assumeIsolated { SecondaryClicks.shared.dispatch(event) }
            return isTaken ? nil : event
        }
    }

    func remove(_ view: SecondaryClickView) {
        views.remove(view)
    }

    /// Calls the innermost view's action; true when one took the click.
    func dispatch(_ event: NSEvent) -> Bool {
        let isSecondary =
            event.type == .rightMouseDown
            || (event.type == .leftMouseDown && event.modifierFlags.contains(.control))
        guard isSecondary, let window = event.window else { return false }
        // A text field or text view keeps its own menu (Cut, Copy, Paste).
        if let content = window.contentView,
            let hit = content.hitTest(
                content.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow),
            hit is NSText || hit is NSTextField
        {
            return false
        }
        let candidates = views.allObjects.filter { $0.contains(event) }
        guard let target = candidates.min(by: { $0.visibleArea < $1.visibleArea }) else { return false }
        target.action?(window.convertPoint(toScreen: event.locationInWindow))
        return true
    }
}
