# Phase 07 — Git, worktrees and diff viewing

Effort: 2–3 days. Status — `../STATUS.md`. General workflow — `../START-HERE.md`.

## Goal

Several agents work in a shared folder or in separate worktrees; Git and files always show the selected environment.

## Dependencies

Hard: 06 (the tree and the editor agree with the workspace).

## Questions for the user before starting

1. Is a commit from the AIDesk interface needed? In the PhpStorm workflow the Commit panel is open (`references/phpstorm-workflow.jpg`). Proposal for the MVP: diff viewing only, the agents or the user commit in the terminal; a commit from the UI is a separate change of scope.
   **Answer (user, 2026-10-20): no commit from the UI.** Only the list of changes and the diff; the agents or the user commit in the terminal.

## Inputs

- [PRODUCT.md](../PRODUCT.md)
- [UX.md](../UX.md)
- [DESIGN-SYSTEM.md](../DESIGN-SYSTEM.md)
- [ARCHITECTURE.md](../ARCHITECTURE.md)
- [DATA-MODEL.md](../DATA-MODEL.md)
- [TESTING.md](../TESTING.md)
- [SOURCES.md](../SOURCES.md)

## Steps

- **07.1** Detect a regular Git root, a linked worktree and the absence of Git; `.git` can be a file, not only a folder.
- **07.2** Machine-readable status and worktree list via a safe argv, with NUL-separated paths where Git supports it.
- **07.3** Link the WorkspaceID to the real cwd, branch / common Git dir; reconcile external changes without substituting the session.
- **07.4** Attach an existing worktree and create a new one from a branch / base / path explicitly chosen by the user.
- **07.5** Check that the branch exists, whether the branch is occupied by another worktree and path collisions; no force checkout / remove.
- **07.6** Staged / unstaged / untracked separately; loading the diff of the selected file with a limit on large data.
- **07.7** Rename / delete / binary / empty diff, escaped filenames and a repository without commits.
- **07.8** Keep the header, the tree, the editor, the terminal launch cwd and the diff consistent when the workspace changes; do not carry dirty buffers over.
- **07.9** Debounced Git refresh for the active environment; do not run status for all projects every second.
- **07.10** Document that diff viewing does not do stage / commit / push; deleting a worktree is not part of the base UI function. If the user chose a commit from the UI — a separate step with an ADR. **Decided 2026-10-20: no commit from the UI.** The app never changes the Git state — no stage, commit, push, checkout, reset, stash, fetch, gc — except creating or attaching a worktree by the user's explicit action (07.4). Every read runs without optional locks (`--no-optional-locks`, `GIT_OPTIONAL_LOCKS=0`), so a refresh never takes `index.lock` from the agents working in the same repository; commands run through a safe argv with the absolute path of `git` and none of the inherited `GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE` and other Git variables.

## Checks

- A temporary repo with a shared folder and two worktrees: changes / files are told apart correctly.
- Staged / unstaged / untracked / rename / delete / binary / unborn branch fixtures.
- Create collision / branch occupied / missing Git / missing path: no destructive fallback.
- A worktree deleted externally: a clear unavailable state; the process / buffer is not silently rebound.

## Outputs

- GitService and workspace integration
- Worktree create / attach and a read-only diff UI
- Git fixtures and contract tests
- `validation/07-git-worktrees.md` and the handoff

## Completion criteria

- [ ] The session / tree / editor / diff show one environment.
- [ ] Create / attach are safe and support paths with Unicode / spaces.
- [ ] Diff viewing does not change the Git state.
- [ ] The service creates no constant load on closed projects.

Related criteria: A12, A15, A16.

## Out of scope

- Stage / commit / push / merge / deploy and force removal of a worktree (except an agreed commit from the UI).
- Automatic resolution of the user's Git conflicts.
