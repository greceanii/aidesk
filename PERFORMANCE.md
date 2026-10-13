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
- The profile is fixed: 30 fixture PTYs, 5 produce output at a defined rate, 25 wait, 1 visible terminal; warm-up 1 minute.
- Metrics: RSS of the app + runtime, RSS of descendants separately, CPU over 60 seconds of idle, p95 of switching over 20 tab switches, the number of renderers.
- Every phase from 02 adds a row to `validation/perf-smoke.md` before DONE. A regression of more than 20% against the previous row on any metric is analysed: fix it or record the accepted reason.
- The threshold and the profile are revised in phase 09; perf-smoke does not replace P-A…P-F.

## Preliminary engineering targets

These are **hypotheses to be tuned after phase 00**, not promised characteristics:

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
