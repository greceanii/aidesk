import AIDeskCore
import SwiftUI

/// The right panel: the current session's facts, the runtime counters and
/// the launch diagnostics. The file tree takes this place in phase 06
/// (Cmd+B shows and hides it already).
struct SidePanel: View {
    let model: AppModel
    private static let format = ActivityTimeFormat()

    var body: some View {
        List {
            if let item = model.currentSession {
                Section("Session") {
                    fact("title", item.title)
                    fact("agent", item.provider.displayName)
                    fact("project", model.projects.project(item.projectID)?.name ?? "—")
                    fact("folder", item.workingDirectory.abbreviatingHome)
                    fact("process", item.stateDescription)
                    fact("created", Self.format.full(item.session.createdAt))
                    if let started = item.startedAt { fact("started", Self.format.full(started)) }
                    if let ended = item.endedAt { fact("ended", Self.format.full(ended)) }
                    fact("agent status", "unknown until phase 04")
                }
            }
            Section("Runtime") {
                // The runtime is not observable; its counters are read once a second.
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    VStack(alignment: .leading, spacing: 6) {
                        fact("live runs", "\(model.runtime.liveRuns.count)", id: "runtime.live-runs")
                        fact("runs started", "\(model.runsStarted)", id: "runtime.runs-started")
                        fact(
                            "terminals in the window", "\(model.runtime.renderingTerminalCount)",
                            id: "runtime.renderers")
                        fact("sessions", "\(model.sessions.count)", id: "runtime.sessions")
                    }
                }
            }
            Section("Launch diagnostics") {
                ForEach(model.diagnostics.items) { item in
                    fact(item.name, item.value, id: "diagnostics.\(item.name)")
                }
            }
            if !model.profileDiagnostics.isEmpty {
                Section("Launch profile") {
                    ForEach(model.profileDiagnostics) { item in
                        fact(item.name, item.value, id: "diagnostics.\(item.name)")
                    }
                }
            }
        }
        .accessibilityIdentifier("diagnostics")
    }

    private func fact(_ name: String, _ value: String, id: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(.callout, design: .monospaced))
                .lineLimit(4)
                .textSelection(.enabled)
                .accessibilityIdentifier(id ?? "fact.\(name)")
        }
    }
}
