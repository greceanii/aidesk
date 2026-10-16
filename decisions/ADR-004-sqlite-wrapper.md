# ADR-004 — SQLite wrapper and migrations

Date: 2026-10-14; extended 2026-10-15 (phase 05)
Status: accepted (the wrapper and the migration approach, phase 01; the store, the archive format and the proposed quotas, phase 05). The final retention is decided with the user in phase 11
Phase: 01, 05

## Context and requirement

`SessionStore` (phase 05) keeps projects, workspaces, sessions, runs and the event log in `metadata.sqlite` under Application Support (`ARCHITECTURE.md`, "Data files"). `DATA-MODEL.md` ("SQLite and migrations") requires: versioned transactional migrations; an upgrade of the previous version and a rollback of a failed migration; one coordinated write queue; WAL only after checking the wrapper and the checkpoint policy; a backup as a consistent snapshot with the WAL; Unicode and long paths; reading 1000 sessions without loading the transcripts. The code is Swift 6 with strict concurrency and no warnings (`AGENTS.md`, rule 15); the deployment target is macOS 15.0 (ADR-006). Phase 06 / 08 may need full-text search over titles.

## Options

1. **GRDB.swift 7.11.1** (MIT, commit `b83108d10f42680d78f23fe4d4d80fc88dab3212`, 2026-06-18; tools version 6.1, macOS 10.15+). Uses the system SQLite. `DatabaseMigrator` — named migrations, each in its own transaction, the applied ones recorded in the database. `DatabasePool` — WAL, one serialized writer and concurrent readers; async `read` / `write`. `backup(to:)`, FTS5, `Codable` records. Checked in the phase 01 experiment (below).
2. **The system SQLite C API through our own thin wrapper.** No dependency, but statement caching, value binding, the migration table, transactions around migrations, the writer queue, WAL checkpoints and backup would all be our code to write and test. More code than the store itself in the early phases.
3. **SQLite.swift.** A type-safe query builder; according to its documentation, schema versioning is a `user_version` number without named migrations, and there is no reader pool. Not checked in an experiment.
4. **SQLiteData / StructuredQueries (Point-Free).** Built on top of GRDB with macros and SwiftUI observation; a larger and newer API surface than phase 05 needs. Not checked in an experiment.

## Decision

GRDB.swift, pinned `exact: "7.11.1"`, added to `AIDeskCore` (or a store target next to it) in **phase 05**, together with the first real migration. Phase 01 adds no dependency and no migrations to the app: the choice is verified in the throwaway experiment `experiments/phase-01-sqlite/`.

How to use it (to apply in phase 05):

- One `DatabasePool` per app, created by the store from `AppPaths.metadataDatabase`; tests pass a temporary path. WAL mode (the pool's default) — verified to be active; the checkpoint policy (automatic checkpoints vs. an explicit `PRAGMA wal_checkpoint` on idle / quit) is decided and measured in phase 05.
- Every schema change is a named `DatabaseMigrator` migration, never edited after release; a failed migration rolls back as a whole (verified).
- Foreign keys on (`Configuration.foreignKeysEnabled`); the event log has a unique `(sessionId, sequence)`.
- A backup is `DatabasePool.backup(to:)` (the SQLite online backup API), not a file copy of `metadata.sqlite` during a write.
- Records are `Codable` value types; the domain types of `AIDeskCore` do not conform to GRDB protocols directly — the store maps them, so the domain does not depend on the database library.
- The archive format of terminal recordings (`TranscriptSegment`) and the retention / quota policy stay open until phase 05: they do not live in SQLite (only their index does).

Unknown: the cost of 1000 sessions and of the event log at the phase 09 scale; behaviour on a full disk (phase 10). FTS5 is available in the system SQLite 3.43.2, but whether search uses it is decided in phase 06 / 08.

## Evidence

`experiments/phase-01-sqlite/` (`swift test`, 7 tests, PASS on 2026-10-14; Swift 6 language mode, warnings as errors in the experiment's targets, no warnings; `swift format lint --strict` clean): a new database is in WAL mode with all migrations applied; a version 1 database with data is upgraded to version 2 in place; a failed migration leaves neither the half-applied column nor its identifier; 100 concurrent writes from a task group are serialized; `backup(to:)` produces a readable copy; FTS5 works in the system SQLite 3.43.2; Unicode text and a directory with a space, Cyrillic letters and a 150-character name round-trip. Details — `validation/01-foundation.md`, section 01.8.

## Affected contracts

`ARCHITECTURE.md` (Stack: SQLite), `DATA-MODEL.md` (SQLite and migrations — unchanged, the decision satisfies it), `decisions/INDEX.md`, phase 05 (05.x: add the dependency, the first migration, the checkpoint policy, the archive format and retention).

## Revision conditions

GRDB stops supporting the toolchain or Swift 6 strict concurrency; a release with a security or data-loss fix (update the exact pin and repeat the experiment); phase 05 / 09 measurements show the pool or the migrator cannot meet the budgets; a requirement for encryption at rest (SQLCipher changes the build).

## Phase 05: how it was applied (2026-10-15)

### Store

- **Target.** `AIDeskStore`, next to `AIDeskCore` in `Packages/AIDeskCore` (GRDB exact 7.11.1, `b83108d`, in both lock files; `Scripts/verify-dependencies.sh` checks the pin and a clean resolve). Only this target imports GRDB (`Scripts/lint.sh`); the domain types do not conform to GRDB protocols: `StoreRecords.swift` maps rows to them and refuses a row that does not map back (`RunLifecycle(restoring:)` and the enum values are checked).
- **Schema** (`StoreMigrations`): `v1-projects` (the phase 03 list), `v2-sessions-runs-events` (`workspace`, `session`, `run`, `sessionEvent` with a unique `(sessionId, sequence)`), `v3-recordings-view` (the run's recording columns, `transcriptSegment`, `projectView`, `setting`). Indexes: project order, sessions by project and creation, by last activity, by workspace; runs by session and start; events by session and sequence. Foreign keys with cascades (project → workspaces, sessions → runs, events → segments). Dates are UTC text with milliseconds (GRDB's `Date`), IDs the UUID text, a provider reference `<provider>:<value>`. Never stored: the environment, input, terminal output (the recordings are files), the agent status of a run (after a restart nobody reports it).
- **Version guard.** A database with a migration this version does not know (written by a newer AIDesk) is not migrated and not written: the launch keeps everything in memory and says so. A file that is not a database is reported and left as it is.
- **One writer.** `DatabasePool` (WAL) serializes the writes; the app adds one ordered queue in front of it (`StoreWriter`) shared by the project list and the sessions, so a row is never written before the row it refers to. Changes are batched for 300 ms (`SessionPersistence`): a title changing twice a second, a busy agent and a dragged panel do not each cost a transaction. Each write is one short transaction; a batch of events is one transaction (a duplicate sequence rolls it back).
- **Checkpoints.** SQLite's automatic checkpoint (every 1000 pages) while the app runs, and a `TRUNCATE` checkpoint at Quit after the last write, so the WAL stays small between launches. No `fsync` per change.
- **Backup.** `SQLiteSessionStore.backup(to:)`, the SQLite online backup of the pool (WAL included); never a file copy during a write. The app does not make backups by itself in phase 05.
- **Privacy.** The data directory and every recording directory are created 0700, the database, its WAL and shared memory file and every recording file 0600 (the database file is created 0600 before SQLite opens it; SQLite gives the WAL and SHM its mode).
- **Crash window.** At most the batch delay (300 ms) of metadata and the recording's flush interval (1 s) of output are lost when the app crashes; Quit writes everything first.
- **Import.** `ProjectListImport` (step 05.12, ADR-009): `projects.json` read without changing it, its projects written in one transaction with their IDs together with a marker, then the file renamed to `projects.imported-<UTC time>.json` next to it; an unreadable file is reported and left in place without a marker; the marker keeps a later `projects.json` (of an older build) from being imported.

### Terminal recordings: format v1

- **Where.** `transcripts/<SessionID>/<RunID>/000001.aidt`, …: one directory per run, segment files of 4 MiB of output each. A closed segment is compressed with LZFSE (`000001.aidt.lzfse`, Foundation; terminal output shrinks 15–50 times: 16.4 MB of a burst became 330 KB); the raw file is removed only after the compressed copy was written and read back.
- **Format** (`TranscriptFormat`, little-endian): a 16-byte header (`AIDT`, the format version, the run's output offset of the segment's first byte), then records with a 13-byte head (kind, length, time in UTC milliseconds): output (the bytes exactly as the PTY delivered them, escape sequences included), terminal size (each segment starts with the current one), gap (bytes not recorded and why). A record cut by a crash ends the readable part; a newer version is refused, never guessed at.
- **What is recorded.** What the terminal received from the PTY: the programs' output and the echo of typed text that the program or the terminal driver prints, as on screen. The input the app writes to the PTY is never recorded, so text typed without echo (a password) is not in the recording; nor is the environment. A recording can still contain secrets a program printed: it stays local, user-only, and deleting a session deletes its recordings.
- **How.** SwiftTerm 1.99.0 hands the PTY output straight to its parser and has no way to see the bytes (`LocalProcess.setHostLogging` writes one file per read). So the app wires its own `LocalProcess` to SwiftTerm's `TerminalView` (`PTYTerminalView`, replacing `LocalProcessTerminalView`): its delegate gives each batch to the `TranscriptRecorder` and then to the view's thread-safe `feed`, on SwiftTerm's IO thread, before the next read. The parse stays synchronous, so the PTY keeps its backpressure (a slow disk slows the program, memory does not grow). The recorder buffers at most 64 KiB and writes it at once, or 1 s later; a failed write stops the recording, never the run, and the loss is counted and shown.
- **Index.** A row per segment in `transcriptSegment` (offsets, output and stored bytes, closed, compressed) and the run's recording state (`complete`, `interrupted`, `stoppedAtLimit`, `failed`, `removedByLimit`) with the recorded and lost bytes. After a crash the files of a run that was recording are the truth: reconciliation cuts a record cut short, closes and compresses the segments and rebuilds the index (`TranscriptArchive.reconcile`).
- **Replay and checkpoints.** The history view replays the recording into a terminal of its own without a process (`HistoryTerminal`), at the grid sizes the output was printed at, a page at a time: at most 2500 lines and 4 MiB of output, the newest page first, earlier and later pages on request (PR 7 review: replaying the whole run kept only its last 5000 lines). Each page is replayed into a new terminal outside the window, so the pane never resizes it midway. Checked: the replay gives the same buffer and screen rows as the live terminal, a resize included (`RecordingTests`). SwiftTerm 1.99.0 cannot save or restore its state, so there are no `TerminalCheckpoint`s: the recording is the only source. Limits: a part that starts in the middle of a program's screen may begin without that screen's modes; a pane narrower than the recorded grid re-wraps it, as a live terminal does; a page of very long wrapped lines can still pass the engine's 5000 lines.

### Proposed quotas (the user decides the retention in phase 11)

| Setting | Proposal | Where |
|---|---|---|
| Per-run limit | 256 MB of output; then the recording stops with a gap record and the lost bytes counted (the run is not affected) | `TranscriptPolicy.runLimitBytes` |
| Total limit | 2 GB on disk (choices 1, 2, 5, 10, 20 GB); above it the oldest finished runs lose their recordings first, down to 90 %; a run that records is never touched; a removed recording says so in the history | Settings → Terminal history; `transcripts.totalLimitBytes` |
| Age limit | none | — |
| Segment / flush | 4 MiB per segment; 64 KiB or 1 s in memory | `TranscriptPolicy` |
| Delete | "Delete Session…" deletes the session's rows and recordings, with the size stated | — |

Open for phase 11: an age limit, excluding the recordings from Time Machine (they are the user's data, included by default), encryption beyond FileVault.

### Provider reference after `/clear` (user decision 2026-10-15)

The reference a resume uses follows the newest session ID the agent reports in its hooks: Claude Code's preset `--session-id` until `/clear` (SessionEnd with `reason=clear` names the old ID, SessionStart with `source=clear` the new one; checked with Claude Code 2.1.300), Codex's from its hooks (and after `/new`). Each change is logged (`providerSessionChanged` with the previous reference), so the earlier conversation can still be found. A `SessionEnd` never sets the reference (it names the session that ends). Without hooks the reference stays the launch's `--session-id`, as the side panel shows.

### Evidence (phase 05)

`AIDeskStoreTests` (`StoreMigrationTests`: a new database with WAL, foreign keys and private files, an upgrade of the v1 schema in place, a failed migration rolled back as a whole, a newer database not opened or changed, a file that is not a database; `SQLiteSessionStoreTests`: round trips with Unicode and long paths, UTC dates, one transaction per event batch, cascades, a consistent backup, the recording index and the removable runs, 1000 sessions read in 31 ms; `ProjectListImportTests`), `TranscriptTests` (format, version guard, cut record, segments for the user only, flush, the per-run limit, a denied write, reading in parts, a missing segment, reconciliation), app `RecordingTests`, `PersistenceTests`, `RealCLIResumeTests`; measurements in `validation/05-persistence-history.md`.
