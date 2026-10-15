# Validation report 03 — projects, horizontal tabs, popup and split

Date / commit: 2026-10-14; phase start 9544b47 (branch `phase-03` from `main` = `origin/main`, PR #4 merged); automated checks on 1576f3e and repeated on 6333859, UI tests and perf-smoke on 6333859, the user's checks on 0103d8f (2026-10-15) (see `git log`).
Environment: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB, mains power, three screens (built-in Retina XDR 120 Hz × 2, two 1080p); Xcode 26.3 (17C529), SDK 26.2, Swift 6.2.4, swift-format 6.2.3; Debug for the tests, Release for perf-smoke.
Engine: SwiftTerm 1.99.0 (2dad6a1). Real CLIs: not run in this phase (the runtime, the engine and the launch profile are unchanged; see "Not run").
Fixture paths: test-owned temporary directories (`$TMPDIR/aidesk-tests-*`, `$TMPDIR/aidesk-ui-*`), `app/Fixtures/silent.sh`, `ticker.sh`, `keybytes.py`. No test reads or writes the user's `~/Library/Application Support/dev.aidesk.AIDesk/`.
Raw data: `validation/03-projects-tabs/raw/` (outside Git): window pictures (`snapshots/`), perf-smoke and analysis JSON (`perf/`), UI test attachments of the failed runs (`ui-run1/`, `ui-run2/`: hierarchies, screen recordings).

| ID | Command / steps | Expected result | Actual result | Status |
|---|---|---|---|---|
| T01 | `cd app && Scripts/lint.sh` | No findings; `AIDeskCore` imports no UI framework | "swift format lint: no findings", "layering: AIDeskCore imports no UI framework" | PASS |
| T02 | `Scripts/test.sh core` | Core tests pass, warnings as errors | 99 tests in 19 suites passed (20 new: JSON project store, sidebar sections, tab navigation, session search and filters, display times) | PASS |
| T03 | `Scripts/test.sh unit` | App tests pass | 75 tests in 14 suites: 68 passed, 7 opt-in skipped by design (5 real CLI, 2 window pictures); 6 consecutive full runs passed after the navigation fix (below) | PASS |
| T04 | `Scripts/build.sh Debug`, `Scripts/build.sh Release` (in `Scripts/check.sh`) | Builds without warnings | Both "BUILD SUCCEEDED"; no compiler warnings (only the known `appintentsmetadataprocessor` tool line) | PASS |
| T05 | `xcodebuild build-for-testing` (UI test target) | The UI tests compile | "TEST BUILD SUCCEEDED" | PASS |
| T06 | `Scripts/test.sh ui` with the user's Automation Mode approval (2026-10-15, Russian keyboard layout active) | 3 launch tests + 5 tab tests pass | Run 1: 3 passed, 5 failed; run 2: 5 passed, 3 failed (both causes below); run 3 on 6333859: "Executed 8 tests, with 0 failures" (127 s) | PASS |
| T07 | `Scripts/test.sh snapshots` | Pictures of the window for the visual check | 9 PNG in `raw/snapshots/` (light / dark, 1280 × 760 and the minimum 1000 × 680, split, popup of one project and of everything, no project, an empty project); looked at by the agent: no overlap at the minimum size, one tab row, "All 1024", filters with counts, the exact time in the tooltip column | PASS (agent's look; the comparison with the mockup is T09) |
| T08 | `Scripts/perf-smoke.sh --phase 03` and the phase 02 code (9544b47, a temporary worktree) right after it | A row; a change of more than 20% analysed | Row recorded (6333859, window visible, load 8.4): RSS 81.6 MB, CPU 10.17%, switch p95 47.8 ms; RSS and CPU within 20% of 70859b4, the switch analysed and accepted (see "Performance", RISKS Q28) | PASS |
| T09 | Visual comparison of the Release app with `prototypes/` by the user (steps: handoff, "Running and manual checks") | Layout follows the mockup; light / dark; long names | Confirmed by the user on 2026-10-15 ("ok") | PASS |
| T10 | Release `.app` double-clicked in Finder by the user: projects persist across a relaunch, tabs, popup, split, unfinished input across a project switch, Quit | As in T03 / T06 in the real app | Confirmed by the user on 2026-10-15 ("ok"). App log (pid 71988, 07:50): Release build, launch PATH `/usr/bin:/bin:/usr/sbin:/sbin`, cwd `/`, LANG not set (a Finder launch); PATH probe 1.1 s, `claude` and `codex` found; two runs started; "Quit: stopping 2 live runs", both exited with code 0 | PASS |

## Phase checks (phase file "Checks")

| Check | Evidence | Result |
|---|---|---|
| 24+ tabs: one row, the popup shows everything, search, selecting #20, the active one is visible | Unit: `NavigationTests.tabsBelongToTheirProjectAndHotkeysPickThem`, `choosingADistantSessionMakesItTheActiveTab` (24 tabs, #20 closed and chosen from another project → active, tab back in its place). UI: `TabsUITests.testTwentyFourTabsPopupSearchAndDistantChoice` (one row by frame, popup "1024 of 1024", filters, search "20" (typeable under any layout), Return, tab 20 selected and inside the strip, terminal "Session 20") | PASS (unit, UI) |
| Escape / outside / focus, a filter does not close the popup; a UI test by accessibility IDs | UI: `testEscapeAndClickOutsideClosePopup` (Cmd+E, search does not switch, Escape, click on the terminal, Cmd+K with a project result), the filter part of the test above | PASS (UI) |
| Project A → B → A: SessionID / RunID / input kept, not a single extra CLI start | Unit: `NavigationWithRunsTests.projectAToBToAKeepsRunsAndTheUnfinishedInput` (two interactive shells, 10 round trips through the window: same `RunTerminal`, same leader, `runsStarted` unchanged, 2 live runs, the unfinished `echo kept-input` still on the prompt and runs on Enter). UI: `testProjectSwitchAndCloseTabKeepTheRuns` ("runs started" 24 before and after) | PASS (unit, UI) |
| Split: input / resize / selection of each side independent; 1000 fake records do not create 1000 renderers | Unit: `SplitPaneIndependenceTests` (two shells in two panes: different grids, resizing one leaves the other, input only in the second, Select All in one selects nothing in the other); `WindowLayoutTests.theSplitShowsTwoDifferentTerminalsAndNoMore` (the real `MainWindowView`: two different views, swaps, never one view in two panes, closing the split stops nothing); `aThousandRecordsCreateNoTerminal` (1000 records + 2 runs: ≤ 2 terminals in the window, no record has a terminal); `panesFollowEverySwitch` (100 random switches) | PASS |
| App hotkeys do not intercept Ctrl / Option terminal input | Unit: `HotkeyTests.theAgreedTableIsInTheMenuOnce` (every row of the `UX.md` table in the app's real main menu exactly once; Cmd+Shift+U / Cmd+P reserved and free), `noAppShortcutTakesTerminalKeys` (no menu shortcut without Command except the system's Globe-key items; Stop has none), `terminalKeysReachTheProgram` (Ctrl+C, Option+B, Escape, Tab: the menu does not claim them, `keybytes.py` reads `03 1b 62 1b 09`) | PASS |

Also: `ProjectListTests` (a folder added twice is one project; the list with rename / pin / groups survives a relaunch through `JSONProjectStore`, sessions do not; the last opened project is selected; a damaged list is shown and kept), `NavigationTests` (per-project active session, closing the active tab shows the right one, archive → History, the split never shows one session twice, an empty split starts nothing, a manual name survives terminal titles), `NavigationWithRunsTests.closeArchiveAndStopFollowThePolicy` (Cmd+W keeps the process, Archive refuses a live session, Stop and Archive), `aProjectWithALiveSessionIsNotRemoved`.

## Found and fixed during the checks

- **Stale panes after a switch (SwiftUI).** `WindowLayoutTests` failed now and then when the whole unit suite ran: a pane kept another tab's terminal, or the split did not appear at all, while the model was right. A trace showed the deck rendered with a half-applied action (`active = silent 2`, `second = silent 2`, between two property changes of `activate`) and no render after it. A stress test (`panesFollowEverySwitch`, 300 random switches) failed in 2 of 3 full runs. Fix: every navigation action ends by changing `AppModel.navigationRevision`, which every navigation query reads, so a view that rendered too early is notified again with the final state. After the fix: 6 of 6 full runs passed (commit cf09fbc).
- **`dismantleNSView` not called.** Adding a coordinator to `TerminalHostView` changed the type of `dismantleNSView`'s parameter; the old `coordinator: ()` signature no longer matched the protocol, so a dismantled host kept the terminal view. Fixed before the first commit.
- **A race in a phase 02 test.** `RuntimeTests.inputReachesTheProgramAndTheExitCodeIsKept` read the harness's event list right after the state changed; the events arrive through a stream a moment later. It now waits for them.
- **The popup's identifier hid its children's (UI test run 1).** `.accessibilityIdentifier("session-popup")` on the popup's plain stack was given by SwiftUI to every child without its own identifier, so the search field, the filters, the count and the list lost theirs (the hierarchy showed the popup open with every element named `session-popup`). The popup is now an accessibility container (`.accessibilityElement(children: .contain)`), and so is the problem banner.
- **UI tests under the Russian keyboard layout (runs 1 and 2).** The user's active input source was `com.apple.keylayout.Russian`. XCUITest then cannot type Command+letter (Cmd+E / D / W / Q did nothing, while Cmd+Option+arrows worked) and drops Latin letters from `typeText` (the search field got only the "-" of "ui-tabs"). A person typing is not affected: AppKit matches Command shortcuts on the Latin key. The UI tests choose letter commands from the menu (`XCUIApplication.choose`) and search by digits; `HotkeyTests` checks the shortcuts against the menu; the seeded records are named with letters and the test folder has no digits, so "20" finds only "Session 20". The user's input source was not changed.
- **perf-smoke started before the window existed.** The first phase 03 run found no window and timed out on the first switch. perf-smoke and `--window-size` now wait for the main window and open it through SwiftUI's `openWindow` if it does not come (`MainWindow`); a click on the Dock icon with no window open does the same.

## Performance

### perf-smoke (P-S)

`cd app && Scripts/perf-smoke.sh --phase 03` (Release, launched like Finder). The 30 runs are now tabs of one in-memory project; a switch is a tab activation, so the tab row, the pane header and the side panel update with it.

| Run | Code | Window | Load 1 min | App RSS / footprint, MB | Descendants RSS, MB | App CPU, % | Switch p50 / p95 / max, ms | Result |
|---|---|---|---|---|---|---|---|---|
| 10-14 21:18 | 03 | not found at the start | 9.9 | 45.1 / 34.1 | 32.0 | 1.05 | — | `switchTimedOut` (fixed: `MainWindow.ensure`) |
| 10-14 21:23 | 03 | Retina, **covered** for the whole sample | 10.0 | 66.7 / 98.6 | 32.0 | 1.11 | 86.0 / 134.3 / 328.6 | not comparable (the ticker was not drawn) |
| 10-15 07:2x | 03, 6333859 | Retina 120 Hz × 2, visible, grid 107 × 38 | 8.4 | 81.6 / 108 | 32.5 | 10.17 | 33.9 / 47.8 / 52.3 | **recorded row** |
| 10-15 07:2x | 02, 9544b47 (temporary worktree, same script) | Retina 120 Hz × 2, visible, grid 78 × 43 | 17.9 | 71.1 / 86.3 | 32.2 | 9.20 | 23.6 / 34.6 / 38.6 | the reference on the same day |

Against the previous row (70859b4): RSS +14%, descendants +1%, CPU +19% — within 20%; the visible terminal's grid has 21% more cells (the new layout gives it more width), which is what the CPU follows (Q27). Switch p95 +95% (+38% against the phase 02 code run right after) — analysed:

- Short paired runs (10 s warm-up, 5 s sample, 20 switches each): 03 p50 33.1 / 33.0 ms, 02 p50 24.2 / 24.4 ms. The difference is steady at about 9 ms, one frame of the 120 Hz screen.
- A per-switch trace of the deck's renders (temporary build): one render per switch, 0–6 ms after the action, already with the new session; the terminal is attached in that pass, and the rest of the time until the main thread is free is SwiftUI's update, layout and drawing of the window. So no second pass and no stale state (the `navigationRevision` change does not cost a frame).
- Not the cause, by experiment (temporary switches, removed): menus that do not depend on the current session (29.3 / 29.2 vs 32.9 / 29.1 ms p50), no tab-row scroll animation, no side panel, no sidebar — all within the noise of the loaded Mac (load 7–28; a VM, Spotlight indexing and an IDE were running).
- In-process probe (Debug, 10-14): a bare terminal host and the full phase 03 window switch alike.

Accepted for phase 03: the extra frame is the shell updating the tab row, the headers, the side panel and a larger terminal per switch; p95 stays far below the 150 ms target of `PERFORMANCE.md`. Optimization candidates are recorded as RISKS Q28 for phase 09.

### perf-smoke row

Recorded in `validation/perf-smoke.md` (2026-10-15, 03, 6333859), with the comparison in its note.

## Code quality

`swift format lint --strict`: no findings. New compiler warnings: none. Self-review of `git diff 9544b47..HEAD`: done before the final commit (handoff, "Checks"); the temporary analysis code (render trace, experiment switches, the second worktree) is not in the repository.

## Not run

- Real CLI smoke (`Scripts/test.sh cli`): the runtime, the engine, the launch profile and the hook points are unchanged in this phase; sessions start through the same resolver with the project's folder as the working directory (`AppModelTests` covers the resolver path with a test home).

## Limitations

- Sessions, tabs, the active session per project, the split and panel sizes live only as long as the app; only the project list is saved (ADR-009; the rest in phase 05).
- "Last runtime event" is the session's creation, start or end; output and input times come with phase 04 / 05.
- Two instances with the same bundle identifier (a Debug and a Release build) share `projects.json`; the last write wins.
- A profiler run (`xctrace record --launch`) started a Debug copy of the app from Xcode's own DerivedData through LaunchServices; it waited for a window and was ended by the agent (no runs, no leftovers). Not needed for the checks.
- The window pictures are rendered from the views in memory: the terminal's own drawing is not always in them, and a dark window behind the content area is not drawn; they are for the layout only.
