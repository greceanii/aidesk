# Phase 21 handoff — The first week's features

Updated: 2026-11-06
Status: IN_PROGRESS
Phase file: [phases/21-week-one-features.md](../phases/21-week-one-features.md)
Phase start commit: c80a020 (`origin/main`, PR #24 merged: phase 20 DONE)
Last commit: see `git log phase-21`
Actual effort: sessions — 1 (running), days — 1 (running)

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 21.0 Start: environment, phase 20's open items | DONE | `TimelineTests.theSameMomentInTwoZones` green (core `--filter TimelineTests`, 17 of 17) | macOS 27.2's ICU says "GMT+0" for a zero offset; the test accepts the system's words. Q49: nothing new until a crash comes back. Q50: needs the user's UI run (Automation Mode) |
| 21.1 Prototypes of the seven features, both artifacts republished | IN_PROGRESS | 9acae04 (boards, `features.py`, `render.py`), 559dc06 (search tokens); prototype 1793947311-d952, system 1793947293-16c2, every sent file equal to `design/` by SHA-256 | Both artifacts equal to `design/` before the change, no page edits to take in. Boards drawn locally in both themes (`render.py`). Waiting for the user's choice |
| 21.2 F36 agent icons, F31 Codex Full Access | TODO | | |
| 21.3 F26 run a suggested command | TODO | | |
| 21.4 F28 notification history | TODO | | Model and store may start before the choice |
| 21.5 F29 tab groups | TODO | | Model and store may start before the choice |
| 21.6 F32 Markdown preview | TODO | | |
| 21.7 F33 search | TODO | | The background search may start before the choice |
| 21.8 Tests, perf-smoke, documents, zip, report | TODO | | |

## Environment

- Dirty files / changes by other authors: none at the start. `main` was already equal to `origin/main` c80a020 after `git fetch`; branch `phase-21` made from it. `phase-12` untouched.
- macOS / CPU / RAM: macOS 27.2 (26B123), Apple M2 Pro, 32 GB.
- Xcode / Swift / SDK / scheme: Xcode 27.2 (27B52), Apple Swift 6.4.2, MacOSX SDK 27.2, `swift format` 6.4.4; scheme `AIDesk`.
- Engine / CLI versions: SwiftTerm 1.99.0 (2dad6a1); Claude Code 2.1.319, Codex CLI 0.166.0 (`--version`, 2026-11-06).

## Implemented

- `TimelineTests.theSameMomentInTwoZones`: macOS 27.2 formats a zero offset with `localizedGMT(.short)` as "GMT+0" (every locale tried: en_GB, en_US, ru_RU; "GMT" up to macOS 26). The app keeps the system's words; the test accepts both.

## Not implemented

See the step table.

## Decisions

The user's decisions of 2026-11-05 (the phase file and the start message of 2026-11-06), not asked again:

- F31: a separate item "Codex — Full Access" in "+ Session", for that tab only, the tab marked; Codex otherwise starts as before; no project setting, nothing for Claude. The exact flags from the installed Codex's help; never `--dangerously-bypass-hook-trust`.
- F32: as in PhpStorm — Code / Split / Preview for `.md`; no remote resource loaded on its own.
- F29: groups as in Chrome without "move the group to a new window": a name and nine colours; collapse and expand; add and remove a tab, also by dragging; ungroup; close the group with the usual confirmation of closing sessions; kept across restarts; a collapsed group shows that an agent in it waits.
- F28 (the plan's defaults): the last 20 notifications, kept across restarts; a click opens the session; a clear action; only what the notification itself showed.
- F26 (the plan's defaults): the button acts only on the user's click and only while the agent waits for input; the command joined into one line, control characters dropped, shown in full before the click.
- F33 (the plan's defaults): Cmd+F in the open file; Shift+Cmd+F in all files, a click opens the file at the line; Shift+Cmd+O goes to a file by name (Cmd+P stays). No replace.
- 21.1: prototypes of all seven features in both themes on the phase 15 design system; F36 with two or three icon sizes; both artifacts republished (ADR-012: compared with `design/`, the user's page edits taken in their own commit, never force); links given and the session stops until the user chooses; what does not depend on the choice (the group model, the notification store, the background search) may go on meanwhile.
- A schema change: before the user's first launch, say what to copy (Q38). Tests never touch the user's data.
- Real CLIs for F26 and F31 are paid: at most one short request per provider, in a fixture folder, announced first; SHA-256 of the global CLI configs before and after.
- perf-smoke on the same main screen as phase 20's last row; an interleaved A/B if the Mac is busy; Find in Files measured on a large fixture; no new constant idle CPU.
- Manual checks (the prototype choice, the Automation Mode approval, the launch from Finder, the user's look at the build) marked done only with the user's confirmation. DONE only after the user looked at the features in the build.

## Checks

Recorded in `validation/21-week-one-features.md` as they run.

## Running and manual checks

Filled when the build is ready.

## Next actions

21.1: the user chooses on the page "Features · phase 21": F36 Now / A / B / C; F31 A / B; F26 A / B; F28 A / B / C; F29 A / B; F32 A / B; F33 A (popup) / B (side panel).

Meanwhile (does not depend on the choice): the group model `TabGroups.swift` with its tests and its setting row; the notification history store (the last 20, a setting row); the `.md` view mode per file; the background Find in Files engine in `AIDeskCore`.

Unit run notes: under a load of 9–11 (a VM running) five timing tests and once `findFileFocusesTheSearchFieldItShows` failed and passed on a rerun (RISKS Q48); the full `check.sh` again on a quiet Mac in 21.8.

## Completion criteria

- The user's choices from the prototypes built and looked at by the user: not met yet.
- SECURITY.md covers F26, F31 and F32; no regression in perf-smoke: not met yet.
- The user's checks marked done only with the user's confirmation: not met yet.
