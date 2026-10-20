import AppKit
import SwiftTerm

/// Notices Return pressed in a run's terminal, for the timeline's "last
/// input" (phase 08). It never consumes the key and never sees what was
/// typed: only that plain Return (or the keypad's Enter) went to the
/// program. Shift+Return and Option+Return are line breaks in the agent
/// CLIs, not a submission, so they are not counted.
@MainActor
struct ReturnKeyObserver: TerminalKeyInterceptor {
    let onReturn: @MainActor () -> Void

    /// Return and the keypad's Enter.
    static let keyCodes: Set<UInt16> = [36, 76]

    func handle(_ event: NSEvent, in terminal: TerminalView) -> Bool {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if event.type == .keyDown, Self.keyCodes.contains(event.keyCode), !event.isARepeat,
            modifiers.isDisjoint(with: [.shift, .option, .command, .control])
        {
            onReturn()
        }
        return false
    }
}
