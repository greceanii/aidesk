# Validation report 03 — projects, horizontal tabs, popup and split

Date / commit: 2026-10-14; phase start 9544b47 (branch `phase-03` from `main` = `origin/main`, PR #4 merged); automated checks on 1576f3e (see `git log`).
Environment: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB, mains power, three screens (built-in Retina XDR 120 Hz × 2, two 1080p); Xcode 26.3 (17C529), SDK 26.2, Swift 6.2.4, swift-format 6.2.3; Debug for the tests, Release for perf-smoke.
Engine: SwiftTerm 1.99.0 (2dad6a1). Real CLIs: not run in this phase (the runtime, the engine and the launch profile are unchanged; see "Not run").
Fixture paths: test-owned temporary directories (`$TMPDIR/aidesk-tests-*`, `$TMPDIR/aidesk-ui-*`), `app/Fixtures/silent.sh`, `ticker.sh`, `keybytes.py`. No test reads or writes the user's `~/Library/Application Support/dev.aidesk.AIDesk/`.
Raw data: `validation/03-projects-tabs/raw/` (outside Git): window pictures (`snapshots/`), perf-smoke JSON (`perf/`).

| ID | Command / steps | Expected result | Actual result | Status |
|---|---|---|---|---|
| T01 | `cd app && Scripts/lint.sh` | No findings; `AIDeskCore` imports no UI framework | "swift format lint: no findings", "layering: AIDeskCore imports no UI framework" | PASS |
| T02 | `Scripts/test.sh core` | Core tests pass, warnings as errors | 99 tests in 19 suites passed (20 new: JSON project store, sidebar sections, tab navigation, session search and filters, display times) | PASS |
| T03 | `Scripts/test.sh unit` | App tests pass | 75 tests in 14 suites: 68 passed, 7 opt-in skipped by design (5 real CLI, 2 window pictures); 6 consecutive full runs passed after the navigation fix (below) | PASS |
| T04 | `Scripts/build.sh Debug`, `Scripts/build.sh Release` (in `Scripts/check.sh`) | Builds without warnings | Both "BUILD SUCCEEDED"; no compiler warnings (only the known `appintentsmetadataprocessor` tool line) | PASS |
| T05 | `xcodebuild build-for-testing` (UI test target) | The UI tests compile | "TEST BUILD SUCCEEDED" | PASS |
| T06 | `Scripts/test.sh ui` with the user's Automation Mode approval | 3 launch tests + 5 tab tests pass | — waits for the user | NOT_RUN |
| T07 | `Scripts/test.sh snapshots` | Pictures of the window for the visual check | 9 PNG in `raw/snapshots/` (light / dark, 1280 × 760 and the minimum 1000 × 680, split, popup of one project and of everything, no project, an empty project); looked at by the agent: no overlap at the minimum size, one tab row, "All 1024", filters with counts, the exact time in the tooltip column | PASS (agent's look; the comparison with the mockup is T09) |
| T08 | `Scripts/perf-smoke.sh --phase 03` | A row comparable with the phase 02 baseline | Two runs, neither comparable (see "Performance"): the first found no window (fixed), the second ran with the window covered and a load average of 10–14 | NOT_RUN (comparable row pending) |
| T09 | Visual comparison of the Release app with `prototypes/` by the user | Layout follows the mockup; light / dark; long names | — waits for the user | NOT_RUN |
| T10 | Release `.app` double-clicked in Finder by the user: projects persist across a relaunch, tabs, popup, split | As in T03 / T06 in the real app | — waits for the user | NOT_RUN |

## Phase checks (phase file "Checks")

| Check | Evidence | Result |
|---|---|---|
| 24+ tabs: one row, the popup shows everything, search, selecting #20, the active one is visible | Unit: `NavigationTests.tabsBelongToTheirProjectAndHotkeysPickThem`, `choosingADistantSessionMakesItTheActiveTab` (24 tabs, #20 closed and chosen from another project → active, tab back in its place). UI: `TabsUITests.testTwentyFourTabsPopupSearchAndDistantChoice` (one row by frame, popup "1024 of 1024", filters, search "session 20", Return, tab 20 selected and inside the strip, terminal "Session 20") | Unit PASS; UI NOT_RUN (T06) |
| Escape / outside / focus, a filter does not close the popup; a UI test by accessibility IDs | UI: `testEscapeAndClickOutsideClosePopup` (Cmd+E, search does not switch, Escape, click on the terminal, Cmd+K with a project result), the filter part of the test above | NOT_RUN (T06) |
| Project A → B → A: SessionID / RunID / input kept, not a single extra CLI start | Unit: `NavigationWithRunsTests.projectAToBToAKeepsRunsAndTheUnfinishedInput` (two interactive shells, 10 round trips through the window: same `RunTerminal`, same leader, `runsStarted` unchanged, 2 live runs, the unfinished `echo kept-input` still on the prompt and runs on Enter). UI: `testProjectSwitchAndCloseTabKeepTheRuns` ("runs started" 24 before and after) | Unit PASS; UI NOT_RUN |
| Split: input / resize / selection of each side independent; 1000 fake records do not create 1000 renderers | Unit: `SplitPaneIndependenceTests` (two shells in two panes: different grids, resizing one leaves the other, input only in the second, Select All in one selects nothing in the other); `WindowLayoutTests.theSplitShowsTwoDifferentTerminalsAndNoMore` (the real `MainWindowView`: two different views, swaps, never one view in two panes, closing the split stops nothing); `aThousandRecordsCreateNoTerminal` (1000 records + 2 runs: ≤ 2 terminals in the window, no record has a terminal); `panesFollowEverySwitch` (100 random switches) | PASS |
| App hotkeys do not intercept Ctrl / Option terminal input | Unit: `HotkeyTests.theAgreedTableIsInTheMenuOnce` (every row of the `UX.md` table in the app's real main menu exactly once; Cmd+Shift+U / Cmd+P reserved and free), `noAppShortcutTakesTerminalKeys` (no menu shortcut without Command except the system's Globe-key items; Stop has none), `terminalKeysReachTheProgram` (Ctrl+C, Option+B, Escape, Tab: the menu does not claim them, `keybytes.py` reads `03 1b 62 1b 09`) | PASS |

Also: `ProjectListTests` (a folder added twice is one project; the list with rename / pin / groups survives a relaunch through `JSONProjectStore`, sessions do not; the last opened project is selected; a damaged list is shown and kept), `NavigationTests` (per-project active session, closing the active tab shows the right one, archive → History, the split never shows one session twice, an empty split starts nothing, a manual name survives terminal titles), `NavigationWithRunsTests.closeArchiveAndStopFollowThePolicy` (Cmd+W keeps the process, Archive refuses a live session, Stop and Archive), `aProjectWithALiveSessionIsNotRemoved`.

## Found and fixed during the checks

- **Stale panes after a switch (SwiftUI).** `WindowLayoutTests` failed now and then when the whole unit suite ran: a pane kept another tab's terminal, or the split did not appear at all, while the model was right. A trace showed the deck rendered with a half-applied action (`active = silent 2`, `second = silent 2`, between two property changes of `activate`) and no render after it. A stress test (`panesFollowEverySwitch`, 300 random switches) failed in 2 of 3 full runs. Fix: every navigation action ends by changing `AppModel.navigationRevision`, which every navigation query reads, so a view that rendered too early is notified again with the final state. After the fix: 6 of 6 full runs passed (commit cf09fbc).
- **`dismantleNSView` not called.** Adding a coordinator to `TerminalHostView` changed the type of `dismantleNSView`'s parameter; the old `coordinator: ()` signature no longer matched the protocol, so a dismantled host kept the terminal view. Fixed before the first commit.
- **A race in a phase 02 test.** `RuntimeTests.inputReachesTheProgramAndTheExitCodeIsKept` read the harness's event list right after the state changed; the events arrive through a stream a moment later. It now waits for them.
- **perf-smoke started before the window existed.** The first phase 03 run found no window and timed out on the first switch. perf-smoke and `--window-size` now wait for the main window and open it through SwiftUI's `openWindow` if it does not come (`MainWindow`); a click on the Dock icon with no window open does the same.

## Performance

### perf-smoke (P-S)

`cd app && Scripts/perf-smoke.sh --phase 03` (Release, launched like Finder). The 30 runs are now tabs of one in-memory project; a switch is a tab activation, so the tab row, the pane header and the side panel update with it.

| Run | Window | Load 1 min | App RSS / footprint, MB | Descendants RSS, MB | App CPU, % | Switch p50 / p95 / max, ms | Renderers | Result |
|---|---|---|---|---|---|---|---|---|
| 21:18 | not found at the start | 9.9 | 45.1 / 34.1 | 32.0 | 1.05 | — | 0 | `switchTimedOut` (fixed: `MainWindow.ensure`) |
| 21:23 (cf09fbc+changes) | Built-in Retina 120 Hz × 2, grid 107 × 38, **not visible** at the start / end of the sample | 10.0 | 66.7 / 98.6 | 32.0 | 1.11 | 86.0 / 134.3 / 328.6 | 1 | not comparable |

Why the second run is not comparable with the baseline (70859b4: 71.5 MB, 8.53%, p95 24.5 ms, window visible, load 5.5): the user was working at the Mac (an IDE, iTerm2, a virtual machine at 17%, Spotlight's `mds_stores` at 86%, `mediaanalysisd` 31%), the window was covered for the whole sample, so the visible ticker was not drawn (hence 1.1% instead of 8.5%), and the load average was about twice the baseline's.

Is the switch time a regression of phase 03? A probe in one process under the same load (Debug, 30 fixture runs, 40 switches each, the same measurement as perf-smoke) compared a bare terminal host with the full phase 03 window: bare p50 / p95 67.8 / 82.1 ms, full 60.7 / 77.8 ms, bare again 63.9 / 77.2 ms, full again 62.1 / 75.3 ms. The new shell adds nothing measurable to a switch; the rise comes from the machine's state. A comparable row needs the conditions of the baseline (the Mac idle, the window in front): pending, see the handoff.

### perf-smoke row

Not recorded yet: the comparable run is waiting for the user (T08).

## Code quality

`swift format lint --strict`: no findings. New compiler warnings: none. Self-review of `git diff 9544b47..HEAD`: see the handoff (final review before the phase commit).

## Not run

- Real CLI smoke (`Scripts/test.sh cli`): the runtime, the engine, the launch profile and the hook points are unchanged in this phase; sessions start through the same resolver with the project's folder as the working directory (`AppModelTests` covers the resolver path with a test home).

## Limitations

- Sessions, tabs, the active session per project, the split and panel sizes live only as long as the app; only the project list is saved (ADR-009; the rest in phase 05).
- "Last runtime event" is the session's creation, start or end; output and input times come with phase 04 / 05.
- Two instances with the same bundle identifier (a Debug and a Release build) share `projects.json`; the last write wins.
- The window pictures are rendered from the views in memory: the terminal's own drawing is not always in them, and a dark window behind the content area is not drawn; they are for the layout only.
