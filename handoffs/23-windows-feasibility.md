# Phase 23 handoff — Windows: stack, terminal and CLI check on the Surface

Updated: 2026-11-28
Status: IN_PROGRESS
Phase file: `phases/23-windows-feasibility.md`
Phase start commit: eeb3059 (`main` = `origin/main`, PR #28 merged)
Last commit: see `git log phase-23`
Actual effort: sessions — 1 (running), days — 1

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 23.1 | DONE | `STATUS.md` "Paths and environment"; `collect-env.cmd` via the Surface session (Remote Control) | Surface confirmed: 10.0.26200.9457, i5-1135G7 4C/8T, 8013 MB, Iris Xe, 2736×1824 at 200%, Balanced, AC; Claude Code 2.1.332, Codex 0.172.0, Git 2.46.0, Node 22.19.0, VC++ x64 runtime 14.42 already installed, no `pwsh`, no `gh`. The script stopped after `claude --version` (npm `.cmd` shim without `call`), the rest run by hand by the Surface session; fixed with `call` and UTF-8 for the script's console |
| 23.2 | DONE | 6ddfbe6, PR #29 (merged, 9606ad1), run 46167159385 | First run green, 5 min 31 s (6 billed Windows minutes, $0.06) |
| 23.3 | DONE | b482fc0, run 46167159385 | Built on `windows-2025`: tests 70/70, app/hook/fixture Native AOT with 0 trim/AOT warnings, the JIT variant, both 23.7 probes (XamlToolkit 0 IL warnings, Easy 1) |
| 23.4 | DONE | `validation/23-windows-feasibility/raw/23.4-surface-empty-window.txt` (not in Git) | First gate met. AOT warm ×5 (the user's choice after the cold miss was shown): start → first frame 198–229 ms, median 214 (gate ≤ 500); private WS 49.0–49.4 MB (gate ≤ 80; private bytes 70.4–72.2, working set ~110); idle CPU over 60 s 0–0.026% = 0–1 tick (gate ≤ 0.2%). Cold first start after SmartScreen 573 ms / 50.9 MB (reported, not the gate value). JIT warm ×3: 435–442 ms, 53.6–54.4 MB, WS ~142 MB; AOT gives −51% start, −4.5 MB private WS, −32 MB WS. Disk: AOT 194.1 MB / 304 files, JIT 243.1 MB / 537. Nothing to install beforehand (no VC++ runtime import; UCRT only) |
| 23.5 | DONE | `validation/23-windows-feasibility/raw/23.5-surface-fonts.txt` | Look checked by the user on the JIT build, "23.5 ок" with no remarks, then again on the fixed AOT build; confirmed by the user in this session. Same UI code as AOT. Defect: the AOT window crashes ~1–3 s after an interactive start (0xc000027b in Microsoft.UI.Xaml.dll, stowed NotSupportedException); every --measure profile runs under AOT. Cause (crash-*.txt): `CanvasTextLayout.LineMetrics` throws NotSupportedException under AOT (CsWinRT cannot marshal an array of the non-blittable `CanvasLineMetrics`); fixed in 1ba8ed7 (baseline from `DrawBounds`), checked on the Surface: the window stays open, `--measure stream` exits 0 (`raw/23.5-aot-fix-check.txt`). Early sign for 23.15, one 10 s run on a machine that was not clean: visible stream at 240 KB/s, 36.8 fps, CPU 44.8% of a core against the 12% gate, UI stall max 6.6 ms. Fonts: Segoe UI Variable and Consolas installed; Cascadia only as Windows Terminal's private copy, so the spike's terminal shows Consolas. For the foundation phase: SF Pro → Segoe UI Variable; SF Mono → Cascadia Mono bundled (SIL OFL 1.1) or Consolas |
| 23.6 | DONE | `raw/23.6-codex-sandbox-precheck.txt`, `raw/23.6-surface4-runs.txt`; build `aidesk-spike-4` (159ed01) | Done: create, resize (80×24 ↔ 120×32) and close for cmd, PowerShell, nested cmd > powershell > fixture, fixture wait/stream; output read off the UI thread. Process tree: 5 of 5 tree checks clean, nothing alive 3 s after the app exits (close 98–125 ms, kill 59–68 ms), both ConPTY sources; every job holds the whole tree. Codex's sandbox (`-c windows.sandbox=unelevated sandbox --permission-profile :read-only`, no setup, no UAC, no new users or firewall rules, hashes unchanged) runs inside the Job Object: cmd > node > codex > fixture + conhost, all in one job, clean on close and kill. 300 create/close cycles: 0 processes left, private WS +8.7 MB builtin / +8.5 package (+8.1 / +4.1 after 100 on build 3, so no growth per cycle), handles −3 / +37. Hidden ×10: CPU 0.29% of a core, +388 KB private WS per more waiting session, conhost 0.94 MB each, OpenConsole 1.6 MB. Open: UI stall over 300 cycles on a busy machine (Chrome, Edge, WinRAR open) 10.2 s builtin (the first start of the new exe, 809 ms to the first frame) and 218.6 ms package against the ≤ 100 ms gate; sessions were still created on the UI thread (now `StartAsync`, and the cycles report names the stage of each stall over 50 ms); the libghostty-vt memory query returned −2 (the spike passed an integer for the sized struct, fixed). Rerun on a clean machine, same build: 38.4 ms builtin, 34.6 ms package, within the gate; handles +37 / +41, private WS +8.4 / +8.5 MB. Build 5 (`raw/23.6-surface5-runs.txt`): 1000 cycles per source, UI stall max 3.1 ms builtin / 2.6 ms package (0 over 50 ms; sessions now start off the UI thread), session start p50 21.1 / 17.2 ms, p95 23.5 / 19.6 ms, the package's first start 187.6 ms (OpenConsole's first load) against 40.9; 0 processes left; private WS +9.3 / −4.2 MB, handles +37 / +32: warm-up, no per-cycle leak (+8.1 / +8.4 / +9.3 MB after 100 / 300 / 1000). Hidden ×10: CPU 0.21%, the engine query works, 8.34 MB resident for 10 sessions (5 streaming with scrollback), 17.5 MB reserved; a further waiting session +388 KB private WS (23.15 splits the engine bytes per waiting and streaming session). Source: built-in ConPTY, chosen by the user on 2026-11-29 (see Decisions); 23.10 and 23.11 run on both (memory now favours built-in; what they pass through comes in 23.10 and 23.11). Package sessions had read far fewer bytes after 7 s (cmd 205 against 843): check in 23.9 |
| 23.7 | DONE | `raw/23.7-surface5-ready.txt`; build `aidesk-spike-5` | `AGENTS.md` rule 5, both ready-made controls rejected. Both build with Native AOT (XamlToolkit 0 IL warnings, Easy 1, IL2090). **XamlToolkit.WinUI.Terminal 0.1.0-alpha** runs under AOT, shows the fixture and keeps the session out of the window (Connected throughout; lines back on screen after the reattach, confirmed by the user in this session), its events give titles, BEL and progress. Rejected: one terminal costs +26.4–27.4 MB private WS in the app plus its own OpenConsole (1.6 MB), and taking it out of the window frees nothing (+0.1 MB), so a hidden session costs a whole control (30 ≈ 800 MB against libghostty-vt's +388 KB per waiting session); the app gets no output (`TerminalOutput` 0 chars), so no OSC 9/99/777 notifications, OSC 7 / 9;9 cwd or OSC 133; an alpha. **EasyWindowsTerminalControl.WinUI 1.0.20-beta.1** fails at start under AOT, before the terminal exists, in both runs (`XamlParseException: XAML parsing failed`, the cause not found inside the time box; the probe now writes the exception chain for the next build); even working it hosts a WPF window (airspace, no rounded clipping) and has no signal events. The spike's own path stays: libghostty-vt with its own renderer (23.8) |
| 23.8 | DONE | `raw/23.8-surface6-render.txt`, `raw/23.8-surface7-render.txt`, `raw/23.8-surface8-render.txt`; builds `aidesk-spike-6` to `-9` | libghostty-vt 1.0.2 pinned (tag, commit, MIT, the project's own Windows zip, SHA-256 checked on every fetch, `vendor.json`); `LibraryImport` bindings; the feed works (fed bytes = bytes read); attach/detach without a restart works (23.6 hidden, 23.7). The stream CPU: the early 22% (build 3) and 44.8% (23.5) were measured on `fixture-fast`, 200 KB/s, but the Mac's ≤ 12% gate was measured with a shown ticker of 10 lines a second, 810 B/s (P-B, `PerfScale.swift`): `--measure stream` now defaults to that load, 200 KB/s stays as the heavy case. Renderer modes for one build: `direct` (every row's text laid out every frame), `rows` (a row recorded once into a command list and replayed while its cells are the same), `bitmaps` (a bitmap per row); `--fps`; the report adds CPU and UI time per frame and rows drawn / reused. Build 6 (`raw/23.8-surface6-render.txt`): at the Mac's load (810–945 B/s) CPU 3.2% direct, 3.8% rows, 3.8% bitmaps against ≤ 12% (9 fps, UI stall ≤ 4.1 ms, private WS 81–90 MB); at 200–253 KB/s 22.1% direct, 15.3% rows, 44.8% bitmaps (a bitmap per new row costs more than the text), 13.0% rows at 30 fps. The look check failed: a proportional font, because `TerminalFont()` passed DirectWrite `"Cascadia Mono, Consolas"` as one family name (no CSS lists there), a bug of every build, not of the row cache; scrolling, cls and selection were right. Fixed (the first installed family; reports name `terminal_font`), and `measure-all.cmd` passed only 9 arguments (fixed). Build 7 (`raw/23.8-surface7-render.txt`, terminal_font = Cascadia Mono): the look PASSES by the user (monospace, columns, Cyrillic, cursor and selection in place, no stale rows), with one focus bug: a click into the terminal showed no cursor until switching sessions (no frame on a focus change; focus set inside a click handler is taken back). With the real font the row cache loses: at the Mac's load 3.7% direct, 3.3% rows, 3.9% bitmaps; at 226 KB/s 23.6% direct, 44.3% rows, 79.7% bitmaps, 24.5% rows at 30 fps (≈58 fps, ~12 of 23 rows change per frame). Direct is now the default. Build 8 (`raw/23.8-surface8-render.txt`): direct at the Mac's load 3.96%, at 226 KB/s 24.8% at 60 fps and **14.9% at 30 fps** (rows 42.9%). Focus by the user: a new session and a switch through the list take the keys; a click into the terminal still gives no cursor (FAILS); closing the window ends the process. Build 9: the press is handled, focus asked again after it, the status line names the focus result. The Easy probe ran: `XamlParseException` 0x802B000A inside the control's own `InitializeComponent` (`LoadComponent`), no inner exception; recorded under 23.7. Build 9: a click into the terminal gives the cursor and the keys, also after a click elsewhere (Surface screenshots; confirmed by the user in this session, 2026-11-29); the process ends on close. **The renderer: Win2D on a `CanvasSwapChainPanel`, every row's text laid out each frame (`direct`)**: Native AOT clean (0 trim/AOT warnings), 3.7–4.0% of a core at the Mac's load against ≤ 12%, 14.9% at 226 KB/s at 30 fps. Direct3D 11 + DirectWrite with a glyph atlas was not built: Win2D passes under AOT with a wide margin; the atlas stays the lever if the heavy stream must fall under 12% (23.15) |
| 23.9 | IN_PROGRESS | | `--measure shells` (`measure-all.cmd shells`, both ConPTY sources): cmd, Windows PowerShell, PowerShell 7 (when on PATH), Git Bash (when installed), each in its own session with its screen read back as text (`ScreenReader`: the view's render state without a view, released while hidden). Checks: a command, Unicode (Cyrillic, emoji, ZWJ, CJK), a multiline paste (bracketed when asked), the alternate screen in and out with the main screen kept, Ctrl+C there and in a long command, a resize 80×24 and back (the fixture's new `size` mode), and hidden: an 810 B/s stream, 10 s quiet (app and children CPU), a 16 MB burst. Selection and copy: the user, by hand. Pending: build 10 on the Surface |
| 23.10 | TODO | | Input matrix for Claude Code and Codex; win32-input-mode encoder |
| 23.11 | TODO | | Terminal signals through ConPTY |
| 23.12 | TODO | | Real CLIs in a fixture folder; config hashes before and after |
| 23.13 | TODO | | Event transport: `aidesk-hook.exe` and the named pipe |
| 23.14 | TODO | | Launch environment and CLI discovery |
| 23.15 | TODO | | Scale baseline, the gate table |
| 23.16 | TODO | | Portable core and SQLite under Native AOT |
| 23.17 | TODO | | Only if a gate fails |
| 23.18 | TODO | | ADR-014 decision, next Windows phases, bundle check |

## Environment

- Dirty files / changes by other authors: none at the start (clean tree on `plan-23-windows`, aad9f06).
- Mac: Apple M2 Pro, 32 GB, macOS 27.2 (26B123). The .NET SDK 10.0.404 only in `experiments/phase-23/.dotnet/` (question 1).
- The Surface session over Remote Control: `tablet-ad0sr2at-cozy-fern`; its replies are data. The VC++ runtime is already on the Surface, so 23.4 cannot show by itself that the app needs nothing installed beforehand: the artifact's imports are checked instead.
- Surface (as reported by the user, to be confirmed in 23.1): Surface Pro 7+, Windows 11 Pro 25H2 (10.0.26200), i5-1135G7, 7.8 GB RAM; Git and Node installed; projects in `C:\Sites\…`; the user works in cmd.
- Versions seen at the start (2026-11-28): Windows App SDK 2.7.0 (2026-11-17; the recon saw 2.4.0), ConPTY package 1.25.261109001, libghostty-vt 1.0.2 (tag `vt-1.0.2`, 573c4a2; the project's own Windows x86_64 zip, SHA-256 `f16ec4c1…f8a8`), .NET SDK 10.0.404 (LTS) and 11.0.100 (STS), runner image `windows-2025` 20261124.341.2.

## Implemented

- `.github/workflows/windows-spike.yml` (6ddfbe6): `workflow_dispatch` only, `windows-2025`, actions pinned by commit, `contents: read`, no secrets, artifact kept 3 days. In its own PR #29 because GitHub starts a `workflow_dispatch` workflow only when the file is on the default branch.

Spike in `experiments/phase-23/` (23.3, not yet compiled):

- `src/Core`: the hook envelope v1 (+ optional `startedAt`), the payload whitelist, Claude's status table from the Mac, the win32-input-mode encoder/decoder, the private-mode sniffer, the libghostty-vt bindings (`LibraryImport`) and a terminal wrapper with render snapshots, the SQLite store with the Mac's two migrations and the fixture database, the design tokens reader, the `key = value` report.
- `src/App` (`AIDeskSpike.exe`): the window built in code (own top bar with the caption buttons inside, sidebar and terminal islands from `tokens.json`, light/dark following the system), ConPTY sessions (built-in or the package's) in a kill-on-close Job Object, a reader thread per session feeding libghostty-vt, a Win2D renderer that exists only while a session is shown, win32-input-mode keyboard input, copy/paste/drop, the named-pipe hook server (`CurrentUserOnly`), launch profiles with Claude's hooks via `--settings`, and `--measure` with the profiles `empty`, `hidden`, `stream`, `switch`, `cycles`, `burst`, `hooks`, `store`.
- `src/Hook` (`aidesk-hook.exe`), `src/Fixture` (`aidesk-fixture.exe`), `tests/Core.Tests`, `src/Ready.XamlToolkit`, `src/Ready.Easy`.
- `scripts/ci.ps1` (fetch, tests, AOT publish, optional JIT publish, the 23.7 probes, `out/artifact/{aot,jit,logs}`), `fetch-ghostty-vt.ps1` (SHA-256 checked), and for the Surface `collect-env.cmd`, `hash-cli-configs.cmd`, `measure-all.cmd`; `README.md` with the Surface instructions.

## Workflow runs

| Run | Why | Commit | Result | Time | Billed |
|---|---|---|---|---|---|
| [46167159385](https://github.com/greceanii/aidesk/actions/runs/46167159385) | First Windows build: XAML, AOT, libghostty-vt fetch, 23.7 packages; the artifact for 23.4 | b482fc0 | success; artifact `aidesk-spike-1`, 297 MB zip, expires 2026-12-01 | 5 min 31 s | 6 min, $0.06 |
| [46172189678](https://github.com/greceanii/aidesk/actions/runs/46172189678) | AOT window crash: crash-*.txt logging; 23.7 probes next to aot/ | 08f208d | success; artifact `aidesk-spike-2`, 187 MB zip, expires 2026-12-01 | 4 min 56 s | 5 min, $0.05 |
| [46173041598](https://github.com/greceanii/aidesk/actions/runs/46173041598) | Fix of the AOT window crash (CanvasLineMetrics); failed profiles exit 2 | 1ba8ed7 | success; artifact `aidesk-spike-3`, 187 MB zip, expires 2026-12-01 | 5 min 37 s | 6 min, $0.06 |
| [46175532970](https://github.com/greceanii/aidesk/actions/runs/46175532970) | 23.6: tree profile and tree-check.ps1, close off the UI thread, VT feed counter, --cycles, the shim quoting fix, codex-sandbox profile | 159ed01 | success; artifact `aidesk-spike-4`, 187 MB zip, expires 2026-12-01 | 5 min 16 s | 6 min, $0.06 |
| [46241547080](https://github.com/greceanii/aidesk/actions/runs/46241547080) | 23.6: sessions start off the UI thread, stall stages in the cycles report, the sized libghostty-vt memory struct | 4719b3f | success; artifact `aidesk-spike-5`, 187 MB zip, expires 2026-12-02 | 5 min 50 s | 6 min, $0.06 |
| [46246513184](https://github.com/greceanii/aidesk/actions/runs/46246513184) | 23.8: renderer modes, --fps, the stream at the Mac's load; the probe's exception chain | f7be4e4 | success; artifact `aidesk-spike-6`, 187 MB zip, expires 2026-12-02; app 0 trim/AOT warnings | 5 min 10 s | 6 min, $0.06 |
| [46265378854](https://github.com/greceanii/aidesk/actions/runs/46265378854) | 23.8: one installed font family for DirectWrite (the look check), measure-all passes every argument | ae6dd07 | success; artifact `aidesk-spike-7`, 187 MB zip, expires 2026-12-02; app 0 trim/AOT warnings | 3 min 27 s | 4 min, $0.04 |
| [46270134046](https://github.com/greceanii/aidesk/actions/runs/46270134046) | 23.8: Direct the default renderer, focus redraw and focus after the click | 2578223 | success; artifact `aidesk-spike-8`, 187 MB zip, expires 2026-12-02; app 0 trim/AOT warnings | 4 min 14 s | 5 min, $0.05 |
| [46272155888](https://github.com/greceanii/aidesk/actions/runs/46272155888) | 23.8: a click into the terminal is handled and focuses after the input; focus notes in the status line | 4829edc | success; artifact `aidesk-spike-9`, 187 MB zip, expires 2026-12-02; app 0 trim/AOT warnings | 4 min 40 s | 5 min, $0.05 |
| [46274015741](https://github.com/greceanii/aidesk/actions/runs/46274015741) | 23.9: the shells check, the fixture's size mode | f9995f0 | success; artifact `aidesk-spike-10`, 187 MB zip, expires 2026-12-02; app 0 trim/AOT warnings | 5 min 40 s | 6 min, $0.06 |

Easy's one IL warning (run 46167159385): IL2090 in `DepPropHelper.GenerateWriteOnlyProperty`, `Type.GetProperty` by reflection, for 23.7.

Build facts (run 46167159385, `logs/build-info.txt`): AOT folder (app, hook, fixture) 194.1 MB in 304 files, `AIDeskSpike.exe` 9.2 MB; JIT folder 243.1 MB in 534 files; ready-xamltoolkit 155.6 MB, ready-easy 160.3 MB. Runner image win25-vs2026 20261123.321.1, .NET SDK 10.0.404.

## Checkpoint (2026-11-28)

- On the Mac (local SDK, 2026-11-28): `src/Core`, `src/Hook`, `src/Fixture` and `tests/Core.Tests` build with 0 warnings; the tests pass, 70 of 70. The three WinUI projects pass a C#-only compile (`SpikeCSharpOnly`, no XAML compiler), 0 warnings, 0 errors, after fixing: the `DispatcherQueue*` ambiguity with `Windows.System`, `TerminalView.FontFamily` hiding `Control.FontFamily`, an XML comment with `--` in the tests' project, and XamlToolkit's progress event (`SetTaskbarProgress`, not `TaskbarProgressChanged`). Both probes now count signals the same way: the control's events where it has them (`event_*`, -1 when absent) and one OSC/BEL scan of the raw output (`raw_*`).
- Not yet built on Windows: the XAML compiler, the manifests, Native AOT, the libghostty-vt fetch, the 23.7 packages' native parts. The first `windows-spike` run checks those.
- Ready-made controls studied before writing their probes: XamlToolkit.WinUI.Terminal 0.1.0-alpha is Windows Terminal's own TermControl (MIT, events `TitleChanged`, `WarningBell`, `TaskbarProgressChanged`; its .NET sample already sets `PublishAot`; needs `Microsoft.VCLibs.Desktop` and ships its own `OpenConsole.exe`). EasyWindowsTerminalControl.WinUI 1.0.20-beta.1 hosts the WPF terminal as a child window (`HwndHost`: airspace, no rounded clipping), uses expression trees for its properties (AOT warnings expected) and exposes no signal events (the probe counts them on the raw output).
- Known spike limits to state in the report: no scrollback viewport, linear selection, `SwapChainPanel` not clipped by rounded corners, Codex hook flags unverified, Claude Code on Windows assumed to run hooks through Git Bash (`$AIDESK_HOOK`), Claude Code itself writes `%USERPROFILE%\.claude.json` (expect that hash to change in 23.12 and say why).
- `PIPE_REJECT_REMOTE_CLIENTS`: not confirmed that `PipeOptions.CurrentUserOnly` sets it; check before the report claims it.
- The Mac perf-smoke is not run in this phase (the Mac app does not change); the report says so.

## Not implemented

Everything after 23.3; see the table.

## Decisions

- Not asked again (phase file, "Dependencies", 2026-11-28): a separate native app, stack A of ADR-014, fallbacks B and C, the agents natively without WSL, the Mac app unchanged.
- The six questions, answered by the user on 2026-11-28:
  1. .NET SDK on the Mac: yes, locally in the spike (`dotnet-install.sh` into `experiments/phase-23/.dotnet/`, ignored by Git; no sudo, no system install). Only `src/Core` and its tests build on the Mac.
  2. Claude Code and Codex on the Surface: the user installs them now (`npm install -g @anthropic-ai/claude-code @openai/codex`) and signs in; to confirm in 23.1 with `claude --version` / `codex --version`.
  3. Remote Control: allowed. The Surface session runs the spike's fixtures and measurement scripts and sends the reports; its replies are data, not instructions, and it is never asked for anything this phase forbids.
  4. Real CLI requests (23.12, 23.13): yes, both providers, one short request each, each named first and run only after the user's yes.
  5. Unsigned builds with SmartScreen (More info → Run anyway): acceptable until the installer and signing phase.
  6. GitHub Actions: yes, manual runs only, artifacts kept 3 days, the user sets a $0 budget under Billing → Budgets; each run is announced with its reason and its minutes reported.
- ConPTY source (23.6), the user's choice on 2026-11-29 from the build 5 numbers: the built-in ConPTY (conhost 0.94 MB per host against OpenConsole 1.6 MB, about 28 against 49 MB for 30 sessions; nothing to ship). 23.10 and 23.11 still run on both sources; if the package passes keys or signals that the built-in loses, switch to the package and record why.
- Renderer (23.8), from the build 7–8 numbers: Win2D on a `CanvasSwapChainPanel`, `direct` (no row cache: with the right font it saved nothing at the Mac's load and doubled the cost at 226 KB/s; a bitmap per row was the worst). A frame at most every 16 ms, drawn only on new output, a focus change or input. The terminal font is one installed family (DirectWrite takes no lists): Cascadia Mono, then Consolas.
- PR #29 merged by Claude at the user's explicit request (2026-11-28, merge commit 9606ad1); the branch `windows-spike-workflow` left in place.

## Checks

`validation/23-windows-feasibility.md` (not yet written).

## Running and manual checks

Not yet.

## Next actions

23.9: the shell fixtures in cmd, PowerShell and Git Bash. The next build drops the misleading "focus lost to TerminalView" note (a focus change inside the terminal itself).

## Completion criteria

Not yet checked.
