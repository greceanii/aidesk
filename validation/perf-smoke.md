# perf-smoke log

The P-S regression measurement from `PERFORMANCE.md`. The script is created in phase 02 (`app/Scripts/perf-smoke.sh`); after that every phase adds one row before DONE. Release build, the same Mac and the same fixture profile. A regression of more than 20% against the previous row is analysed before DONE: fix it or record the accepted reason.

| Date | Phase | Commit | RSS app + runtime, MB | RSS descendants, MB | CPU idle 60 s, % of a core | Switch p95, ms | Renderers | Note |
|---|---|---|---|---|---|---|---|---|
