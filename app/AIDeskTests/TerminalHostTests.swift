import AppKit
import SwiftTerm
import Testing

@testable import AIDesk

/// The terminal host moves a surface's view between containers without ever
/// creating a new view: this is what keeps the terminal state when SwiftUI
/// recreates views (01.6).
@MainActor
struct TerminalHostTests {
    @Test func attachingToAnotherContainerMovesTheSameView() {
        let surface = TerminalSurface()
        let view = surface.view
        let first = TerminalContainerView()
        let second = TerminalContainerView()

        first.attach(surface)
        #expect(view.superview === first)
        #expect(first.accessibilityValue() as? String == "attached")
        second.attach(surface)
        #expect(view.superview === second)
        #expect(first.subviews.isEmpty)
        #expect(surface.view === view)
        #expect(second.accessibilityValue() as? String == "attached")
        #expect(first.accessibilityValue() as? String == "empty")
    }

    /// Two hosts of one surface: a SwiftUI update of the host that lost the
    /// view does not take it back; switching that host to another surface does.
    @Test func updateDoesNotTakeTheViewBack() {
        let surface = TerminalSurface()
        let first = TerminalContainerView()
        let second = TerminalContainerView()
        first.attach(surface)
        second.attach(surface)
        TerminalHostView.update(first, to: surface)
        #expect(surface.view.superview === second)
        let other = TerminalSurface()
        TerminalHostView.update(first, to: other)
        #expect(other.view.superview === first)
        #expect(surface.view.superview === second)
    }

    /// A session closed while shown releases its surface; its view must not
    /// stay under the next terminal.
    @Test func releasedSurfaceLeavesNoViewBehind() throws {
        let container = TerminalContainerView()
        var closing: TerminalSurface? = TerminalSurface()
        container.attach(try #require(closing))
        closing = nil
        try #require(container.surface == nil, "the surface was not released")
        container.detach()
        #expect(container.subviews.isEmpty)
        let next = TerminalSurface()
        container.attach(next)
        #expect(container.subviews.count == 1)
        #expect(next.view.superview === container)
    }

    /// Every frame change resizes the grid. A new container keeps the view's
    /// size until it is laid out, then the view follows the container, except
    /// to zero size.
    @Test func terminalSizeChangesOnlyWithTheLaidOutContainer() {
        let surface = TerminalSurface()
        let shown = NSSize(width: 1000, height: 700)
        surface.view.setFrameSize(shown)
        let container = TerminalContainerView()
        container.attach(surface)
        #expect(surface.view.frame.size == shown)

        // The view fills the container less its margin (phase 15).
        let margin = TerminalContainerView.margin
        func inner(_ size: NSSize) -> NSSize {
            NSSize(width: size.width - margin.left - margin.right, height: size.height - margin.top - margin.bottom)
        }
        let laidOut = NSSize(width: 800, height: 500)
        container.setFrameSize(laidOut)
        #expect(surface.view.frame.size == inner(laidOut))
        #expect(surface.view.frame.origin == NSPoint(x: margin.left, y: margin.bottom))
        container.setFrameSize(.zero)
        #expect(surface.view.frame.size == inner(laidOut))
        container.setFrameSize(shown)
        #expect(surface.view.frame.size == inner(shown))
    }

    /// The margin (phase 15) is the terminal's background in the container's theme.
    @Test func theMarginFollowsTheTheme() throws {
        let container = TerminalContainerView()
        for dark in [false, true, false] {
            container.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            let color = try #require(container.layer?.backgroundColor.flatMap(NSColor.init(cgColor:)))
            #expect(color.rgba == DesignTokens.terminalBackground.value(dark: dark), "dark: \(dark)")
        }
    }

    @Test func detachKeepsTheViewWithItsSurface() {
        let surface = TerminalSurface()
        let container = TerminalContainerView()
        container.attach(surface)
        container.detach()
        #expect(surface.view.superview == nil)
        #expect(container.surface == nil)
        #expect(container.accessibilityValue() as? String == "empty")
        // A container that lost the view to another one does not take it back on detach.
        let other = TerminalContainerView()
        container.attach(surface)
        other.attach(surface)
        container.detach()
        #expect(surface.view.superview === other)
    }

    @Test func attachingAnotherSurfaceReplacesTheShownView() {
        let one = TerminalSurface()
        let two = TerminalSurface()
        let container = TerminalContainerView()
        container.attach(one)
        container.attach(two)
        #expect(one.view.superview == nil)
        #expect(two.view.superview === container)
        #expect(container.surface === two)
    }

    @Test func aNewModelHasNoRunsAndNoTerminals() {
        let model = AppModel()
        #expect(model.liveRunCount == 0)
        #expect(model.runsStarted == 0)
        #expect(model.runtime.renderingTerminalCount == 0)
    }

    @Test func diagnosticsNameThePinnedTerminalEngine() {
        let engine = AppModel.buildFacts.first { $0.name == "terminal engine" }?.value
        #expect(engine?.hasPrefix("SwiftTerm ") == true)
    }
}

/// The hook points for phase 02.6: key interceptors and the file drop handler.
@MainActor
struct TerminalInputHookTests {
    private final class RecordingInterceptor: TerminalKeyInterceptor {
        let consumes: Bool
        private(set) var calls = 0

        init(consumes: Bool) {
            self.consumes = consumes
        }

        func handle(_ event: NSEvent, in terminal: TerminalView) -> Bool {
            calls += 1
            return consumes
        }
    }

    private final class RecordingDropHandler: TerminalFileDropHandler {
        private(set) var received: [URL] = []

        func text(forDroppedFiles files: [URL]) -> String? {
            received = files
            return files.map(\.path).joined(separator: " ")
        }
    }

    private func keyEvent(window: NSWindow) throws -> NSEvent {
        try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [.control], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, characters: "\u{3}",
                charactersIgnoringModifiers: "c", isARepeat: false, keyCode: 8))
    }

    @Test func firstConsumingInterceptorStopsTheChain() throws {
        let surface = TerminalSurface()
        let passing = RecordingInterceptor(consumes: false)
        let consuming = RecordingInterceptor(consumes: true)
        let never = RecordingInterceptor(consumes: true)
        surface.keyInterceptors = [passing, consuming, never]
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 100), styleMask: [], backing: .buffered, defer: true)
        #expect(surface.handleKeyDown(try keyEvent(window: window)))
        #expect(passing.calls == 1)
        #expect(consuming.calls == 1)
        #expect(never.calls == 0)
    }

    @Test func keyRoutingReachesOnlyTheFocusedTerminal() throws {
        let surface = TerminalSurface()
        let interceptor = RecordingInterceptor(consumes: true)
        surface.keyInterceptors = [interceptor]
        let container = TerminalContainerView(frame: NSRect(x: 0, y: 0, width: 640, height: 400))
        let window = NSWindow(contentRect: container.frame, styleMask: [], backing: .buffered, defer: false)
        // ARC owns the window; the AppKit default would release it again on close.
        window.isReleasedWhenClosed = false
        window.contentView = container
        container.attach(surface)

        window.makeFirstResponder(nil)
        #expect(!TerminalKeyRouting.route(try keyEvent(window: window)))
        #expect(interceptor.calls == 0)

        window.makeFirstResponder(surface.view)
        #expect(TerminalKeyRouting.route(try keyEvent(window: window)))
        #expect(interceptor.calls == 1)
        window.close()
    }

    @Test func dropIsRefusedWithoutAHandler() {
        let surface = TerminalSurface()
        #expect(!surface.handleDroppedFiles([URL(filePath: "/tmp/a b.txt")]))
    }

    @Test func dropGoesToTheHandler() {
        let surface = TerminalSurface()
        let handler = RecordingDropHandler()
        surface.fileDropHandler = handler
        let files = [URL(filePath: "/tmp/a b.txt"), URL(filePath: "/tmp/c.png")]
        #expect(surface.handleDroppedFiles(files))
        #expect(handler.received == files)
    }
}
