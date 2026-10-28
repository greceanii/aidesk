import AIDeskCore
import SwiftUI

/// AIDesk → Settings… (⌘,): agent events and attention (phase 04; `UX.md`,
/// "Attention and notifications"), the terminal font size (phase 15), the
/// editor's save as you type (phase 10) and the terminal history (phase 05).
/// Native controls, as the IDE's settings would be on macOS; the
/// explanations use the design tokens.
struct SettingsView: View {
    let settings: AttentionSettings
    let recordings: RecordingSettings
    let persistence: SessionPersistence
    let terminalFont: TerminalFontSetting
    let editor: EditorSettings
    @State private var storedBytes: Int64?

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
            Section {
                LabeledContent("Font size") {
                    Stepper(
                        value: Binding(get: { terminalFont.size }, set: { terminalFont.select($0) }),
                        in: TerminalFontSetting.range, step: 1
                    ) {
                        Text(verbatim: "\(Int(terminalFont.size)) pt")
                            .monospacedDigit()
                    }
                }
                .accessibilityIdentifier("setting.terminal.fontSize")
            } header: {
                Text("Terminal")
            }
            Section {
                Toggle(
                    "Save files as you type",
                    isOn: Binding(get: { editor.autosave }, set: { editor.setAutosave($0) })
                )
                .accessibilityIdentifier("setting.editor.autosave")
                LabeledContent("After a pause of") {
                    Stepper(
                        value: Binding(get: { editor.delay }, set: { editor.setDelay($0) }),
                        in: EditorSettings.delayRange, step: 0.25
                    ) {
                        Text(verbatim: String(format: "%g s", editor.delay))
                            .monospacedDigit()
                    }
                }
                .disabled(!editor.autosave)
                .accessibilityIdentifier("setting.editor.autosaveDelay")
                Text(
                    "Also when the text loses the focus, a file is switched or closed, the window closes and at Quit; "
                        + "⌘S saves at once. A file another program changed is never written over: you choose. "
                        + "Off, files are saved with ⌘S or Save only."
                )
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            } header: {
                Text("Editor")
            }
            Section {
                Picker(
                    "Keep at most",
                    selection: Binding(get: { recordings.totalLimitBytes }, set: { recordings.setTotalLimit($0) })
                ) {
                    ForEach(TranscriptPolicy.totalLimitChoices, id: \.self) { bytes in
                        Text(Self.size(bytes)).tag(bytes)
                    }
                }
                .accessibilityIdentifier("setting.transcripts.totalLimit")
                Picker(
                    "Delete after",
                    selection: Binding(get: { recordings.maxAgeDays }, set: { recordings.setMaxAge(days: $0) })
                ) {
                    ForEach(TranscriptPolicy.maxAgeChoices, id: \.self) { days in
                        Text(Self.age(days)).tag(days)
                    }
                }
                .accessibilityIdentifier("setting.transcripts.maxAge")
                LabeledContent("Used now", value: storedBytes.map(Self.size) ?? "…")
                    .accessibilityIdentifier("setting.transcripts.used")
                Text(historyExplanation)
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(DesignTokens.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            } header: {
                Text("Terminal history")
            }
        }
        .formStyle(.grouped)
        // Taller than a laptop's screen at its full height (phase 11, the
        // user): the window opens at a height that fits, can be resized, and
        // the form scrolls.
        .frame(width: 520)
        .frame(minHeight: 320, idealHeight: 640)
        .accessibilityIdentifier("settings")
        .task(id: RecordingChoice(bytes: recordings.totalLimitBytes, days: recordings.maxAgeDays)) {
            storedBytes = await persistence.storedBytes()
        }
    }

    private var historyExplanation: String {
        let folder = persistence.paths.map { $0.transcripts.path.abbreviatingHome } ?? "nowhere in this launch"
        let perRun = Self.size(persistence.policy.runLimitBytes)
        let age =
            recordings.maxAgeDays.map { "A finished run's recording is deleted \($0) days after the run ended; " }
            ?? "Recordings are kept until the limit needs their room; "
        return "What the terminals show is recorded on this Mac only, in \(folder), readable by your user only: "
            + "the programs' output and the echo of what you type, never your keystrokes themselves (a password "
            + "typed without echo is not recorded) and never the environment. A run records at most \(perRun). "
            + age + "above the size limit the oldest finished runs lose their recordings first. A running one "
            + "is never touched. A change applies at once and cannot be undone; the history says what was "
            + "removed. The recordings are not in Time Machine backups. Output can contain secrets: delete a "
            + "session to delete its recordings."
    }

    private struct RecordingChoice: Hashable {
        let bytes: Int64
        let days: Int?
    }

    private static func age(_ days: Int?) -> String {
        days.map { "\($0) days" } ?? "Never"
    }

    /// The limits are binary (2 << 30 is "2 GB", not "2.15 GB" as the file
    /// count style would say), and "Used now" is counted the same way.
    private static func size(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .memory)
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
