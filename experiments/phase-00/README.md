# Phase 00 spike

A throwaway experiment, not the basis of `app/`. The goal is to check SwiftTerm, the PTY, input, terminal signals, per-session Claude / Codex hooks and baseline measurements. Results — `validation/00-feasibility.md`, decisions — `decisions/ADR-002/003/005/006/008`.

## Contents

| Path | What it is |
|---|---|
| `Spike/` | SwiftPM: `SpikeApp` (AppKit, 2 panes, sessions own PTY + SwiftTerm view), `AIDeskHook` (hook command → unix socket) |
| `Spike/Sources/SpikeApp/ControlKeyNormalizer.swift` | Workaround for Ctrl+letter with a non-Latin keyboard layout in kitty mode (Codex) |
| `scripts/make-app.sh` | Builds `build/AIDeskSpike.app` (`debug` / `release`), ad-hoc signature |
| `scripts/launch-clean.sh` | Launch with a minimal environment, as from Finder (`env -i … open -n`) |
| `scripts/spikectl.py` | Control socket client: `spikectl.py screen '{"name":"s1"}'` |
| `scripts/codex_hooks.py` | `-c` for per-launch Codex hooks + trust via the app-server `hooks/list` |
| `fixtures/` | Deterministic programs: key bytes, OSC/BEL, burst, alt screen, resize, Unicode, process tree; `claude-hooks.json` for `--settings` |
| `tests/` | `test_runtime.py` (00.5–00.6), `test_keybytes.py`, `cli_input.py` (00.7), `watch.py`, `baseline.py` (00.12) |

## Running

```sh
cd experiments/phase-00
scripts/make-app.sh debug            # or release for measurements
scripts/launch-clean.sh              # spike window, socket /private/tmp/aidesk-spike-$UID/control.sock
mkdir -p /private/tmp/aidesk-fixtures/phase-00/proj-a
python3 tests/test_runtime.py -      # shell fixtures, result to stdout
python3 scripts/spikectl.py quit
```

Real Claude / Codex are launched with the `start` command with `"login": true` in a fixture directory; for Codex the hook arguments come from `scripts/codex_hooks.py`. The global CLI configs do not change. The spike window opens without activation; the copy test (R08) briefly activates the app.
