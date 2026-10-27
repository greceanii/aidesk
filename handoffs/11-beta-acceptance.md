# Phase 11 handoff — full acceptance and personal beta

Updated: 2026-10-27
Status: IN_PROGRESS
Phase file: [phases/11-beta-acceptance.md](../phases/11-beta-acceptance.md)
Phase start commit: 17cb57f (branch `phase-11`, created from `main` fast-forwarded to `origin/main` 17cb57f — the merge of PR #16 with the closing of phase 10)
Last commit: see `git log`
Actual effort: sessions — 1, days — 1 (so far)

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 11.0 | TODO | | The user's retention decisions (below): the age limit, Settings, the "removed after N days" mark, the Time Machine exclusion of `transcripts/`; tests with an injected clock on fixture data |
| 11.1 | TODO | | Every P0 / P1 acceptance row linked to a commit and `validation/`; A30 per ADR-002 |
| 11.2 | TODO | | End-to-end: automated parts by UI tests; the user's run on their Mac |
| 11.3 | TODO | | Real CLIs (`cli-resume`, `cli-kill`, `cli-look`) on the installed versions, the user told before each paid run; the Release app from Finder (the user) |
| 11.4 | TODO | | P-A, P-B, P-C, P-E, perf-smoke; the 4–8-hour workday profile: the command for the user |
| 11.5 | TODO | | `app/docs/USER-GUIDE.md`, `app/docs/KNOWN-ISSUES.md`, `BACKLOG.md` |
| 11.6 | TODO | | The user's working day on their own projects (the projects are asked at this step, not before) |
| 11.7 | TODO | | The user's feedback classified by the categories of 11.7 |
| 11.8 | TODO | | Blocking defects fixed; the rest in the prioritized backlog |
| 11.9 | TODO | | Accepted limits, unknown provider capabilities, the release checklist; A26 / A28 only after the working day and the user's agreement |
| 11.10 | TODO | | STATUS and the handoff; DONE only with the user's result of the working day |

## Environment

- Dirty files / changes by other authors: none (clean tree at 17cb57f).
- macOS / CPU / RAM: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB.
- Xcode / Swift / SDK / scheme: Xcode 26.3 (17C529), Swift 6.2.4, SDK 26.2; project `app/AIDesk.xcodeproj`, scheme `AIDesk`.
- Engine / CLI versions: SwiftTerm 1.99.0 (2dad6a1); the CLIs are recorded when the real checks run (11.3).

## Decisions

The user's answers to the phase questions (2026-10-27), not to be asked again:

- **Retention of the terminal recordings:** the total limit of 2 GB (as before) **plus an age limit of 90 days**.
  - Recordings of finished runs older than 90 days are deleted; the history says honestly that the recording was removed after the retention period.
  - A run that is recording and its recording are never touched.
  - Settings → Terminal history changes both: the total limit (1, 2, 5, 10, 20 GB) and the age limit (none / 30 / 90 / 180 / 365 days).
  - The age cleanup runs in the background with no constant load; it is checked on fixture data with an injected clock.
  - The user's existing recordings are deleted at the first launch only by these rules; the user is told beforehand how many will be deleted, if any.
- **Time Machine:** the recordings folder (`transcripts/`) is excluded from backups by an attribute on the folder itself (`NSURLIsExcludedFromBackupKey`), not with `tmutil` and not in the system settings; the database, the projects, the notes and the drafts stay in the backup. Described in the USER-GUIDE.
- **Local History** (file version history, as in PhpStorm) goes to the backlog, not done in phase 11. Reason: a safety net for save as you type (RISKS Q44).
- **The projects for the beta working day** are chosen by the user at the start of 11.6; ask then, not before.
- **11.6 / 11.7, the working day:** the user works on their own real projects; nothing is launched or edited in them on the user's behalf. Before the day: a short USER-GUIDE and a checklist of what to notice. After it: the feedback collected and classified by the categories of 11.7; blocking defects fixed (11.8), the rest into a prioritized backlog. No DONE without the user's result of the working day.
- **Real CLIs (11.3):** the installed Claude Code and Codex in fixture folders; the existing opt-in tests (`cli-resume`, `cli-kill`, `cli-look`). Paid: at most one short request per provider in each, the user told before a run. SHA-256 of the global configs before and after.
- **Final performance (11.4):** P-A, P-B, P-C, P-E and the 4–8-hour workday profile; the long soak (as in phase 09) is run by the user — give the command and the conditions. After fixes repeat only the affected tests.
- **The user's data** in `~/Library/Application Support/dev.aidesk.AIDesk/` is never touched by tests. A database migration, if any, is announced with what to copy before the first launch (Q38).
- **New UI** (the age limit setting, the "removed after the retention period" mark) only on the phase 15 design system; a change of `design/` is published again by ADR-012.
- **Manual checks** (the Automation Mode approval for UI tests, the `.app` from Finder, the end-to-end scenario of 11.2 on the user's Mac, the soak, the working day) are never marked done without the user's confirmation; the session stops and gives exact instructions.
- **perf-smoke** on the same main screen as the last phase 10 row, compared by profile and the threshold of `PERFORMANCE.md`; a busy Mac — an interleaved A/B.
- **ACCEPTANCE.md** (A01–A28, A31–A33; A30 not applicable by ADR-002) only by actual checks with links to `validation/` and commits; A26 and A28 only after the working day and the user's agreement with the list of limitations.

## Implemented

See the step table.

## Not implemented

See the step table.

## Checks

Report: `validation/11-beta-acceptance.md`.

## Running and manual checks

Filled in as the steps reach them.

## Next actions

11.0: the age limit of the recordings and the Time Machine exclusion.

## Completion criteria

- [ ] All mandatory acceptance rows are closed, or scope changes are agreed and marked separately.
- [ ] No blocking loss of data / processes / input.
- [ ] The personal working day is done and the feedback is classified.
- [ ] The user has received clear limitations and recovery instructions.
