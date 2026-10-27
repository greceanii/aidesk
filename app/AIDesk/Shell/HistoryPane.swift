import AIDeskCore
import SwiftUI

/// A session whose run is not live in this launch (phase 05, 05.7): its
/// saved output, read-only, under a banner that says so and offers what
/// continues it. Nothing starts until the user chooses Resume or New Run.
///
/// Since phase 08 it also shows a run opened from the timeline (`focus`):
/// that run's recording, which may be an earlier run of the session, at the
/// page that ends with the selected moment. A live terminal of the session
/// keeps running behind it, untouched, until the user closes the history.
struct HistoryPane: View {
    let model: AppModel
    let item: SessionItem
    let role: TerminalPaneRole
    var focus: HistoryFocus?
    @State private var history: HistoryTerminal?

    private var run: RunIdentity { focus?.run.identity ?? item.run }
    private var recording: RunRecording { focus?.run.recording ?? item.recording }
    private var lifecycle: RunLifecycle { focus?.run.lifecycle ?? item.lifecycle }

    var body: some View {
        VStack(spacing: 0) {
            RunBanner(model: model, item: item, mode: .history, history: history, focus: focus)
            if let history, recording.hasOutput {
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
        // known only when the reconciliation of its files is done. Again for
        // another moment chosen in the timeline.
        .task(id: HistoryKey(run: run, hasOutput: recording.hasOutput, moment: focus?.moment)) {
            let history = model.history(for: item, run: run)
            self.history = history
            guard recording.hasOutput else { return }
            if let moment = focus?.moment {
                guard history.page == nil || history.moment != moment else { return }
                // One page loads at a time: the newest choice waits for it.
                while history.isLoading {
                    try? await Task.sleep(for: .milliseconds(50))
                    if Task.isCancelled { return }
                }
                await model.loadHistory(history, of: item, page: .moment(moment))
            } else if history.page == nil {
                await model.loadHistory(history, of: item)
            }
        }
    }

    private struct HistoryKey: Hashable {
        let run: RunIdentity
        let hasOutput: Bool
        let moment: Date?
    }

    private var emptyText: String {
        switch recording.state {
        case .removedByLimit where recording.removalReason == .age:
            "The recording of this run was \(recording.problem ?? "removed after the retention period")."
        case .removedByLimit: "The recording of this run was removed to keep the total limit."
        case .none where lifecycle.state == .notStarted: "This session has not run yet."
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
    /// A run opened from the timeline (phase 08), maybe an earlier one.
    var focus: HistoryFocus?
    /// The session's folder is gone, as last checked off the main thread
    /// (`checkFolderIsGone`): when the banner appears and for each run.
    @State private var folderIsGone = false
    private static let format = ActivityTimeFormat()

    /// The banner speaks of the session's own run, not an earlier one.
    private var isOwnRun: Bool { focus.map { $0.run.id == item.run.run } ?? true }
    private var recording: RunRecording { focus?.run.recording ?? item.recording }

    var body: some View {
        let problems = problems
        FeedbackBanner(kind: problems.isEmpty ? .info : .warning) {
            HStack(alignment: .top, spacing: DesignTokens.space8) {
                Image(systemName: mode == .history ? "clock.arrow.circlepath" : "stop.circle")
                    .accessibilityHidden(true)
                    .foregroundStyle(problems.isEmpty ? DesignTokens.textLink : DesignTokens.textWarning)
                VStack(alignment: .leading, spacing: DesignTokens.space2) {
                    Text(title)
                        .font(DesignTokens.secondaryStrongFont)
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
                    // The actions under the facts (phase 15, `Banner`), the main one first.
                    actions
                        .padding(.top, DesignTokens.space4)
                }
                .textSelection(.enabled)
                Spacer(minLength: 0)
            }
        }
        .padding(DesignTokens.space8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("run-banner")
        .task(id: item.run) { folderIsGone = await item.checkFolderIsGone() }
    }

    @ViewBuilder
    private var actions: some View {
        HStack(spacing: DesignTokens.space6) {
            if isOwnRun {
                if model.canResume(item), !folderIsGone {
                    Button("Resume \(item.provider.displayName)") { model.startNewRun(item, resuming: true) }
                        .buttonStyle(.borderedProminent)
                        .help(resumeHelp)
                        .accessibilityIdentifier("resume-session")
                }
                Button("New Run") { model.startNewRun(item, resuming: false) }
                    .help(newRunHelp)
                    .disabled(item.isLive || folderIsGone)
                    .accessibilityIdentifier("new-run")
            }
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
            if focus != nil {
                // Back to what the pane showed: the live or ended terminal, or
                // the newest run's history.
                Button(model.surface(for: item) != nil ? "Back to Terminal" : "Close History") {
                    model.closeHistory(of: item)
                }
                .help("Closes this history; the session's own run is shown again")
                .accessibilityIdentifier("close-history")
            }
        }
        .controlSize(.small)
    }

    private var title: String {
        if mode == .ended, isOwnRun, item.resumed != nil, item.problem != nil || item.isFailedResume {
            return "Resume failed · read-only output"
        }
        switch mode {
        case .history where !isOwnRun: return "History · read-only output of an earlier run of this session"
        case .history where focus != nil: return "History · read-only output of this run"
        case .history: return "History · read-only output of an earlier run"
        case .ended: return "Run ended · read-only output"
        }
    }

    /// "Started 15 Oct 2026 at 10:02:11 · ended at … · exited with code 0 · 1.2 MB recorded".
    private var detail: String {
        var parts: [String] = []
        if let focus, !isOwnRun {
            let run = focus.run
            if run.leader != nil { parts.append("Started \(Self.format.full(run.startedAt))") }
            if let ended = run.endedAt { parts.append("ended \(Self.format.full(ended))") }
            // Its recording says whether the app ended while it ran; an
            // unknown end without that (the runtime lost the process) is not
            // said to be a restart.
            parts.append(SessionItem.describe(run.lifecycle, lostAtRestart: run.recording.state == .interrupted))
        } else {
            if let started = item.startedAt { parts.append("Started \(Self.format.full(started))") }
            if let ended = item.endedAt { parts.append("ended \(Self.format.full(ended))") }
            parts.append(item.stateDescription)
        }
        if recording.recordedBytes > 0 {
            parts.append("\(Self.size(recording.recordedBytes)) recorded")
        }
        if let moment = history?.moment {
            parts.append("showing the output up to \(Self.format.full(moment)), the selected event")
        }
        if let page = history?.page, page.hasEarlierOutput || page.hasLaterOutput {
            parts.append(
                "showing \(Self.size(page.startOffset))–\(Self.size(page.endOffset)) "
                    + "of \(Self.size(page.totalOutputBytes))")
        }
        return parts.joined(separator: " · ")
    }

    /// What the recording lacks or why it stopped: a loss is never hidden.
    /// Since phase 08 also why a resume failed or cannot be offered.
    private var problems: [String] {
        let recording = self.recording
        var lines: [String] = []
        if isOwnRun { lines += resumeProblems }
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
            if recording.removalReason == .age {
                // "removed after the retention period of 90 days": the days
                // that applied then, whatever the setting is now.
                let what = recording.problem ?? "removed after the retention period"
                lines.append("The recording was \(what)\(when) (Settings → Terminal history).")
            } else {
                lines.append("The recording was removed\(when) to keep the total recording limit.")
            }
        case .none, .recording, .complete:
            break
        }
        lines += history?.page?.problems.map { "The \($0.description)." } ?? []
        return lines
    }

    private var resumeProblems: [String] {
        item.resumeProblems(afterEndedRun: mode == .ended, folderIsGone: folderIsGone)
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
        // "0 KB", not "Zero KB", in a range of offsets.
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowsNonnumericFormatting = false
        return formatter.string(fromByteCount: bytes)
    }
}
