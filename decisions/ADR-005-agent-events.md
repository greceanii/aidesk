# ADR-005 — Claude / Codex event sources and binding to a session

Date: 2026-10-13 (proposed, phase 00); 2026-10-15 (accepted, phase 04)
Status: accepted
Phases: 00 (feasibility), 04 (implementation and final decision)

## Context and requirement

The user's main pain is figuring out which agent is waiting for a reply. The status must not be derived from silence or keywords (`AGENTS.md`, rule 8). Confirmed events are needed, bound to a specific session and launch, without changing the global CLI configuration (rule 12). The user enabled hooks for the sessions AIDesk starts, through launch parameters only, with a switch in the settings (phase 04, question 1).

## Options

1. Per-launch hooks + a local unix socket (provider hooks).
2. Terminal signals from the engine (OSC 7501 / 9 / 0/2, BEL).
3. Reading the private transcript files of the CLI — rejected (not an API).
4. Global installation of hooks (as Superset and `cmux hooks setup` do) — rejected by rule 12.
5. Trusting Codex hooks with `--dangerously-bypass-hook-trust` — rejected: it disables the trust check for every hook of the process, the user's included.

## Decision

Use 1 and 2 together. Each status names its source and confidence; with no evidence the status is `unknown`.

**Transport.** A unix stream socket per app process: `<data root>/sockets/events-<pid>.sock` (directory 0700 owned by the user, socket 0600, created under `umask 077`; the user's private temporary directory when that path is longer than a socket address). A connection from another user is closed unread (`getpeereid`). No network listener. Sockets of processes that are gone are removed at the next start. `EventSocketServer`, `EventSocketLocation` (AIDeskCore). Threat model: the socket keeps out other users; a process of the same user could write to it, but a message counts only for a live SessionID / RunID pair (random UUIDs known to that run's processes), and a status only changes what the window shows and notifies — it never starts, stops or types into anything.

**Hook command.** `aidesk-hook` — a separate command-line target of the app, copied into `AIDesk.app/Contents/MacOS/` and signed with the bundle; Foundation only, ≈130 KB, ≈15–120 ms per event. The CLI runs `"$AIDESK_HOOK" <provider> <Event>`; the command reads the hook JSON from stdin to its end, keeps only `hook_event_name`, `session_id`, `notification_type`, `source`, `reason`, `tool_name`, `agent_id`, `turn_id`, `error` (each cut to 200 characters; never the prompt, the reply or a tool's input; the list and the socket address are one source file, `HookWire.swift`, compiled into both `AIDeskCore` and the hook target), adds `AIDESK_SESSION_ID` / `AIDESK_RUN_ID` and a message ID, and writes one line (`HookMessage`, version 1) to `AIDESK_EVENTS_SOCKET`. It never writes to stdout / stderr and always exits 0 within 2 s (`alarm`). Nothing is installed outside the bundle: the CLI finds the command through the run's environment.

**Binding.** The app accepts a message only when its SessionID / RunID pair names a run of this launch that is alive and of the same provider; anything else is refused and counted (side panel, "agent events"). The per-run `AgentStatusMachine` then drops a message ID seen before, refuses another run's observations and ignores an observation older than the newest accepted report — a repeat of the same state counts, not only the start of the state (events are ordered by the hook command's clock, or by the time the terminal engine read a terminal signal, taken on SwiftTerm's parser queue, not when the main actor got to it). `idle` does not erase a finished or failed turn the user has not seen. A wait for permissions keeps the tool calls it waits for (`tool_name`, with `agent_id` inside a subagent): a finished tool ends it only when it is one of them, so a parallel call or another subagent's tool does not hide a pending permission; any other state report ends it, and a wait that names no tool ends with any finished tool. When the run ends the status becomes `unknown` (source `runtime`), and nothing that still arrives for the run changes it.

**Claude Code 2.1.300.** `claude --session-id <uuid> --settings '<json>'`, the JSON inline (no file), with the hooks SessionStart, UserPromptSubmit, PermissionRequest, PostToolUse, PostToolUseFailure, Notification, Stop, StopFailure, SessionEnd → `"$AIDESK_HOOK" claude <Event>`. Hooks from `--settings` are added to the user's; the user's keep running (verified again with the debug log). Mapping: SessionStart → `idle`, except with `source` `compact` (it also follows an automatic compaction in the middle of a turn: no state); UserPromptSubmit → `working`; PermissionRequest → `waitingForInput` (permission; it has `tool_name` but no `tool_use_id`); PostToolUse(Failure) → `working` (the user answered; during a wait only for the tool asked for, see Binding); Stop → `taskCompleted`; StopFailure → `error`; SessionEnd → `unknown` (ended); Notification `elicitation_dialog` → `waitingForInput` (question). Notification `permission_prompt` (it repeats PermissionRequest about 6 s later, and did not come when the user answered within a second) and `idle_prompt` are ignored. Claude's OSC 7501 is a second source (`terminalSignal`, confirmed in a Claude session): `working`, `blocked:kind=permission` → waiting, `done` → finished, `idle` → idle (also after an interrupt, which no hook reports), `clear` → unknown; its `msg` is never kept. Observed in phase 04: PermissionRequest 2.8 s after Enter, OSC 7501 `blocked` at the same moment, PostToolUse and Stop after the approval, SessionEnd before the exit.

**Codex CLI 0.162.1.** `-c hooks.<Event>=[{hooks=[{type="command",command="\"$AIDESK_HOOK\" codex <Event>",timeout=3}]}]` for SessionStart, UserPromptSubmit, PermissionRequest, PostToolUse, Stop, Interrupt, SessionEnd, and `-c 'hooks.state={"<key>"={trusted_hash="<hash>"},…}'` as one inline table. The keys (`/<session-flags>/config.toml:<event>:0:0`) and hashes come from the installed Codex: `codex app-server` with the same hook arguments, `initialize` + `hooks/list` (no model request, ≈0.4 s), its input kept open through a FIFO until the answer arrives (it ends at the end of its input before answering). The answer is cached per Codex binary (path, size, modification time); a failed probe stands for 5 minutes, so a Codex whose app-server does not answer does not hold every new session for the 8 s timeout. The user's own hooks (`~/.codex/hooks.json`) stay trusted with this override (checked). If the probe fails, Codex starts without hooks and the session says why ("unavailable: …"); no bypass, no write to `~/.codex`. Every Codex launch also gets `-c tui.notification_method="osc9"` (OSC 9 instead of BEL; its text, the agent's reply, is not kept). Mapping: SessionStart → `idle` (it arrives with the first prompt); UserPromptSubmit → `working`; PermissionRequest → `waitingForInput` (permission); PostToolUse → `working` (during a wait only for the tool asked for, as for Claude Code; both name the shell tool `Bash`, checked with the real CLI after the review of PR #6); Stop → `taskCompleted`; Interrupt → `idle` (interrupted); SessionEnd → `unknown`. The Codex session ID is taken from `session_id` of the hooks (UUIDv7, compared in full) and kept as the provider session reference for `codex resume`; a new session in the same process (`/new`) replaces it. Observed: PermissionRequest 5.7 s after Enter, OSC 9 at the approval request and at the end of the turn. Codex has no status sequence: without hooks its status is `unknown`; a spinner in its title is never a status.

**Terminal signals** (source `terminalSignal`, any session):

| Signal | Meaning | Reliability |
|---|---|---|
| Claude OSC 7501 `state=…` | the program's own status | confirmed in a Claude session; not a status in a shell or Codex session |
| OSC 9 / 99 / 777 | the program asked for attention | confirmed; enters the attention queue as "asks for attention" unless a more specific reason exists |
| BEL | attention request | inferred; never enters the queue |
| OSC 0/2 | a name suggestion | not a status; the CLI's animated progress mark is dropped (`TerminalTitle`) and a tab changes at most twice a second |

**Attention.** The queue (`AttentionQueue`) has one item per session: a confirmed wait, a failed turn, a finished turn, a confirmed attention signal or the user's own mark; the agent working again removes the agent's reason, the end of the agent (run end, SessionEnd, OSC 7501 `clear`) removes a wait, and archiving the session removes its item. The user's mark stays until the session is read: an agent reason over it gives it back when it ends. A session shown in a pane of the key window of the active app is read at once (no badge, no notification). Notifications wait 300 ms, so the signals of one moment give one notification with the most specific reason; a notice still waiting when notifications are switched off is not posted.

**Failure.** Hooks off in the settings, no hook command in the bundle, a socket that cannot be created or stops, an untrusted or unlisted Codex hook: the status comes from terminal signals only — `unknown` for Codex and shells, OSC 7501 for Claude — and the terminal works (checked by removing the socket under a live session).

## Evidence

`validation/00-feasibility.md` (00.8–00.10); `validation/04-attention.md`: core tests (hook message, status machine, adapters, Codex trust, queue, socket), app tests with fixture agents through the real `aidesk-hook` (two concurrent runs, a hidden waiting session, duplicate / late / stale messages, transport failure, the alternate screen), the real Claude Code 2.1.300 and Codex 0.162.1 smoke tests (`Scripts/test.sh cli-attention`), the checksums of the global configs before and after.

## Affected contracts

`CLI-INTEGRATION.md` (capability matrix, binding, terminal signals), `ARCHITECTURE.md` (AgentAdapters, AttentionCenter, the hook target, data files), `DATA-MODEL.md` (agent state `idle`, event `agentStateReported`), `UX.md` (attention as implemented), `DESIGN-SYSTEM.md` (session states), `app/docs/BUILD.md`.

## Revision conditions

A new version of Claude / Codex changes the hooks, the hook payload fields, the trust format or OSC 7501 (re-run `Scripts/test.sh cli-attention`); the user turns hooks off (then only terminal signals and unknown); a need to keep events between restarts (phase 05) or task intervals (phase 08).
