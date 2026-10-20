import AIDeskCore
import Foundation

/// The session timeline, notes, the history opened at a moment and the
/// search of titles and notes (phase 08).
///
/// The timeline is read from the app's own event log and notes only; no
/// private file of a CLI is ever read (`~/.claude/projects`,
/// `~/.codex/sessions`). Nothing of it is written into a terminal: it lives
/// in the side panel, and a history opened from it is a read-only replay in
/// the pane, never the live terminal (08.4).
extension AppModel {
    // MARK: The Timeline tab

    /// View → Show Timeline: the side panel's Timeline tab.
    func showTimelineTab() {
        shell.sidePanelTab = .timeline
        if !shell.isSidePanelShown(split: isSplitOpen) { shell.toggleSidePanel(split: isSplitOpen) }
    }

    /// The Timeline tab shows `item`: its log is read once, then followed.
    /// Another session's timeline is dropped, so only the shown one costs.
    func showTimeline(of item: SessionItem?) {
        guard let item else {
            timeline = nil
            return
        }
        guard timeline?.session != item.id else { return }
        let model = SessionTimelineModel(session: item.id)
        timeline = model
        Task {
            // What waits in the batch is written first: the read then has it.
            await persistence.flush()
            await model.load(from: persistence.store)
        }
    }

    /// The tab or the panel went away.
    func hideTimeline() {
        timeline = nil
    }

    // MARK: Selecting an event

    /// A row was chosen (a click, or ↑ / ↓). An event of an ended run opens
    /// that run's history at the event's moment; for the live run the row is
    /// only selected and its details shown: the live terminal and its PTY are
    /// never touched (the user's decision, 2026-10-20).
    func select(_ entry: TimelineEntry?, in item: SessionItem) {
        timeline?.selection = entry?.id
        guard let entry, canOpenHistory(at: entry, of: item) else { return }
        Task { await openHistory(at: entry, of: item) }
    }

    /// Whether a row's run has ended, so its recording can be opened.
    func canOpenHistory(at entry: TimelineEntry, of item: SessionItem) -> Bool {
        guard let run = entry.runID else { return false }
        if run == item.run.run { return !item.isLive && !item.isResolving && item.lifecycle.state != .notStarted }
        // Only the newest run of a session can be live.
        return timeline?.timeline.run(run) != nil
    }

    /// Shows the run's recording read-only in the session's pane, at the
    /// page that ends with what it printed by the event (`HistoryPane`).
    func openHistory(at entry: TimelineEntry, of item: SessionItem) async {
        guard let runID = entry.runID, canOpenHistory(at: entry, of: item) else { return }
        let run: Run
        if runID == item.run.run {
            run = item.runValue
        } else {
            await persistence.flush()
            guard let saved = try? await persistence.store.runs(of: item.id).first(where: { $0.id == runID }) else {
                return
            }
            run = saved
        }
        // The session may have started a run or been deleted meanwhile.
        guard session(item.id) === item, !(runID == item.run.run && item.isLive) else { return }
        historyFocus[item.id] = HistoryFocus(run: run, moment: entry.date, entry: entry.id)
    }

    /// "Close History": the pane shows the session's own run again.
    func closeHistory(of item: SessionItem) {
        historyFocus[item.id] = nil
    }

    // MARK: Notes

    /// Adds a note about the selected row's task (or the session), written
    /// now. Notes go through the store's one write queue after the batch
    /// that may still hold the session's row.
    func addNote(_ text: String, about entry: TimelineEntry?, in item: SessionItem) {
        let cleaned = SessionNote.cleaned(text)
        guard !cleaned.isEmpty else { return }
        let task = entry.flatMap { timeline?.timeline.task(containing: $0) }
        let note = SessionNote(
            id: ids.makeID(), sessionID: item.id, runID: entry?.runID ?? task?.runID,
            taskSequence: task?.startSequence, eventSequence: entry?.sequence, text: cleaned,
            createdAt: time.now().wall)
        write(note)
        if let timeline, timeline.session == item.id {
            timeline.noteSaved(note)
            timeline.selection = .note(note.id)
        }
    }

    func editNote(_ note: SessionNote, text: String) {
        var edited = note
        edited.edit(text, at: time.now().wall)
        guard !edited.text.isEmpty else {
            deleteNote(note)
            return
        }
        write(edited)
        if let timeline, timeline.session == note.sessionID {
            timeline.noteSaved(edited)
        }
    }

    func deleteNote(_ note: SessionNote) {
        persistence.flushNow()
        persistence.writer.enqueue("a note") { store in try await store.deleteNote(note.id) }
        if let timeline, timeline.session == note.sessionID {
            timeline.noteDeleted(note.id)
        }
    }

    private func write(_ note: SessionNote) {
        persistence.flushNow()
        persistence.writer.enqueue("a note") { store in try await store.save(note) }
    }

    // MARK: Search

    /// Sessions whose title or a note has every word of `query`, from the
    /// store (08.5): the popup adds the note matches to its metadata search.
    /// By default as many of each as there are sessions, so none is left out.
    func searchTitlesAndNotes(_ query: String, limit: Int? = nil) async -> [SessionTextMatch] {
        await persistence.flush()
        let limit = limit ?? max(sessions.count, 1)
        return (try? await persistence.store.searchSessions(matching: query, limit: limit)) ?? []
    }
}
