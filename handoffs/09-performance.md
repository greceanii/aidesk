# Phase 09 handoff — scale, resources and optimization

Updated: 2026-10-21
Status: DONE
Phase file: [phases/09-performance.md](../phases/09-performance.md)
Phase start commit: 7de2839 (branch `phase-09`, created from `main` fast-forwarded to `origin/main` 7de2839, the merge of PR #11 with phase 08)
Last commit: see `git log`
Actual effort: sessions — 1, days — 2 (2026-10-20, 2026-10-21; the night soak between)

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 09.0 | DONE | this handoff | Branch, handoff, STATUS |
| 09.Q | DONE | see `git log`; report T01 | Q37 / Q40 relaxed to what the user sees (5 of 5 full runs after); Q41 found and fixed (a run ending right after its start shown without its facts) |
| 09.1 | DONE | report 09.1 | Trends of 02–08: footprint flat ~100 MB since 14, CPU = the visible streaming terminal, the switch's 20% is less than a frame; RSS unreliable on a busy Mac |
| 09.2 | DONE | c107b89; `PerfScale*.swift`, `PerfWorkday.swift`, `Fixtures/workday-agent.sh`, `Scripts/perf-scale.sh`, `perf-soak.sh` | 50 × 20 seeded store; profiles a, b (+C), d, e, workday |
| 09.3 | DONE | report 09.3 | Release like Finder, 1280 × 760 on the primary Retina screen, scrollback 5000, footprint / RSS / CPU / wakeups / disk / main-thread method, process tree |
| 09.4 | DONE | report 09.4 | Start 282–303 ms with 1000 sessions; idle 0.04%; popup key p95 32–51 ms, opening 79–101 ms; far / near switch p95 82 / 46 ms (visible); 0.47 MB, 6 fds, 2 threads per hidden run |
| 09.5 | DONE | report 09.5; traces in `validation/09-performance/raw/traces/` | O(all sessions) work in view bodies (tab row, popup) found; hooks, titles, I/O cheap |
| 09.6 | DONE | 87ff86d, 1a2c8b5 | Sessions indexed by project and ID, the popup's one-text search, the open-file limit; a finished session off the tab row releases its terminal (found by the soak: 40 archived 290 → 65–82 MB); tests and perf-scale repeated |
| 09.7 | DONE | report 09.4 (P-B, P-C), 09.7 (P-D) | 30 PTYs + split and 60 PTYs; hidden runs drain at the fixture's own pace |
| 09.8 | DONE | report 09.8 | 100, 100 and 300 cycles: no growth; footprint plateau |
| 09.9 | DONE | soaks `soak-20261020-213200` (8 h), `soak-20261021-072339` (4 h on 1a2c8b5), `soak-20261021-113336` (3 h, heap snapshots); report 09.9 | Night run: flat descriptors / threads / processes / database, footprint plateau, partly the kept terminals — fixed. Re-run on the fix: the runtime keeps only the live runs, the footprint still grows 2½–3 h to a lower plateau (~155 MB). Heap snapshots: live objects +3.3 MB/h until a talking terminal's scrollback is full, the rest freed memory the allocator keeps; not a leak (RISKS Q42). The footprint drift of the first hours accepted by the user (2026-10-21) |
| 09.10 | DONE | rows 1a2c8b5 v1 / v2 in `validation/perf-smoke.md`; `PERFORMANCE.md` | A/B with 7de2839: no regression; budgets incl. the soak row; threshold and profile v2 |
| 09.11 | DONE | `Scripts/process-tree-cost.py`; report 09.11; raw `raw/phpstorm/` | With the user's windows 2026-10-21: PhpStorm (the user's real working set of 20 terminal sessions, kept by the user's decision) 5.0 GB / 217% CPU for the IDE itself against AIDesk from Finder 75 MB / 0.17%; the CLI side the same programs; IDE features AIDesk lacks listed |
| 09.12 | DONE | `validation/09-performance.md` (Result, T14) | Closing `check.sh` green after the 5th fix (the file watcher's use after free, found by the check); phase diff reviewed |

## Environment

- Dirty files / changes by other authors: none (clean tree at 7de2839).
- macOS / CPU / RAM: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB.
- Xcode / Swift / SDK / scheme: Xcode 26.3 (17C529), Swift 6.2.4, SDK 26.2, swift-format 6.2.3; project `app/AIDesk.xcodeproj`, scheme `AIDesk`.
- Engine / library / CLI versions: SwiftTerm 1.99.0 (2dad6a1), GRDB.swift 7.11.1 (b83108d), ADR-011 pins unchanged.

## Implemented

- **Measurement harness** (`app/AIDesk/Diagnostics/`): `PerfScale` (`--perf-scale <result> --scale-profile a|b|d|e|workday`, with `--data-root`): P-A (1000 saved sessions: idle, the popup typed key by key and its opening, the store search, switches to saved sessions), P-B / P-C (30 fixture PTYs: the per-run ramp, hidden / visible output, near / far switches, the popup over 1030 sessions, the split), P-D (60 PTYs with a recorded stream: descriptors, hooks, disk, drain, a hidden million-line burst), P-E (create / run / close cycles with weak references to the deleted objects); `PerfWorkday` (the 8-hour working profile, samples as JSON lines); `PerfProbe` (the popup's filtered query, only while measuring), `ProcessCounters` (footprint, wakeups, disk writes, threads, descriptors, the file limit), `Heartbeat` (main-thread lateness). `PerfSmoke` profile v2 (`--saved n`: 1000 saved sessions in 50 projects beside the fixtures).
- **Scripts:** `perf-scale.sh` + `perf-report.py`, `perf-soak.sh` (caffeinate bound to the app, outside sampler, watchdog, `--heap-every` snapshots of the app's heap) + `perf-soak-analyze.py`, `process-tree-cost.py` (read-only app / CLI split of a process tree), `trace-summary.py` (Time Profiler exports), `perf-smoke.sh --profile v1|v2`. Fixture `workday-agent.sh`.
- **Fixes:** RISKS Q41 (a run ending right after its start kept no start / end facts: the runtime's start for an already exited process, `AppModel.lifecycle(_:after:runtime:)`), Q33 (`FileLimit`: soft limit 10240 at launch, inherited by runs), the switch and popup cost with 1000 sessions (`SessionIndex`, the one-text search, the status bar's own count view). The file watcher's FSEvents stream retains a target that holds the watcher weakly (a callback running while the watcher was released used freed memory; found by the closing `check.sh`, `FileWatcherLifetimeTests`).
- **Tests:** Q37 / Q40 timing tests relaxed (burst, watcher storm, Git watcher, hidden document); new `aProgramThatExitsAtOnceStillStarted`, `aLateStartEventDoesNotShowTheEndBeforeItsFacts`, `aRunInheritsTheAppsOpenFileLimit`, `FileLimitTests`, `aWordNeverMatchesAcrossTwoFields`.
- **Documents:** `PERFORMANCE.md` (budgets, perf-smoke threshold and profile v2), RISKS (Q02, Q05, Q06, Q27, Q28 closed, Q33 closed, Q36, Q37 closed, Q40 closed, Q41 new), ACCEPTANCE (A14 met, A21, A22 met, A23, A27 partial), `START-HERE.md` (the threshold reference), `validation/perf-smoke.md` header.
- **Contract changes (as `app/AGENTS.md` asks):** `PTYSessionRuntime.init(…, identity:)` (the process facts reader, for tests), `heldCounts`; `AppModel.init(…, runtime:)`, `sessionIndex` (kept by `appendSession` / `removeSession`; `sessions` is `private(set)`), `static lifecycle(_:after:runtime:)`; `ProcessInspector.hasExited`; `SessionSearchFields.text` replaces the private `texts`.

## Not implemented

- The rotation of recordings by the total limit was not exercised by a soak (the workday deletes old sessions with their recordings; phase 05 tests cover the rotation).
- No cold start with purged file caches (needs `sudo purge`); the start is measured after a fresh build.
- The popup still reads every session's fields per key (it searches all of them): 32–51 ms p95, within budget.
- Threads grow by two per live run (SwiftTerm's process I/O); 128 threads at 60 runs — measured, not changed.
- Q9's open item (Git's CPU on a much larger repository while the Changes tab stays open) was not re-measured beyond phase 07.

## Decisions

The user's decisions of 2026-10-20 (given with the phase assignment, not asked again):

1. **Soak (09.9) — at night, 8 hours, started by the user.** A script that starts the Release build itself on the fixture workday profile (bounded output), samples RAM, CPU, disk, descriptors, wakeups and processes periodically and stops everything cleanly after 8 hours. The Mac's sleep is held off by `caffeinate` bound to the test process, with no `pmset` change. Raw data in `validation/09-performance/raw/` (local, not committed). Before the night run a short version (10–15 minutes) is run and its analysis checked; then the agent stops and gives the exact command and conditions (on power, what to close, how to see that the test runs), leaves the checkpoint "waits for the night soak", and analyses the data (RAM, disk and CPU drift, rotation) the next morning.
2. **PhpStorm comparison (09.11) — yes, read-only.** RAM and CPU of the PhpStorm processes and their descendants (claude, codex, node, MCP servers) through `ps`, `top` or `footprint`; no Instruments or debugger attached to PhpStorm, nothing in it closed or changed. No new paid requests: the same set of Claude and Codex sessions idle and with the same history. The agent tells the user which windows to open and when to sample, then the same in AIDesk (Release from Finder) on the same projects. The IDE cost and the CLI cost are separated; the IDE features AIDesk lacks are listed; savings numbers only from these measurements.
3. **Branch.** `main` fast-forwarded to `origin/main` (7de2839, PR #11 with phase 08), local branch `phase-09`; no push (the user pushes and opens the PR).
4. **Carry-over.** Close RISKS Q37 and Q40 (timing tests failing in the full unit run): isolate them from the other suites or relax them to what the user sees, with the reason in `RISKS.md`, confirmed by several full runs in a row. Measure Q36 (syntax tree memory) in the workday profile.
5. **Constraints.** P-A…P-F only on fixture projects, fixture PTYs and a separate data directory; the user's data in `~/Library/Application Support/dev.aidesk.AIDesk/` is never touched; hidden agents are never stopped (SIGSTOP) for CPU numbers. Optimizations only for measured bottlenecks, each followed by the affected tests and perf-smoke. perf-smoke on the same primary screen as the phase 08 row (05f6b6b), compared with it (20%); interleaved A/B when the Mac is busy. Manual checks (night soak, PhpStorm comparison, the UI tests' Automation Mode approval, the Finder launch) are not marked done without the user's confirmation. `ACCEPTANCE.md` (A14, A21–A23, A27, A33) only from actual measurements with links to `validation/`.

The user's decision of 2026-10-21: **the soak budget's footprint drift of the first 2½–3 hours is accepted** (RISKS Q42: a terminal's scrollback filling to its 5000 lines and freed memory the allocator keeps after the peaks; not a leak, plateau ~155 MB); the mitigation (giving freed memory back after a large document closes) is not done.

Routine decisions of this phase (reversible, with their reasons): timing tests relaxed to what the user sees instead of isolated (RISKS Q37 / Q40); the soft open-file limit set to 10240 at launch and inherited by runs, as in a JetBrains terminal (Q33); perf-smoke profile v2 with 1000 saved sessions and the threshold on the footprint, the CPU and the switch p95 with two frames (`PERFORMANCE.md`); the soak's recordings limit lowered to 8 MB so the rotation happens within the night, the display kept on by caffeinate so drawing is part of the soak; the main-thread heartbeat runs only outside the CPU windows (it adds ~100 wakeups/s); P-A / P-B runs with the window covered by the user's own windows are reported but not used for the budgets.

## Checks

`validation/09-performance.md`: T01 PASS (5 of 5 full unit runs after the fixes). Lint clean; core tests of the new code; unit 226 passed (after 87ff86d). Closing `Scripts/check.sh` (2026-10-21 21:10, load 10–14): lint clean, core 285 / 285, unit 228 / 228, Debug and Release built (T14). UI tests 34 / 34 (the user). `FileWatcherLifetimeTests` under Address Sanitizer: red before the 5th fix, 3 of 3 green after. Measurements: perf-scale a × 4, b × 3 full (+ 4 short A/B with c107b89 and 2 profiled), d × 3, e × 3 (one of 300 cycles), perf-store × 1, soak 15 min × 2, Time Profiler × 4. Commands:

```sh
cd app
Scripts/test.sh core unit
Scripts/perf-scale.sh a|b|d|e
Scripts/perf-store.sh
Scripts/perf-soak.sh --duration 15m --recording-limit-mb 1    # the short soak
Scripts/perf-smoke.sh --phase 09 [--profile v1] [--record]
```

## Running and manual checks

Commands (from `app/`): `Scripts/perf-scale.sh a|b|d|e` (P-A…P-E, about 3–8 minutes each, a data directory of its own in the temporary directory), `Scripts/perf-soak.sh [--duration 8h|15m] [--recording-limit-mb n]` (P-F), `python3 -I Scripts/perf-soak-analyze.py <soak folder>`, `python3 -I Scripts/process-tree-cost.py <app name or pid> [seconds] [--json file]` (read-only process-tree cost, 09.11), `python3 -I Scripts/trace-summary.py <time-profile.xml> [top] [app]` (09.5). Keep the window on the primary screen on a normal desktop (not a full-screen app) and the Mac quiet: a covered window does not draw (`visible [False, False]` in the result) and the numbers then say nothing about drawing.

### 1. The night soak (09.9) — waits for the user

Conditions: the Mac on its charger (caffeinate's system-sleep assertion holds only on power), the lid open, the primary screen showing a normal desktop (the AIDesk window comes to the front by itself; the display stays on — dim it if you like, it may not sleep), Wi-Fi does not matter (nothing uses the network). Quit what loads the Mac at night if you can (a VM, PhpStorm indexing, backups are fine to leave). Do not use the Mac during the run; a key press is harmless but a full-screen app covering the window stops the drawing part of the measurement. Do not quit the AIDesk window that opens: it is the measured Release build with fixture sessions in `validation/09-performance/raw/soak-<time>/data` (none of your projects, none of your data).

Command (one line, from the repository):

```sh
cd /Users/macbook/Sites/aidesk/app && Scripts/perf-soak.sh --duration 8h
```

It builds Release (about a minute), prints `app pid …; started …, ends about HH:MM` and the output folder, and returns about 8 h 3 min later with the analysis (also in `<folder>/analysis.txt`). The recordings' limit is lowered to 8 MB for this run so that their rotation happens within the night.

How to see that it runs: `tail -f <output folder>/external.jsonl` prints one line a minute (`appRSSMB`, `children`, `lsofRows`, `dataMB`); `pmset -g assertions | grep caffeinate` shows the assertions held by caffeinate for the app's PID. To stop it early: quit the AIDesk window with ⌘Q and choose Stop and Quit (the analysis then covers what was recorded).

In the morning tell me "soak done" (or what happened); I analyse RAM, disk and CPU drift and the rotation and continue.

Done: the night run 2026-10-20/21 (8 h) and the re-run on 1a2c8b5 2026-10-21 07:23–11:24 (4 h), both started by the user. Also done: the 3-hour run with heap snapshots 2026-10-21 11:33–14:34 (RISKS Q42 analysed). Its command, for a repeat (a snapshot reads a corpse fork; it holds the app's main thread up to ~0.3 s):

```sh
cd /Users/macbook/Sites/aidesk/app && Scripts/perf-soak.sh --duration 3h --heap-every 1800
```

### 2. perf-smoke rows of phase 09 (09.10) — done

Run on 2026-10-21 05:50–06:35 while the user was away (report 09.10).

### 3. PhpStorm comparison (09.11) — read-only, waits for the user

Nothing is attached to PhpStorm, nothing in it is closed or changed by me: I only read the process table (`ps`) for two minutes. No new paid request: the sessions stay idle at their prompt.

1. **The set** (the same in both apps): two of your projects that you already use in PhpStorm — call them P1 and P2. In each, one Claude Code session and one Codex session = 4 CLI sessions. Start them fresh (`claude`, `codex`) and leave them at their prompt without typing anything; if you prefer "with the same history", resume the same conversation in each CLI in both apps (`claude --resume <id>`, `codex resume <id>`) — only the resume, no prompt.
2. **PhpStorm:** open P1 and P2 (one window each, as you usually work), the 4 sessions in PhpStorm's terminal, wait 3 minutes without touching the Mac (the CLIs start their MCP servers, PhpStorm finishes indexing). Tell me "PhpStorm ready": I run `python3 -I Scripts/process-tree-cost.py PhpStorm.app 120 --json …` (2 minutes; do not use the Mac meanwhile).
3. Then end the 4 CLI sessions in PhpStorm yourself (exit them as you normally do) so the processes are not doubled; PhpStorm itself may stay open or be quit — say which.
4. **AIDesk:** start the Release app from Finder (`open -R /Users/macbook/Sites/aidesk/app/build/DerivedData/Build/Products/Release/AIDesk.app`, double-click), add P1 and P2 if they are not there, start Claude Code and Codex in each (or Resume the same conversations), wait 3 minutes, tell me "AIDesk ready": I run the same command on `AIDesk.app`.
5. I report the app side (PhpStorm with its JCEF helpers and fsnotifier / AIDesk) and the command-line side (claude, codex, node, MCP servers, shells) apart, and the IDE features AIDesk does not have.

### 4. UI tests with Automation Mode — done

Run by the user 2026-10-21 on 564b3ee: 34 tests, 0 failures, 645 s (report T12).

Phase 09 changed views (the status bar's count, the popup's probe, the index behind the tab row): `cd /Users/macbook/Sites/aidesk/app && Scripts/test.sh ui`, approve the system prompt, do not use the Mac (about 11 minutes). Expected: "Executed 34 tests, with 0 failures".

### 5. Release from Finder with your data — done

Confirmed by the user 2026-10-21 ("ok").

Start the Release app from Finder as in step 3.4 with your usual projects: switch between projects and tabs, open Cmd+K and type, check that the status bar's "N sessions running" follows starting and stopping a session. Tell me "ok" or what differed.

## Next actions

Phase 09 is DONE. The user pushes `phase-09` and opens the PR. Next ready phase: 10 (recovery and lifecycle). Scratchpad A/B worktrees of this phase removed.

## Completion criteria

- [x] The 30 PTY / 1000 metadata scenario passed and was measured on the target Mac. — P-A, P-B, P-C (report 09.4, 09.6).
- [x] There is a long soak, not only a one-minute snapshot. — 8-hour workday soak and a 4-hour re-run on the fix (report 09.9).
- [x] The app / runtime / CLI costs are separated; the RAM policy does not depend on the full archive size. — app and descendants apart in every run, the RAM policy in `PERFORMANCE.md`; the real-CLI split with PhpStorm done (report 09.11).
- [x] The preliminary latency / CPU goals are met or the deviations are explicitly accepted; the phase is not DONE with an unanalysed critical defect. — met and replaced by budgets (Q27 accepted), perf-smoke A/B clean, the soak's kept terminals fixed; the soak budget's footprint drift of the first hours (RISKS Q42: analysed, not a leak, bounded at ~155 MB) accepted by the user on 2026-10-21.
