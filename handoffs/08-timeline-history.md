# Phase 08 handoff — task timeline, dates and provider resume

Updated: 2026-10-20
Status: DONE
Phase file: [phases/08-timeline-history.md](../phases/08-timeline-history.md)
Phase start commit: 73ccf94 (branch `phase-08`, created from `main` fast-forwarded to `origin/main` 73ccf94, the merge of PR #10 with phase 07)
Last commit: see `git log`
Actual effort: sessions — 1, days — 1 (2026-10-20)

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 08.0 | DONE | 13097c8 | Branch, handoff; STATUS header fixed (it did not name phase 07 DONE and still said "Next ready: 07, 08") |
| 08.1 | DONE | d696905, 72cf171; `SessionTimeline`, `SessionTimelineModel`, `TimelinePanel`; core `TimelineTests`, app `TimelineAppTests` | Rows from the saved log with source and reliability; input (Return) and output reports added to the log |
| 08.2 | DONE | `ActivityTimeFormat.time/zone/day/exact/shortAndFull`; `theSameMomentInTwoZones`, `theHourRepeatedAtTheEndOfDSTIsToldApart`; snapshots | Day headings with date and zone, rows with seconds (zone on a DST day), tooltips with UTC; last output / last input / last task event apart |
| 08.3 | DONE | `TaskRules`, `TaskTracker`, `AgentStateText`; core and app tests; perf-timeline | Start only from a confirmed hook; monotonic; saved `taskMs`; "working · 3m 12s" in the pane header and status bar, visible session only, 1 s (1 min after an hour) |
| 08.4 | DONE | `timelineEventsNeverWriteIntoTheTerminal`; `ReturnKeyObserver` never consumes a key | Alternate screen byte for byte the same |
| 08.5 | DONE | d696905 (`v4-notes`, `aidesk_matches`), 72cf171 (UI, popup); `NotesStoreTests`, `notesAreSavedSearchedAndRestored` | Upgrade of a phase 05 database tested |
| 08.6 | DONE | 537065a; `resumeProblems`, `isFailedResume`, `RunSpan.isFailedResume`; `aRefusedResumeAndAnUnavailableOneSayWhy`; `cli-resume` T11 | Real Claude Code 2.1.304 / Codex 0.163.0: two Claude findings fixed (the reference after `/clear`, `SessionEnd` before a refusal), the request-free Claude test passed |
| 08.7 | DONE | `HistoryFocus`, `TranscriptReader.offset(at:)`, `HistoryPane(focus:)`; app tests, snapshots | History / resume / reattach three row kinds; a click on an ended run's row opens its recording at that moment, a live run's row only selects |
| 08.8 | DONE | `TimelineTests`, `AgentStatusMachineTests.aClockSetBackDoesNotMakeEveryReportStale`, `TestClock` | Zone change, DST, clock jump, stale events, resume unavailable — injected clocks and zones only |
| 08.9 | DONE | lint, core 278, app 219, Debug / Release, snapshots, build-for-testing, `cli-resume`, UI tests 30 + 4 (the user's runs) — `validation/08-timeline-history.md` T01–T12 | The timeline UI tests needed four query fixes (21fef55…6fea9b7); the app was right each time |
| 08.10 | DONE | perf-smoke row 05f6b6b (interleaved A/B with 73ccf94); perf-timeline 5000 and 20 000 events | Two fixes from the measurements (row window, output reports) |
| 08.11 | DONE | T12 (UI tests, the user's runs), T13 ("2 ok, 3 ok, 4 ok, 5 ok") | The Release app from Finder with live Claude Code and Codex, both themes |
| 08.12 | DONE | UX, DATA-MODEL, CLI-INTEGRATION, DESIGN-SYSTEM, ARCHITECTURE, RISKS (Q38–Q40), BUILD, app/AGENTS, report, ACCEPTANCE (A11 for 08, A17, A18, A20, A33), STATUS | |

## Environment

- Dirty files / changes by other authors: none (clean tree at 73ccf94).
- macOS / CPU / RAM: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB; busy with other work during the measurements (load 5–18).
- Xcode / Swift / SDK / scheme: Xcode 26.3 (17C529), Swift 6.2.4, SDK 26.2, swift-format 6.2.3; project `app/AIDesk.xcodeproj`, scheme `AIDesk`.
- Engine / library / CLI versions: SwiftTerm 1.99.0 (2dad6a1), GRDB.swift 7.11.1 (b83108d), ADR-011 pins unchanged; Claude Code 2.1.304, Codex CLI 0.163.0 (T11).

## Implemented

- **Core (`AIDeskCore/Timeline/`, `Model/SessionNote.swift`).** `TaskRules` (what an event means for a task: start only from a confirmed provider hook; completed / failed / interrupted / ended / superseded), `TaskTracker` (the live run's open task on the monotonic clock; the end's metadata `taskStart`, `taskMs`), `MeasuredDuration` (measured / estimated / unknown), `TaskInterval`, `RunSpan` (with `isFailedResume`: a resumed run ending with an error within 30 s before any hook), `SessionTimeline` (rows from the log in sequence order, output reports grouped, notes merged at their time, warnings for stale reports and dates before the row above, the search), `DurationText`, `EventSource.displayName`, `Confidence.displayName`; `ActivityTimeFormat` gained `time`, `zone`, `day`, `startOfDay`, `exact` (with UTC), `shortAndFull`; `TranscriptReader.offset(at:segments:in:)`; `SessionNote`, `NoteID`, `SessionTextMatch`, `TextSearch`.
- **Store.** Migration `v4-notes` (table `sessionNote`, cascade with its session; only a new table), `NoteRow`, `notes(of:)`, `save(_ note:)`, `deleteNote`, `searchSessions(matching:limit:)` through the SQL function `aidesk_matches` (registered on every connection: the app's own matching, so case and diacritics are ignored in any script); `InMemorySessionStore` the same.
- **Status machine fix.** `AgentStatusMachine` starts its order again when a report arrives at an earlier wall time than the last one (the clock was set back); before, every later report was stale for as long as the clock had moved.
- **App.** `SessionItem`: `task` (`TaskTracker`), the run's start / end monotonic instants, `runEndMetadata` (`runMs` and the task's end), output reports (`observeOutput`: the first output, then ≤ 1 a minute; not written into the session), input (`observeInput`: `lastInteractionAt`, ≤ 1 report a second), agent events with `state` / `detail`, a stale one with `ignored=stale`, `agentDescription(withTaskTimeAt:)`, `taskTimeHelp`, `isFailedResume`, `runLength`, `SessionItem.describe(_:lostAtRestart:)`. `AppModel`: `logRunEvent` with the lengths, `outputObserved`, `inputSubmitted`, a `ReturnKeyObserver` on every run's terminal, `timeline` and `historyFocus`, `AppModel+Timeline` (show / hide the timeline, select a row, open a run's history at a moment, notes, `searchTitlesAndNotes`), `addResolvedSession(resuming:)` (tests, measurements). UI: the side panel's **Timeline** tab and View → Show Timeline (`TimelinePanel`: summary, search, the newest 200 rows with "Earlier rows", day headings, rows, details, notes), `AgentStateText` in the pane header and the status bar, `HistoryPane(focus:)` and `RunBanner` (the focused run's facts, "showing the output up to …", Close History / Back to Terminal, the resume problems), the popup finds notes ("Note · …"). `TimelineStyle` (symbols and tokens), `DESIGN-SYSTEM.md` "Timeline".
- **Measurements and tests.** `--perf-timeline`, `Scripts/perf-timeline.sh [events]`; core +22 (278), app +14 (217), `TimelineUITests` (+ Dark), `AttentionUITests` reads the state with its time, snapshots `timeline-*`, `cli-resume` extended (the timeline of the resumed session; a resume of a random conversation ID).
- **Contract changes (as `app/AGENTS.md` asks).** `SessionStore` gained the four note / search methods; `SessionItem.applyAgent(_:messageID:received:eventID:)` takes a `Timestamp` (was `receivedAt: Date`); `AppModel.history(for:run:)`, `loadHistory(… page: .moment(Date))`; `SidePanelTab.timeline` (`--side-panel timeline`).

## Not implemented

- The task time needs hooks: Claude Code with hooks off (terminal signals only) and Codex without hooks show the state without a time, by design.
- The timeline keeps the newest 50 000 events of a session; it reads the whole log in pages of 5000 to get them.
- Search of the timeline runs on the main thread: 17–30 ms for 5000 rows, 63–124 ms for 20 000.
- No timeline row for title changes (titles are kept in the session row, phase 04) and no reattach (ADR-002).
- A refused resume is recognised only for a run started in this launch (the banner) and in the timeline; a restored session does not repeat it in its history banner.

## Decisions

The user's decisions of 2026-10-20 (given with the phase assignment, not asked again):

1. **Where.** The timeline is a separate **Timeline** tab of the side panel (Files, Changes, Session, Timeline) with an item in the View menu. It is the timeline of the shown session, built on `DesignTokens` and the Islands components; a new colour or icon only through `DESIGN-SYSTEM.md` and the token test, in both themes. — Done: no new colour token; the row symbols are documented in `DESIGN-SYSTEM.md` "Timeline" and compared by `TimelineStyleTests`.
2. **Click.** A click on an event of an ended run opens that run's history (read-only, the phase 05 `HistoryPane`) at the page with that moment. For a live run a click only selects the event and shows its details; the PTY stream and the live terminal are not touched. — Done. An event of an earlier ended run while the session's newest run is live also opens that earlier run's history in the pane; the live terminal keeps running behind it (as behind another tab) and Back to Terminal returns to it.
3. **Task duration.** "Working · 3m 12s" in the pane header and the status bar, only after a confirmed start (`UserPromptSubmit` and the like), on the monotonic clock. Without a reliable source there is no time, and it is never shown as zero. At most one update a second, only for the visible session; no timers for hidden sessions or closed projects. — Done; the text keeps the pane header's existing lower-case state words ("working · 3m 12s"), and after an hour it updates once a minute ("1h 02m").

Constraints of the assignment: full date, time and time zone in the timeline and its tooltips, a short form always backed by the exact one, the source and reliability of every event, last output / last input / task events kept apart; time zone, DST, clock jump and stale event tests only through injected clocks and `TimeZone`; nothing inserted into the PTY or the grid; no private CLI transcripts read; notes and their search in SQLite through a GRDB migration compatible with the phase 05 data, tests on temporary databases; real CLIs only through the opt-in `cli-resume` in a fixture folder, at most one short paid request per provider, told to the user before the run; the provider resume of phase 05 kept as it is.

Routine decisions: task intervals are derived from the log, not stored (one source; the measured length travels in the end event's metadata); `outputObserved` at most one a minute and `inputSubmitted` at most one a second (bounded log growth: a busy agent adds about 60 output rows an hour); the timeline lists the newest 200 rows (measured: a SwiftUI list of 5000 rows took 0.5 s to open); a refused resume is said from the exit code, the time (≤ 30 s) and the absence of a hook, never from the CLI's words; the note editor has no Return / Escape shortcuts (they belong to the terminal).

## Checks

`validation/08-timeline-history.md`: T01, T03–T13 PASS (T11 after two fixes, T12 after four test-query fixes); T02 NOT_RUN (no dependency change); the closing check on 25ca6d2 (see the report). perf-smoke row 05f6b6b: RSS 82 MB, descendants 32 MB, CPU 7.05%, switch p95 22.0 ms, 1 renderer — against 47c65c5 RSS +4%, CPU −17%, p95 −29%; against the phase 07 code 73ccf94 run in between p95 +2…+12%. perf-timeline: 5000 events open in ~160 ms, scroll p95 20 ms, search 17–30 ms; 20 000 events see the report; the task time costs 0.6–0.9% of a core while shown, 0 for hidden sessions. Commands:

```sh
cd app
Scripts/lint.sh
Scripts/test.sh core unit
Scripts/build.sh Debug && Scripts/build.sh Release
Scripts/test.sh snapshots            # pictures, opt-in
Scripts/perf-timeline.sh [events]    # timeline and task-time measurements
Scripts/perf-smoke.sh --phase 08 --record
Scripts/test.sh cli-resume           # real CLIs, one short paid turn each, opt-in
Scripts/test.sh ui                   # needs the user's Automation Mode approval
```

## Running and manual checks

Build: `cd /Users/macbook/Sites/aidesk/app && Scripts/build.sh Release`; the app: `app/build/DerivedData/Build/Products/Release/AIDesk.app`. Fixture folders made for this phase (empty): `/private/tmp/aidesk-fixtures/phase-08/proj-claude`, `/private/tmp/aidesk-fixtures/phase-08/proj-codex`.

**Your data.** The phase 08 app upgrades `~/Library/Application Support/dev.aidesk.AIDesk/metadata.sqlite` with the migration `v4-notes` (a new table only; your sessions, runs and events stay as they are). After that an older build (`main` before phase 08) refuses the database ("written by a newer AIDesk") and saves nothing. To keep a copy for an older build, before step 2 quit AIDesk and run `cp -Rp ~/Library/Application\ Support/dev.aidesk.AIDesk ~/Library/Application\ Support/dev.aidesk.AIDesk.before-phase-08`.

1. **UI tests with Automation Mode.** `cd /Users/macbook/Sites/aidesk/app && Scripts/test.sh ui`, approve the system prompt, do not use the Mac meanwhile (about 11 minutes). Expected: "Executed 34 tests, with 0 failures" (the 30 of phases 02–07 and `TimelineUITests` light and dark: the task time counting, the task rows with "hook · confirmed", the day heading with GMT, a live row only selected, a stopped shell's row opening its history and Back to Terminal).
2. **Release from Finder, both themes, live Claude Code and Codex.** `open -R app/build/DerivedData/Build/Products/Release/AIDesk.app`, double-click it. Add both fixture folders as projects. In `proj-claude` start Claude Code (hooks on in Settings, the default), answer its folder trust question, then View → Show Timeline. Send a short prompt that takes a little while (for example "list the files here and then say done"). Expected: the pane header and the status bar say "working · 1s, 2s…" counting once a second; the Timeline shows "Task started · UserPromptSubmit hook · hook · confirmed" under "Tuesday, 20 October 2026 · GMT+3"; the tooltip of a row has the exact time with UTC; after the answer "task finished · took Ns" and a "Task finished" row with "task Ns (measured)". Press Return in the empty prompt once: an "Input · Return pressed" row. Do the same with Codex in `proj-codex`. Switch View → Appearance → Light and Dark: the tab, the rows and the details are readable in both.
3. **A click into the history.** In the Claude session, stop it (Session → Stop Session… → Stop). Click its "Task started" row: the pane shows "History · read-only output of this run … showing the output up to <time>, the selected event" with the output up to your prompt; Later Output shows what followed; Back to Terminal returns. While a session runs, clicking its rows only selects them (the terminal stays as it is).
4. **A note.** Select a task row, press the pencil, write a note, Save Note: the note row appears; ⌘E and search a word of the note: the session is found with "Note · …".
5. Quit and launch again from Finder: the timeline, the task rows with their measured times and the note are still there.

Tell me "ok" for each step, or what differed.

## Next actions

Phase 08 is DONE. The branch `phase-08` is local, not pushed: the user pushes it and opens the PR. Next ready phases: **09** (scale and performance; needs 05–08) and **10** (recovery; needs 05, 08); the recommended order takes 09 first. Carry over: RISKS Q37 / Q40 (timing tests in the full unit run) and Q36 for 09; Q38 (the database upgrade and older builds) for 11; Q39 (re-run `cli-resume` and its request-free Claude test after a CLI update).

## Completion criteria

- [x] Full dates and context are available; example dates are replaced by real events. — T03, T05, T07, T12; the user's live check (T13).
- [x] A task duration is shown only with a reliable source, otherwise explicitly unknown. — T03, T05, T10, T11, T12; the user's live check (T13).
- [x] Resume creates a new Run in the original cwd and is not presented as reattach. — Fixtures (T05); real Claude Code and Codex (T11): the resume a new run in the fixture folder, a history row and a resume row, no reattach; a refused resume said as such.
- [x] The native timeline does not break the TUI. — T05 `timelineEventsNeverWriteIntoTheTerminal`.
