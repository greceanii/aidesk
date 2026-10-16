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

## Checks

- Window close, Quit cancel / confirm, kill UI, sleep / wake and restart with the expected policy.
- Kill UI → restart → resume Claude and Codex in the original cwd in a fixture directory.
- The helper branch: UI crash → reattach to the same Run, no duplicate process, correct ownership / reap.
- Interrupted migration / write, corrupted tail / checkpoint, disk full and path unavailable.
- A second AIDesk process on the same data directory (RISKS Q34): it neither writes over the first one's sessions nor marks its live runs interrupted.
- Dirty document restart / external conflict and no secrets in the diagnostic report.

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
