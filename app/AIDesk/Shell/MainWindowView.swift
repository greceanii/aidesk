import AIDeskCore
import SwiftUI

/// The main window of the foundation build: the terminal host and the launch
/// diagnostics. Projects, tabs and the file tree come in phase 03.
struct MainWindowView: View {
    let model: AppModel

    var body: some View {
        HSplitView {
            TerminalHostView(surface: model.welcomeSurface)
                .frame(minWidth: 420, minHeight: 300)
            LaunchDiagnosticsView(diagnostics: model.diagnostics)
                .frame(minWidth: 260, idealWidth: 320, maxWidth: 480)
        }
    }
}

/// Facts about how the app was started, without secrets.
struct LaunchDiagnosticsView: View {
    let diagnostics: LaunchDiagnostics

    var body: some View {
        List {
            Section("Launch diagnostics") {
                ForEach(diagnostics.items) { item in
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
        }
        .accessibilityIdentifier("diagnostics")
    }
}
