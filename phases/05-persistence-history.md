# Phase 05 — SQLite, saved sessions and bounded terminal history

Effort: 2–3 days. Status — `../STATUS.md`. General workflow — `../START-HERE.md`.

## Goal

Save projects, context, events and history between launches without loading the whole archive into RAM. After the phase, full dogfooding is possible.

## Dependencies

Hard: 03. If 04 is already DONE, its events are saved through the log of this phase; if not, the log is ready to accept them without a schema change.

## Inputs

- [DATA-MODEL.md](../DATA-MODEL.md)
- [ARCHITECTURE.md](../ARCHITECTURE.md)
- [CLI-INTEGRATION.md](../CLI-INTEGRATION.md)
- [PERFORMANCE.md](../PERFORMANCE.md)
- [TESTING.md](../TESTING.md)

## Steps

- **05.1** Versioned SQLite migrations of the main entities; indexes by project / session / activity / sequence.
- **05.2** Repository / store and event serialization, short transactions, writer ownership and a consistent backup.
- **05.3** Save project / session / workspace / run / preferences, the providerSessionRef, the selected session and the panel sizes. Do not save the full env and raw stdin.
- **05.4** The SessionEvent log for runtime events and phase 04 events (source, reliability, sequence).
- **05.5** Disk transcript segments, bounded scrollback, quotas as a configurable policy; an active recording is not deleted.
- **05.6** Checkpoint / replay according to the engine capabilities; a format / version guard and a fallback. Do not promise an exact screen restore without a check.
- **05.7** A separate read-only opening of saved history; separate it from a live Run, provider resume and runtime reattach.
- **05.8** Restore metadata without auto-starting the CLI. For lost runtime state show interrupted / unknown, not running by an old PID.
- **05.9** UTC and a clock abstraction; launch / exit events are already real, task intervals — phase 08.
- **05.10** A missing segment, write denied and an orphan tail after a crash; important errors are displayed.
- **05.11** Metadata search and a test database of 1000 sessions; archives are loaded in parts.
- **05.12** Import the phase 03 project list (ADR-009): on the first launch with the database, read `projects.json` from the same Application Support directory with `JSONProjectStore`, write its projects into the `Project` table in one transaction with their IDs, names, paths, groups, favorites, sort order and dates, then rename the file to `projects.imported-<UTC time>.json` (kept, not deleted). An unreadable file is reported and left in place; an imported file is not read again; the app then talks to the SQLite `SessionStore` through the same `ProjectStore` contract.

## Checks

- An empty DB, migrations, upgrade of an old schema, rollback of a failed migration.
- Restart: titles / paths / tabs / providerSessionRef are restored, the CLIs are not started on their own.
- A large transcript exceeds the RAM scrollback: memory is bounded, the disk contains the expected output.
- Missing segment / write failure; Unicode paths and search over 1000 metadata records.
- The phase 03 `projects.json` (with a Cyrillic path, a group and a pinned project) is imported once with the same IDs; a damaged file is reported and kept; a second launch does not import again.

## Outputs

- SessionStore, migrations, the event log and TranscriptStore
- A documented archive format / retention proposal
- Read-only history and a correct metadata restore
- ADR-004 extended; `validation/05-persistence-history.md` and the handoff

## Completion criteria

- [ ] After a restart the list / context / available history are restored.
- [ ] History and resume are distinguishable in the interface.
- [ ] The archive does not grow in RAM without a limit; loss of a recording is not hidden.
- [ ] Migrations and failures are checked; the dogfooding criteria are described in the handoff.
- [ ] The phase 03 project list is imported into SQLite without loss (05.12).

Related criteria: A08, A10, A11.

## Out of scope

- Guaranteed survival of live processes after a UI crash without a separate runtime.
- Cloud backup, full AI context reconstruction, indexing of all transcripts.
