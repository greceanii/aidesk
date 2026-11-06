import AIDeskCore
import Foundation
import SwiftTerm

/// Runs a command the agent suggested the user run with `!` (phase 21, F26;
/// `SECURITY.md`): only on the user's click on its ▶, only while the agent
/// waits for input, in the agent's own shell mode.
extension AppModel {
    /// The scanner of the session's live terminal; nil for a shell or a run
    /// without a terminal.
    func suggestedCommands(of item: SessionItem) -> SuggestedCommandScanner? {
        guard item.provider != .shell, item.isLive else { return nil }
        return runtime.terminal(for: item.run)?.view.suggestedCommands
    }

    /// Why the ▶ cannot run a command now, or nil when it can.
    func suggestedCommandBlocker(_ item: SessionItem) -> String? {
        guard item.isLive else { return "The session has ended." }
        return SuggestedCommands.reasonNotNow(agent: item.provider.displayName, status: item.agentStatus)
    }

    /// The click on a command's ▶: types it as the keys would, waits for
    /// the agent to show its shell mode, and only then presses Return.
    func runSuggestedCommand(_ command: SuggestedCommand, in item: SessionItem) {
        guard let scanner = suggestedCommands(of: item) else { return }
        if let blocker = suggestedCommandBlocker(item) {
            scanner.outcome = (command.text, blocker)
            return
        }
        guard let terminal = runtime.terminal(for: item.run) else { return }
        let view = terminal.view
        let run = item.run
        let agent = item.provider.displayName
        Task { @MainActor [weak self] in
            let outcome = await SuggestedCommandRun.run(
                command.text,
                write: { bytes in self?.runtime.write(bytes, to: run) },
                promptRows: { SuggestedCommandRun.promptRows(of: view) },
                keyFlags: { view.keyboardEnhancementFlags },
                wait: { try? await Task.sleep(for: $0) })
            switch outcome {
            case .ran:
                scanner.outcome = nil
                self?.shell.terminalFocusRequest += 1
            case .alreadyInShellMode:
                scanner.outcome = (
                    command.text,
                    "\(agent)'s prompt is in its shell mode already: finish or clear what is typed there first."
                )
            case .noShellMode:
                scanner.outcome = (
                    command.text,
                    "\(agent) did not switch to its shell mode, so nothing ran; the typed text was taken back."
                )
            }
        }
    }
}

/// The steps of one click, apart from the app so tests can drive them.
@MainActor
enum SuggestedCommandRun {
    enum Outcome: Equatable {
        /// Typed and run with Return.
        case ran
        /// The prompt was in shell mode before: nothing was typed.
        case alreadyInShellMode
        /// The shell mode did not show: what was typed was deleted again.
        case noShellMode
    }

    /// How long the click waits for the shell mode: `attempts` looks, `step` apart.
    static let attempts = 15
    static let step = Duration.milliseconds(100)

    /// Never presses Return on text that is not in the shell mode: there it
    /// would be a prompt to the agent, a paid request the user did not ask for.
    static func run(
        _ text: String, write: ([UInt8]) -> Void, promptRows: () -> [String], keyFlags: () -> KittyKeyboardFlags,
        wait: (Duration) async -> Void
    ) async -> Outcome {
        if SuggestedCommands.showsShellMode(promptRows()) { return .alreadyInShellMode }
        // Typed, not pasted: both CLIs enter the shell mode only on a typed
        // `!` at the start of an empty prompt.
        write(Array(text.utf8))
        for _ in 0..<attempts {
            await wait(step)
            if SuggestedCommands.showsShellMode(promptRows()) {
                write(key(13, legacy: 0x0D, flags: keyFlags()))
                return .ran
            }
        }
        // A draft the user had in the prompt stays as it was.
        let backspace = key(127, legacy: 0x7F, flags: keyFlags())
        write(Array(repeating: backspace, count: text.count).flatMap { $0 })
        return .noShellMode
    }

    /// Return or Backspace as the terminal would send the key: the kitty
    /// encoding only when the program asked for every key so.
    static func key(_ code: Int, legacy: UInt8, flags: KittyKeyboardFlags) -> [UInt8] {
        guard flags.contains(.reportAllKeys) else { return [legacy] }
        var text = "\u{1B}[\(code)u"
        if flags.contains(.reportEvents) { text += "\u{1B}[\(code);1:3u" }
        return Array(text.utf8)
    }

    /// The rows around the agent's prompt: from a few rows above the cursor
    /// to the bottom, where both CLIs show their shell mode. The agent's
    /// reply above, which may well name the shell mode, is not read.
    static func promptRows(of view: TerminalView) -> [String] {
        let snapshot = view.terminalStateSnapshot()
        let rows = snapshot.dimensions.rows
        let cursor = min(max(snapshot.cursor.row, 0), max(rows - 1, 0))
        return view.visibleRowsText(max(0, cursor - 4)..<rows)
    }
}
