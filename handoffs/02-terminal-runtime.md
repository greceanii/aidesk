# Phase 02 handoff — PTY, terminal engine, processes and perf-smoke

Updated: 2026-10-14
Status: IN_PROGRESS
Phase file: [phases/02-terminal-runtime.md](../phases/02-terminal-runtime.md)
Phase start commit: bff47fd (branch `phase-02`, created from `main` fast-forwarded to `origin/main`; PR #3 with phase 01 merged)
Last commit: —
Actual effort: sessions — 1, days — 1

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 02.1 | TODO | | Spike solution into SessionRuntime / TerminalAdapter without global state |
| 02.2 | TODO | | Launch with cwd / argv / profile, process groups, stdin/stdout, resize, exit |
| 02.3 | TODO | | LaunchProfileResolver: PATH from the login shell, LANG, absolute CLI paths, env cleanup |
| 02.4 | TODO | | AIDESK_SESSION_ID / AIDESK_RUN_ID, TERM / TERM_PROGRAM, Claude `--session-id` |
| 02.5 | TODO | | Bounded I/O, hidden PTYs drained, ANSI state, attach / detach of one renderer |
| 02.6 | TODO | | Keyboard / paste matrix, Ctrl+letter normalizer, file drop, Option as Meta |
| 02.7 | TODO | | UI on the MainActor, parsing and file I/O off the UI thread |
| 02.8 | TODO | | Stable SessionID / RunID, re-attach creates no run |
| 02.9 | TODO | | Graceful / forced stop, ProcessTreeController, reaping, FD_CLOEXEC |
| 02.10 | TODO | | Runtime suitable for ADR-002, Quit confirmation, no helper |
| 02.11 | TODO | | Unfinished input and the grid survive switching; alternate screen |
| 02.12 | TODO | | Run states exited / interrupted / failed without agent conclusions |
| 02.13 | TODO | | `app/Scripts/perf-smoke.sh`, first row of `validation/perf-smoke.md` |

## Environment

- Dirty files / changes by other authors: none (clean working tree at bff47fd).
- macOS / CPU / RAM: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB.
- Xcode / Swift / SDK / scheme: Xcode 26.3 (17C529), Swift 6.2.4, SDK 26.2; project `app/AIDesk.xcodeproj`, scheme `AIDesk`.
- Engine / CLI versions: SwiftTerm 1.99.0 (2dad6a1); Claude Code 2.1.299 (`~/.local/bin/claude`, updated since phase 00: 2.1.296), Codex CLI 0.162.1 (`/opt/homebrew/bin/codex`).

## Implemented

—

## Not implemented

—

## Decisions

User assignment for this phase (2026-10-14): branch `phase-02` from `main` fast-forwarded to `origin/main` (bff47fd), no push; start from "Next actions" of `handoffs/01-foundation.md`; implement the phase 01 interfaces (SessionRuntime / TerminalAdapter over `LocalProcessTerminalView`, LaunchProfileResolver, Ctrl+letter normalization and file drop, ProcessTreeController and FD_CLOEXEC) without changing contracts unless needed, every change recorded here; carry the spike solution over without its global state; real Claude / Codex only as short smoke tests in fixture directories; manual checks (a real drag from Finder, the .app from Finder, Automation Mode for UI tests) are not marked done without the user's confirmation; `app/Scripts/perf-smoke.sh` runs with one command and its first row is the baseline for later phases.

The phase file has no "Questions for the user before starting" section.

## Checks

—

## Running and manual checks

—

## Next actions

Start with 02.3 / 02.9 (Core: launch profile, process tree, exit watcher), then the app runtime (02.1, 02.2, 02.5).

## Completion criteria

- [ ] Shell and both CLIs work interactively through a PTY in the given cwd, including when launched from Finder.
- [ ] Hiding the renderer does not stop or block the agent.
- [ ] Input / line break / resize / selection / Ctrl-C are confirmed; cleanup of the own runtime is verified.
- [ ] Launch / exit errors are visible and leave no phantom running state.
- [ ] perf-smoke works and is recorded as a baseline row.
