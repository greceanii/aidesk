# Phase 01 handoff — app structure, build and code quality

Updated: 2026-10-14
Status: IN_PROGRESS
Phase file: [phases/01-foundation.md](../phases/01-foundation.md)
Phase start commit: 0dbcc36 (branch `phase-01`, created from `main` = `origin/main`)
Last commit: —
Actual effort: sessions — 1, days — 1

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 01.1 | IN_PROGRESS | | |
| 01.2 | TODO | | |
| 01.3 | TODO | | |
| 01.4 | TODO | | |
| 01.5 | TODO | | |
| 01.6 | TODO | | |
| 01.7 | TODO | | |
| 01.8 | TODO | | |
| 01.9 | TODO | | |
| 01.10 | TODO | | |
| 01.11 | TODO | | |

## Environment

- Dirty files / changes by other authors: none (clean working tree at 0dbcc36).
- macOS / CPU / RAM: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB.
- Xcode / Swift / SDK / scheme: Xcode 26.3 (17C529), Swift 6.2.4, swift-format 6.2.3; scheme — see 01.9.
- Engine / CLI versions: SwiftTerm 1.99.0 (2dad6a1) per ADR-003; the CLIs are not run in this phase.

## Implemented

—

## Not implemented

—

## Decisions

User assignment for this phase (2026-10-14): work in the local branch `phase-01` from the current `main`, no push (the user pushes and opens the PR); carry over the conditional-GO conditions of phase 00 — SwiftTerm 1.99.0 exact (2dad6a1); confirm ADR-006 (macOS 15.0, arm64 only, no App Sandbox) and move it to accepted, or ask if the build gives a reason to change it; make the runtime interfaces ready for 02.3 (launch profile), 02.6 (Ctrl+letter normalization, file drop) and 02.9 (descendant tree termination, `FD_CLOEXEC`) without implementing them.

## Checks

—

## Running and manual checks

—

## Next actions

01.1.

## Completion criteria

- [ ] A new session can build, lint and test the app from the saved instructions.
- [ ] Tests run and have an actual result.
- [ ] The domain does not depend on the UI; runtime ownership is compatible with ADR-002.
- [ ] No real user data / tokens in the repository; `git status` is clean after the build.
