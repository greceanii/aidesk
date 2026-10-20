# Phase 08 handoff — task timeline, dates and provider resume

Updated: 2026-10-20
Status: IN_PROGRESS
Phase file: [phases/08-timeline-history.md](../phases/08-timeline-history.md)
Phase start commit: 73ccf94 (branch `phase-08`, created from `main` fast-forwarded to `origin/main` 73ccf94, the merge of PR #10 with phase 07)
Last commit: see `git log`
Actual effort: sessions — 1, days — 1 (2026-10-20)

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 08.0 | DONE | this commit | Branch, handoff, STATUS header fixed (it did not name phase 07 DONE and still said "Next ready: 07, 08") |
| 08.1 | TODO | | Session timeline from the saved log: creation, runs, input, output, agent events, exit, resume — source and reliability on each entry |
| 08.2 | TODO | | Full date, time and time zone in the timeline and tooltips; short form always with the exact one; last output / last input / task event kept apart |
| 08.3 | TODO | | TaskInterval from confirmed events, elapsed on the monotonic clock, reliability labels; "Working · 3m 12s" in the pane header and the status bar, visible session only, ≤ 1 update a second |
| 08.4 | TODO | | Nothing written into the PTY or the grid; alternate screen byte for byte the same after timeline events |
| 08.5 | TODO | | Notes on a task (GRDB migration v4), search by titles and notes in SQLite |
| 08.6 | TODO | | Provider resume kept (phase 05); clear errors of an unavailable resume; not presented as reattach |
| 08.7 | TODO | | Open history, resume and reattach are distinct timeline events; a click on an event of an ended run opens its history at that moment |
| 08.8 | TODO | | Fixtures: time zone change, DST, clock jump, stale events, resume unavailable (injected clocks and `TimeZone`) |
| 08.9 | TODO | | Checks: lint, core, unit, Debug / Release, snapshots, `cli-resume` (paid, asked first) |
| 08.10 | TODO | | perf-smoke against the phase 07 row; timeline with thousands of events; the duration timer with several agents |
| 08.11 | TODO | | The user's checks (UI tests with Automation Mode, live Claude Code / Codex timeline and duration, click into history, both themes, Finder launch) |
| 08.12 | TODO | | Documents: UX, DATA-MODEL, CLI-INTEGRATION, DESIGN-SYSTEM, ARCHITECTURE, ACCEPTANCE (A11, A17, A18, A20), report, STATUS |

## Environment

- Dirty files / changes by other authors: none (clean tree at 73ccf94).
- macOS / CPU / RAM: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB.
- Xcode / Swift / SDK / scheme: Xcode 26.3 (17C529), Swift 6.2.4, SDK 26.2, swift-format 6.2.3; project `app/AIDesk.xcodeproj`, scheme `AIDesk`.
- Engine / library / CLI versions: SwiftTerm 1.99.0 (2dad6a1), GRDB.swift 7.11.1 (b83108d), ADR-011 pins unchanged.

## Implemented

Nothing yet.

## Not implemented

See the step table.

## Decisions

The user's decisions of 2026-10-20 (given with the phase assignment, not asked again):

1. **Where.** The timeline is a separate **Timeline** tab of the side panel (Files, Changes, Session, Timeline) with an item in the View menu. It is the timeline of the shown session, built on `DesignTokens` and the Islands components; a new colour or icon only through `DESIGN-SYSTEM.md` and the token test, in both themes.
2. **Click.** A click on an event of an ended run opens that run's history (read-only, the phase 05 `HistoryPane`) at the page with that moment. For a live run a click only selects the event and shows its details; the PTY stream and the live terminal are not touched.
3. **Task duration.** "Working · 3m 12s" in the pane header and the status bar, only after a confirmed start (the `UserPromptSubmit` hook and the like), measured on the monotonic clock. Without a reliable source there is no time, and it is never shown as zero. At most one update a second, only for the visible session; no timers for hidden sessions or closed projects.

Constraints of the assignment: full date, time and time zone in the timeline and its tooltips, a short form always backed by the exact one, the source and reliability of every event, last output / last input / task events kept apart; time zone, DST, clock jump and stale event tests only through injected clocks and `TimeZone` (the Mac's clock and zone are never changed); nothing inserted into the PTY or the grid; no private CLI transcripts read (`~/.claude/projects`, `~/.codex/sessions`), only AIDesk's own event log and the phase 05 records; notes and their search in SQLite through a GRDB migration compatible with the user's phase 05 data, tests on temporary databases; real CLIs only through the opt-in `cli-resume` in a fixture folder, at most one short paid request per provider, told to the user before the run; the provider resume of phase 05 is kept as it is.

## Checks

Not run yet.

## Running and manual checks

To be written when the implementation is ready.

## Next actions

08.1.

## Completion criteria

- [ ] Full dates and context are available; example dates are replaced by real events.
- [ ] A task duration is shown only with a reliable source, otherwise explicitly unknown.
- [ ] Resume creates a new Run in the original cwd and is not presented as reattach.
- [ ] The native timeline does not break the TUI.
