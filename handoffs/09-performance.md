# Phase 09 handoff — scale, resources and optimization

Updated: 2026-10-20
Status: IN_PROGRESS
Phase file: [phases/09-performance.md](../phases/09-performance.md)
Phase start commit: 7de2839 (branch `phase-09`, created from `main` fast-forwarded to `origin/main` 7de2839, the merge of PR #11 with phase 08)
Last commit: see `git log`
Actual effort: sessions — 1, days — 1 (2026-10-20)

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 09.0 | DONE | this handoff | Branch, handoff, STATUS |
| 09.Q | DONE | see `git log`; report T01 | Q37 / Q40 relaxed to what the user sees (5 of 5 full runs after); Q41 found and fixed (a run ending right after its start shown without its facts) |
| 09.1 | TODO | | perf-smoke log analysis |
| 09.2 | TODO | | Dataset 50 projects / 1000 sessions, fixture profiles P-A…P-F |
| 09.3 | TODO | | Release build, Mac, output rate, scrollback, renderers, method, process tree |
| 09.4 | TODO | | Cold / warm start, popup search, far-tab switch, idle CPU, base RAM, per-session headless cost |
| 09.5 | TODO | | Profiles: MainActor, SwiftUI invalidation, render surfaces, watcher / Git, I/O, attention flow |
| 09.6 | TODO | | Fixes of measured bottlenecks only |
| 09.7 | TODO | | 30 PTYs and split; 60 PTYs; hidden PTYs keep draining |
| 09.8 | TODO | | 100 create / run / close cycles |
| 09.9 | TODO | | Soak: script, short run analysed; the 8-hour night run by the user |
| 09.10 | TODO | | Budgets and the perf-smoke threshold / profile revised |
| 09.11 | TODO | | PhpStorm comparison (read-only, the user's windows) |
| 09.12 | TODO | | Report, summary, smoke tests repeated after optimizations; Q36 measured in the workday profile |

## Environment

- Dirty files / changes by other authors: none (clean tree at 7de2839).
- macOS / CPU / RAM: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB.
- Xcode / Swift / SDK / scheme: Xcode 26.3 (17C529), Swift 6.2.4, SDK 26.2, swift-format 6.2.3; project `app/AIDesk.xcodeproj`, scheme `AIDesk`.
- Engine / library / CLI versions: SwiftTerm 1.99.0 (2dad6a1), GRDB.swift 7.11.1 (b83108d), ADR-011 pins unchanged.

## Implemented

(filled in as the steps finish)

## Not implemented

(filled in as the steps finish)

## Decisions

The user's decisions of 2026-10-20 (given with the phase assignment, not asked again):

1. **Soak (09.9) — at night, 8 hours, started by the user.** A script that starts the Release build itself on the fixture workday profile (bounded output), samples RAM, CPU, disk, descriptors, wakeups and processes periodically and stops everything cleanly after 8 hours. The Mac's sleep is held off by `caffeinate` bound to the test process, with no `pmset` change. Raw data in `validation/09-performance/raw/` (local, not committed). Before the night run a short version (10–15 minutes) is run and its analysis checked; then the agent stops and gives the exact command and conditions (on power, what to close, how to see that the test runs), leaves the checkpoint "waits for the night soak", and analyses the data (RAM, disk and CPU drift, rotation) the next morning.
2. **PhpStorm comparison (09.11) — yes, read-only.** RAM and CPU of the PhpStorm processes and their descendants (claude, codex, node, MCP servers) through `ps`, `top` or `footprint`; no Instruments or debugger attached to PhpStorm, nothing in it closed or changed. No new paid requests: the same set of Claude and Codex sessions idle and with the same history. The agent tells the user which windows to open and when to sample, then the same in AIDesk (Release from Finder) on the same projects. The IDE cost and the CLI cost are separated; the IDE features AIDesk lacks are listed; savings numbers only from these measurements.
3. **Branch.** `main` fast-forwarded to `origin/main` (7de2839, PR #11 with phase 08), local branch `phase-09`; no push (the user pushes and opens the PR).
4. **Carry-over.** Close RISKS Q37 and Q40 (timing tests failing in the full unit run): isolate them from the other suites or relax them to what the user sees, with the reason in `RISKS.md`, confirmed by several full runs in a row. Measure Q36 (syntax tree memory) in the workday profile.
5. **Constraints.** P-A…P-F only on fixture projects, fixture PTYs and a separate data directory; the user's data in `~/Library/Application Support/dev.aidesk.AIDesk/` is never touched; hidden agents are never stopped (SIGSTOP) for CPU numbers. Optimizations only for measured bottlenecks, each followed by the affected tests and perf-smoke. perf-smoke on the same primary screen as the phase 08 row (05f6b6b), compared with it (20%); interleaved A/B when the Mac is busy. Manual checks (night soak, PhpStorm comparison, the UI tests' Automation Mode approval, the Finder launch) are not marked done without the user's confirmation. `ACCEPTANCE.md` (A14, A21–A23, A27, A33) only from actual measurements with links to `validation/`.

## Checks

(filled in as the steps finish)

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

### 2. PhpStorm comparison (09.11) — read-only, waits for the user

(the exact window set and timing follow when step 09.11 is reached)

## Next actions

09.1–09.4: the perf-scale profiles (`Scripts/perf-scale.sh a|b|d|e`) on the target Mac.

## Completion criteria

- [ ] The 30 PTY / 1000 metadata scenario passed and was measured on the target Mac.
- [ ] There is a long soak, not only a one-minute snapshot.
- [ ] The app / runtime / CLI costs are separated; the RAM policy does not depend on the full archive size.
- [ ] The preliminary latency / CPU goals are met or the deviations are explicitly accepted; the phase is not DONE with an unanalysed critical defect.
