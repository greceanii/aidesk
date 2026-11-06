import AIDeskCore
import AppKit
import Foundation

/// Agent statuses and the attention queue (phase 04).
///
/// Events come from two places: the hook command through `AgentHub`, and the
/// terminal signals of each run. Both go through the session's adapter and
/// status machine; only a change of the status, or a confirmed attention
/// signal, reaches the queue. A session shown in the key window of the active
/// app is read at once: no badge, no notification.
extension AppModel {
    // MARK: Events in

    /// A message of the hook command. It is accepted only for a run of this
    /// launch that is alive and of the same provider (ADR-005); anything else
    /// is refused and only counted.
    func receiveHook(_ line: HookMessage) {
        let message = line.arrived(at: time.now().wall)
        guard let item = sessions.first(where: { $0.run == message.run }) else {
            hub.refuse("no run \(message.run.run) in this launch")
            return
        }
        guard item.lifecycle.state.isLive else {
            hub.refuse("run \(message.run.run) is not alive")
            return
        }
        guard item.provider == message.provider else {
            hub.refuse("a \(message.provider.rawValue) event for a \(item.provider.rawValue) session")
            return
        }
        hub.countAccepted()
        usage.receive(message, from: item, now: time.now().wall)
        receive(.hook(message), for: item, messageID: message.id)
    }

    /// A signal of a run's terminal: a title becomes a name suggestion, the
    /// rest goes to the agent adapter. `time` is when the terminal read it
    /// (`TimedTerminalSignal`); nil means now. Once the run ended, the
    /// session's status machine refuses what still arrives.
    func receiveTerminalSignal(_ signal: TerminalSignal, at time: Date? = nil, for item: SessionItem) {
        if case .title(let title) = signal {
            item.observeTerminalTitle(title)
            return
        }
        receive(.terminal(signal, at: time ?? self.time.now().wall), for: item, messageID: nil)
    }

    private func receive(_ input: AgentInput, for item: SessionItem, messageID: UUID?) {
        let received = time.now()
        let now = received.wall
        let observations = hub.adapters.adapter(for: item.provider).interpret(input, for: item.run)
        for (index, observation) in observations.enumerated() {
            let (outcome, event) = item.applyAgent(
                observation, messageID: index == 0 ? messageID : nil, received: received, eventID: ids.makeID())
            // The log keeps every hook event and the terminal signals that
            // changed something; a busy agent's repeated status is not stored
            // again (phase 05).
            if let event,
                event.source == .providerHook || observation.kind == .attentionSignal
                    || { if case .changed = outcome { true } else { false } }()
            {
                log(event)
            }
            if outcome != .duplicate, observation.metadata[HookMessage.refusedSessionKey] != nil {
                hub.refuse("a \(item.provider.rawValue) session name that could not be resumed")
            }
            // The agent names its session in its hooks (ADR-005): the
            // reference for its resume. Codex has no other; Claude's is preset
            // and changes with `/clear`. The newest by the hook's own time
            // wins (the user's decision, phase 05), even from a report that is
            // stale for the status (phase 08). `SessionEnd` names the session
            // that ends (after `/clear`, the old one): never the reference.
            if outcome != .duplicate, outcome != .otherRun, observation.source == .providerHook,
                item.provider != .shell, observation.metadata["event"] != "SessionEnd",
                let reference = observation.metadata["providerSession"],
                ProviderSessionRef.isSessionName(reference)
            {
                adoptProviderSession(
                    ProviderSessionRef(provider: item.provider, value: reference), for: item,
                    reportedAt: observation.occurredAt ?? now, at: now)
            }
            switch outcome {
            case .duplicate, .otherRun, .stale: continue
            case .changed: attentionChanged(attention.statusChanged(of: item.id, to: item.agentStatus))
            case .unchanged: break
            }
            learnHelpers(of: item, from: observation)
            followBackgroundWork(of: item, reported: observation.detail == .background)
            if observation.kind == .attentionSignal {
                attentionChanged(
                    attention.signal(item.id, confidence: observation.confidence, at: observation.occurredAt ?? now))
            }
        }
    }

    /// "Working in the background" lasts only as long as something can stand
    /// behind it (F3): the hook that said so is the last report when the user
    /// kills the work, so the claim ends `backgroundSilenceLimit` after it —
    /// unless the work's own processes still run (F30, the user 2026-11-05: a
    /// background command longer than the limit, or a Mac asleep past it,
    /// lost the working ring while the command went on). Then it is looked at
    /// again one limit later; nothing polls in between.
    private func followBackgroundWork(of item: SessionItem, reported: Bool) {
        guard item.agentStatus.detail == .background else {
            item.backgroundSilence?.cancel()
            item.backgroundSilence = nil
            item.backgroundProcesses = []
            return
        }
        guard reported else { return }
        // The work's processes: of the run's tree, those not known as helpers.
        lookAtTree(of: item) { item, tree in
            guard let helpers = item.helperProcesses else { return }
            item.backgroundProcesses = tree.filter { !helpers.contains($0) }
        }
        watchBackgroundSilence(of: item)
    }

    private func watchBackgroundSilence(of item: SessionItem) {
        item.backgroundSilence?.cancel()
        let limit = backgroundSilenceLimit
        item.backgroundSilence = Task { [weak self, weak item] in
            try? await Task.sleep(for: limit)
            // The work's processes are known first, however slow the look.
            await item?.treeLook?.value
            guard let self, let item, !Task.isCancelled else { return }
            if item.backgroundProcesses.contains(where: ProcessInspector.isAlive) {
                watchBackgroundSilence(of: item)
                return
            }
            if let event = item.backgroundWorkWentSilent(at: self.time.now().wall, eventID: ids.makeID()) {
                log(event)
                attentionChanged(attention.statusChanged(of: item.id, to: item.agentStatus))
            }
        }
    }

    /// What runs in the run's tree with no background work (F30): at the
    /// start of its first task, and whenever a task finished with nothing
    /// left in the background. Only an agent with hooks reports either.
    /// Each look replaces the one before: with nothing in the background the
    /// whole tree is helpers, and helpers that ended are not kept.
    private func learnHelpers(of item: SessionItem, from observation: AgentObservation) {
        let isFirstTask = observation.kind == .taskStarted && item.helperProcesses == nil
        let finished = observation.state == .taskCompleted && item.helperProcesses != nil
        guard observation.source == .providerHook, isFirstTask || finished else { return }
        lookAtTree(of: item) { item, tree in item.helperProcesses = Set(tree) }
    }

    /// Reads the run's tree off the main thread (one scan of the process
    /// table), after the look before it, and hands it to `use`.
    private func lookAtTree(of item: SessionItem, _ use: @escaping @MainActor (SessionItem, [ProcessIdentity]) -> Void)
    {
        guard let leader = runtime.lifecycle(of: item.run)?.leader else { return }
        let before = item.treeLook
        item.treeLook = Task { [weak item] in
            await before?.value
            let tree = await Task.detached(priority: .utility) {
                (try? DarwinProcessTreeController().snapshot(leader: leader))?.descendants
            }.value
            // A new run of the item cancels the look at the old run's tree.
            guard let item, let tree, !Task.isCancelled else { return }
            use(item, tree)
        }
    }

    /// The run ended: its agent's status is unknown from now on. A wait
    /// leaves the queue, nobody is left to answer it; a finished or failed
    /// turn the user has not seen stays.
    func agentRunEnded(_ item: SessionItem, at time: Date) {
        guard case .changed = item.agentRunEnded(at: time) else { return }
        attentionChanged(attention.statusChanged(of: item.id, to: item.agentStatus))
    }

    // MARK: The queue

    func attentionChanged(_ change: AttentionChange?) {
        guard let change else { return }
        // Kept across Quit and a restart (the second beta day, F13).
        persistence.save(attention.saved)
        switch change {
        case .added(let entry), .escalated(let entry):
            if entry.reason != .userMark, isSeen(entry.session) {
                markRead(entry.session)
                return
            }
            if case .escalated = change { scheduleNotice(entry, escalated: true) } else { scheduleNotice(entry) }
        case .lowered(let entry):
            withdrawNotice(of: entry.session)
        case .removed(let session):
            withdrawNotice(of: session)
        }
        updateBadge()
    }

    /// The agent's reason is gone: a notice still waiting is not posted, a
    /// posted one goes away.
    private func withdrawNotice(of session: SessionID) {
        pendingNotices.removeValue(forKey: session)?.cancel()
        postedNotices.remove(session)
        notifier.withdraw(session)
    }

    /// The user is looking at the session: a pane of the key window shows it
    /// while the app is active.
    func isSeen(_ session: SessionID) -> Bool {
        guard shell.isWindowOpen, shell.isWindowKey, shell.isAppActive else { return false }
        return activeSession?.id == session || secondarySession?.id == session
    }

    /// Reads every session the window shows. Called after navigation and
    /// when the window or the app takes the focus.
    func markSeenSessionsRead() {
        let shown = [activeSession?.id, secondarySession?.id].compactMap { $0 }
        // A session the user marked while looking at it stays marked until
        // it was out of sight once.
        markedWhileShown.formIntersection(shown)
        guard shell.isWindowOpen, shell.isWindowKey, shell.isAppActive else { return }
        for session in shown where attention.item(for: session) != nil && !markedWhileShown.contains(session) {
            markRead(session)
        }
    }

    /// The last launch's queue: what the user has not seen yet comes back
    /// with its badge and the Dock counter, never with a notification.
    func restoreAttention(_ saved: [SavedAttention]) {
        attention.restore(saved.filter { session($0.session) != nil })
        updateBadge()
    }

    /// After the launch chose what the window shows: a restored mark of a
    /// shown session stays until it was out of sight once, as a mark set
    /// while looking at it; anything else shown is read once the window has
    /// the focus.
    func keepShownMarks() {
        let shown = Set([activeSession?.id, secondarySession?.id].compactMap { $0 })
        for entry in attention.items where entry.reason == .userMark && shown.contains(entry.session) {
            markedWhileShown.insert(entry.session)
        }
    }

    func markRead(_ session: SessionID) {
        attentionChanged(attention.markRead(session))
    }

    /// "Mark as Unread": the user's own mark, kept until the session is read.
    /// A session shown in a pane is kept marked until it was out of sight
    /// once, whatever has the key status now: the tab's Islands menu takes it
    /// while it is open, and the window key again must not read the mark.
    func markUnread(_ item: SessionItem) {
        if activeSession?.id == item.id || secondarySession?.id == item.id { markedWhileShown.insert(item.id) }
        attentionChanged(attention.markUnread(item.id, at: time.now().wall))
    }

    /// Cmd+Shift+U: the next session of the queue, oldest first, wrapping
    /// around. Showing it reads it, so pressing again goes on to the next.
    func showNextAttention() {
        guard let entry = attention.next(after: currentSession?.id), let item = session(entry.session) else {
            NSSound.beep()
            return
        }
        open(item)
    }

    /// Opens a session from a notification or the Attention section: the
    /// window comes back if it was closed.
    func open(_ item: SessionItem) {
        if !shell.isWindowOpen { openMainWindow?() }
        activate(item)
    }

    /// The window or the app took or lost the focus.
    func focusChanged(windowIsKey: Bool? = nil, appIsActive: Bool? = nil) {
        if let windowIsKey, shell.isWindowKey != windowIsKey { shell.isWindowKey = windowIsKey }
        if let appIsActive, shell.isAppActive != appIsActive { shell.isAppActive = appIsActive }
        markSeenSessionsRead()
        // Back in the app: the shown file is compared with the disk, in case
        // the watcher missed a change while the Mac slept (phase 06).
        if windowIsKey == true || appIsActive == true, let document = currentDocument {
            Task { await document.checkDisk() }
        }
        // Another app in front: what the editor has waiting is written (10.11).
        if appIsActive == false { Task { await documents.flushAll() } }
    }

    func updateBadge() {
        notifier.setBadge(attentionSettings.dockBadge ? attention.items.count : 0)
    }

    // MARK: Notifications

    /// Waits a moment before notifying, so the signals of one moment (Codex's
    /// OSC 9 and its Stop hook, a permission hook and Claude's status) give
    /// one notification with the most specific reason. An escalation notifies
    /// again only when it asks for input.
    private func scheduleNotice(_ entry: AttentionItem, escalated: Bool = false) {
        guard attentionSettings.notifications, entry.reason != .userMark else { return }
        if escalated, postedNotices.contains(entry.session), entry.reason != .inputRequired { return }
        pendingNotices[entry.session]?.cancel()
        pendingNotices[entry.session] = Task { [weak self] in
            try? await Task.sleep(for: Self.noticeDelay)
            guard !Task.isCancelled else { return }
            self?.postNotice(entry.session)
        }
    }

    static let noticeDelay = Duration.milliseconds(300)

    private func postNotice(_ session: SessionID) {
        pendingNotices[session] = nil
        // Notifications may have been switched off while the notice waited.
        guard attentionSettings.notifications, let entry = attention.item(for: session), !isSeen(session),
            let item = self.session(session)
        else { return }
        let project = projects.project(item.projectID)?.name ?? "a removed project"
        let title = "\(item.provider.displayName) \(entry.reason.phrase(detail: item.agentStatus.detail))"
        notifier.post(
            AttentionNotice(
                session: session, title: title, body: "\(item.title) · \(project)",
                sound: attentionSettings.notificationSound))
        postedNotices.insert(session)
        // Only what the notification showed (F28).
        remember(
            SavedNotice(
                session: session, title: title, sessionTitle: item.title, project: project, date: time.now().wall))
    }

    // MARK: Notification history (phase 21, F28)

    /// A posted notification joins the history, saved with the next batch.
    func remember(_ notice: SavedNotice) {
        notificationHistory.record(notice)
        persistence.save(notificationHistory.notices)
    }

    /// A row of the history popup was clicked: its session opens, also a
    /// closed one (its tab comes back); a deleted one opens nothing.
    func openNotice(_ notice: SavedNotice) {
        shell.showsNotificationHistory = false
        if let item = session(notice.session) { open(item) }
    }

    /// The session of a notice is closed or gone: the row says "closed".
    func noticeIsClosed(_ notice: SavedNotice) -> Bool {
        guard let item = session(notice.session) else { return true }
        return !item.hasTab
    }

    func clearNotificationHistory() {
        notificationHistory.clear()
        persistence.save(notificationHistory.notices)
    }

    // MARK: For views

    /// The session's queue item, for its badge.
    func attentionItem(of item: SessionItem) -> AttentionItem? {
        attention.item(for: item.id)
    }

    /// Items of a project's sessions, most urgent first.
    func attentionItems(in project: ProjectID) -> [AttentionItem] {
        attention.items
            .filter { session($0.session)?.projectID == project }
            .sorted { $0.reason.urgency > $1.reason.urgency }
    }

    /// The oldest item the window does not show: the banner's subject.
    var attentionElsewhere: (item: SessionItem, entry: AttentionItem)? {
        let shown = Set([activeSession?.id, secondarySession?.id].compactMap { $0 })
        for entry in attention.items where !shown.contains(entry.session) {
            if let item = session(entry.session) { return (item, entry) }
        }
        return nil
    }
}
