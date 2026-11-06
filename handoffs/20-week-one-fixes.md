# Phase 20 handoff — The first week's fixes

Updated: 2026-11-06
Status: DONE
Phase file: [phases/20-week-one-fixes.md](../phases/20-week-one-fixes.md)
Phase start commit: fff2da1 (`origin/main`, the plan of phases 20 and 21; phase 12 not merged yet)
Last commit: see `git log phase-20`
Actual effort: sessions — 1, days — 2

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 20.1 F24 pin / unpin | DONE | `ProjectPinTests` (two tests red before the fix, green after); UI test `ProjectListUITests` (passed in both of the user's runs) | Done; the user's look at build 8, 2026-11-06: all six items of USER-GUIDE "The check of build 8" fine ("вроде все ок") |
| 20.2 F25 worktrees at launch | DONE | `WorktreeLaunchTests` (both red without the change, green with it), `GitLocationTests.theRecordsWithoutGitMatchWhatGitSays`, `Scripts/test.sh perf-worktrees` | Done; the user's look at build 8, 2026-11-06: all six items of USER-GUIDE "The check of build 8" fine ("вроде все ок") |
| 20.3 F27 image paste | DONE | ed63338; `InputTests.anImageFileCopiedInFinderReachesAnAgentAsItsPath` (red without the fix); `Scripts/test.sh cli-paste`: Codex 0 of 5 names before, Claude Code and Codex 5 of 5 after | Done; the user's look at build 8, 2026-11-06: all six items of USER-GUIDE "The check of build 8" fine ("вроде все ок") |
| 20.4 F30 the background working icon | DONE | `AttentionTests.backgroundWorkLastsWhileItsProcessesRun` (red without the fix, green with it); `ProjectPinTests.aWorkingRowKeepsItsRingOutOfSight` (green before and after) | Done; the user's look at build 8, 2026-11-06: all six items of USER-GUIDE "The check of build 8" fine ("вроде все ок") |
| 20.5 F34 the crash | DONE | `PopupSizingTests` (red before, green after); the 2026-11-05 crash's unified log (`raw/crash-0511-unified-log.txt`); RISKS Q49 | Cause found for the second crash and fixed; the first one most likely the same, not confirmed (Q49) |
| 20.6 F35 a new project's highlight | DONE | `ProjectPinTests.aNewProjectsFillFollowsTheSelection` (green before and after: not reproduced); UI test `ProjectListUITests` (a row that changed section is not marked after another is chosen) | Done; the user's look at build 8, 2026-11-06: all six items of USER-GUIDE "The check of build 8" fine ("вроде все ок") |
| 20.7 Tests, perf-smoke, zip, docs, report | DONE | lint, unit 370 PASS, core 342 with 1 failure that `origin/main` has too, Debug and Release builds; perf-smoke A/B (row recorded), perf-store; zip `app/build/AIDesk-beta-085ece0.zip`; UX, USER-GUIDE, KNOWN-ISSUES; [report](../validation/20-week-one-fixes.md) | Done; the user's look at build 8, 2026-11-06: all six items of USER-GUIDE "The check of build 8" fine ("вроде все ок") |

## Environment

- Dirty files / changes by other authors: none at the start; the tree was clean on `phase-12`. Branch `phase-20` made from `origin/main` fff2da1 (`git switch -c phase-20 origin/main --no-track`); `phase-12` untouched.
- macOS / CPU / RAM: macOS 27.2 (26B123), Apple M2 Pro (Mac14,10). Screens: the built-in Retina display (main) and two 1920 × 1080 displays at 1x (PHL 242E1GJ, PHL 271V8).
- Xcode / Swift / SDK / scheme: as in `app/docs/BUILD.md`.
- Engine / CLI versions: recorded at 20.3.
- Global CLI configuration SHA-256 before the phase: `validation/20-week-one-fixes/raw/config-sha-before.txt` (not in Git).

## Implemented

- F24: the project list is one flat `ForEach` of `SidebarLine`s with IDs that name the line, not its place (`ProjectSidebar.swift`). With a `ForEach` per section inside the `LazyVStack`, a row that changed section kept its old values: a pinned project stayed with the folder icon and "Pin" in its menu (the user's screenshots). The row's menu also reads the stored project (`ProjectActions.entries`).
- F34: the popups' content (`IslandPopupPresenter`) is hosted by an `NSHostingController` with `sizingOptions = []`, inside a plain container view, not as the panel's content view; the content reports its size (`IslandPopupContent`) and only the presenter sizes the panel.

- F27: an image file copied in Finder (its file URL, its name as text and its icon's TIFF) is pasted with Cmd+V as its quoted path, as a dropped file is (`ClipboardImage.imageFiles`, `PTYTerminalView.paste`); Claude Code and Codex attach it as an image. The raw image data path (Ctrl+V of a screenshot) is unchanged.
- F25: every project's worktrees are known at launch with no click (`WorktreeLists.follow`): the file system tells whether a project's repository records a linked worktree (`GitRecords.look`: `.git`, its `gitdir:` and `commondir` lines, the `worktrees` folder's names); only then `git rev-parse` and `git worktree list` run (purpose `.look`, no filter, hook or fsmonitor), one project at a time, in the background. One FSEvents stream follows every project's common directory; a change reads again only the projects of that repository; a project without worktrees runs no Git. The folded trees (a project's and a repository's in it) are kept in the store as the setting `foldedTrees` of the existing settings table: no new table, no migration; an earlier build ignores the setting.

- F30: the only timer on "working" was F3's: after a Stop with `background_tasks` > 0 the claim "working in the background" ended 15 minutes (`backgroundSilenceLimit`) after the last report, on the continuous clock, so also when the Mac slept that long, while the background command still ran; the ring then went. Now the claim lasts while the processes the work left run: of the run's tree, those that are not helpers (what ran when the first task started and after each task that finished with nothing in the background — the agent, its shell, MCP or language servers). Each limit they are looked at again (one scan of the process table off the main thread); gone, with no report, the status is unknown as before. A plain long turn has no timer: its row keeps the ring with the project not shown, the window out of sight and after a wake (the test of that is green before and after). `Fixtures/agent-events.sh` gained `hookjson` and `spawn`.

## Not implemented

See the step table.

## Decisions

The user's answers to the phase questions (2026-11-05):

1. F24: "just pinned, the icon did not change and I cannot unpin" with two screenshots: AIMAIL under "Pinned" with the folder icon, its menu saying "Pin".
2. F27: images copied in Finder with Cmd+C from `/Users/macbook/Screenshots/`, pasted with Cmd+V into Claude Code and Codex: the path or text is pasted instead of the image.
3. F35 (asked after the first reproduction attempts failed): the new project's row has the blue fill of a selected row. The user then added two projects, started sorting them, and AIDesk crashed (`crash0511.txt`, build 1.0.0 (7), macOS 27.2): the same crash as F34.

## Checks

Recorded in [the report](../validation/20-week-one-fixes.md). Also:

- F25 cost, `Scripts/test.sh perf-worktrees` (Debug test host, 24 repositories, 8 with two worktrees, a project without worktrees shown), interleaved on / off / on: every tree known 211.5 / 217.6 ms after `loadProjects` with the change (without it, never in 10 s); Git: 8 × (`rev-parse` + `worktree list`) for the 8 repositories with worktrees, none for the 16 without; the main thread's longest stall 4.1 / 3.4 ms (3.0 ms without); app CPU until known 0.19 s; idle 30 s from 10 s after the launch: 0 Git, 0 survey reads, 0 record events, app CPU 0.62 / 0.63% (1.23% without: the test host's noise). An earlier pair measured the idle right after the survey for one variant and 30 s later for the other (0.67 against 0.38%): not comparable, replaced by the aligned window.
- `Scripts/test.sh core`: 342 tests, one failure `TimelineTests.theSameMomentInTwoZones` (`"GMT"` expected for UTC): the same on `origin/main`'s code (run from a `git archive` copy), macOS 27.2's zone name; not this phase's code.

## Running and manual checks

Done by the user: (1) the UI runs (2026-11-05): 31 and 27 of 41, `ProjectListUITests` passed both times; the failed classes fail the same on `origin/main` in a control run (RISKS Q50). (2) The look at build 8 (`AIDesk-beta-085ece0.zip`, launched from Finder, 2026-11-06) by the list in `app/docs/USER-GUIDE.md`, "The check of build 8": Pin/Unpin, worktree trees at launch and folds kept, Finder Cmd+C / Cmd+V into Claude Code and Codex, a background command past 15 min, the highlight of the chosen row only, popups on the external screens — the user: "вроде все ок".

## Next actions

None in this phase. The user pushes `phase-20` and opens the PR. Next ready phase: 21 (needs 15 and 20, both DONE). Open from this phase: RISKS Q49 (the first crash's cause not confirmed), Q50 (XCUITest on macOS 27.2 / Xcode 27.2), the core test `TimelineTests.theSameMomentInTwoZones` failing on macOS 27.2 as on `origin/main`.

## Completion criteria

- F24, F25, F27, F30, F35 fixed and looked at by the user in the build: met — each with a test (F35 not reproduced, fixed with F24), and the user's look at build 8 on 2026-11-06.
- F34: the cause found and fixed, or the most likely cause made safe and recorded with the evidence: met — the second crash's cause found in its log and fixed (`PopupSizingTests`); the first crash most likely the same, not confirmed (RISKS Q49); no crash in the user's look on the external screens.
- No regression in perf-smoke; the user's checks marked done only with the user's confirmation: met — interleaved A/B against `origin/main`, no regression of the code; the checks marked after the user's message of 2026-11-06.
