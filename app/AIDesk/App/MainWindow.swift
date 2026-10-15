import AppKit

/// Finds, and if needed opens, the main window.
///
/// SwiftUI makes the window of the `Window` scene some time after launch,
/// and only a SwiftUI action can open it again (`openWindow`, captured by
/// `AppCommands`). perf-smoke and the UI tests' window size wait for it here
/// instead of assuming it already exists; a click on the Dock icon with no
/// window open uses it too.
@MainActor
enum MainWindow {
    static let title = "AIDesk"

    static var current: NSWindow? {
        NSApp.windows.first { $0.title == title && $0.isVisible }
    }

    /// Waits up to `timeout` for the window, opening it once halfway if it
    /// has not appeared.
    static func ensure(using model: AppModel, timeout: Duration = .seconds(10)) async -> NSWindow? {
        let clock = ContinuousClock()
        let start = clock.now
        var asked = false
        while clock.now - start < timeout {
            if let window = current { return window }
            if !asked, clock.now - start > timeout / 2 {
                model.openMainWindow?()
                asked = true
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return current
    }
}
