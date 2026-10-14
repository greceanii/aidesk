import AppKit
import SwiftTerm

/// Handles a key press before the terminal engine does, such as the
/// Ctrl+letter normalizer of ADR-003 (`ControlKeyNormalizer`).
@MainActor
protocol TerminalKeyInterceptor {
    /// Returns true when the key was handled and must not reach the engine.
    func handle(_ event: NSEvent, in terminal: TerminalView) -> Bool
}

/// Turns files dropped on a terminal into the text to insert.
///
/// SwiftTerm does not accept drops, so the app does (ADR-003): the
/// shell-escaping `PathDropHandler`.
@MainActor
protocol TerminalFileDropHandler {
    /// Nil refuses the drop.
    func text(forDroppedFiles files: [URL]) -> String?
}

/// Sends a key press to the interceptors of the terminal that has the focus.
@MainActor
enum TerminalKeyRouting {
    /// Returns true when an interceptor consumed the key.
    static func route(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown,
            let focused = event.window?.firstResponder as? TerminalView,
            let container = focused.superview as? TerminalContainerView,
            let surface = container.surface, surface.view === focused
        else { return false }
        return surface.handleKeyDown(event)
    }
}
