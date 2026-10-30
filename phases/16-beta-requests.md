# Phase 16 — The first beta day's larger requests

Effort: 3–5 days. Status — `../STATUS.md`. General workflow — `../START-HERE.md`.

## Goal

Build the user's four larger requests from the first beta day (2026-10-29, `../handoffs/11-beta-acceptance.md`, "11.7", F9–F12): project order by drag and drop, hiding a project until a time, an app icon, and the usage limits of Claude Code and Codex in the side panel. The user decided to take them out of phase 11 and to see prototypes early. Added after the second beta day (2026-10-30, F17): tabs reordered left and right, together with F9.

## Dependencies

Hard: 11 (the beta accepted), 15 (the design system).

## Questions for the user before starting

1. F11, the app icon: which of the prototype directions (shown on the prototype canvas) — or none of them?
2. F12, usage: which layout of the lower half of the side panel (prototypes), and what to show when a provider has reported nothing yet in this launch?
3. F10, hide until: the list of times (proposed: 30 min, 1 h, 3 h, tomorrow 9:00, Monday 9:00, Custom…, as in Slack); what a hidden project's waiting agent does (proposed: it still reaches the Attention island and the notifications).

## Inputs

- [UX.md](../UX.md), [DESIGN-SYSTEM.md](../DESIGN-SYSTEM.md), [design/README.md](../design/README.md), [ADR-012](../decisions/ADR-012-product-design.md)
- [CLI-INTEGRATION.md](../CLI-INTEGRATION.md), [ADR-005](../decisions/ADR-005-agent-events.md)
- [DATA-MODEL.md](../DATA-MODEL.md), [TESTING.md](../TESTING.md), [PERFORMANCE.md](../PERFORMANCE.md)
- The user's decisions of 2026-10-29 in `../handoffs/11-beta-acceptance.md`

## Steps

- **16.1** Prototypes first (ADR-012): boards for F9 (dragging a project, the drop line, pinned and grouped projects) and F17 (dragging a tab, its drop gap), F10 (the row's "Hide Until…" menu, a hidden project's place and when it comes back), F11 (three or more icon directions in light and dark Dock / Finder sizes), F12 (the side panel split in height; per provider its logo or mark, the 5-hour and the weekly use with the reset time; stale and unknown states). Republish both artifacts; the user chooses.
- **16.2** F9: the project order saved in the store (a migration if needed: say before the user's first launch what to copy, Q38); drag and drop in the projects island, within the pinned, a group and the rest; keyboard alternative (Move Up / Move Down). F17: the same for the session tabs — drag a tab left or right in the tab strip, Move Tab Left / Right in the tab's menu and the Window menu; the order saved per project and kept across a restart.
- **16.3** F10: Hide Until… with the chosen times; the time kept in the store, on the Mac's wall clock, checked at launch, at wake and by a timer that sleeps until the next return (no polling); shown again with its sessions untouched; running sessions keep running.
- **16.4** F11: the chosen icon as the app's asset catalog (every size), in the design system as a brand asset.
- **16.5** F12: usage from AIDesk's own sessions only — Claude Code's status-line input (`rate_limits.five_hour` / `seven_day`: `used_percentage`, `resets_at`) through a status-line command AIDesk adds with `--settings`, which runs the user's own status line too and prints what it prints; Codex's `rate_limits` events (`used_percent`, `window_minutes`, `resets_at`). No tokens read, no network, nothing written to `~/.claude` or `~/.codex`. The value says when and from which session it was reported; none yet is said so.
- **16.6** B02 (the user's decision 2026-10-30): the main-thread stalls of the second beta day measured again — a profile under a loaded Mac with working agents; the cause fixed when it is AIDesk's. With it the footprint of phase 11's last perf-smoke: +22 MB (+20%) against the row of the phase's start 2ceb89d at every stage (`validation/perf-smoke.md`, 2026-10-30) — an interleaved A/B against 2ceb89d with a memory breakdown (`vmmap --summary`, `footprint`), the cause named, fixed when it is avoidable.
- **16.7** Tests (unit, snapshots in both themes, the real CLIs opt-in for F12 with one short request per provider and the user's go), perf-smoke, the documents (UX, USER-GUIDE, CLI-INTEGRATION, DATA-MODEL), the report.

## Checks

- The project order, the tab order and the hidden-until time survive a restart; a hidden project's attention still reaches the user (as decided).
- F12: the user's own status line is printed unchanged; the global CLI configuration unchanged (SHA-256 before and after); the values match what the CLI itself shows (`/usage` or its status line) at the same moment.
- No new constant CPU while idle (the timer of F10 sleeps; F12 updates only when a CLI reports).

## Outputs

- Prototype boards for F9 / F17, F10, F11 and F12 in `design/`, both artifacts republished
- Project and tab order, Hide Until…, the app icon, the usage panel in the app
- B02 measured and its cause named
- `validation/16-beta-requests.md` and the handoff

## Completion criteria

- The user's choices from the prototypes built and looked at by the user.
- `../ACCEPTANCE.md` rows unchanged or extended with the user's agreement.


## Out of scope

- Usage of sessions AIDesk did not start, any network call or reading of the CLIs' credentials for F12.
- Stopping or pausing a project's running sessions on Hide Until….
- The other second-day requests that went to phases 17 and 18.
