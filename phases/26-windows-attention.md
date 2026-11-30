# Phase 26 — Windows: statuses, Attention and notifications

Effort: 5–8 days. Status — `../STATUS.md`. General workflow — `../START-HERE.md`.

## Goal

The main reason for the app, on Windows: it is visible across all projects which agent is working, which waits for the user and which has finished. Per-launch hooks of Claude Code and Codex reach the app through `aidesk-hook.exe` and the named pipe, a status machine per run turns them and the terminal's signals into a session's status, and the Attention list, the tab and project marks, the top-bar banner, Windows notifications and the taskbar show it. This phase does for Windows what phase 04 did for the Mac. It closes the first Windows scope of ADR-014.

## Dependencies

Hard: 25 (projects, tabs and the store: the Attention list spans projects and its state is kept).

Decided earlier, not asked again: the event transport of ADR-014 (the pipe `\\.\pipe\aidesk-events-<pid>` with remote clients refused, the first instance claimed, a DACL for the current user; the hook's envelope v1; with the app closed the hook exits at once); Claude Code's hooks through `--settings` in exec form, Codex's through `-c` with `command_windows` (`& "<hook>"` for Windows PowerShell 5.1) and the trust read from `codex app-server` `hooks/list` for the launch, never written to the user's files; the Mac's status rules (`CLI-INTEGRATION.md`; ADR-005): statuses only from hooks, terminal signals and runtime events with a reliability label, never from silence or keywords.

## Questions for the user before starting

1. Hooks on by default for both CLIs, with a switch per provider in Settings, as on the Mac (proposed). Agreed?
2. Windows notifications: on by default, not for the session in focus, one per moment, a sound by the system's setting; and the taskbar button's badge with the count of sessions that wait (proposed). Agreed?
3. The real attention checks (26.10) need one short paid task per CLI that asks for a permission and then finishes; each named first and run only after the user's yes. Agreed?

## Inputs

- [ADR-014](../decisions/ADR-014-windows-stack.md) (the event transport, the hooks on Windows), [ADR-005](../decisions/ADR-005-agent-events.md)
- [CLI-INTEGRATION.md](../CLI-INTEGRATION.md) (the hook protocol, the status machine, the provider tables, background work), [UX.md](../UX.md) (Attention)
- `design/prototype/` (the Attention island, the tab ring, the project badge, the banner, Settings)
- `validation/23-windows-feasibility.md` (the hook and pipe measurements, the Codex trust and PowerShell findings)
- The Mac phase this one repeats: [04](04-attention.md); the later Mac changes to statuses in phases 08, 11, 16 and 21 as `CLI-INTEGRATION.md` records them

## Steps

- **26.1** The core: the hook envelope decoder, the payload whitelist, Claude's and Codex's status tables and the status machine per run (another run, duplicates and late events change nothing; background work and watches as on the Mac) in `AIDesk.Core`, with the Mac's test cases carried over; tests on the Mac and in the workflow.
- **26.2** The event server: the named pipe of ADR-014 (several instances, one line per connection, a length cap, a malformed or unbound line counted and dropped), routing by session and run ID, the events written to the store's event log off the UI thread.
- **26.3** `aidesk-hook.exe` in the product: reads the session's variables and stdin, keeps only the whitelisted fields, sends one line, writes nothing, exits 0 within 2 s whatever happens; shipped next to the app.
- **26.4** Claude Code's per-launch hooks: the events the Mac uses through `--settings` (inline JSON or a per-launch file, whichever the Windows quoting allows safely), in exec form; the user's own and the project's hooks keep running (the merge seen in phase 23).
- **26.5** Codex's per-launch hooks: `-c hooks.<Event>=…` with `command_windows`, the trust asked from `codex app-server` `hooks/list` once per Codex binary (path, size, time) and passed for the launch; when the trust cannot be had, Codex starts without hooks and the session says why. A project hook waiting for review ("Hooks need review") is shown as a wait for the user.
- **26.6** Terminal signals: OSC 7501, 9, 777, 99 (parsed by the app), BEL and the title through libghostty-vt's callbacks, with their reliability labels; the auto-title rules of the Mac (the animated mark dropped, at most two changes a second, a manual name kept).
- **26.7** Attention: one queue item per session, read when shown in the focused window; the Attention island, the tab ring, the project badge, the top-bar banner, a hotkey to the next waiting session, kept across restarts.
- **26.8** Windows notifications through the Windows App SDK's app notifications for an unpackaged app (the app's identity registered at start, removed by Settings), a click opening the session; not for the session in focus; the taskbar badge and a flash of the taskbar button when the window is not in front.
- **26.9** Settings: hooks per provider, notifications, sound, the taskbar badge (question 1 and 2's defaults).
- **26.10** The real CLIs on the Surface in a fixture folder (question 3): Claude Code and Codex each run a short task that asks for a permission and finishes; the statuses working → waiting → working → finished with the right session, the notification, the click; two sessions at once never mixed; the app closed while a hook runs leaves the CLI unblocked. The global CLI files' SHA-256 before and after.
- **26.11** Scale: 30 live sessions with 5 agents' events, the hook start → event p95, the CPU of five working agents with spinners (the Mac's perf-smoke stage), the Windows perf-smoke row.

## Checks

- The core's status tests (the Mac's cases) on the Mac and in the workflow; the pipe server's tests on the Surface run (a remote client refused, a second first instance refused, a malformed line dropped).
- The real CLI checks of 26.10; the global CLI files unchanged.
- The hook start → event p95 ≤ 100 ms with 30 live sessions; no hook ever blocks its CLI (the app closed, the pipe busy).
- The user's look on the Surface: the Attention island, the marks, the banner and a real Windows notification and its click, both themes.
- Windows perf-smoke compared with phase 25's row; a regression of more than 20 % analysed before DONE.
- `python3 validation/validate_bundle.py` passes.

## Outputs

- `windows/`: the event server, the hook, the status machine, Attention, notifications, Settings
- `validation/26-windows-attention.md`; a Windows row of `validation/perf-smoke.md`
- The Windows section of `CLI-INTEGRATION.md` (the hooks, the trust, the pipe), `UX.md` (Windows notifications and the taskbar)
- `handoffs/26-windows-attention.md`; `STATUS.md` names the next Windows phase from `ROADMAP.md`

## Completion criteria

- [ ] Hooks of both CLIs reach the app bound to the right session and run, with the global CLI configuration unchanged.
- [ ] The statuses of 26.10 are right for both CLIs, and Attention, the notifications and the taskbar show them; confirmed by the user on the Surface.
- [ ] The hook p95 and the CPU of 26.11 are within the budgets and Windows perf-smoke has its row.

## Out of scope

- The Timeline, task intervals and notes (a later Windows phase).
- Usage limits from Claude's status line (a later Windows phase).
- Changing the user's global hooks or Codex's trust in their files.
- Scenarios across sessions.
