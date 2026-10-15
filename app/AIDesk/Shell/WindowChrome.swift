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
    let shell: ShellState
    /// Whether the window is in full screen, where macOS hides the controls.
    @Binding var isFullScreen: Bool

    func makeNSView(context: Context) -> WindowChromeView {
        let view = WindowChromeView()
        view.onFullScreenChange = { value in
            if isFullScreen != value { isFullScreen = value }
        }
        view.controlFrames = { [weak shell] in shell?.topBarControlFrames.values.map { $0 } ?? [] }
        view.onOpenChange = { [weak shell] open in
            // After the window change, outside SwiftUI's update of the view.
            Task { @MainActor in
                if shell?.isWindowOpen != open { shell?.isWindowOpen = open }
            }
        }
        return view
    }

    func updateNSView(_ view: WindowChromeView, context: Context) {}
}

final class WindowChromeView: NSView {
    var onFullScreenChange: ((Bool) -> Void)?
    /// The window was shown (true) or closed (false).
    var onOpenChange: ((Bool) -> Void)?
    /// The top bar's buttons, where a double click is theirs.
    var controlFrames: () -> [CGRect] = { [] }
    private var observers: [NSObjectProtocol] = []
    private var doubleClickMonitor: Any?

    /// The double click monitor is app-wide, so it lives exactly as long as
    /// the window is open: it goes when the window closes or this view leaves
    /// it, and comes back when the window is shown again.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        guard let window else {
            stopWatchingTitleBarDoubleClicks()
            onOpenChange?(false)
            return
        }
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
        observers.append(
            NotificationCenter.default.addObserver(
                forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.windowIsShown() }
            })
        observers.append(
            NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification, object: window, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.stopWatchingTitleBarDoubleClicks()
                    self?.onOpenChange?(false)
                }
            })
        placeWindowControls()
        windowIsShown()
    }

    /// The window joined or came back (a closed window can be shown again).
    private func windowIsShown() {
        watchTitleBarDoubleClicks()
        onOpenChange?(true)
    }

    /// SwiftUI's hosting view takes the presses in the title bar region: it
    /// moves the window on a drag, but a double click there reaches no view
    /// or gesture. So the window's double clicks are looked at before they
    /// are sent: one in the top bar, not on one of its buttons, does the
    /// title bar's action.
    private func watchTitleBarDoubleClicks() {
        guard doubleClickMonitor == nil else { return }
        doubleClickMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            guard let self, let window = self.window, event.window === window, event.clickCount == 2 else {
                return event
            }
            // Top-left coordinates, as SwiftUI's frames in the window.
            let point = NSPoint(x: event.locationInWindow.x, y: window.frame.height - event.locationInWindow.y)
            guard point.y < DesignTokens.topBarHeight, !self.controlFrames().contains(where: { $0.contains(point) })
            else { return event }
            TitleBarDoubleClick.perform(on: window)
            return nil
        }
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

    private func stopWatchingTitleBarDoubleClicks() {
        if let doubleClickMonitor { NSEvent.removeMonitor(doubleClickMonitor) }
        doubleClickMonitor = nil
    }
}

/// What a double click on a title bar does, as chosen in System Settings
/// (Desktop & Dock): zoom by default, minimize, or nothing.
@MainActor
enum TitleBarDoubleClick {
    static func perform(on window: NSWindow?) {
        guard let window else { return }
        switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
        case "Minimize": window.performMiniaturize(nil)
        case "None": break
        default: window.performZoom(nil)
        }
    }
}

extension View {
    /// The empty part of the top bar moves the window, also below the title
    /// bar region (where AppKit does not); a double click there is handled
    /// by `WindowChromeView`.
    func windowTitleBarBehaviour() -> some View {
        background {
            Rectangle()
                .fill(.clear)
                .contentShape(Rectangle())
                .gesture(WindowDragGesture())
                .allowsWindowActivationEvents(true)
        }
    }

    /// Reports this control's frame, so a double click on it is not taken
    /// for a title bar double click. A control that goes away (no project:
    /// no "+ Session") takes its frame with it.
    func topBarControl(_ identifier: String, shell: ShellState) -> some View {
        onGeometryChange(for: CGRect.self) {
            $0.frame(in: .global)
        } action: { frame in
            shell.topBarControlFrames[identifier] = frame
        }
        .onDisappear { shell.topBarControlFrames[identifier] = nil }
    }
}
