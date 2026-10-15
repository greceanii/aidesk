import AppKit
import Observation

/// The theme choice of `DESIGN-SYSTEM.md` ("Themes"): System follows macOS,
/// Light and Dark ignore it.
enum AppearanceMode: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: Self { self }

    var title: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    /// The app's appearance; nil follows macOS.
    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

/// The theme of the whole app (14.4).
///
/// The choice is applied through `NSApp.appearance`: every token is a dynamic
/// colour, so windows, popups and menus change at once. Terminals keep plain
/// colours in their engine, so `onThemeChange` installs the other palette in
/// them; nothing is restarted or recreated.
@MainActor
@Observable
final class AppearanceSetting {
    private(set) var mode: AppearanceMode
    /// What the app draws now: in System mode it follows macOS.
    private(set) var isDark: Bool
    /// Called after `isDark` changed, whatever changed it: the menu or macOS.
    @ObservationIgnored var onThemeChange: ((Bool) -> Void)?
    @ObservationIgnored private let store: (any PreferenceStore)?
    @ObservationIgnored private var observation: NSKeyValueObservation?

    static let preferenceKey = "appearance"

    /// - Parameters:
    ///   - store: where the choice is kept; nil keeps it for this launch only.
    ///   - forced: a launch argument's theme (tests, snapshots); it wins over
    ///     the stored choice, and a choice made in the menu is not stored.
    init(store: (any PreferenceStore)?, forced: AppearanceMode? = nil) {
        self.store = forced == nil ? store : nil
        mode = forced ?? store?.string(forKey: Self.preferenceKey).flatMap(AppearanceMode.init) ?? .system
        isDark = NSApp?.effectiveAppearance.isDark ?? false
    }

    /// Applies the choice and follows the effective appearance from now on.
    func start() {
        apply()
        observation = NSApp.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            // AppKit reports the change on the main thread.
            MainActor.assumeIsolated { self?.effectiveAppearanceChanged() }
        }
    }

    func select(_ mode: AppearanceMode) {
        guard mode != self.mode else { return }
        self.mode = mode
        store?.setString(mode.rawValue, forKey: Self.preferenceKey)
        apply()
    }

    private func apply() {
        NSApp.appearance = mode.nsAppearance
        effectiveAppearanceChanged()
    }

    private func effectiveAppearanceChanged() {
        let dark = NSApp.effectiveAppearance.isDark
        guard dark != isDark else { return }
        isDark = dark
        onThemeChange?(dark)
    }
}

/// Where per-user preferences are kept: the user defaults, or a file in the
/// test data directory (`--data-root`), so a test never changes the user's
/// choices.
@MainActor
protocol PreferenceStore: AnyObject {
    func string(forKey key: String) -> String?
    func setString(_ value: String, forKey key: String)
}

final class DefaultsPreferenceStore: PreferenceStore {
    private let defaults: UserDefaults

    init(_ defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func string(forKey key: String) -> String? {
        defaults.string(forKey: key)
    }

    func setString(_ value: String, forKey key: String) {
        defaults.set(value, forKey: key)
    }
}

/// A property list of strings, written whole on every change.
final class FilePreferenceStore: PreferenceStore {
    private let url: URL
    private var values: [String: String]

    init(url: URL) {
        self.url = url
        let data = try? Data(contentsOf: url)
        values = data.flatMap { try? PropertyListDecoder().decode([String: String].self, from: $0) } ?? [:]
    }

    func string(forKey key: String) -> String? {
        values[key]
    }

    func setString(_ value: String, forKey key: String) {
        values[key] = value
        if let data = try? PropertyListEncoder().encode(values) {
            try? data.write(to: url, options: .atomic)
        }
    }
}
