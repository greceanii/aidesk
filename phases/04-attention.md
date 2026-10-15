# Phase 04 — Attention: agent statuses, notifications and auto-title

Effort: 2–3 days. Status — `../STATUS.md`. General workflow — `../START-HERE.md`.

## Goal

Solve the main pain of multi-project work: at any moment it is visible which agent is waiting for input or permission and which one finished its task — without guessing from silence and without reading private formats.

## Dependencies

Hard: 03. Saving events between restarts is phase 05; here events live in memory and go through the store contract.

## Questions for the user before starting

1. Enable hooks for the launched Claude / Codex sessions? Proposal: yes, only via launch parameters (`claude --settings`, `codex -c`), without changing the global configuration, with a switch in the settings.
2. macOS notifications and the Dock counter: enable by default? Proposal: yes, except for a session that is visible and in focus.

## Inputs

- [CLI-INTEGRATION.md](../CLI-INTEGRATION.md)
- [DATA-MODEL.md](../DATA-MODEL.md)
- [UX.md](../UX.md)
- [DESIGN-SYSTEM.md](../DESIGN-SYSTEM.md)
- [TESTING.md](../TESTING.md)
- [SOURCES.md](../SOURCES.md)
- [RISKS.md](../RISKS.md)

## Steps

- **04.1** Re-check the capabilities of the installed Claude / Codex (`validation/00-feasibility.md`); the versions may have changed.
- **04.2** Finalize ADR-005: event sources, transport, binding to SessionID / RunID / providerSessionRef, behaviour on failure.
- **04.3** Local transport: a unix socket in the app data directory with user-only permissions; a small hook command passes the event JSON and `AIDESK_SESSION_ID` / `AIDESK_RUN_ID`. No HTTP listener.
- **04.4** Claude adapter: hooks via `--settings` (SessionStart, UserPromptSubmit, Notification with a subtype, Stop, SessionEnd — per the actual version). Do not overwrite or disable the user's hooks.
- **04.5** Codex adapter: the mechanism available in the installed version (hooks / notify via `-c`), taking the trust model into account; without `--dangerously-bypass-hook-trust` and without writing to `~/.codex`. If there is no mechanism, the Codex statuses are unknown and this is documented. The path verified in 00: `-c hooks.<Event>=…` + `-c 'hooks.state={…}'` with the hash from `codex app-server` / `hooks/list` (ADR-005, `experiments/phase-00/scripts/codex_hooks.py`).
- **04.6** Terminal signals from the engine: OSC 9 / 99 / 777 and BEL — an attention request; OSC 0/2 — the title; Claude OSC 7501 (`working / blocked / done`). A reliability label per `CLI-INTEGRATION.md`; a signal from a background program is not presented as an agent event. For Codex — `-c tui.notification_method="osc9"`. Keep in mind that the user's global hooks also fire in AIDesk sessions (their own sounds / notifications) — do not duplicate notifications.
- **04.7** Agent states `unknown / working / waitingForInput / taskCompleted / error` from confirmed events; duplicates, out-of-order events, stale events and events of another Run do not corrupt the current status.
- **04.8** AttentionCenter: an attention queue from confirmed events and user marks; badges of the tab, the popup row and the project; "read" when the session is shown. Badge, dot and banner colours come only from the status and feedback tokens of `DESIGN-SYSTEM.md`; this phase decides which state gets which token.
- **04.9** macOS notifications (UserNotifications): a click opens the right project and session; do not notify about a visible session in focus; the Dock counter; the "to the next waiting one" hotkey.
- **04.10** Auto-title: the terminal title (OSC 0/2) is suggested as the session name; a manual name takes priority and is not overwritten.
- **04.11** Fixtures: an emulator of hooks and OSC / BEL signals, two concurrent Runs, duplicate / stale / out-of-order events, a transport failure.

## Checks

- Events of two / several concurrent runs do not get mixed (A19).
- A fixture in a hidden session requests input → tab and project badge, a macOS notification, the hotkey jumps to the session.
- Failure of hooks / the transport → status unknown, the terminal works.
- Real Claude / Codex smoke tests: waiting for permission and task completion; for a provider without a mechanism — a documented unknown.
- An alternate-screen CLI stays visually correct; the app does not write to the PTY.
- The global `~/.claude/settings.json` and `~/.codex/config.toml` did not change (checksum comparison before / after).

## Outputs

- AgentAdapters, AttentionCenter, the event transport and the hook command
- A capability matrix with the version and the source of every status
- ADR-005 (accepted)
- `validation/04-attention.md` and the handoff

## Completion criteria

- [ ] A waiting or finished agent is visible from any project; notifications and the jump work.
- [ ] Every status has a confirmed source or is shown as unknown.
- [ ] Events of another run do not change the current session.
- [ ] The terminal title is suggested as a name; a manual name is not overwritten.
- [ ] The global CLI configuration is not changed.

Related criteria: A18 (status), A19, A20, A31, A32.

## Out of scope

- Saving events between restarts (05), task intervals and durations, the full timeline, resume (08).
- Replacing the TUI with an own chat for the sake of events; exact statuses from keywords or silence; reading a private transcript.
