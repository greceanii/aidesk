import AIDeskCore
import SwiftUI

/// A session whose run is not live in this launch (phase 05, 05.7): its
/// saved output, read-only, under a banner that says so and offers what
/// continues it. Nothing starts until the user chooses Resume or New Run.
struct HistoryPane: View {
    let model: AppModel
    let item: SessionItem
    let role: TerminalPaneRole
    @State private var history: HistoryTerminal?

    var body: some View {
        VStack(spacing: 0) {
            RunBanner(model: model, item: item, mode: .history, history: history)
            if let history, item.recording.hasOutput {
                TerminalHostView(
                    surface: history.surface, role: role, caption: "History: \(item.title)", focusesOnAttach: false
                )
                .overlay {
                    if history.isLoading {
                        ProgressView().controlSize(.small)
                    }
                }
                .accessibilityIdentifier(role == .primary ? "history-terminal" : "history-terminal.secondary")
            } else {
                Text(emptyText)
                    .foregroundStyle(DesignTokens.textMuted)
                    .multilineTextAlignment(.center)
                    .padding()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityIdentifier("history-empty")
            }
        }
        // Again once the recording has output: after a crash its size is
        // known only when the reconciliation of its files is done.
        .task(id: HistoryKey(run: item.run, hasOutput: item.recording.hasOutput)) {
            let history = model.history(for: item)
            self.history = history
            if history.page == nil, item.recording.hasOutput { await model.loadHistory(history, of: item) }
        }
    }

    private struct HistoryKey: Hashable {
        let run: RunIdentity
        let hasOutput: Bool
    }

    private var emptyText: String {
        switch item.recording.state {
        case .removedByLimit: "The recording of this run was removed to keep the total limit."
        case .none where item.lifecycle.state == .notStarted: "This session has not run yet."
        default: "No output was recorded for this run."
        }
    }
}

/// What a pane says above output that is not a live run (phase 05): the
/// recording of a run of an earlier launch (`history`), or a run of this
/// launch that ended (`ended`). It names the run, how it ended and what the
/// recording lacks, and offers Resume (the agent's own resume, a new run) and
/// New Run. A live run never has this banner.
struct RunBanner: View {
    enum Mode {
        case history
        case ended
    }

    let model: AppModel
    let item: SessionItem
    let mode: Mode
    var history: HistoryTerminal?
    private static let format = ActivityTimeFormat()

    var body: some View {
        FeedbackBanner(kind: problems.isEmpty ? .info : .warning) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: mode == .history ? "clock.arrow.circlepath" : "stop.circle")
                    .foregroundStyle(problems.isEmpty ? DesignTokens.textLink : DesignTokens.textWarning)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(DesignTokens.secondaryFont.weight(.semibold))
                        .foregroundStyle(DesignTokens.textPrimary)
                        .accessibilityIdentifier("run-banner-title")
                    Text(detail)
                        .font(DesignTokens.secondaryFont)
                        .foregroundStyle(DesignTokens.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(problems, id: \.self) { problem in
                        Text(problem)
                            .font(DesignTokens.secondaryFont)
                            .foregroundStyle(DesignTokens.textWarning)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .textSelection(.enabled)
                Spacer(minLength: 8)
                actions
            }
        }
        .padding(8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("run-banner")
    }

    @ViewBuilder
    private var actions: some View {
        HStack(spacing: 6) {
            if let history, let page = history.page, page.hasEarlierOutput || page.hasLaterOutput {
                Button("Earlier Output") {
                    Task { await model.loadHistory(history, of: item, page: .earlier) }
                }
                .disabled(history.isLoading || !page.hasEarlierOutput)
                .help("Shows the output before this page of the recording")
                .accessibilityIdentifier("history-earlier")
                Button("Later Output") {
                    Task { await model.loadHistory(history, of: item, page: .later) }
                }
                .disabled(history.isLoading || !page.hasLaterOutput)
                .help("Shows the output after this page of the recording")
                .accessibilityIdentifier("history-later")
            }
            if model.canResume(item) {
                Button("Resume \(item.provider.displayName)") { model.startNewRun(item, resuming: true) }
                    .buttonStyle(.borderedProminent)
                    .help(resumeHelp)
                    .accessibilityIdentifier("resume-session")
            }
            Button("New Run") { model.startNewRun(item, resuming: false) }
                .help(newRunHelp)
                .accessibilityIdentifier("new-run")
        }
        .controlSize(.small)
        .disabled(item.isLive)
    }

    private var title: String {
        switch mode {
        case .history: "History · read-only output of an earlier run"
        case .ended: "Run ended · read-only output"
        }
    }

    /// "Started 15 Oct 2026 at 10:02:11 · ended at … · exited with code 0 · 1.2 MB recorded".
    private var detail: String {
        var parts: [String] = []
        if let started = item.startedAt { parts.append("Started \(Self.format.full(started))") }
        if let ended = item.endedAt { parts.append("ended \(Self.format.full(ended))") }
        parts.append(item.stateDescription)
        if item.recording.recordedBytes > 0 {
            parts.append("\(Self.size(item.recording.recordedBytes)) recorded")
        }
        if let page = history?.page, page.hasEarlierOutput || page.hasLaterOutput {
            parts.append(
                "showing \(Self.size(page.startOffset))–\(Self.size(page.endOffset)) "
                    + "of \(Self.size(page.totalOutputBytes))")
        }
        return parts.joined(separator: " · ")
    }

    /// What the recording lacks or why it stopped: a loss is never hidden.
    private var problems: [String] {
        let recording = item.recording
        var lines: [String] = []
        switch recording.state {
        case .interrupted:
            lines.append("The app ended while this run was live: the recording stops where the app stopped.")
        case .stoppedAtLimit:
            lines.append(
                "Recording stopped at the per-run limit; \(Self.size(recording.lostBytes)) of output were not recorded."
            )
        case .failed:
            lines.append(
                "Recording failed (\(recording.problem ?? "unknown reason")); "
                    + "\(Self.size(recording.lostBytes)) of output were not recorded.")
        case .removedByLimit:
            let when = recording.changedAt.map { " on \(Self.format.full($0))" } ?? ""
            lines.append("The recording was removed\(when) to keep the total recording limit.")
        case .none, .recording, .complete:
            break
        }
        lines += history?.page?.problems.map { "The \($0.description)." } ?? []
        return lines
    }

    private var resumeHelp: String {
        let command = item.provider == .claude ? "claude --resume" : "codex resume"
        return "Continues the agent's conversation with \(command) in a new run, in \(item.workingDirectory)"
    }

    private var newRunHelp: String {
        if item.provider != .shell, item.providerSessionRef == nil {
            return "No conversation reference was saved: starts a new conversation in \(item.workingDirectory)"
        }
        return "Starts \(item.provider.displayName) again in \(item.workingDirectory), as a new run of this session"
    }

    static func size(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
