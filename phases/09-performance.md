# Phase 09 — Scale, resources and optimization

Effort: 2–4 days plus soak. Status — `../STATUS.md`. General workflow — `../START-HERE.md`.

## Goal

Prove moderate app overhead at full scale and no resource growth during long operation. Regressions during development have already been tracked by perf-smoke; this phase is the full scale, the soak and the final budgets.

## Dependencies

Hard: 05, 06, 07, 08 (finished functionality is measured).

## Inputs

- [PERFORMANCE.md](../PERFORMANCE.md)
- [ARCHITECTURE.md](../ARCHITECTURE.md)
- [TESTING.md](../TESTING.md)
- [PRODUCT.md](../PRODUCT.md)
- [ACCEPTANCE.md](../ACCEPTANCE.md)
- [validation/perf-smoke.md](../validation/perf-smoke.md)

## Steps

- **09.1** Analyse the perf-smoke log: trends and accepted deviations of past phases.
- **09.2** A reproducible dataset of 50 projects / 1000 saved sessions and fixture runtime profiles P-A…P-F.
- **09.3** Record the Release build, the Mac, the output rate, the scrollback, the renderer count, the RAM / CPU method and the process tree.
- **09.4** Measure cold / warm start, popup search, far-tab switch p50 / p95, idle CPU, base RAM and the per-session headless cost.
- **09.5** Profile the MainActor, SwiftUI list invalidation, terminal render surfaces, watcher / Git churn, I/O queues and the AttentionCenter event flow.
- **09.6** Fix the measured bottlenecks: lazy list / tree, batching, disk segments, cache eviction; do not do a premature total rewrite.
- **09.7** Run 30 PTYs and split, then the extended 60 fixture PTY profile. Hidden PTYs keep draining.
- **09.8** 100 create / run / close cycles: descriptors / zombies and retained state, taking the allocator RSS behaviour into account.
- **09.9** A 4–8-hour soak with bounded output: RAM / disk / CPU drift and disk rotation behaviour.
- **09.10** Accept or revise the preliminary budgets from the measurements, record the reasons and limits; update the perf-smoke threshold if needed.
- **09.11** If a comparable user workflow is available, compare the PhpStorm overhead. Without a baseline, do not claim numeric savings.
- **09.12** Save the summary and a short report that accounts for the helper and descendants; raw traces — locally in `validation/09-performance/raw/`. Repeat the affected smoke tests after optimizations.

## Checks

- P-A…P-F with actual results and a summary of the raw measurements.
- The UI is responsive with five active streams and 25 silent PTYs.
- Invisible sessions are not frozen for the sake of lower CPU.
- No steady leak of retained objects / descriptors; the archive and history are bounded.

## Outputs

- A load harness / fixtures in `app/`
- `validation/09-performance.md` with the summary; raw traces locally
- Refined budgets and limits in `PERFORMANCE.md`
- Handoff

## Completion criteria

- [ ] The 30 PTY / 1000 metadata scenario passed and was measured on the target Mac.
- [ ] There is a long soak, not only a one-minute snapshot.
- [ ] The app / runtime / CLI costs are separated; the RAM policy does not depend on the full archive size.
- [ ] The preliminary latency / CPU goals are met or the deviations are explicitly accepted; the phase is not DONE with an unanalysed critical defect.

Related criteria: A14, A21–A23, A27, A33.

## Out of scope

- A mass paid AI load, SIGSTOP / kill of hidden agents.
- A claim of "N times lighter" without comparable measurements.
