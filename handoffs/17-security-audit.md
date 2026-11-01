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
| 17.1 Threat model | DONE (awaits agreement) | `SECURITY.md` | The user agrees it at the end |
| 17.2 Review by area | DONE | `SECURITY.md` "Verdict by area"; `app/Fixtures/hostile/`, `Hostile*Tests` | Every area has a verdict that says tried or read |
| 17.3 Findings list agreed with the user | **BLOCKED on the user** | `SECURITY.md` "Findings" | The whole list was shown; decisions wanted on SEC-02, SEC-03, SEC-04, SEC-05 |
| 17.4 Fixes | IN_PROGRESS | SEC-01 fixed, `HostileRepositoryTests` fail without it | The mediums after the decisions; their reproductions are disabled tests in `HostileHookTests`, `HostileHookAppTests`, `HostileLinkTests` |
| 17.5 Docs, perf-smoke, report | TODO | | |

## Environment

- Dirty files / changes by other authors: none at the start; the tree was clean.
- macOS / CPU / RAM: macOS 15.7.4 24G517, arm64.
- Xcode / Swift / SDK / scheme: as in `app/docs/BUILD.md`.
- Engine / CLI versions: git 2.52.0 (Homebrew). No real CLI run so far.

## Implemented

- SEC-01 (high): `GitTool.run` runs `status` and `diff` with the filters of the repository's own configuration turned off through `GIT_CONFIG_*`, the user's global values kept; diff has `--ignore-submodules=dirty`. Limit in `app/docs/KNOWN-ISSUES.md`.
- Hostile fixtures: `app/Fixtures/hostile/make-repo.sh`, `escape-sequences.sh`; both write only under a temporary folder.
- `SECURITY.md`, the low and info findings in `BACKLOG.md` (B05–B12), RISKS Q46.

## Not implemented

The mediums SEC-02 to SEC-05 (the user's decisions); perf-smoke, `validation/17-security-audit.md`, USER-GUIDE, the manual checks. No real CLI was run: SEC-03's launch argument was read in the code.

## Decisions

The user's answers to the phase questions (2026-11-01):

- **Bar:** critical and high are fixed in this phase; medium one by one (the finding, the reproduction and the proposed fix are shown, the user decides); low and info go to `BACKLOG.md` with an estimate.
- **Second look:** only the phase session. No external reviewer and no `/code-review ultra`; the user's usual PR review is the second check.
- **Signature:** the personal beta stays ad hoc (ADR-006). Hardened Runtime and notarization are not turned on; `SECURITY.md` records what they would change (entitlements, PTY, hooks, Instruments / `get-task-allow`) as input for phase 12.
- 17.3: the whole list is shown before fixes, and the session stops for the decision on each medium. Critical and high may be fixed right after the list was shown.
- Branch `phase-17` from `main` fast-forwarded to `origin/main` d425d35; the user pushes and opens the PR.

## Checks

`Scripts/check.sh` PASS (core 374, unit 349 tests, Debug and Release builds) with SEC-01 in; `Scripts/lint.sh` PASS. `verify-dependencies.sh` PASS. Without the fix `HostileRepositoryTests` fail (run on 2026-11-01).

Baseline SHA-256 prefixes at the start: `~/.claude/settings.json` 737ffed598c56ce5; `~/.codex/config.toml` 5e69ab99d4e1eb26; `~/.codex/hooks.json` bfc538d6ce403cca; `~/.gitconfig` 1939f773738d6c42. `~/.claude.json` is rewritten by Claude Code itself, this session included: a fresh baseline right before any real CLI run.

## Running and manual checks

Not yet: Automation Mode UI tests, the `.app` from Finder and the user's look at the build wait for the fixes of the mediums.

## Next actions

The user's decisions on SEC-02, SEC-03, SEC-04, SEC-05. Then enable their tests and fix what was chosen, 17.5, the manual checks, the user's agreement on `SECURITY.md`.

## Completion criteria

Not met yet.
