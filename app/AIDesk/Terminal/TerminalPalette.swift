import AppKit
import SwiftTerm

/// The terminal colours of one theme (`DESIGN-SYSTEM.md`, "Terminal palette")
/// installed in SwiftTerm's view (14.10).
///
/// The engine keeps plain RGB colours: its grid, the OSC 10 / 11 / 12 replies
/// and the light / dark report of `CSI ? 996 n` use them. So a theme switch
/// installs the other palette in every terminal, hidden ones included, and
/// then tells the program: one that subscribed with `CSI ? 2031 h` gets
/// `CSI ? 997 ; 1 n` (dark) or `2 n` (light) and can query the new colours.
/// Nothing else changes: the process, the grid and unfinished input stay.
struct TerminalPalette: Equatable {
    let isDark: Bool

    @MainActor
    static func current() -> TerminalPalette {
        TerminalPalette(isDark: NSApp?.effectiveAppearance.isDark ?? false)
    }

    /// - Parameter notify: tells a subscribed program about the change; a new
    ///   terminal only records the scheme, since its program has not started.
    @MainActor
    func install(in view: TerminalView, notify: Bool) {
        let foreground = DesignTokens.terminalForeground.value(dark: isDark).nsColor
        view.nativeForegroundColor = foreground
        view.nativeBackgroundColor = DesignTokens.terminalBackground.value(dark: isDark).nsColor
        view.caretColor = DesignTokens.terminalCursor.value(dark: isDark).nsColor
        view.selectedTextBackgroundColor = DesignTokens.terminalSelection.value(dark: isDark).nsColor
        // The IDE keeps each cell's colour in a selection; SwiftTerm draws
        // selected text in one colour, black by default, which is unreadable
        // on the dark selection.
        view.selectedTextForegroundColor = foreground
        // Last: it redraws the whole screen with the colours above.
        view.installColors(DesignTokens.ansi.map { $0.value(dark: isDark).terminalColor })
        view.updateColorScheme(isDark ? .dark : .light, notify: notify)
    }
}

extension RGBA {
    /// The engine's 16-bit colour.
    var terminalColor: SwiftTerm.Color {
        func component(_ value: Double) -> UInt16 { UInt16((value * 65535).rounded()) }
        return SwiftTerm.Color(red: component(red), green: component(green), blue: component(blue))
    }
}
