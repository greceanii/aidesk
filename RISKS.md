# Risks and decisions that need verification

| ID | Risk / question | Check and decision | When |
|---|---|---|---|
| Q01 | The environment is known from the review but not confirmed by a phase | **Closed in 00:** M2 Pro, 32 GB, macOS 15.7.4, Xcode 26.3, Swift 6.2.4, SDK 26.2, swift-format 6.2.3, Claude 2.1.296, Codex 0.162.1 (`validation/00-feasibility.md`) | — |
| Q02 | SwiftTerm cannot handle a particular TUI / stream | **00:** Claude 2.1.296 and Codex 0.162.1 work in SwiftTerm 1.99.0; a hidden 16 MB burst was parsed without blocking the PTY (Release ≈50 MB/s). Remaining: 30 PTYs and a long stream — perf-smoke 02, P-B/P-D 09; on a regression — libghostty (ADR-003) | 02, 09 |
| Q03 | Live agents are needed after a full Quit | **Closed in 00:** the user chose the default — the app owns the processes, provider resume after a crash (ADR-002) | — |
| Q04 | Statuses and task boundaries depend on the CLI | Versioned adapters, per-session hooks, terminal signals, unknown fallback; do not parse silence | 00 research, 04 implementation, 08 intervals |
| Q05 | Hundreds of processes do not fit into RAM | Separate saved and live ones; measure app + descendants | 00, 02 (perf-smoke), 09 |
| Q06 | Hidden PTYs block / lose the screen | Drain + headless state + bounded queues; burst/resize/replay tests. **02:** a never-shown terminal parsed a 16 MB burst without blocking the program or the main thread (longest main-thread gap < 0.5 s, Debug); 50 attach / detach cycles kept the PID, the output and an unfinished input line; the alternate screen survives re-attaching (`validation/02-terminal-runtime.md`). Replay — 05 / 09 | 05, 09 |
| Q07 | The terminal recording contains secrets | Local-only, do not save raw stdin, controlled export / retention | 05, 10 |
| Q08 | PATH from Finder differs from the shell — **confirmed in 00 by a launch from Finder**: PATH `/usr/bin:/bin:/usr/sbin:/sbin`, no LANG; `codex` is visible after `.zprofile`, `claude` only after `.zshrc` | Launch profile: PATH from `zsh -l -i -c` (cache + diagnostics), absolute CLI paths, LANG from the system locale; launch the CLI via `zsh -l -c 'exec "$@"'` (`CLI-INTEGRATION.md`). **02:** implemented (`LoginShellLaunchProfileResolver`, "Runtime contracts"); the real CLIs ran through it from the Finder environment | — |
| Q09 | Repeated file watchers / indexing eat resources | Lazy tree, selective watcher, debounced Git refresh | 06, 07, 09 |
| Q10 | A save error / conflict erases a file | Atomic write, external version check, dirty buffer recovery | 06, 10 |
| Q11 | A Git worktree or path is deleted externally | Missing state, choice of a new path, no force-cleanup | 07, 10 |
| Q12 | App Sandbox / distribution are incompatible with an arbitrary shell | Local MVP, a separate ADR for the distribution channel | 01, 12 |
| Q13 | An engine checkpoint does not carry over between versions | Version guards, replay fallback, pinned dependency | 05, 10 |
| Q14 | Task auto-title | **00:** Claude without `-n` sets the task topic (a Russian title, "Reply OK-B" in translation), Codex — "<topic> \| <directory>" and a spinner while working (~10 title changes per second — smooth it). Use as a name suggestion; a manual name takes priority | 04 |
| Q15 | Several UI views by mistake own one terminal NSView | One owner, attach/detach, a clear split policy | 02, 03 |
| Q16 | Ready-made products cover a significant part of the requirements | **Closed in 00:** comparison of cmux / Conductor / Superset; the user chose an own app (ADR-008) | — |
| Q17 | Terminal input | **00:** Shift+Enter, Option+Enter, `\`+Enter, paste, Unicode, Meta, image (Claude: Ctrl+V / Cmd+V; Codex: Ctrl+V), drop of a PNG path — work in both CLIs. Defect: Ctrl+letter with a non-Latin keyboard layout in Codex (SwiftTerm kitty encoding) — the normalization workaround is verified (ADR-003). The real drag gesture from Finder is a manual check in 02 | 02 |
| Q18 | The terminal engine does not hand the OSC title / notification / cwd to the app | **Closed in 00:** SwiftTerm hands over OSC 0/2/7/9/99/133/777/7501 (`observeOscEvents`), BEL (via a delegate proxy), the title and cwd (delegate) | — |
| Q19 | Performance regressions are found late | perf-smoke at the end of every phase from 02; 20% threshold | 02–11 |
| Q20 | The Swift code is written by agents; the user is not a Swift specialist | Swift 6 strict concurrency, `swift format lint`, tests, self-review of the phase diff, a clear handoff | 01–12 |
| Q21 | `claude --settings` with hooks and the user's hooks | **Closed in 00:** hooks from `--settings` are added, the user's hooks run too (debug log). Consequence: in AIDesk sessions the user's global hooks fire as well (`afplay` sound, `~/.agentdesk/hooks/send.sh`, iTerm `cc-status`) — take this into account in 04 (duplicate notifications) | 04 |
| Q22 | After SIGTERM / SIGHUP Codex leaves MCP servers in a separate process group as orphans | The runtime snapshots the descendant tree and their process groups before stopping; after the leader exits it terminates the rest with escalation (ADR-002). **02:** implemented (`DarwinProcessTreeController`: descendants by parent and by session); a forced stop of the real Codex 0.162.1 ended 7 descendants in 6 groups, none left; the graceful stop (Ctrl+C) exits with code 0. Sleep / wake and a UI crash — 10 | 10 |
| Q23 | SwiftTerm 1.99.0 is a preview before 2.0 | Pinned exact; the update to 2.0.x is a separate change with a repeat of the 00.7 / 00.8 matrices (ADR-003). **01:** pinned in the app project (`exactVersion`, `Package.resolved` 2dad6a1); `app/Scripts/verify-dependencies.sh` checks a clean resolve; the linked engine reports tag `v1.99.0`, commit 2dad6a1 | 02 |
| Q25 | SwiftTerm 1.99.0 exposes nothing to accessibility on macOS (its `AccessibilityService` is a stub): VoiceOver cannot read the terminal, UI tests cannot see the view | **01:** the app's terminal container is an accessibility group (`terminal-host`, value `attached` / `empty`), enough for UI tests; reading terminal text aloud is not available. Re-check with SwiftTerm 2.0.x; decide in 11 whether it blocks the beta | 11 |
| Q26 | A launched program inherits descriptors the app did not open itself: SwiftTerm's `forkpty` does not close descriptors, and system frameworks keep files open without close-on-exec (phase 02 saw the window's saved state and the Metal shader cache in a child) | **02:** the runtime marks every app descriptor above stderr close-on-exec right before each launch (`DescriptorHygiene`); a test checks that a run started after another one has only 0, 1, 2. A framework that opens a file on another thread exactly during a launch can still slip through; re-check with SwiftTerm 2.0.x | 09 |
| Q27 | A visible terminal with continuous output costs about 8.5% of a core on the built-in Retina screen at 120 Hz (SwiftTerm draws with CoreText on the CPU; its Metal renderer is off by default), against about 1% with a waiting terminal visible or on a 1080p screen; hidden terminals cost almost nothing | **02:** measured (perf-smoke baseline, `validation/02-terminal-runtime.md`). Candidates: SwiftTerm's Metal renderer (`setUseMetal`, needs the 00.7 / 00.8 matrix again), coalescing redraws of a streaming terminal. Several visible streaming terminals (split, 03) multiply it | 09 |
| Q28 | A tab switch costs about one more 120 Hz frame than in phase 02 (perf-smoke p95 47.8 ms vs 34.6 ms for the phase 02 code on the same Mac and day; p50 ≈ 33 vs 24 ms): the shell now updates the tab row, the pane header, the side panel and a larger terminal in the same pass | **03:** measured and analysed (`validation/03-projects-tabs.md`): one render per switch with the final state; not the menus, not the tab-row scroll. Far below the 150 ms target; candidates: lighter side panel updates, drawing only changed tabs, the Metal renderer (Q27) | 09 |
| Q24 | Codex hook trust: the key / hash format changes between versions | The hash is always taken from the installed Codex (`hooks/list`); if the hooks are not `trusted`, the Codex status is unknown, with no bypass and no writes to `~/.codex` | 04 |
| Q29 | Claude Code / Codex draw their TUI in their own truecolor palette: in the light theme part of it may be hard to read, and they may not follow a live theme switch | The app reports the theme (SwiftTerm mode 2031, OSC 10/11) and never changes the CLI configuration; phase 14 records the readability per CLI and theme and gives the user the CLI's own setting if needed (ADR-010) | 14 |

## Assumptions for continuing without constant questions

- macOS and local projects only; there is no sync.
- Session titles can be set manually; the terminal title is a suggestion.
- The real CLI stays the user's own; the app does not store its API keys separately and does not change its global configuration.
- Git diff viewing first; commit / push are not part of the UI MVP until the user answers otherwise (`PRODUCT.md`).
- Simple text editing without LSP and a PHP debugger.
- The minimum macOS is chosen from the target Mac and the library after inspection, not in advance.

## Questions that really need to be asked

- **Phase 00:** live processes after Quit (ADR-002, there is a proposed default); own app / fork / ready-made product based on the comparison (ADR-008).
- **Phase 03:** hotkeys and the close / archive / stop policy (proposals in `UX.md`).
- **Phase 04:** whether to enable hooks for sessions and macOS notifications (proposal — enable, with a switch).
- **Before phase 07:** whether a commit from the interface is needed (PhpStorm has the Commit panel open).
- **Phase 11:** retention policy and convenience of the real workflow.

Everything else is first found out from the environment, the code, the documentation and a reversible experiment. Optional improvements do not block the base terminal MVP. A mandatory requirement without a technical solution is explicitly returned to the user together with the experiment result.
