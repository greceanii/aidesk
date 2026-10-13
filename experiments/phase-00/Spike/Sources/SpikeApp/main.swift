import AppKit
import SwiftTerm

/// Command-line options. Tests launch the app with `open -n AIDeskSpike.app --args ...`,
/// which gives it the same launchd environment as a launch from Finder.
struct SpikeOptions: Sendable {
    var controlSocket = "/private/tmp/aidesk-spike-\(getuid())/control.sock"
    var eventsSocket: String? = "/private/tmp/aidesk-spike-\(getuid())/events.sock"
    var hookPath: String?
    var termProgram = "AIDeskSpike"
    var defaultLang = "en_US.UTF-8"
    var windowFrame = NSRect(x: 60, y: 60, width: 1100, height: 700)

    static func parse(_ arguments: [String]) -> SpikeOptions {
        var options = SpikeOptions()
        let bundledHook = Bundle.main.bundleURL
            .appendingPathComponent("Contents/MacOS/AIDeskHook").path
        if FileManager.default.isExecutableFile(atPath: bundledHook) {
            options.hookPath = bundledHook
        }
        var index = 1
        func next() -> String? {
            index += 1
            return index < arguments.count ? arguments[index] : nil
        }
        while index < arguments.count {
            switch arguments[index] {
            case "--control": options.controlSocket = next() ?? options.controlSocket
            case "--events": options.eventsSocket = next()
            case "--hook": options.hookPath = next()
            case "--term-program": options.termProgram = next() ?? options.termProgram
            case "--lang": options.defaultLang = next() ?? options.defaultLang
            default: break
            }
            index += 1
        }
        return options
    }
}

@MainActor
final class SpikeAppDelegate: NSObject, NSApplicationDelegate {
    private let options: SpikeOptions
    private var window: NSWindow?
    private var controller: SpikeController?
    private var servers: [UnixSocketServer] = []
    private var keyMonitor: Any?

    init(options: SpikeOptions) {
        self.options = options
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = Self.makeMainMenu()
        let window = NSWindow(
            contentRect: options.windowFrame, styleMask: [.titled, .resizable, .miniaturizable],
            backing: .buffered, defer: false)
        window.title = "AIDesk spike"
        window.isReleasedWhenClosed = false
        let split = NSSplitView(frame: window.contentLayoutRect)
        split.isVertical = true
        split.dividerStyle = .thin
        split.autoresizingMask = [.width, .height]
        let half = NSRect(x: 0, y: 0, width: split.bounds.width / 2, height: split.bounds.height)
        let panes = [TerminalPane(index: 0, frame: half), TerminalPane(index: 1, frame: half)]
        for pane in panes { split.addSubview(pane) }
        window.contentView = split
        split.adjustSubviews()
        // Shown without activating: the spike must not take focus from the user.
        window.orderFrontRegardless()
        self.window = window

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if let view = event.window?.firstResponder as? TerminalView,
                ControlKeyNormalizer.handle(event, in: view)
            {
                return nil
            }
            return event
        }

        let controller = SpikeController(options: options, window: window, panes: panes)
        self.controller = controller
        startServers(controller)
    }

    private func startServers(_ controller: SpikeController) {
        let control = UnixSocketServer(path: options.controlSocket) { line in
            DispatchQueue.main.sync { MainActor.assumeIsolated { controller.handleControl(line) } }
        }
        var servers = [control]
        if let eventsPath = options.eventsSocket {
            servers.append(
                UnixSocketServer(path: eventsPath) { line in
                    DispatchQueue.main.sync { MainActor.assumeIsolated { controller.handleHookEvent(line) } }
                })
        }
        for server in servers {
            do {
                try Self.prepareSocketDirectory(for: server.path)
                try server.start()
            } catch {
                FileHandle.standardError.write(Data("socket \(server.path): \(error)\n".utf8))
            }
        }
        self.servers = servers
    }

    /// Creates the socket's directory, or checks an existing one: it must be
    /// a real directory owned by this user and closed to everyone else. The
    /// default path is predictable and /private/tmp is shared, so another
    /// user could create the directory first and replace the sockets in it.
    private static func prepareSocketDirectory(for socketPath: String) throws {
        let directory = (socketPath as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(
            atPath: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        var info = stat()
        guard lstat(directory, &info) == 0 else { throw SpikeError("\(directory): cannot stat") }
        guard info.st_mode & S_IFMT == S_IFDIR else { throw SpikeError("\(directory): not a directory") }
        guard info.st_uid == getuid() else { throw SpikeError("\(directory): owned by another user") }
        guard info.st_mode & 0o077 == 0 else { throw SpikeError("\(directory): open to other users") }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    private static func makeMainMenu() -> NSMenu {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(
            withTitle: "Quit AIDesk spike", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)
        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu
        main.addItem(editItem)
        return main
    }
}

let options = SpikeOptions.parse(CommandLine.arguments)
let app = NSApplication.shared
let appDelegate = SpikeAppDelegate(options: options)
app.delegate = appDelegate
app.setActivationPolicy(.regular)
app.run()
