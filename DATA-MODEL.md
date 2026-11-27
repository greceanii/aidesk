# Data model and state contract

This is the logical model. Since phase 05 it is stored in `metadata.sqlite` (the `AIDeskStore` target, migrations `v1-projects`, `v2-sessions-runs-events`, `v3-recordings-view`, and `v4-notes` since phase 08; ADR-004) and the terminal recordings in files; the columns are those of `StoreMigrations.swift`.

## Main entities

| Entity | Main fields |
|---|---|
| Project | id, name, rootPath, group, favorite, sortOrder, createdAt, lastOpenedAt |
| Workspace | id, projectId, type(shared/worktree), cwd, gitCommonDir?, worktreeBranch?, availability. Phase 07: one shared workspace per project (its folder) and one per worktree the user attached or created (its top folder, the repository's common directory, the branch it had; `availability` is `unavailable` while the folder is gone). Saved in the `workspace` table of v2 (no new migration); a session keeps its workspace for life, even when the folder is gone |
| Session | id, projectId, workspaceId, title, titleSource(user/terminal/default), terminalTitle?, provider(claude/codex/shell), visibility, isUnread, createdAt, archivedAt?, providerSessionRef? (the newest the agent reported), lastOutputAt?, lastInteractionAt?, lastActivityAt (stored since phase 05); attentionSince? / attentionReadAt? are not stored per session: the attention queue as a whole is a setting since the second beta day (below) |
| Run | id, sessionId, startedAt, endedAt?, state, exitCode?, terminationSignal?, stopRequested, failureReason?, leader (pid + start time)?, workingDirectory, cols, rows, cliVersion?, providerSessionRef? (the conversation the run worked in), resumed? (the reference it continued), recording (state, recordedBytes, lostBytes, problem?, changedAt?) |
| SessionEvent | id, sessionId, runId?, sequence, type, occurredAt, receivedAt, source, confidence, taskId?, metadata |
| TaskInterval | id, sessionId, runId, startedEventId, endedEventId?, result?, duration?, reliability. Phase 08: derived from the event log, not stored (`TaskRules`, `SessionTimeline`): a task starts only with a confirmed `taskStarted` from a provider hook and ends with `taskCompleted` (completed / failed), the agent back at its prompt (interrupted), its session or its run ending (ended), or another start (superseded, length unknown). The length measured on the monotonic clock is saved in the end event's metadata (`taskStart`, `taskMs`); without it the length is an estimate from the two dates, and unknown when they go backwards or the run was lost with the app |
| SessionNote | Phase 08, table `sessionNote` (`v4-notes`): id, sessionId (cascade), runId?, taskSequence? (the start event of its task), eventSequence? (the row it was written at), text (≤ 4000 characters, trimmed), createdAt, updatedAt. User data; searched with the titles by `aidesk_matches` (every word, no case or diacritics) |
| TranscriptSegment | (runId, index), sessionId, formatVersion, firstOffset (the run's output offset of its first byte), outputBytes, storedBytes, isClosed, isCompressed, startedAt; the file is `transcripts/<SessionID>/<RunID>/<index>.aidt[.lzfse]`. No checksum: a compressed copy is read back before the raw file goes, and the format detects damage |
| TerminalCheckpoint | Not implemented: SwiftTerm 1.99.0 cannot save or restore its state, so the recording is the only source of a replay (ADR-004, phase 05) |
| ViewPreferences | `WindowLayout` (sidebar and side panel visibility and widths, the split's share; one `setting` row) and `ProjectView` per project (activeSessionId, secondarySessionId, isSplitOpen); the selected project is the one with the newest `lastOpenedAt`. Since phase 06 the tree is the side panel's Files tab, so its visibility is the side panel's; the tab, the editor's height and the open files are not saved |
| OpenDocument | Phase 06, in memory only (`TextDocument`): the key (`DocumentKey`: workspaceId + canonicalPath), the path it was opened from, the format (encoding, line endings), the baseline (`FileVersion`: size, modification time, inode, device; and a `ContentDigest` of the bytes), the buffer (the document's own `NSTextStorage`), editing / dirty / disk state, the selection and scroll position of its last view. Since phase 10 (ADR-013) the unwritten text of a document is kept as an `EditorDraft` file (below); the document itself is still in memory only |
| EditorDraft | Phase 10, a JSON file per document in `<data root>/drafts/` (0700, files 0600, atomic), named by a digest of the workspace and the path: format, workspace, canonicalPath, openedPath, text, the base version (size, modification time, inode, device) and digest the text was based on, savedAt. Not in SQLite (no migration). Written while the buffer differs from the disk (at most every 5 s, at once on a conflict or a failed write), removed when it matches again or the user discards it |

Do not store every PTY chunk as a separate SQLite row; segment the archive. Do not save large file texts and full terminal buffers in `ViewPreferences`. Drafts are separate files since phase 10 (adopted by the user, ADR-013).

## Three independent states

1. Process: `notStarted / starting / running / exited / failed / interrupted / unknown`.
2. Agent: `unknown / idle / working / waitingForInput / taskCompleted / error`. `idle` (added in phase 04) is the agent's own report that it sits at its prompt with nothing to report — it started, or the user interrupted a turn; it is never derived from silence. A known state carries its source, confidence, time and an optional detail (`permission`, `question`, `interrupted`, `ended`).
3. UI / history: `visible / hidden / archived` and `unread / read` as separate flags.

`running` does not mean `working`. `taskCompleted` does not mean `exited`. An archived session may have history and finished runs; archiving a live session is handled by an explicit policy.

## Events

`sessionCreated`, `runStarted`, `inputSubmitted`, `outputObserved`, `taskStarted`, `inputRequired`, `taskCompleted`, `runExited`, `runInterrupted`, `historyOpened`, `providerResumed`, `runtimeReattached`, `titleChanged`, `terminalTitleObserved`, `attentionSignal`, `agentStateReported`, `attentionRead`, `providerSessionChanged`, `cwdReported`, `workspaceUnavailable`. `agentStateReported` (phase 04) is a state report that is not a task boundary: ready, working again after a permission, interrupted, ended (since phase 08 an interruption or an end closes an open task). A failed turn is `taskCompleted` with the state `error`. `providerSessionChanged` (phase 05): the agent reported another session reference of its own (Claude Code after `/clear`, Codex after `/new`); the resume follows the newest (user decision).

Phase 08 fills `inputSubmitted` (source `user`: Return pressed in the run's terminal, never the text, at most one a second; `Session.lastInteractionAt` follows every one) and `outputObserved` (source `runtime`: from the recorder's once-a-second report, the run's first output and then at most one a minute, metadata `bytes` printed since the previous; `Session.lastOutputAt` stays the run's end, as in phase 05: a session row is not rewritten each minute); `historyOpened` gets `from=timeline` when a timeline row opened it. Agent events carry the state they reported (`state`, `detail`), a report the status machine found stale `ignored=stale`, a task's start `task=started`, its end `task=<result>`, `taskStart`, `taskMs`; a run's end the process's measured length `runMs`. `runtimeReattached` is never logged (no reattach, ADR-002); the timeline keeps a separate row kind for it.

Source: `runtime / providerHook / providerStructuredEvent / terminalSignal / user / heuristic`. `terminalSignal` — OSC / BEL sequences received from the engine (`CLI-INTEGRATION.md`, "Terminal signals"). Reliability: `confirmed / inferred / unknown`. Inferred events must not pretend to be exact task boundaries. `outputObserved` is aggregated and not recorded for every character.

## Contracts

- IDs are stable; renaming a project / session does not change the history link.
- Work in the shared folder and in a worktree are different WorkspaceIDs. An open file and a diff are bound to the WorkspaceID and canonicalPath.
- The launch cwd is recorded in the Run; a change of the shell cwd can be tracked through a supported protocol, but is not guessed from an arbitrary prompt.
- The provider session ref is saved only if obtained through a verified mechanism; it is not the app's internal SessionID. For Claude it is generated by the app and passed via `--session-id`; `--fork-session` on resume creates a new ref, which is recorded in the Run.
- The terminal title (`terminalTitle`) is a title suggestion; with `titleSource = user` it does not change `title`.
- UTC ISO8601 or Unix epoch with a defined precision in the DB; do not attach the timezone to a stored date as its only source.
- Do not compute elapsed duration blindly from the wall clock when the clock is changed. Mark an old duration as an estimate if the monotonic measurement was not saved. (Phase 08: task and run lengths are measured on the monotonic clock and saved with their end events; the status machine starts its order again when the wall clock was set back, so the agent's reports are not taken for stale.)
- If the UI says "last output", use lastOutputAt; "last input" — lastInteractionAt. Do not merge them into vague evidence of agent activity.
- A terminal checkpoint must have a version guard. Replaying an incompatible checkpoint must not crash; a fallback to the recording or a message about the limitation is needed.

Phase 04 keeps each run's agent events in memory (the newest 200 per session), with the source's time (`occurredAt`: the hook command's clock or the arrival of a terminal signal) and the app's receive time. Since phase 05 they are stored through `SessionStore.append`: every hook event, and the terminal signals that changed the status or asked for attention (a busy agent's repeated status is not stored again). The runtime logs `sessionCreated`, `runStarted` (pid, the resumed reference), `runExited` (code, or a failed start), `runInterrupted` (signal and whether the user stopped it, a lost run, or "the app ended while the run was live" at the next launch); the user `historyOpened`, `providerResumed`; the hooks `providerSessionChanged` (`previous` and the new reference, phase 05). Sequences are per session and continue after the saved log across restarts. Terminal titles are kept in the session row, not as events.

## Settings rows of phase 16

The tab order (`tabOrder`) and the hidden-until moments (`hiddenUntil`) are JSON rows of the `setting` table, like `attentionQueue`; the project order is the existing `Project.sortOrder`, the Usage island's height and fold are in `WindowLayout` (read with defaults when absent). No schema migration, so nothing needs copying before the first launch (Q38). A rollback to an earlier build ignores these rows. Usage reports are not stored at all.

## Settings rows of phase 21

Four more JSON rows of the `setting` table, read with defaults when absent: `tabGroups` (each project's groups: id, name, colour, whether collapsed, the sessions in order; closed tabs stay in their group, a deleted session leaves it), `notificationHistory` (the last 20 notifications: what the notification showed — its title, which names the reason, and the session's and the project's names —, its time and its session; nothing of the agent's output), `markdownModes` (Code / Split / Preview per opened `.md` path) and `fullAccessSessions` (the Codex sessions started as "Codex — Full Access"). No schema migration (Q38): build 8 opens the same database and ignores the rows; the user still copies the data folder before the first launch, as before every build. Find in Files keeps nothing.

## Settings rows of phase 22

Two more JSON rows of the `setting` table, read with defaults when absent: `projectGroups` (the groups of projects in the user's order, empty ones included; a project's group stays its own `group` column, so a group only projects name — from `projects.json`, ADR-009 — is listed after the saved ones by name, never twice) and `inWork` (the In Work projects in their order and whether that tab is shown; a removed project leaves it). The session history's groups (F42) use phase 21's `tabGroups` row: a closed group's sessions stay in it. The SVG view mode is in `markdownModes`. No schema migration (Q38): build 14 opens the same database and ignores the rows; the user still copies the data folder before the first launch, as before every build.

## Before SQLite

Phase 03 kept only the `Project` entity between launches, in `projects.json` behind `ProjectStore` (ADR-009). Phase 05 imports it once into the `project` table with the same IDs and renames the file to `projects.imported-<UTC time>.json` (step 05.12, `ProjectListImport`).

## Restore (phase 05)

A launch reads the saved state at once (`SessionStore.savedState()`: projects, workspaces, sessions, each session's newest run, the last event sequence of each session, the layout, the project views), never a recording or the event log. Nothing starts. A run saved as `starting` / `running` was live when the app ended: it becomes `unknown` (shown as interrupted, never as running by its old PID) with a `runInterrupted` event, and its recording is reconciled from the files. The attention queue comes back as the last launch left it (the second beta day, F13): the `setting` row `attentionQueue` holds its items as JSON (session, reason, since, whether the user had marked it), rewritten with the next batch after each change; no schema migration, so an earlier AIDesk opens the same database and ignores the row. An item of a session deleted since is left out, a wait for input comes back only as the user's mark under it (its agent ended with that launch), and nothing is notified again. `Session.lastActivityAt` (a stored column) is the newest of creation, output, input, archiving and the session's events.

## SQLite and migrations

Versioned transactional migrations; constraints / indexes by project, last activity, sessionId+sequence. One coordinated write queue; WAL mode is allowed after checking the wrapper and the checkpoint policy. Treat a backup as a consistent snapshot with the WAL, not a single copy of the sqlite file during a write.

Tests: a new DB; upgrade of the previous version; rollback of a failed migration; recovery after an interrupted write; orphan transcript segment reconciliation; a missing history file; Unicode and long paths; reading 1000 sessions without loading all transcripts.

## Deletion and quotas

Deleting a project record must not automatically delete the project sources or a worktree. Deleting a transcript is a separate operation with a clear range. Automatic rotation acts only according to the accepted retention policy; an active recording is not deleted. Deleted history cannot be promised to be restored via provider resume.

Phase 05 (ADR-004): a run records at most 256 MB of output (then a gap record, the loss counted). **Phase 11 (the user's retention, 2026-10-27, ADR-004):** all recordings together at most 2 GB on disk and a finished run's recording kept at most 90 days after the run ended (both settings: 1–20 GB; Never / 30 / 90 / 180 / 365 days); the age limit first, then the oldest finished runs while above the total; a recording run never; the history says which limit removed a recording and when. `transcripts/` is excluded from Time Machine by the folder's own attribute; the database stays in the backup. "Delete Session…" deletes the session's rows and its recordings with their size stated; removing a project from the list deletes its finished sessions and their recordings, never the project's folder.
