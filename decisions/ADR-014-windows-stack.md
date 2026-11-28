# ADR-014 — The Windows version: a separate native app and its stack

Date: 2026-11-28
Status: proposed. The user approved the direction and the stack on 2026-11-28; the ADR is accepted with the numbers of phase 23, or changed to one of its fallbacks.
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

Unknown until phase 23: the memory of an empty WinUI 3 Native AOT window; the CPU of our renderer on a stream; the real cost of a ConPTY session on this machine; which keyboard mode each CLI asks for under ConPTY; which OSC signals ConPTY passes through; the minimum Windows version (proposed: Windows 11); the SQLite library under Native AOT; the fonts that replace SF Pro and SF Mono.

A change of requirements is needed and is part of this plan change: `PRODUCT.md` R01 and "What is not included yet"; `AGENTS.md` rules 3, 4, 5, 12, 13, 15, 17.

## Evidence

The recon's sources are listed in `SOURCES.md` ("Windows version"): the libghostty 1.0 announcement, the NuGet pages of the ConPTY package and of the terminal controls, the win32-input-mode specification, the Windows App SDK release notes, the Claude Code and Codex documentation for Windows and hooks, the GitHub Actions billing pages. The Mac numbers compared against: `PERFORMANCE.md` (45–71 MB idle with 1000 saved sessions, 110–125 MB with 30 live ones).

No local measurement exists yet. The evidence that accepts or changes this ADR is `validation/23-windows-feasibility.md`.

## Affected contracts

Now, with the plan change: `PRODUCT.md` (R01, "What is not included yet"), `AGENTS.md` (the opening line, rules 3, 4, 5, 12, 13, 15, 17), `START-HERE.md` (the push rule of the final commit), `ROADMAP.md`, `STATUS.md`, `RISKS.md` (Q51–Q56), `SOURCES.md`, `phases/18-scenarios.md` and `phases/19-intel-build.md` (the order), `phases/23-windows-feasibility.md`, `validation/validate_bundle.py` (`PHASE_COUNT`).

Later, in the phase that builds the part — not before, to keep one description of each thing: Windows sections of `ARCHITECTURE.md`, `CLI-INTEGRATION.md`, `PERFORMANCE.md`, `DESIGN-SYSTEM.md`, `TESTING.md`, `ACCEPTANCE.md`; `windows` added to the bundle check's skipped folders when the folder appears.

## Revision conditions

- A gate of phase 23 is missed by more than 20%, or by less and the user does not accept a Windows budget of its own: fallback B or C.
- libghostty-vt has a blocking defect on Windows, or a ready-made control passes 23.7: the terminal part is revised alone.
- Microsoft publishes a supported terminal control for WinUI 3, or the Windows App SDK drops or breaks Native AOT.
- The user asks for Windows on ARM, Windows 10, or a shared database between the Mac and the Windows app.
