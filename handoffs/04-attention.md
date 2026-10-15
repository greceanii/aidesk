# Phase 04 handoff — attention: agent statuses, notifications and auto-title

Updated: 2026-10-15
Status: DONE
Phase file: [phases/04-attention.md](../phases/04-attention.md)
Phase start commit: 60ec045 (branch `phase-04`, created from `main` fast-forwarded to `origin/main` = 60ec045, the merge of PR #5 with phases 03 and 14)
Last commit: see `git log`
Actual effort: sessions — 1, days — 1

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 04.1 | DONE | `validation/04-attention.md` T01; `raw/claude-help.txt`, `raw/codex-help.txt` | Claude Code 2.1.300, Codex 0.162.1; hook names, `hooks/list` format, `untrusted` approvals gone |
| 04.2 | DONE | `decisions/ADR-005-agent-events.md` (accepted) | Transport, hook command, binding, both adapters, terminal signals, attention, failure |
| 04.3 | DONE | 192ecce; `EventSocketServer`, `EventSocketLocation`, `HookMessage`, `app/AIDeskHook/`; `EventSocketTests`, `HookMessageTests`, T06 hook contract | `sockets/events-<pid>.sock` 0700 / 0600, `getpeereid`; `aidesk-hook` in `Contents/MacOS` |
| 04.4 | DONE | 192ecce; `ClaudeAdapter`; `ClaudeAdapterTests`; T09 | `--settings '<json>'` with 9 hooks; OSC 7501 second source; user hooks keep running |
| 04.5 | DONE | 192ecce; `CodexAdapter`, `CodexHookTrust`, `ProcessInput` (FIFO stdin); `CodexAdapterTests`, resolver tests; T09 | `-c hooks.*` + `hooks.state` from `hooks/list`, cached per binary; no bypass, `~/.codex` untouched |
| 04.6 | DONE | `RunTerminal` signals → `AppModel.receiveTerminalSignal`; T06 `terminalSignalsWithoutHooks` | OSC 9/99/777 confirmed attention, BEL inferred, OSC 7501 status only in Claude sessions; `tui.notification_method="osc9"` for Codex |
| 04.7 | DONE | `AgentState.idle`, `AgentStatusDetail`, `AgentStatusMachine`; `AgentStatusMachineTests`; T06 duplicates / late / stale | Another run refused, message IDs deduplicated, older events stale, run end → unknown |
| 04.8 | DONE | c1d76a1; `AttentionQueue`, `AttentionModel`, `SessionStateStyle`, `DESIGN-SYSTEM.md` "Session states"; `SessionStateStyleTests`; T08 pictures | Dots, unread ring, project badge, Attention section, top-bar banner; read when shown in the key window of the active app |
| 04.9 | DONE | `AttentionNotifier` (UserNotifications), Dock tile, ⇧⌘U, notification click → `AppDelegate`; T06; `AttentionUITests` (T11a); the user's Finder check (T11b) | The permission is asked at the first notice; a click opens the project and the session |
| 04.10 | DONE | `TerminalTitle`, `SessionItem.observeTerminalTitle` throttle; `TerminalTitleTests`, T06 titles | Spinner marks dropped; ≤ 2 changes a second; manual name kept |
| 04.11 | DONE | `Fixtures/agent-events.sh`, `agent-load.sh`; `AttentionTests` (10) | Two runs, duplicates / stale / out-of-order, transport failure, alternate screen |
| 04.12 | DONE | T01–T12 PASS: perf-smoke row 13008d7; T11a UI tests 22 / 22 with the user's Automation Mode approval; T11b the Release app from Finder confirmed by the user (2026-10-15) | |
| 04.13 | DONE | ADR-005 (+ INDEX), `CLI-INTEGRATION.md`, `DATA-MODEL.md`, `UX.md`, `ARCHITECTURE.md`, `DESIGN-SYSTEM.md`, `RISKS.md` (Q14, Q21, Q24, Q30), `app/docs/BUILD.md`, `app/AGENTS.md`, `validation/04-attention.md`, `STATUS.md`, `ACCEPTANCE.md` (A18, A20 partly; A19, A31, A32) | |

## Environment

- Dirty files / changes by other authors: none (clean working tree at 60ec045).
- macOS / CPU / RAM: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB.
- Xcode / Swift / SDK / scheme: Xcode 26.3 (17C529), Swift 6.2.4, SDK 26.2, swift-format 6.2.3; project `app/AIDesk.xcodeproj`, scheme `AIDesk` (new target `AIDeskHook`).
- Engine / CLI versions: SwiftTerm 1.99.0 (2dad6a1); Claude Code 2.1.300 (`~/.local/bin/claude`), Codex CLI 0.162.1 (`/opt/homebrew/bin/codex`).

## Implemented

- **Domain (AIDeskCore, `Agents/`, `Attention/`).** `HookMessage` (the wire format, allow-listed fields), `EventSocketServer` / `EventSocketLocation` (the unix socket), `AgentStatusMachine` (per run: other run, duplicate, stale), `ClaudeAdapter` (inline `--settings`, hook and OSC 7501 mapping), `CodexAdapter` + `CodexHookTrust` (`hooks/list` probe through `codex app-server`, cached), `ShellAdapter`, `AgentAdapters`, `TerminalTitle` (progress marks dropped), `AttentionQueue` (one item per session, urgency, next). `ProcessRunner.run(input:)` keeps a program's stdin open through a FIFO until its answer arrives. `LoginShellLaunchProfileResolver` takes the adapters and puts their arguments before the user's, their environment after the user's overrides. `AgentState.idle`, `AgentStatusDetail`, `SessionEvent.Kind.agentStateReported`.
- **Contract changes (recorded here, `app/AGENTS.md` allows the implementing phase to refine them).** `AgentAdapter.launchAdditions(for:context:)` is async and takes a `LaunchContext` (the CLI path, the directory, the environment, the hook endpoint); `AgentInput.hook` carries a `HookMessage`; `AgentObservation` has `state` and `detail`. `AttentionCenter` follows status changes (`statusChanged(of:to:)`, `signal`, `markRead`, `markUnread`, `next`) instead of raw events, because the status machine already removed duplicates and stale events. `LaunchRequest` has `hooks` / `hooksUnavailable`, `ResolvedLaunch` has `hooks`; `ChildEnvironment.make(agent:)`.
- **Hook command.** `app/AIDeskHook/main.swift` → `aidesk-hook`, a tool target with no dependencies, embedded into `Contents/MacOS` by the app's "Embed Hook Command" phase; the project file got the target by hand (IDs `…32`–`…3D`).
- **App.** `AgentHub` (the socket, parse, arrival order, refusals), `AppModel+Attention` (accept only a live run of this launch with the same provider; observations through the adapter and the session's machine; the queue; read when seen; notices after 300 ms, one per moment; Dock count; ⇧⌘U; open from a notification), `AttentionModel`, `AttentionSettings` (hooks per provider, notifications, sound, Dock — on by default), `SystemAttentionNotifier` / `RecordingAttentionNotifier`, `SettingsView` (⌘,), focus tracking (window key, app active). `SessionItem`: agent status, events in memory (200), hooks attachment, descriptions, title throttle. UI: `StatusDot` by `SessionIndicator`, unread ring, `AttentionBadge`, `AttentionRow` (sidebar section), `AttentionBanner` (top bar), agent facts in the pane header, the side panel and the status bar, Mark as Read / Unread, Session → Show Next Waiting Session (⇧⌘U). `FeedbackKind` shared by banners and badges.
- **Design decision.** `DESIGN-SYSTEM.md` "Session states": working `statusBrand`, waiting `statusWarning`, finished `statusSuccess`, turn failed `statusError`, ready `statusNeutral` (filled = the agent reported it); running / unknown a `statusNeutral` ring, launch failed a `statusError` ring, ended a `textDisabled` ring; attention reasons → feedback kinds (waiting warning, failed error, finished success, signal / mark info). The shell's running dot changed from green (phases 03, 14) to a neutral ring: green now means "finished".
- **Tests and tools.** Core +38 tests; app `AttentionTests` (10), `SessionStateStyleTests` (4), snapshot scenario `attentionStates`, `RealCLIAttentionTests` (`Scripts/test.sh cli-attention`), `AttentionUITests` (+ dark); perf-smoke stage with 5 busy agents; fixtures `agent-events.sh`, `agent-load.sh`; `--seed-agent-sessions`, `--notifications`.

## Not implemented

- Events are kept in memory only (phase 05 stores them); task intervals and durations are phase 08.
- No "permission granted / denied" hook exists in Claude Code: after an approval the status turns to working on PostToolUse or OSC 7501; after a denial with Esc on OSC 7501 `idle`.
- Codex reports no failed turn (no StopFailure-like hook) and nothing without hooks except OSC 9; its title spinner is never used as a status.
- Interrupting Claude (Esc) is seen only through OSC 7501 `idle` (no hook).
- A notification click after the app was relaunched finds no session (sessions are not saved until phase 05).

## Decisions

- ADR-005 accepted (see the ADR). The user's answers (2026-10-15):
  1. Hooks for Claude and Codex sessions on — only through launch parameters (`claude --settings`, `codex -c` with trust from `hooks/list`), without `--dangerously-bypass-hook-trust` and without writing global configs; a switch in the settings; off → terminal signals only, honest unknown.
  2. macOS notifications and the Dock counter on by default, except for the session that is visible and in focus; a click opens the project and the session.
  3. The user's global Claude hooks are not touched; the phase reports which fire in AIDesk sessions and gives a filter line (`validation/04-attention.md`, "The user's global hooks").
- Routine decisions: a socket per app process (two instances never clash); the hook command as a separate target, not the app binary (startup cost, no AppKit for a hook); inline `--settings` JSON (no file to manage); `idle` added to the agent states (the agent's own "ready" report; never from silence); notification sound on by default (the user's `afplay` hooks also sound until filtered).

## Checks

`validation/04-attention.md`: T01–T12 PASS (perf-smoke row 13008d7: RSS −3%, CPU −3%, switch p95 −13% against e76511e; 5 busy agents 1.49 → 4.73 → 1.47% of a core; UI tests 22 / 22; the Finder check by the user). Commands:

```sh
cd app
Scripts/lint.sh
Scripts/test.sh core unit
Scripts/build.sh Debug && Scripts/build.sh Release
Scripts/test.sh snapshots                  # pictures, opt-in
Scripts/test.sh cli-attention              # real CLIs, paid, opt-in
Scripts/test.sh ui                         # needs the user's Automation Mode approval
Scripts/perf-smoke.sh --phase 04 --record
```

## Running and manual checks

Build: `cd app && Scripts/build.sh Release`; the app: `app/build/DerivedData/Build/Products/Release/AIDesk.app`. Fixture folders for the checks: `/private/tmp/aidesk-fixtures/phase-04/proj-codex`, `/private/tmp/aidesk-fixtures/phase-04/proj-claude` (empty; created for this phase).

Manual checks T11 (the user):

1. **UI tests with Automation Mode.** `cd /Users/macbook/Sites/aidesk/app && Scripts/test.sh ui`, approve the system prompt (password / Touch ID), do not use the Mac meanwhile (about 8 minutes). Expected: "Executed 22 tests, with 0 failures" (the 20 of phases 02–03 and 14 plus `AttentionUITests` light and dark).
2. **Release from Finder, notifications, Dock, the click, ⇧⌘U** (no paid request): `open -R …/Release/AIDesk.app`, double-click it. Add both fixture folders as projects. In `proj-codex`: + Session → Shell, type `sleep 5; printf '\e]9;done\a'` and Enter, then at once select the project `proj-claude`. After 5 s: macOS asks for the notification permission (first time only) → Allow; a notification "Shell asks for attention" ("Shell · proj-codex"); the badge "1" on `proj-codex`, the Attention section, the banner in the top bar, "1" on the Dock icon. Click the notification (or open it from Notification Center): AIDesk shows `proj-codex` and that shell; the badge, the banner and the Dock number go away. Again with the app in the background (switch to Finder after Enter): the notification and the Dock number appear, the click brings AIDesk back on the session. Once more staying in `proj-claude`: ⇧⌘U (or Session → Show Next Waiting Session) opens the shell. AIDesk → Settings… (⌘,): five switches, all on; switching off "Show the count on the Dock icon" hides the Dock number. Quit with the shell running asks as before.
3. Optional, one paid request: in a Claude Code session ask for something that needs a permission (for example "run `touch probe.txt`"), switch to another project: "Claude Code is waiting for permission"; approve after the click; at the end "Claude Code finished its task". The user's own `afplay` hook sounds too until it is filtered.

## Next actions

Phase 04 is DONE. The next ready phase is **05 persistence and history** (recommended order; hard dependency 03 met); 06 is ready too; 08 now has 04 and needs 05. Carry over: the user adds the `AIDESK_SESSION_ID` filter to their global hooks if they want them silent in AIDesk (`validation/04-attention.md`, "The user's global hooks"); phase 05 stores the in-memory agent events (`SessionItem.agentEvents`) through `SessionStore.append` and keeps the provider session references (Claude's preset ID, Codex's from its hooks); RISKS Q24 / Q30 on CLI updates and signing; the agent-load cost and Q28 for phase 09. The branch is not pushed: the user pushes it and opens the PR.

## Review of PR #6 (2026-10-15, after DONE)

Findings of two code reviews were fixed on `phase-04` (`validation/04-attention.md`, "Review of PR #6": R1–R17, with the test of each). Contract refinements recorded here, as `app/AGENTS.md` asks:

- `TerminalAdapter.signals()` yields `TimedTerminalSignal` (the signal and when SwiftTerm's parser read it); `AgentInput.terminal(_:at:)`.
- `AgentObservation.tool`: the tool call a permission is for, or the one that finished (`HookMessage.toolKey`: `tool_name`, with `agent_id` inside a subagent). `agent_id` is a kept hook field.
- `AgentStatusMachine`: stale against the newest accepted report; a wait for permissions ends only by one of its tools or another state; nothing changes after `runEnded`.
- `AttentionCenter` / `AttentionQueue`: `AttentionChange.lowered`; marks survive the agent's reasons; `.unknown` removes a wait.
- `CodexHookTrust(probe:retryAfter:)`: a failed probe stands for 5 minutes.
- `HookWire.swift` in `AIDeskCore` is compiled into the `AIDeskHook` target too.

After the review the UI tests passed again, 22 / 22, with the user's Automation Mode approval, and `Scripts/test.sh cli-attention` passed at the user's request with two new checks (the approved call ends the wait before the turn ends; the tool names match: `Bash` for both CLIs). A known limit, not changed: Claude Code's provider session reference stays the launch's `--session-id`; after `/clear` Claude starts a new session ID (phase 05 decides which one `claude --resume` gets).

## Completion criteria

- [x] A waiting or finished agent is visible from any project; notifications and the jump work — T06, T09, the UI tests T11a, the real notification and its click in the Release app T11b.
- [x] Every status has a confirmed source or is shown as unknown — capability matrix (`CLI-INTEGRATION.md`), T06, T09.
- [x] Events of another run do not change the current session — T06, `AgentStatusMachineTests`.
- [x] The terminal title is suggested as a name; a manual name is not overwritten — T06, `TerminalTitleTests`, `NavigationTests`.
- [x] The global CLI configuration is not changed — T10.
