# ADR-002 — Process ownership and behaviour on Quit / UI crash

Date: 2026-10-13
Status: accepted
Phase: 00

## Context and requirement

Should the Claude / Codex agents keep working after a full Quit of the app or a UI crash (risk Q03)? The runtime interface of phases 01–02 and the scope of phase 10 depend on the answer.

User answer on 2026-10-13: **not needed** — the proposed default is accepted.

## Options

1. **The app owns the processes** (default). The PTY and the child processes belong to the app process. Closing the window is not Quit. Quit with live sessions warns and ends them only after confirmation. After a UI crash the processes are lost; the agent context is restored by provider resume.
2. **A separate runtime / helper** with its own IPC: the processes survive Quit and a UI crash. +1–2 weeks in phase 10, repeated lifecycle and performance checks, installing a helper.
3. **A multiplexer (tmux)**: not installed on the target Mac, requires installation and separate consent.
4. **Background mechanisms of the CLIs themselves**: Claude 2.1.296 has `--bg` / `claude attach` / `claude agents`, Codex 0.162.1 a shared app-server daemon (`codex agents`). They move the ownership of the agent from the app to a CLI daemon and do not give a PTY session in our terminal; they were not used in phase 00.

## Decision

Option 1. Commitments:

- The runtime owns the PTY, the process group and the **descendant tree** of every Run. On stop, the descendant tree and their process groups are snapshotted before signalling the leader; after the leader exits, the remaining groups get SIGTERM, then SIGKILL on timeout. Reason: after SIGTERM / SIGHUP Codex leaves the user's MCP server orphaned in a separate process group (`validation/00-feasibility.md`, 00.9); Claude ends its descendants itself.
- A soft stop of the agent is the regular CLI exit (Claude / Codex: Ctrl+C twice ends the process with code 0 and ends the MCP descendants itself); a hard stop is the escalation described above. The user's Ctrl-C is terminal input, not a session stop.
- All app descriptors are opened with `FD_CLOEXEC` (in the spike the sockets leaked into child processes).
- Provider resume: Claude is launched with a pre-generated `--session-id <uuid>`, resume is `claude --resume <uuid>` in the original cwd; Codex — `codex resume <id>`, the id is taken from the `session_id` of the SessionStart hook. Both commands are verified: a new Run, the context is kept.
- Background modes of the CLIs (`claude --bg`, the Codex daemon) are not used for process ownership. Codex is launched with our `-c`; in 00 the agent and MCP were descendants of the PTY process both in the default mode and with `--no-daemon`. Phase 02 launches Codex with `--no-daemon`, so that ownership does not depend on the user's daemon.

Unknown: behaviour on sleep / wake and on kill UI with live PTYs (the children get SIGHUP — verified only for Quit). Checked in phase 10.

### Phase 10 record (2026-10-22, the user)

- The base mode is confirmed for phase 10: the app owns the processes; after a crash — history and the provider's resume. No separate runtime / helper and no reattach: step 10.4 is not done and A30 does not apply. Live reattach is promised nowhere, in the UI or the documents.
- **One AIDesk per data directory (RISKS Q34).** At launch, before the store is opened, the app takes an exclusive `flock` on `<data root>/AIDesk.lock` (created 0600; never deleted). The kernel releases the lock when the process ends, a crash or `kill -9` included, so a stale lock never blocks the next launch and a PID is never trusted for it. A second copy that cannot take the lock writes nothing — no migration, no import, no event socket, no interrupted marks, no preference — shows "AIDesk is already running", brings the copy that holds the lock to the front (by the PID written in the lock file, checked against the running applications) and quits. A copy that cannot take the lock at all (the lock file cannot be opened or locked: a read-only file or folder) opens nothing of the data either — no store, recordings, drafts, preferences file or event socket — and runs on memory only, saying so in the window. Each test, UI test and measurement keeps its own data directory, so their locks never meet.
- **Kill UI with live PTYs (the unknown above, checked 2026-10-27).** The app's end closes every terminal; the kernel's SIGHUP ends the CLI (Claude Code 2.1.311: its 5 processes all gone in 5 s). Codex 0.164.0 leaves 2 of its 11 processes — its MCP servers, in a group of their own — as orphans until ended by hand, as when any terminal closes on it. The next launch shows the runs interrupted and offers resume; it does not end those orphans, because a PID left by the dead app proves no ownership and ending a process is the user's action. Accepted by the user as a limit of the base mode (RISKS Q22).

## Evidence

`validation/00-feasibility.md`: 00.9 (resume of both CLIs, Codex orphans, exit via Ctrl+C×2), R10 (fixture tree: the leader's process group ends by SIGHUP; a process in its own group survives terminate, as Codex MCP servers do), the check of the app exit with a live Codex (the MCP server remained, ended manually by pgid).

Phase 02 (2026-10-14) implemented it: `PTYSessionRuntime.stop(_:mode:)` with the graceful stop (Ctrl+C presses for the CLIs, SIGHUP for a shell) and the forced stop over `DarwinProcessTreeController` (snapshot by parent and by session before any signal, identity-checked SIGTERM / SIGKILL of the remaining processes and groups); every app descriptor is made close-on-exec before a launch, including descriptors system frameworks opened; Quit with live runs asks ("Stop and Quit" / "Cancel"). Codex is launched with `--no-daemon`, Claude with a preset `--session-id` whose resume hint matched. Evidence — `validation/02-terminal-runtime.md`. No helper: the runtime does not promise anything after Quit.

## Affected contracts

`ARCHITECTURE.md` ("Processes and Quit", "Data files": `AIDesk.lock`), `CLI-INTEGRATION.md` (PTY / runtime, Resume), phase 02 (02.9, 02.10), phase 10 (base branch only; A30 does not apply; the single-instance lock).

## Revision conditions

The user asks for live agents after Quit; the loss of context with provider resume turns out to be unacceptable; the CLIs change their resume model.
