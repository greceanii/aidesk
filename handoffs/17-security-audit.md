# Phase 17 handoff — Security audit

Updated: 2026-11-01
Status: IN_PROGRESS
Phase file: [phases/17-security-audit.md](../phases/17-security-audit.md)
Phase start commit: d425d35
Last commit: see `git log phase-17`
Actual effort: sessions — 1, days — 1

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 17.1 Threat model | IN_PROGRESS | | `SECURITY.md` to be written with the verdicts |
| 17.2 Review by area | IN_PROGRESS | `app/Fixtures/hostile/make-repo.sh` | Git and data at rest looked at with a hostile repository; hook, terminal, files, dependencies in progress |
| 17.3 Findings list agreed with the user | TODO | | The whole list is shown before any fix; each medium is the user's decision |
| 17.4 Fixes | TODO | | Each with a test that fails without it |
| 17.5 Docs, perf-smoke, report | TODO | | |

## Environment

- Dirty files / changes by other authors: none at the start; the tree was clean.
- macOS / CPU / RAM: macOS 15.7.4 24G517, arm64.
- Xcode / Swift / SDK / scheme: as in `app/docs/BUILD.md`.
- Engine / CLI versions: git 2.52.0 (Homebrew). No real CLI run so far.

## Implemented

Nothing in the app yet. The hostile repository fixture: `app/Fixtures/hostile/make-repo.sh`, which only creates it under a temporary folder.

## Not implemented

Everything from 17.3 on.

## Decisions

The user's answers to the phase questions (2026-11-01):

- **Bar:** critical and high are fixed in this phase; medium one by one (the finding, the reproduction and the proposed fix are shown, the user decides); low and info go to `BACKLOG.md` with an estimate.
- **Second look:** only the phase session. No external reviewer and no `/code-review ultra`; the user's usual PR review is the second check.
- **Signature:** the personal beta stays ad hoc (ADR-006). Hardened Runtime and notarization are not turned on; `SECURITY.md` records what they would change (entitlements, PTY, hooks, Instruments / `get-task-allow`) as input for phase 12.
- 17.3: the whole list is shown before fixes, and the session stops for the decision on each medium. Critical and high may be fixed right after the list was shown.
- Branch `phase-17` from `main` fast-forwarded to `origin/main` d425d35; the user pushes and opens the PR.

## Checks

Baseline SHA-256 prefixes at the start: `~/.claude/settings.json` 737ffed598c56ce5; `~/.codex/config.toml` 5e69ab99d4e1eb26; `~/.codex/hooks.json` bfc538d6ce403cca; `~/.gitconfig` 1939f773738d6c42. `~/.claude.json` is rewritten by Claude Code itself, this session included: a fresh baseline right before any real CLI run.

## Running and manual checks

Not yet.

## Next actions

Finish 17.2 (forged hook events, hostile terminal program, symlinks in the editor, dependencies), write `SECURITY.md`, show the findings (17.3).

## Completion criteria

Not met yet.
