import AIDeskCore
import SwiftUI

/// The side panel's Timeline tab (phase 08): what happened in the shown
/// session and when, from the app's own log, with the source and the
/// reliability of every row.
///
/// Days are headed by their full date and time zone; a row shows its time
/// with seconds (and its zone when the day changed zone, a DST day) and the
/// tooltip the exact form with UTC. A click on a row of an ended run opens
/// that run's recording at that moment in the pane; a row of the live run is
/// only selected. Nothing here is written into a terminal.
struct TimelinePanel: View {
    let model: AppModel
    private static let format = ActivityTimeFormat()

    var body: some View {
        Group {
            if let item = model.currentSession {
                if let timeline = model.timeline, timeline.session == item.id {
                    TimelineContent(model: model, item: item, timeline: timeline)
                } else {
                    ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                Text("No session is shown. Its timeline appears here.")
                    .foregroundStyle(DesignTokens.textMuted)
                    .multilineTextAlignment(.center)
                    .padding()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        // Read when shown, dropped when not: no timeline costs anything while
        // the tab, the panel or the session is not on screen.
        .onAppear { model.showTimeline(of: model.currentSession) }
        .onChange(of: model.currentSession?.id) { model.showTimeline(of: model.currentSession) }
        .onDisappear { model.hideTimeline() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("timeline")
    }
}

private struct TimelineContent: View {
    let model: AppModel
    let item: SessionItem
    @Bindable var timeline: SessionTimelineModel
    @State private var composing = false
    @State private var draft = ""
    @State private var editing: SessionNote?
    private static let format = ActivityTimeFormat()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TimelineSummary(item: item, timeline: timeline.timeline)
                .padding(.horizontal, 12)
                .padding(.top, 8)
            HStack(spacing: 6) {
                TextField("Search the timeline", text: $timeline.query)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
                    .accessibilityIdentifier("timeline-search")
                Button {
                    draft = ""
                    editing = nil
                    composing = true
                } label: {
                    Image(systemName: "square.and.pencil")
                }
                .buttonStyle(.borderless)
                .help("Add a note about the selected row's task, or the session")
                .accessibilityLabel("Add Note")
                .accessibilityIdentifier("timeline-add-note")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            if composing {
                NoteComposer(
                    draft: $draft, title: editing == nil ? "New note" : "Edit note",
                    onSave: saveNote, onCancel: { composing = false }
                )
                .padding(.horizontal, 12)
                .padding(.bottom, 6)
            }
            Divider()
            list
            if let entry = timeline.selectedEntry {
                Divider()
                TimelineDetails(
                    model: model, item: item, entry: entry, timeline: timeline.timeline,
                    onEditNote: { note in
                        draft = note.text
                        editing = note
                        composing = true
                    })
            }
        }
    }

    @ViewBuilder
    private var list: some View {
        if let problem = timeline.problem {
            Text(problem)
                .foregroundStyle(DesignTokens.textError)
                .padding(12)
        }
        if timeline.isLoading && timeline.days.isEmpty {
            ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if timeline.days.isEmpty {
            Text(timeline.query.isEmpty ? "Nothing logged yet." : "No row matches “\(timeline.query)”.")
                .foregroundStyle(DesignTokens.textMuted)
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .accessibilityIdentifier("timeline-empty")
        } else {
            ScrollViewReader { proxy in
                List(selection: selection) {
                    if timeline.earlierCount > 0 {
                        Button("Earlier rows (\(timeline.earlierCount) more)") { timeline.showEarlierRows() }
                            .buttonStyle(.link)
                            .help("Lists \(SessionTimelineModel.rowPage) more of the older rows")
                            .accessibilityIdentifier("timeline-earlier")
                    }
                    ForEach(timeline.days) { day in
                        Section {
                            ForEach(day.entries) { entry in
                                TimelineRow(entry: entry, dayZone: Self.format.zone(day.day))
                                    .tag(entry.id)
                            }
                        } header: {
                            TimelineDayHeader(day: day.day)
                        }
                    }
                }
                .listStyle(.sidebar)
                .scrollContentBackground(.hidden)
                .accessibilityIdentifier("timeline-list")
                // The newest row in view once the log is read, as a terminal
                // shows its end; then the selected row when it changes.
                .task(id: timeline.isLoading) {
                    guard !timeline.isLoading, let last = timeline.days.last?.entries.last else { return }
                    try? await Task.sleep(for: .milliseconds(50))
                    proxy.scrollTo(timeline.selection ?? last.id, anchor: .bottom)
                }
            }
            if timeline.isTruncated {
                Text("Only the newest \(SessionTimelineModel.eventLimit) events of this session are shown.")
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(DesignTokens.textWarning)
                    .padding(8)
            }
        }
    }

    /// Choosing a row selects it, and opens an ended run's history at it.
    private var selection: Binding<TimelineEntry.ID?> {
        Binding(
            get: { timeline.selection },
            set: { id in model.select(id.flatMap(timeline.timeline.entry), in: item) })
    }

    private func saveNote() {
        if let editing {
            model.editNote(editing, text: draft)
        } else {
            model.addNote(draft, about: timeline.selectedEntry, in: item)
        }
        composing = false
        editing = nil
        draft = ""
    }
}

/// Last output, last input and the last task event: three facts, never one
/// vague "activity" (`UX.md`, "Time and context").
private struct TimelineSummary: View {
    let item: SessionItem
    let timeline: SessionTimeline
    private static let format = ActivityTimeFormat()

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: "\(item.provider.displayName) · \(item.title)")
                .font(DesignTokens.secondaryFont.weight(.semibold))
                .foregroundStyle(DesignTokens.textPrimary)
                .lineLimit(1)
            fact("Last output", item.liveLastOutputAt ?? latest(timeline.lastOutput, item.session.lastOutputAt))
            fact("Last input", latest(timeline.lastInput, item.session.lastInteractionAt))
            fact("Last task event", timeline.lastTaskEvent?.date, label: timeline.lastTaskEvent?.title)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("timeline-summary")
    }

    private func latest(_ first: Date?, _ second: Date?) -> Date? {
        [first, second].compactMap { $0 }.max()
    }

    private func fact(_ name: String, _ date: Date?, label: String? = nil) -> some View {
        let now = Date()
        let value = date.map { Self.format.short($0, now: now) } ?? "none logged"
        return HStack(spacing: 4) {
            Text(name).foregroundStyle(DesignTokens.textMuted)
            Text(verbatim: [value, label].compactMap { $0 }.joined(separator: " · "))
                .foregroundStyle(DesignTokens.textPrimary)
                .lineLimit(1)
        }
        .font(DesignTokens.secondaryFont)
        .help(date.map { Self.format.exact($0) } ?? "")
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("timeline-\(name.lowercased().replacingOccurrences(of: " ", with: "-"))")
    }
}

/// "Tuesday, 20 October 2026 · GMT+3".
private struct TimelineDayHeader: View {
    let day: Date
    private static let format = ActivityTimeFormat()

    var body: some View {
        Text(verbatim: "\(Self.format.day(day)) · \(Self.format.zone(day))")
            .font(DesignTokens.secondaryFont.weight(.semibold))
            .foregroundStyle(DesignTokens.textMuted)
            .help("Times in the system time zone; the tooltip of a row also has UTC")
            .accessibilityIdentifier("timeline-day")
    }
}

private struct TimelineRow: View {
    let entry: TimelineEntry
    /// The zone at the day's start: a row in another one (DST) says its own.
    let dayZone: String
    private static let format = ActivityTimeFormat()

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: entry.category.symbol)
                .foregroundStyle(entry.category.color)
                .frame(width: 14)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.title)
                    .foregroundStyle(DesignTokens.textPrimary)
                    .lineLimit(2)
                if let detail = entry.detail {
                    Text(detail)
                        .font(DesignTokens.secondaryFont)
                        .foregroundStyle(DesignTokens.textMuted)
                        .lineLimit(2)
                }
                Text(verbatim: "\(entry.source.displayName) · \(entry.confidence.displayName)")
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(DesignTokens.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(entry.warnings, id: \.self) { warning in
                    Label(warning, systemImage: "exclamationmark.triangle")
                        .font(DesignTokens.secondaryFont)
                        .foregroundStyle(DesignTokens.textWarning)
                        .lineLimit(3)
                }
            }
            Spacer(minLength: 4)
            Text(verbatim: timeText)
                .font(DesignTokens.secondaryFont.monospacedDigit())
                .foregroundStyle(DesignTokens.textMuted)
        }
        .padding(.vertical, 2)
        .help(tooltip)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("timeline-row")
    }

    /// "14:03:12", "14:03:12–14:12:44" for output, with the zone on a DST day.
    private var timeText: String {
        var text = Self.format.time(entry.date)
        if let end = entry.endDate { text += "–" + Self.format.time(end) }
        let zone = Self.format.zone(entry.date)
        return zone == dayZone ? text : "\(text) \(zone)"
    }

    private var tooltip: String {
        var lines = [Self.format.exact(entry.date)]
        if let end = entry.endDate { lines.append("until \(Self.format.exact(end))") }
        if let received = entry.receivedAt { lines.append("received \(Self.format.exact(received))") }
        lines.append("Source: \(entry.source.displayName) · \(entry.confidence.displayName)")
        return lines.joined(separator: "\n")
    }
}

/// The selected row in full: the exact time with UTC, the source, the task
/// and its length, the note, and what can be done from it.
private struct TimelineDetails: View {
    let model: AppModel
    let item: SessionItem
    let entry: TimelineEntry
    let timeline: SessionTimeline
    let onEditNote: (SessionNote) -> Void
    private static let format = ActivityTimeFormat()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.title)
                    .font(DesignTokens.secondaryFont.weight(.semibold))
                    .foregroundStyle(DesignTokens.textPrimary)
                fact("time", Self.format.exact(entry.date))
                if let received = entry.receivedAt { fact("received", Self.format.exact(received)) }
                fact("source", "\(entry.source.displayName) · \(entry.confidence.displayName)")
                if let task = timeline.task(containing: entry) {
                    fact("task started", "\(Self.format.exact(task.startedAt)) by the \(task.startSource.displayName)")
                    fact("task ended", taskEnd(task))
                    fact("task time", taskTime(task))
                }
                if let run = entry.runID.flatMap(timeline.run) { fact("run", runText(run)) }
                if let note = entry.note {
                    Text(note.text)
                        .font(DesignTokens.factFont)
                        .foregroundStyle(DesignTokens.textPrimary)
                        .textSelection(.enabled)
                    fact("written", Self.format.exact(note.createdAt))
                    if note.updatedAt > note.createdAt { fact("edited", Self.format.exact(note.updatedAt)) }
                    HStack {
                        Button("Edit Note…") { onEditNote(note) }
                            .accessibilityIdentifier("timeline-edit-note")
                        Button("Delete Note") { model.deleteNote(note) }
                            .accessibilityIdentifier("timeline-delete-note")
                    }
                    .controlSize(.small)
                }
                actions
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        }
        .frame(maxHeight: 220)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("timeline-details")
    }

    @ViewBuilder
    private var actions: some View {
        if model.canOpenHistory(at: entry, of: item) {
            Button("Show in History") { Task { await model.openHistory(at: entry, of: item) } }
                .controlSize(.small)
                .help("Opens this run's recording, read-only, at the page that ends at this moment")
                .accessibilityIdentifier("timeline-show-history")
        } else if entry.runID == item.run.run, item.isLive {
            Text("The run is live: its terminal is shown as it is, nothing is replayed into it.")
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func taskEnd(_ task: TaskInterval) -> String {
        guard task.result != .open else {
            return task.runID == item.run.run && item.hasOpenTask
                ? "not yet: it runs (counted in the header)" : "no end reported"
        }
        let when = task.endedAt.map { Self.format.exact($0) } ?? "when is unknown"
        let by = task.endSource.map { " by the \($0.displayName)" } ?? ""
        return "\(when)\(by) · \(task.result.rawValue)"
    }

    private func taskTime(_ task: TaskInterval) -> String {
        guard task.result != .open else { return "counted only while it runs, on the monotonic clock" }
        return "\(DurationText.text(task.duration)) · reliability \(task.reliability.displayName)"
    }

    private func runText(_ run: RunSpan) -> String {
        var parts: [String] = []
        if let started = run.startedAt { parts.append("started \(Self.format.exact(started))") }
        if let ended = run.endedAt { parts.append("ended \(Self.format.exact(ended))") }
        if let ending = run.ending { parts.append(ending) }
        if let duration = run.duration { parts.append("process \(DurationText.text(duration))") }
        if let resumed = run.resumed { parts.append("resumed conversation \(resumed)") }
        if run.isFailedResume { parts.append("the resume failed") }
        return parts.joined(separator: " · ")
    }

    private func fact(_ name: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(name)
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textMuted)
            Text(value)
                .font(DesignTokens.factFont)
                .foregroundStyle(DesignTokens.textPrimary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("timeline-detail.\(name)")
        }
    }
}

/// A note's text: native controls, saved in the session's store.
private struct NoteComposer: View {
    @Binding var draft: String
    let title: String
    let onSave: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textMuted)
            TextField("What this task is about, what to check", text: $draft, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(2...6)
                .accessibilityIdentifier("timeline-note-text")
            HStack {
                Spacer()
                // No Return / Escape shortcuts: they belong to the terminal
                // (`UX.md`, "Hotkeys"), and a window-wide default button
                // would take Return from it while this is open.
                Button("Cancel", action: onCancel)
                Button("Save Note", action: onSave)
                    .buttonStyle(.borderedProminent)
                    .disabled(SessionNote.cleaned(draft).isEmpty)
                    .accessibilityIdentifier("timeline-save-note")
            }
            .controlSize(.small)
        }
    }
}
