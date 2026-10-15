import AppKit
import SwiftUI

/// The window around the Islands layout (14.5): the title bar is transparent
/// and the content fills the whole window (the scene's `.hiddenTitleBar`),
/// the window background is `windowBackground`, and the window controls sit
/// in the middle of the top bar.
///
/// AppKit lays the controls out for a 28 pt title bar. They are moved down by
/// giving their container the height that centres them in the 40 pt top bar;
/// AppKit lays the title bar out again on a resize or a full-screen change,
/// so the height is set again after each one.
struct WindowChrome: NSViewRepresentable {
    /// Whether the window is in full screen, where macOS hides the controls.
    @Binding var isFullScreen: Bool

    func makeNSView(context: Context) -> WindowChromeView {
        let view = WindowChromeView()
        view.onFullScreenChange = { value in
            if isFullScreen != value { isFullScreen = value }
        }
        return view
    }

    func updateNSView(_ view: WindowChromeView, context: Context) {}
}

final class WindowChromeView: NSView {
    var onFullScreenChange: ((Bool) -> Void)?
    private var observers: [NSObjectProtocol] = []

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        guard let window else { return }
        window.backgroundColor = DesignTokens.windowBackground.nsColor
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.titlebarSeparatorStyle = .none
        let names: [Notification.Name] = [
            NSWindow.didResizeNotification, NSWindow.didEndLiveResizeNotification,
            NSWindow.didEnterFullScreenNotification, NSWindow.didExitFullScreenNotification,
            NSWindow.didBecomeKeyNotification, NSWindow.didChangeScreenNotification,
        ]
        for name in names {
            observers.append(
                NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) {
                    [weak self] _ in
                    MainActor.assumeIsolated { self?.placeWindowControls() }
                })
        }
        placeWindowControls()
    }

    /// Centres the close, minimize and zoom buttons in the top bar.
    func placeWindowControls() {
        guard let window, let close = window.standardWindowButton(.closeButton),
            let container = close.superview?.superview
        else { return }
        let fullScreen = window.styleMask.contains(.fullScreen)
        onFullScreenChange?(fullScreen)
        guard !fullScreen else { return }
        // The buttons keep their distance from the bottom of the title bar,
        // so a taller container moves their centre down by the same amount.
        let centreFromTop = window.frame.height - close.convert(close.bounds, to: nil).midY
        var frame = container.frame
        let height = frame.height + DesignTokens.topBarHeight / 2 - centreFromTop
        guard abs(frame.height - height) > 0.5 else { return }
        frame.size.height = height
        frame.origin.y = window.frame.height - height
        container.frame = frame
    }

    override func removeFromSuperview() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        super.removeFromSuperview()
    }
}

/// The empty part of the top bar: dragging moves the window and a double
/// click does what the user chose for a title bar in System Settings (zoom
/// by default, minimize, or nothing), as a native title bar does.
struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> WindowDragAreaView {
        WindowDragAreaView()
    }

    func updateNSView(_ view: WindowDragAreaView, context: Context) {}
}

final class WindowDragAreaView: NSView {
    override var mouseDownCanMoveWindow: Bool { true }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        if event.clickCount == 2 {
            switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
            case "Minimize": window.performMiniaturize(nil)
            case "None": break
            default: window.performZoom(nil)
            }
        } else {
            window.performDrag(with: event)
        }
    }
}
