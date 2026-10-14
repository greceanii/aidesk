# ADR-004 — SQLite wrapper and migrations

Date: 2026-10-14
Status: accepted (the wrapper and the migration approach); the archive format and retention are decided in phase 05
Phase: 01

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
