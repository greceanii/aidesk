import Foundation

/// A control sequence the terminal engine found in a run's output
/// (`CLI-INTEGRATION.md`, "Terminal signals").
///
/// Any program can print these, including `cat` of a file, so they are always
/// `EventSource.terminalSignal`, never a provider event.
public enum TerminalSignal: Hashable, Sendable {
    /// OSC 0 / OSC 2: a title suggestion.
    case title(String)
    /// OSC 7: the shell's current directory.
    case workingDirectory(String)
    /// OSC 9 / 99 / 777: the program asked for attention. The text is not
    /// kept: for Codex it is the agent's reply.
    case notification(code: Int)
    /// OSC 7501: program status, for example `state=working` from Claude Code.
    case programStatus(String)
    /// OSC 133: shell prompt and command marks.
    case promptMark(String)
    /// BEL; bells within 100 ms arrive as one.
    case bell
    /// OSC 52 read or write; always denied, only the attempt is reported.
    case clipboardAccessDenied
}

/// A terminal signal with the time the terminal engine read it from the
/// output. An agent status from the terminal is ordered against the hook
/// messages by this time, not by when the main actor got to the signal
/// (phase 04).
public struct TimedTerminalSignal: Hashable, Sendable {
    public let signal: TerminalSignal
    public let at: Date

    public init(_ signal: TerminalSignal, at: Date) {
        self.signal = signal
        self.at = at
    }
}

/// Feeds one run's PTY stream into the terminal engine and reports the
/// terminal signals (phase 02).
///
/// The engine keeps parsing while no view shows the terminal: hiding a tab
/// must not lose output or corrupt the screen state. The visual view is
/// attached by the app's terminal host; this interface has no UI types, so the
/// domain does not depend on AppKit.
@MainActor
public protocol TerminalAdapter: AnyObject {
    var run: RunIdentity { get }
    var size: TerminalSize { get }

    /// Inserts text as if the user pasted it: inside bracketed paste when the
    /// program enabled it, so a newline is not Enter (phase 02.6, dropped paths).
    func paste(_ text: String)

    /// Signals from now on. Each call returns a new stream. Signals of one
    /// kind keep their output order; across kinds the order is approximate,
    /// because SwiftTerm reports titles and the directory through its
    /// delegate and the other sequences through a separate observer.
    func signals() -> AsyncStream<TimedTerminalSignal>
}
