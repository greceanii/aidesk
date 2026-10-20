# Phase 07 handoff — Git, worktrees and diff viewing

Updated: 2026-10-20
Status: IN_PROGRESS
Phase file: [phases/07-git-worktrees.md](../phases/07-git-worktrees.md)
Phase start commit: 5fe194a (branch `phase-07`, created from `main` fast-forwarded to `origin/main` 5fe194a, the merge of PR #9 with phase 06)
Last commit: see `git log`
Actual effort: sessions — 1, days — 1 (2026-10-20)

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 07.1 | TODO | | Git root / linked worktree / no Git; `.git` as a file |
| 07.2 | TODO | | Status and worktree list, safe argv, NUL-separated |
| 07.3 | TODO | | WorkspaceID ↔ cwd, branch, common dir; reconcile without substituting |
| 07.4 | TODO | | Attach / create a worktree, explicit user choice |
| 07.5 | TODO | | Branch exists / occupied, path collisions; no force |
| 07.6 | TODO | | Staged / unstaged / untracked; the diff of one file with limits |
| 07.7 | TODO | | Rename / delete / binary / empty, escaped names, unborn branch |
| 07.8 | TODO | | Header, tree, editor, launch cwd and diff agree; buffers stay |
| 07.9 | TODO | | Debounced refresh of the shown workspace only |
| 07.10 | TODO | | Decision recorded: no commit from the UI; the app never changes the Git state |
| 07.11 | TODO | | Checks: lint, core, unit, Debug / Release, snapshots, UI tests (user) |
| 07.12 | TODO | | perf-smoke row against b8f5a42; perf-git (large repo, refresh rate, closed projects) |
| 07.13 | TODO | | The user's manual checks |
| 07.14 | TODO | | Documents, report, STATUS, ACCEPTANCE, final commit |

## Environment

- Dirty files / changes by other authors: none (clean tree at 5fe194a).
- macOS / CPU / RAM: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB.
- Xcode / Swift / SDK / scheme: Xcode 26.3 (17C529), Swift 6.2.4, SDK 26.2, swift-format 6.2.3; project `app/AIDesk.xcodeproj`, scheme `AIDesk`.
- Git: `/opt/homebrew/bin/git` 2.52.0 (Homebrew), `/usr/bin/git` 2.50.1 (Apple Git-155, the Xcode shim).
- Engine / library / CLI versions: SwiftTerm 1.99.0 (2dad6a1), GRDB.swift 7.11.1 (b83108d), highlighting — ADR-011.

## Implemented

(filled as the steps are done)

## Not implemented

(filled as the steps are done)

## Decisions

- **Question of the phase, answered by the user (2026-10-20): no commit from the UI.** Only the list of changes and the diff; the agents or the user commit in the terminal. Recorded in `PRODUCT.md` (open decision → decided), `RISKS.md` (questions list), `UX.md` and `phases/07-git-worktrees.md` (07.10). The app never changes the Git state (no stage, commit, push, checkout, reset, stash, fetch, gc), except creating or attaching a worktree by the user's explicit action (07.4).
- The user's constraints for this phase (2026-10-20): agents work in the user's repositories at the same time, so every Git read runs without optional locks (`--no-optional-locks`, `GIT_OPTIONAL_LOCKS=0`) and never takes `index.lock`; commands through a safe argv with the absolute path of `git` and without the inherited `GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE` and other Git variables. The diff is built on `DesignTokens`, the Islands components and the phase 06 highlighting (ADR-011); the colours of added, modified and deleted lines are the `DIFF_*` keys of the Islands editor schemes at `intellij-community` `cc8a0a8`, added as a table to `DESIGN-SYSTEM.md` and checked by the token test, both themes. Tests only on temporary fixture repositories; the user's real repositories are read only in the manual check. The manual checks are marked done only after the user confirms. perf-smoke on the same main screen as the phase 06 row (20% threshold), plus a large repository's status and diff, the Git refresh rate while an agent works and no background load from closed projects.

## Checks

(filled at the end of the phase)

## Running and manual checks

(filled when the manual checks are prepared)

## Next actions

Start with 07.1: the Git location probe in `AIDeskCore/Git/`.

## Completion criteria

- [ ] The session / tree / editor / diff show one environment.
- [ ] Create / attach are safe and support paths with Unicode / spaces.
- [ ] Diff viewing does not change the Git state.
- [ ] The service creates no constant load on closed projects.
