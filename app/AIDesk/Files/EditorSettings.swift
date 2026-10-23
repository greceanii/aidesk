import Foundation
import Observation

/// Settings → Editor (phase 10, ADR-013): save files as you type, on by
/// default, and the pause in typing after which a file is written.
@MainActor
@Observable
final class EditorSettings {
    static let autosaveKey = "editor.autosave"
    static let delayKey = "editor.autosaveDelay"
    /// The pause in typing, in seconds: 1.5 by default, 1–2 in Settings.
    static let delayRange = 1.0...2.0
    static let defaultDelay = 1.5

    private(set) var autosave: Bool
    private(set) var delay: Double
    @ObservationIgnored private let store: (any PreferenceStore)?

    /// - Parameter store: where the choice is kept; nil keeps it for this launch only.
    init(store: (any PreferenceStore)?) {
        self.store = store
        autosave = store?.string(forKey: Self.autosaveKey).map { $0 != "false" } ?? true
        let stored = store?.string(forKey: Self.delayKey).flatMap(Double.init) ?? Self.defaultDelay
        delay = min(max(stored, Self.delayRange.lowerBound), Self.delayRange.upperBound)
    }

    /// The pause before an autosave; nil when the user switched it off.
    var autosaveDelay: Duration? { autosave ? .milliseconds(Int(delay * 1000)) : nil }

    func setAutosave(_ on: Bool) {
        guard on != autosave else { return }
        autosave = on
        store?.setString(on ? "true" : "false", forKey: Self.autosaveKey)
    }

    func setDelay(_ seconds: Double) {
        let seconds = (min(max(seconds, Self.delayRange.lowerBound), Self.delayRange.upperBound) * 4).rounded() / 4
        guard seconds != delay else { return }
        delay = seconds
        store?.setString(String(seconds), forKey: Self.delayKey)
    }
}
