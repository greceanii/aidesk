import SwiftUI

/// AIDesk → Settings… (⌘,): agent events and attention (phase 04; `UX.md`,
/// "Attention and notifications"). Native controls, as the IDE's settings
/// would be on macOS; the explanations use the design tokens.
struct SettingsView: View {
    let settings: AttentionSettings

    var body: some View {
        Form {
            Section {
                toggle(
                    "Claude Code hooks", .claudeHooks,
                    "Added with --settings to the Claude Code sessions AIDesk starts. ~/.claude/settings.json and "
                        + "your own hooks are not changed.")
                toggle(
                    "Codex hooks", .codexHooks,
                    "Added with -c to the Codex sessions AIDesk starts, trusted for that launch only with the hashes "
                        + "Codex reports. ~/.codex is not changed.")
                Text(
                    "Applies to sessions started from now on. Off, a status comes from terminal signals only and is "
                        + "often unknown."
                )
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textMuted)
            } header: {
                Text("Agent events")
            }
            Section {
                toggle(
                    "Notify when an agent waits or finishes", .notifications,
                    "Never for a session you are looking at. A click opens the session.")
                toggle("Play a sound", .notificationSound, nil)
                    .disabled(!settings.notifications)
                toggle("Show the count on the Dock icon", .dockBadge, nil)
            } header: {
                Text("Attention")
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("settings")
    }

    private func toggle(_ title: String, _ key: AttentionSettings.Key, _ explanation: String?) -> some View {
        Toggle(isOn: Binding(get: { settings.value(key) }, set: { settings.set(key, $0) })) {
            Text(title)
            if let explanation {
                Text(explanation)
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(DesignTokens.textMuted)
            }
        }
        .accessibilityIdentifier("setting.\(key.rawValue)")
    }
}
