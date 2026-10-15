import AIDeskCore
import Observation

/// The user's choices for agent events and attention (`UX.md`, "Attention
/// and notifications"; phase 04 questions 1 and 2): all on by default.
///
/// - Hooks per provider: attached to new sessions through launch parameters
///   only (`claude --settings`, `codex -c`). Off, a session's status comes
///   from terminal signals alone and is often unknown. A change applies to
///   sessions started after it.
/// - Notifications, their sound and the Dock counter. A session shown in the
///   key window is never notified.
@MainActor
@Observable
final class AttentionSettings {
    private(set) var claudeHooks: Bool
    private(set) var codexHooks: Bool
    private(set) var notifications: Bool
    private(set) var notificationSound: Bool
    private(set) var dockBadge: Bool
    /// Called after the Dock counter setting changed.
    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private let store: (any PreferenceStore)?

    enum Key: String, CaseIterable {
        case claudeHooks = "hooks.claude"
        case codexHooks = "hooks.codex"
        case notifications
        case notificationSound = "notifications.sound"
        case dockBadge = "dock.badge"
    }

    /// - Parameter store: where the choices are kept; nil keeps the defaults
    ///   for this launch (tests, perf-smoke).
    init(store: (any PreferenceStore)?) {
        self.store = store
        func value(_ key: Key) -> Bool { store?.string(forKey: key.rawValue).map { $0 == "true" } ?? true }
        claudeHooks = value(.claudeHooks)
        codexHooks = value(.codexHooks)
        notifications = value(.notifications)
        notificationSound = value(.notificationSound)
        dockBadge = value(.dockBadge)
    }

    func hooksEnabled(for provider: SessionProvider) -> Bool {
        switch provider {
        case .claude: claudeHooks
        case .codex: codexHooks
        case .shell: false
        }
    }

    func set(_ key: Key, _ value: Bool) {
        switch key {
        case .claudeHooks: claudeHooks = value
        case .codexHooks: codexHooks = value
        case .notifications: notifications = value
        case .notificationSound: notificationSound = value
        case .dockBadge: dockBadge = value
        }
        store?.setString(value ? "true" : "false", forKey: key.rawValue)
        onChange?()
    }

    func value(_ key: Key) -> Bool {
        switch key {
        case .claudeHooks: claudeHooks
        case .codexHooks: codexHooks
        case .notifications: notifications
        case .notificationSound: notificationSound
        case .dockBadge: dockBadge
        }
    }
}
