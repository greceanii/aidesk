# ADR-009 — The project list before SQLite: a JSON file behind the store contract

Date: 2026-10-14
Status: accepted (user decision for phase 03); superseded by the SQLite store of phase 05, which imports the file
Phase: 03

## Context and requirement

The plan keeps projects in memory until phase 05 ("Metadata uses an in-memory store contract for now"). The user decided on 2026-10-14 that the project list (path, name, favorite, group) must survive restarts already in phase 03, in a plain JSON file in `~/Library/Application Support/dev.aidesk.AIDesk/` with atomic writes, behind the same store contract, so that phase 05 replaces it with SQLite (GRDB, ADR-004) and moves the data over. Sessions and history are not saved before phase 05.

## Options

1. **A JSON file behind a `ProjectStore` protocol that `SessionStore` refines.** No dependency; the app talks to the protocol only; phase 05 implements `SessionStore` (and with it `ProjectStore`) on SQLite and imports the file once.
2. **GRDB already in phase 03 with a projects table.** The migration framework would arrive two phases early without the rest of the schema (workspaces, sessions, runs, events); ADR-004 adds GRDB with the first real migration in 05.
3. **`UserDefaults`.** Not a documented file format for an import; mixes the user's data with app settings; no atomic whole-list write that we control.

## Decision

Option 1.

- Contract: `ProjectStore` (`projects()`, `save(_:)`, `deleteProject(_:)`) in `AIDeskCore/Store/ProjectStore.swift`; `SessionStore` now refines it (its own `projects()` / `save(Project)` moved there, `deleteProject` is new). `InMemoryProjectStore` serves tests and perf-smoke.
- File: `AppPaths.projectList` = `<root>/projects.json`. `AppPaths.standard` now uses the bundle identifier for the root, `~/Library/Application Support/dev.aidesk.AIDesk/` (it was `…/AIDesk/`, never created before this phase), so the JSON file and the phase 05 database live in one directory, next to the caches that already used the bundle identifier.
- Format (`JSONProjectStore`, `formatVersion` 1): `{ "formatVersion": 1, "projects": [Project…] }` with the `Project` fields `id` (UUID string), `name`, `rootPath`, `group`, `isFavorite`, `sortOrder`, `createdAt`, `lastOpenedAt`; dates in UTC ISO 8601 with milliseconds. Nothing else: no sessions, environment or history.
- Writes: every change rewrites the whole list into a temporary file in the same directory and renames it (`Data.write(options: .atomic)`). The app queues writes in order (`ProjectList`) and waits for the last one before Quit.
- Failures: a file that does not decode (or has another `formatVersion`) is renamed to `projects.unreadable-<UTC time>.json`, reported once in the sidebar, and the list starts empty; a file that exists but cannot be read blocks writes, so it is never overwritten. A write failure is shown in the sidebar.
- Isolation: tests, UI tests (`--data-root`), the unit-test host and perf-smoke never use the user's file.
- Phase 05 (step 05.12): import `projects.json` into the `Project` table in one transaction, keeping the IDs; keep the file as `projects.imported-<time>.json` (not deleted); an unreadable file is reported and left in place; run the import once (an imported file is not read again).

Unknown: two app instances with the same bundle identifier (a Debug and a Release build) share the file; the last writer wins. Acceptable for a personal build; phase 05's single database writer has the same question.

## Evidence

`app/Packages/AIDeskCore/Tests/AIDeskCoreTests/ProjectStoreTests.swift` (round trip of every field with a Cyrillic path, replace / delete, versioned JSON with UTC dates, an unreadable file kept aside and reported once, a newer format not read, an unreadable-permissions file never overwritten, a hand-edited file), `app/AIDeskTests/ProjectListTests.swift` (ordered writes, a relaunch restores the list and the last opened project but no sessions, a damaged list shown and kept). Results — `validation/03-projects-tabs.md`.

## Affected contracts

`SessionStore` / `ProjectStore` (`AIDeskCore`), `AppPaths`, `ARCHITECTURE.md` ("Data files"), `DATA-MODEL.md`, `app/docs/BUILD.md`, `app/AGENTS.md`, phase 05 (step 05.12), `STATUS.md`.

## Revision conditions

Phase 05 lands the SQLite store (this file becomes an import source only); the user wants sessions restored before phase 05; a data loss with the JSON file.
