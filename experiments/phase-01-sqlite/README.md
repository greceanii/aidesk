# Phase 01 SQLite probe

A throwaway experiment for ADR-004 (`decisions/ADR-004-sqlite-wrapper.md`): checks that GRDB 7.11.1 builds in Swift 6 mode with strict concurrency and warnings as errors, and covers what the store of phase 05 needs — WAL, versioned migrations, upgrade of a previous version, rollback of a failed migration, serialized concurrent writes, a consistent backup, FTS5 in the system SQLite, Unicode text and long paths. The app does not depend on it.

```sh
cd experiments/phase-01-sqlite
swift test
```

Results — `validation/01-foundation.md`, section 01.8.
