import AppKit
import Foundation
import Testing

@testable import AIDesk

/// A repository row's right click opens the branch popup at the pointer
/// (phase 11, the user, 2026-10-28): the click is taken only inside the
/// row's visible part of its own window, a Control-click too, and a plain
/// click is left to the row.
@MainActor
struct SecondaryClickTests {
    private func event(_ type: NSEvent.EventType, at point: NSPoint, in window: NSWindow, control: Bool = false)
        -> NSEvent
    {
        NSEvent.mouseEvent(
            with: type, location: point, modifierFlags: control ? .control : [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }

    @Test func aRightOrControlClickInsideTheViewIsTakenAndNothingElse() throws {
        let window = NSWindow(
            contentRect: NSRect(x: 200, y: 300, width: 400, height: 300), styleMask: [.titled], backing: .buffered,
            defer: false)
        let other = NSWindow(
            contentRect: NSRect(x: 200, y: 300, width: 400, height: 300), styleMask: [.titled], backing: .buffered,
            defer: false)
        let view = SecondaryClickView(frame: NSRect(x: 20, y: 40, width: 200, height: 30))
        var points: [CGPoint] = []
        view.action = { points.append($0) }
        window.contentView?.addSubview(view)
        let inside = NSPoint(x: 30, y: 50)
        #expect(view.handle(event(.rightMouseDown, at: inside, in: window)))
        #expect(points == [window.convertPoint(toScreen: inside)])
        #expect(view.handle(event(.leftMouseDown, at: inside, in: window, control: true)))
        // A plain click, a click beside the view, another window, a hidden row: left alone.
        #expect(!view.handle(event(.leftMouseDown, at: inside, in: window)))
        #expect(!view.handle(event(.rightMouseDown, at: NSPoint(x: 30, y: 100), in: window)))
        #expect(!view.handle(event(.rightMouseDown, at: inside, in: other)))
        view.isHidden = true
        #expect(!view.handle(event(.rightMouseDown, at: inside, in: window)))
        #expect(points.count == 2)
        // The view takes no click itself: SwiftUI's own gestures stay the row's.
        view.isHidden = false
        #expect(view.hitTest(inside) == nil)
        view.removeFromSuperview()
    }
}
