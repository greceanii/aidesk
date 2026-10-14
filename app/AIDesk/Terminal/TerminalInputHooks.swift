import AppKit
import SwiftTerm

/// Handles a key press before the terminal engine does.
///
/// Phase 02.6 adds the Ctrl+letter normalizer of ADR-003: with a non-Latin
/// layout SwiftTerm sends the code of the layout character, which Codex does
/// not read (verified workaround:
/// `experiments/phase-00/Spike/Sources/SpikeApp/ControlKeyNormalizer.swift`).
@MainActor
protocol TerminalKeyInterceptor {
    /// Returns true when the key was handled and must not reach the engine.
    func handle(_ event: NSEvent, in terminal: TerminalView) -> Bool
}

/// Turns files dropped on a terminal into the text to insert.
///
/// SwiftTerm does not accept drops, so the app does (ADR-003). Phase 02.6
/// adds the shell-escaping handler; a path with control characters is sent
/// as `$'…'`, because a raw newline would arrive as Enter.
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
