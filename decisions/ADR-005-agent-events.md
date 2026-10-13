# ADR-005 — Claude / Codex event sources and binding to a session

Date: 2026-10-13
Status: proposed (preliminary after phase 00; final — phase 04, step 04.2)
Phase: 00

## Context and requirement

The user's main pain is figuring out which agent is waiting for a reply. The status must not be derived from silence or keywords (`AGENTS.md`, rule 8). Confirmed events are needed, bound to a specific session and launch, without changing the global CLI configuration (rule 12).

## Options

1. Per-launch hooks + a local unix socket (provider hooks).
2. Terminal signals from the engine (OSC 7501 / 9 / 0/2, BEL).
3. Reading the private transcript files of the CLI — rejected (not an API).
4. Global installation of hooks (as Superset and `cmux hooks setup` do) — rejected by rule 12.

## Decision (preliminary)

Use 1 and 2 together, with a reliability label.

**Binding.** Every Run gets `AIDESK_SESSION_ID`, `AIDESK_RUN_ID`, `AIDESK_EVENTS_SOCKET`, `AIDESK_HOOK` in its PTY environment. The hook command (`AIDeskHook <provider> <event>`, part of the bundle) reads the JSON from stdin, adds these IDs, sends one line to the socket (0600, `FD_CLOEXEC`), writes nothing to stdout and always exits with 0. The app accepts an event only if the SessionID / RunID pair exists and the Run is alive. The payload is stored as a summary without the text of prompts and replies.

**Claude Code 2.1.296.** `claude --session-id <uuid> --settings <app file>`; the file contains the SessionStart, UserPromptSubmit, Notification, PermissionRequest, Stop, StopFailure, SessionEnd hooks with the command `"$AIDESK_HOOK" claude <Event>`. Hooks from `--settings` are **added** to the user's hooks (verified with the debug log); the user's hooks are not disabled. Observed sequence: PermissionRequest ≈ when the dialog is shown, Notification `permission_prompt` ≈6 s later, Notification `idle_prompt` after 60 s of idle, Stop at the end of a turn.

**Codex CLI 0.162.1.** `-c hooks.<Event>=[{hooks=[{type="command",command=…,timeout=3}]}]` for SessionStart, UserPromptSubmit, PermissionRequest, Stop, SessionEnd, Interrupt. Trust is also per launch: Codex reads `hooks.state` from session flags as well; the app gets the key and the `currentHash` of each of its hooks from Codex itself (`codex app-server` → `hooks/list`, ≈0.4 s, can be cached by Codex version and hook text) and passes `-c 'hooks.state={"<key>"={trusted_hash="…"}}'` as one inline table (the key contains a dot). Without `--dangerously-bypass-hook-trust` and without writing to `~/.codex`. SessionStart arrives on the first turn, not when the TUI starts. The Codex session identifier is taken from the `session_id` of SessionStart (UUIDv7, compare it in full).

**Terminal signals** (source `terminalSignal`):

| Signal | Meaning | Reliability |
|---|---|---|
| Claude OSC 7501 `state=working / blocked:kind=permission / done / idle / clear` | machine-readable program status | high for Claude, but any process can output OSC 7501 |
| Codex OSC 9 with `-c tui.notification_method="osc9"` | end of a turn / attention request (text = the agent's reply — do not store) | `terminalSignal`, refine the type by a hook |
| BEL | attention request (Codex by default at the end of a turn) | `inferred` |
| OSC 0/2 | a name suggestion (Claude — the task topic without `-n`; Codex — "<topic> \| <directory>" and a spinner while working) | for the title, not for the status |

**Failure.** If the hooks did not arrive (the CLI was updated, a hook is not trusted, the socket is unavailable), the status is `unknown` and the terminal works. An unknown SessionID / RunID pair — the event is rejected and written to diagnostics.

## Evidence

`validation/00-feasibility.md`, 00.8–00.10: two concurrent sessions of each CLI, 18/18 events accepted with the right IDs; resume of both CLIs; the checksums of the global configs before and after matched. `experiments/phase-00/scripts/codex_hooks.py`, `fixtures/claude-hooks.json`.

## Affected contracts

`CLI-INTEGRATION.md` (CLI capabilities, binding, terminal signals), `ARCHITECTURE.md` (AgentAdapters), phase 04 (04.1–04.6, 04.10), phase 02 (02.4 — environment variables).

## Revision conditions

A new version of Claude / Codex changes the hooks, the trust format or OSC 7501; the final decision of phase 04; the user does not enable hooks (then only terminal signals and unknown).
