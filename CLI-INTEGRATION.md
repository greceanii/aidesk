# CLI integration and time history

## Principle

The user works with the installed Claude CLI / Codex CLI in a real terminal. The app does not replace them with an API client, does not recreate their authorization and does not draw its own chat instead of the terminal.

## Launch and environment

1. Find the user's shell and the available CLI binary. Record the detected versions without reading tokens.
2. Keep in mind that a macOS app launched from Finder does not inherit the PATH of an interactive terminal. Verified in phase 00 by a real launch from Finder: PATH `/usr/bin:/bin:/usr/sbin:/sbin`, no LANG, cwd `/`. `codex` (`/opt/homebrew/bin`) is found only after `.zprofile` (`zsh -l`), `claude` (`~/.local/bin`) only after `.zshrc` (`zsh -l -i`, about 1.5 s on the target Mac). Launch profile: get PATH once from `zsh -l -i -c` (cache it, a refresh button, diagnostics), absolute CLI paths, LANG from the system locale, allowed user env overrides. Launch the CLI via `zsh -l -c 'exec "$@"' zsh <absolute path> <argv…>` (no string concatenation; shell PID = CLI PID). `open` from a terminal passes the terminal environment to the app, so "as from Finder" checks are done via Finder or `env -i … open`.
3. Launch through a PTY with correct TERM / locale, size and interactive input. Do not use a plain Process pipe as a substitute for a terminal. ADR-003 decision: `TERM=xterm-256color`, `COLORTERM=truecolor`, `TERM_PROGRAM=AIDesk`; do not substitute another terminal's name. `TERM_PROGRAM` selects the CLI notification channel (Codex: OSC 9 only for known terminals, otherwise BEL; Claude: OSC 9 under iTerm.app) and does not affect line breaks — both CLIs enable the kitty keyboard protocol themselves. Remove from the child environment only the variables an outer agent or terminal sets for its own children, by exact name: Claude Code — `CLAUDECODE`, `CLAUDE_PID`, `CLAUDE_EFFORT`, `CLAUDE_CODE_ENTRYPOINT`, `CLAUDE_CODE_EXECPATH`, `CLAUDE_CODE_SESSION_ID`, `CLAUDE_CODE_CHILD_SESSION`, `CLAUDE_CODE_SESSION_ATTENDED`, `CLAUDE_CODE_MESSAGING_SOCKET`, `CLAUDE_CODE_MESSAGING_TOKEN`; Codex — `CODEX_SANDBOX`, `CODEX_SANDBOX_NETWORK_DISABLED`, `CODEX_THREAD_ID`, `CODEX_SESSION_ID`, `CODEX_CI`, `CODEX_MANAGED_BY_*`; terminal — `ITERM_*`, `TERM_PROGRAM_VERSION`, `TERM_SESSION_ID`, `TERM_FEATURES`, `LC_TERMINAL`, `LC_TERMINAL_VERSION`; and the app's own `AIDESK_*`. Never strip whole `CLAUDE_CODE_*` / `CODEX_*` prefixes: they hold user settings (`CODEX_HOME`, `CLAUDE_CODE_USE_BEDROCK`, `CLAUDE_CODE_OAUTH_TOKEN`). The list is the spike's `InheritedEnvironment`; extend it when a CLI version adds markers.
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

## Compatibility is checked separately for each CLI

Evidence table in `validation/00-feasibility.md`: version, launch command, fixture cwd, interactive input, line break (Shift+Enter / Option+Enter), multiline paste, image paste, drag-and-drop of a path, Unicode, resize, Ctrl-C, selection / copy, input / permission request, task completion, terminal signals (OSC / BEL), hooks via `--settings` / `-c`, resume mechanism.

Do not automatically extend a check of one version to all future ones. Package version diagnostics and a minimal smoke test after a CLI update. Do not add flags that the installed version does not have.

## Capabilities of the installed CLIs

Found in `--help` on 2026-10-13: Claude Code 2.1.296, Codex CLI 0.162.1. Behaviour verified in phase 00 (`validation/00-feasibility.md`, 00.7–00.10; ADR-005); phase 04 re-checks it for the current versions.

| CLI | Capability | Why the app needs it |
|---|---|---|
| Claude | `--session-id <uuid>` | The app sets the provider session ID itself before the launch: the providerSessionRef is known without reading private files |
| Claude | `-r` / `--resume <id>`, `-c` / `--continue`, `--fork-session` | Provider resume after Quit / a crash; fork creates a new ID |
| Claude | `--settings <file-or-json>` | Hooks only for this launch, without changing `~/.claude/settings.json`. Verified (Q21): hooks from `--settings` are added to the user's hooks; the user's hooks keep running |
| Claude | `-n` / `--name <name>` | Display name of the session on the CLI side |
| Claude | Hooks: SessionStart, UserPromptSubmit, Notification (with a subtype), Stop, SessionEnd and others per the documentation | Start / waiting / completion events; the payload contains session_id and cwd |
| Claude | Terminal title | Without `-n` — the task topic (for example a Russian title, "Reply OK-B" in translation), with `-n` — the given name. Source of the auto-title |
| Claude | OSC 7501 (program status) | `state=working / blocked:kind=permission / done / idle / clear` — machine-readable status in the terminal stream |
| Claude | Directory trust dialog | On the first launch in a directory; the answer is written to `~/.claude.json` (not settings.json) |
| Codex | `codex resume [SESSION_ID]`, `--last` | Provider resume by UUID or session name |
| Codex | `-c key=value`, `-p profile` | Configuration override for one launch without writing to `~/.codex/config.toml` |
| Codex | Hooks with a trust model (do not use `--dangerously-bypass-hook-trust`) | Verified: hooks via `-c hooks.<Event>=…`, trust for one launch via `-c 'hooks.state={"<key>"={trusted_hash="…"}}'`; the key and the hash are returned by Codex itself (`codex app-server` → `hooks/list`). `~/.codex` does not change |
| Codex | `-c 'projects={"<cwd>"={trust_level="trusted"}}'` | Directory trust without the dialog and without writing to config.toml |
| Codex | `-c tui.notification_method="osc9"` | OSC 9 at the end of a turn instead of BEL (the text is the agent's reply, do not store it) |
| Codex | `--no-daemon` | The agent and MCP are descendants of the PTY process regardless of the user's daemon |
| Codex | `-C <dir>` | Explicit working directory |

## Binding events to a session

1. The runtime passes `AIDESK_SESSION_ID`, `AIDESK_RUN_ID` and the event socket path into the environment of every Run.
2. The hook command (part of the app) reads the event JSON from stdin and these variables, sends one message to a local unix socket with user-only permissions and exits immediately. A delivery error does not affect the CLI.
3. The app accepts an event only if the SessionID / RunID pair exists and the Run is alive; otherwise the event is recorded as rejected for diagnostics.
4. Hooks are attached to a launch via `claude --settings` / `codex -c`. Global configuration files do not change; the check is a checksum before and after in the phase 04 tests.

## Terminal signals

Control sequences that the CLI writes to the terminal are an event source independent of hooks. The engine must hand them to the app (an ADR-003 criterion).

| Signal | Meaning | Reliability and use |
|---|---|---|
| OSC 0 / OSC 2 | Window / tab title | Session title suggestion; a spinner change in the title is at most `inferred` for "working" |
| OSC 9, OSC 99, OSC 777;notify | Desktop notification from a program | `confirmed` that the program requested attention; the type (waiting / completion) only together with a hook event |
| BEL | Bell | Attention request, `inferred`. Codex rings at the end of a turn by default; SwiftTerm merges BELs within 100 ms |
| OSC 7501 | Program status (Claude Code) | `state=working / blocked / done` — `terminalSignal`; refine the waiting type with a hook event |
| OSC 7 | Current shell directory | `cwdReported` for shell sessions |
| OSC 133 | Shell prompt / command markup | Command boundaries in shell sessions |

Any program in the terminal can output these sequences (for example `cat` of a file with escape codes), so the source is labelled `terminalSignal`, not `providerHook`. This is more reliable than searching the output for keywords, but it is not equal to a confirmed provider event.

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

## Timestamps

Record separately:

- The full date of session creation and of the process launch.
- The task title / user note and the time it was recorded.
- The last input and output.
- Reliable task-start / task-end, if the provider provides them.
- Exit / crash / interruption, the known result and the duration.
- Opening saved history, provider resume and reattach are different events.

Writing a fake line "9 October…" into the terminal ANSI stream can break the TUI, the alternate screen, the cursor and copied output. So the marker is stored as an app event and displayed outside the grid managed by the CLI.

## History recording

The output may contain passwords, tokens, source code. Record only the necessary data; do not save raw stdin by default, especially in password entry mode. Archive the output stream with sequence and time; the full AI context is not guaranteed. A terminal recording is not a provider session checkpoint.

Limit history with a quota and rotation once the policy is accepted. Inability to write because of disk / permissions must be visible; do not interrupt the CLI without an explicit reason and do not imitate a successful save.

## Resume

Check the official capabilities of each installed CLI. Save the provider reference and cwd, show the selected history. Claude: `claude --resume <providerSessionRef>` in the original cwd; Codex: `codex resume <id>`. Resume creates a new Run and does not promise to keep external processes / an unfinished shell command. Do not restore a process by an old PID alone.

## What must not be considered implemented in advance

Statuses from the HTML mockup, example dates, automatic task naming (until the terminal title is checked in 00), exact durations, survival of live processes after Quit, compatibility of all CLI versions. All of this goes through an actual check and is recorded in a report.
