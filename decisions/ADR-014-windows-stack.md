# ADR-014 — The Windows version: a separate native app and its stack

Date: 2026-11-28
Status: accepted 2026-11-30 with the numbers of phase 23: every gate met on the Surface, on AC and on battery (`validation/23-windows-feasibility.md`). The user approved the direction and the stack on 2026-11-28; no fallback was needed.
Phase: 23

## Context and requirement

The user asked for a Windows version of AIDesk now, before the Intel build (phase 19) and the scenarios (phase 18). The user's words, 2026-11-28, in short:

- The test machine is a Microsoft Surface Pro 7+ with Windows 11 Pro. The Windows version repeats the Mac app's look and functions as closely as possible.
- The technology is the agent's choice, on one condition: the app is as optimized as the Swift one — it does not load the CPU and the RAM, stays fast, and does not eat resources with many open sessions.
- The Mac app stays Swift and does not change. The Windows version is a separate native app. The `PERFORMANCE.md` budgets are the same, measured again on the Surface. Data and logic are written again for Windows; the database format and the session model stay similar.
- The code is written on the Mac, built in GitHub Actions on demand, and checked on the Surface.
- The first scope is the core: projects, tabs with shell / Claude Code / Codex terminals, statuses and Attention through hooks, Windows notifications, restore after a restart, the Islands look in both themes.

This changes a confirmed requirement: `PRODUCT.md` R01 said "macOS desktop app only", and `AGENTS.md` rule 4 named one stack.

The Surface as reported by the user on 2026-11-28 (confirmed in 23.1): Windows 11 Pro 25H2 (10.0.26200), Intel i5-1135G7 (4 cores / 8 threads, x64), 7.8 GB of RAM. The machine is weaker than the target Mac (M2 Pro, 32 GB) and has a quarter of its memory, so the memory budgets are the hard part.

## Options

Found by a web recon on 2026-11-28 (`SOURCES.md`, "Windows version"). Nothing was built or measured by us yet: every number below is somebody else's and is replaced by phase 23 (`AGENTS.md`, rule 17).

The app shell:

- **A. WinUI 3 (Windows App SDK) + C# on .NET with Native AOT.** The native Windows UI kit; Native AOT is supported by the Windows App SDK since 1.6 (latest seen: 2.4.0, 2026-08-13) and removes the JIT and most of the runtime's memory. Unpackaged, self-contained deployment. Reported idle memory of real WinUI 3 Native AOT apps: 67–115 MB; no clean number for an empty window was found. The core (data, statuses, hook protocol, Attention queue) is plain C# that builds and runs its unit tests on the Mac; the UI and ConPTY parts build only on Windows. Cost: medium.
- **B. WinUI 3 + C++ (C++/WinRT).** The same UI kit without the .NET runtime: the lowest memory WinUI 3 can give. Cost: high — slower to write and to review, nothing builds or tests on the Mac.
- **C. Rust with its own UI** (drawn on the GPU, no system UI kit). The lowest memory and CPU overall, and the terminal renderer and the UI share one drawing path. Cost: the highest — every control, the accessibility and the Windows look are ours.
- **Rejected: Electron, Tauri, a web terminal in a WebView.** The browser processes cost the memory this version must save; the same reason as on the Mac (`SOURCES.md`, "Shell alternatives considered").
- **Rejected: Swift on Windows.** The WinUI bindings for Swift are partial and pinned to a preview of the Windows App SDK 1.5; `AIDeskCore` imports Darwin in 19 files; SwiftTerm and GRDB would each need their own Windows check. Sharing the code would cost more than writing the core again.

The terminal:

- **A ready-made WinUI 3 terminal control.** Microsoft publishes no supported one. The community ones are raw: `XamlToolkit.WinUI.Terminal` 0.1.0-alpha (one version, 2026-08-02, a port of Windows Terminal's control), `EasyWindowsTerminalControl.WinUI` 1.0.20-beta.1 (2026-07-16), `WindowsTerminal.WinUI3.Control` (stale since 2022).
- **libghostty-vt 1.0** (released 2026-11-06, latest 1.0.2, MIT): a stable C API, Windows x86_64 in the project's own tests, no threads of its own, already embedded by others. It parses the output and holds the screen state. The renderer, the input layer and the selection are the host's.
- **The pseudoterminal: ConPTY**, from the official NuGet package `Microsoft.Windows.Console.ConPTY` (Microsoft, MIT, 1.25.261109001 of 2026-11-11) or the one built into Windows 11. One host process per session: reported at about 1.4–2.3 MB private and about 11 MB of working set, so 30 sessions cost 45–70 MB outside the app. There are reports of leaked host processes in the agents' own Windows builds.
- **Keys.** Under ConPTY the kitty keyboard protocol does not pass end to end; exact keys (Shift+Enter, Esc, Ctrl+Enter) go through win32-input-mode. libghostty-vt's key encoder documents the legacy and the kitty encodings only.

The CLIs: Claude Code and Codex both run natively on Windows without WSL. Claude Code's hooks have an exec form that starts a real `.exe` with no shell; Codex has a Windows override for a hook command and the same events as on the Mac. The Mac mechanism (ADR-005: per-launch hooks, a bundled `aidesk-hook`, a local socket, binding by session and run ID) carries over with a named pipe in place of the unix socket.

## Decision

**Option A**: WinUI 3 + C# with Native AOT; libghostty-vt as the terminal engine with our own GPU renderer on a `SwapChainPanel`; ConPTY; our own win32-input-mode key encoder; per-launch hooks through a bundled `aidesk-hook.exe` and a named pipe.

Boundaries and consequences:

- A separate app in the same repository (ADR-007): the spike in `experiments/phase-23/`, the product code in `windows/` from the foundation phase on. `app/` does not change for it.
- The same model as on the Mac — projects, workspaces, sessions, runs, the status machine, the Attention queue — and the same database schema where the platform allows, so that both apps can be reasoned about together. The two apps do not share a database file or sync.
- x64 only at first (the Surface). Unpackaged, self-contained, unsigned check builds; the installer and signing are a later phase.
- `AGENTS.md` rule 5 holds in its meaning: the engine is ready-made (libghostty-vt). The renderer and the input layer are ours only because no supported WinUI 3 terminal control exists; phase 23 tries the community controls first (23.7) and records the verdict.
- The budgets of `PERFORMANCE.md` are the target. Phase 23 turns them into gates measured on the Surface. Fallback order if they fail: B for the shell's memory, C if the renderer or the whole app misses; only the failing part is compared first (23.17), and the user chooses with the numbers.
- Builds run in GitHub Actions, started by hand. On the private repository they spend the plan's included amount (Free: $12 a month; a Windows runner $0.010 a minute — about 1200 minutes).

What phase 23 left open in this list on 2026-11-28 is answered under "Phase 23 result" below.

A change of requirements is needed and is part of this plan change: `PRODUCT.md` R01 and "What is not included yet"; `AGENTS.md` rules 3, 4, 5, 12, 13, 15, 17.

## Phase 23 result

Measured on the Surface Pro 7+ (Windows 11 Pro 10.0.26200, i5-1135G7, 8 GB) with the spike's Release build under Native AOT (`experiments/phase-23/`, build `aidesk-spike-23`, after the PR #30 review fixes, 2026-11-30), AC / battery. Memory is the process's private working set; CPU is percent of one logical core. A cell with two numbers gives the built-in ConPTY first and the package second; the empty window and the idle CPU have no session. Build 22, measured before, agrees within noise.

| Gate | Budget | AC | Battery |
|---|---|---|---|
| Empty window, memory | ≤ 80 MB | 49.9 MB | 49.9 MB |
| 30 hidden live sessions (P-B), the app alone | ≤ 150 MB | 84.1 / 84.8 MB | 84.5 / 84.8 MB |
| One more hidden waiting session, in the app | ≤ 1 MB | 0.40–0.54 / 0.18–0.48 MB | 0.32–0.52 / 0.20–0.49 MB |
| 30 ConPTY hosts together (shells apart: 36–37 MB) | ≤ 100 MB | 28.0 / 47.7 MB | 28.0 / 47.7 MB |
| Idle CPU, nothing printing | ≤ 0.2 % | 0 % | 0.026 % (one clock tick) |
| CPU with hidden output (P-B, 30) | ≤ 3 % | 0.234 / 0.26 % | 0.156 / 0.286 % |
| One visible streaming terminal (the Mac's 810 B/s) | ≤ 12 % | 3.70 / 3.44 % | 4.69 / 4.32 % |
| View switch p95 (50 switches) | ≤ 100 ms | 5.1 / 5.1 ms | 15.9 / 12.8 ms |
| Start → the first frame, with sessions | ≤ 500 ms | 189–234 / 186–252 ms | 293–345 / 294–358 ms |
| Start → the first frame, the empty window | ≤ 500 ms | 401 ms (the new exe's first start) | 369 ms |
| Longest UI-thread stall, any stage | ≤ 100 ms | 3.17 / 2.74 ms | 7.76 / 6.32 ms |
| Hook start → event, p95 | ≤ 100 ms | 65 / 65 ms | 80 / 78 ms |

What the open questions of 2026-11-28 became:

- **The empty window:** 49–50 MB private working set (71–72 MB private bytes, about 112 MB working set); Native AOT gives −51 % start and −32 MB working set against the JIT build; nothing to install beforehand (UCRT only). Disk: about 205 MB in 325 files, unpacked.
- **The terminal:** both community WinUI 3 controls rejected (23.7: XamlToolkit costs about 27 MB per terminal and frees nothing when hidden, and gives the app no output; Easy fails at start under AOT). libghostty-vt 1.0.2 with our renderer: **Win2D on a `CanvasSwapChainPanel`**, each row's text laid out each frame, a frame at most every 16 ms and only on new output, focus or input; 3.7–4.5 % of a core at the Mac's load, 14.9 % at 226 KB/s at 30 fps (the glyph atlas on Direct3D 11 stays the lever for heavy streams). A hidden session has no renderer; its engine state costs about 0.5 MB.
- **ConPTY:** the package `Microsoft.Windows.Console.ConPTY` 1.25.261109001 (`conpty.dll` + `OpenConsole.exe` shipped with the app), the user's choice of 2026-11-29: the built-in ConPTY splits a typed emoji for Git Bash; the package passes it whole and passes titles and the CLIs' colour queries as sent. About 1.6 MB per host (conhost 0.94).
- **Keys:** ConPTY asks for win32-input-mode (`CSI ? 9001 h`) at the start on both sources, and both CLIs work through it: our encoder passes 47 of 47 keys, and the user's matrix (Shift / Ctrl / Alt+Enter, Esc, Ctrl+letters, Alt+B / F, arrows with modifiers, Cyrillic, image paste, a dragged path) works in Claude Code and Codex.
- **Signals:** every OSC (0 / 2, 7, 9, 9;4, 9;9, 99, 133, 777, 7501) and BEL reach the app; libghostty-vt reports all but OSC 99, which the app parses itself.
- **Hooks:** per-launch only, the global files unchanged. Claude Code 2.1.332 through `--settings` with a hook in exec form (`command` + `args`, the real `aidesk-hook.exe`); Codex 0.172.0 through `-c` with `command_windows` run by Windows PowerShell 5.1 (`& "<hook>"`) and the trust from `app-server` `hooks/list`. `--session-id` / `--resume` and `codex resume <id>` work.
- **SQLite:** `Microsoft.Data.Sqlite` 11.0.0 with `SQLitePCLRaw.bundle_e_sqlite3` 3.0.5 (its own SQLite 3.53.4), 0 trim/AOT warnings; the Mac's four migrations as SQL in GRDB's `grdb_migrations` table.
- **Fonts:** SF Pro → Segoe UI Variable; SF Mono → Cascadia Mono, bundled (SIL OFL 1.1; Windows has it only inside Windows Terminal), Consolas when it is missing. DirectWrite takes one family name, never a list.
- **The workflow:** 22 manual runs of `windows-spike.yml`, 3.5–5.9 min each, about 119 billed minutes ($1.19 at the list price, inside the plan's included amount).

Limits of these numbers: one Surface; the Surface Claude session and Tabby were open during the scale runs; the battery read 100 % throughout, so the charge cost is not measured; the visible-stream gate is measured at the Mac's load (the heavy stream is reported apart); no second Windows user account to try the pipe against.

## Windows counterparts of the Mac decisions

These parts replace, for the Windows app only, what ADR-002, ADR-003, ADR-005 and ADR-006 decide for the Mac. Each names what phase 23 measured and what the Windows foundation phase still builds.

**Process ownership (ADR-002).** The same policy: the app owns its sessions and their whole process tree; closing the window and Quit end them after a warning; after a crash the history and the provider's own resume (`claude --resume <id>`, `codex resume <id>`), never a reattach. Mechanism: every session's tree in its own Job Object with `JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE`, so the kernel ends the tree when the app's handle goes, also on a crash; measured in 23.6 and 23.15: 1000 create / close cycles per ConPTY source and closing the app left no host, shell or CLI process, Codex's sandbox included. Codex's "Hooks need review" screen ignores Ctrl+C, so a stop ends the tree through the job, as on the Mac after a timeout. One AIDesk per data folder: an exclusive lock on a file in the data folder (the kernel releases it with the process), as the Mac's `flock`; built and tested in the restore phase.

**Terminal engine and version (ADR-003).** libghostty-vt 1.0.2, tag `vt-1.0.2`, commit 573c4a2, MIT, the project's own `x86_64-windows-gnu` zip checked against its SHA-256 (`f16ec4c1…8fa8`) on every fetch, never a third party's binary; bindings by `LibraryImport`, no reflection. ConPTY from the package above. The renderer (Win2D 1.4.0) and the win32-input-mode encoder are ours. Session environment: no `TERM` / `TERM_PROGRAM` of the app's own (the Mac's values changed none of the modes the CLIs ask for, 23.10), the parent's agent and terminal variables removed as on the Mac (`CLI-INTEGRATION.md`'s list). An update of the engine or the package repeats the shells, keys and signals checks of phase 23.

**Agent events (ADR-005).** The Mac's mechanism with a named pipe in place of the unix socket: `\\.\pipe\aidesk-events-<pid>`, created by `CreateNamedPipeW` with `PIPE_REJECT_REMOTE_CLIENTS` (the only setting that refused a client over `\\<machine>\pipe\`; .NET's `CurrentUserOnly` does not), the first instance with `FILE_FLAG_FIRST_PIPE_INSTANCE` (a name taken first by another process is noticed and not listened next to), a protected DACL for the current user with network logons denied, several instances listening. The bundled `aidesk-hook.exe` (Native AOT) reads `AIDESK_SESSION_ID` / `AIDESK_RUN_ID` and the pipe name from the session's environment, sends the Mac's envelope v1 (plus `startedAt`) in one line, writes nothing and exits 0; with the app closed it exits at once, with the PID alive but no pipe after the 500 ms connect timeout. Measured: p95 68–78 ms from the hook's start, two concurrent sessions never mixed, 20 at once all delivered. CLI discovery for the launch profile (23.14): a path the user set, else the app's PATH and then the registry's PATH (machine + user, expanded) in cmd's order; an npm shim resolved to its program (`claude.exe`; `node.exe` + `codex.js`) and started directly; `cmd.exe /d /c` only as the last resort, named in the UI; an explicit working folder for every session.

**Minimum Windows and architecture (ADR-006).** Windows 11, x64 only, as tested: 10.0.26200 (the Surface's 25H2); the manifest names Windows 10's `supportedOS` GUID, which Windows 11 shares, and the build targets 10.0.19041, but nothing older than 26200 is tested, so Windows 10 and ARM64 stay out of scope (revision conditions). Unpackaged and self-contained: the zip of the build runs with nothing installed. Unsigned until the installer and signing phase: SmartScreen stops the first start of each new exe until the user answers (accepted by the user for the check builds). The data folder: `%LOCALAPPDATA%\AIDesk\` (proposed; decided in the restore phase), never roaming.

## Evidence

`validation/23-windows-feasibility.md` and the phase 23 handoff (`handoffs/23-windows-feasibility.md`): the environment, every step's measurements and the workflow runs; raw reports in `validation/23-windows-feasibility/raw/` (not in Git). The recon's sources stay in `SOURCES.md` ("Windows version"). The Mac numbers compared against: `PERFORMANCE.md` (45–71 MB idle with 1000 saved sessions, 110–125 MB with 30 live ones); the Mac's footprint and the Windows private working set are different metrics, so the gates are budgets, not a like-for-like comparison.

## Affected contracts

Now, with the plan change: `PRODUCT.md` (R01, "What is not included yet"), `AGENTS.md` (the opening line, rules 3, 4, 5, 12, 13, 15, 17), `START-HERE.md` (the push rule of the final commit), `ROADMAP.md`, `STATUS.md`, `RISKS.md` (Q51–Q56), `SOURCES.md`, `phases/18-scenarios.md` and `phases/19-intel-build.md` (the order), `phases/23-windows-feasibility.md`, `validation/validate_bundle.py` (`PHASE_COUNT`).

Later, in the phase that builds the part — not before, to keep one description of each thing: Windows sections of `ARCHITECTURE.md`, `CLI-INTEGRATION.md`, `PERFORMANCE.md`, `DESIGN-SYSTEM.md`, `TESTING.md`, `ACCEPTANCE.md`; `windows` added to the bundle check's skipped folders when the folder appears.

## Revision conditions

- A gate of phase 23 is missed by more than 20%, or by less and the user does not accept a Windows budget of its own: fallback B or C.
- libghostty-vt has a blocking defect on Windows, or a ready-made control passes 23.7: the terminal part is revised alone.
- Microsoft publishes a supported terminal control for WinUI 3, or the Windows App SDK drops or breaks Native AOT.
- The user asks for Windows on ARM, Windows 10, or a shared database between the Mac and the Windows app.
