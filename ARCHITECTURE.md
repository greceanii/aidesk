# Architecture plan

Status: baseline. Versions, the deployment target, the terminal engine, the SQLite wrapper and the lifecycle strategy are recorded in ADRs (ADR-002, ADR-003, ADR-004, ADR-006); the project structure exists since phase 01.

## Stack

- Swift: domain logic, processes, files, Git, storage.
- SwiftUI: shell, project lists, tabs, popups, settings.
- AppKit: integration of the terminal NSView, split / focus and NSTextView for a small editor.
- SwiftTerm 1.99.0 — terminal engine (ADR-003, verified in phase 00 with Claude / Codex); libghostty — fallback in case of a regression. A session owns the SwiftTerm view with the PTY process; a window only attaches / detaches it.
- SQLite: metadata and events, through GRDB.swift 7.11.1 (ADR-004: `DatabaseMigrator`, `DatabasePool` in WAL mode) in the `AIDeskStore` target since phase 05.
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
| SessionStore | SQLite, migrations, event log, recovery (phase 05: `SQLiteSessionStore`, `SessionPersistence`, one ordered writer `StoreWriter`) | Does not store the full environment / tokens |
| TranscriptStore | Output segments, quotas, replay (phase 05: `TranscriptRecorder`, `TranscriptReader`, `TranscriptArchive`, `HistoryTerminal`; no checkpoints — the engine cannot save its state) | Does not call the terminal recording the full AI context |
| FileWorkspace | Lazy tree, buffers, watcher, atomic save (phase 06: `LocalFileWorkspace`, `TextFileCoding`, `FileSearchIndex`, `FileChangeBatch` in AIDeskCore; `FileTree`, `FileSearch`, `TextDocument`, `DocumentStore`, `FileWatcher` in the app) | Does not index all projects like an IDE |
| SyntaxHighlighting | Token spans of a text for the editor and the diff (phase 06, ADR-011: `AIDeskSyntax`, tree-sitter) | Does not run on the main thread; does not analyse code beyond colours |
| GitService | Status, worktree, diff, safe create / attach (phase 07: `GitTool`, `CommandLineGit`, `GitLocation`, `GitStatus`, `GitDiffParser`, `WorktreeChecks` in AIDeskCore; `WorkspaceGit`, `DiffDocument`, the Changes tab, the diff tab and the worktree sheet in the app) | Does not stage, commit, push, check out, reset, stash, fetch, clean, prune or remove anything; never `--force`; never takes optional locks (user decision 2026-10-20) |
| Diagnostics | Measurements, versions, local diagnostic report | Does not send telemetry automatically |

## Lifetime

A `SessionID` exists before the launch and after the process ends. One launch is a separate `RunID`. The PTY belongs to the runtime, not to a SwiftUI View. A view can be hidden or detached; PTY reading and bounded parsing continue while the process is alive.

Every Run gets `AIDESK_SESSION_ID`, `AIDESK_RUN_ID` and, while hooks are on, the hook command (`AIDESK_HOOK`) and the path of the local event socket (`AIDESK_EVENTS_SOCKET`) in its environment; the hook command passes the IDs along with the event, so events of concurrent sessions do not get mixed (ADR-005, accepted in phase 04). For Claude the app generates a UUID in advance and launches `claude --session-id <uuid>`: the providerSessionRef is known before the first event and is used for `claude --resume`. Hooks are attached only to this launch via `claude --settings` (Codex — via `-c`); the global CLI configuration does not change.

For an invisible live session you cannot simply stop reading the PTY: a full pipe / PTY may block the agent. You cannot thoughtlessly drop ANSI sequences: after returning, the screen would be wrong. A persistent terminal state and a bounded scrollback are needed, or verified checkpoints and replay. The number of renderers / GPU surfaces is limited to the visible panes; the cost of headless state is checked under load.

Recovery levels:

1. Window and metadata — restore from SQLite.
2. History — open the recording; this is a read-only view of past work.
3. Agent resume — a new process via a supported provider mechanism.
4. Reattach to a live process — only if a separate runtime / multiplexer kept the PTY.

These levels must not be substituted for one another.

As implemented in phase 05: level 1 is the restore at launch (nothing starts; a run that was live is shown as interrupted); level 2 is `HistoryPane` (the recording replayed read-only under a "History" banner, also a "Run ended" banner over an ended run of this launch); level 3 is `startNewRun(resuming:)` — a new run with `claude --resume <id>` / `codex resume … <id>`, labelled "Resumed" while it runs, logged as `providerResumed`; "New Run" starts the program again as a new run of the same session. Level 4 does not exist in the base mode (ADR-002).

Phase 08 shows the levels apart in the session's timeline (side panel, Timeline tab): `historyOpened` (level 2, "History opened · read-only"), `providerResumed` (level 3, "Resume requested · new run") and `runtimeReattached` (level 4, a row kind of its own, never logged). The timeline (`SessionTimelineModel`) exists only for the session the tab shows: it reads the log in pages of 5000 events and keeps the newest 50 000 after the write batch is flushed, then follows `AppModel.log` and rebuilds at most every 0.5 s; nothing is kept for other sessions. A row of an ended run opens level 2 for that run at a moment (`HistoryFocus`, `TranscriptReader.offset(at:)`); a live run's terminal is never replayed into. The task time is a `TaskTracker` per run on the monotonic clock, drawn by a `TimelineView` that ticks once a second only in a shown pane header and status bar.

## Processes and Quit

Base MVP (ADR-002, accepted 2026-10-13, confirmed for phase 10): the app takes `AIDesk.lock` of its data directory before it opens the store — a second copy writes nothing and quits (RISKS Q34); the app owns the runtime; on Quit with live tasks it explains the consequences and offers to cancel or to terminate explicitly. Closing the main window is not Quit: the app can keep running without a window. Do not end tasks automatically when switching projects. After a UI crash the processes are lost, but the agent context is restored by provider resume from the saved providerSessionRef — this makes the base mode acceptable for an early beta. Stopping a Run terminates not only the leader but the whole tree of descendants with their process groups: Codex leaves MCP servers in a separate group (phase 00).

If the processes must survive a UI crash / full Quit, choose ADR-002 before implementing a long-lived runtime: a helper with ownership and local IPC, or a verified multiplexer. Do not leave "orphaned" processes as a persistence mechanism. A runtime PID by itself does not prove process ownership after PID reuse.

## Data flow and concurrency

- UI updates on the MainActor; PTY I/O, archive writing and Git off the UI thread.
- Domain events are serialized; the SQLite writer coordinates short transactions.
- Tab updates triggered by incoming output are aggregated; do not redraw the whole sidebar for every byte.
- Save data in buffers; no fsync for every character. Describe and check the policy for losing the last tail on a crash explicitly.
- Bounded queues have a backpressure / disk strategy. Unbounded RAM growth is not allowed; unmarked loss of output is not allowed.
- The file watcher is active for the current environment and open files, with event coalescing. Git refresh on changes with debounce, not a full poll of all projects every second. As implemented in phase 07: only the shown workspace has a Git state that follows the watcher (`WorkspaceGit`); its `HEAD` file is read on a change (no process), and its status runs only while the Changes tab or one of its diffs is shown — 0.4 s after the first change, then at most once per 2 s (or ten times the last status's duration), one at a time; a workspace that is not shown, or whose changes nobody looks at, runs no Git (perf-git: 40 000 files, an agent writing for 30 s — 14 statuses; five closed projects changing for 30 s — 0 commands). Every Git command is a separate argument vector with the absolute path of `git`, an environment built by the app (no inherited `GIT_*`), `--no-optional-locks` / `GIT_OPTIONAL_LOCKS=0` and literal pathspecs, run off the main thread (`ProcessRunner`). As implemented in phase 06: one FSEvents stream (`FileWatcher`) for the shown workspace's folder (once its tree was shown) and the folders of open documents; the system's 0.3 s latency plus 0.25 s of the app's own gathering make one report of a burst (25 000 files changed by another process gave 10 reports and 4 listings in the measurement); a report lists again only the folders the tree has listed, checks only the open documents and drops the search's index (`FileChangeBatch`). Directory listings, file reads, saves, the search index and the highlighting run off the main thread; the main actor applies their results.

## Data files

Everything lives in `~/Library/Application Support/dev.aidesk.AIDesk/` (`AppPaths`, the bundle identifier, since phase 03): `metadata.sqlite` with its WAL (phase 05, 0600), `transcripts/<SessionID>/<RunID>/000001.aidt[.lzfse]` — the terminal recordings (phase 05, directories 0700, files 0600, ADR-004; since phase 11 kept within 2 GB and 90 days, both settings, and the folder excluded from Time Machine by its own attribute), `projects.imported-<UTC time>.json` — the phase 03 list after its import (kept, never deleted; `projects.json` until then, ADR-009), `sockets/events-<pid>.sock` — the agent event socket of a running app (phase 04, 0700 / 0600, removed on Quit, stale ones at the next start), `AIDesk.lock` — the lock of one AIDesk per data directory (phase 10, `flock`, released by the kernel when the process ends, never deleted; ADR-002), `drafts/` — the editor's unwritten text (phase 10, ADR-013). The diagnostics export (Help → Export Diagnostics…) writes only where the user chooses. The beta's activity log (phase 11, `ActivityLog`) is the one file outside it: `~/Library/Logs/dev.aidesk.AIDesk/activity-YYYY-MM-DD.jsonl` (0600, the folder 0700, kept 30 days), numbers, states and versions only, written by the user's own launches (not the tests, the measurements or `--data-root`). The cache is separate and truly recoverable. Do not put user history into a cache that may be purged. The database path and the recordings' directory are injected for tests (`--data-root`, temporary directories; the unit-test host keeps everything in memory).

Store timestamps in UTC, display them in the selected / system timezone. Incoming events contain the provider time when available and the local receive time; measure elapsed duration with monotonic clocks during the launch.

## Distribution

First a local build on the personal Mac. App Store / sandbox are not chosen: arbitrary shells and access to projects need a separate assessment. Signing, notarization, helper, updater — phase 12 after the channel is chosen. You cannot enable the sandbox late and consider access to arbitrary projects automatically solved.

## Structure of `app/`

`app/` is a subdirectory of the single repository `/Users/macbook/Sites/aidesk` (ADR-007), without its own `.git`. Created in phase 01; build and test commands — `app/docs/BUILD.md`.

| Path | Contents |
|---|---|
| `AIDesk.xcodeproj` | Xcode project, shared scheme `AIDesk`; SwiftTerm pinned exactly (ADR-003); the lock file in `project.xcworkspace/xcshareddata/swiftpm/Package.resolved` |
| `AIDesk/` | The app target (AppShell): SwiftUI scenes, `AppModel` (state that lives as long as the process: the runtime, the projects, the sessions; navigation in `AppModel+Navigation.swift` — the active session per project, tabs, split), `ProjectList` (the sidebar's projects saved through `ProjectStore`), `ShellState` (panels, popup, focused pane, dialogs), `AppCommands` (menus and the agreed hotkeys), `Design/` (phases 14 and 15: `DesignTokens` — the only Swift place with the colours, sizes and fonts, a copy of `design/system/tokens.json` checked against it by `DesignTokensTests`, names and rules in `DESIGN-SYSTEM.md`; `Appearance` — System / Light / Dark through `NSApp.appearance`; the island, button, row, banner, status dot, badge and activity ring components; the popup panel), `Git/WorktreeTree.swift` (phase 15: the worktrees of the shown project's repository for the projects island, read with `git worktree list` and when `.git/worktrees` changes), `Git/ChangeTree.swift` (Changes grouped by directory), `Terminal/TerminalFontSetting.swift` (the terminal font size, applied live without a soft reset), `Shell/` (window chrome and top bar, the islands layout, sidebar, tab row, session popup, terminal panes and split, side panel, status bar, dialogs), the AppKit terminal host (`TerminalSurface` owns the engine view, `TerminalContainerView` only attaches / detaches it), `Runtime/` — `PTYSessionRuntime` (`SessionRuntime`) and `RunTerminal` (`TerminalAdapter`) over SwiftTerm's terminal view and the run's own `LocalProcess` (`PTYTerminalView`, phase 05: the output reaches the recorder before the parser), `HistoryTerminal` (a recording replayed read-only, phase 05), `App/` since phase 05 also `StoreWriter` (the one ordered write queue), `SessionPersistence` (batched saving, recorders, the retention: the total and the age limit) and `AppModel+Persistence` (restore, history, resume), `Terminal/ControlKeyNormalizer.swift` (Ctrl+letter on a non-Latin layout, the file drop handler), `Terminal/TerminalPalette.swift` (the theme's terminal colours installed in every terminal, phase 14), `Files/` (phase 06: the tree, the search, the documents, the watcher, the editor island and its `NSTextView` with line numbers, `AppModel+Files.swift`), `Diagnostics/PerfSmoke.swift` (the P-S run of the Release app), `Diagnostics/PerfFiles.swift` (the file measurements of phase 06) |
| `AIDeskHook/` | The hook command `aidesk-hook` (phase 04): a command-line target with no dependencies, copied into `AIDesk.app/Contents/MacOS/`; it passes a CLI hook event to the app's socket (ADR-005) |
| `Packages/AIDeskCore/` | `AIDeskCore` — WorkspaceCore: typed IDs, entities, the three independent states, events, `QuitPolicy`, `LaunchDiagnostics`, injected clocks / IDs / paths, the navigation rules of phase 03 (`Navigation/`: sidebar sections, tab order, session search and filters, display times), `ProjectStore` with `JSONProjectStore` / `InMemoryProjectStore` (ADR-009), and the interfaces `SessionRuntime`, `LaunchProfileResolver`, `ProcessTreeController`, `TerminalAdapter`, `AgentAdapter`, `AttentionCenter`, `SessionStore`, `FileWorkspace`, `GitService`. Since phase 02 also the Darwin parts of the runtime that need no UI: `LoginShellLaunchProfileResolver`, `ChildEnvironment`, `DarwinProcessTreeController`, `ProcessExitWatcher`, `ProcessInspector`, `DescriptorHygiene`, `ProcessRunner`, `ResourceUsage`, `DroppedFiles`. Foundation and Darwin only. Since phase 05 `Transcript/` (the recording format, recorder, reader and archive) and `InMemorySessionStore`; since phase 06 `Files/` (the local file workspace: listing, reading, atomic saving with a version check, text formats, the file search's index, generated folders, symlink cycles, the watcher's change batches). `AIDeskSyntax` (phase 06, ADR-011) — the syntax highlighter on tree-sitter: languages, tokens, the grammars and their queries, the `SyntaxHighlighter` actor; the only target that imports tree-sitter. `AIDeskStore` (phase 05) — `SQLiteSessionStore` on GRDB, the migrations, the row mapping, `ProjectListImport` and `StoreSeed`; the only target that imports GRDB. `AIDeskTestSupport` — fixture process runners and test doubles for the package tests |
| `AIDeskTests/`, `AIDeskUITests/` | App unit tests (Swift Testing), UI smoke tests (XCTest) |
| `Fixtures/`, `Scripts/`, `docs/BUILD.md`, `.swift-format` | Test programs (PTY fixtures since phase 02); build / lint / test / pin / `perf-smoke.sh` scripts; build instructions; formatter configuration |

Each phase implements its own interfaces: runtime, launch profile, process tree and terminal — 02; agents and attention — 04 (done: `Agents/` in AIDeskCore — `HookMessage`, `AgentStatusMachine`, `ClaudeAdapter`, `CodexAdapter` with `CodexHookTrust`, `ShellAdapter`, `TerminalTitle`, `EventSocketServer`; `Attention/AttentionQueue`; in the app `Agents/` — `AgentHub`, `AttentionModel`, `AttentionSettings`, `AttentionNotifier`, and `AppModel+Attention`); store — 05 (done: `AIDeskStore`, `Transcript/`, the app's persistence), files — 06 (done: `Files/` in AIDeskCore and the app, `AIDeskSyntax`), Git — 07 (done: `Git/` in AIDeskCore — `GitTool`, `CommandLineGit`, the status / worktree list / diff parsers, `WorktreeChecks`; in the app `Git/` — `WorkspaceGit`, `DiffDocument` and `DiffTextView` (each side of a hunk highlighted with `SyntaxHighlighter.spans(of:language:)`), `ChangesPanel`, `DiffPane`, `WorktreeSheet`, and `AppModel+Git`). Do not split into many Swift packages without a reason; a store target next to `AIDeskCore` is allowed when GRDB arrives (ADR-004).
