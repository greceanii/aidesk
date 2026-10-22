import AIDeskCore
import AppKit
import OSLog

/// A second AIDesk on the same data directory (phase 10, RISKS Q34): it
/// says so, brings the copy that holds the data to the front and quits.
///
/// It runs before the launch finishes and before any window, so the copy
/// writes nothing: the store was never opened, no event socket was made,
/// no preference or window state was saved.
@MainActor
enum AlreadyRunning {
    /// Shows the alert (unless `quietly`, for the tests that launch two
    /// copies), activates the other copy and ends this process.
    static func handOver(to pid: Int32?, dataRoot: URL, quietly: Bool) -> Never {
        let logger = Logger(subsystem: AppModel.bundleIdentifier, category: "lifecycle")
        let holder = pid.map(String.init) ?? "unknown"
        logger.notice("another AIDesk (pid \(holder, privacy: .public)) holds the data folder: quitting")
        if quietly {
            let line = "AIDesk is already running: pid \(holder) holds \(dataRoot.path)\n"
            FileHandle.standardError.write(Data(line.utf8))
        } else {
            let alert = NSAlert()
            alert.alertStyle = .informational
            alert.messageText = "AIDesk is already running"
            alert.informativeText =
                "Another AIDesk uses the same data folder (\(dataRoot.path)). "
                + "This copy quits without changing anything; the other one is brought to the front."
            alert.addButton(withTitle: "Switch to AIDesk")
            NSApp.activate()
            alert.runModal()
        }
        holderApp(pid: pid, allowAnyCopy: !quietly)?.activate()
        exit(0)
    }

    /// The app that holds the lock, by the PID its file names; only when
    /// none is named, any other running AIDesk (the user's own launches).
    private static func holderApp(pid: Int32?, allowAnyCopy: Bool) -> NSRunningApplication? {
        let me = NSRunningApplication.current.processIdentifier
        if let pid, pid != me, let app = NSRunningApplication(processIdentifier: pid),
            app.bundleIdentifier == AppModel.bundleIdentifier
        {
            return app
        }
        guard pid == nil, allowAnyCopy else { return nil }
        return NSRunningApplication.runningApplications(withBundleIdentifier: AppModel.bundleIdentifier)
            .first { $0.processIdentifier != me }
    }
}
