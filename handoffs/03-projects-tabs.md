# Phase 03 handoff — projects, horizontal tabs, popup and split

Updated: 2026-10-14
Status: IN_PROGRESS
Phase file: [phases/03-projects-tabs.md](../phases/03-projects-tabs.md)
Phase start commit: 9544b47 (branch `phase-03`, created from `main` fast-forwarded to `origin/main`; PR #4 with phase 02 merged)
Last commit: —
Actual effort: sessions — 1, days — 1

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 03.1 | TODO | | Project sidebar: add / open, name, path, favorite / group |
| 03.2 | TODO | | One horizontal tab row of the selected project |
| 03.3 | TODO | | Arrows / scroll, permanent "All N"; the session chosen in the popup becomes a visible tab |
| 03.4 | TODO | | Popup: virtualized list, search by metadata, status and time with an exact tooltip; filters do not close it |
| 03.5 | TODO | | Keyboard navigation, Escape, click outside, focus restoration, accessibility identifiers |
| 03.6 | TODO | | Hotkeys of the agreed `UX.md` table; Ctrl / Option stay with the terminal |
| 03.7 | TODO | | Active session per ProjectID; switching projects does not touch other runtimes |
| 03.8 | TODO | | Create / rename / close tab / archive / stop per the agreed policy |
| 03.9 | TODO | | Split of two independent sessions; no double ownership of one NSView |
| 03.10 | TODO | | Panel sizes / hiding, minimum window size, light / dark, long names |
| 03.11 | TODO | | Status room in the tab, the popup row and the project (runtime only) |
| 03.12 | TODO | | User decision: the project list persists in JSON behind the store contract; migration step in phase 05 |
| 03.13 | TODO | | Checks: lint, Core / unit tests, builds; UI tests, visual comparison with the mockup and the Finder launch by the user |
| 03.14 | TODO | | perf-smoke on the primary screen, compared with the phase 02 baseline (20%) |

## Environment

- Dirty files / changes by other authors: none (clean working tree at 9544b47).
- macOS / CPU / RAM: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB.
- Xcode / Swift / SDK / scheme: Xcode 26.3 (17C529), Swift 6.2.4, SDK 26.2, swift-format 6.2.3; project `app/AIDesk.xcodeproj`, scheme `AIDesk`.
- Engine / CLI versions: SwiftTerm 1.99.0 (2dad6a1).

## Implemented

—

## Not implemented

—

## Decisions

User answers to the phase questions (given in the phase assignment, 2026-10-14):

1. Hotkeys: the `UX.md` "Hotkeys" table is accepted as is.
2. Close / archive / stop: the `UX.md` "Closing, archiving, stopping" proposal is accepted as is — Cmd+W hides the tab and the process keeps running; a stop is only a menu action with a confirmation.

`UX.md` no longer marks either section as a proposal and records the agreement date.

Deviation from the plan by user decision: the project list (path, name, favorite, group) persists between launches in this phase, in a plain JSON file in `~/Library/Application Support/dev.aidesk.AIDesk/` with atomic writes, behind the store contract, so phase 05 replaces it with SQLite (GRDB) and imports the data. Sessions and history are not saved (phase 05).

## Checks

—

## Running and manual checks

—

## Next actions

Start with 03.12 (the store contract) and 03.1 (the sidebar), then the tab row and the popup.

## Completion criteria

- [ ] The terminals of all projects are available in one window without PhpStorm.
- [ ] Distant sessions are reachable and the selected tab is visible.
- [ ] Switching between projects keeps the processes and the input.
- [ ] The hotkeys and the close policy are agreed with the user and implemented.
- [ ] The desktop layout does not overlap elements at the accepted minimum window size.
