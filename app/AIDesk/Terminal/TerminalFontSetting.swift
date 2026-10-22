import AppKit
import Observation
import SwiftTerm

/// The terminal font size (phase 15, `UX.md`, "Terminal and split"): one
/// size for every terminal, kept for the user, from `terminalFontSizeMin`
/// to `terminalFontSizeMax` in 1 pt steps, `terminalFontSize` by default.
/// View → Bigger (⌘+), Smaller (⌘−), Actual Size (⌘0) and Settings change it.
@MainActor
@Observable
final class TerminalFontSetting {
    static let preferenceKey = "terminalFontSize"
    static let range = DesignTokens.terminalFontSizeMin...DesignTokens.terminalFontSizeMax

    private(set) var size: CGFloat
    /// Called after `size` changed; the model applies it to every terminal.
    @ObservationIgnored var onChange: ((CGFloat) -> Void)?
    @ObservationIgnored private let store: (any PreferenceStore)?

    /// - Parameter store: where the size is kept; nil keeps it for this launch only.
    init(store: (any PreferenceStore)?) {
        self.store = store
        let stored = store?.string(forKey: Self.preferenceKey).flatMap(Double.init).map { CGFloat($0.rounded()) }
        size = (stored ?? DesignTokens.terminalFontSize).clamped(to: Self.range)
    }

    var canGrow: Bool { size < Self.range.upperBound }
    var canShrink: Bool { size > Self.range.lowerBound }
    var isActualSize: Bool { size == DesignTokens.terminalFontSize }

    func bigger() { select(size + 1) }
    func smaller() { select(size - 1) }
    func actualSize() { select(DesignTokens.terminalFontSize) }

    func select(_ newSize: CGFloat) {
        let newSize = newSize.rounded().clamped(to: Self.range)
        guard newSize != size else { return }
        size = newSize
        store?.setString(String(Int(newSize)), forKey: Self.preferenceKey)
        onChange?(newSize)
    }

    /// Changes a terminal's font without touching its modes or its output.
    ///
    /// SwiftTerm's `font` setter resizes the grid through
    /// `resize(cols:rows:)`, which also soft-resets the terminal: a running
    /// TUI would lose its application cursor keys, its scroll region and a
    /// hidden cursor. The setter skips the resize at a zero frame; the frame
    /// put back then changes the grid the way a window resize does, and the
    /// program is told the new size.
    static func change(_ view: TerminalView, to size: CGFloat) {
        guard view.font.pointSize != size else { return }
        let frame = view.frame.size
        view.setFrameSize(.zero)
        view.font = DesignTokens.terminalFont(size: size)
        view.setFrameSize(frame)
    }
}
