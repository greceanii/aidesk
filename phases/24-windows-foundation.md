# Phase 24 — Windows: foundation and terminal

Effort: 6–9 days. Status — `../STATUS.md`. General workflow — `../START-HERE.md`.

## Goal

The first product code of the Windows app (ADR-014): the project in `windows/` with its build, tests and code rules; the Islands window in both themes; one terminal at a time with a shell, Claude Code or Codex that lives on while its view is hidden or changed. This phase does for Windows what phases 01, 02 and 14 did for the Mac, starting from what phase 23 measured rather than from the spike's code as it is: the spike was a throwaway, so each part is written again to the product's rules and keeps only what the measurements chose.

## Dependencies

Hard: 23 (GO, ADR-014 accepted with the numbers).

Decided in phase 23, not asked again: WinUI 3 + C# with Native AOT, x64, unpackaged and self-contained; libghostty-vt 1.0.2 (pinned, hash-checked) with our own Win2D renderer (`direct`); the ConPTY package `Microsoft.Windows.Console.ConPTY` (the user's choice of 2026-11-29); a Job Object per session; the win32-input-mode encoder; the CLI discovery of 23.14; Segoe UI Variable for the UI, Cascadia Mono for the terminal; builds in GitHub Actions by hand, the portable core also on the Mac; the working branch pushed without asking, `main` only through a PR (`AGENTS.md`, rule 13). Windows 11 only; no WSL.

## Questions for the user before starting

1. The terminal font: may the app ship Cascadia Mono (Microsoft, SIL OFL 1.1) inside its folder? Windows has it only as Windows Terminal's private copy; without it the terminal falls back to Consolas.
2. The workflow: a new `windows.yml` for the product, started by hand like the spike's, with the spike's workflow kept until the end of this phase and then removed through the PR. Agreed?
3. The phase needs one short paid request per CLI at most (24.11, a Claude Code and a Codex session in the product's terminal); each named first and run only after the user's yes. Agreed?

## Inputs

- [ADR-014](../decisions/ADR-014-windows-stack.md): the stack, the measured result and the Windows counterparts of ADR-002 / 003 / 005 / 006
- [validation/23-windows-feasibility.md](../validation/23-windows-feasibility.md) and [handoffs/23-windows-feasibility.md](../handoffs/23-windows-feasibility.md): every measurement and the spike items left open
- `experiments/phase-23/` (the spike's code and its `README.md`: what worked, not the code to copy unread)
- [ARCHITECTURE.md](../ARCHITECTURE.md), [CLI-INTEGRATION.md](../CLI-INTEGRATION.md) (the launch profile, the environment cleanup), [PERFORMANCE.md](../PERFORMANCE.md)
- [DESIGN-SYSTEM.md](../DESIGN-SYSTEM.md), `design/system/tokens.json`, `design/prototype/` (the main window and the terminal boards)
- The Mac phases this one repeats: [01](01-foundation.md), [02](02-terminal-runtime.md), [14](14-design-system.md)

## Steps

- **24.1** The project in `windows/`: a solution with `AIDesk.Core` (no Windows API; builds and tests on the Mac), `AIDesk.App` (WinUI 3), `aidesk-hook` (console, Native AOT; built here, used in phase 26) and the test projects. Pinned exact versions (`global.json`, central package versions; check for newer at the start and record the choice), libghostty-vt fetched by a script that checks its SHA-256. `windows` added to the bundle check's skipped folders. `windows/docs/BUILD.md`: the build on the Mac and in the workflow, the run on the Surface.
- **24.2** The code rules of the Windows app (`AGENTS.md`, rule 15): nullable reference types, warnings as errors, the .NET analyzers at a fixed level, the trim and AOT analyzers, `dotnet format --verify-no-changes`, no reflection-based serialization (source generators only). The rule text goes to `AGENTS.md` and `windows/AGENTS.md`; the workflow fails on any of them.
- **24.3** The build pipeline: `windows.yml` (`workflow_dispatch` only, actions pinned by commit, `contents: read`, no secrets, the artifact kept 3 days): format check, tests, the Native AOT publish with the warning count, the zip. Record a cold and a repeated run's minutes.
- **24.4** The window: the own top bar with the caption buttons inside it (drag and double click on its empty part), the left column and the terminal island drawn from `tokens.json` through a generated `DesignTokens` checked by a test against the file, light and dark following the system and switching without a restart, Segoe UI Variable, the minimum window size of the Mac app. The theme button no longer overlaps the caption buttons in a narrow window (a 23 spike item).
- **24.5** The session runtime: a session, its run (the process tree) and its view are three things (`AGENTS.md`, rule 6). ConPTY from the package, every run in its own Job Object (kill on close), a reader thread per run feeding libghostty-vt, the output never read on the UI thread, the size passed on resize. Input (keys, paste, drop and the terminal's own replies) goes through one queue per run and is written off the UI thread, never under the terminal's lock. A run's handles and its terminal are freed only after its reader ends, and a failed start frees what it made (the PR #30 review of the spike). Stop: Ctrl+C first, then the tree through the job after a timeout; the app's exit ends every tree. The exit code and the end time recorded.
- **24.6** The renderer: Win2D on a `CanvasSwapChainPanel`, row text laid out each frame, a frame only on new output, input or focus and at most every 16 ms; the view exists only while a session is shown. New against the spike: a scrollback viewport with the mouse wheel and the scroll bar, the cell grid clipped to the island's rounded corners, selection by drag, word and line, copy, bracketed paste when asked, a dropped file's path, the cursor styles, the colours of `tokens.json`'s terminal palette, the font size setting (10–20, 12 by default). Emoji on Git Bash's edit line drawn on black cells until Enter (a 23 spike item): found and fixed.
- **24.7** Input: the win32-input-mode encoder when the program asks for it (`CSI ? 9001 h`), VT otherwise; the emoji panel's VK_PACKET events not sent twice (the 23 fix, now seen on the Surface); Cyrillic and other layouts; Alt as Meta; IME composition shown at the cursor.
- **24.8** The launch profile: the CLI discovery of ADR-014 (a path the user set; the app's PATH, then the registry's; an npm shim resolved to its program; `cmd.exe /d /c` as the last resort, named in the UI); the environment cleanup of `CLI-INTEGRATION.md` (the agent and terminal variables of a parent removed by exact name); an explicit working folder; the shells found (cmd, Windows PowerShell, PowerShell 7 when installed, Git Bash from Git for Windows' registry path). A launch failure is shown in the session with its reason.
- **24.9** One terminal at a time in the window: a temporary session list (no projects yet; phase 25) to start a shell, Claude Code or Codex in a fixture folder, switch between them and close them. Hidden sessions keep running and keep their screen; Quit with live sessions warns first.
- **24.10** Windows perf-smoke: a profile of its own (the empty window, 10 hidden P-B sessions, one visible stream at the Mac's load, 20 switches, 100 create / close cycles), run from the app's `--measure`, the report in `validation/perf-smoke.md` under a Windows heading; the budgets of `PERFORMANCE.md` with the phase 23 metric definitions written into its Windows section. The first row is this phase's baseline and the first package measurement of the visible stream, the switch and the cycles: phase 23 measured those on the built-in ConPTY (`validation/23-windows-feasibility.md`, the ConPTY column).
- **24.11** The checks with the real CLIs on the Surface in a fixture folder: Claude Code and Codex start, take the input matrix of phase 23 (line breaks, Esc, Ctrl / Alt keys, Cyrillic, image paste, a dragged path), resize, survive a hidden view and a switch, end with the session; at most one short paid request per CLI, only after the user's yes. The global CLI files' SHA-256 before and after.
- **24.12** Documents: the Windows sections of `ARCHITECTURE.md` (the runtime, the renderer, the module boundaries), `CLI-INTEGRATION.md` (the Windows launch profile), `DESIGN-SYSTEM.md` (the fonts and the Windows controls), `TESTING.md` (what runs on the Mac, in the workflow and on the Surface). The spike's folder and workflow removed in the phase's PR (question 2).

## Checks

- The core's unit tests on the Mac and in the workflow; the code rules of 24.2 with no findings; the Native AOT publish with 0 trim/AOT warnings.
- `DesignTokens` equal to `tokens.json` (test); the user's look on the Surface in both themes against `design/prototype/`.
- The runtime on the Surface: 1000 create / close cycles and the app's exit leave no host, shell or CLI process; a hidden session under a 16 MB burst does not block its program and shows the right screen when shown again; 50 switches keep the PID and the output.
- The shells matrix of phase 23 (cmd, Windows PowerShell, Git Bash; PowerShell 7 if installed) on the product's terminal: Unicode, multiline paste, the alternate screen, resize, Ctrl+C, selection and copy.
- The real CLIs of 24.11; the global CLI files unchanged.
- Windows perf-smoke: every number within the `PERFORMANCE.md` budgets as measured in phase 23 (empty ≤ 80 MB, one more waiting session ≤ 1 MB, idle ≤ 0.2 %, P-B ≤ 3 %, one visible stream ≤ 12 %, switch p95 ≤ 100 ms, start ≤ 500 ms, stall ≤ 100 ms); a row more than 20 % worse than the phase 23 number analysed before DONE.
- `python3 validation/validate_bundle.py` passes.

## Outputs

- `windows/`: the solution, `windows/AGENTS.md`, `windows/docs/BUILD.md`
- `.github/workflows/windows.yml`
- `validation/24-windows-foundation.md`; the Windows rows of `validation/perf-smoke.md`
- The Windows sections of `ARCHITECTURE.md`, `CLI-INTEGRATION.md`, `DESIGN-SYSTEM.md`, `PERFORMANCE.md`, `TESTING.md`; `AGENTS.md` rule 15's Windows part
- `handoffs/24-windows-foundation.md`

## Completion criteria

- [ ] The app builds in the workflow from the pushed branch with the code rules enforced, and runs from the unpacked zip on the Surface with nothing installed.
- [ ] The window matches the prototype's main window in both themes; confirmed by the user on the Surface.
- [ ] A shell, Claude Code and Codex run in the product's terminal and keep running and keep their screen while hidden; the input matrix passes; no process is left after closing sessions and the app.
- [ ] Windows perf-smoke has its first row within the budgets.
- [ ] The documents of 24.12 are written and the bundle check passes.

## Out of scope

- Projects, tabs, the sessions popup, the store and restore (phase 25); hooks, statuses, Attention and notifications (phase 26).
- Files, Git, the editor, history and Timeline, the installer and signing (later Windows phases).
- Any change of the Mac app (`app/`).
- Windows 10, ARM64, WSL.
