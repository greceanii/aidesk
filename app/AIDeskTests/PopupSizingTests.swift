import AppKit
import SwiftUI
import Testing

@testable import AIDesk

/// F34 (the crashes of 2026-11-03 and 2026-11-05): AppKit ended the app with
/// `_postWindowNeedsUpdateConstraints` from `NSHostingView.layout` in an
/// `IslandPopupPanel`. Two sizers changed the panel in one layout: the
/// hosting view (its size constraints, and its window resized from the
/// bottom-left corner in `windowDidLayout`) and the presenter. Now the
/// presenter alone sizes the panel.
@MainActor
@Suite(.serialized)
struct PopupSizingTests {
    @Observable
    final class Size {
        var width: CGFloat = 220
        var height: CGFloat = 120
    }

    struct Sized: View {
        let size: Size
        var body: some View { Color.clear.frame(width: size.width, height: size.height) }
    }

    @Test func onlyThePresenterResizesThePanel() async throws {
        let screen = try #require(NSScreen.main)
        let visible = screen.visibleFrame
        let parent = NSWindow(
            contentRect: NSRect(x: visible.minX + 40, y: visible.minY + 40, width: 300, height: 200),
            styleMask: [.titled], backing: .buffered, defer: false)
        parent.isReleasedWhenClosed = false
        let size = Size()
        let presenter = IslandPopupPresenter()
        presenter.point = CGPoint(x: visible.maxX - 250, y: visible.midY)
        presenter.alignsLeading = true
        presenter.show(Sized(size: size), at: try #require(parent.contentView), edge: .bottom)
        let panel = try #require(presenter.shownPanel)
        defer {
            presenter.close()
            parent.close()
        }
        // The hosting view is not the panel's content view.
        let content = try #require(panel.contentView)
        #expect(!NSStringFromClass(type(of: content)).contains("Hosting"))
        // A menu near the right edge: it grows to the left, its top-right corner kept.
        panel.keepCorner(growingLeading: true)
        let corner = try #require(panel.corner)
        let log = FrameLog(panel)
        defer { log.stop() }
        // Sizes that do not fall on whole pixels too, as on a 1x screen.
        for (width, height) in [(440.0, 120.0), (301.3, 207.7), (495.5, 413.25), (230.0, 90.0)] {
            size.width = width
            size.height = height
            #expect(await eventually { abs(panel.frame.width - width) < 1 && abs(panel.frame.height - height) < 1 })
        }
        try await Task.sleep(for: .milliseconds(200))
        #expect(!log.frames.isEmpty)
        for frame in log.frames {
            #expect(
                abs(frame.maxX - corner.x) < 1 && abs(frame.maxY - corner.y) < 1,
                "a frame not from the presenter: \(frame)")
        }
    }
    /// With the hosting view inside a container (F34) the popup's search
    /// field still takes the focus once the panel is shown, so typing reaches
    /// it (checked after the user's UI run of 2026-11-05, whose typing misses
    /// came from a window across two screens, not from the panel).
    @Test func thePopupsSearchFieldHasTheFocus() async throws {
        let screen = try #require(NSScreen.main)
        let visible = screen.visibleFrame
        let parent = NSWindow(
            contentRect: NSRect(x: visible.minX + 40, y: visible.minY + 40, width: 400, height: 300),
            styleMask: [.titled], backing: .buffered, defer: false)
        parent.isReleasedWhenClosed = false
        parent.makeKeyAndOrderFront(nil)
        let presenter = IslandPopupPresenter()
        presenter.show(
            PopupSearchField(text: .constant(""), placeholder: "Find", onMove: { _ in }, onSubmit: {}, onCancel: {})
                .frame(width: 240),
            at: try #require(parent.contentView), edge: .bottom)
        let panel = try #require(presenter.shownPanel)
        defer {
            presenter.close()
            parent.close()
        }
        let focused = await eventually(.seconds(3)) {
            guard let editor = panel.firstResponder as? NSText else { return false }
            return (editor.delegate as? NSSearchField)?.accessibilityIdentifier() == "session-search"
        }
        #expect(focused, "the first responder: \(String(describing: panel.firstResponder))")
    }
}

/// Every frame a window takes, as it takes it.
@MainActor
private final class FrameLog: NSObject {
    private(set) var frames: [NSRect] = []
    private let window: NSWindow

    init(_ window: NSWindow) {
        self.window = window
        super.init()
        NotificationCenter.default.addObserver(
            self, selector: #selector(resized), name: NSWindow.didResizeNotification, object: window)
    }

    @objc private func resized() {
        frames.append(window.frame)
    }

    func stop() {
        NotificationCenter.default.removeObserver(self)
    }
}
