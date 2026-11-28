# Phase 18 — Scenarios across sessions

Effort: 5–8 days. Status — `../STATUS.md`. General workflow — `../START-HERE.md`.

## Goal

Let the user describe a scenario once and have AIDesk run it across agent sessions: the user's request of the second beta day (2026-10-30, `../handoffs/11-beta-acceptance.md`, "11.7 — the second beta day", F14). The user's example (one of many, not the only case): open a Claude and a Codex session, send both "Do a code review of <MR link>"; when both are finished, take Codex's result and send Claude "Fix what you found, and here is what the other agent found after its review: <Codex's result>"; at the end expect from Claude "All findings fixed and pushed to the MR".

## Dependencies

Hard: 11 (the beta accepted), 15 (the design system). Recommended after 17: scenarios type into agent sessions on the user's behalf, so they are built on the audited base (the user's order 16 → 17 → 18 → 12). Postponed by the user on 2026-11-21: now the last phase, after 22, the Windows phases (23 and later) and 19; the build is universal by then (phase 19) and stays so. The user's answers of 2026-11-21 are below; check at the start that they still hold.

## Questions for the user before starting

The user's answers of 2026-11-21 (to be recorded in PRODUCT, UX, CLI-INTEGRATION, ADR-005 and SECURITY by the phase; at the start ask only whether they still hold):

- 1: a form of steps in the app; scenarios kept in AIDesk, shared or per project; parameters (an MR link) asked at the start; a scenario makes no files in the user's projects.
- 2: a step waits until the agent finished its turn — the status from the hooks, never keywords in the output (`AGENTS.md` rule 8); a permission request or a question from the agent pauses the scenario until the user; a step has a time limit, after which the scenario pauses until the user; no check of a phrase in the answer.
- 3: the agent's last message (Claude's `last_assistant_message` in the Stop hook, Codex's last agent message) is read only for the running scenario and kept in memory until it ends; never written to disk (the store, logs, Export Diagnostics); the scenario's log has only what was sent and when. An agreed scope change of ADR-005, recorded there and in SECURITY.md.
- 4: at the start the user chooses "confirm every message" (shown in full, sent only on a click) or "run on its own".
- 5: a turn limit per scenario (10 by default) and a time limit per scenario; Stop always visible; a stopped scenario sends nothing more; a scenario never types into a working session or one waiting for a permission, and never runs Git or writes files itself.

The questions as first asked:

1. How a scenario is written: a form of steps in the app, a small text file in the project (kept in Git) or both? Parameters (the MR link) asked at the start?
2. What a step waits for: the session finished (the attention status), a phrase in the agent's last message, the user's confirmation, a time limit?
3. Passing one agent's result to another: the agent's last message (Claude's `last_assistant_message` in the Stop hook, Codex's last agent message) — today AIDesk keeps no content of agent messages by rule (ADR-005); reading it for a scenario is a scope change to agree, with what is kept and where.
4. Confirmation: every message a scenario sends is shown and sent only after the user's click, or the user allows a scenario to run on its own once started?
5. Paid requests: a scenario's turns are the user's own requests; any limit per scenario (turns, time)?

## Inputs

- [PRODUCT.md](../PRODUCT.md), [UX.md](../UX.md), [CLI-INTEGRATION.md](../CLI-INTEGRATION.md), [ADR-005](../decisions/ADR-005-agent-events.md), [ADR-012](../decisions/ADR-012-product-design.md)
- `../SECURITY.md` (phase 17)

## Steps

- **18.1** Prototypes first (ADR-012): a scenario's definition, starting it with its parameters, a running scenario (its steps, which session each runs in, what it waits for, the text to be sent), a failed or stopped step; republish the artifacts; the user chooses.
- **18.2** The scenario model and its store (a migration if needed: say before the user's first launch what to copy, Q38); scenarios per project.
- **18.3** The runner: starting sessions, sending text into a session's terminal as typed input, waiting on the agent's status from the hooks (never on keywords in the output, `AGENTS.md` rule 8), passing the agreed result between steps, stop / pause / resume, nothing sent to an ended or a busy session.
- **18.4** Safety: confirmation as decided, limits, the scenario never runs Git or writes files itself (the agents do, as the user asked them), a log of what was sent.
- **18.5** Tests (unit with fake agents, the hook path with recorded events, the real CLIs opt-in with one short request per provider and the user's go), perf-smoke, documents (PRODUCT, UX, USER-GUIDE, CLI-INTEGRATION, DATA-MODEL), the report.

## Checks

- The user's example runs end to end on a fixture repository with the real CLIs (at the user's go, short requests).
- A scenario never types into a session that is working or waiting for a permission; a stopped scenario sends nothing more.
- No new constant CPU while a scenario waits (it is woken by status changes).

## Outputs

- Prototype boards for scenarios in `design/`, both artifacts republished
- Scenario model, store and runner in the app
- `validation/18-scenarios.md` and the handoff

## Completion criteria

- The user's choices from the prototypes built and looked at by the user; the user ran a scenario of their own.
- `../ACCEPTANCE.md` rows unchanged or extended with the user's agreement.


## Out of scope

- A scenario that runs Git, writes files or calls an API itself.
- Scheduled or unattended scenarios started without the user.
- Sharing scenarios between users or Macs.
