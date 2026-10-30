import AppKit
import Foundation
import Testing

@testable import AIDesk

/// A right click opens an Islands menu at the pointer (phase 11, the user,
/// 2026-10-28): it goes to the innermost view under the pointer in its own
/// window, a Control-click too; a plain click is left to the view.
@MainActor
struct SecondaryClickTests {
    private func event(_ type: NSEvent.EventType, at point: NSPoint, in window: NSWindow, control: Bool = false)
        -> NSEvent
    {
        NSEvent.mouseEvent(
            with: type, location: point, modifierFlags: control ? .control : [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }

    @Test func aSecondaryClickGoesToTheInnermostViewAndNothingElse() throws {
        let window = NSWindow(
            contentRect: NSRect(x: 200, y: 300, width: 400, height: 300), styleMask: [.titled], backing: .buffered,
            defer: false)
        let other = NSWindow(
            contentRect: NSRect(x: 200, y: 300, width: 400, height: 300), styleMask: [.titled], backing: .buffered,
            defer: false)
        // A panel with a menu of its own, and a row inside it.
        let panel = SecondaryClickView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        let row = SecondaryClickView(frame: NSRect(x: 20, y: 40, width: 200, height: 30))
        var clicks: [String] = []
        panel.action = { _ in clicks.append("panel") }
        row.action = { clicks.append("row \($0)") }
        window.contentView?.addSubview(panel)
        window.contentView?.addSubview(row)
        let clicksOn = SecondaryClicks.shared
        let inside = NSPoint(x: 30, y: 50)
        #expect(clicksOn.dispatch(event(.rightMouseDown, at: inside, in: window)))
        #expect(clicks == ["row \(window.convertPoint(toScreen: inside))"])
        #expect(clicksOn.dispatch(event(.leftMouseDown, at: inside, in: window, control: true)))
        #expect(clicksOn.dispatch(event(.rightMouseDown, at: NSPoint(x: 30, y: 200), in: window)))
        #expect(clicks.count == 3 && clicks.last == "panel")
        // A plain click, another window, a hidden view: left alone.
        #expect(!clicksOn.dispatch(event(.leftMouseDown, at: inside, in: window)))
        #expect(!clicksOn.dispatch(event(.rightMouseDown, at: inside, in: other)))
        panel.isHidden = true
        row.isHidden = true
        #expect(!clicksOn.dispatch(event(.rightMouseDown, at: inside, in: window)))
        #expect(clicks.count == 3)
        // The views take no click themselves: SwiftUI's own gestures stay the row's.
        row.isHidden = false
        #expect(row.hitTest(inside) == nil)
        panel.removeFromSuperview()
        row.removeFromSuperview()
    }
}
