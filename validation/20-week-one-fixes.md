# Phase 20 — the first week's fixes: validation

Date: 2026-11-05. macOS 27.2 (26B123), Apple M2 Pro (Mac14,10); screens: the built-in Retina display (main) and two 1920 × 1080 displays at 1x. Branch `phase-20` from `origin/main` fff2da1; build `1.0.0 (8)`. Claude Code 2.1.318, Codex 0.166.0. The handoff: [`handoffs/20-week-one-fixes.md`](../handoffs/20-week-one-fixes.md). Raw files stay local in `validation/20-week-one-fixes/raw/` (ignored by Git, as every `raw/`).

## The fixes and their proof

Each fix has a test that fails with the fix turned off and passes with it, unless the row says otherwise.

| Defect | Cause | Fix | Test | With the fix off |
|---|---|---|---|---|
| F24 pin / unpin (the user's screenshots: AIMAIL under "Pinned" with the folder icon, its menu saying "Pin") | The project list was a `LazyVStack` with a `ForEach` per section: a row that moved to another section kept the values of its old place, so the pinned row kept the folder icon and "Pin" | One flat `ForEach` of `SidebarLine`s whose IDs name the line, not its place; the row's menu reads the stored project | `ProjectPinTests.aPinnedRowSaysUnpinAndUnpinsFromItsMenu`, `.aRowFollowsGroupsAndHidingAfterAPin` (the real window content, rows found as a right click finds them); UI test `ProjectListUITests` | Both red: the moved row's menu says "Pin" |
| F25 worktrees only after a click; folds not kept | Only the shown project's worktrees were read (phase 15's rule, "a closed project costs nothing"); the fold state was view state | Every project followed from the launch: `GitRecords.look` (the file system only) tells whether a repository records a linked worktree, and only then `git rev-parse` and `git worktree list` run (`.look`: no filter, hook or fsmonitor; SEC-01), one project at a time, in the background; one FSEvents stream over every project's common directory; a change reads only that repository's projects. Folds kept as the setting `foldedTrees` of the store's settings table (no new table, no migration) | `WorktreeLaunchTests.everyProjectsWorktreesAreKnownAtLaunchWithoutAClick` (a relaunch on SQLite: the tree of a project not shown, Git counted per subcommand, an outside `git worktree add` followed, a repository without worktrees runs no Git), `.aFoldedTreeStaysFoldedAfterARestart`; `GitLocationTests.theRecordsWithoutGitMatchWhatGitSays` | Both red (7 issues); the existing `aProjectNotShownReadsNothing` became `aProjectNotShownFollowsItsRecordsInTheBackground` |
| F27 an image file copied in Finder (⌘C in `~/Screenshots`) did not paste as an image | Finder's Copy puts the file's URL, its name as text and its icon's TIFF on the clipboard; ⌘V pasted the name as text. Codex got the name (0 of 5 names attached); Claude Code showed `[Image #N]` for all five, most likely reading the icon's TIFF from the clipboard, not the screenshot | When every item on the clipboard is an existing image file, ⌘V in an agent's terminal pastes their quoted paths, as a drop does (`ClipboardImage.imageFiles`, `DroppedFiles.text`); the image-only ⌘V (⌃V to the CLI) and text paste unchanged | `InputTests.anImageFileCopiedInFinderReachesAnAgentAsItsPath`, `.otherFinderCopiesKeepTheirPaste`; `Scripts/test.sh cli-paste` (new) with the real CLIs, five names (plain, a space, the Russian screenshot name with an em dash, U+00A0, U+202F) | Unit test red. Real CLIs before: Codex 0 of 5; after: Claude Code 5 of 5, Codex 5 of 5, each prompt cleared with ⌃C, **no request sent**; the user's clipboard saved and given back. No temporary image files were needed (the CLIs read the user's own file) |
| F30 the working ring went while an agent worked long in the background | The only timer on "working": after a Stop with `background_tasks` > 0 (F3), "working in the background" ended 15 min (`backgroundSilenceLimit`) after the last report, on the continuous clock — a Mac asleep that long counted too — while the background command still ran | The claim lasts while the processes the work left run: of the run's tree, those not known as helpers (what ran when the first task started and after each task that finished with nothing in the background). Looked at again every limit, off the main thread; gone with no report → unknown, as before | `AttentionTests.backgroundWorkLastsWhileItsProcessesRun` (a fixture agent with hooks: a helper before the first task, a background `sleep 3`, the limit at 0.3 s); `ProjectPinTests.aWorkingRowKeepsItsRingOutOfSight` (the other reading: a long plain turn in a project not shown, the window ordered out, a wake) | Red: unknown after 0.3 s while the command ran. The second test is green before and after: a plain turn has no timer |
| F34 the crash (2026-11-03, build 5; again 2026-11-05, build 7) | AppKit's `_postWindowNeedsUpdateConstraints` exception; the second crash's unified log names an `IslandPopupPanel` of 495 × 413 on the left 1x screen. Two sizers changed the panel in one layout: the `NSHostingView` as its content view (size constraints, `windowDidLayout` resizing the window from its bottom-left corner) and the presenter | The popup's content is hosted by an `NSHostingController` with `sizingOptions = []` inside a plain container view and reports its size; the presenter alone sizes the panel | `PopupSizingTests.onlyThePresenterResizesThePanel` (sizes that are not whole pixels; every frame the panel takes keeps the presenter's corner) | Red: frames not from the presenter. The exception itself was not reproduced; the first crash (no log) most likely the same, not confirmed: RISKS Q49 |
| F35 a newly added project stayed filled blue | Not reproduced by a test; the same kind as F24 (a row keeping the values of its old place, here `isSelected` after the new project was sorted into a section) and fixed by the same change | — | `ProjectPinTests.aNewProjectsFillFollowsTheSelection` (pixels of each row); UI test `ProjectListUITests` (a row that changed section is not marked after another is chosen) | Green before and after: not reproduced. The user's look in the build decides |

## F25's cost

`Scripts/test.sh perf-worktrees` (new, `WorktreeSurveyCostTests`): 24 temporary repositories saved as projects, 8 with two worktrees, a project without worktrees shown; a launch on that database in the Debug test host. Interleaved with the survey turned off.

| Run | All trees known | Git processes | Main thread's longest stall | App CPU until known | Idle 30 s, from 10 s after launch |
|---|---|---|---|---|---|
| on | 211.5 ms | `rev-parse` 11, `worktree` 9, `status` 1, `config` 1 | 4.1 ms | 0.191 s | 0 Git, 0 record events, CPU 0.62% |
| off | not in 10 s | `rev-parse` 3, `worktree` 1, `status` 1, `config` 1 | 3.0 ms | 0.787 s (10 s of waiting) | 0 Git, 0 record events, CPU 1.23% |
| on | 217.6 ms | as above | 3.4 ms | 0.187 s | 0 Git, 0 record events, CPU 0.63% |

The survey adds 16 Git processes for the 8 repositories with worktrees (one `rev-parse`, one `worktree list` each) and none for the 16 without; nothing in idle. An earlier pair measured the idle right after the survey for one variant and 30 s later for the other (0.67 against 0.38%): not comparable, replaced by the aligned window above.

## Perf-smoke

Interleaved A/B, profile v2, the built-in Retina display 120 Hz (main), the same screen as the last row (phase 17). The Mac was busy (other sessions; load up to 58 during the unit tests, 4.5–8 during the runs). A is fff2da1 (`origin/main`, the code before phase 20, built from a `git archive` copy), B is 085ece0. JSON in `raw/perf/`.

| Run | Load | Visible | Footprint MB | Idle CPU % | Switch p50 / p95 ms | 5 busy agents, CPU during % |
|---|---|---|---|---|---|---|
| B1 | 6.58 | yes | 145.3 | 10.65 | 35.9 / 44.0 | 6.86 |
| A1 | 5.06 | yes | 142.4 | 10.17 | 36.8 / 43.7 | 7.59 |
| B2 | 5.51 | yes | 137.7 | 11.41 | 39.5 / 47.3 | 6.64 |
| A2 | 18.09 | **no** (dropped) | 100.6 | 1.13 | 161.4 / 6823.1 | — |
| B3 | 7.96 | yes | 138.3 | 11.19 | 27.5 / 33.4 | 8.75 |
| A3 | 4.77 | yes | 135.4 | 10.10 | 28.0 / 32.3 | 5.66 |
| B4 | 4.46 | yes | 137.9 | 11.69 | 41.5 / 49.0 | 6.74 |
| A4 | 4.51 | yes | 137.5 | 11.02 | 36.0 / 45.1 | 6.37 |

**Verdict: no regression of this phase's code.** Against the phase 17 row (89ce9ec) the recorded B4 is over the threshold in CPU (11.69 against 9.28%, +26%), with footprint +17% and p95 +13.6 ms (under 17 ms); but the code before phase 20 measured the same in the same hour (135.4–142.4 MB, 10.1–11.0%): the heavier state phases 16–17 saw. Pair by pair B against A: footprint +0.4 to +2.9 MB, idle CPU +0.48 / +1.09 / +0.67 points (+5 / +11 / +6%), p95 +0.3 / +1.1 / +3.9 ms; busy agents within the noise. The small idle CPU difference is within the threshold and not attributed. The row is recorded in `validation/perf-smoke.md`.

**Launch** (`Scripts/perf-store.sh`, 50 projects and 1000 sessions, 3 launches each, right after the A/B at load about 3.5): process start → restored and window drawn B 447.7–458.7 ms, A 439.1–491.1 ms; an empty database B 389.6–409.6 ms, A 385.9–404.6 ms. No regression. (Phase 09 measured 282–303 ms on macOS 15; both builds are slower on this macOS alike.)

## The build

`app/build/AIDesk-beta-085ece0.zip`, build 1.0.0 (8), 8 563 210 bytes, SHA-256 `bdf58c1def0d96a05c29782bf62644adf76b11d6f94e0547c755d9b3fb6966cd`; `ditto -c -k --norsrc --noextattr --keepParent`; `codesign --verify --deep --strict` passes on the app and on a copy unpacked with `ditto -x -k` (ad-hoc signature, as the earlier beta zips). The database: build 8 adds the setting `foldedTrees` to the existing settings table — no new table, no migration, no new schema version, so build 7 and older still open it; copying the data folder before the first launch is still advised (`USER-GUIDE.md`, "Before a new build").

## Checks

| Check | Result |
|---|---|
| `Scripts/lint.sh` | No findings; layering and design tokens clean |
| `Scripts/test.sh unit` | 370 tests in 65 suites passed (load 34–45). The run before failed 2: `HostileTerminalTests.nothingAProgramPrintsComesBackAsInputOrReachesTheClipboard` (RISKS Q48, load 46–58) and the new F30 test, whose silence check could come before the look at the run's tree on that load — fixed (eb5339f: the check waits for the look), then 3 of 3 runs of its suite and the full run passed |
| `Scripts/test.sh core` | 342 tests, 1 failure: `TimelineTests.theSameMomentInTwoZones` expects the zone name `"GMT"` for UTC. The same failure on `origin/main`'s code (a `git archive` copy built apart): macOS 27.2's name, not this phase |
| `Scripts/build.sh Debug` and `Release` | Succeeded, no warnings |
| UI tests (`Scripts/test.sh ui`, with `ProjectListUITests` new) | The user's two full runs (2026-11-05, ad12bd8 and 87d6ad6): **31 of 41** and **27 of 41**; `ProjectListUITests` (F24 and F35 with a real right click) **passed both times**. The failures — drags (`IslandsUITests` gaps and top bar, `ReorderUITests`), typing into the popup's search ("no keyboard focus"), elements at x 100098 / 51560 / −48122 ("not hittable", "Unable to find hit point": `TabsUITests`, `TimelineUITests`, `ui-hostile`) — changed between the runs. **Control run** (`raw/ui-ab/`, the user's run 2026-11-06, the user's AIDesk closed, light theme, A = `origin/main` fff2da1 built from a `git archive` copy, B = 87d6ad6, interleaved per class): Islands A 3 of 4 failed, B 3 of 4 (the same three); Reorder A 1 of 2, B 1 of 2 (the same); Tabs A 4 of 5, B 4 of 5 (the same four); Timeline A 2 of 2, B 2 of 2. **Identical in A and B: not this phase's code** — XCUITest on this macOS 27.2 / Xcode 27.2, RISKS Q50. Ruled out on the way: the window across two side screens (a placement change tried at 87d6ad6, the same failures on the built-in screen, taken back) and the user's running AIDesk. The popup's focus after F34 checked apart: `PopupSizingTests.thePopupsSearchFieldHasTheFocus` (new) passes |
| Global configuration | SHA-256 before and after: `~/.claude/settings.json`, `~/.codex/config.toml`, `~/.codex/hooks.json`, `~/.gitconfig` the same. `~/.claude.json` changed: Claude Code rewrites it itself, this session runs in it, and `cli-paste` started the real Claude Code in the fixture folder |
| The user's data | Not read or written by any test: the tests use temporary data folders and in-memory or temporary SQLite stores |

## The user's look at build 8

2026-11-06, `AIDesk-beta-085ece0.zip` launched from Finder, by the list in `app/docs/USER-GUIDE.md`, "The check of build 8": F24 Pin / Unpin from the row's menu; F25 the worktree trees known at launch and a folded tree folded after a restart; F27 an image copied in Finder with Cmd+C and pasted with Cmd+V into Claude Code and Codex; F30 a background command past 15 minutes; F35 only the chosen row filled; F34 popups (menus with submenus, the branch popup, search) on the external 1x screens. The user: "вроде все ок" (all fine). Not checked by the user here: whether the first crash (2026-11-03) had the same cause (RISKS Q49); a rare crash not seen in a short look proves little, and if it comes back its window is read from the unified log first.

**Phase 20 DONE.**
