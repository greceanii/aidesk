# Phase 22 handoff — The third batch (1.1.1)

Updated: 2026-11-27
Status: IN_PROGRESS
Phase file: [phases/22-third-batch.md](../phases/22-third-batch.md)
Phase start commit: 309bc42 (the plan of this phase on `plan-22`, over `origin/main` c1e9091 — PR #25 merged: phase 21 DONE)
Last commit: see `git log phase-22`
Actual effort: sessions — 1, days — 1 (from 2026-11-26)

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 22.1 F37 a menu that jumps | DONE | d3e2873; `PopupSizingTests` (6 with `IslandMenuTests`) | The content had its new size in the panel's old frame until the async resize and was centred there: a shift of half a submenu. Now drawn from the corner kept (`PopupCornerLayout`). The user's look at the build in 22.10 |
| 22.2 F39 long commands under ▶ | DONE | 6beb00f; `SuggestedCommandTests` 18, `SuggestedCommandsTests` 9 (the two new ones failed on the old code) | The click read 4 rows above the cursor (the input 10 at most): a wrapped command lost its `!` and was taken back. Now up to 80 rows; the hint still only near the prompt; typed as `!` then 48-byte pieces 12 ms apart (a long burst is a paste to Claude Code). A real long command in Claude Code: the user's look in 22.10 |
| 22.3 F41 the Copy Path/Reference freeze | SKIPPED | 10ac384; `perf-files.sh --large --git` | Not reproduced here: 108 006 files in a Git repository, a deep file, its folder, the root, by the tree and at the screen edge, with the current and the 1.1.0 popup: 7–33 ms a step, the longest stall 23 ms, no resize loop. Nothing in the menu's code scales with the project. Not reproduced on the work Mac either (the user, 2026-11-27): marked not reproduced by the user's agreement; if it comes back, a `sample` of the freeze (instructions given 2026-11-26) and then a fix. KNOWN-ISSUES in 22.10 |
| 22.4a The sidebar's project icons in one column (the user, 2026-11-26) | DONE | 35cba23 | A project without worktrees had no chevron and its icon sat left; the chevron's place is kept, as in the repository rows. Build passes; the UI tests did not start (the automation permission prompt was cancelled). The user's look in 22.10 |
| 22.4 F42 groups in the session history | DONE | ded7302, 2c3b312 (the test made stable); `TabGroupAppTests` 5 (new: across a restart) | A tab closed alone already kept its group; Close Group ungrouped before archiving — now the sessions stay in it (no chip without an open tab). The History row shows the group's label; Resume puts the tab back while the group exists, else beside the others. No schema change (no Q38 copy needed). Note: sessions made in one second may come back in another order after a restart while no tab was dragged (`createdAt` in seconds, then `rowid`) — seen in the test, not changed |
| 22.5 Prototypes F38, F40, F43, F44; both artifacts republished | IN_PROGRESS | 2b17214, d4f1924 | Chosen (see Decisions). The artifacts: not yet republished (the tools were not available in this session until now) |
| 22.6 F38 image viewer | DONE | a0b5623; core `ImageFilesTests` 7, app `ImageViewerTests` 8, `SnapshotTests/images` (both themes, looked at: as the boards) | Pictures through ImageIO off the main thread (EXIF orientation; over 16 000 px a side or 256 MB decoded a reduced copy of 4 096 px; over a gigapixel refused; broken: Open as Text / Show in Finder); Fit never past 100 %, steps, pinch, Cmd+/-/0 while the picture has the focus; GIF/APNG/WebP first frame, play on a click, stopped when hidden. SVG: Code/Split/Preview (the mode in `MarkdownModes`), drawn by `NSImageView` after `SVGSanitizer` (no script, handler, foreignObject, entities or outside reference; a chip counts them). Found: a view drawn inside an `@Observable` will-set reads the old value — `ImageViewState.show` bumps a second property after. HEIC/TIFF/BMP/ICO only through ImageIO, not one by one in tests. The user's look in 22.10 |
| 22.7 F40 project groups in the app | DONE | 90b20b3; core `ProjectGroupsTests` 5, app `ProjectGroupAppTests` 2 (across a restart), `ProjectListTests`, `ProjectPinTests`; `SnapshotTests/projectGroups` (looked at: as the board) | No schema change: the order (empty groups too) is the setting `projectGroups`; a project's group stays `project.groupName` — no Q38 copy needed. Groups only projects name (projects.json, ADR-009 import) follow the saved ones by name, never twice. Name field inline (Return/Esc/leaving keeps a typed name); group menu; drag a project into any section (Pinned pins, Projects ungroups), drag a group by its header (`SidebarDrop`). A group whose only projects are pinned is deleted without asking. The drags themselves only by the user (UI tests need the Automation approval) — 22.10 |
| 22.8 F43 "Projects / In Work" | DONE | 50a5a5b; core `InWorkTests` 2, app `InWorkAppTests` 2 (list and tab across two restarts, order, Hide Until…, Pinned, a removed project), `ProjectGroupAppTests`, `ProjectListTests`, `ProjectPinTests`; `SnapshotTests/inWork` (looked at: as the board, variant A) | Variant A: ☆ on hover, ★ while in the list, in both tabs; Add to / Remove from In Work in the project menu; ⌃⌘1 / ⌃⌘2. Setting `inWork` (`SavedInWork`), no schema change — no Q38 copy. The star's hover and the drag in the tab only by the user — 22.10 |
| 22.9 F44 many groups and tabs | DONE | c84b6f4; core `TabOverviewTests` 3 (layout, filter, arrows), app `TabOverviewAppTests`, `TabGroupAppTests`; `SnapshotTests/tabOverview` (11 groups, 42 tabs, 7 needing the user; looked at: as E1) | E1 behind the strip button (2×2 grid, before All N), Window menu and a tab's menu, ⇧⌘\. Filter field holds the focus: ↑↓ always, ←→ while it is empty (with text they move the caret), ↩, ⌥↩, ⌘⌫ while empty, Esc; closing without a choice gives the focus back. VoiceOver: cards and rows are buttons with title, group and state; columns are containers named by group. A restored wait for input leaves the queue (as before), so the snapshot uses failed/finished. Keyboard and VoiceOver in the running app only by the user — 22.10 |
| 22.10 Version 1.1.1, tests, perf-smoke, documents, zip, report | IN_PROGRESS | cdb08b9, d79d8af; `validation/22-third-batch.md` | Done: 1.1.1 (15); documents; lint, core 448, unit 423 passed at d79d8af; snapshots; perf-scale `batch3` (Tab Overview's opening 130–180 ms with 44 tabs: over the stall budget, profiled, KNOWN-ISSUES); perf-smoke A/B against c1e9091, no regression, row B3 recorded; zip `AIDesk-beta-d79d8af.zip`. Waiting for the user: UI tests (Automation approval), the look at build 15 (USER-GUIDE), the view on Tab Overview's opening time |

## Environment

- Dirty files / changes by other authors: none at the start. Branch `phase-22` made from `plan-22` (309bc42 = `origin/main` c1e9091 + the plan commit; the user asked for one PR for the plan and the phase together, 2026-11-26). `phase-12` untouched.
- macOS / CPU / RAM: macOS 27.2 (26B123), Apple M2 Pro, 32 GB.
- Xcode / Swift / SDK / scheme: Xcode 27.2 (27B52), Apple Swift 6.4.2; scheme `AIDesk`.
- Engine / CLI versions: SwiftTerm 1.99.0 (2dad6a1); Claude Code 2.1.332, Codex CLI 0.172.0 (`--version`, 2026-11-26).

## Implemented

## Not implemented

See the step table.

## Decisions

The user's decisions of 2026-11-26 (the phase file), not asked again: one phase and version 1.1.1, the defects first; images as `.md` (SVG with Code / Split / Preview); groups of projects made and changed in the app, groups in any order by dragging, no automatic sorting; F43's way to add and remove chosen on the prototypes; F44 from 3–5 variants.

Answers at the start (2026-11-26):

- F39: seen in Claude Code; no example kept — the agent takes long suggested commands from its own fixture recordings and makes longer ones.
- F41: the project is on the user's other (work) Mac, not readable here — reproduced on a large fixture only.

Prototype choices (2026-11-26):

- F38 images and F40 project groups: as drawn on the boards (`Batch3-Images*`, `Batch3-Project-Groups`, `Batch3-Group-Order`).
- F43: variant A (a star on the row adds the project to "In Work"), with more padding left of "In Work" in its segment.
- F44: the strip of today stays as it is; one more button, Tab Overview (⇧⌘\), opens E1: a sheet with "Needs you" on top and the groups in columns (`Batch3-Overview-Button`, `Batch3-Overview-E1`).

## Checks

- 2026-11-27, 22.10: `check.sh` — 1 known flaky failure (`HostileTerminalTests`, passes alone); at d79d8af lint, core 448 and unit 423 all passed. perf-scale `batch3` and perf-smoke A/B: `validation/22-third-batch.md`.
- 2026-11-27, after F38: `Scripts/test.sh core unit` — core 389 passed; unit 415, 3 failed: `HostileTerminalTests` and `AutosaveTests` pass alone (load of the full run, as before), `TabGroupAppTests` F42 failed on its own (sessions made in one millisecond: fixed in 2c3b312, 3 runs passed). `Scripts/lint.sh` clean.

## Running and manual checks

## Next actions

22.5: republish both artifacts once the artifact tools answer (they did not on 2026-11-27 after 22.10; restart Claude Code) — compare first, never force. 22.10: the user's UI test run and look at build 15 (`AIDesk-beta-d79d8af.zip`), then the phase's criteria, DONE, and one PR for the phase (the user opens it). F41: a `sample` only if the user sees it again.

## Completion criteria
