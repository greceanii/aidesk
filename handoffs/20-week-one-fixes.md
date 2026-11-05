# Phase 20 handoff — The first week's fixes

Updated: 2026-11-05
Status: IN_PROGRESS
Phase file: [phases/20-week-one-fixes.md](../phases/20-week-one-fixes.md)
Phase start commit: fff2da1 (`origin/main`, the plan of phases 20 and 21; phase 12 not merged yet)
Last commit: see `git log phase-20`
Actual effort: sessions — 1, days — 1 (so far)

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 20.1 F24 pin / unpin | IN_PROGRESS | `ProjectPinTests` (two tests red before the fix, green after) | Reproduced and fixed; the UI test and the user's look in the build remain |
| 20.2 F25 worktrees at launch | TODO | | |
| 20.3 F27 image paste | TODO | | |
| 20.4 F30 the background working icon | TODO | | |
| 20.5 F34 the crash | IN_PROGRESS | `PopupSizingTests` (red before, green after); the 2026-11-05 crash's unified log | Cause found in the second crash's log; RISKS entry and the report remain |
| 20.6 F35 a new project's highlight | IN_PROGRESS | `ProjectPinTests.aNewProjectsFillFollowsTheSelection` (green before and after: not reproduced) | Same kind as F24; the user's look in the build decides |
| 20.7 Tests, perf-smoke, zip, docs, report | TODO | | |

## Environment

- Dirty files / changes by other authors: none at the start; the tree was clean on `phase-12`. Branch `phase-20` made from `origin/main` fff2da1 (`git switch -c phase-20 origin/main --no-track`); `phase-12` untouched.
- macOS / CPU / RAM: macOS 27.2 (26B123), Apple M2 Pro (Mac14,10). Screens: the built-in Retina display (main) and two 1920 × 1080 displays at 1x (PHL 242E1GJ, PHL 271V8).
- Xcode / Swift / SDK / scheme: as in `app/docs/BUILD.md`.
- Engine / CLI versions: recorded at 20.3.
- Global CLI configuration SHA-256 before the phase: `validation/20-week-one-fixes/raw/config-sha-before.txt` (not in Git).

## Implemented

- F24: the project list is one flat `ForEach` of `SidebarLine`s with IDs that name the line, not its place (`ProjectSidebar.swift`). With a `ForEach` per section inside the `LazyVStack`, a row that changed section kept its old values: a pinned project stayed with the folder icon and "Pin" in its menu (the user's screenshots). The row's menu also reads the stored project (`ProjectActions.entries`).
- F34: the popups' content (`IslandPopupPresenter`) is hosted by an `NSHostingController` with `sizingOptions = []`, inside a plain container view, not as the panel's content view; the content reports its size (`IslandPopupContent`) and only the presenter sizes the panel.

## Not implemented

See the step table.

## Decisions

The user's answers to the phase questions (2026-11-05):

1. F24: "just pinned, the icon did not change and I cannot unpin" with two screenshots: AIMAIL under "Pinned" with the folder icon, its menu saying "Pin".
2. F27: images copied in Finder with Cmd+C from `/Users/macbook/Screenshots/`, pasted with Cmd+V into Claude Code and Codex: the path or text is pasted instead of the image.
3. F35 (asked after the first reproduction attempts failed): the new project's row has the blue fill of a selected row. The user then added two projects, started sorting them, and AIDesk crashed (`crash0511.txt`, build 1.0.0 (7), macOS 27.2): the same crash as F34.

## Checks

Recorded in [the report](../validation/20-week-one-fixes.md) when the phase closes.

## Running and manual checks

Not yet.

## Next actions

20.2 F25.

## Completion criteria

Not yet assessed.
