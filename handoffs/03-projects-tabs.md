# Phase 03 handoff — projects, horizontal tabs, popup and split

Updated: 2026-10-14
Status: IN_PROGRESS
Phase file: [phases/03-projects-tabs.md](../phases/03-projects-tabs.md)
Phase start commit: 9544b47 (branch `phase-03`, created from `main` fast-forwarded to `origin/main`; PR #4 with phase 02 merged)
Last commit: 1576f3e (checkpoint before the manual checks; see `git log`)
Actual effort: sessions — 1, days — 1

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 03.1 | DONE | 7af14fc; T02, T03 (`ProjectListTests`, `ProjectSectionTests`) | Sidebar: Add Project (folder chooser, no duplicates), name / rename, path, pin, groups (collapsible), Show in Finder, Remove from List (refused with live sessions, files untouched); the user's look at the real window is T09 / T10 |
| 03.2 | IN_PROGRESS | 7af14fc; T03 (`NavigationTests`), T07 pictures | One non-wrapping row of tabs (status dot, agent mark, title cut short with the full name in the tooltip). Waits for the UI test of one row (T06) |
| 03.3 | IN_PROGRESS | 7af14fc, cf09fbc; T03 | Arrows (page scroll, disabled at the ends), horizontal scroll, permanent "All N"; the chosen session becomes the active tab and is scrolled into view. Waits for T06 (tab 20 inside the strip) |
| 03.4 | IN_PROGRESS | 7af14fc; T02 (`SessionSearchTests`), T03, T07 | Popup with a lazy list, metadata search (title, agent, folder, worktree, project), All / Open / History with counts, state, last runtime event with the exact time in the tooltip; Cmd+K variant with projects. Waits for T06 |
| 03.5 | IN_PROGRESS | 7af14fc; UI tests written | ↑ / ↓ / Return / Escape through the search field's commands, transient popover closes on a click outside, focus stays / goes to the chosen terminal, identifiers on every element. Only the UI tests check it (T06) |
| 03.6 | DONE | 7af14fc; T03 (`HotkeyTests`) | Every row of the agreed table in the real menu exactly once; no shortcut without Command; Ctrl+C / Option+B / Esc / Tab reach the program; Cmd+Shift+U, Cmd+P, Cmd+S reserved for 04 / 06 |
| 03.7 | DONE | 7af14fc, cf09fbc; T03 (`projectAToBToAKeepsRunsAndTheUnfinishedInput`) | Active session and split per ProjectID; switching never starts or stops a run |
| 03.8 | DONE | 7af14fc; T03 (`closeArchiveAndStopFollowThePolicy`, `NavigationTests`) | New (Cmd+T, "+ Session", empty-pane buttons), rename (double click, menus; a manual name beats terminal titles), Cmd+W hides, Archive (live → "Stop and Archive"), Stop / Force Stop with a confirmation and no hotkey, Delete of a finished session |
| 03.9 | DONE | 7af14fc, cf09fbc; T03 (`WindowLayoutTests`, `SplitPaneIndependenceTests`) | Two panes with their own session, header, status, menu and focus mark; the picker excludes the main pane's session; swaps instead of duplicates; per project |
| 03.10 | IN_PROGRESS | 7af14fc, 1576f3e; T07 pictures | Minimum 1000 × 680 (window cannot get smaller), sidebar / side panel hidden with buttons, View menu and Cmd+B, side panel steps aside during a split; light / dark from system colours; long names cut with tooltips. Waits for T06 (no overlap at the minimum) and T09 |
| 03.11 | DONE | 7af14fc; T03 | Runtime-only state in the tab (dot + accessible value), the popup row (state column) and the project row ("N sessions · M running") |
| 03.12 | DONE | 7af14fc, cf09fbc; T02 (`JSONProjectStoreTests`), T03 (`ProjectListTests`); ADR-009 | `ProjectStore` (part of `SessionStore`), `JSONProjectStore` (atomic, versioned, damaged file kept aside), `AppPaths` root = bundle identifier; phase 05 step 05.12 added |
| 03.13 | IN_PROGRESS | T01–T05, T07 PASS | Waits for the user: T06 UI tests (Automation Mode), T09 visual comparison, T10 Finder launch |
| 03.14 | IN_PROGRESS | T08: two runs, not comparable | Needs a run with the Mac idle and the window in front, then the row and the comparison with 70859b4 |

## Environment

- Dirty files / changes by other authors: none (clean working tree at 9544b47).
- macOS / CPU / RAM: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB.
- Xcode / Swift / SDK / scheme: Xcode 26.3 (17C529), Swift 6.2.4, SDK 26.2, swift-format 6.2.3; project `app/AIDesk.xcodeproj`, scheme `AIDesk`.
- Engine / CLI versions: SwiftTerm 1.99.0 (2dad6a1).

## Implemented

- `AIDeskCore`: `Store/ProjectStore.swift` (`ProjectStore`, `InMemoryProjectStore`, `Project.inListOrder`), `Store/JSONProjectStore.swift` (ADR-009), `Navigation/` — `ProjectSection` (pinned → groups → ungrouped), `TabNavigation` (neighbour with wrap, Cmd+N, successor of a closed tab), `SessionSearch` / `SessionScope` / `SessionSearchFields` (metadata search, All / Open / History), `ActivityTimeFormat` (short and full display times with the zone); `AppPaths.projectList`, root = bundle identifier.
- App model: `AppModel` owns `ProjectList` (ordered writes, flushed before Quit) and `ShellState` (panels, popup, focused pane, dialogs); sessions belong to projects and start in the project's folder; `AppModel+Navigation.swift` — selected project, active session per project, split per project, tabs, close / archive / rename, the second pane; `navigationRevision` ends every navigation action (see "Decisions"); `delete` replaces phase 02's `close`; records without a run (`addRecord`) for 1000-record tests; `stopAndArchive`; `MainWindow` (wait for / reopen the window).
- Window (`AIDesk/Shell/`): `ProjectSidebar` (search button for Cmd+K, problem banner, sections, project rows with counts, footer with Add Project), `TabStrip.swift` (`ProjectHeader`, the tab row with arrows, `TabButton`, "All N" with the popover, "+" menu, `StatusDot`), `SessionListPopup` (search field with ↑ / ↓ / Return / Escape, filters, lazy rows, footer), `TerminalDeck` (main and second pane, headers, picker, empty states), `SidePanel` (session facts, runtime counters, diagnostics), `Dialogs` (rename, stop, force stop, archive a live session, delete, project rename / new group / remove); `TerminalHostView` gained the pane role, caption, focus rules and the fixed `dismantleNSView`.
- Commands (`AppCommands`): File (New Session ⌘T, New Shell / Claude Code / Codex Session, Add Project…, Close Tab ⌘W, Close Window ⇧⌘W), Session (⌘E, ⌘K, ⇧⌘] / ⇧⌘[, Tab 1–9, Split ⌘D, Close Split ⇧⌘D, Focus Terminal ⌘J, the session actions), Project (⌥⌘↑ / ⌥⌘↓, Add, Rename, Pin, Move to Group, Show in Finder, Remove), View (Projects, Side Panel ⌘B), Terminal (unchanged); Dock reopen.
- Test support: `LaunchOptions` (`--data-root`, `--fixtures`, `--seed-fixture-sessions`, `--seed-records`, `--window-size`; the unit-test host and perf-smoke keep the list in memory); perf-smoke runs its fixtures as tabs of an in-memory project.
- Tests: core 99 (20 new), app 75 (23 new: `NavigationTests`, `NavigationWithRunsTests`, `WindowLayoutTests`, `SplitPaneIndependenceTests`, `HotkeyTests`, `ProjectListTests`, `SnapshotTests` opt-in), UI 8 (5 new in `TabsUITests`, the 3 launch tests now use their own data directory); `Scripts/test.sh snapshots`.
- Docs: `UX.md` (agreed sections, phase 03 details of the popup, split and hotkeys, minimum size), ADR-009 + `decisions/INDEX.md`, `phases/05-persistence-history.md` (05.12 import, check, criterion), `ARCHITECTURE.md`, `DATA-MODEL.md`, `app/docs/BUILD.md`, `app/AGENTS.md`, `STATUS.md`.

## Not implemented

- Saving sessions, tabs, the active session, the split and panel sizes between launches (phase 05; only the project list is saved, ADR-009).
- Agent statuses, the attention section and badges (04); the file tree in the side panel (06); worktrees in the search fields are supported by the search but no session has one yet (07).
- A relaunch of a finished session as a new run (05 / 08); a record without a run shows "not started".
- Reordering projects by drag; the Globe-key system items of the Edit menu stay as macOS adds them.

## Decisions

User answers to the phase questions (given in the phase assignment, 2026-10-14):

1. Hotkeys: the `UX.md` "Hotkeys" table is accepted as is.
2. Close / archive / stop: the `UX.md` "Closing, archiving, stopping" proposal is accepted as is — Cmd+W hides the tab and the process keeps running; a stop is only a menu action with a confirmation.

`UX.md` no longer marks either section as a proposal and records the agreement date.

Deviation from the plan by user decision: the project list (path, name, favorite, group) persists between launches in this phase, in a plain JSON file in `~/Library/Application Support/dev.aidesk.AIDesk/` with atomic writes, behind the store contract, so phase 05 replaces it with SQLite (GRDB) and imports the data. Sessions and history are not saved (phase 05).

Contract changes (recorded as the assignment asks):

- `SessionStore` now refines the new `ProjectStore`; its `projects()` and `save(_ project:)` moved there and `deleteProject(_:)` is new. No other runtime contract changed: `SessionRuntime`, `TerminalAdapter`, `LaunchProfileResolver`, `ProcessTreeController` are as in phase 02; `PTYSessionRuntime` is unchanged.
- `AppPaths.standard` uses the bundle identifier for the root (`…/Application Support/dev.aidesk.AIDesk/`, the user's path; nothing was stored under the old `…/AIDesk/`), plus `projectList`.
- App level: `AppModel.newSession` takes a project and a pane; `addResolvedSession` takes a project; `close` became `delete` (same rule: never a live session); the welcome terminal is gone (an empty state instead), so a window without sessions has no renderer.

Routine decisions (reversible): Cmd+T repeats the current tab's agent (shell if none); Cmd+W with no tab closes the window; a closed tab returns to its original place; choosing an archived session un-archives it; "Open" = tabs + closed tabs; the popup's time column is the last runtime event with its label; the side panel shows session facts and diagnostics until the tree (06) and is hidden during a split unless Cmd+B shows it; the popup's focus returns to where it was (the terminal after Cmd+E); a project's sessions are deleted with it only when none is live; tab width 96–190 pt; the side panel's runtime counters refresh once a second (the runtime is not observable).

Found SwiftUI behaviour: a view can be updated while an action is half done and then miss the rest of it (stale pane, split not shown). All navigation actions now end with one `navigationRevision` change that every navigation query reads (`WindowLayoutTests.panesFollowEverySwitch`; 2 of 3 failing runs before, 6 of 6 passing after).

## Checks

Report: [validation/03-projects-tabs.md](../validation/03-projects-tabs.md) — T01–T05, T07 PASS; T06, T08, T09, T10 NOT_RUN (wait for the user).

```sh
cd /Users/macbook/Sites/aidesk/app
Scripts/check.sh                    # T01–T04: lint, 99 core + 75 app tests (68 run, 7 opt-in), Debug + Release
Scripts/test.sh snapshots           # T07: pictures in validation/03-projects-tabs/raw/snapshots/
Scripts/test.sh ui                  # T06: needs the Automation Mode approval
Scripts/perf-smoke.sh --phase 03    # T08: with the Mac idle; add --record for the row
```

perf-smoke: no comparable row yet. Run 21:23 (window covered, load 10): RSS 66.7 MB, descendants 32.0 MB, CPU 1.11% (ticker not drawn), switch p95 134.3 ms; an in-process probe under the same load shows the phase 03 window switches as fast as a bare terminal host (p95 75–78 vs 77–82 ms), so the rise is the machine's state.

## Running and manual checks

Waiting for the user (2026-10-14). Old Release instance: pid 57018 (started 17:58, no sessions) is still running from phase 02; quit it before the checks so that the new build is the one tested.

1. **UI tests (T06).** `cd /Users/macbook/Sites/aidesk/app && Scripts/test.sh ui`, approve the Automation Mode prompt (password / Touch ID), then leave the Mac alone for about 4 minutes. Expected: "Executed 8 tests, with 0 failures". The tests use their own temporary data directory and fixture sessions only (`silent.sh`), no CLI.
2. **perf-smoke (T08).** When the Mac can stay idle for 3 minutes with the built-in screen on: `Scripts/perf-smoke.sh --phase 03` (or let the agent run it). The window opens on the primary (built-in) screen; do not cover it.
3. **Finder launch and visual comparison (T09, T10).** `Scripts/build.sh Release`, `open -R build/DerivedData/Build/Products/Release/AIDesk.app`, double-click it in Finder. Add two folders as projects, for example `/private/tmp/aidesk-fixtures/phase-00/proj-a` and `/private/tmp/aidesk-fixtures/phase-00/proj-b` (fixture folders; this writes the real `~/Library/Application Support/dev.aidesk.AIDesk/projects.json`). Pin one, put the other in a group. In one project start a few Shell sessions (Cmd+T) and one Claude Code session. Check against `prototypes/screenshots/main.png` and `sessions-popup.png` (pictures of the build: `validation/03-projects-tabs/raw/snapshots/`): the tab row, "All N" and the popup (search, filters, Escape, click outside, Return), Cmd+W and getting the tab back from the popup, Cmd+D / Cmd+Shift+D, Cmd+Option+↑ / ↓, Cmd+1…9, dark mode (System Settings → Appearance), the smallest window size, a long project / session name. Type something without Enter in a shell, switch projects and back: the text is still there. Quit (it asks about the live sessions), launch again from Finder: the projects, the pin and the group are back; sessions are not (phase 05).

## Next actions

After the user's checks: record T06 / T09 / T10, take the comparable perf-smoke row (`--record`) and compare it with 70859b4 (20%), mark 03.2–03.5, 03.10, 03.13, 03.14, update `ACCEPTANCE.md` (A04 re-check, A05–A07, A09; A08 in-launch part), `STATUS.md`, self-review `git diff 9544b47..HEAD`, final commit "Phase 03: …". The next ready phases after 03: 04 attention (recommended), 05, 06.

## Completion criteria

- [ ] The terminals of all projects are available in one window without PhpStorm.
- [ ] Distant sessions are reachable and the selected tab is visible.
- [ ] Switching between projects keeps the processes and the input.
- [ ] The hotkeys and the close policy are agreed with the user and implemented.
- [ ] The desktop layout does not overlap elements at the accepted minimum window size.
