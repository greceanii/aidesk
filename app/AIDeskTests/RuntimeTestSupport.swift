import AIDeskCore
import AppKit
import Foundation
import SwiftTerm
import Testing

@testable import AIDesk

/// Launches of the PTY fixtures in `app/Fixtures` for the runtime tests.
@MainActor
enum FixtureLaunch {
    /// The environment of a launch from Finder plus HOME, so the child gets
    /// what a real launch gets, minus the user's PATH.
    static func environment(for run: RunIdentity, appEnvironment: [String: String]? = nil) -> [String: String] {
        let app = appEnvironment ?? ["HOME": NSHomeDirectory(), "PATH": "/usr/bin:/bin:/usr/sbin:/sbin"]
        return ChildEnvironment.make(
            appEnvironment: app, path: "/usr/bin:/bin:/usr/sbin:/sbin", lang: "en_US.UTF-8", run: run)
    }

    /// A zsh fixture with `-f`, so no startup file of the user runs.
    static func zsh(
        _ name: String, _ arguments: [String] = [], in directory: String = NSTemporaryDirectory(), run: RunIdentity,
        graceful: GracefulStop = .hangUp
    ) -> ResolvedLaunch {
        ResolvedLaunch(
            executable: "/bin/zsh", arguments: ["-f", FixturePaths.fixture(name)] + arguments,
            workingDirectory: directory, environment: environment(for: run), gracefulStop: graceful)
    }

    static func python(_ name: String, _ arguments: [String] = [], run: RunIdentity) -> ResolvedLaunch {
        ResolvedLaunch(
            executable: "/usr/bin/python3", arguments: ["-I", FixturePaths.fixture(name)] + arguments,
            workingDirectory: NSTemporaryDirectory(), environment: environment(for: run))
    }

    static func program(_ executable: String, _ arguments: [String] = [], run: RunIdentity) -> ResolvedLaunch {
        ResolvedLaunch(
            executable: executable, arguments: arguments, workingDirectory: NSTemporaryDirectory(),
            environment: environment(for: run))
    }

    /// An interactive zsh without startup files: a shell session that reads
    /// no file of the user.
    static func interactiveShell(run: RunIdentity) -> ResolvedLaunch {
        ResolvedLaunch(
            executable: "/bin/zsh", arguments: ["-f", "-i"], workingDirectory: NSTemporaryDirectory(),
            environment: environment(for: run), gracefulStop: .hangUp)
    }
}

extension RunIdentity {
    static func make() -> RunIdentity {
        RunIdentity(session: SessionID(UUID()), run: RunID(UUID()))
    }
}

extension RunTerminal {
    /// The whole active buffer (scrollback and screen) as text.
    var text: String {
        String(decoding: view.getBufferAsData(kind: .active), as: UTF8.self)
    }

    func bufferText(_ kind: Terminal.BufferKind) -> String {
        String(decoding: view.getBufferAsData(kind: kind), as: UTF8.self)
    }

    var lines: [String] {
        text.split(separator: "\n", omittingEmptySubsequences: false).map {
            String($0).trimmingCharacters(in: .whitespaces)
        }
    }
}

/// A runtime for one test, with its runs stopped at the end whatever happened.
@MainActor
final class RuntimeHarness {
    let runtime: PTYSessionRuntime
    private(set) var events: [RunEvent] = []
    private var eventsTask: Task<Void, Never>?

    init(runtime: PTYSessionRuntime = PTYSessionRuntime()) {
        self.runtime = runtime
        let stream = runtime.events()
        eventsTask = Task { [weak self] in
            for await event in stream { self?.events.append(event) }
        }
    }

    /// Starts a run and returns its terminal.
    func start(_ launch: (RunIdentity) -> ResolvedLaunch, size: TerminalSize = TerminalSize(columns: 100, rows: 30))
        throws -> (RunIdentity, RunTerminal)
    {
        let run = RunIdentity.make()
        try runtime.start(launch(run), as: run, size: size)
        return (run, try #require(runtime.terminal(for: run)))
    }

    func changes(of run: RunIdentity) -> [RunLifecycleEvent] {
        events.filter { $0.run == run }.map(\.change)
    }

    func finish() async {
        await runtime.stopAll(mode: .forced(EscalationPolicy(terminateGrace: .seconds(1), killGrace: .seconds(1))))
        eventsTask?.cancel()
    }
}

/// A process tree whose stop waits until `open()` and then reports one
/// made-up process that survived; it signals nothing. The leader itself is
/// the real one.
final class GatedProcessTree: ProcessTreeController {
    static let survivor = ProcessIdentity(pid: Int32.max, startTimeMicroseconds: 1)
    private let gate: AsyncStream<Void>
    private let continuation: AsyncStream<Void>.Continuation

    init() {
        (gate, continuation) = AsyncStream.makeStream(of: Void.self)
    }

    func open() {
        continuation.finish()
    }

    func snapshot(leader: ProcessIdentity) throws -> ProcessTreeSnapshot {
        ProcessTreeSnapshot(leader: leader, descendants: [Self.survivor], processGroups: [])
    }

    func terminate(_ snapshot: ProcessTreeSnapshot, policy: EscalationPolicy) async -> [ProcessIdentity] {
        for await _ in gate {}
        return [Self.survivor]
    }

    func isAlive(_ process: ProcessIdentity) -> Bool {
        process == Self.survivor || ProcessInspector.isAlive(process)
    }
}

/// Polls on the main actor until the condition holds.
@MainActor
func eventually(_ timeout: Duration = .seconds(10), _ condition: () -> Bool) async -> Bool {
    let deadline = ContinuousClock.now.advanced(by: timeout)
    while !condition() {
        if ContinuousClock.now >= deadline { return false }
        try? await Task.sleep(for: .milliseconds(20))
    }
    return true
}

/// A window with one terminal container, for attach / detach and key tests.
@MainActor
final class TestWindow {
    let window: NSWindow
    let container: TerminalContainerView

    init(size: NSSize = NSSize(width: 800, height: 500)) {
        container = TerminalContainerView(frame: NSRect(origin: .zero, size: size))
        window = NSWindow(
            contentRect: container.frame, styleMask: [.titled], backing: .buffered, defer: false)
        // ARC owns the window; the AppKit default would release it again on close.
        window.isReleasedWhenClosed = false
        window.contentView = container
    }

    func show(_ terminal: RunTerminal) {
        container.attach(terminal.surface)
        window.makeFirstResponder(terminal.view)
    }

    func close() {
        container.detach()
        window.close()
    }

    /// A real key event through the window, the AppKit → keyDown path,
    /// after the app's key routing (the local monitor) had its turn.
    func press(
        keyCode: UInt16, characters: String, ignoringModifiers: String, modifiers: NSEvent.ModifierFlags = []
    ) throws {
        let event = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: modifiers,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                characters: characters, charactersIgnoringModifiers: ignoringModifiers, isARepeat: false,
                keyCode: keyCode))
        if !TerminalKeyRouting.route(event) {
            window.sendEvent(event)
        }
    }
}
