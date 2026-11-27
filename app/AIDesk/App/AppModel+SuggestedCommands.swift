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
        // One click at a time: a second run would type its command after the
        // first one's text in the same prompt.
        guard !scanner.isRunning else { return }
        if let blocker = suggestedCommandBlocker(item) {
            scanner.outcome = (command.text, blocker)
            return
        }
        guard let terminal = runtime.terminal(for: item.run) else { return }
        let view = terminal.view
        let run = item.run
        let agent = item.provider.displayName
        scanner.isRunning = true
        Task { @MainActor [weak self] in
            let outcome = await SuggestedCommandRun.run(
                command.text,
                write: { bytes in self?.runtime.write(bytes, to: run) },
                prompt: { scanner.screen.promptScreen(above: SuggestedCommandRun.rowsAbovePrompt) },
                keyFlags: { view.keyboardEnhancementFlags },
                wait: { try? await Task.sleep(for: $0) })
            scanner.isRunning = false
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
                    "\(agent)'s prompt did not show this command in its shell mode, so nothing ran; the typed text was taken back."
                )
            case .stillInPrompt:
                scanner.outcome = (
                    command.text, "The command is in \(agent)'s prompt but did not run: press Return there to run it."
                )
                self?.shell.terminalFocusRequest += 1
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
        /// The input did not show exactly the command in the shell mode:
        /// what was typed was deleted again.
        case noShellMode
        /// Typed in the shell mode, but two Returns left it in the prompt.
        case stillInPrompt
    }

    /// How long the click waits for the shell mode: `attempts` looks, `step` apart.
    static let attempts = 15
    static let step = Duration.milliseconds(100)
    /// Looks after Return that must all still find the command in the input
    /// before Return is pressed once more (a completion list took the first).
    static let settleLooks = 5

    /// Never presses Return on text that is not in the shell mode: there it
    /// would be a prompt to the agent, a paid request the user did not ask for.
    static func run(
        _ text: String, write: ([UInt8]) -> Void, prompt: () -> SuggestedCommands.PromptScreen,
        keyFlags: () -> KittyKeyboardFlags, wait: (Duration) async -> Void
    ) async -> Outcome {
        if SuggestedCommands.showsShellMode(prompt()) { return .alreadyInShellMode }
        // Typed, not pasted: both CLIs enter the shell mode only on a typed
        // `!` at the start of an empty prompt, and Claude Code takes a long
        // text that arrives at once for a paste (F39). So the `!` goes alone,
        // the rest in pieces a little apart, as fast typing would.
        for piece in typingPieces(of: text) {
            write(Array(piece.utf8))
            await wait(typingGap)
        }
        for _ in 0..<attempts {
            await wait(step)
            // Exactly the clicked command after the shell mode's `!` in the
            // input, not the hint alone: the hint stays when the text in the
            // input changed, and Claude Code hides it behind its completion
            // list when the command holds a path.
            if SuggestedCommands.inputHolds(text, inShellMode: prompt()) {
                return await pressReturn(text, write: write, prompt: prompt, keyFlags: keyFlags, wait: wait)
            }
        }
        // A draft the user had in the prompt stays as it was.
        let backspace = key(127, legacy: 0x7F, flags: keyFlags())
        write(Array(repeating: backspace, count: text.count).flatMap { $0 })
        return .noShellMode
    }

    /// Return; once more only when the input still holds exactly the
    /// command in the shell mode at every look for a while after it: a
    /// completion list took the first Return. Never a third.
    private static func pressReturn(
        _ text: String, write: ([UInt8]) -> Void, prompt: () -> SuggestedCommands.PromptScreen,
        keyFlags: () -> KittyKeyboardFlags, wait: (Duration) async -> Void
    ) async -> Outcome {
        for _ in 0..<2 {
            write(key(13, legacy: 0x0D, flags: keyFlags()))
            for _ in 0..<settleLooks {
                await wait(step)
                guard SuggestedCommands.inputHolds(text, inShellMode: prompt()) else { return .ran }
            }
        }
        return .stillInPrompt
    }

    /// The most bytes written at once while a command is typed, and the
    /// pause after each piece.
    static let typingPiece = 48
    static let typingGap = Duration.milliseconds(12)

    /// The `!` alone, then the rest in pieces of at most `typingPiece`
    /// bytes, never cutting a character.
    static func typingPieces(of text: String) -> [String] {
        guard let bang = text.first else { return [] }
        var pieces = [String(bang)]
        var piece = ""
        for character in text.dropFirst() {
            if piece.utf8.count + character.utf8.count > typingPiece {
                pieces.append(piece)
                piece = ""
            }
            piece.append(character)
        }
        if !piece.isEmpty { pieces.append(piece) }
        return pieces
    }

    /// Return or Backspace as the terminal would send the key: the kitty
    /// encoding only when the program asked for every key so.
    static func key(_ code: Int, legacy: UInt8, flags: KittyKeyboardFlags) -> [UInt8] {
        guard flags.contains(.reportAllKeys) else { return [legacy] }
        var text = "\u{1B}[\(code)u"
        if flags.contains(.reportEvents) { text += "\u{1B}[\(code);1:3u" }
        return Array(text.utf8)
    }

    /// Rows read above the cursor: a long command wraps over many rows of
    /// the input (F39: 4 rows lost the `!` of a long one, and the click took
    /// the command back). The hint is still looked for only around the
    /// prompt (`SuggestedCommands.hintRowsAbove`).
    static let rowsAbovePrompt = SuggestedCommands.maximumInputRows
}
