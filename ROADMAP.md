# Phases and development order

## Scope and timing

The estimates in the table are the **relative scope of a phase** in working days of an experienced macOS developer with a ready-made terminal engine. Development is done by agents (Claude / Codex) under the user's supervision, so the calendar time is determined by the number of sessions and the time for checks and user answers. The actual effort of each phase is recorded in `STATUS.md` and the handoff; after 2–3 phases the estimates of the remaining ones are recalculated from the actuals.

| ID | Phase file | Scope, days | Result |
|---|---|---|---|
| 00 | [feasibility](phases/00-feasibility.md) | 2–3 | Engine and CLI compatibility, comparison of ready-made products, baseline, ADR |
| 01 | [foundation](phases/01-foundation.md) | 1–2 | Build, tests, linter, module structure |
| 02 | [terminal-runtime](phases/02-terminal-runtime.md) | 2–4 | Real PTYs, lifecycle, perf-smoke |
| 03 | [projects-tabs](phases/03-projects-tabs.md) | 2–3 | Working shell, popup, split, hotkeys |
| 04 | [attention](phases/04-attention.md) | 2–3 | Reliable statuses, attention queue, notifications, auto-title |
| 05 | [persistence-history](phases/05-persistence-history.md) | 2–3 | Metadata, bounded history, list recovery |
| 06 | [files-editor](phases/06-files-editor.md) | 2–3 | Tree, search, viewing and editing |
| 07 | [git-worktrees](phases/07-git-worktrees.md) | 2–3 | Worktrees and diff in the right environment |
| 08 | [timeline-history](phases/08-timeline-history.md) | 1–3 | Full dates, task intervals, provider resume |
| 09 | [performance](phases/09-performance.md) | 2–4 + soak | Verified scale and optimizations |
| 10 | [recovery](phases/10-recovery.md) | 2–4 | Reliable lifecycle and failure handling |
| 11 | [beta-acceptance](phases/11-beta-acceptance.md) | 3–5 + personal beta | Acceptance and a real working day |
| 12 | [distribution](phases/12-distribution.md) | 2–4 | Optional: installation, signing, updates |
| 16 | [beta-requests](phases/16-beta-requests.md) | 3–5 | The beta days' larger requests: project and tab order, Hide Until…, the app icon, usage limits; B02 |
| 17 | [security-audit](phases/17-security-audit.md) | 3–5 | Threat model, audit by area, agreed fixes with tests |
| 20 | [week-one-fixes](phases/20-week-one-fixes.md) | 2–4 | The first week's defects: pin, worktrees at launch, image paste, the background icon, a crash, a new project's highlight |
| 21 | [week-one-features](phases/21-week-one-features.md) | 5–8 | The first week's features with prototypes: run a suggested command, notification history, tab groups, Codex Full Access, Markdown preview, search, agent icons |
| 22 | [third-batch](phases/22-third-batch.md) | 5–8 | Version 1.1.1: a jumping menu, long ▶ commands, a Copy Path freeze, groups in the history; image viewer, project groups, "In Work" tab, many groups and tabs (prototypes) |
| 23 | [windows-feasibility](phases/23-windows-feasibility.md) | 4–6 | The Windows version's check on the Surface: stack and memory gates, the terminal with both CLIs, hooks, the build in GitHub Actions; ADR-014 accepted with numbers or a fallback chosen |
| 24 | [windows-foundation](phases/24-windows-foundation.md) | 6–9 | Windows: the product project in `windows/`, its build and code rules, the Islands window, a shell / Claude Code / Codex terminal that survives a view change |
| 25 | [windows-projects-tabs](phases/25-windows-projects-tabs.md) | 6–9 | Windows: the project column, tabs, the sessions popup, the split, the store, restore and the providers' resume |
| 26 | [windows-attention](phases/26-windows-attention.md) | 5–8 | Windows: per-launch hooks through the named pipe, the status machine, Attention, Windows notifications and the taskbar |
| 19 | [intel-build](phases/19-intel-build.md) | 1–3 | The universal (Intel) build: after 22 and the Windows phases, before 18 (the user, 2026-11-21) |
| 18 | [scenarios](phases/18-scenarios.md) | 5–8 | Scenarios run across agent sessions; the last phase (postponed by the user, 2026-11-21) |
| 14 | [design-system](phases/14-design-system.md) | 2–3 | Islands look in a light and a dark theme, design tokens, terminal palette (recommended right after 03) |
| 15 | [product-design](phases/15-product-design.md) | 4–7 | Own design system and prototype as claude.ai artifacts kept in `design/`, the app restyled to them (recommended right after 09, before 10) |
| 13 | [english-translation](phases/13-english-translation.md) | 1–2 | All project materials in English; English-only from then on (no hard dependencies, recommended right after 00) |

Total scope of 00–11: 23–40 days, plus 1–2 days for phase 13, 2–3 days for phase 14 and 4–7 days for phase 15. Soak runs without constant manual work but needs calendar time. Phase 12 and a long-lived helper (ADR-002) may extend the time. If ADR-008 chooses a fork of a ready-made product, phases 01–03 are revised before 01 starts.

## Dependency graph

Hard dependencies are what a phase technically cannot start without. They are also recorded in `STATUS.md`.

```mermaid
graph LR
  P00[00 feasibility] --> P01[01 foundation] --> P02[02 runtime] --> P03[03 tabs]
  P03 --> P14[14 design system]
  P03 --> P04[04 attention]
  P03 --> P05[05 persistence]
  P03 --> P06[06 files]
  P06 --> P07[07 git]
  P04 --> P08[08 timeline]
  P05 --> P08
  P05 --> P09[09 performance]
  P06 --> P09
  P07 --> P09
  P08 --> P09
  P09 --> P15[15 product design]
  P05 --> P10[10 recovery]
  P08 --> P10
  P09 --> P11[11 beta]
  P10 --> P11
  P11 --> P12[12 distribution]
  P11 --> P16[16 beta requests]
  P15 --> P16
  P11 --> P17[17 security]
  P11 --> P18[18 scenarios]
  P15 --> P18
  P16 --> P19[19 intel build]
  P17 --> P19
  P11 --> P20[20 week-one fixes]
  P20 --> P21[21 week-one features]
  P15 --> P21
  P21 --> P22[22 third batch]
  P15 --> P22
  P22 --> P23[23 windows feasibility]
  P23 --> P24[24 windows foundation]
  P24 --> P25[25 windows projects, tabs]
  P25 --> P26[26 windows attention]
  P13[13 english, no hard deps]
```

- 04 (attention), 05 (persistence) and 06 (files) depend only on 03 and not on each other.
- 14 (design system) depends only on 03; it is recommended before 04 so that later UI uses the tokens from the start (ADR-010).
- 08 (timeline) needs events from 04 and the store from 05.
- 09 (performance) measures finished functionality: 05–08.
- 15 (product design) needs the finished and measured functionality of 03–09; it is recommended right after 09 and before 10, so that the recovery UI (10) and the beta (11) use the final look (ADR-012).
- 10 (recovery) needs the store (05) and resume (08). It is recommended after 09, so that lifecycle changes are re-checked against a measured baseline.

**Recommended order** for a single agent: 00 → 13 → 01 → 02 → 03 → 14 → 04 → 05 → 06 → 07 → 08 → 09 → 15 → 10 → 11 → 16 → 17 → 12 → 20 → 21 → 22 → 23 → 24 → 25 → 26 → 19 → 18 (the later Windows phases, after the core of 24–26, are written at the end of 26 and run before 19 unless the user changes it). Phase 13 runs before 01 by user decision (2026-10-13): the amount of Russian text only grows with later phases. Phase 14 runs before 04 by user decision (2026-10-15) for the same reason: every UI phase after it would otherwise be restyled. Phase 15 runs right after 09 by user decision (2026-10-21) for the same reason. If a phase is blocked, another one with met hard dependencies can be taken (for example 06 while 05 is blocked), with a record in `STATUS.md`. Several phases in parallel — only on a separate user assignment.

## The Windows version

A separate native Windows app that repeats the Mac app (the user's decision of 2026-11-28; ADR-014). It runs before phases 19 and 18. Phase 23 measured the stack on the Surface (GO, 2026-11-30: every gate met; ADR-014 accepted), and its end wrote the core's phase files 24–26. The files of the later Windows phases are written at the end of 26, from what the core teaches.

The core, in four phases:

1. Phase 23, the check on the Surface (`phases/23-windows-feasibility.md`): a throwaway spike, gates from the `PERFORMANCE.md` budgets, GO / NO-GO.
2. Phase 24, foundation and terminal (`phases/24-windows-foundation.md`): the product project in `windows/`, its build, tests and code rules, the Islands window in both themes, a shell / Claude Code / Codex terminal that survives a view change.
3. Phase 25, projects, tabs and restore (`phases/25-windows-projects-tabs.md`): the project column, tabs in a row, the sessions popup, the store, restore after a restart.
4. Phase 26, statuses, Attention and notifications (`phases/26-windows-attention.md`): per-launch hooks, the status machine, the Attention list, Windows notifications.

After the core, as separate phases, in this order unless the user changes it: files and Git → the editor (Markdown, images, search) → groups, Tab Overview and "In Work" → history, Timeline and Usage → the installer and signing.

## Checkpoints

- **After 00:** GO / conditional GO / NO-GO for the engine and the CLIs; ADR-008 decision "own / fork / ready-made product"; the ADR-002 proposal confirmed by the user.
- **After 02:** the CLI really works and survives a view change; perf-smoke gives the first baseline row.
- **After 14:** the window looks like the user's PhpStorm (Islands) in the light and the dark theme; later phases use the tokens.
- **After 04:** the main pain is solved — it is visible which agent is waiting for a reply, across all projects; macOS notifications. Early dogfooding if the user wishes (projects and sessions are not yet saved between launches).
- **After 05:** full dogfooding on a limited set of projects: history, list recovery, an honest Quit policy.
- **After 08:** a functionally complete personal MVP; statuses need not be equally detailed for all CLIs, but they are reliable.
- **After 15:** the app has its own design system and matches the prototype the user approved, in both themes; the private artifacts show the current design.
- **After 10:** a personal beta candidate after load and crash checks.
- **After 11:** user acceptance; only then distribution.
- **After 23:** GO / conditional GO / NO-GO for the Windows stack on the Surface; ADR-014 accepted with numbers, or a fallback chosen by the user; the next Windows phases written. Result: GO, ADR-014 accepted, phases 24–26 written (2026-11-30).
- **After 26:** the Windows core: the window, the terminal with both CLIs, projects, tabs, restore and Attention on the Surface within the budgets; the later Windows phases written.

## Performance in every phase

From phase 02 on, every phase runs perf-smoke at the end (P-S in `PERFORMANCE.md`) and adds a row to `validation/perf-smoke.md`. A regression of more than 20% against the previous row is analysed before DONE. Phase 09 is the full scale, soak and final budgets, not the first encounter with performance.

## Scope of phase 10

Base branch (the proposed ADR-002 default): the app owns the processes; closing the window leaves the app running; an explicit Quit warns about live processes; after a crash — history and provider resume (`claude --resume` with a preset `--session-id`, `codex resume`).

Additional branch per ADR-002: a separate runtime / multiplexer, live processes survive a UI restart. The decision is made **in phase 00**; the runtime interface is made suitable for it in 01–02. Implementing it in 10 usually adds 1–2 weeks and repeated performance / lifecycle checks. tmux is not installed on the target Mac — using it requires installation and separate consent. A missing decision must not be masked by a promise of reattach.

## Stopping and resuming

Any phase is continued by a new session from the step table in `handoffs/NN-name.md` and `git log`. A list of files without check results is not enough. A partial result does not turn a dependency into DONE. Phase 12 may be DEFERRED for a personal local build, with an explicit record of the reason.
