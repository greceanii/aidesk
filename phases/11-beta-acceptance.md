# Phase 11 — Full acceptance and personal beta

Effort: 3–5 days plus the user's working day. Status — `../STATUS.md`. General workflow — `../START-HERE.md`.

## Goal

Confirm that the app is fit for a real multi-project day and honestly record the remaining limitations.

## Dependencies

Hard: 09, 10.

## Questions for the user before starting

1. History retention policy: retention period and disk limit (the proposal is formed in phase 05).
2. Which real projects to use in the beta working day.

## Inputs

- [ACCEPTANCE.md](../ACCEPTANCE.md)
- [PRODUCT.md](../PRODUCT.md)
- [UX.md](../UX.md)
- [TESTING.md](../TESTING.md)
- [PERFORMANCE.md](../PERFORMANCE.md)
- [RISKS.md](../RISKS.md)

## Steps

- **11.1** Go through all P0 / P1 acceptance rows and link each result with a commit and validation. Assess A30 per ADR-002.
- **11.2** Repeat end-to-end: many projects → notification of a waiting agent → jump → popup → distant session → worktree → tree → readonly / edit / save → diff → split → history → resume.
- **11.3** Check CLI compatibility on the current installed versions and a real launch from Finder.
- **11.4** Final Release performance / soak on the accepted profile; after fixes repeat only the affected tests.
- **11.5** Prepare a short first-launch guide, hotkeys, data / retention / backup, known limitations and recovery.
- **11.6** Hand the local beta to the user; a working day on several real projects without automatic edits / launches on their behalf.
- **11.7** Collect concrete feedback: loss of focus / input, missed or false notifications, unclear dates, access to distant tabs, editor conflicts, resource behaviour.
- **11.8** Fix blocking defects; move cosmetics and extensions to a prioritized backlog.
- **11.9** Finalize the accepted limits, the remaining unknown provider capabilities, the release checklist.
- **11.10** Update `STATUS.md` and the handoff; do not mark DONE for the personal workflow without the user's result, even if the automated tests passed.

## Checks

- The full set of domain / store / runtime / UI / Git tests of the accepted scheme.
- Real Claude / Codex smoke tests and the manual desktop workflow.
- Final P-A / P-B / P-C / P-E and the 4–8-hour profile; extended ones if the engine / runtime changes.
- A user beta with a recorded actual result and defect triage.

## Outputs

- A local beta build and launch instructions
- `app/docs/USER-GUIDE.md`, `app/docs/KNOWN-ISSUES.md` and the backlog
- A filled-in `ACCEPTANCE.md` with evidence
- `validation/11-beta-acceptance.md` and the handoff

## Completion criteria

- [ ] All mandatory acceptance rows are closed, or scope changes are agreed and marked separately.
- [ ] No blocking loss of data / processes / input.
- [ ] The personal working day is done and the feedback is classified.
- [ ] The user has received clear limitations and recovery instructions.

Related criteria: A01–A28, A31–A33; A30 according to ADR-002.

## Out of scope

- Automatic publication / payments / buying an Apple account.
- Treating the absence of a user reply as a positive beta acceptance.
