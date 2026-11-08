# CLI integration and time history

## Principle

The user works with the installed Claude CLI / Codex CLI in a real terminal. The app does not replace them with an API client, does not recreate their authorization and does not draw its own chat instead of the terminal.

## Launch and environment

1. Find the user's shell and the available CLI binary. Record the detected versions without reading tokens.
2. Keep in mind that a macOS app launched from Finder does not inherit the PATH of an interactive terminal. Verified in phase 00 by a real launch from Finder: PATH `/usr/bin:/bin:/usr/sbin:/sbin`, no LANG, cwd `/`. `codex` (`/opt/homebrew/bin`) is found only after `.zprofile` (`zsh -l`), `claude` (`~/.local/bin`) only after `.zshrc` (`zsh -l -i`, about 1.5 s on the target Mac). Launch profile: get PATH once from `zsh -l -i -c` (cache it, a refresh button, diagnostics), absolute CLI paths, LANG from the system locale, allowed user env overrides. Launch the CLI via `zsh -l -c 'exec "$@"' zsh <absolute path> <argv…>` (no string concatenation; shell PID = CLI PID). `open` from a terminal passes the terminal environment to the app, so "as from Finder" checks are done via Finder or `env -i … open`.
3. Launch through a PTY with correct TERM / locale, size and interactive input. Do not use a plain Process pipe as a substitute for a terminal. ADR-003 decision: `TERM=xterm-256color`, `COLORTERM=truecolor`, `TERM_PROGRAM=AIDesk`; do not substitute another terminal's name. Claude's launch alone also gets `FORCE_HYPERLINK=1` (phase 11.8; since the PR 17 review not the whole session, as the variable beats other programs' TTY check and they would write OSC 8 into files and pipes; `claude` typed in a shell session goes without, a value inherited from outside the app is removed, and the commands Claude itself runs still inherit it, a known limit): Claude Code's hyperlink check (`supports-hyperlinks`) knows only the terminals it lists, so without it Claude printed its links as plain text; with it, OSC 8 links (ADR-003, the link policy). `TERM_PROGRAM` selects the CLI notification channel (Codex: OSC 9 only for known terminals, otherwise BEL; Claude: OSC 9 under iTerm.app) and does not affect line breaks — both CLIs enable the kitty keyboard protocol themselves. Remove from the child environment only the variables an outer agent or terminal sets for its own children, by exact name: Claude Code — `CLAUDECODE`, `CLAUDE_PID`, `CLAUDE_EFFORT`, `CLAUDE_CODE_ENTRYPOINT`, `CLAUDE_CODE_EXECPATH`, `CLAUDE_CODE_SESSION_ID`, `CLAUDE_CODE_CHILD_SESSION`, `CLAUDE_CODE_SESSION_ATTENDED`, `CLAUDE_CODE_MESSAGING_SOCKET`, `CLAUDE_CODE_MESSAGING_TOKEN`; Codex — `CODEX_SANDBOX`, `CODEX_SANDBOX_NETWORK_DISABLED`, `CODEX_THREAD_ID`, `CODEX_SESSION_ID`, `CODEX_CI`, `CODEX_MANAGED_BY_*`; terminal — `ITERM_*`, `TERM_PROGRAM_VERSION`, `TERM_SESSION_ID`, `TERM_FEATURES`, `LC_TERMINAL`, `LC_TERMINAL_VERSION`; and the app's own `AIDESK_*`. Never strip whole `CLAUDE_CODE_*` / `CODEX_*` prefixes: they hold user settings (`CODEX_HOME`, `CLAUDE_CODE_USE_BEDROCK`, `CLAUDE_CODE_OAUTH_TOKEN`). The list is the spike's `InheritedEnvironment`; extend it when a CLI version adds markers.
4. Check the behaviour of shell startup files. Do not re-read the login config on every tab switch; do not run unfamiliar profile commands on behalf of the agent for investigation.
5. Pass paths with spaces, Unicode and quotes safely. The binary / argv / cwd must be separate values. If a shell is required, its quoting is tested; do not use string concatenation of the user's task name.
6. The project environment includes the existing shell tools; automatic management of containers and dev servers is not part of the MVP.

## PTY / runtime

- The runtime owns the child process, the process group and the PTY descriptors.
- Resize → terminal dimensions + a correct notification to the child process.
- Ctrl-C as terminal user input is not the same as forcibly closing the whole session. "Stop session" is a separate operation with graceful shutdown and documented escalation.
- Reap finished processes, close descriptors; leave no zombies and orphan process groups.
- When the renderer is hidden, keep draining the PTY and maintaining the terminal state.
- Do not lose the user's input line when the sidebar / status updates.

## Runtime contracts (implemented in phase 02)

The code is `LoginShellLaunchProfileResolver`, `ChildEnvironment`, `LoginShellPathProbe` (`app/Packages/AIDeskCore/Sources/AIDeskCore/Runtime/`) and `PTYSessionRuntime` / `RunTerminal` (`app/AIDesk/Runtime/`). Evidence — `validation/02-terminal-runtime.md`.

- **PATH.** Probed once per app launch from the login shell of the user database (not `SHELL`): `<shell> -l -i -c 'printf …"$PATH"'`, stdin `/dev/null`, a 10 s timeout, the answer taken from a marker line, so startup-file output does not matter. The probe environment is the session environment without the run IDs. The menu item Terminal → Refresh Login Shell PATH probes again. A failed probe stops a CLI launch with `LaunchProblem.shellEnvironmentUnavailable`; a shell session starts with a fallback PATH (`~/.local/bin`, `/opt/homebrew/bin`, `/usr/local/bin` and the app's PATH), because the shell reads its own startup files.
- **CLI path.** `claude` / `codex` are searched in the probed PATH, then in `~/.local/bin`, `/opt/homebrew/bin`, `/usr/local/bin`; a symlink is kept as it is (an updated CLI behind `~/.local/bin/claude` is found next time). Missing → `executableNotFound` with the searched directories, a non-executable file → `notExecutable`. The working directory must exist, be a directory and be searchable (`workingDirectoryMissing` / `workingDirectoryNotAccessible`); the runtime checks it again right before the start, because SwiftTerm ignores a failed `chdir` in the child.
- **argv.** Shell: `<login shell> -l`. CLIs: `<login shell> -l -c 'cd -- "$1" && export PATH="$2" && shift 2 && exec "$@"' <shell name> <directory> <probed PATH> <absolute CLI path> <arguments…>` (fish and other non-POSIX login shells use `/bin/zsh` as the wrapper). After the login startup files the wrapper sets the probed PATH again (`/etc/zprofile` runs `path_helper`, which moves the system directories in front of the user's, and a non-interactive shell does not read `.zshrc`) and changes to the session directory again (a startup file may `cd`; a directory removed meanwhile ends the launch with the shell's error). Claude gets `--session-id <lowercase UUID>` generated by the app unless the arguments already choose a session (`--resume`, `-r`, `--continue`, `-c`, `--session-id`, `--fork-session`); the UUID is the run's `providerSessionRef` (verified: Claude's exit hint `claude --resume <id>` names the same UUID). Codex gets `--no-daemon`.
- **LANG.** Kept when the app has a locale variable (a launch from a terminal); otherwise from the app's current locale (`Locale.current`: the language of the app's UI, which is English only, and the system region), only a locale macOS has: `<language>_<region>.UTF-8`, then the usual region of the language (`ru_MD` → `ru_RU.UTF-8`, `en_MD` → `en_US.UTF-8`), then `en_US.UTF-8`. On the target Mac (system language Russian, region Moldova) a launch from Finder gives `en_US.UTF-8`: UTF-8, and tools print English messages. Shown in the diagnostics as "session LANG".
- **Environment.** The app's environment minus the excluded variables, then PATH, LANG, the terminal identity, the user's overrides, and `AIDESK_SESSION_ID` / `AIDESK_RUN_ID` last (overrides cannot change them). Excluded besides the outer agent / terminal markers above: other terminals, multiplexers and editor terminals (`KITTY_*`, `WEZTERM_*`, `GHOSTTY_*`, `ALACRITTY_*`, `ZELLIJ*`, `VSCODE_*`, `TMUX`, `TMUX_PANE`, `STY`, `TERMINAL_EMULATOR`, `INSIDE_EMACS`, and `GIT_ASKPASS`, which VS Code points at its own socket), the state of the shell the app came from (`PWD`, `OLDPWD`, `SHLVL`, `_`) and what Xcode and the debugger inject into a launched app (`DYLD_*`, `__XPC_DYLD_*`, `__XCODE_*`, `XCODE_*`, `XCTest*`, `NSUnbufferedIO`, `OS_ACTIVITY_DT_MODE`, `IDE_DISABLED_OS_ACTIVITY_DT_MODE`, `MallocNanoZone`, `CA_*` debug flags): otherwise a CLI started from a Debug app would load `libMainThreadChecker`.
- **Descriptors.** Right before every launch the runtime marks every app descriptor above stderr close-on-exec, and the new PTY primary right after it: SwiftTerm starts a run with `forkpty`, which does not close descriptors, and system frameworks keep files open without the flag (phase 02 found the window's saved state and the Metal shader cache in a child). A run gets only its PTY as 0, 1, 2. Short helper programs (`ProcessRunner`) use `posix_spawn` with `POSIX_SPAWN_CLOEXEC_DEFAULT`.
- **Input.** Keys go through SwiftTerm (kitty protocol when the program enables it) after the app's interceptors (`ControlKeyNormalizer`); paste and dropped files go as bracketed paste (`pasteText`). `SessionRuntime.write` sends bytes through the view's input path, so they keep their order with typed keys. Bounded: the output ring of SwiftTerm is 4 × 64 KiB and blocks the reader when full (the child waits, the app does not grow); scrollback is 5000 lines per run; signal streams keep the newest 512 (dropped ones are counted); lifecycle event streams the newest 1024.
- **Stop.** Ctrl-C typed by the user is input. "Stop" (graceful) first asks the program to exit by itself — Claude / Codex: up to three Ctrl+C presses 0.7 s apart in the encoding the CLI enabled (the first one clears a non-empty input), both exit with code 0 and end their MCP servers; a shell: SIGHUP, as a closing terminal window (zsh passes it to its jobs and exits, zsh 5.9 with code 1) — and continues as forced 4 s after the stop began (the key presses included). "Force Stop": snapshot of the descendant tree (by parent and by session) before any signal, SIGHUP + SIGTERM to the leader, SIGKILL after 3 s, then SIGTERM / SIGKILL (1 s) to every process and process group of the snapshot that is still alive, identity-checked by PID and start time. Verified with Codex: 7 descendants in 6 process groups ended, none left in the session. A leader that ends by itself (a crash, a kill from outside) can leave processes of its tree running, such as MCP servers in their own group: the runtime records them from the leader's session at the end, the session shows them and offers Stop instead of Close, and Stop ends them with the same identity checks; they are never ended without a user action. A Stop pressed while the launch profile is still being resolved cancels the launch. Quit with live runs, leftovers or launches being resolved asks ("Stop and Quit" / "Cancel") and stops them gracefully.
- **Exit.** A run is final when both SwiftTerm reported the end (after its last output was parsed) and the kernel's wait status arrived (kqueue `NOTE_EXITSTATUS`, which also names the signal): exited with a code, or interrupted by a named signal with "stop requested" when the user stopped it. If one report is missing after 1–3 s the run ends with what is known (`unknown` when nothing says how it ended); a kqueue watch that cannot be set up for a live process is logged and leaves only SwiftTerm's report, never a false end. A program that cannot be executed ends at once with code 127. The run state never says anything about the agent (phase 04).

## Compatibility is checked separately for each CLI

Evidence table in `validation/00-feasibility.md`: version, launch command, fixture cwd, interactive input, line break (Shift+Enter / Option+Enter), multiline paste, image paste, drag-and-drop of a path, Unicode, resize, Ctrl-C, selection / copy, input / permission request, task completion, terminal signals (OSC / BEL), hooks via `--settings` / `-c`, resume mechanism.

Do not automatically extend a check of one version to all future ones. Package version diagnostics and a minimal smoke test after a CLI update. Do not add flags that the installed version does not have.

## Capabilities of the installed CLIs

Found in `--help` on 2026-10-13: Claude Code 2.1.296, Codex CLI 0.162.1. Behaviour verified in phase 00 (`validation/00-feasibility.md`, 00.7–00.10; ADR-005) and re-checked in phase 04 (2026-10-15) with Claude Code 2.1.300 and Codex CLI 0.162.1 (`validation/04-attention.md`, T01, T09).

| CLI | Capability | Why the app needs it |
|---|---|---|
| Claude | `--session-id <uuid>` | The app sets the provider session ID itself before the launch: the providerSessionRef is known without reading private files |
| Claude | `-r` / `--resume <id>`, `-c` / `--continue`, `--fork-session` | Provider resume after Quit / a crash; fork creates a new ID |
| Claude | `--settings <file-or-json>` | Hooks only for this launch, without changing `~/.claude/settings.json`. Verified (Q21): hooks from `--settings` are added to the user's hooks; the user's hooks keep running |
| Claude | `-n` / `--name <name>` | Display name of the session on the CLI side |
| Claude | Hooks (2.1.300 binary): SessionStart, UserPromptSubmit, PreToolUse, PermissionRequest, PermissionDenied, PostToolUse, PostToolUseFailure, Notification (`permission_prompt`, `idle_prompt`, `elicitation_dialog`, `auth_success`, …), Stop, StopFailure, SubagentStop, SessionEnd, PreCompact, PostCompact and others | Start / waiting / completion events; the payload contains session_id and cwd. The app listens to SessionStart, UserPromptSubmit, PermissionRequest, PostToolUse(Failure), Notification, Stop, StopFailure, SessionEnd (ADR-005) |
| Claude | Terminal title | Without `-n` — the task topic (for example a Russian title, "Reply OK-B" in translation), with `-n` — the given name. Source of the auto-title |
| Claude | OSC 7501 (program status) | `state=working / blocked:kind=permission / done / idle / clear` — machine-readable status in the terminal stream |
| Claude | Directory trust dialog | On the first launch in a directory; the answer is written to `~/.claude.json` (not settings.json) |
| Codex | `codex resume [SESSION_ID]`, `--last` | Provider resume by UUID or session name |
| Codex | `-c key=value`, `-p profile` | Configuration override for one launch without writing to `~/.codex/config.toml` |
| Codex | Hooks with a trust model (do not use `--dangerously-bypass-hook-trust`) | Verified: hooks via `-c hooks.<Event>=…`, trust for one launch via `-c 'hooks.state={"<key>"={trusted_hash="…"}}'`; the key (`/<session-flags>/config.toml:<event>:0:0`) and the hash are returned by Codex itself (`codex app-server` → `hooks/list`). Events of 0.162.1: SessionStart, UserPromptSubmit, PreToolUse, PermissionRequest, PostToolUse, Stop, SessionEnd, Interrupt, SubagentStop, PreCompact (unknown names are ignored without an error). `~/.codex` does not change; the user's own hooks stay trusted |
| Codex | `codex app-server` (stdio JSON-RPC) | `initialize` + `hooks/list` answer without a model request in ≈0.4 s; it ends at the end of its input before answering, so the input stays open until the answer arrives |
| Codex | `approval_policy` / `-a` | 0.162.1 accepts `on-request` and `never`; `untrusted` was removed ("no longer supported", phase 04). A read-only sandbox with `on-request` asks before writing |
| Codex | `-c 'projects={"<cwd>"={trust_level="trusted"}}'` | Directory trust without the dialog and without writing to config.toml |
| Codex | `-c tui.notification_method="osc9"` | OSC 9 at the end of a turn instead of BEL (the text is the agent's reply, do not store it) |
| Codex | `--no-daemon` | The agent and MCP are descendants of the PTY process regardless of the user's daemon |
| Codex | `-C <dir>` | Explicit working directory |

## Binding events to a session

Implemented in phase 04 (ADR-005, accepted).

1. The runtime passes `AIDESK_SESSION_ID` and `AIDESK_RUN_ID` into the environment of every Run; a run with hooks also gets `AIDESK_HOOK` (the bundled `aidesk-hook`) and `AIDESK_EVENTS_SOCKET` (`<data root>/sockets/events-<pid>.sock`, 0700 directory, 0600 socket). The user's environment overrides cannot change these.
2. The hook command reads the event JSON from stdin and these variables, keeps only the short fields that name the event (never prompt, reply or tool input), sends one line to the socket and exits 0 within 2 s. It writes nothing to stdout / stderr. A delivery error does not affect the CLI.
3. The app accepts an event only if the SessionID / RunID pair names a live run of this launch with the same provider; otherwise it is refused and counted for diagnostics (side panel, "agent events"). Duplicates (the same message ID), events older than the current status and events of another run do not change the status.
4. Hooks are attached to a launch via `claude --settings '<json>'` / `codex -c` only while the user has them on (Settings → Agent events). Global configuration files do not change; the check is a checksum before and after the phase 04 tests.

### Capability matrix (phase 04)

Where each agent state comes from, by provider and version. "Unknown" is shown without an alarm colour.

| State | Claude Code 2.1.300, hooks on | Claude Code, hooks off | Codex CLI 0.162.1, hooks on | Codex, hooks off | Shell |
|---|---|---|---|---|---|
| idle | hook SessionStart (not after a compaction); OSC 7501 `idle` (also after Esc) | OSC 7501 `idle` | hook SessionStart (with the first prompt), Interrupt | unknown | unknown |
| working | hook UserPromptSubmit, PostToolUse(Failure) (during a wait for permission only the tool asked for); OSC 7501 `working` | OSC 7501 `working` | hook UserPromptSubmit, PostToolUse (the same rule) | unknown | unknown |
| waiting for permission / answer | hook PermissionRequest; Notification `elicitation_dialog`; OSC 7501 `blocked:kind=permission` | OSC 7501 `blocked` | hook PermissionRequest | unknown (OSC 9 asks for attention) | unknown |
| task finished | hook Stop; OSC 7501 `done` | OSC 7501 `done` | hook Stop | unknown (OSC 9 asks for attention) | unknown |
| turn failed | hook StopFailure | unknown | — (no hook) | unknown | unknown |
| attention request | — | — | OSC 9 (`tui.notification_method="osc9"`) | OSC 9 | OSC 9 / 99 / 777 (confirmed), BEL (inferred, not queued) |
| run ended | runtime; hook SessionEnd, OSC 7501 `clear` | runtime | runtime; hook SessionEnd | runtime | runtime |

## Terminal signals

Control sequences that the CLI writes to the terminal are an event source independent of hooks. The engine must hand them to the app (an ADR-003 criterion).

| Signal | Meaning | Reliability and use |
|---|---|---|
| OSC 0 / OSC 2 | Window / tab title | Session title suggestion. Phase 04: never a status; the animated progress mark in front (Claude's star, Codex's spinner, ~10 changes per second) is dropped, and a tab changes at most twice a second |
| OSC 9, OSC 99, OSC 777;notify | Desktop notification from a program | `confirmed` that the program requested attention; the type (waiting / completion) only together with a hook event |
| BEL | Bell | Attention request, `inferred`. Codex rings at the end of a turn by default; SwiftTerm merges BELs within 100 ms |
| OSC 7501 | Program status (Claude Code) | `state=working / blocked / done` — `terminalSignal`; refine the waiting type with a hook event |
| OSC 7 | Current shell directory | `cwdReported` for shell sessions |
| OSC 133 | Shell prompt / command markup | Command boundaries in shell sessions |

Any program in the terminal can output these sequences (for example `cat` of a file with escape codes), so the source is labelled `terminalSignal`, not `providerHook`. Since phase 04 each signal is dated when SwiftTerm's parser read it (`TimedTerminalSignal`), so a status from the terminal is ordered against the hook messages by when it happened; after the run ended none changes the status. This is more reliable than searching the output for keywords, but it is not equal to a confirmed provider event.

## Statuses and task boundaries

Preference: official hooks / structured events compatible with the interactive CLI and the current launch mode. Check whether they are available for the installed version and how to tell apart concurrently running sessions / runs.

Do not switch to a headless / JSON-only interface just for the events if the required real terminal disappears. The existence of an app-server or SDK does not mean compatibility with the regular TUI.

For each adapter document: event, transport, source identity, provider session ref, lifecycle, timestamp semantics, version, failure behavior. The event transport is local; do not open an unauthenticated HTTP listener. A foreign workspace event must not change the status of the current session.

If there is no precise integration:

- Launch / exit are confirmed runtime events.
- The time of the last input / output is a confirmed observation.
- The task title and note are user data.
- "Working on a task", "waiting for permission", "task finished" are unknown, or explicitly approximate states after a separate decision.
- Silence does not prove waiting for a reply. Keywords from the output are unreliable: they can occur in code and documentation.

The global attention queue contains only confirmed events or explicit user marks. Statuses may be less detailed for one provider; the UI must show this honestly.

**Background work (phase 11.8, F3; Claude Code 2.1.312).** Claude's Stop hook input has `background_tasks`, the commands and agents of the session still running after the turn (and `session_crons`). The bundled hook command passes on only its count (`background_tasks: "2"`); a Stop with a count above zero is `.working` with the detail `background`, not a finished task: no attention, no notice, the words "working in the background". The terminal's own end of turn (OSC 7501 idle / done) does not override that state. When a background command ends, Claude wakes for a turn of its own, and that turn's Stop with no background work finishes the task as usual. Checked with the real CLI: `RealCLIBetaTests` (`Scripts/test.sh cli-beta`): `sleep 20` in the background, the Stop hooks with 1 and 0 background tasks, "working in the background" 4.7 s after Enter, finished 27.6 s after, one notice for the whole task (`validation/11-beta-acceptance.md`). **Watches are not work (the second beta day, F18; Claude Code 2.1.314).** Each `background_tasks` entry has a `type` label (`shell`, `subagent`, `monitor`, `workflow`, `MCP task`, …; the CLI's own schema of the Stop hook input). A `monitor` (`monitor_mcp`, `monitor_ws`: an MCP or web-socket subscription such as an artifact's comments) wakes the session only when something arrives from outside and may never end, so the hook command counts every entry but those: a turn that leaves only watches is a finished task (`HookWire.count(of:in:)`, tested with the bundled hook command).

## Timestamps

Record separately:

- The full date of session creation and of the process launch.
- The task title / user note and the time it was recorded.
- The last input and output.
- Reliable task-start / task-end, if the provider provides them.
- Exit / crash / interruption, the known result and the duration.
- Opening saved history, provider resume and reattach are different events.

Writing a fake line "9 October…" into the terminal ANSI stream can break the TUI, the alternate screen, the cursor and copied output. So the marker is stored as an app event and displayed outside the grid managed by the CLI.

### The timestamp contract (phase 08)

- **Stored:** every date is an absolute moment, UTC text with milliseconds in SQLite; the time zone is never stored with it. Displayed in the system zone (`Calendar.autoupdatingCurrent`; a change of zone redraws, the stored values stay), always with the zone: "20 October 2026 at 14:03:12 GMT+3", and the UTC time in tooltips. Days are grouped in the display zone; the hour DST repeats in autumn is told apart by its offset.
- **Whose clock:** `occurredAt` is the source's own clock when it has one (the hook command's `sentAt`, the time the terminal engine read a signal, the runtime's event), `receivedAt` the app's; a row shows the received time when the two differ by more than 2 s.
- **Order:** the log's sequence, not the dates. A row dated more than 2 s before the one above says the clock changed. The agent status machine orders reports by `occurredAt`, and starts that order again when a report arrives at an earlier wall time than the previous one (the Mac's clock was set back), so it does not take every later report for stale.
- **Lengths:** a task's and a run's length are measured on the monotonic clock (`CLOCK_MONOTONIC`, counting through sleep) within the launch that saw both ends, and saved with the end event (`taskMs`, `runMs`). A length from two stored dates is labelled an estimate; a negative one or one of a run lost when the app ended is unknown. A task starts only with a confirmed provider hook (`UserPromptSubmit` of Claude Code and Codex); OSC 7501 alone never starts one, so without hooks there is no task time.
- **Input and output:** "last input" is Return pressed in the run's terminal (only that it was pressed), "last output" the recorder's last write; they are never merged into "activity", and neither is a task boundary.


## History recording

The output may contain passwords, tokens, source code. Record only the necessary data; do not save raw stdin by default, especially in password entry mode. Archive the output stream with sequence and time; the full AI context is not guaranteed. A terminal recording is not a provider session checkpoint.

Limit history with a quota and rotation once the policy is accepted. Inability to write because of disk / permissions must be visible; do not interrupt the CLI without an explicit reason and do not imitate a successful save.

As implemented in phase 05 (ADR-004): every run's PTY output is recorded on its way to the terminal (`PTYTerminalView` → `TranscriptRecorder`, SwiftTerm's IO thread, before the parse), in segment files of format v1 with the time of each batch and the terminal sizes. What is recorded is what the terminal shows: the output and the echo of typed text; the input written to the PTY never is, so a password typed without echo is not recorded. A failed write stops the recording, never the run, and is shown in the pane, the side panel and the sidebar; a run above the per-run limit (256 MB) stops being recorded with a gap record. Recordings stay on this Mac, readable by the user only, and go only when the user deletes the session or the total limit (2 GB, a setting) removes the oldest finished runs' recordings. The final retention is decided in phase 11.

## Resume

Check the official capabilities of each installed CLI. Save the provider reference and cwd, show the selected history. Claude: `claude --resume <providerSessionRef>` in the original cwd; Codex: `codex resume <id>`. Resume creates a new Run and does not promise to keep external processes / an unfinished shell command. Do not restore a process by an old PID alone.

As implemented in phase 05 (checked with Claude Code 2.1.300 and Codex CLI 0.162.1, `RealCLIResumeTests`): `LaunchRequest.resume` is a typed reference, never text the user wrote. Claude: `claude --resume <id> <hooks…>` (no `--session-id`; the session keeps its ID, its SessionStart hook says `source=resume`). Codex: `codex resume --no-daemon <hooks and flags…> <id>` — the subcommand first, its options after it (its hooks are trusted for the launch as before). Both show the earlier conversation and work in the session's folder. The reference resume uses follows the newest the agent reports in its hooks (user decision 2026-10-15): Claude's `/clear` sends `SessionEnd` (`reason=clear`, the old ID) and `SessionStart` (`source=clear`, a new ID), and the new one is kept; a `SessionEnd` never sets the reference; each change is logged as `providerSessionChanged` with the previous reference. Without hooks Claude's reference stays the launch's `--session-id`. The restore never resumes by itself.

Phase 08 (the limits of resume, as the app says them): the resume is offered only for an agent session with a saved reference whose run is not live and whose folder exists. Without a reference (a Codex run without hooks: Codex names its conversation only in its hooks), or with the folder gone (never recreated), the banner says why and offers no Resume. A resume whose launch fails (the CLI not found, the folder gone) says the launch problem. A resume the CLI refuses — the conversation was removed or belongs to another folder — is recognised from runtime facts only: the resumed run ended with a non-zero exit code within 30 s and its agent sent no hook event; the banner says "Resume failed", the timeline marks the run's end, and the CLI's own message stays in the run's output (never parsed). A resume continues the agent's conversation in a new run; processes or a shell command of the earlier run are not continued, and nothing is reattached (ADR-002). Checked with the real CLIs in `cli-resume` (phase 08, Claude Code 2.1.304, Codex CLI 0.163.0): a random conversation ID makes Claude print "No conversation found with session ID: …", send `SessionEnd` twice and exit with code 1 after about a second; Codex prints "ERROR: No saved session found with ID …" and exits with code 1 without a hook; both are said as a failed resume. So a failed resume counts every hook but `SessionEnd`. After `/clear` Claude's terminal status can be read before the new session's `SessionStart` hook arrives: the reference follows the newest hook by its own time even when that hook is stale for the status.

## Usage limits (phase 16, F12)

Verified with Claude Code 2.1.314 and Codex 0.166.0 (`Scripts/test.sh cli-usage`). Only from sessions AIDesk started: no network, no credentials read, nothing written to `~/.claude` or `~/.codex`. A report passes the same check as a hook event (a live run of this launch with the same provider) and is kept for this launch only (`UsageBoard`).

- **Claude Code:** `--settings` adds `"statusLine":{"type":"command","command":"\"$AIDESK_HOOK\" claude StatusLine"}`. `aidesk-hook` takes `rate_limits.five_hour` and `.seven_day` (`used_percentage`, `resets_at`) from the status line's input and drops the rest of it, sends them to the socket only when present, and then runs the user's own status line through `/bin/sh -c` with the same input, its stdout and stderr untouched, its exit code passed on, in its own process group, ended after 10 s or when Claude Code replaces it.
- **The user's status line** is `statusLine` of `$CLAUDE_CONFIG_DIR/settings.json` or `~/.claude/settings.json`, read at launch (only that key) and passed in `AIDESK_USER_STATUS_LINE`; its other numeric settings, such as `padding`, are kept in `--settings`. **A status line in a project's files is not run** in an AIDesk session: it is a command of that repository, and AIDesk cannot know whether the user trusted the folder (Claude Code would ask); `--settings` also outranks it. So such a session shows the global one or none.
- **Codex** has no status-line command and its hook input has no limits. On `UserPromptSubmit`, `PostToolUse` and `Stop` the hook reads the last 512 KB of the session file the hook names (`transcript_path`, `.jsonl` only) and parses only the last `token_count` line with `rate_limits` of `limit_id` `codex` (`used_percent`, `window_minutes`, `resets_at`; the windows are told apart by 300 and 10080 minutes). No message text is parsed or kept. The report's time is that line's `timestamp`.
- **Hooks off** for a provider means no report, and the island says so.
- A working Claude Code renders its status line often: the same numbers within 30 s change nothing in the app. An older report never replaces a newer one.

## Codex — Full Access (phase 21, F31)

The user's decision (2026-11-05): a separate item "Codex — Full Access" in "+ Session" (the shared folder and each worktree), for that tab only; Codex otherwise starts as before; no project setting; nothing for Claude Code.

- **Flags**, from the installed Codex 0.166.0's `codex --help` and `codex resume --help`: `--sandbox danger-full-access --ask-for-approval never`, the same as `/permissions` → Full Access. They come after the app's hooks and before the user's arguments, so a resume is `codex resume --no-daemon <hooks…> --sandbox danger-full-access --ask-for-approval never <id>`. Never `--dangerously-bypass-approvals-and-sandbox` or `--dangerously-bypass-hook-trust`; nothing is written to `~/.codex`.
- **Kept** with the tab: the setting row `fullAccessSessions` (session IDs); a resume after a restart keeps Full Access. Cmd+T from such a tab starts a plain Codex.
- **Shown** as an amber `exclamationmark.shield` after the tab's logo, the tooltip "Full Access: no sandbox, no approvals", the pane header's chip "Full Access · no sandbox, no approvals" and VoiceOver's "Codex, Full Access".

## What must not be considered implemented in advance

Statuses from the HTML mockup, example dates, automatic task naming (until the terminal title is checked in 00), exact durations, survival of live processes after Quit, compatibility of all CLI versions. All of this goes through an actual check and is recorded in a report.
