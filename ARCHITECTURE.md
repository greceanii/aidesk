# Architecture plan

Status: proposed baseline. Final versions, the minimum deployment target, the terminal engine choice and the lifecycle strategy are recorded in ADRs after phase 00.

## Stack

- Swift: domain logic, processes, files, Git, storage.
- SwiftUI: shell, project lists, tabs, popups, settings.
- AppKit: integration of the terminal NSView, split / focus and NSTextView for a small editor.
- SwiftTerm 1.99.0 — terminal engine (ADR-003, verified in phase 00 with Claude / Codex); libghostty — fallback in case of a regression. A session owns the SwiftTerm view with the PTY process; a window only attaches / detaches it.
- SQLite: metadata and events. Choose the concrete Swift wrapper in phase 01 by migration support and compatibility.
- Git as a subprocess with arguments; do not assemble commands from arbitrary user strings.
- Local archives of the terminal recording, separate from SQLite.

## Modules

| Module | Responsibility | Does not |
|---|---|---|
| AppShell | Navigation, windows, tabs, focus | Does not own the CLI lifetime |
| WorkspaceCore | Project, Session, Workspace, events, policies | Does not depend on SwiftUI / AppKit |
| SessionRuntime | PTY, process groups, resize, stdin/stdout, exit, bounded queues | Does not infer agent readiness from silence |
| TerminalAdapter | Feeds the PTY stream into the terminal engine, visual representation; passes terminal signals (OSC 0/2/7/9/99/133/777, BEL) to AgentAdapters | Does not start a new CLI every time a view appears; does not write to the PTY on behalf of the app |
| AgentAdapters | Verified lifecycle events from per-session hooks and terminal signals, provider session references, local event transport | Does not read private formats as a stable contract; does not change the global CLI configuration |
| AttentionCenter | Attention queue from confirmed events, badges, macOS notifications, Dock counter, "read" | Does not derive status from silence or keywords |
| SessionStore | SQLite, migrations, event log, recovery | Does not store the full environment / tokens |
| TranscriptStore | Output segments, checkpoints, quotas and export | Does not call the terminal recording the full AI context |
| FileWorkspace | Lazy tree, buffers, watcher, atomic save | Does not index all projects like an IDE |
| GitService | Status, worktree, diff, safe create / attach | Does not force-remove / reset user work |
| Diagnostics | Measurements, versions, local diagnostic report | Does not send telemetry automatically |

## Lifetime

A `SessionID` exists before the launch and after the process ends. One launch is a separate `RunID`. The PTY belongs to the runtime, not to a SwiftUI View. A view can be hidden or detached; PTY reading and bounded parsing continue while the process is alive.

Every Run gets `AIDESK_SESSION_ID`, `AIDESK_RUN_ID` and the path of the local event socket in its environment; the hook command passes them along with the event, so events of concurrent sessions do not get mixed. For Claude the app generates a UUID in advance and launches `claude --session-id <uuid>`: the providerSessionRef is known before the first event and is used for `claude --resume`. Hooks are attached only to this launch via `claude --settings` (Codex — via `-c`); the global CLI configuration does not change.

For an invisible live session you cannot simply stop reading the PTY: a full pipe / PTY may block the agent. You cannot thoughtlessly drop ANSI sequences: after returning, the screen would be wrong. A persistent terminal state and a bounded scrollback are needed, or verified checkpoints and replay. The number of renderers / GPU surfaces is limited to the visible panes; the cost of headless state is checked under load.

Recovery levels:

1. Window and metadata — restore from SQLite.
2. History — open the recording; this is a read-only view of past work.
3. Agent resume — a new process via a supported provider mechanism.
4. Reattach to a live process — only if a separate runtime / multiplexer kept the PTY.

These levels must not be substituted for one another.

## Processes and Quit

Base MVP (ADR-002, accepted 2026-10-13): the app owns the runtime; on Quit with live tasks it explains the consequences and offers to cancel or to terminate explicitly. Closing the main window is not Quit: the app can keep running without a window. Do not end tasks automatically when switching projects. After a UI crash the processes are lost, but the agent context is restored by provider resume from the saved providerSessionRef — this makes the base mode acceptable for an early beta. Stopping a Run terminates not only the leader but the whole tree of descendants with their process groups: Codex leaves MCP servers in a separate group (phase 00).

If the processes must survive a UI crash / full Quit, choose ADR-002 before implementing a long-lived runtime: a helper with ownership and local IPC, or a verified multiplexer. Do not leave "orphaned" processes as a persistence mechanism. A runtime PID by itself does not prove process ownership after PID reuse.

## Data flow and concurrency

- UI updates on the MainActor; PTY I/O, archive writing and Git off the UI thread.
- Domain events are serialized; the SQLite writer coordinates short transactions.
- Tab updates triggered by incoming output are aggregated; do not redraw the whole sidebar for every byte.
- Save data in buffers; no fsync for every character. Describe and check the policy for losing the last tail on a crash explicitly.
- Bounded queues have a backpressure / disk strategy. Unbounded RAM growth is not allowed; unmarked loss of output is not allowed.
- The file watcher is active for the current environment and open files, with event coalescing. Git refresh on changes with debounce, not a full poll of all projects every second.

## Data files

Proposed categories in Application Support: `metadata.sqlite`, `transcripts/<SessionID>/<RunID>/`, `checkpoints/`, `diagnostics/`. The cache is separate and truly recoverable. Do not put user history into a cache that may be purged. The database path is injected for tests.

Store timestamps in UTC, display them in the selected / system timezone. Incoming events contain the provider time when available and the local receive time; measure elapsed duration with monotonic clocks during the launch.

## Distribution

First a local build on the personal Mac. App Store / sandbox are not chosen: arbitrary shells and access to projects need a separate assessment. Signing, notarization, helper, updater — phase 12 after the channel is chosen. You cannot enable the sandbox late and consider access to arbitrary projects automatically solved.

## Proposed structure of `app/`

`app/` is a subdirectory of the single repository `/Users/macbook/Sites/aidesk` (ADR-007), without its own `.git`.

`AIDesk/` — the app and UI; `Packages/AIDeskCore/` — domain / store / runtime abstractions; a hook command for passing CLI events to the app socket; `AIDeskTests/`, `AIDeskUITests/`; `Fixtures/`; `Scripts/` (including `perf-smoke.sh`); `docs/BUILD.md`; `.swift-format`. Do not split into many Swift packages without a reason. The real structure and scheme are documented in phase 01.
