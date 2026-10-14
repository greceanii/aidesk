# Phase 02 — PTY, terminal engine, processes and perf-smoke

Effort: 2–4 days. Status — `../STATUS.md`. General workflow — `../START-HERE.md`.

## Goal

Reliably launch shell / Claude / Codex, separating the live process from the terminal view, and get a performance regression measurement that all subsequent phases use.

## Dependencies

Hard: 01.

## Inputs

- [ARCHITECTURE.md](../ARCHITECTURE.md)
- [CLI-INTEGRATION.md](../CLI-INTEGRATION.md)
- [DATA-MODEL.md](../DATA-MODEL.md)
- [TESTING.md](../TESTING.md)
- [PERFORMANCE.md](../PERFORMANCE.md)

## Steps

- **02.1** Carry the verified spike solution over into SessionRuntime and TerminalAdapter, without copying the experimental global state.
- **02.2** Implement the launch with cwd / argv / launch profile, process groups, stdin/stdout, resize and exit handling.
- **02.3** Launch profiles for shell / Claude / Codex: discovery of binaries outside the Finder PATH (`~/.local/bin`, `/opt/homebrew/bin`), diagnostics of a missing binary / cwd / permissions. Per phase 00: PATH from `zsh -l -i -c` (cached), LANG from the system locale, launching the CLI via `zsh -l -c 'exec "$@"'` with an absolute path, Codex with `--no-daemon`; remove the variables of an outer agent and terminal from the environment (`CLI-INTEGRATION.md`). Implements `LaunchProfileResolver` (`LaunchRequest` → `ResolvedLaunch`, errors `LaunchProblem`) from `AIDeskCore`, phase 01.
- **02.4** The environment of every Run: `AIDESK_SESSION_ID`, `AIDESK_RUN_ID`, `TERM` / `TERM_PROGRAM` per the ADR-003 decision; for Claude — a UUID generated in advance for `--session-id`, saved as the providerSessionRef.
- **02.5** Implement bounded I/O queues, draining of invisible PTYs, a correct ANSI state and attach/detach of one renderer.
- **02.6** Keyboard and paste per the phase 00 matrix: line break in Claude and Codex, Option as Meta (a setting), image paste and drag-and-drop of a path without sending Enter. Mandatory: normalization of Ctrl+letter with a non-Latin keyboard layout in kitty mode (ADR-003, spike `ControlKeyNormalizer`); file drop is implemented by the app (SwiftTerm does not accept drops); a manual check of real dragging from Finder. Hook points from phase 01: `TerminalKeyInterceptor` (run from the app's local key monitor, `TerminalKeyRouting`) and `TerminalFileDropHandler` (the drop target is `TerminalContainerView`) in `app/AIDesk/Terminal/`.
- **02.7** UI updates on the MainActor; move stream processing and file I/O off the UI thread.
- **02.8** Stable SessionID / RunID; a view appearing again does not create a new Run.
- **02.9** Graceful stop as a separate action, Ctrl-C as input, process reaping and releasing descriptors. Per ADR-002: a snapshot of the descendant tree and their process groups before stopping, termination of the remaining groups after the leader exits (Codex leaves MCP servers); all app descriptors with `FD_CLOEXEC`. Implements `ProcessTreeController` (`ProcessTreeSnapshot`, `EscalationPolicy`, PID + start time in `ProcessIdentity`) and `SessionRuntime.stop(_:mode:)` (`StopMode`) from `AIDeskCore`, phase 01.
- **02.10** The runtime interface is suitable for the chosen ADR-002; a helper is implemented only if it belongs to this phase per the ADR, otherwise do not promise continuation after Quit.
- **02.11** Keep unfinished terminal input and the grid on switching; check the alternate screen.
- **02.12** Clear run states exited / interrupted / failed without fake agent-status conclusions.
- **02.13** Create `app/Scripts/perf-smoke.sh` per P-S (`PERFORMANCE.md`) and record the first row of `validation/perf-smoke.md`.

## Checks

- PTY fixtures: input, Unicode, alternate screen, resize, burst, silent idle, nonzero exit.
- Line break, Option as Meta, image and path paste — for both CLIs.
- Spawn child / grandchild and stop: only the own process group, no zombies / descriptor leaks.
- 50 attach/detach cycles without a new PID and without losing the terminal state.
- Limited real Claude / Codex smoke tests in fixture projects and launching the .app from Finder.
- perf-smoke runs with one command and produces a log row.

## Outputs

- SessionRuntime and TerminalAdapter with real CLIs
- Fixtures and integration runtime tests
- Documented stop / exit / PATH / env contracts
- `app/Scripts/perf-smoke.sh` and the first row of `validation/perf-smoke.md`
- `validation/02-terminal-runtime.md` and the handoff

## Completion criteria

- [ ] Shell and both CLIs work interactively through a PTY in the given cwd, including when launched from Finder.
- [ ] Hiding the renderer does not stop or block the agent.
- [ ] Input / line break / resize / selection / Ctrl-C are confirmed; cleanup of the own runtime is verified.
- [ ] Launch / exit errors are visible and leave no phantom running state.
- [ ] perf-smoke works and is recorded as a baseline row.

Related criteria: A01–A04, A33.

## Out of scope

- All UI tabs and the combined project list.
- Agent statuses (phase 04), task-completed by parsing output, inserting dates into the ANSI stream.
