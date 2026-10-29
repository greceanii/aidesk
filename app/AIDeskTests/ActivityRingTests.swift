import AppKit
import Testing

@testable import AIDesk

/// Phase 11.8, F4: the ring of a working project turns in a Core Animation
/// animation of its own layer, not in a SwiftUI animation that draws the
/// window on every frame of the display.
@MainActor
struct ActivityRingTests {
    @Test func theRingTurnsInALayerAnimation() throws {
        let view = SpinningRingView(
            frame: NSRect(x: 0, y: 0, width: ActivityRing.diameter, height: ActivityRing.diameter))
        #expect(view.ring.animation(forKey: SpinningRingView.animationKey) == nil)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 40, height: 40), styleMask: [.borderless], backing: .buffered,
            defer: true)
        window.contentView?.addSubview(view)
        let turn = try #require(view.ring.animation(forKey: SpinningRingView.animationKey) as? CABasicAnimation)
        #expect(turn.keyPath == "transform.rotation.z")
        #expect(turn.repeatCount == .infinity)
        #expect(turn.duration == ActivityRing.period)
        #expect(view.ring.strokeEnd == 0.75)
        #expect(view.ring.strokeColor != nil)

        // Shown again later: one animation, not a second.
        view.removeFromSuperview()
        window.contentView?.addSubview(view)
        #expect(view.ring.animationKeys() == [SpinningRingView.animationKey])
    }
}
