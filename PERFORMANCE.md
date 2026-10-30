# Scaling and measurements

## Separate the costs

1. The UI app and the renderer.
2. Headless terminal state / PTY runtime / helper.
3. Child Claude, Codex, shell and their descendants.
4. Git, search, watchers, disk and GPU.

Show the total and the breakdown. Do not claim low RAM from a single UI PID while excluding a helper or a WebView. Do not compare an active IDE workflow with an empty new shell.

## Scenarios

| ID | Load | What we measure |
|---|---|---|
| P-S | perf-smoke: 30 fixture PTYs, 5 produce output, 25 wait, 1 visible; ≤ 5 minutes | Regressions in every phase from 02 |
| P-A | 50 projects, 1000 saved sessions, 0 processes | Cold start, metadata, search, idle |
| P-B | 30 live fixture PTYs, 25 wait, 5 produce output, 1 visible | RAM, CPU idle / output, switching |
| P-C | The same, 2 visible terminals | Split, focus, frame responsiveness |
| P-D | 60 fixture PTYs, the stream is defined and recorded | Buffer limits, disk throughput, backpressure |
| P-E | 100 create / run / close cycles | Leaks, descriptors, zombies, RSS plateau |
| P-F | 4–8 hours of a working profile | Memory growth, disk quota, wakeups |
| P-G | Several real CLIs in controlled projects | Compatibility and the user workflow |

P-D does not run 60 paid AI tasks. Fixtures imitate a stream, interactive input, silent idle and exit. P-G is limited to the necessary set of real smoke checks.

## perf-smoke (P-S)

A short regression measurement, so that architectural problems are found in the phase that introduced them, not in phase 09.

- The script `app/Scripts/perf-smoke.sh` is created in phase 02 and runs with one command on a Release build.
- The profile: 30 fixture PTYs, 5 produce output at a defined rate, 25 wait, 1 visible terminal; warm-up 1 minute. **Profile v2 (phase 09):** plus 1000 saved sessions in 50 projects of their own (records without a process), because phase 09 found a switch whose cost grew with the number of sessions, which the 30 sessions of one project could not show. `--profile v1` runs the phase 02–08 profile for a comparison with the earlier rows; the v2 rows start a new series.
- Metrics: RSS and footprint of the app + runtime, RSS of descendants separately, CPU over 60 seconds of idle, p95 of switching over 20 tab switches, the number of renderers.
- Every phase from 02 adds a row to `validation/perf-smoke.md` before DONE.
- **Threshold (revised in phase 09):** a regression is analysed when, against the previous row of the same profile on the same screen, the **footprint** grows by more than 20% (RSS is reported but not judged: memory compression on a busy Mac moved it by −44% with the footprint unchanged, row fea4e67), the **CPU** grows by more than 20%, or the **switch p95** grows by more than 20% **and** by at least two 120 Hz frames (17 ms) — at a p95 of 22 ms a 20% change is less than one frame, which the phases 05, 07 and 08 could only tell from the Mac's load with A/B runs. A row is valid only with the window visible at the start and the end of the sample (`visible True/True`); when the Mac is busy (load above the number of performance cores, 8) or a number crosses the threshold, an interleaved A/B with the previous phase's code built separately decides.
- perf-smoke does not replace P-A…P-F.

## Budgets (accepted in phase 09)

Measured on the target Mac (M2 Pro, 32 GB, macOS 15.7.4, built-in Retina display at 120 Hz), Release, with fixture programs; `validation/09-performance.md` has the runs. "Footprint" is the app process's physical footprint (it holds the runtime; there is no helper); descendants are counted apart. These are the bounds the next phases keep; a change beyond them needs an analysis like a perf-smoke regression.

| Budget | Value | Measured in 09 | Why this value |
|---|---|---|---|
| Idle CPU, nothing printing, any number of saved sessions | ≤ 0.2% of a core | 0.04% (P-A, 1000 sessions), wakeups ≤ 0.3/s | the old 1% target is met with room; 0.2% still allows a clock or a timer per minute |
| CPU with hidden output (30 live runs, 5 printing 810 B/s each, a waiting session shown) | ≤ 3% | 1.50% (P-B) | hidden terminals parse off the main thread and never draw |
| CPU with one visible streaming terminal | ≤ 12% (two: ≤ 20%) | 7.05–9.36% (perf-smoke, P-B), 15.9% with two (P-C) | SwiftTerm draws on the CPU at 120 Hz on Retina (RISKS Q27); accepted for the beta, a Metal renderer is the candidate if it must drop |
| Renderers | = visible panes | 0 / 1 / 2 | a hidden or saved session never has a view |
| Far tab switch p95 (another project), 1000 saved + 30 live | ≤ 150 ms | 65–82 ms visible (120–181 ms with the window covered on a loaded Mac) | the old target, kept; 09.6 took it from 201–457 ms |
| Near tab switch p95 (same project) | ≤ 100 ms | 42–46 ms visible | one to six frames |
| Popup key p95 over 1000–1030 sessions | ≤ 100 ms | 32–51 ms visible | the old target, kept |
| Popup opening, 1000 sessions | ≤ 150 ms | 79–101 ms | a new budget: it lists every session |
| Start with 1000 saved sessions (process start → window drawn) | ≤ 500 ms | 282–303 ms (262–292 ms empty) | restore takes 34–43 ms; the rest is the app's own launch |
| Main-thread stall during any measured stage | ≤ 100 ms | worst 17 ms (P-B), 14 ms (60 runs), 11.5 ms (a million hidden lines) | the user sees a hang above ~100 ms |
| Footprint, no process, 1000 saved sessions | ≤ 90 MB | 45–47 MB at launch, 54–71 MB after the popup and switches | metadata is ~20–25 MB per 1000 sessions (records, their views' state) |
| Footprint per hidden waiting run | ≤ 1 MB (+6 descriptors, +2 threads) | 0.47 MB (P-B ramp); ≈1.1 MB a run with full scrollback (P-D) | the scrollback of 5000 lines is the bound per run |
| Footprint per visible terminal | ≤ 70 MB | +25 MB one streaming, +60 MB the second (P-C) | drawing layers and glyph caches on the Retina screen |
| Footprint, 30 live + 1 visible + 1000 saved | ≤ 150 MB | 110 MB (P-B), 125 MB (perf-smoke v2) | base + 30 × per-run + one visible terminal |
| Footprint, 60 live | ≤ 180 MB | 127–136 MB (P-D, burst included) | |
| Open files | soft limit 10240 at launch; ≈6 per run | 386 for 60 runs | RISKS Q33; ~1500 runs before the limit |
| Create / run / close cycles | no growth of descriptors, threads, runtime entries or live objects; footprint on a plateau | 300 cycles: 26 descriptors, 7–9 threads, 0 entries, 0 objects, 69–77 MB from cycle 80 | A22 |
| Soak (8 h workday) | footprint drift after the warm-up ≤ 5 MB/h and a plateau, descriptors and threads flat, recordings ≤ their limit | night run (before 1a2c8b5): descriptors +0.04/h, threads +0.03/h, database +0.16 MB/h, recordings ≤ limit; footprint +13.6 MB/h for 4 h then −2.1 MB/h (plateau ~170 MB) — partly the kept terminals of finished sessions, fixed; 4-hour re-run on 1a2c8b5: runtime runs flat at the live 10, descriptors / threads / database flat, footprint +9.6 MB/h for 2½–3 h then −2.2 MB/h (plateau ~155 MB, resident 106 → 72 MB); 3-hour run with heap snapshots: live objects +3.3 MB/h until the server log's scrollback is full, the rest freed memory the allocator keeps after the peaks, not a leak (RISKS Q42) — **met with an accepted deviation**: the footprint drift of the first 2½–3 hours, plateau ~155 MB (the user, 2026-10-21); **phase 11 night run on 30feb93 (2026-10-28/29): met without the deviation** — footprint +2.66 MB/h after the warm-up, first quarter 141 → last quarter 158 MB, max 204 MB; descriptors +0.02/h, threads +0.01/h, database +0.15 MB/h; recordings ≤ the limit at every check (up to 9.4 MB of 8 between checks, only the live runs' uncompressed segments, which the limit never touches); main thread: 36 ticks over 100 ms in 8 h (09: 204), worst 669 ms once (`validation/11-beta-acceptance.md` T40) | a working day must not grow with the sessions it finished |
| Finished sessions off the tab row | no terminal kept once recorded in full | 40 archived: 65–82 MB (290 MB before 1a2c8b5) | the archive is not capped in real use |

The RAM policy therefore does not depend on the archive's size beyond its metadata: recordings stay on disk (read only when a history is shown), terminals keep at most 5000 lines, saved sessions have no terminal.

## Preliminary engineering targets (phase 00–08, kept for the record)

These were **hypotheses to be tuned after phase 00**; phase 09 replaced them with the budgets above:

- Idle CPU of the shell + own runtime: about 1% of one core or lower, averaged over 60 seconds with no output and no background scans. Record which tool and denominator are used.
- Metadata of 1000 sessions does not create 1000 renderers; renderer count ≤ the number of visible panes + a documented small cache.
- Switching to a ready live session: target p95 ≤ 150 ms on the target Mac after warm-up, not including the start of the CLI itself.
- Popup / search over 1000 metadata records: target p95 ≤ 100 ms; debounce and text input are not blocked.
- No unbounded RAM growth as the transcript grows; scrollback memory is limited by an explicit policy, for example an initial 5000 lines per live session, but this is only a starting setting.
- After a series of create/close there is no steady linear growth of retained objects / descriptors. The allocator RSS may not return to the initial number, so check allocations and the plateau, not a single snapshot.
- The RAM budget is set after the engine baseline: base + N × measured headless state + visible renderers. Do not assign an MB number before measuring as a proven target.

## Procedure

Build Release without a debugger for numeric comparisons; use Debug to look for causes. Record macOS, chip, RAM, Xcode, CLI and engine, power, enabled background apps, grid size, output rate, scrollback and the number of runs.

Warm-up 2 minutes, idle sample 60 seconds, at least 3 repetitions of short measurements; for latency — enough repetitions for p95, state the count explicitly. Save the raw measurement to `validation/09-performance/raw/` (locally, outside Git) and a short summary to `validation/09-performance.md`.

Tools: Instruments Time Profiler / Allocations / Leaks / Energy, available CPU / process-tree accounting tools, signposts for switch/render. Do not directly compare different definitions of RSS / physical footprint.

## Architectural measures

- Lazy / virtualized lists, one tree of the selected workspace.
- No View for every saved session.
- Batch UI updates; separate bounded I/O queues.
- Hidden terminals do not render frames, but read the PTY and maintain the ANSI state correctly.
- Archives on disk, a bounded scrollback, checkpoints only with confirmed compatibility.
- Watchers / Git refresh do not scale linearly over all closed projects.
- File search excludes generated directories and does not load the contents of the whole project into RAM.
- Do not mask the problem with SIGSTOP / kill of background agents.

## Comparison with the current workflow

With the user's consent, measure a comparable PhpStorm profile: the same cwd, CLIs, processes, roughly the same output / history. Separate the IDE cost from the agent cost. Record which IDE features are turned off or missing in AIDesk. If the comparison was not made, do not write "N times lighter".
