import AppKit
import SwiftTerm

/// What to launch for one run. `argv[0]` is an absolute executable path.
struct LaunchSpec: Sendable {
    var argv: [String]
    var cwd: String
    var extraEnvironment: [String: String] = [:]
    /// Wrap the command in the user's login shell (`zsh -l -c 'exec "$@"'`),
    /// so PATH and other login settings match an ordinary terminal tab.
    var viaLoginShell = false
}

/// One observation from the terminal or the process, in arrival order.
struct SignalRecord: Sendable {
    let time: Date
    let kind: String
    let detail: String
}

/// A session owns the PTY process and the terminal state for its whole life.
///
/// The terminal view is owned here, not by the window: hosts attach and detach
/// it, and the process keeps running and its output keeps being parsed while
/// the view is not in any window.
@MainActor
final class TerminalSession: NSObject, LocalProcessTerminalViewDelegate {
    let name: String
    let sessionID = UUID()
    let runID = UUID()
    let terminalView: LocalProcessTerminalView
    private(set) var signals: [SignalRecord] = []
    private(set) var exitCode: Int32?
    private(set) var hasExited = false
    private(set) var startedAt: Date?
    private(set) var pid: pid_t = 0
    private(set) var launchArgv: [String] = []

    private let delegateProxy = TerminalDelegateProxy()
    private var oscObservation: TerminalOscObservation?
    private static let maxSignals = 2000

    init(name: String, frame: NSRect) {
        self.name = name
        terminalView = LocalProcessTerminalView(frame: frame)
        super.init()
        terminalView.processDelegate = self
        // SwiftTerm handles BEL in a protocol-extension default, which a
        // subclass cannot override. A proxy delegate sees BEL and forwards
        // everything else to the view's own implementation.
        delegateProxy.target = terminalView
        delegateProxy.onBell = { [weak self] in self?.record("bell", "") }
        terminalView.terminalDelegate = delegateProxy
        oscObservation = terminalView.observeOscEvents { [weak self] event in
            let payload = String(decoding: event.payload.prefix(300), as: UTF8.self)
            Task { @MainActor in self?.record("osc", "\(event.code);\(payload)") }
        }
    }

    func start(_ spec: LaunchSpec, environment: [String: String]) {
        var argv = spec.argv
        if spec.viaLoginShell {
            // "$@" keeps every argument a separate word: no string concatenation.
            argv = ["/bin/zsh", "-l", "-c", "exec \"$@\"", "zsh"] + argv
        }
        launchArgv = argv
        let env = environment.map { "\($0.key)=\($0.value)" }.sorted()
        terminalView.startProcess(
            executable: argv[0],
            args: Array(argv.dropFirst()),
            environment: env,
            execName: nil,
            currentDirectory: spec.cwd)
        pid = terminalView.process.shellPid
        startedAt = Date()
        record("start", "pid=\(pid) argv0=\(argv[0])")
    }

    var isRunning: Bool { terminalView.process.running }

    func record(_ kind: String, _ detail: String) {
        signals.append(SignalRecord(time: Date(), kind: kind, detail: detail))
        if signals.count > Self.maxSignals {
            signals.removeFirst(signals.count - Self.maxSignals)
        }
    }

    // MARK: LocalProcessTerminalViewDelegate

    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {
        record("size", "\(newCols)x\(newRows)")
    }

    func setTerminalTitle(source: LocalProcessTerminalView, title: String) {
        record("title", title)
    }

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
        record("cwd", directory ?? "")
    }

    func processTerminated(source: TerminalView, exitCode: Int32?) {
        hasExited = true
        self.exitCode = exitCode
        record("exit", exitCode.map(String.init) ?? "signal")
    }
}

/// Forwards every terminal delegate call to the view, except that BEL is
/// reported to the session instead of beeping.
@MainActor
final class TerminalDelegateProxy: TerminalViewDelegate {
    weak var target: LocalProcessTerminalView?
    var onBell: (() -> Void)?

    private var forward: TerminalViewDelegate? { target }

    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
        forward?.sizeChanged(source: source, newCols: newCols, newRows: newRows)
    }

    func setTerminalTitle(source: TerminalView, title: String) {
        forward?.setTerminalTitle(source: source, title: title)
    }

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
        forward?.hostCurrentDirectoryUpdate(source: source, directory: directory)
    }

    func send(source: TerminalView, data: ArraySlice<UInt8>) {
        forward?.send(source: source, data: data)
    }

    func scrolled(source: TerminalView, position: Double) {
        forward?.scrolled(source: source, position: position)
    }

    func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {
        // The spike never opens links from terminal output.
    }

    func bell(source: TerminalView) {
        onBell?()
    }

    func clipboardCopy(source: TerminalView, content: Data) {
        forward?.clipboardCopy(source: source, content: content)
    }

    func clipboardRead(source: TerminalView) -> Data? {
        forward?.clipboardRead(source: source)
    }

    func kittyClipboardCapabilities(source: TerminalView) -> KittyClipboardCapabilities {
        forward?.kittyClipboardCapabilities(source: source) ?? []
    }

    func kittyClipboardAvailableMimeTypes(
        source: TerminalView, location: KittyClipboardLocation
    ) -> [String]? {
        forward?.kittyClipboardAvailableMimeTypes(source: source, location: location)
    }

    func kittyClipboardRead(
        source: TerminalView, location: KittyClipboardLocation, mimeType: String
    ) -> KittyClipboardReadResult? {
        forward?.kittyClipboardRead(source: source, location: location, mimeType: mimeType)
    }

    func kittyClipboardWrite(
        source: TerminalView, location: KittyClipboardLocation, content: KittyClipboardWriteContent
    ) -> KittyClipboardWriteResult {
        forward?.kittyClipboardWrite(source: source, location: location, content: content)
            ?? .unsupported
    }

    func kittyClipboardRequestPermission(
        source: TerminalView, request: KittyClipboardPermissionRequest
    ) -> KittyClipboardPermissionResult {
        forward?.kittyClipboardRequestPermission(source: source, request: request) ?? .deny
    }

    func iTermContent(source: TerminalView, content: ArraySlice<UInt8>) {
        forward?.iTermContent(source: source, content: content)
    }

    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {
        forward?.rangeChanged(source: source, startY: startY, endY: endY)
    }

    func programStatusChanged(source: TerminalView, records: [TerminalProgramStatus]) {
        forward?.programStatusChanged(source: source, records: records)
    }
}
