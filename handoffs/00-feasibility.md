# Phase 00 handoff — environment, terminal, CLI, ready-made products

Updated: 2026-10-13
Status: DONE (conditional GO)
Phase file: [phases/00-feasibility.md](../phases/00-feasibility.md)
Phase start commit: 7e249ae
Last commit: the final "Phase 00: conditional GO …" (see `git log`); intermediate 8e8cd96, ffb8d0c, 8be9611
Actual effort: sessions — 1, days — 1

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 00.1 | DONE | `validation/00-feasibility.md` § 00.1 | Environment confirmed; SDK 26.2, swift-format 6.2.3; both CLIs have global user hooks |
| 00.2 | DONE | `validation/00-feasibility.md` § 00.2 | cmux launched from a temporary directory (RSS/CPU, config checksums); Conductor / Superset — from documentation |
| 00.3 | DONE | `decisions/ADR-008-build-vs-adopt.md` | The user chose "own app" |
| 00.4 | DONE | `experiments/phase-00/Spike` | SwiftPM AppKit app, 2 panes, sessions own PTY + view; a control unix socket for automation |
| 00.5 | DONE | `tests/test_runtime.py` R01; raw `runtime-1.json` | SwiftTerm 1.99.0 (2dad6a1), MIT; 50 switches: the same PID/RunID, output without gaps |
| 00.6 | DONE | `tests/test_runtime.py` R02–R10; raw `runtime-1..3.json` | Unicode, paste, alt screen, resize, Ctrl-C, copy, OSC, process tree — PASS (Debug) |
| 00.7 | DONE | validation § 00.7; `tests/test_keybytes.py`, `tests/cli_input.py` | Found a Ctrl+letter defect with the Russian keyboard layout in Codex; the `ControlKeyNormalizer` workaround is verified |
| 00.8 | DONE | validation § 00.8 | OSC 0/2/7/9/99/133/777/7501 and BEL are available through the SwiftTerm API |
| 00.9 | DONE | validation § 00.9; raw `claude-A-debug.log` | 5+5 requests; Codex hooks trusted via `-c` without writing to config.toml |
| 00.10 | DONE | validation § 00.10; raw `hook-events.json` | Two concurrent sessions of each CLI — events do not get mixed |
| 00.11 | DONE | validation § 00.11; raw `finder-ping.json` | Finder — PASS (double click by the user); Xcode — NOT_RUN (no scheme / GUI access) |
| 00.12 | DONE | validation § 00.12; raw `baseline-release-1..3.json` | 3 runs; the app is separated from the descendants |
| 00.13 | SKIPPED | ADR-003 | The step condition did not occur: SwiftTerm has no blocking defect |
| 00.14 | DONE | `decisions/ADR-002/003/005/006/008`, `STATUS.md` | Conditional GO |

## Environment

- Dirty files / changes by other authors: none (clean working tree at 7e249ae).
- macOS / CPU / RAM: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB.
- Xcode / Swift / SDK / scheme: Xcode 26.3 (17C529), Swift 6.2.4, MacOSX SDK 26.2, swift-format 6.2.3; the spike scheme is SwiftPM (see "Running and manual checks").
- Engine / CLI versions: Claude Code 2.1.296 (`~/.local/bin/claude`), Codex CLI 0.162.1 (`/opt/homebrew/bin/codex`); engine — see 00.5.

## Implemented

- A comparison of ready-made products (cmux launched from a temporary directory, Conductor / Superset — from documentation) and ADR-008: the user chose an own app.
- The spike `experiments/phase-00/` (instructions — `experiments/phase-00/README.md`): a SwiftPM AppKit app, Swift 6 strict concurrency, `swift format lint` with no findings, a build without warnings. A session (`TerminalSession`) owns a SwiftTerm 1.99.0 `LocalProcessTerminalView`; two panes attach / detach the view. A control unix socket for automation, the `AIDeskHook` hook command and an events socket, `ControlKeyNormalizer` (Ctrl+letter with a non-Latin keyboard layout), file drop, `FD_CLOEXEC` for the sockets.
- Fixtures (`fixtures/`) and tests (`tests/`): the shell matrix R01–R10, key bytes, the CLI input matrix, observation of signals and hooks, the Release baseline.
- Real Claude Code 2.1.296 and Codex 0.162.1 in a fixture directory: 5 requests each. Per-launch hooks for both CLIs without changing the global configuration; Codex hook trust via session flags (`scripts/codex_hooks.py`).
- ADR-002, ADR-003 (accepted), ADR-005, ADR-006 (proposed), ADR-008 (accepted); the conclusions are carried over into `CLI-INTEGRATION.md`, `ARCHITECTURE.md`, `RISKS.md` (Q01–Q03, Q08, Q14, Q16–Q18, Q21; new Q22–Q24), `phases/02-terminal-runtime.md` (02.3, 02.6, 02.9), `phases/04-attention.md` (04.5, 04.6).

## Not implemented

- 00.13 (libghostty) — SKIPPED per the step condition: SwiftTerm has no blocking defect; the keyboard layout defect has a verified workaround.
- NOT_RUN: launch from Xcode (the spike has no Xcode scheme, the agent has no GUI access; the scheme is phase 01); the real drag-and-drop gesture from Finder and mouse selection (the test calls the same handler / menu, the manual check is phase 02); a stable cmux idle (a welcome window with a video that cannot be closed without GUI access); OSC 99 / 777 from the CLIs (neither CLI emits them; the engine receives them from a fixture).
- The Codex title spinner (~10 changes per second) and the user's sound / iTerm hooks in AIDesk sessions are phase 04 tasks.

## Decisions

- ADR-008 accepted: own app. ADR-002 accepted: the app owns the processes and the descendant tree, provider resume. ADR-003 accepted: SwiftTerm 1.99.0 exact. ADR-005, ADR-006 — proposed (final in 04 / 01).

User answers to the phase questions (2026-10-13):

1. ADR-002: live agents after a full Quit / UI crash are **not needed** — the proposed default is accepted (the app owns the processes, Quit warns, provider resume after a crash).
2. Ready-made products: **cmux may be downloaded and launched from a temporary directory** without installing it into `/Applications`; Conductor and Superset — comparison from documentation.
3. Real CLI requests: **up to ~10 short requests per CLI** in a fixture directory.
4. Claude may write the trust of fixture directories to `~/.claude.json`; list the records in the report. Codex — try to avoid writing to `~/.codex/config.toml` via `-c`, with a checksum check.

## Checks

Report: `validation/00-feasibility.md` (raw data `validation/00-feasibility/raw/`, outside Git).

- 00.2: the R01–R12 table for cmux / Conductor / Superset; cmux — RSS / CPU, checksum of the global configs before and after — PASS.
- 00.5–00.6: `python3 tests/test_runtime.py` — R01–R10 PASS (Debug). After the PR #1 review fixes: R01–R12 PASS with asserting R09 / R10 (validation § "PR #1 review fixes").
- 00.7: `python3 tests/test_keybytes.py`, `python3 tests/cli_input.py <session>` — the matrix is in the report; Codex Ctrl+letter — FAIL without the workaround, PASS with `ControlKeyNormalizer`; Codex Cmd+V with an image — FAIL (use Ctrl+V).
- 00.8–00.10: signals, flags, hooks of two concurrent sessions of each CLI — PASS (18/18 events accepted).
- 00.11: launch from Finder — PASS (a manual double click by the user); from Xcode — NOT_RUN.
- 00.12: Release baseline, 3 runs — `python3 tests/baseline.py`.
- Global configuration: the checksums of `~/.claude/settings.json`, `~/.codex/config.toml`, `~/.codex/hooks.json`, `~/.zshrc`, `~/.zprofile` match the original ones.
- `swift format lint -r Sources Package.swift` — 0 findings; `swift build` (debug, release) — no warnings in the spike code.
- perf-smoke is not required before phase 02.

Side effects (allowed by the user or usual for running the CLIs): `~/.claude.json` — a trust record for `/private/tmp/aidesk-fixtures/phase-00/proj-a`; the Claude / Codex sessions are saved in their usual history directories; cmux created `~/.cmuxterm`, `~/.config/cmux`, `~/Library/Application Support/cmux` (13 MB, including the Computer Use helper), `~/Library/Preferences/com.cmuxterm.app.plist` — not deleted, can be deleted manually. The orphaned Codex MCP processes created by the tests were terminated.

## Running and manual checks

```sh
cd /Users/macbook/Sites/aidesk/experiments/phase-00
scripts/make-app.sh release && scripts/launch-clean.sh
mkdir -p /private/tmp/aidesk-fixtures/phase-00/proj-a
python3 tests/test_runtime.py -
python3 scripts/spikectl.py quit
```

Fixture directories: `/private/tmp/aidesk-fixtures/phase-00/` (`proj-a` — git with a modified and an untracked file; `drop dir/кадр 1.png`). Real CLIs — only in a fixture directory and only with bounded tasks.

## Next actions

Phase 00 is finished with a **conditional GO**. The next ready phase is **01 foundation** (the hard dependency 00 is met). GO conditions that must go into 01–02: SwiftTerm 1.99.0 exact (Q23), deployment target macOS 15.0 / arm64 / no sandbox (ADR-006, confirm in 01), Ctrl+letter normalization and file drop in 02.6, termination of the descendant tree and `FD_CLOEXEC` in 02.9, the launch profile per 00.11 in 02.3.

## Completion criteria

- [x] The ADR-008 decision is made by the user — own app (2026-10-13).
- [x] A reproducible terminal integration and a check of both CLIs, including line break and image paste — spike + `tests/`, validation 00.4–00.10 (for Codex Ctrl+V — with the keyboard layout workaround; Cmd+V does not work in Codex).
- [x] An engine is chosen with a version and an explanation (ADR-003, SwiftTerm 1.99.0 / 2dad6a1); access to OSC / BEL is confirmed (00.8).
- [x] Binding hooks to a session without changing the global CLI configuration is confirmed (00.10, checksum).
- [x] The process ownership policy is decided (ADR-002, user answer).
- [x] The baseline separates the UI from the CLI (00.12); risks and limitations are carried over into the plan (RISKS Q22–Q24, phases 02 / 04).
