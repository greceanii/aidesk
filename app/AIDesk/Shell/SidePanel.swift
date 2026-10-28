import AIDeskCore
import SwiftUI

/// The right panel, an island like the projects (Cmd+B shows and hides it):
/// the shown workspace's files (phase 06) or the session's details.
struct SidePanel: View {
    let model: AppModel

    var body: some View {
        @Bindable var shell = model.shell
        VStack(spacing: 0) {
            // Monochrome symbols (phase 11, P5.C); each segment says its name to VoiceOver.
            Picker("Side panel", selection: $shell.sidePanelTab) {
                ForEach(SidePanelTab.shown, id: \.self) { tab in
                    Image(systemName: tab.symbol)
                        .accessibilityLabel(tab.title)
                        .help(tab.title)
                        .tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)
            .help("Files · Changes · Session · Timeline — now \(model.shell.sidePanelTab.title)")
            .padding(.horizontal, 8)
            .padding(.top, 8)
            .accessibilityIdentifier("side-panel-tab")
            switch model.shell.sidePanelTab {
            case .files: FilesPanel(model: model)
            case .changes: ChangesPanel(model: model)
            case .session: SessionDetailsPanel(model: model)
            case .timeline: TimelinePanel(model: model)
            }
        }
    }
}

extension SidePanelTab {
    /// The segments, in their order.
    static let shown: [SidePanelTab] = [.files, .changes, .session, .timeline]

    var title: String {
        switch self {
        case .files: "Files"
        case .changes: "Changes"
        case .session: "Session"
        case .timeline: "Timeline"
        }
    }

    /// The segment's monochrome symbol (phase 11, P5.C).
    var symbol: String {
        switch self {
        case .files: "folder"
        case .changes: "plus.forwardslash.minus"
        case .session: "text.bubble"
        case .timeline: "clock"
        }
    }
}

/// The current session's facts, the runtime counters and the launch
/// diagnostics.
struct SessionDetailsPanel: View {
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
                if let resumed = item.resumed { fact("resumed", resumed.value, id: "session.resumed") }
                fact("recording", recordingText(item), id: "session.recording")
            }
            if item.provider != .shell {
                PanelSection("Agent") {
                    fact("status", agentStatusText(item), id: "agent.status")
                    fact("hooks", hooksText(item.hooks), id: "agent.hooks")
                    if let event = item.lastAgentEvent {
                        fact("last event", eventText(event), id: "agent.last-event")
                    }
                    if let reference = item.providerSessionRef {
                        fact("provider session", reference.value, id: "agent.provider-session")
                    }
                }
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
                    fact("agent events", hubDescription, id: "runtime.agent-events")
                    fact("attention", "\(model.attention.items.count)", id: "runtime.attention")
                    fact("notifications", model.notifier.stateDescription, id: "runtime.notifications")
                    fact("open files", openFilesDescription, id: "runtime.open-files")
                    fact("watched folders", watchDescription, id: "runtime.watched")
                    fact("git", gitDescription, id: "runtime.git")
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

    /// "waiting for permission · hook · 14:02:11", or why it is unknown.
    private func agentStatusText(_ item: SessionItem) -> String {
        let status = item.agentStatus
        var parts = [item.agentDescription ?? (status.detail == .ended ? "unknown (the agent ended)" : "unknown")]
        if let source = item.agentSourceDescription { parts.append(source) }
        if let since = status.since { parts.append(Self.format.full(since)) }
        return parts.joined(separator: " · ")
    }

    /// "recording · 1.2 MB", "complete · 3 MB", "failed: …" (phase 05).
    private func recordingText(_ item: SessionItem) -> String {
        let recording = item.recording
        let size = ByteCountFormatter.string(fromByteCount: recording.recordedBytes, countStyle: .file)
        switch recording.state {
        case .none: return model.persistence.paths == nil ? "off in this launch" : "none"
        case .recording: return "recording · \(size)"
        case .complete: return "complete · \(size)"
        case .interrupted: return "interrupted by the app's end · \(size)"
        case .stoppedAtLimit, .failed: return "\(recording.problem ?? "stopped") · \(size)"
        case .removedByLimit where recording.removalReason == .age:
            return recording.problem ?? "removed after the retention period"
        case .removedByLimit: return "removed to keep the total limit"
        }
    }

    private func hooksText(_ hooks: HookAttachment) -> String {
        switch hooks {
        case .none: "none"
        case .off: "off in Settings: terminal signals only"
        case .attached: "attached for this run"
        case .unavailable(let reason): "unavailable: \(reason)"
        }
    }

    private func eventText(_ event: SessionEvent) -> String {
        let name = event.metadata["event"] ?? event.metadata["signal"] ?? event.kind.rawValue
        return "\(name) · \(SessionItem.sourceDescription(event.source)) · \(Self.format.full(event.occurredAt))"
    }

    /// "listening · 12 accepted · 0 refused", or why sessions have no hooks.
    private var hubDescription: String {
        let hub = model.hub
        guard hub.endpoint != nil else { return hub.problem ?? "off" }
        var text = "listening · \(hub.accepted) accepted · \(hub.refused) refused"
        if let refusal = hub.lastRefusal { text += " (last: \(refusal))" }
        return text
    }

    /// "3 · 1 unsaved": open documents in every workspace.
    private var openFilesDescription: String {
        let count = model.documents.documents.count
        let dirty = model.documents.dirtyDocuments.count
        return dirty > 0 ? "\(count) · \(dirty) unsaved" : "\(count)"
    }

    /// "1 · 12 reports": folders the watcher follows and its reports.
    private var watchDescription: String {
        let folders = model.fileWatcher?.watchedPaths.count ?? 0
        return "\(folders) · \(model.fileChangeReports) reports"
    }

    /// "/opt/homebrew/bin/git · 14 commands · 3 status": Git since launch (phase 07).
    private var gitDescription: String {
        guard let executable = model.gitExecutable else { return "not found" }
        let commands = model.gitCommands
        return "\(executable.abbreviatingHome) · \(commands.total) commands · "
            + "\(commands.bySubcommand["status", default: 0]) status"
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
                .font(DesignTokens.factFont)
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
