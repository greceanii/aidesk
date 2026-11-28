# Phase 23 — Windows: stack, terminal and CLI check on the Surface

Effort: 4–6 days. Status — `../STATUS.md`. General workflow — `../START-HERE.md`.

## Goal

Get a measured answer before any product code of the Windows version is written (ADR-014):

1. whether the approved stack — WinUI 3 + C# with Native AOT, libghostty-vt as the terminal engine, ConPTY — keeps the `PERFORMANCE.md` budgets on the test machine, a Surface Pro 7+ with 8 GB of RAM;
2. whether the real Claude Code and Codex run in it natively (no WSL) with all their input specifics;
3. whether per-launch hooks reach the app without a change of the global CLI configuration;
4. whether the workflow "code on the Mac → build in GitHub Actions → check on the Surface" works, and what it costs.

The result is ADR-014 accepted with numbers, or a switch to one of its fallbacks before the main code, and the phase files of the next Windows phases written from measured facts. Everything built here is a throwaway spike, as in phase 00.

## Dependencies

Hard: 22 (the Mac app 1.1.1 is the reference for the look and the behaviour). The phase does not change `app/`.

The user's decisions of 2026-11-28, not asked again:

- The Windows version comes now, before phase 19 (Intel) and phase 18 (scenarios).
- It repeats the Mac app's look and functions as closely as the platform allows. It is a separate native app; the Mac app stays Swift and does not change for it.
- It must be as light as the Mac app: the same `PERFORMANCE.md` budgets, measured again on the Surface; many open sessions must not load the CPU or the memory.
- The stack is variant A of ADR-014, with fallbacks B (WinUI 3 + C++) and C (Rust with its own UI) if the measurements miss the budgets.
- Workflow: the code is written on the Mac, built in GitHub Actions on demand, checked on the Surface.
- The first Windows scope is the core — projects, tabs with shell / Claude Code / Codex terminals, statuses and Attention through hooks, Windows notifications, restore after a restart, the Islands look in both themes — in four phases. This is the first.
- The agents run natively in Windows; no WSL.
- The working branch of a Windows phase may be pushed without asking each time; `main` changes only through a PR (`AGENTS.md`, rule 13).

## Questions for the user before starting

1. The .NET SDK on the Mac: may it be installed (the official installer or Homebrew; a system-wide install)? With it the portable core is built and unit-tested on the Mac in seconds. Without it every test run is a GitHub Actions run: minutes, counted against the plan.
2. Before 23.10: Claude Code and Codex installed on the Surface as ordinary programs and signed in by the user (on 2026-11-28 they existed only inside the PhpStorm plugins and were not on PATH). Say when `claude --version` and `codex --version` both answer in cmd.
3. May a Claude Code session on the Surface, started by the user and linked to the Mac session through Remote Control, run the spike's fixture and measurement scripts there and send the reports back? Without it the user runs each command by hand and pastes the report.
4. The real CLI checks (23.12, 23.13) need one short paid request per provider, on the Surface, in a fixture folder. Each is named before it runs and waits for the user's yes.
5. The check builds are not signed, so Windows shows "Windows protected your PC" (SmartScreen) on the first launch and the user chooses More info → Run anyway. Is that acceptable until the installer and signing phase?
6. GitHub Actions on the private repository spends the plan's included amount (Free: $12 a month; a Windows runner costs $0.010 a minute, about 1200 minutes). Proposed: runs started by hand only, build artifacts kept 3 days, and a $0 budget set by the user under Billing → Budgets, so that nothing can be charged. Agreed?

## Inputs

- [ADR-014](../decisions/ADR-014-windows-stack.md) (proposed): the stack, the options, the revision conditions
- [PRODUCT.md](../PRODUCT.md)
- [ARCHITECTURE.md](../ARCHITECTURE.md)
- [CLI-INTEGRATION.md](../CLI-INTEGRATION.md)
- [PERFORMANCE.md](../PERFORMANCE.md)
- [DESIGN-SYSTEM.md](../DESIGN-SYSTEM.md) and `design/system/tokens.json`
- [RISKS.md](../RISKS.md) (Q51–Q56)
- [SOURCES.md](../SOURCES.md) ("Windows version")
- The Mac decisions this phase repeats on Windows: [ADR-002](../decisions/ADR-002-process-ownership.md), [ADR-003](../decisions/ADR-003-terminal-engine.md), [ADR-005](../decisions/ADR-005-agent-events.md), [ADR-006](../decisions/ADR-006-platform-distribution.md); the matrices of [validation/00-feasibility.md](../validation/00-feasibility.md)

## Steps

- **23.1** Record the environment in `STATUS.md`. The Surface: Windows edition and build, CPU, RAM, GPU, display (resolution, scale, refresh rate), power mode; the versions and absolute paths of Claude Code, Codex, Git for Windows, PowerShell and cmd; which shell the user works in. The Mac: the .NET SDK version, if question 1 allowed it. Do not print authorization configs or the whole environment.
- **23.2** The build pipeline: one workflow, `.github/workflows/windows-spike.yml`, started by hand only (`workflow_dispatch`), never on push. A Windows x64 runner; actions pinned by commit; read-only permissions; no secrets. It publishes the spike as a zip artifact kept 3 days. Record the runner image, the .NET SDK and the Windows App SDK versions, and the minutes of a cold and a repeated run.
- **23.3** The spike in `experiments/phase-23/`, with pinned exact versions (`global.json`, package versions; the recon of 2026-11-28 saw Windows App SDK 2.4.0, the ConPTY package 1.25.261109001 and libghostty-vt 1.0.2 — check for newer at the start). Three parts: a WinUI 3 app (unpackaged, self-contained, Native AOT, x64, compiled bindings only); a core library without any Windows API, so that it also builds on the Mac; a console `aidesk-hook.exe` (Native AOT). The app measures itself: `--measure <profile>` runs a profile and writes a text report next to the exe — its own memory counters, CPU time over the interval, the child processes with their memory, timings. Do not create the product folder `windows/`.
- **23.4** The empty window, Release with Native AOT, on the Surface: private working set, private bytes, working set, idle CPU over 60 seconds, start time (process start → the first frame), size on disk, and whether it runs with nothing installed for it beforehand (record any prerequisite, such as the Visual C++ runtime). Build the same window once without AOT, to know what AOT gives. This is the first gate: if the empty window alone misses its gate by more than 20%, go to 23.17 before the terminal work.
- **23.5** The look probe, to know that the Mac look is reachable: our own top bar instead of the system title bar (the window buttons inside it, dragging and double click on its empty part), two islands drawn from `design/system/tokens.json` in the light and the dark theme, following the system theme and switching without a restart. List what has no direct Windows counterpart — the fonts first (the Mac app uses SF Pro and SF Mono, which Windows does not have) — as decisions for the foundation phase.
- **23.6** A ConPTY session: create, resize, close; reading the output off the UI thread. The app owns the process tree, as ADR-002 decided on the Mac: a Job Object that ends the whole tree when the session is closed or the app dies; check it against Codex's own sandbox. Compare the two ConPTY sources — the official NuGet package (its own `conpty.dll` and `OpenConsole.exe`) and the one built into Windows 11 — on memory per session and on what they pass through (23.10, 23.11); choose one. After the app closes, no host, shell or CLI process may remain.
- **23.7** `AGENTS.md` rule 5 first: try the ready-made WinUI 3 terminal controls, half a day at most — `XamlToolkit.WinUI.Terminal` 0.1.0-alpha and `EasyWindowsTerminalControl.WinUI` 1.0.20-beta.1 — on the fixtures of 23.9: do they build with Native AOT, what does one terminal cost in memory, can a session live without a view, does the app get the OSC / BEL signals. Record why one is taken or both are rejected.
- **23.8** libghostty-vt: pin the tag and commit, record the license and how the binary is obtained (the project's own release for Windows x86_64, or built in the workflow from the pinned tag; never a third party's binary; record its hash). Bindings without reflection (`LibraryImport`). Feed the ConPTY output into its terminal state. A minimal renderer on a `SwapChainPanel`: choose between Win2D and plain Direct3D 11 + DirectWrite with a glyph atlas by Native AOT compatibility and measured CPU. Attach and detach the view without restarting the process: a hidden session keeps the state and has no renderer.
- **23.9** Shell fixtures in cmd, PowerShell and Git Bash: Unicode (Cyrillic, emoji, wide characters), multiline paste, the alternate screen, resize, Ctrl+C, selection and copy, an output stream and quiet waiting; a 16 MB burst into a hidden session.
- **23.10** The input matrix for Claude Code and Codex: Enter, Shift+Enter, Ctrl+Enter, Alt+Enter, `\` + Enter, Esc, Ctrl+C and other Ctrl+letter keys, Alt as Meta, arrows / Home / End with modifiers, a Cyrillic layout, image paste from the clipboard, drag-and-drop of a file path, the values of `TERM` / `TERM_PROGRAM` / `WT_SESSION` and their effect. Write the win32-input-mode encoder (ConPTY asks for it with `CSI ? 9001 h`; key events go as `CSI Vk;Sc;Uc;Kd;Cs;Rc _`) and record which keyboard mode ConPTY and each CLI really ask for, and what libghostty-vt's own encoder covers.
- **23.11** Terminal signals through ConPTY: which of OSC 0 / 2 (title), OSC 9 / 99 / 777 (notifications), BEL, OSC 7 and OSC 9;9 (cwd), OSC 133 (shell markup) reach the app, and whether libghostty-vt exposes them. Record examples without the content of user tasks.
- **23.12** The real Claude Code and Codex in a fixture folder on short tasks (question 4). Check the flags of the installed Windows versions: `claude --session-id <uuid>`, `--resume`, `--settings` (inline JSON against a per-launch file, given Windows command-line quoting), a hook in exec form (`command` + `args`) pointing at a real `.exe`, how per-launch hooks merge with the user's; `codex resume <id>`, `codex -c hooks.<Event>=…`, the Windows override of a hook command, the trust model for Codex hooks (the hashes from `codex app-server` `hooks/list`, as on the Mac), the sandbox mode in effect. The global configuration is not changed: SHA-256 (`certutil -hashfile`) of `%USERPROFILE%\.claude\settings.json`, `%USERPROFILE%\.claude.json`, `%USERPROFILE%\.codex\config.toml` and `%USERPROFILE%\.codex\hooks.json` before and after.
- **23.13** The event transport: `aidesk-hook.exe` gets `AIDESK_SESSION_ID` / `AIDESK_RUN_ID` from the session's environment and sends the event to the app's named pipe (`\\.\pipe\aidesk-events-<pid>`, open to the current user only, remote clients refused), in the envelope `CLI-INTEGRATION.md` describes for the Mac's socket. Two concurrent sessions do not mix. With the app closed the hook exits at once and silently; it never blocks the CLI. Measure the time from the hook's start to the event in the app: every hook event starts a process, and that is slower on Windows.
- **23.14** The launch environment: started from Explorer, from the Start menu and from an unpacked zip — PATH, the working folder, the profile. How `claude` and `codex` are found: absolute paths, `.exe` against `.cmd` shims (a shim needs `cmd /c`; a hook in exec form cannot start one). Choose the discovery way for the Windows launch profile.
- **23.15** The scale baseline, Release with Native AOT, on AC power and once on battery: the empty window; one visible terminal with a stream; 10 and 30 hidden sessions of fixture programs (5 printing 810 B/s, the rest waiting — profile P-B of `PERFORMANCE.md`); view switches; 100 create / close cycles. The app is counted apart from the ConPTY hosts and from the shells. Fill the gate table of "Checks".
- **23.16** The portable core: the hook-event decoder and the status table for one provider written in C#, with unit tests that pass on the Mac (if question 1 allowed the SDK) and in the workflow. SQLite under Native AOT: choose the library, then open, migrate and read a fixture database of the Mac app's schema — made by the test support, never the user's data.
- **23.17** Only if a gate fails: compare the failing part alone — the empty window, the renderer or the session cost — on fallback B (WinUI 3 + C++) or C (Rust), with the same fixtures and the same measurements. Not two full spikes. The user chooses with the numbers on the table.
- **23.18** Close the decision: ADR-014 accepted with the numbers, or the switch recorded; the Windows counterparts of ADR-002, ADR-003, ADR-005 and ADR-006 (process ownership, engine and version, event transport, minimum Windows and architecture) as new ADRs or parts of ADR-014; `STATUS.md` and `RISKS.md` updated. Write the phase files of the next Windows phases from the measured facts — foundation and terminal; projects, tabs and restore; statuses, Attention and notifications — and raise `PHASE_COUNT`. Give GO, conditional GO with limitations, or NO-GO.

## Checks

The gates. Memory is the app process's private working set (what Task Manager shows as "Memory"); private bytes and the working set are reported next to it. CPU is the process's CPU time over the interval divided by the wall time — percent of one logical core, not Task Manager's percent of all cores. The macOS footprint and the Windows private working set are different metrics; the report says which is compared with which (`PERFORMANCE.md`: do not directly compare different definitions).

| Gate | Value on the Surface | Where the value comes from |
|---|---|---|
| Empty window, memory | ≤ 80 MB | the idle budget of 90 MB with 1000 saved sessions, less room for the data |
| 30 hidden live sessions (P-B), memory of the app alone | ≤ 150 MB | the same budget as on the Mac |
| One more hidden waiting session, in the app | ≤ 1 MB | the same budget |
| One session outside the app (the ConPTY host; the shell apart) | reported; 30 hosts ≤ 100 MB together | new: an 8 GB machine, and the host is a Windows-only cost |
| Idle CPU, nothing printing | ≤ 0.2% of a core | the same budget |
| CPU with hidden output (P-B) | ≤ 3% | the same budget |
| CPU with one visible streaming terminal | ≤ 12% | the same budget; the spike's renderer is minimal, so a miss needs a shown way to the budget, not a finished renderer |
| View switch (attach), p95 over 20 switches | ≤ 100 ms | the near tab switch |
| Start: process start → the window drawn | ≤ 500 ms | the same budget |
| Longest stall of the UI thread in any measured stage | ≤ 100 ms | the same budget |
| Hook start → event in the app, p95 | ≤ 100 ms | new: a process start per hook event |

All gates met — GO. A gate missed by no more than 20% — conditional GO: the user decides between a Windows budget of its own and the fallback. Missed by more — 23.17 before any product code.

Other checks:

- The environment table; the workflow's run with its minutes; the artifact runs on the Surface.
- The shell / Claude Code / Codex matrix on Windows: input, line break, paste, images, resize, Unicode, exit, OSC / BEL signals, hooks, resume.
- 50 view switches: the same PID / RunID, the output continues, no orphan processes.
- A hidden session under the 16 MB burst: the program is not blocked, the screen is right after returning.
- Two concurrent sessions: hook events arrive with the right IDs.
- 100 create / close cycles and closing the app: no host, shell or CLI process left, the handle count level.
- The global CLI configuration's hashes equal before and after.
- The core's unit tests pass on the Mac (or NOT_RUN with the reason) and in the workflow.
- Every NOT_RUN with a reason. The Mac perf-smoke is not run: the phase does not change `app/`; the report says so.
- `python3 validation/validate_bundle.py` passes.

## Outputs

- `experiments/phase-23/`: the reproducible spike with build and launch instructions
- `.github/workflows/windows-spike.yml`
- `validation/23-windows-feasibility.md`: environment, the ready-made controls' verdict, the input and signal matrices, hooks, the gate table, the workflow's cost
- ADR-014 accepted (or the fallback recorded), and the Windows counterparts of ADR-002 / 003 / 005 / 006
- The phase files of the next Windows phases; `STATUS.md`, `ROADMAP.md`, `RISKS.md` updated
- `handoffs/23-windows-feasibility.md` with the GO / NO-GO recommendation

## Completion criteria

- [ ] The spike builds in GitHub Actions from the pushed branch and runs on the Surface; anything that had to be installed for it is recorded.
- [ ] The gate table holds numbers measured on the Surface; every NOT_RUN has a reason.
- [ ] Claude Code and Codex run natively in the spike's terminal; the input matrix, including line break and image paste, is recorded, or an explicit external blocker.
- [ ] A hook of each CLI reaches the app bound to the right session, with the global CLI configuration unchanged.
- [ ] No host or child process is left after closing sessions and the app.
- [ ] The user has seen the spike on the Surface — the window in both themes, the terminal with both CLIs — and confirmed it; manual checks are not marked done without that.
- [ ] ADR-014 is accepted with the numbers, or the user chose a fallback after 23.17; the phase stays IN_PROGRESS on this criterion until the user decides.
- [ ] The next Windows phases have their files and the bundle check passes.

## Out of scope

- The product Windows app (`windows/`): the full shell, projects, tabs, the store, the editor, Git, the installer, signing and updates.
- Any change of the Mac app (`app/`), its data or its tests.
- Changing the global CLI configuration, hook trust or system settings on the Surface; installing anything there without the user; WSL.
- A Windows on ARM build and Windows 10.
- More than one short paid request per provider; a load of real agents.
