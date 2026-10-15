import AIDeskCore
import SwiftUI

/// The right panel: the current session's facts, the runtime counters and
/// the launch diagnostics. The file tree takes this place in phase 06
/// (Cmd+B shows and hides it already). An island, like the projects.
struct SidePanel: View {
    let model: AppModel
    private static let format = ActivityTimeFormat()

    var body: some View {
        ScrollView {
            // Not lazy: the UI tests read the runtime counters below the fold.
            VStack(alignment: .leading, spacing: 8) {
                content
            }
            .padding(12)
        }
        .accessibilityIdentifier("diagnostics")
    }

    @ViewBuilder
    private var content: some View {
        if let item = model.currentSession {
            PanelSection("Session") {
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
        PanelSection("Runtime") {
            // The runtime is not observable; its counters are read once a second.
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                VStack(alignment: .leading, spacing: 6) {
                    fact("live runs", "\(model.runtime.liveRuns.count)", id: "runtime.live-runs")
                    fact("runs started", "\(model.runsStarted)", id: "runtime.runs-started")
                    fact(
                        "terminals in the window", "\(model.runtime.renderingTerminalCount)",
                        id: "runtime.renderers")
                    fact("sessions", "\(model.sessions.count)", id: "runtime.sessions")
                    fact("theme", themeDescription, id: "runtime.theme")
                }
            }
        }
        PanelSection("Launch diagnostics") {
            ForEach(model.diagnostics.items) { item in
                fact(item.name, item.value, id: "diagnostics.\(item.name)")
            }
        }
        if !model.profileDiagnostics.isEmpty {
            PanelSection("Launch profile") {
                ForEach(model.profileDiagnostics) { item in
                    fact(item.name, item.value, id: "diagnostics.\(item.name)")
                }
            }
        }
    }

    /// "Dark (System)": what the window draws and the choice behind it.
    private var themeDescription: String {
        let appearance = model.appearance
        return "\(appearance.isDark ? "Dark" : "Light") (\(appearance.mode.title))"
    }

    private func fact(_ name: String, _ value: String, id: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name)
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textMuted)
            Text(value)
                .font(.system(.callout, design: .monospaced))
                .foregroundStyle(DesignTokens.textPrimary)
                .lineLimit(4)
                .textSelection(.enabled)
                .accessibilityIdentifier(id ?? "fact.\(name)")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A section of the side panel: a header in `textMuted` over its facts.
private struct PanelSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(DesignTokens.secondaryFont.weight(.semibold))
                .foregroundStyle(DesignTokens.textMuted)
                .padding(.top, 6)
            content
        }
    }
}
