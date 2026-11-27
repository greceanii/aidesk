import AIDeskCore
import Foundation

/// Saving and restoring sessions, the event log, the recordings and provider
/// resume (phase 05).
///
/// A restart restores the metadata only: projects, sessions with their tabs
/// and titles, each session's newest run as it ended, the selected sessions,
/// the split and the panel sizes. Nothing starts by itself (05.8). A run that
/// was live when the app ended is shown as interrupted, never as running by
/// an old PID. Its recording opens read-only (`HistoryTerminal`); the agent
/// continues only when the user resumes it (a new run of the CLI's own
/// resume), and a shell or an agent without a reference starts a new run.
/// The three are different things in the window and in the log (05.7).
extension AppModel {
    // MARK: Restore

    /// Reads the saved state once and builds the window's lists from it.
    func restoreSavedState() async {
        let saved: SavedState
        do {
            saved = try await persistence.store.savedState()
        } catch {
            projects.restore([])
            persistence.problem = "The saved sessions could not be read: \(error)."
            return
        }
        persistence.remember(saved)
        projects.restore(saved.projects)
        projects.restoreGroups(saved.projectGroups)
        projects.restoreInWork(saved.inWork)
        for workspace in saved.workspaces {
            workspaces[workspace.id] = workspace
            if workspace.kind == .shared { workspaceIDs[workspace.projectID] = workspace.id }
        }
        let folders = Dictionary(
            saved.workspaces.map { ($0.id, $0.workingDirectory) }, uniquingKeysWith: { first, _ in first })
        let known = Set(sessions.map(\.id))
        for session in saved.sessions where !known.contains(session.id) {
            guard let project = projects.project(session.projectID) else { continue }
            let latest = saved.latestRuns[session.id]
            let item = SessionItem(
                restoring: session, latestRun: latest,
                workingDirectory: folders[session.workspaceID] ?? project.rootPath,
                lastSequence: saved.lastEventSequences[session.id])
            appendSession(item)
            watch(item)
            guard let latest else { continue }
            if item.wasLostAtRestart {
                log(
                    item.makeEvent(
                        .runInterrupted, id: ids.makeID(), at: time.now().wall,
                        metadata: ["reason": TaskRules.lostAtRestartReason], runID: latest.id))
                persistRun(item)
            }
            if latest.recording.state == .recording {
                persistence.reconcile(latest) { [weak self, weak item] recording in
                    // Removed by the retention meanwhile: that is final.
                    guard let self, let item, item.run == latest.identity, item.recording.state != .removedByLimit
                    else { return }
                    item.recording = recording
                    persistRun(item)
                }
            }
        }
        // A Full Access tab stays one (phase 21, F31); only a Codex tab can be.
        let fullAccess = Set(saved.fullAccess.map(\.session))
        for item in sessions where fullAccess.contains(item.id) && item.provider == .codex { item.fullAccess = true }
        restoreViews(saved)
        restoreAttention(saved.attention)
        notificationHistory = NotificationHistory(saved.notices)
        markdownModes = MarkdownModes(saved.markdownModes)
        for order in saved.tabOrder { tabOrderByProject[order.project] = order.sessions }
        for (project, groups) in Dictionary(grouping: saved.tabGroups, by: \.project) {
            tabGroupsByProject[project] = TabGrouping(saved: groups)
        }
        sidebarVisibility.restore(hiddenUntil: saved.hiddenUntil)
        foldedTrees = Set(saved.foldedTrees)
        checkHiddenUntil()
        // The user's existing recordings meet the retention at the launch
        // (phase 11), then every few hours while the app runs.
        persistence.enforceRetention()
        persistence.startRetentionSchedule()
    }

    /// The session each project showed, its split, and the panels.
    private func restoreViews(_ saved: SavedState) {
        for view in saved.projectViews {
            let project = view.projectID
            if let id = view.activeSession, session(id)?.hasTab == true { activeSessionByProject[project] = id }
            if let id = view.secondarySession, id != activeSessionByProject[project], session(id)?.hasTab == true {
                secondarySessionByProject[project] = id
            }
            if view.isSplitOpen { splitProjects.insert(project) }
        }
        // A project with tabs but no saved choice shows its newest tab.
        for project in projects.projects where activeSessionByProject[project.id] == nil {
            activeSessionByProject[project.id] = tabs(of: project.id).last?.id
        }
        if let layout = saved.layout { shell.layout = layout }
    }

    // MARK: Saving

    /// A saved field of the session changed: it is written with the next batch.
    func watch(_ item: SessionItem) {
        item.onSessionChange = { [weak self] item in self?.persistence.save(item.session) }
    }

    func log(_ event: SessionEvent) {
        persistence.append(event)
        // The timeline the side panel shows follows the log as it grows (phase 08).
        if let timeline, timeline.session == event.sessionID { timeline.received(event) }
    }

    /// Saves the session's current run. A record without a run (test data)
    /// has nothing to save.
    func persistRun(_ item: SessionItem) {
        guard item.isResolving || item.lifecycle.state != .notStarted || item.problem != nil || item.launchWasCancelled
        else { return }
        persistence.save(item.runValue)
    }

    /// What each project shows and the split; unchanged views are not written.
    func persistNavigation() {
        for project in projects.projects {
            persistence.save(
                ProjectView(
                    projectID: project.id, activeSession: activeSessionByProject[project.id],
                    secondarySession: secondarySessionByProject[project.id],
                    isSplitOpen: splitProjects.contains(project.id)))
        }
    }

    func persistLayout() {
        persistence.save(shell.layout)
    }

    /// The runtime's report of a run's process, in the log.
    ///
    /// A run's end carries the process's length and the end of an open task,
    /// both measured on the monotonic clock (phase 08).
    func logRunEvent(_ event: RunEvent, of item: SessionItem) {
        let now = event.at.wall
        switch event.change {
        case .exited, .failedToStart, .terminated, .lost: item.endedMonotonic = event.at.monotonic
        default: break
        }
        switch event.change {
        case .launchRequested:
            return
        case .started(let identity):
            item.startedMonotonic = event.at.monotonic
            var metadata = ["pid": "\(identity.pid)"]
            if let resumed = item.resumed { metadata["resumed"] = resumed.value }
            log(item.makeEvent(.runStarted, id: ids.makeID(), at: now, metadata: metadata, runID: event.run.run))
        case .exited(let code):
            log(
                item.makeEvent(
                    .runExited, id: ids.makeID(), at: now,
                    metadata: item.runEndMetadata(at: event.at).merging(["code": "\(code)"]) { _, new in new }))
        case .failedToStart:
            log(
                item.makeEvent(
                    .runExited, id: ids.makeID(), at: now,
                    metadata: item.runEndMetadata(at: event.at).merging(["failed": "true"]) { _, new in new }))
        case .terminated(let signal, let requested):
            let metadata = ["signal": SessionItem.signalName(signal), "stopRequested": "\(requested)"]
            log(
                item.makeEvent(
                    .runInterrupted, id: ids.makeID(), at: now,
                    metadata: item.runEndMetadata(at: event.at).merging(metadata) { _, new in new }))
        case .lost:
            // The app lost track of the process: when it ended is unknown.
            log(item.makeEvent(.runInterrupted, id: ids.makeID(), at: now, metadata: ["reason": "lost"]))
        }
    }

    /// Output and input of a run as timeline reports (phase 08): the
    /// recorder reported output up to `date`; at most one report a minute
    /// is logged.
    func outputObserved(_ item: SessionItem, at date: Date, recordedBytes: Int64) {
        guard let printed = item.observeOutput(at: date, recordedBytes: recordedBytes) else { return }
        log(
            item.makeEvent(
                .outputObserved, id: ids.makeID(), at: date, source: .runtime, metadata: ["bytes": "\(printed)"]))
    }

    /// The user pressed Return in the run's terminal (`ReturnKeyObserver`).
    func inputSubmitted(_ item: SessionItem) {
        let now = time.now().wall
        guard item.observeInput(at: now) else { return }
        log(item.makeEvent(.inputSubmitted, id: ids.makeID(), at: now, source: .user, metadata: ["key": "Return"]))
    }

    // MARK: Recordings

    /// The run ended: its recording is closed. The retention is kept once
    /// its last file is written (`SessionPersistence.makeRecorder`).
    func finishRecording(of item: SessionItem) {
        guard let recorder = item.recorder else { return }
        item.recorder = nil
        item.recording = recorder.finish()
        if let last = recorder.lastOutputAt { item.noteOutput(at: last) }
    }

    /// The recorder reported the recording's state or size, in order. Once
    /// `finish` set the final state, the reports still on their way are older.
    /// A size alone is not written: the run's next save carries it.
    func recordingChanged(of run: RunIdentity, to recording: RunRecording) {
        guard let item = sessions.first(where: { $0.run == run }), let recorder = item.recorder else { return }
        let stateChanged = item.recording.state != recording.state
        item.recording = recording
        if stateChanged { persistRun(item) }
        if let last = recorder.lastOutputAt { outputObserved(item, at: last, recordedBytes: recording.recordedBytes) }
    }

    func recordingRemoved(_ run: RunIdentity, at date: Date, problem: String) {
        if let item = sessions.first(where: { $0.run == run }) {
            item.recording.state = .removedByLimit
            item.recording.changedAt = date
            item.recording.problem = problem
        }
        if let history = histories[run.session], history.run == run { histories[run.session] = nil }
    }

    // MARK: History, resume, new run

    /// The read-only replay of the session's current run, or of `run` (an
    /// earlier run opened from the timeline, phase 08), made once.
    func history(for item: SessionItem, run: RunIdentity? = nil) -> HistoryTerminal {
        let run = run ?? item.run
        if let existing = histories[item.id], existing.run == run { return existing }
        let history = HistoryTerminal(run: run, palette: runtime.palette, fontSize: runtime.fontSize)
        history.onOpenLink = { [weak self, weak item] link in
            guard let self, let item else { return }
            openTerminalLink(link, from: item)
        }
        histories[item.id] = history
        return history
    }

    /// Keeps the replays of the sessions the panes show; the others go with
    /// their terminals and scrollback, and replay again when shown.
    func keepShownHistories() {
        let shown = Set([activeSession?.id, secondarySession?.id].compactMap { $0 })
        guard histories.keys.contains(where: { !shown.contains($0) }) else { return }
        histories = histories.filter { shown.contains($0.key) }
    }

    /// Which page of the recording `loadHistory` shows.
    enum HistoryPage {
        /// The last page: what the run printed last.
        case newest
        /// The page before the one shown.
        case earlier
        /// The page after the one shown.
        case later
        /// The page that ends with what the run printed by this moment (a
        /// timeline event, phase 08); the first page when it printed nothing yet.
        case moment(Date)
    }

    /// Reads a page of the recording off the main actor and replays it. One
    /// page loads at a time: a request while one loads does nothing. The
    /// first opening is logged.
    func loadHistory(_ history: HistoryTerminal, of item: SessionItem, page: HistoryPage = .newest) async {
        guard let paths = persistence.paths, history.beginLoading() else { return }
        defer { history.endLoading() }
        let shown = history.page
        let segments = await persistence.segments(of: history.run)
        let directory = paths.transcriptDirectory(for: history.run)
        let limit = HistoryTerminal.pageLimit
        let loaded = await Task.detached(priority: .userInitiated) {
            switch (page, shown) {
            case (.moment(let date), _):
                let end = TranscriptReader.offset(at: date, segments: segments, in: directory)
                return end == 0
                    ? TranscriptReader.page(segments: segments, in: directory, startingAt: 0, limit: limit)
                    : TranscriptReader.page(segments: segments, in: directory, endingAt: end, limit: limit)
            case (.earlier, let shown?):
                return TranscriptReader.page(
                    segments: segments, in: directory, endingAt: shown.startOffset, limit: limit)
            case (.later, let shown?):
                return TranscriptReader.page(
                    segments: segments, in: directory, startingAt: shown.endOffset, limit: limit)
            default:
                return TranscriptReader.page(segments: segments, in: directory, endingAt: nil, limit: limit)
            }
        }.value
        await history.replay(loaded)
        if case .moment(let date) = page { history.moment = date } else { history.moment = nil }
        if shown == nil {
            var metadata = ["loadedBytes": "\(loaded.loadedOutputBytes)"]
            if case .moment = page { metadata["from"] = "timeline" }
            log(
                item.makeEvent(
                    .historyOpened, id: ids.makeID(), at: time.now().wall, source: .user, metadata: metadata,
                    runID: history.run.run))
        }
    }

    /// The pane shows the session's recording instead of a terminal: its
    /// run is of an earlier launch (`HistoryPane`).
    func showsHistory(of item: SessionItem) -> Bool {
        surface(for: item) == nil && !item.isResolving && item.problem == nil && !item.launchWasCancelled
    }

    /// Whether the session's agent conversation can be continued.
    func canResume(_ item: SessionItem) -> Bool {
        !item.isLive && item.provider != .shell && item.providerSessionRef != nil
    }

    /// Provider resume (`claude --resume`, `codex resume`) or a new launch of
    /// a session whose run ended: always a new run, in the session's folder.
    /// The earlier run stays in the log, its recording on disk.
    func startNewRun(_ item: SessionItem, resuming: Bool) {
        guard !item.isLive, !isBeingRemoved(item.workingDirectory) else { return }
        let reference = resuming ? item.providerSessionRef : nil
        guard !resuming || reference != nil else { return }
        if runtime.lifecycle(of: item.run) != nil { runtime.discard(item.run) }
        histories[item.id] = nil
        historyFocus[item.id] = nil
        let now = time.now().wall
        item.beginRun(RunIdentity(session: item.id, run: ids.makeID()), at: now, resuming: reference)
        if let reference {
            log(
                item.makeEvent(
                    .providerResumed, id: ids.makeID(), at: now, source: .user,
                    metadata: ["providerSession": reference.value]))
        }
        activate(item)
        Task { await launch(item, request(for: item, resume: reference)) }
    }

    /// The agent named its session (a hook): the reference resume uses
    /// follows the newest, by the user's decision (phase 05), and the change
    /// is logged with the reference it replaced.
    func adoptProviderSession(
        _ reference: ProviderSessionRef, for item: SessionItem, reportedAt: Date? = nil, at date: Date
    ) {
        let (changed, previous) = item.adoptProviderSession(reference, reportedAt: reportedAt, receivedAt: date)
        guard changed else { return }
        var metadata = ["providerSession": reference.value]
        if let previous { metadata["previous"] = previous.value }
        log(
            item.makeEvent(
                .providerSessionChanged, id: ids.makeID(), at: date, source: .providerHook, metadata: metadata))
        persistRun(item)
    }

    /// Quit: the recordings of runs that ended are closed and everything
    /// waiting is written. The runtime's state decides: a run-end event may
    /// still be on its way. A run that is still live stays recording (the
    /// next launch shows it interrupted); what it printed is written.
    func finishSavingForQuit() async {
        for item in sessions where item.recorder != nil {
            copyLifecycle(to: item)
            guard !item.lifecycle.state.isLive else {
                item.recorder?.flushNow()
                continue
            }
            finishRecording(of: item)
            persistRun(item)
        }
        persistNavigation()
        persistLayout()
        await persistence.flush()
    }

    /// The theme changed: every terminal and every replay takes the new colours.
    func themeChanged(dark: Bool) {
        let palette = TerminalPalette(isDark: dark)
        runtime.palette = palette
        for history in histories.values { history.palette = palette }
    }

    /// The terminal font size changed (phase 15): every terminal, hidden
    /// ones and histories included, takes it at once; nothing restarts.
    func terminalFontChanged(_ size: CGFloat) {
        runtime.fontSize = size
        for history in histories.values { history.fontSize = size }
    }
}
