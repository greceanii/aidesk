# Phase 03 handoff — projects, horizontal tabs, popup and split

Updated: 2026-10-15
Status: DONE
Phase file: [phases/03-projects-tabs.md](../phases/03-projects-tabs.md)
Phase start commit: 9544b47 (branch `phase-03`, created from `main` fast-forwarded to `origin/main`; PR #4 with phase 02 merged)
Last commit: the "Phase 03: …" commit after 6333859 (see `git log`); `main` was fast-forwarded to 92cb9fa on the user's request (2026-10-15)
Actual effort: sessions — 1, days — 2

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 03.1 | DONE | 7af14fc; T02, T03 (`ProjectListTests`, `ProjectSectionTests`) | Sidebar: Add Project (folder chooser, no duplicates), name / rename, path, pin, groups (collapsible), Show in Finder, Remove from List (refused with live sessions, files untouched); the user's look at the real window is T09 / T10 |
| 03.2 | DONE | 7af14fc; T03 (`NavigationTests`), T06, T07 pictures | One non-wrapping row of tabs (status dot, agent mark, title cut short with the full name in the tooltip); 24 tabs at one vertical position in the real app |
| 03.3 | DONE | 7af14fc, cf09fbc; T03, T06 | Arrows (page scroll, disabled at the ends), horizontal scroll, permanent "All N"; the chosen session becomes the active tab and is scrolled into view (tab 20 inside the strip) |
| 03.4 | DONE | 7af14fc, 6333859; T02 (`SessionSearchTests`), T03, T06, T07 | Popup with a lazy list, metadata search (title, agent, folder, worktree, project), All / Open / History with counts, state, last runtime event with the exact time in the tooltip; Cmd+K variant with projects |
| 03.5 | DONE | 7af14fc, 6333859; T06 | Return / Escape through the search field's commands (↑ / ↓ too), transient popover closes on a click outside, the search does not switch the session, the chosen terminal is shown; identifiers fixed so the popup's children keep theirs |
| 03.6 | DONE | 7af14fc; T03 (`HotkeyTests`) | Every row of the agreed table in the real menu exactly once; no shortcut without Command; Ctrl+C / Option+B / Esc / Tab reach the program; Cmd+Shift+U, Cmd+P, Cmd+S reserved for 04 / 06 |
| 03.7 | DONE | 7af14fc, cf09fbc; T03 (`projectAToBToAKeepsRunsAndTheUnfinishedInput`) | Active session and split per ProjectID; switching never starts or stops a run |
| 03.8 | DONE | 7af14fc; T03 (`closeArchiveAndStopFollowThePolicy`, `NavigationTests`) | New (Cmd+T, "+ Session", empty-pane buttons), rename (double click, menus; a manual name beats terminal titles), Cmd+W hides, Archive (live → "Stop and Archive"), Stop / Force Stop with a confirmation and no hotkey, Delete of a finished session |
| 03.9 | DONE | 7af14fc, cf09fbc; T03 (`WindowLayoutTests`, `SplitPaneIndependenceTests`) | Two panes with their own session, header, status, menu and focus mark; the picker excludes the main pane's session; swaps instead of duplicates; per project |
| 03.10 | DONE | 7af14fc, 1576f3e; T06 (`testMinimumWindowSizeKeepsThePanelsApart`), T07 pictures | Minimum 1000 × 680 (window cannot get smaller), sidebar / side panel hidden with buttons, View menu and Cmd+B, side panel steps aside during a split; light / dark from system colours; long names cut with tooltips. The user's look is T09 |
| 03.11 | DONE | 7af14fc; T03 | Runtime-only state in the tab (dot + accessible value), the popup row (state column) and the project row ("N sessions · M running") |
| 03.12 | DONE | 7af14fc, cf09fbc; T02 (`JSONProjectStoreTests`), T03 (`ProjectListTests`); ADR-009 | `ProjectStore` (part of `SessionStore`), `JSONProjectStore` (atomic, versioned, damaged file kept aside), `AppPaths` root = bundle identifier; phase 05 step 05.12 added |
| 03.13 | DONE | T01–T10 PASS | T09 visual comparison and T10 Finder launch confirmed by the user on 2026-10-15; the app log shows the Finder launch (pid 71988) |
| 03.14 | DONE | T08; row 6333859 in `validation/perf-smoke.md` | RSS +14%, CPU +19% (grid +21%), switch p95 47.8 ms (+38% against the phase 02 code run right after, +95% against the baseline row): analysed, one more 120 Hz frame of shell drawing per switch, accepted (RISKS Q28) |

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

Report: [validation/03-projects-tabs.md](../validation/03-projects-tabs.md) — T01–T10 PASS (T09, T10 confirmed by the user on 2026-10-15).

```sh
cd /Users/macbook/Sites/aidesk/app
Scripts/check.sh                    # T01–T04: lint, 99 core + 75 app tests (68 run, 7 opt-in), Debug + Release
Scripts/test.sh snapshots           # T07: pictures in validation/03-projects-tabs/raw/snapshots/
Scripts/test.sh ui                  # T06: Automation Mode approval; 8 tests, 0 failures (2026-10-15)
Scripts/perf-smoke.sh --phase 03    # T08: row 6333859 recorded in validation/perf-smoke.md
```

perf-smoke row (6333859, Retina 120 Hz, window visible, load 8.4): app RSS 81.6 MB, descendants 32.5 MB, app CPU 10.17% of a core, switch p95 47.8 ms, 1 renderer. The phase 02 code run right after on the same Mac (temporary worktree at 9544b47, removed): 71.1 MB, 9.2%, p95 34.6 ms. Analysis — the report, "Performance".

Found during the checks (fixed): stale panes after a half-applied navigation action (`navigationRevision`), `dismantleNSView` not called after adding a coordinator, a race in a phase 02 test, perf-smoke not waiting for the window, the popup's identifier hiding its children's. UI tests now work under the user's Russian keyboard layout (letter commands from the menu, digit searches); the input source was not changed.

Side effects: none on the user's data or global configuration. UI tests, unit tests and perf-smoke used their own data directories or memory; `~/Library/Application Support/dev.aidesk.AIDesk/` was not written by any check. No real CLI ran in this phase. The old phase 02 Release instance (pid 57018, no sessions) may have been ended by the UI test runner, which quits running instances of the app before a launch.

## Running and manual checks

The user's checks T09 / T10 (done 2026-10-15, "ok"); repeat them after changes to the shell:

1. `cd /Users/macbook/Sites/aidesk/app && Scripts/build.sh Release && open -R build/DerivedData/Build/Products/Release/AIDesk.app`, then double-click `AIDesk.app` in the Finder window (a real Finder launch).
2. Add two folders as projects: `/private/tmp/aidesk-fixtures/phase-00/proj-a` and `proj-b` (fixture folders; this writes the real `~/Library/Application Support/dev.aidesk.AIDesk/projects.json`). Pin one, move the other into a new group.
3. In one project open several shell tabs (Cmd+T, also with the Russian layout active: the same physical key) and one Claude Code session; rename a tab by double click.
4. Compare with `prototypes/screenshots/main.png` and `sessions-popup.png`: the tab row and "All N", the popup (search, filters, Escape, a click outside, Return), Cmd+W and getting the tab back from the popup, Cmd+D / Cmd+Shift+D, Cmd+Option+↑ / ↓, Cmd+1…9, dark mode, the smallest window, a long project name.
5. Type text without Enter in a shell, switch to the other project and back: the text is still there.
6. Quit (it asks about the live sessions; "Stop and Quit"), launch again from Finder: the projects, the pin and the group are back; the sessions are not (phase 05).


## Next actions

Phase 03 is DONE. The next ready phase is **04 attention** (recommended order; hard dependency 03 met); 05 and 06 are ready too. Carry over: RISKS Q27 / Q28 (drawing and switch cost, phase 09); the reserved hotkey Cmd+Shift+U for 04; the side panel is the place of the tree (06); ADR-009 import in 05.12. `main` is fast-forwarded locally, not pushed: the user pushes and opens the PR.

## Completion criteria

- [x] The terminals of all projects are available in one window without PhpStorm — projects in the sidebar, each with its tabs, Cmd+K over all projects (T03, T06); the user's own use is T10.
- [x] Distant sessions are reachable and the selected tab is visible — popup → session 20 selected and inside the strip (T06), a closed / archived session gets its tab back (T03).
- [x] Switching between projects keeps the processes and the input — same terminal, leader and unfinished input, no new run (T03), "runs started" unchanged in the real app (T06).
- [x] The hotkeys and the close policy are agreed with the user and implemented — agreed 2026-10-14 (`UX.md`), the menu matches the table (T03), Cmd+W / Archive / Stop behaviour (T03, T06).
- [x] The desktop layout does not overlap elements at the accepted minimum window size — 1000 × 680, panels apart (T06), pictures (T07).

The criteria are met by automated checks, and the user confirmed the visual comparison and the Finder launch (T09, T10).
