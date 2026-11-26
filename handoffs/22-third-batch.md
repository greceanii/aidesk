# Phase 22 handoff — The third batch (1.1.1)

Updated: 2026-11-26
Status: IN_PROGRESS
Phase file: [phases/22-third-batch.md](../phases/22-third-batch.md)
Phase start commit: 309bc42 (the plan of this phase on `plan-22`, over `origin/main` c1e9091 — PR #25 merged: phase 21 DONE)
Last commit: see `git log phase-22`
Actual effort: sessions — 1, days — 1 (from 2026-11-26)

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 22.1 F37 a menu that jumps | TODO | | |
| 22.2 F39 long commands under ▶ | TODO | | |
| 22.3 F41 the Copy Path/Reference freeze | TODO | | |
| 22.4 F42 groups in the session history | TODO | | |
| 22.5 Prototypes F38, F40, F43, F44; both artifacts republished | TODO | | |
| 22.6 F38 image viewer | TODO | | |
| 22.7 F40 project groups in the app | TODO | | |
| 22.8 F43 "Projects / In Work" | TODO | | |
| 22.9 F44 many groups and tabs | TODO | | |
| 22.10 Version 1.1.1, tests, perf-smoke, documents, zip, report | TODO | | |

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

## Checks

## Running and manual checks

## Next actions

22.5 (prototypes) first, so the user can choose while 22.1–22.4 go on.

## Completion criteria
