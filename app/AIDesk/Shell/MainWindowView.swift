import AIDeskCore
import AppKit
import SwiftUI

/// The main window of the terminal runtime build: a plain list of sessions,
/// the selected session's terminal and the launch diagnostics. Projects, tabs
/// and the file tree come in phase 03.
struct MainWindowView: View {
    @Bindable var model: AppModel

    var body: some View {
        HSplitView {
            SessionListView(model: model)
                .frame(minWidth: 220, idealWidth: 260, maxWidth: 360)
            TerminalPaneView(model: model)
                .frame(minWidth: 420, minHeight: 300)
            LaunchDiagnosticsView(diagnostics: model.diagnostics, profile: model.profileDiagnostics)
                .frame(minWidth: 220, idealWidth: 280, maxWidth: 420)
        }
    }
}

/// New sessions and the list of sessions of this launch.
struct SessionListView: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Working directory")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack {
                    Text(model.workingDirectory)
                        .font(.system(.callout, design: .monospaced))
                        .lineLimit(1)
                        .truncationMode(.head)
                        .help(model.workingDirectory)
                        .accessibilityIdentifier("working-directory")
                    Spacer()
                    Button("Choose…", action: chooseDirectory)
                }
            }
            HStack {
                Button("Shell") { model.newSession(.shell) }
                    .accessibilityIdentifier("new-shell")
                Button("Claude") { model.newSession(.claude) }
                    .accessibilityIdentifier("new-claude")
                Button("Codex") { model.newSession(.codex) }
                    .accessibilityIdentifier("new-codex")
            }
            List(model.sessions, selection: $model.selectedSessionID) { item in
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.session.title)
                        .lineLimit(1)
                    Text(item.stateDescription)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                .tag(item.id)
                .accessibilityIdentifier("session.\(item.session.provider.rawValue)")
            }
            .accessibilityIdentifier("sessions")
        }
        .padding(8)
    }

    private func chooseDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(filePath: model.workingDirectory, directoryHint: .isDirectory)
        if panel.runModal() == .OK, let url = panel.url {
            model.workingDirectory = url.path
        }
    }
}

/// The selected session's terminal and the facts about its process.
struct TerminalPaneView: View {
    let model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            if let item = model.selectedSession {
                if let surface = model.surface(for: item) {
                    TerminalHostView(surface: surface)
                } else {
                    Text(item.stateDescription)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .accessibilityIdentifier("launch-problem")
                }
                Divider()
                RunStatusBar(model: model, item: item)
            } else {
                TerminalHostView(surface: model.welcomeSurface)
            }
        }
    }
}

struct RunStatusBar: View {
    let model: AppModel
    let item: SessionItem

    var body: some View {
        HStack {
            Text(item.stateDescription)
                .font(.callout)
                .lineLimit(1)
                .accessibilityIdentifier("run-state")
            Text(item.workingDirectory)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.head)
            Spacer()
            if item.isLive {
                Button("Stop") { model.stop(item) }
                    .help("Ask the program to exit (Ctrl+C for agents, hang-up for a shell), then force it after 4 s")
                    .accessibilityIdentifier("stop")
                Button("Force Stop") { model.forceStop(item) }
                    .help("End the process and everything it started")
            } else {
                Button("Close") { model.close(item) }
                    .accessibilityIdentifier("close")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }
}

/// Facts about how the app was started and what the launch profile found,
/// without secrets.
struct LaunchDiagnosticsView: View {
    let diagnostics: LaunchDiagnostics
    var profile: [LaunchDiagnostics.Item] = []

    var body: some View {
        List {
            Section("Launch diagnostics") {
                ForEach(diagnostics.items) { item in
                    row(item)
                }
            }
            if !profile.isEmpty {
                Section("Launch profile") {
                    ForEach(profile) { item in
                        row(item)
                    }
                }
            }
        }
        .accessibilityIdentifier("diagnostics")
    }

    private func row(_ item: LaunchDiagnostics.Item) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(item.name)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(item.value)
                .font(.system(.body, design: .monospaced))
                .textSelection(.enabled)
                .accessibilityIdentifier("diagnostics.\(item.name)")
        }
    }
}
