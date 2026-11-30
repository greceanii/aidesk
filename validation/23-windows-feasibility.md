# Validation report 23 — Windows: stack, terminal and CLI check on the Surface

Date / commit: 2026-11-28 – 2026-11-30, branch `phase-23` (start eeb3059; the last spike build dfdc80e, run 46368805498; the 23.16 store change 9b72388).
Environment: code on the Mac (Apple M2 Pro, 32 GB, macOS 27.2; .NET SDK 10.0.404 only in `experiments/phase-23/.dotnet/`), builds in GitHub Actions (`windows-2025`, images win25-vs2026 20261123.321.1 to 20261124.341.2, .NET SDK 10.0.404), checks on the Surface Pro 7+ (Windows 11 Pro 25H2 10.0.26200.9457, reported 10.0.26300 by the build's own probe after an update; Intel i5-1135G7 4C/8T, 8013 MB, Iris Xe, 2736×1824 at 200 %, Balanced). Release, Native AOT, x64, unpackaged, self-contained.
Engine / CLI versions: Windows App SDK 2.7.0, Win2D 1.4.0, ConPTY package 1.25.261109001 and the built-in ConPTY, libghostty-vt 1.0.2 (tag `vt-1.0.2`, 573c4a2, SHA-256 `f16ec4c1…8fa8`), `Microsoft.Data.Sqlite` 11.0.0 (SQLite 3.53.4), xunit.v3 4.0.3; Claude Code 2.1.332, Codex 0.172.0 (npm), Git for Windows 2.46.0, Node.js 22.19.0, Windows PowerShell 5.1 (no `pwsh`).
Fixture paths used: `%TEMP%\aidesk-spike\fixture` (the real CLIs and the shells), `C:\Sites\aidesk` (the CLIs' start screens only, the user's choice), the spike's own `aidesk-fixture.exe`, test databases in the test runner's temporary folder. No user project or user database was opened.

The step-by-step evidence is the handoff's step table (`handoffs/23-windows-feasibility.md`); this report is the summary. Raw reports in `validation/23-windows-feasibility/raw/` (not in Git).

| ID | Command / steps | Expected result | Actual result | Status |
|---|---|---|---|---|
| T01 | `collect-env.cmd` on the Surface (23.1) | The environment recorded without secrets | `STATUS.md` "Paths and environment"; the script fixed for npm shims (`call`) | PASS |
| T02 | `windows-spike.yml` by hand (23.2) | Builds from the pushed branch, artifact kept 3 days | 22 runs, all green, 3.5–5.9 min, about 119 billed minutes ($1.19 at list price); app 0 trim/AOT warnings | PASS |
| T03 | `scripts/ci.ps1` in the workflow: tests, AOT publish of app, hook, fixture (23.3) | 0 warnings, tests green | tests 93/93 on build 22; app, hook and fixture Native AOT, 0 trim/AOT warnings | PASS |
| T04 | `--measure empty` ×5 warm, JIT ×3 (23.4) | ≤ 80 MB, ≤ 500 ms, ≤ 0.2 % | 49.0–49.4 MB, 198–229 ms, 0–0.026 %; JIT 53.6–54.4 MB, 435–442 ms; nothing to install beforehand | PASS |
| T05 | The look probe in both themes (23.5) | Own top bar, islands from `tokens.json`, live theme switch | Confirmed by the user ("23.5 ок") on JIT and on AOT; the AOT crash in `CanvasTextLayout.LineMetrics` found and fixed | PASS |
| T06 | ConPTY sessions in Job Objects, 300 and 1000 create / close cycles (23.6) | No process left, no growth per cycle, stall ≤ 100 ms | 0 left on both sources; +8–9 MB warm-up then flat; stall 3.1 / 2.6 ms; Codex's sandbox inside the job | PASS |
| T07 | The ready-made controls, half a day (23.7) | A verdict with reasons | Both rejected (XamlToolkit: +27 MB per terminal, nothing freed when hidden, no output to the app; Easy: `XamlParseException` under AOT) | PASS |
| T08 | libghostty-vt feed and the renderer modes (23.8) | Feed = read bytes; a renderer that fits ≤ 12 % | Win2D `direct`: 3.7–4.0 % at the Mac's load; 14.9 % at 226 KB/s, 30 fps; look and focus confirmed by the user on build 9 | PASS |
| T09 | `--measure shells`, cmd / PowerShell / Git Bash on both sources (23.9) | Every check passes | All pass except Git Bash on the built-in ConPTY: a typed emoji becomes U+FFFD (the package passes); selection and copy by the user | PASS (package) |
| T10 | `--measure keys`, `cli-modes`, the user's matrix in both CLIs (23.10) | Exact keys and modes recorded | win32-input-mode 47/47 on both sources; both CLIs ask for `?9001h`; the user: line breaks, Esc, Ctrl / Alt keys, Cyrillic, image paste, dragged path all work | PASS |
| T11 | `--measure signals` (23.11) | Which signals reach the app | All OSC and BEL on both sources; the built-in rewrites OSC 2 as OSC 0; libghostty-vt reports all but OSC 99 | PASS |
| T12 | `--measure cli`, the real CLIs, three paid prompts after the user's yes (23.12) | Flags, hooks, resume, global files unchanged | Claude `--session-id` / `--settings` / exec-form hook / `--resume`; Codex `-c` hooks via PowerShell 5.1 with `app-server` trust, `codex resume`; `settings.json`, `config.toml`, `hooks.json` hashes unchanged, `.claude.json` only Claude's own bookkeeping | PASS |
| T13 | `--measure hooks`, two concurrent sessions, 80 events (23.13) | p95 ≤ 100 ms, nothing mixed, remote refused | p95 71 ms (68 / 78 in 23.15), 40 / 40 per session, 20 at once delivered, remote client refused by `PIPE_REJECT_REMOTE_CLIENTS` | PASS |
| T14 | `--measure launch` from a console, Explorer and the Start menu (23.14) | The environment and the CLI discovery chosen | Registry PATH from Explorer / Start, no HOME; shims resolved to `claude.exe` and `node.exe codex.js`; discovery chosen (ADR-014) | PASS |
| T15 | `measure-all.cmd` on AC and on battery (23.15) | Every gate of the phase file | Every gate met, both runs (below; the ConPTY source of each row is named there) | PASS |
| T16 | `dotnet-local.sh run --project tests/Core.Tests` on the Mac (23.16) | The core's tests pass on the Mac and in the workflow | 96/96 on the Mac (0.2 s); 93/93 in the workflow on build 22 (the 3 new store tests after it); 111/111 on the Mac and in build 23 after the PR #30 review fixes | PASS |
| T17 | Fallback B or C (23.17) | Only if a gate fails | No gate failed | NOT_RUN (not needed) |
| T18 | `python3 validation/validate_bundle.py` (23.18) | PASS with 27 phases | See "Code quality" | PASS |

## Performance, if measured

The gate table, `measure-all.cmd` with build 22, 2026-11-30, about 12 minutes per run, no typing; P-B = 30 sessions of the fixture program, 5 printing 810 B/s and 25 waiting. Memory: the process's private working set (Task Manager's "Memory"), with private bytes and the working set in the raw reports. CPU: the process's CPU time over the interval divided by the wall time, percent of one logical core (`GetProcessTimes`, 15.6 ms ticks: 0 means under one tick). ConPTY: the column says which source each number comes from. The app's default is the built-in one, and in build 22 `measure-all.cmd` ran only the hidden-session profiles on both sources. The package that ADR-014 chose was therefore measured in fewer rows; see "Limitations". The Mac's footprint and the Windows private working set are different metrics: the gates are budgets from `PERFORMANCE.md`, not a like-for-like comparison.

| Gate | Budget | ConPTY | AC | Battery |
|---|---|---|---|---|
| Empty window, memory | ≤ 80 MB | none (no session) | 49.5 MB | 49.9 MB |
| 30 hidden live sessions (P-B), the app alone | ≤ 150 MB | both | 84.3 built-in / 85.1 package | 84.4 / 85.3 MB |
| One more hidden waiting session, in the app | ≤ 1 MB | both | 0.14–0.58 MB | 0.13–0.55 MB |
| 30 ConPTY hosts together (shells apart: 36–38 MB) | ≤ 100 MB | both | 28.0 conhost / 49.2 OpenConsole | 28.1 / 47.6 MB |
| Idle CPU, nothing printing | ≤ 0.2 % | none (no session) | 0 % | 0 % |
| CPU with hidden output (P-B, 30) | ≤ 3 % | both | 0.078 % | 0.286 % |
| One visible streaming terminal | ≤ 12 % | built-in only | 3.75 % | 4.48 % |
| View switch p95 (50 switches) | ≤ 100 ms | built-in only | 4.6 ms | 14.0 ms |
| Start → the first frame | ≤ 500 ms | both | 171–234 ms (package 171–193) | 290–348 ms (package 290–292) |
| Longest UI-thread stall, any stage | ≤ 100 ms | built-in; package in the hidden runs | 2.86 ms (package ≤ 0.59) | 3.76 ms (package ≤ 1.14) |
| Hook start → event, p95 | ≤ 100 ms | built-in only | 68 ms | 78 ms |

All gates met: **GO** by the phase file's rule. The closest is the start on battery (30 % of its budget left). Other numbers from the same runs, all on the built-in ConPTY: 100 create / close cycles, no job process left, +4 MB and +33 handles; a 16 MB burst into a hidden session read in 2.0–2.7 s with the program finished and the screen right; a further waiting session costs about 0.5 MB in libghostty-vt's state; disk about 205 MB in 325 files. The package's 1000 create / close cycles were measured in 23.6 (build 5): no process left, longest UI stall 2.64 ms. The heavy stream (226 KB/s, not a gate): 14.9 % at 30 fps (23.8). Raw: `raw/23.15-surface22-ac.txt`, `raw/23.15-surface22-battery.txt`.

## perf-smoke (from phase 02)

Row added to `validation/perf-smoke.md`: no. The phase does not change `app/` (only `experiments/phase-23/`, the workflow and the plan), so the Mac perf-smoke is not run.

## Code quality

The spike is a throwaway: `dotnet build` of `src/Core`, `src/Hook`, `src/Fixture` and the tests with 0 warnings on the Mac; the WinUI projects pass a C#-only compile on the Mac (`SpikeCSharpOnly`) with 0 warnings; the workflow's Native AOT publish of the app with 0 trim/AOT warnings. No formatter or analyzer rule was set for the spike: the Windows app's code rules are a step of its foundation phase (`AGENTS.md`, rule 15). `python3 validation/validate_bundle.py`: PASS, 27 phases. Self-review of the phase diff: no secrets, no user paths (reports show `%USERPROFILE%` and `<user>`), no debug switches left on.

## Manual checks

By the user on the Surface, each confirmed in this phase's session:

- 23.5: the window in both themes, the own top bar, the live theme switch (JIT and AOT).
- 23.7: XamlToolkit's terminal lines back after a reattach.
- 23.8: the terminal's look (monospace, Cyrillic, cursor, selection) on build 7; a click into the terminal gives the cursor and the keys, on build 9.
- 23.9: selection and copy (Ctrl+Shift+C into Notepad) in cmd, Windows PowerShell and Git Bash.
- 23.10: in Claude Code and in Codex: Shift / Ctrl / Alt+Enter as a new line, arrows and their modifiers, Home / End, Ctrl+A / E / W / U, Alt+B / F, `/` and Esc, image paste, a dragged file's path; the Git Bash emoji checks on builds 14 and 15.
- 23.12: Claude's folder question answered once; the three paid prompts approved one by one.
- 23.14: the Start menu shortcut made by hand (to be removed by the user).
- 23.15: the charger unplugged for the battery run.

## Limitations

- ConPTY source. ADR-014 chose the package (23.10), but the app's default stayed the built-in one. In 23.15 only the hidden-session profiles ran on both sources. The visible stream, the view switch, the 100 cycles, the burst, the shells and the hooks ran on the built-in ConPTY only, so their gates were not measured on the package. The package's 1000 cycles were measured in 23.6. Where both were measured, the package costs about 21 MB more for 30 hosts (49 against 28 MB). Its other numbers are within about 1 MB, a few tenths of a percent of CPU or a fraction of a millisecond of the built-in ones, and it starts sooner. Every gate keeps a wide margin. The GO stands on that reading; it is not a package measurement. After the review of PR #30, `measure-all.cmd` runs every session profile on both sources. The rows still missing come from the next Surface run or, at the latest, from phase 24's perf-smoke on the package.
- After build 22, the review of PR #30 changed the code: input to a session is written off the UI thread through one queue, a session's handles and terminal are freed only after its reader ends, a failed start frees what it made, a hook pipe that sends no line no longer stops the listener, and the store closes the file when opening fails. These changes were checked with the core's tests on the Mac and in build 23 (111 / 111, 0 warnings, run 46383803107). They were not measured on the Surface.
- One machine. The Surface Claude session (Remote Control) and Tabby were open during the scale runs; the session stayed idle.
- The battery read 100 % for the whole 12-minute run: the cost in charge is not measured.
- The visible-stream gate uses the Mac's load (810 B/s); at 226 KB/s the minimal renderer costs 14.9 % at 30 fps, above 12 %. The glyph atlas on Direct3D 11 is the measured lever if the product needs heavy streams under the budget.
- Claude results in 23.10, 23.11 and builds 17–18 ran with the parent Claude session's variables inherited; from build 19 every launch removes them, and the 23.12 resume was rechecked that way.
- Codex sent no OSC 9 in 23.12 (the window had focus); no BEL or OSC 9 / 777 was seen from a CLI without a task.
- The user has no hooks of their own: the merge with per-launch hooks was seen against project hooks.
- No second Windows user account to try the pipe against; the remote refusal was checked over the loopback `\\<machine>\pipe\` path.
- The Explorer case was `explorer.exe <exe>` from a console, not a mouse double click; the store ran on the Surface with the first two Mac migrations (the four, added in 23.16, are DDL through the same code; the next build runs them).
- Spike items left for the foundation phase: emoji on Git Bash's edit line drawn on black cells until Enter; the VK_PACKET fix not yet seen on the Surface; the theme button overlapping the caption buttons in a narrow window; no scrollback viewport; linear selection; the `SwapChainPanel` not clipped by rounded corners.
- Windows 10, ARM64, a signed build and a long-running Explorer with a stale environment were not tested.
