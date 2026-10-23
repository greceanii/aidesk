# Phase 10 — Recovery, failures and app lifecycle

Effort: 2–4 days; a separate runtime +1–2 weeks, if chosen. Status — `../STATUS.md`. General workflow — `../START-HERE.md`.

## Goal

Make closing / restart / crash predictable and do not lose metadata, history and manual edits.

## Dependencies

Hard: 05 (storage), 08 (provider resume), an accepted ADR-002. Recommended after 09, so that lifecycle changes are re-checked against a measured baseline.

## Inputs

- [ARCHITECTURE.md](../ARCHITECTURE.md)
- [DATA-MODEL.md](../DATA-MODEL.md)
- [CLI-INTEGRATION.md](../CLI-INTEGRATION.md)
- [TESTING.md](../TESTING.md)
- [RISKS.md](../RISKS.md)
- [decisions/INDEX.md](../decisions/INDEX.md)

## Steps

- **10.1** Read ADR-002 and implement exactly the chosen lifecycle policy. Do not introduce a background helper without an agreed requirement.
- **10.2** Base mode: closing the window is not Quit; an explicit Quit warns about live processes, cancelling leaves them running, an explicit stop cleans up the descendants correctly.
- **10.3** After a UI crash / OS restart, restore the DB / history and mark interrupted runs; offer provider resume by the saved providerSessionRef (phase 08).
- **10.4** If a durable runtime is chosen: ownership / helper lifecycle, local IPC, session identity, reattach, duplicate-client prevention and recovery. Ownership cannot be proven by a PID alone.
- **10.5** Reconcile backup / migrations / segments / checkpoint tails after a crash; an incompatible checkpoint has a fallback.
- **10.6** Disk-full / write-denied / missing archive are visible; bounded queues do not turn into unbounded RAM.
- **10.7** Recover unsaved editor drafts if this is adopted for the beta; an external conflict loses neither the buffer nor the file.
- **10.8** Sleep / wake, timezone / clock change, CLI crash, project / worktree moved / deleted; the event transport (04) survives an app restart.
- **10.9** Local diagnostics export with versions / metrics; history and env are not attached automatically.
- **10.10** If a helper / a new archive format is introduced, repeat the affected phase 09 measurements and note the change of scope / timing.
- **10.11** (scope change by the user, 2026-10-22; ADR-013) Save as you type, as in PhpStorm. A file opens editable at once; the read-only mode with Edit / Done goes, and only the limited files of phase 06 stay read-only (binary, above 10 MB, not UTF, unreadable). Autosave after a pause in typing (1.5 s by default, 1–2 s in Settings → Editor, on by default), when the focus leaves the text (the terminal, another tab, another app), when a file is switched or closed, when the window closes and at Quit; ⌘S saves at once. Every autosave is the phase 06 atomic save with its disk check: a file changed on disk is never written over — the conflict banner, that file's autosave paused until the user chooses. Encoding, line endings and permissions kept, no format on save, an unchanged buffer writes nothing, one save at a time. A failed write is a banner with no retry loop; the text stays in the buffer and its draft (10.7). ⌘Z works across autosaves; "Revert to Opened Version" (with a confirmation) goes back to the text at opening. Close, window close and Quit ask only about buffers that could not be written. The status line says "Saving…", "Saved 12:04:05", "Not saved — <reason>". The app's own writes reload nothing and cause no storm of tree or Git updates.

## Checks

- Window close, Quit cancel / confirm, kill UI, sleep / wake and restart with the expected policy.
- Kill UI → restart → resume Claude and Codex in the original cwd in a fixture directory.
- The helper branch: UI crash → reattach to the same Run, no duplicate process, correct ownership / reap.
- Interrupted migration / write, corrupted tail / checkpoint, disk full and path unavailable.
- A second AIDesk process on the same data directory (RISKS Q34): it neither writes over the first one's sessions nor marks its live runs interrupted.
- Dirty document restart / external conflict and no secrets in the diagnostic report.
- 10.11: typing pauses, focus loss, file switch / close, window close and Quit each write the file once through the atomic save; an agent's change on disk is never overwritten (conflict banner, autosave paused); a denied write and a full disk show a banner without retries and keep the buffer and the draft; encoding / line endings / permissions kept; ⌘Z across autosaves and Revert to Opened Version; the app's own writes reload no buffer and run at most one tree / Git refresh each; the phase 06 UI tests updated on purpose; perf-smoke of continuous typing (CPU, disk writes a minute, Git and tree updates).

## Outputs

- The recovery / lifecycle implementation and a clear UX of the consequences
- Failure-injection fixtures / tests
- Updated ADRs and a recovery runbook
- `validation/10-recovery.md` and the handoff

## Completion criteria

- [ ] Every lifecycle scenario has a verified expected result.
- [ ] History / metadata / drafts are restored within the accepted policy; resume is available after a crash.
- [ ] Live reattach is not promised in the base mode; if chosen, it is really verified.
- [ ] Write failures are not masked; new runtime costs are measured.

Related criteria: A10, A11, A13, A24, A25, A30 if that mode is chosen.

## Out of scope

- Automatic restart of all CLIs after a system reboot.
- Silently keeping orphaned processes as a durable runtime.
