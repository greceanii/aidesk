# Validation report 04 — attention: agent statuses, notifications and auto-title

Date / commit: 2026-10-15; phase start 60ec045 (branch `phase-04` from `main` fast-forwarded to `origin/main` = 60ec045, the merge of PR #5 with phases 03 and 14). Automated checks on the commits of the branch (see `git log`), the final ones listed per check.
Environment: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB, one screen (built-in Retina 120 Hz × 2); Xcode 26.3 (17C529), SDK 26.2, Swift 6.2.4, swift-format 6.2.3; Debug for the tests, Release for perf-smoke.
Engine: SwiftTerm 1.99.0 (2dad6a1). Real CLIs: Claude Code 2.1.300 (`~/.local/bin/claude` → `versions/2.1.300`), Codex CLI 0.162.1 (`/opt/homebrew/bin/codex`, Homebrew cask). iTerm2 3.7.3 (for its `cc-status` utility only, read, not run).
Fixture paths: test-owned temporary directories (`/tmp/aidesk-t-*`, `/tmp/aidesk-snap-*`, `/tmp/aidesk-cli-*` — short, because a socket path holds 104 bytes —, `$TMPDIR/aidesk-tests-*`, `$TMPDIR/aidesk-ui-*`), `app/Fixtures/` (`agent-events.sh` and `agent-load.sh` are new), for the real CLIs `/private/tmp/aidesk-fixtures/phase-00/proj-a`. No check reads or writes the user's `~/Library/Application Support/dev.aidesk.AIDesk/` or the app's user defaults.
Raw data: `validation/04-attention/raw/` (outside Git): CLI help texts, config checksums before / after, window pictures (`snapshots/`), real CLI screens and Claude's debug log (`cli/`).

| ID | Command / steps | Expected result | Actual result | Status |
|---|---|---|---|---|
| T01 | 04.1: `claude --version`, `codex --version`, `--help` of both, `codex features list`, the hook event names in the Claude binary, `codex app-server` → `hooks/list` with test hooks | The current capabilities recorded; changes against phase 00 found | Claude Code 2.1.296 → **2.1.300**: `--settings <file-or-json>`, `--session-id`, `--debug-file`, `--permission-mode` present; hook events include PermissionRequest, PostToolUse(Failure), StopFailure, Notification types `permission_prompt` / `idle_prompt` / `elicitation_dialog`; OSC 7501 still emitted. Codex **0.162.1** (unchanged): feature `hooks` stable; events SessionStart, UserPromptSubmit, PreToolUse, PermissionRequest, PostToolUse, Stop, SessionEnd, Interrupt, SubagentStop, PreCompact (unknown names ignored); keys `/<session-flags>/config.toml:<event>:0:0`, independent of the directory; the user's hooks stay trusted with the app's `hooks.state`; `app-server` ends at the end of its input before answering; `approval_policy="untrusted"` was removed ("no longer supported"). Matrix: `CLI-INTEGRATION.md` | PASS |
| T02 | `cd app && Scripts/lint.sh` | No findings; layering; no raw colours outside `DesignTokens` | "swift format lint: no findings" (now including `AIDeskHook/`), "layering: AIDeskCore imports no UI framework", "design tokens: no raw or system colours …" | PASS |
| T03 | `Scripts/test.sh core` | Core tests pass, warnings as errors | 137 tests in 27 suites passed (99 before). New: `HookMessageTests`, `AgentStatusMachineTests`, `ClaudeAdapterTests`, `CodexAdapterTests`, `AttentionQueueTests`, `TerminalTitleTests`, `EventSocketTests`, `ProcessInputTests`, 4 resolver tests | PASS |
| T04 | `Scripts/check.sh` (lint, `test.sh core unit`, Debug and Release builds) | App tests pass | 123 tests in 23 suites: 112 passed, 11 opt-in skipped by design (5 real CLI smoke, 2 real CLI attention, 1 real CLI theme, 3 window pictures). New: `AttentionTests` (10), `SessionStateStyleTests`, `RealCLIAttentionTests` (opt-in), `SnapshotTests.attentionStates` (opt-in); `HotkeyTests`, `NavigationTests`, `ReadabilityMeasureTests` updated (below) | PASS |
| T05 | `Scripts/build.sh Debug`, `Release`; `xcodebuild build-for-testing`; `codesign --verify --deep --strict` of the app | Builds without warnings; `aidesk-hook` in `Contents/MacOS`, signed | "BUILD SUCCEEDED" (only the known `appintentsmetadataprocessor` line), "TEST BUILD SUCCEEDED"; `aidesk-hook` 133 KB (Debug), ad-hoc signed, the bundle verifies | PASS |
| T06 | `AttentionTests` (app, 04.11): fixture agents (`agent-events.sh`) through the real bundled `aidesk-hook` and the event socket | A19, the hidden waiting session, focus, one notification per moment, transport failure, terminal signals without hooks, duplicate / late / stale messages, titles, the hook command's contract, A20 | 10 of 10 passed: two concurrent runs keep their own statuses, a forged pair (one session's ID with another's run) is refused; a hidden session of another project → its badge, the banner, one notice ("Claude Code is waiting for permission", "Waiting · b"), Dock count 1; ⇧⌘U opens it, it is read, the notice withdrawn, count 0; a session in focus is never notified, in the background it is; Codex's OSC 9 + Stop of one moment give one notice "Codex finished its task"; with the socket removed the hook events are lost, the status stays unknown, the terminal echoes input, Claude's OSC 7501 still gives a status; a bell is not queued, OSC 7501 in a shell is not a status, OSC 9 is; a late prompt does not undo a Stop, a message delivered twice counts once, a message for an ended run is refused; a spinner renames nothing, two changes in 0.5 s give the last one, a manual name stays; the hook command keeps 3 of 7 fields (no prompt, no tool input), prints nothing, exits 0, and exits 0 within 2 s with no app; a full-screen program's alternate screen is unchanged by four hook events and an OSC 7501 report | PASS |
| T07 | `SessionStateStyleTests` | The state → token tables of `DESIGN-SYSTEM.md` match the code; contrast | 4 passed: 8 states (dot shape and token), 5 attention reasons (feedback kind); filled dots ≥ 3:1 on `islandBackground`, badge / banner text ≥ 4.5:1 on every feedback background, both themes | PASS |
| T08 | `Scripts/test.sh snapshots` (new `attentionStates`) | Pictures of the attention UI in both themes | `raw/snapshots/attention-{light,dark}.png`, `attention-popup-{light,dark}.png`: working / waiting / finished / failed / ready / running dots, unread rings, badges 3 and 1, the Attention section, the banner, the popup's short states and "Waiting since". Looked at by the agent; two fixes made from it (below) | PASS (agent's look) |
| T09 | `Scripts/test.sh cli-attention` (04.12): real Claude Code 2.1.300 and Codex 0.162.1 through `AppModel`, in the fixture project, one paid turn each | Hooks attached; waiting for permission, then finished, from hooks; SessionEnd; no refused message | Both passed (Claude 15 s, Codex 16 s). See "Real CLIs" | PASS |
| T10 | `shasum -a 256` of `~/.claude/settings.json`, `~/.codex/config.toml`, `~/.codex/hooks.json`, `~/.zshrc`, `~/.zprofile` before the phase and after T09 | Unchanged | Identical (`raw/checksums-{before,after}.txt`). `~/.claude.json` changed: it is Claude Code's own state file, rewritten by every Claude run (this agent's session included); it is not configuration and not in rule 12's list | PASS |
| T11a | `Scripts/test.sh ui`, run by the user with the Automation Mode approval (2026-10-15, on 4bead3c) | The phase 02–03 and 14 UI tests and `AttentionUITests` pass in both themes | "Executed 22 tests, with 0 failures" (343 s): `LaunchSmokeTests`, `TabsUITests` and their `…Dark` (16), `IslandsUITests` (4), `AttentionUITests` and `AttentionUITestsDark` (≈20 s each: the badge "1 needs attention", the Attention row, the banner "Claude Code in ui-there is waiting for permission", "recorded: 1 posted … badge 1"; Show Next Waiting Session → ui-there / "Claude Code · Agent 1" / "waiting for permission", attention 0, "1 withdrawn, badge 0"; PostToolUse → working) | PASS |
| T11b | Manual checks by the user (handoff, "Running and manual checks", step 2): the Release app from Finder | The notification permission at the first notice; a real notification; a click opens the project and the session; the Dock counter; ⇧⌘U; the settings | Confirmed by the user on 2026-10-15 ("done"). App log: pid 16526 at 13:32, Release, launch PATH `/usr/bin:/bin:/usr/sbin:/sbin`, cwd `/` (a Finder launch); "agent events: listening on ~/Library/Application Support/dev.aidesk.AIDesk/sockets/events-16526.sock"; a shell run started at 13:33:07; "notifications allowed" at 13:34:03 (the permission asked at the first notice); "Quit: stopping 1 live runs" at 13:35:59, the run ended; the `sockets` directory (0700) empty after Quit | PASS |
| T12 | `Scripts/perf-smoke.sh --phase 04` on the primary screen with the window visible and key | A row compared with e76511e (phase 14); more than 20% analysed; busy agents leave no constant load | Row 13008d7 (visible True/True, load 11.9): RSS 80.3 MB (−3%), descendants 32.2 MB (0%), app CPU 9.38% (−3%), switch p95 29.8 ms (−13%), 1 renderer; 5 busy agents: app CPU 1.49% → 4.73% → 1.47%. See "Performance" | PASS |

## Phase checks (phase file "Checks")

| Check | Evidence |
|---|---|
| Events of two / several concurrent runs do not get mixed (A19) | T06 `eventsOfConcurrentRunsDoNotMix`; `AgentStatusMachineTests.refusesAnotherRun`; T09 (0 refused) |
| A fixture in a hidden session requests input → tab and project badge, a macOS notification, the hotkey jumps to the session | T06 `aWaitingSessionElsewhereIsBadgedNotifiedAndJumpedTo` (the notice recorded); `AttentionUITests` in the real app, both themes (T11a); the real notification, its click, the Dock counter and ⇧⌘U in the Release app from Finder (T11b) |
| Failure of hooks / the transport → status unknown, the terminal works | T06 `withoutTheTransportTheStatusIsUnknownAndTheTerminalWorks`; `CodexAdapterTests` (no trust → no hooks, the reason kept); resolver tests |
| Real Claude / Codex smoke tests: waiting for permission and task completion | T09 — both providers have a mechanism; no provider is left without one |
| An alternate-screen CLI stays visually correct; the app does not write to the PTY | T06 `statusesNeverWriteIntoTheTerminal`; no code path of phase 04 writes to a run (statuses live in `SessionItem`, never in the stream) |
| The global `~/.claude/settings.json` and `~/.codex/config.toml` did not change | T10 |

## Real CLIs (T09)

Commands: `cd app && Scripts/test.sh cli-attention`. Fixture: `/private/tmp/aidesk-fixtures/phase-00/proj-a` (Claude's directory trust from phase 00). The launch is the app's: the Finder environment, the login shell PATH probe, `--session-id` / `--no-daemon`, the adapters' additions.

| | Claude Code 2.1.300 | Codex CLI 0.162.1 |
|---|---|---|
| Test-only arguments | `--permission-mode default --debug-file <raw>` | `-c projects={…trusted}`, `-c sandbox_mode="read-only"`, `-c approval_policy="on-request"` |
| App's additions | `--settings '<json>'` (9 hooks), `AIDESK_HOOK`, `AIDESK_EVENTS_SOCKET` | `-c tui.notification_method="osc9"`, 7 × `-c hooks.<Event>=…`, `-c hooks.state={…}` from `hooks/list`, the same variables |
| Launch resolved (PATH probe; for Codex with the trust probe) | 1.5 s | 1.4–2.1 s |
| Prompt | Bash `/usr/bin/touch aidesk-04-claude-probe.txt`, reply FINISHED | `touch aidesk-04-codex-probe.txt` (ask for approval), reply FINISHED |
| Waiting for permission | 2.8 s after Enter, hook PermissionRequest, detail permission, attention "inputRequired" | 5.7 s after Enter, hook PermissionRequest, same |
| After Enter (approve) | the file created; PostToolUse → working, Stop → finished | same |
| Events of the run | OSC 7501 `?`/idle, SessionStart, UserPromptSubmit, OSC 7501 working, PermissionRequest, OSC 7501 blocked, working, PostToolUse, Stop, OSC 7501 done | SessionStart (with the prompt), UserPromptSubmit, PermissionRequest, OSC 9 (the approval request), PostToolUse, Stop, OSC 9 (end of turn) |
| Notices (recorded) | "Claude Code is waiting for permission", "Claude Code finished its task"; Dock count 1 | "Codex is waiting for permission", "Codex finished its task"; Dock count 1 |
| Hub | 5 accepted, 0 refused | 5 accepted, 0 refused |
| OSC codes seen | OSC 0 ×2, OSC 7501 (query, idle, working ×2, blocked, done) | OSC 0 ×100 in 16 s (the title spinner), OSC 10 / 11 (colour queries), OSC 9 ×2 |
| Provider session | hook `session_id` = the preset `--session-id` | `01a13ed3-…` (UUIDv7) from the hooks, kept as the reference |
| Exit (Ctrl+C, graceful) | code 0; SessionEnd arrived before the exit; status unknown after | same |

Found: Codex 0.162.1 refuses `approval_policy="untrusted"` (the first run of the Codex test stopped at a configuration error, no request was made); the test uses a read-only sandbox with on-request approvals.

## The user's global hooks (phase 04, question 3)

What runs in an AIDesk Claude session besides the app's hooks (Claude's debug log of T09, `raw/cli/claude-debug.log`; the commands read from `~/.claude/settings.json` without other keys):

| Hook command (user's) | Events | Runs in AIDesk? | Effect there |
|---|---|---|---|
| `afplay /System/Library/Sounds/Glass.aiff` | Notification | yes | the sound plays (Notification did not fire in the short T09 turn: the permission was answered within a second) |
| `afplay /System/Library/Sounds/Hero.aiff` | Stop | yes (seen, status 0) | the sound plays at the end of every turn — together with AIDesk's notification sound |
| `~/.agentdesk/hooks/send.sh` | SessionStart, UserPromptSubmit, PreToolUse, PostToolUse, PreCompact, Stop, SubagentStop, SessionEnd | yes (seen, status 0) | forwards the event to the AgentDesk app over `127.0.0.1` when it runs (its `endpoint.json`); AgentDesk then sees AIDesk sessions too |
| `~/.config/iterm2/cc-status` (→ iTerm2's `utilities/cc-status`, a binary) | Notification, PermissionRequest, PreToolUse, PostToolUse, SessionStart, SessionEnd, Stop, StopFailure, SubagentStop, UserPromptSubmit | yes (seen, status 0) | calls `it2` (iTerm2's API over its socket, aimed by `ITERM_SESSION_ID`, which AIDesk sessions do not have); no escape sequence reached the AIDesk terminal (no OSC 1337 among the codes seen) |

Codex: `~/.codex/hooks.json` runs `~/.agentdesk/hooks/send.sh codex` on SessionStart, UserPromptSubmit, PreToolUse, PermissionRequest, PostToolUse, Stop — listed as trusted by `hooks/list` next to the app's, so it runs in AIDesk Codex sessions too. Codex's `notify` points to Codex's own Computer Use helper ("turn-ended"), not to a user script.

The filter (not applied; the user edits their own files): AIDesk sets `AIDESK_SESSION_ID` in every session it starts, and hook commands inherit it; PhpStorm and iTerm2 sessions do not have it.

1. `~/.agentdesk/hooks/send.sh` (covers both Claude and Codex) — after line 24, `PAYLOAD="$(cat || true)"` (stdin is read first, as the script intends):

   ```sh
   [ -n "${AIDESK_SESSION_ID:-}" ] && exit 0
   ```

2. `~/.claude/settings.json`, in the `"command"` of each user hook entry (the `afplay` ones and every `cc-status` one), since `cc-status` is iTerm2's binary and cannot be edited:

   ```text
   "afplay /System/Library/Sounds/Hero.aiff"           → "[ -n \"$AIDESK_SESSION_ID\" ] || afplay /System/Library/Sounds/Hero.aiff"
   "afplay /System/Library/Sounds/Glass.aiff"          → "[ -n \"$AIDESK_SESSION_ID\" ] || afplay /System/Library/Sounds/Glass.aiff"
   "/Users/macbook/.config/iterm2/cc-status"           → "[ -n \"$AIDESK_SESSION_ID\" ] || /Users/macbook/.config/iterm2/cc-status"
   ```

   (10 `cc-status` entries, 2 `afplay` entries.) Not a problem for the CLI: a hook that does not read its stdin is normal (the `afplay` hooks never did).

Limit: an app started with `open` from an AIDesk terminal inherits that terminal's environment (phase 00, 00.11); its own terminals would then carry `AIDESK_SESSION_ID` and the filter would silence them too. iTerm2 and PhpStorm started from the Dock or Finder are not affected.

## Pictures (T08)

The attention window in the light and the dark theme (`raw/snapshots/attention-*.png`): the dots follow `DESIGN-SYSTEM.md` "Session states"; the selected tab "working" has a blue dot, "Migration review" an orange dot with the unread ring, "Release notes" green, "Flaky test" red, "Ready" grey filled, "Dev server" a grey ring; the project badges 3 (warning colours, the most urgent reason) and 1; the Attention section lists the four items across both projects; the banner in the top bar names the oldest item not on screen. Fixed from the pictures: the Attention row's second line was cut in the middle ("AI Radar ·…ermission") — now the time sits on the first line and the second says "AI Radar · needs permission"; the popup's state column cut "waiting for permiss…" — it uses the short form ("needs permission").

## Performance (T12)

Command: `cd app && Scripts/perf-smoke.sh --phase 04` (Release, launched like Finder; the window on the built-in Retina screen at 120 Hz, visible and key during every sample). The row in `validation/perf-smoke.md` was printed from the run's JSON (`app/build/perf-smoke/20261015-121314.json`) after fixing the script's formatting of the new stage; the run itself is unchanged.

| Metric | Phase 14 (e76511e) | Phase 04 (13008d7) | Change |
|---|---|---|---|
| RSS app + runtime | 82.5 MB | 80.3 MB | −3% |
| RSS descendants | 32.3 MB | 32.2 MB | 0% |
| App CPU, 60 s, visible ticker streaming | 9.64% | 9.38% | −3% |
| Switch p95 (p50 / max) | 34.2 ms (21.7 / 62.9) | 29.8 ms (19.1 / 31.4) | −13% |
| Renderers | 1 | 1 | — |
| Theme switch max; CPU before / after | 49 ms; 9.14 / 9.62% | 68 ms; 9.52 / 9.56% | not a P-S column; one sample at load 11.9 |

No metric regressed by more than 20%. The app now runs the event socket and keeps an agent state machine per session; neither shows in the idle numbers.

**Busy agents (the user's question: several sessions' event streams and Codex's flickering title).** After the standard profile a waiting session is shown (a streaming terminal on screen costs ≈ 8% of a core by itself, RISKS Q27, and would hide the difference), and 5 more sessions run `Fixtures/agent-load.sh` in hidden tabs, as Codex sessions with hooks: each turns its title spinner ten times a second (50 title frames per second in all, the Codex rate of Q14 times five) and sends a hook event every half second through the real `aidesk-hook` and the socket (10 per second in all: prompts, tool uses, and a Stop before the next prompt every 5 s, so each session enters and leaves the attention queue every 5 s, with a notice each time). App CPU, 30 s each:

| Window | App CPU, % of a core |
|---|---|
| Before the load (30 runs, a waiting one shown) | 1.49 |
| During the load | 4.73 |
| After the load sessions stopped | 1.47 |

- The load costs about 3.2% of a core while it lasts and nothing after it: no constant load is left behind.
- Of 1500 title frames only 30 reached the tabs — the 30 topic changes (one per agent every 5 s); the spinner frames end in `TerminalTitle` without touching a view.
- 320 hook messages in the 35 s of the load were accepted, none refused; 30 notices (recorded, not shown).
- The rate is a stress, not a working day: a real turn lasts minutes and gives a few hook events per tool call; Codex's title spins only while it works. The remaining cost is mainly the window redrawing the tab row, the sidebar badge and the top-bar banner at each queue change (two per second here); candidates for phase 09: coalescing queue changes, drawing only the changed tab (RISKS Q28).

## Found and fixed during the checks

- Unit tests: `Bundle.main.url(forAuxiliaryExecutable:)` did not find `aidesk-hook` in the unit-test host; the hub now looks next to the app's executable (`Bundle.main.executableURL`), which works in the app and the test host.
- `ReadabilityMeasureTests` (phase 14) failed once in the full run: it captured the window after a fixed 500 ms while the new suites kept the main thread busy; it now waits until the picture is drawn (up to 10 s). It passed alone before and after.
- `HotkeyTests` expected ⇧⌘U to be unbound (reserved for 04) and `NavigationTests` expected Claude's star in a tab title; both now check the phase 04 behaviour.
- A test fixture wrote its actions into a directory named after the session's current title, which the terminal title had changed; the test now keeps the directory per session.

## Review of PR #6 (2026-10-15, after DONE)

Two code reviews of PR #6 (0753143): 15 candidates from Claude Code's `/code-review`, 4 from a second agent (2 of them the same as the first review). 17 distinct findings, each checked against the code before a change: 15 fixed with a regression test, 1 cleanup with no behaviour change, 1 not a defect (left as it is).

| # | Finding | Verdict | Change | Test |
|---|---|---|---|---|
| R1 | Any PostToolUse ends a wait for permission, also a parallel call's or another subagent's (both reviews) | Fixed | The status machine keeps the tool calls a wait is for (`AgentObservation.tool` = `tool_name`, with `agent_id` inside a subagent; `HookMessage.toolKey`); only one of them finishing ends the wait, any other state report ends it, a wait that names no tool ends as before. `agent_id` added to the kept hook fields. PermissionRequest has `tool_name` but no `tool_use_id` (Claude Code hooks reference); the same tool name in PermissionRequest and PostToolUse was seen in phase 04's debug log (`PermissionRequest:Bash`, `PostToolUse:Bash`) | `onlyTheToolAPermissionWasForEndsTheWait`, `aWaitForTwoPermissionsEndsWithTheSecond`, `aReportWithoutAToolEndsTheWait`, adapters' `permissionsAndFinishedToolsNameTheirCall`, app `aParallelToolDoesNotEndAWaitForPermission` |
| R2 | SessionStart `source: compact` (also after an automatic compaction mid-turn) shows a working agent as ready | Fixed | No observation for it | `aSessionStartAfterACompactionIsNotIdle` |
| R3 | The end of a run leaves a wait, its badge, banner and notice | Fixed | `agentRunEnded` passes the change to the queue; `.unknown` (run end, SessionEnd, OSC 7501 `clear`) removes an `inputRequired` item, a finished or failed turn stays | `theEndOfTheAgentEndsAWaitOnly`, app `theEndOfARunEndsItsWait` |
| R4 | Terminal signals dated when the main actor handles them, hooks by the hook's clock | Fixed | `TerminalAdapter.signals()` yields `TimedTerminalSignal` dated on SwiftTerm's parser queue; `AgentInput.terminal(_, at:)`; adapters set `occurredAt` | `readsTheProgramStatus` (time), app `aTerminalSignalIsOrderedByWhenItWasRead` |
| R5 | A stale throttled title can follow a newer one applied directly | Fixed | Applying a title drops the pending one and cancels its task; the task checks cancellation | app `aNewerTitleIsNeverFollowedByAnOlderOne` (with `SessionItem.titleClock`, so no test blocks the main thread) |
| R6 | The agent working again removes the user's own mark | Fixed | The queue remembers marks: working never removes a mark, an agent reason over a mark gives it back when it ends (`AttentionChange.lowered`); reading or deleting clears it | `theUsersMarkOutlivesTheAgentsReasons`, app `theUsersMarkStaysWhileTheAgentWorks` |
| R7 | An archived session keeps its item; ⇧⌘U or the banner brings it back | Fixed | `archive` reads the session | app `anArchivedSessionLeavesTheQueue` |
| R8 | Terminal signals after the run end change the status and add items (both reviews) | Fixed | The status machine refuses everything after `runEnded` (`.stale`) | `theEndOfTheRunMakesTheStatusUnknown`, app `theEndOfARunEndsItsWait` |
| R9 | The Codex session reference is taken from the first hook only (`/new`) | Fixed | A newer, not stale `session_id` replaces it | app `aNewCodexSessionInTheSameProcessUpdatesTheReference` |
| R10 | `AgentHub` and the notifiers are not observable, so the side panel's facts go stale | Not a defect | The two facts sit inside the side panel's `TimelineView(.periodic(by: 1))` with the runtime counters and are read again every second | — |
| R11 | Every leading symbol of a title is dropped (`✅ Tests passed`, `*scratch*`) | Fixed | Only spinner frames: braille, Claude Code's stars, dots and circle spinners | `dropsTheProgressMark` (4 new cases) |
| R12 | A failed Codex trust probe is run again for every launch (up to 8 s each) | Fixed | A failure stands for 5 minutes per binary (`retryAfter`) | `aFailedProbeStandsForAWhile` |
| R13 | The hook command copies the field list and the socket address | Fixed | One file, `AIDeskCore/Agents/HookWire.swift`, compiled into the hook target too (`AIDesk.xcodeproj`); the hook stays Foundation only | the bundled hook test now also checks `agent_id` |
| R14 | `applyAgent(_:of:run:)` always gets the item's run | Cleanup | Parameter removed; the item's run is used | builds |
| R15 | `lastAgentEvent` reassigned on every repeat, redrawing the side panel | Fixed | Replaced only by a change of the status | app `aParallelToolDoesNotEndAWaitForPermission` |
| R16 | A repeat of the same state does not move the stale line: working@10, working@30, waiting@20 ends in waiting (second review) | Fixed | The machine keeps the time of the newest accepted report besides the start of the state | `aRepeatedReportIsNewerEvidenceThanTheStateStart` |
| R17 | Notifications switched off during the 300 ms delay are still posted (second review) | Fixed | `postNotice` checks the setting again | app `noticesWaitingWhenNotificationsAreSwitchedOffAreNotPosted` |

Checks after the fixes (`cd app`):

| Command | Result |
|---|---|
| `Scripts/check.sh` | lint no findings; core: 147 tests in 27 suites passed (137 before); app: 131 tests in 23 suites, 120 passed and 11 opt-in skipped (123 before; 8 new); Debug and Release "BUILD SUCCEEDED" |
| `xcodebuild test … -only-testing:AIDeskTests/AttentionTests -only-testing:AIDeskTests/RuntimeTests` | 42 tests passed |
| Found on the way | The first version of the title test blocked the main thread for 0.7 s and made `RuntimeTests.hiddenBurstDoesNotBlockTheProgramOrTheMainThread` fail in parallel (gap 0.93 s); replaced by the injected title clock. `oneTurnGivesOneNotification` failed once in the full run (no notice within a fixed 500 ms while other suites loaded the main actor; it passed 3 of 3 alone and in the next full run); it now waits for the notice and then checks that it stays the only one |
| `Scripts/test.sh ui`, run with the user's Automation Mode approval (on 4e55626) | PASS: "Executed 22 tests, with 0 failures" (346 s): `LaunchSmokeTests` and `…Dark` (6), `TabsUITests` and `…Dark` (10), `IslandsUITests` (4), `AttentionUITests` and `AttentionUITestsDark` (2) |
| `Scripts/test.sh cli-attention` at the user's request (on 65204ed plus the two new checks of `RealCLIAttentionTests`: the approved call ends the wait before the turn ends, and the tool names of PermissionRequest are among those of PostToolUse); Claude Code 2.1.300, Codex CLI 0.162.1, fixture `/private/tmp/aidesk-fixtures/phase-00/proj-a` | PASS, 2 tests in 31 s, one paid turn each. Claude: waiting 2.6 s after Enter (hook, permission); after the approval `working` by OSC 7501 (it came before the PostToolUse hook); tools PermissionRequest `Bash`, PostToolUse `Bash`; finished by the Stop hook; 5 accepted, 0 refused; SessionEnd before the exit. Codex: waiting 5.7 s after Enter; after the approval `working` by **PostToolUse** (the new rule's only source for Codex); tools PermissionRequest `Bash`, PostToolUse `Bash`; finished by Stop; 5 accepted, 0 refused; the provider session from its hooks. `shasum -a 256` of `~/.claude/settings.json`, `~/.codex/config.toml`, `~/.codex/hooks.json`, `~/.zshrc`, `~/.zprofile` before / after: unchanged (`raw/review/`) |
| `Scripts/perf-smoke.sh --phase 04` | NOT_RUN: takes the screen for about 5.5 min; the changes add a `Date()` per OSC sequence and reduce redraws (`lastAgentEvent`) |
