# Phase 08 — Task timeline, dates and provider resume

Effort: 1–3 days. Status — `../STATUS.md`. General workflow — `../START-HERE.md`.

## Goal

The user understands when and what was done in a session and can continue the agent's past work; the app does not present guesses as exact task boundaries.

## Dependencies

Hard: 04 (agent events), 05 (storage and the event log).

## Inputs

- [CLI-INTEGRATION.md](../CLI-INTEGRATION.md)
- [DATA-MODEL.md](../DATA-MODEL.md)
- [UX.md](../UX.md)
- [DESIGN-SYSTEM.md](../DESIGN-SYSTEM.md)
- [TESTING.md](../TESTING.md)
- [SOURCES.md](../SOURCES.md)

## Steps

- **08.1** The session timeline from the saved log: creation, launches, input, output, agent events, exit, resume — with the source and reliability.
- **08.2** The full date / time / timezone in the timeline and the tooltip; short activity in the popup. Clearly distinguish last output / last input / task event.
- **08.3** TaskInterval: start / end / duration only from confirmed events, elapsed by monotonic clocks, reliability labels; the process duration is not presented as the task time.
- **08.4** Markers are not inserted into the PTY grid; the timeline / overlay lives outside the ANSI-controlled terminal surface.
- **08.5** A manual note on a task and its time; search by titles / notes.
- **08.6** Provider resume: Claude — `claude --resume <providerSessionRef>` with the original cwd; Codex — `codex resume <id>` when the identifier is saved. A new Run, a clear error; do not confuse it with reattach.
- **08.7** Opening history, resume and reattach are different events in the timeline.
- **08.8** Fixtures: timezone change, DST, clock jump, stale events, resume unavailable.

## Checks

- UTC display, timezone change, DST, clock jump, interval reliability.
- An alternate-screen CLI stays visually correct after timeline events.
- Resume is checked separately per provider in a fixture directory; an unavailable resume gives a clear error.

## Outputs

- Timeline, TaskInterval and provider resume
- The timestamp contract and resume limits in `CLI-INTEGRATION.md`
- `validation/08-timeline-history.md` and the handoff

## Completion criteria

- [ ] Full dates and context are available; example dates are replaced by real events.
- [ ] A task duration is shown only with a reliable source, otherwise explicitly unknown.
- [ ] Resume creates a new Run in the original cwd and is not presented as reattach.
- [ ] The native timeline does not break the TUI.

Related criteria: A11, A17, A18 (duration), A20.

## Out of scope

- Hidden parsing of a private transcript, exact statuses from keywords or silence.
- Automatic resume of all sessions after a restart.
