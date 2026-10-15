# Development status

Updated: 2026-10-15. **Phase 00 — DONE (conditional GO). Phase 13 — DONE (project in English). Phase 01 — DONE (app structure and build). Phase 02 — DONE (PTY runtime, perf-smoke baseline). Phase 03 — DONE (projects, tabs, popup, split). Phase 14 — DONE (Islands look, light and dark). Phase 04 — DONE (agent statuses, attention, notifications). Next phase: 05-persistence-history.**

## Paths and environment

- Repository: `/Users/macbook/Sites/aidesk` (local Git, branch `main`, remote `origin` — GitHub `greceanii/aidesk`). The plan in the root, code — `app/` (since phase 01), experiments — `experiments/phase-00/` (spike), `experiments/phase-01-sqlite/` (ADR-004 probe).
- Target Mac (confirmed by phase 00): Apple M2 Pro, 12 cores, 32 GB RAM, macOS 15.7.4 (24G517), shell zsh.
- Xcode 26.3 (17C529), Apple Swift 6.2.4, MacOSX SDK 26.2, `swift format` 6.2.3. Build scheme — `AIDesk` (below, since phase 01).
- Claude Code 2.1.296: `~/.local/bin/claude` (visible only after `.zshrc`). Codex CLI 0.162.1: `/opt/homebrew/bin/codex` (after `.zprofile`). From Finder PATH is `/usr/bin:/bin:/usr/sbin:/sbin`, without LANG — a launch profile is mandatory (Q08, `CLI-INTEGRATION.md`).
- tmux is not installed.
- Minimum macOS: 15.0, arm64 only, without App Sandbox, ad-hoc local build — accepted in 01 (ADR-006); distribution — phase 12.
- Terminal engine: SwiftTerm 1.99.0, exact, commit `2dad6a1` (ADR-003), pinned in `app/AIDesk.xcodeproj` and checked by `app/Scripts/verify-dependencies.sh`. Normalization of Ctrl+letter with a non-Latin keyboard layout and file drop handled by the app are mandatory (02.6).
- App: project `app/AIDesk.xcodeproj`, scheme `AIDesk`, destination `platform=macOS,arch=arm64`, bundle id `dev.aidesk.AIDesk`. Commands from `app/`: `Scripts/check.sh` (lint, Core + unit tests, Debug + Release), `Scripts/test.sh ui` (needs the user's Automation Mode approval), `Scripts/verify-dependencies.sh`; details — `app/docs/BUILD.md`. `xcodebuild` needs `-skipPackagePluginValidation` (SwiftTerm build-tool plugin).
- SQLite: GRDB.swift 7.11.1 exact, added in phase 05 (ADR-004).
- Process policy on Quit: the app owns the processes and the descendant tree, Quit warns, after a crash — provider resume (ADR-002, accepted).
- Visual style: JetBrains Islands look in a light and a dark theme, native macOS controls, SF Mono in the terminal (ADR-010, accepted 2026-10-15); values and layout — `DESIGN-SYSTEM.md`, implemented in phase 14.
- Own app / fork / ready-made product: own app (ADR-008, accepted). Agent event sources — ADR-005 (accepted in 04): per-launch hooks through the bundled `aidesk-hook` and a unix socket, plus terminal signals.

## Phases

A phase can start when all its **hard dependencies** are DONE. Recommended order: 00 → 13 → 01 → 02 → 03 → 14 → 04 → 05 → 06 → 07 → 08 → 09 → 10 → 11 → 12. A deviation from the order is recorded below in "Latest results".

| ID | Phase | Hard dependencies | Status | Report / commit | Actual sessions / days |
|---|---|---|---|---|---|
| 00 | [Environment, terminal, CLI, ready-made products](phases/00-feasibility.md) | — | DONE (conditional GO) | [handoff](handoffs/00-feasibility.md), [report](validation/00-feasibility.md) | 1 / 1 |
| 13 | [Translate the project to English](phases/13-english-translation.md) | — | DONE | [handoff](handoffs/13-english-translation.md), [report](validation/13-english-translation.md) | 1 / 1 |
| 01 | [App structure and build](phases/01-foundation.md) | 00 (GO) | DONE | [handoff](handoffs/01-foundation.md), [report](validation/01-foundation.md) | 1 / 1 |
| 02 | [PTY, processes, perf-smoke](phases/02-terminal-runtime.md) | 01 | DONE | [handoff](handoffs/02-terminal-runtime.md), [report](validation/02-terminal-runtime.md) | 1 / 1 |
| 03 | [Projects, tabs, popup, split](phases/03-projects-tabs.md) | 02 | DONE | [handoff](handoffs/03-projects-tabs.md), [report](validation/03-projects-tabs.md) | 1 / 2 |
| 14 | [Design system: Islands look, light and dark](phases/14-design-system.md) | 03 | DONE | [handoff](handoffs/14-design-system.md), [report](validation/14-design-system.md) | 1 / 1 |
| 04 | [Attention: agent statuses and notifications](phases/04-attention.md) | 03 | DONE | [handoff](handoffs/04-attention.md), [report](validation/04-attention.md) | 1 / 1 |
| 05 | [Session and history storage](phases/05-persistence-history.md) | 03 | TODO | — | — |
| 06 | [Tree, file search, editor](phases/06-files-editor.md) | 03 | TODO | — | — |
| 07 | [Git, worktree, diff](phases/07-git-worktrees.md) | 06 | TODO | — | — |
| 08 | [Task timeline, dates, resume](phases/08-timeline-history.md) | 04, 05 | TODO | — | — |
| 09 | [Scale and performance](phases/09-performance.md) | 05, 06, 07, 08 | TODO | — | — |
| 10 | [Recovery and lifecycle](phases/10-recovery.md) | 05, 08 | TODO | — | — |
| 11 | [Acceptance and personal beta](phases/11-beta-acceptance.md) | 09, 10 | TODO | — | — |
| 12 | [Installation and distribution](phases/12-distribution.md) | 11 | TODO · optional | — | — |

Statuses: TODO / IN_PROGRESS / BLOCKED / DONE / DEFERRED. DEFERRED requires a reason and a change of acceptance; it is not DONE.

## Latest results

- 2026-10-15, phase 04 — **DONE** (branch `phase-04` from `main` = `origin/main` 60ec045, not pushed). Agent statuses from per-launch hooks and terminal signals (ADR-005 accepted): the bundled `aidesk-hook` and a unix socket per app process (0700 / 0600, no network); Claude Code 2.1.300 through `--settings '<json>'` plus its OSC 7501; Codex 0.162.1 through `-c` hooks trusted for the launch with the hashes from `codex app-server` → `hooks/list` (no bypass, `~/.codex` untouched; `untrusted` approvals no longer exist in 0.162.1); a status machine per run (another run, duplicates and late events change nothing; new state `idle`). Attention: one queue item per session, read when shown in the key window, the tab ring, the project badge, the Attention section, the top-bar banner, macOS notifications (not for the session in focus, one per moment), the Dock counter, ⇧⌘U, Settings (hooks per provider, notifications, sound, Dock — all on). Titles: the CLI's animated mark dropped, at most two changes a second, a manual name kept. Session state tokens decided in `DESIGN-SYSTEM.md`. Checks: lint, 137 core + 123 app tests (11 opt-in), real Claude / Codex permission-and-finish smoke, config checksums unchanged, UI tests 22 / 22 with the user's Automation Mode approval, perf-smoke row 13008d7 (RSS −3%, CPU −3%, switch p95 −13%; 5 busy agents 1.49 → 4.73 → 1.47% of a core), the Release app from Finder with real notifications confirmed by the user. The user's global Claude hooks (`afplay`, `send.sh`, `cc-status`) all run in AIDesk sessions; a filter by `AIDESK_SESSION_ID` was given to the user, not applied. Report — `validation/04-attention.md`, handoff — `handoffs/04-attention.md`.

- 2026-10-15, phase 14 — **DONE** (branch `phase-14` from the local `design-system-plan`; not on `origin/main` yet together with phase 03 and the plan commit). JetBrains Islands look in a light and a dark theme: the source check at `cc8a0a8` (the terminal palette changed to the IDE's Reworked terminal by user decision), `DesignTokens` checked against `DESIGN-SYSTEM.md` with contrast checks, View → Appearance (System / Light / Dark, kept in the user defaults), the Islands window (top bar with the centred window controls, drag and double-click zoom; islands with resize gaps; pill tabs; popups as panels; split as two islands; status bar), the terminal palette and SF Mono with a live switch into every terminal (`CSI ? 997`, OSC 10/11/4), a lint rule against raw colours. Checks: lint, 99 core + 97 app tests (8 opt-in), 20 UI tests in both themes with the user's Automation Mode approval (found and fixed: no zoom on a double click in the title bar region), real CLIs (Claude Code follows the theme; Codex does not follow a live switch — RISKS Q29), config checksums unchanged, perf-smoke row e76511e (RSS +1%, CPU −5%, switch p95 −28% analysed), the user's comparison with PhpStorm Islands Light / Dark and the Finder launch. Report — `validation/14-design-system.md`, handoff — `handoffs/14-design-system.md`.

- 2026-10-15, plan change (user request): new phase 14 — design system after the JetBrains Islands theme, light and dark (ADR-010, `DESIGN-SYSTEM.md`). Recommended right after 03 and before 04, so that the UI of 04, 06, 07 and 08 builds on the tokens. Values from JetBrains `intellij-community` at `cc8a0a8` (Apache 2.0); depth "Islands look, native controls", tokens in one Swift file checked against the document, SF Mono in the terminal.

- 2026-10-15, phase 03 — **DONE** (branch `phase-03` from `main` = `origin/main` 9544b47; `main` fast-forwarded to 92cb9fa on the user's request; not pushed). Projects sidebar (add, rename, pin, groups, remove from the list), one row of tabs with arrows and "All N", the session popup (lazy list, metadata search, All / Open / History, exact times; Cmd+K across projects), the agreed hotkeys and close / archive / stop policy, the active session and split per project, a split of two independent sessions, minimum window 1000 × 680. **Deviation from the plan by user decision:** the project list is kept between launches in `~/Library/Application Support/dev.aidesk.AIDesk/projects.json` (atomic writes, behind `ProjectStore`, part of `SessionStore`; ADR-009); phase 05 imports it (step 05.12); sessions are not saved. Checks: lint clean, 99 core + 68 app tests (7 opt-in), 8 UI tests with the user's Automation Mode approval (under the Russian layout), Debug / Release without warnings; the visual comparison with the mockup and the Finder launch confirmed by the user. Found and fixed: SwiftUI rendering a half-applied navigation action (`navigationRevision`), a dropped `dismantleNSView`, the popup's identifier hiding its children's. perf-smoke row 6333859: RSS 81.6 MB, CPU 10.17%, switch p95 47.8 ms — the switch is one 120 Hz frame slower than the phase 02 code on the same day (34.6 ms), analysed and accepted (RISKS Q28). Hotkeys and the close policy of `UX.md` agreed with the user (2026-10-14). Report — `validation/03-projects-tabs.md`, handoff — `handoffs/03-projects-tabs.md`.

- 2026-10-14, phase 02 — **DONE** (branch `phase-02` from `main` = `origin/main` bff47fd, not pushed). `SessionRuntime` / `TerminalAdapter` over SwiftTerm's `LocalProcessTerminalView` (`PTYSessionRuntime`, `RunTerminal`), launch profile (PATH from the login shell, LANG, absolute CLI paths, environment cleanup, Claude `--session-id`, Codex `--no-daemon`), process tree stop (graceful Ctrl+C / SIGHUP, forced with snapshot by parent and session), exit status from kqueue, every app descriptor close-on-exec before a launch (system framework files were leaking into children), Ctrl+letter normalizer and file drop, Option as Meta setting, Quit confirmation. Checks: lint clean, 76 Core + 41 app tests, 5 real CLI smoke tests (Claude 2.1.299, Codex 0.162.1; global configs unchanged), 3 UI tests and the Finder launch / drag / selection by the user. perf-smoke baseline: app RSS 71.5 MB, descendants 32.2 MB, app CPU 8.53% of a core with a streaming terminal visible on the Retina screen (0.95% with a waiting one; RISKS Q27 for 09), switch p95 24.5 ms, 1 renderer. Report — `handoffs/02-terminal-runtime.md`.

- 2026-10-14, phase 01 — **DONE** (branch `phase-01`, not pushed). `app/`: Xcode project (Swift 6, strict concurrency, warnings as errors, macOS 15.0, arm64, no sandbox), local package `AIDeskCore` (domain, Foundation only; interfaces of the runtime, launch profile, process tree, terminal, store, agents, attention, files, Git), SwiftUI window with the AppKit terminal host and launch diagnostics, fixture process runner. Checks: lint clean, 33 Core + 9 unit + 2 UI tests PASS, Debug / Release builds without warnings, clean resolve of the pins, launches from Finder and Xcode confirmed. ADR-004 (GRDB 7.11.1) accepted, ADR-006 accepted. Report — `handoffs/01-foundation.md`.

- 2026-10-13, phase 13 — **DONE**, run right after 00 by user decision. All tracked text is in English; Cyrillic stays only in the Unicode test data of the phase 00 spike (exception list and glossary — `validation/13-english-translation.md`). Mockup UI and demo data in English, screenshots regenerated. `validation/check_translation.py` checks for new Cyrillic; `validate_bundle.py` now checks 14 phases and link anchors. Chat replies stay in the user's language. Report — `handoffs/13-english-translation.md`.

- 2026-10-13, plan change (user request): new phase 13 — translate everything in the project to English, recommended right after 00 and before 01; from now on everything is written in English only (`AGENTS.md`, rule 2).

- 2026-10-13, phase 00 — **conditional GO**. Own app (ADR-008); SwiftTerm 1.99.0 works with Claude Code 2.1.296 and Codex 0.162.1: line break, image paste, path drop, OSC 0/2/7/9/133/7501 signals and BEL; per-launch hooks for both CLIs without changing the global configs, two concurrent sessions do not get mixed; Release baseline — empty window ≈51 MB RSS, 1 visible + 10 hidden PTYs ≈58 MB RSS, idle ≤0.25% of a core. Conditions: Ctrl normalization with a non-Latin keyboard layout (Codex), termination of the descendant tree (Codex leaves MCP servers), a pinned preview version of SwiftTerm. Report — `handoffs/00-feasibility.md`.

- 2026-10-13: the plan was restructured after a review — a single Git repository, a single launch assignment, steps with IDs, a dependency graph, the new phase 04 "Attention", perf-smoke from phase 02, ready-made products and CLI capabilities in phase 00. The original bundle is the first commit of the repository.
- The tab mockup was checked in a browser earlier (`validation/prototype-checks.md`). These are not tests of the native app.
- No app implementation criteria are marked as met.

## Blockers

No blockers found: Xcode is installed, both CLIs are available from the terminal.
