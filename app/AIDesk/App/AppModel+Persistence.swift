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
        for workspace in saved.workspaces where workspace.kind == .shared {
            workspaceIDs[workspace.projectID] = workspace.id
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
            sessions.append(item)
            watch(item)
            guard let latest else { continue }
            if item.wasLostAtRestart {
                log(
                    item.makeEvent(
                        .runInterrupted, id: ids.makeID(), at: time.now().wall,
                        metadata: ["reason": "the app ended while the run was live"], runID: latest.id))
                persistRun(item)
            }
            if latest.recording.state == .recording {
                persistence.reconcile(latest) { [weak self, weak item] recording in
                    guard let self, let item, item.run == latest.identity else { return }
                    item.recording = recording
                    persistRun(item)
                }
            }
        }
        restoreViews(saved)
        persistence.enforceTotalLimit { [weak self] run, date in self?.recordingRemoved(run, at: date) }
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
    func logRunEvent(_ event: RunEvent, of item: SessionItem) {
        let now = event.at.wall
        switch event.change {
        case .launchRequested:
            return
        case .started(let identity):
            var metadata = ["pid": "\(identity.pid)"]
            if let resumed = item.resumed { metadata["resumed"] = resumed.value }
            log(item.makeEvent(.runStarted, id: ids.makeID(), at: now, metadata: metadata, runID: event.run.run))
        case .exited(let code):
            log(item.makeEvent(.runExited, id: ids.makeID(), at: now, metadata: ["code": "\(code)"]))
        case .failedToStart:
            log(item.makeEvent(.runExited, id: ids.makeID(), at: now, metadata: ["failed": "true"]))
        case .terminated(let signal, let requested):
            log(
                item.makeEvent(
                    .runInterrupted, id: ids.makeID(), at: now,
                    metadata: ["signal": SessionItem.signalName(signal), "stopRequested": "\(requested)"]))
        case .lost:
            log(item.makeEvent(.runInterrupted, id: ids.makeID(), at: now, metadata: ["reason": "lost"]))
        }
    }

    // MARK: Recordings

    /// The run ended: its recording is closed and the total limit kept.
    func finishRecording(of item: SessionItem) {
        guard let recorder = item.recorder else { return }
        item.recorder = nil
        item.recording = recorder.finish()
        if let last = recorder.lastOutputAt { item.noteOutput(at: last) }
        persistence.enforceTotalLimit { [weak self] run, date in self?.recordingRemoved(run, at: date) }
    }

    /// The recorder reported a change: a limit, a failure, the end.
    func recordingChanged(of run: RunIdentity, to recording: RunRecording) {
        guard let item = sessions.first(where: { $0.run == run }) else { return }
        // `finish` already set the final state; a late report of the same
        // state changes nothing.
        if item.recording.state == .recording || recording.state != .complete { item.recording = recording }
        persistRun(item)
    }

    func recordingRemoved(_ run: RunIdentity, at date: Date) {
        if let item = sessions.first(where: { $0.run == run }) {
            item.recording.state = .removedByLimit
            item.recording.changedAt = date
            item.recording.problem = "removed to keep the total recording limit"
        }
        if let history = histories[run.session], history.run == run { histories[run.session] = nil }
    }

    // MARK: History, resume, new run

    /// The read-only replay of the session's current run, made once.
    func history(for item: SessionItem) -> HistoryTerminal {
        if let existing = histories[item.id], existing.run == item.run { return existing }
        let history = HistoryTerminal(run: item.run, palette: runtime.palette)
        histories[item.id] = history
        return history
    }

    /// Loads the newest part of the recording (all of it when `tailBytes`
    /// is nil) off the main actor and replays it. The first opening is logged.
    func loadHistory(_ history: HistoryTerminal, of item: SessionItem, tailBytes: Int64? = HistoryTerminal.firstPart)
        async
    {
        guard let paths = persistence.paths else { return }
        let firstOpening = history.loaded == nil
        let segments = await persistence.segments(of: history.run)
        let directory = paths.transcriptDirectory(for: history.run)
        let loaded = await Task.detached(priority: .userInitiated) {
            TranscriptReader.load(segments: segments, in: directory, tailBytes: tailBytes)
        }.value
        await history.replay(loaded)
        if firstOpening {
            log(
                item.makeEvent(
                    .historyOpened, id: ids.makeID(), at: time.now().wall, source: .user,
                    metadata: ["loadedBytes": "\(loaded.loadedOutputBytes)"], runID: history.run.run))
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
        guard !item.isLive else { return }
        let reference = resuming ? item.providerSessionRef : nil
        guard !resuming || reference != nil else { return }
        if runtime.lifecycle(of: item.run) != nil { runtime.discard(item.run) }
        histories[item.id] = nil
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
    func adoptProviderSession(_ reference: ProviderSessionRef, for item: SessionItem, at date: Date) {
        let (changed, previous) = item.adoptProviderSession(reference)
        guard changed else { return }
        var metadata = ["providerSession": reference.value]
        if let previous { metadata["previous"] = previous.value }
        log(
            item.makeEvent(
                .providerSessionChanged, id: ids.makeID(), at: date, source: .providerHook, metadata: metadata))
        persistRun(item)
    }

    /// Quit: the recordings of runs that ended are closed (the run-end
    /// events may still be on their way) and everything waiting is written.
    func finishSavingForQuit() async {
        for item in sessions where item.recorder != nil && !item.lifecycle.state.isLive {
            copyLifecycle(to: item)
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
        for history in histories.values { palette.install(in: history.view, notify: false) }
    }
}
