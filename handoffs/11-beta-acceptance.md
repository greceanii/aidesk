# Phase 11 handoff — full acceptance and personal beta

Updated: 2026-10-30 (DONE: two beta days, their fixes checked by the user (T41–T57), the known limits agreed (T58, A26 / A28), the final perf-smoke recorded (T59; the footprint +22 MB against the phase's start to phase 16.6))
Status: DONE
Phase file: [phases/11-beta-acceptance.md](../phases/11-beta-acceptance.md)
Phase start commit: 17cb57f (branch `phase-11`, created from `main` fast-forwarded to `origin/main` 17cb57f — the merge of PR #16 with the closing of phase 10)
Last commit: see `git log`
Actual effort: sessions — 1, days — 4 (2026-10-27, 28, 29 with the night soak between, 30)

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 11.0 | DONE | 28bc6b3; `validation/11-beta-acceptance.md` T01–T05, T07 | The age limit (90 days by default; none / 30 / 90 / 180 / 365) beside the 2 GB total, checked at launch, at a run's end, on a settings change and every 6 h; a recording run never touched; "removed after the retention period of N days" in the history; `transcripts/` excluded from Time Machine by its own attribute; ADR-004, PRODUCT, UX, DATA-MODEL, BACKLOG B01; the prototype republished (`1793130068-1beb`). The user's data: nothing deleted at the first launch, no migration (T07) |
| 11.1 | DONE | ACCEPTANCE A22, A23, A26, A27, A28, A33 | A27 closed (the report in the app); A23 (the soak, T40), A26 (two beta days), A28 (the limits agreed, T58); every manual check M1–M6 done by the user |
| 11.2 | DONE | T12 (recovery 5/5), T14, T49–T52 (UI 36/36, the user) | Automated parts: `Scripts/test.sh ui` (M1; again after 11.8: 36 of 36, T52); the user's run on their Mac: M3 on the fixture `/private/tmp/aidesk-fixtures/phase-11/e2e` passed 2026-10-28 |
| 11.3 | DONE | T17–T19 | cli-look, cli-resume, cli-kill (Claude; Codex from phase 10's T20) passed; Codex's update prompt took a test's Return and upgraded Codex 0.164.0 → 0.165.0 (RISKS Q45), fixed in the tests; the Release app from Finder passed (M3, 2026-10-28) |
| 11.4 | DONE | T08, T09, T11, T15 (P-B / P-C again: within the budgets), T40 (the soak, M4) | The 8-hour soak by the user overnight 2026-10-28/29: footprint +2.66 MB/h with a plateau (~158 MB), descriptors / threads / database flat, recordings within the limit at every check — within the budget without phase 09's accepted deviation; `perf-soak.sh` takes its watchdog along when interrupted |
| 11.5 | DONE | 2ceb89d; T06 | `app/docs/USER-GUIDE.md` (start, hotkeys, data / retention / backups, recovery, the beta-day checklist), `app/docs/KNOWN-ISSUES.md` ("proposed" rows wait for the user's agreement, A28), `BACKLOG.md`; the diagnostics report separates AIDesk from the terminals' programs (A27) |
| 11.5a | DONE | 2f126ca (boards), 9a78aed, 58df40e + 529025d (P1), b9f789f (P2); 16e9928…63f11c3 (the user's looks, T28–T38) | The user's list before the beta day (2026-10-28), decided on the boards "Proposals · phase 11": Settings fits the screen and scrolls, binary units — DONE (the user to look at it); P1 the Files tab starts with the project's folder, New / Copy Path/Reference… / Rename… / Delete… — DONE; P2.A the repositories inside a project's folder — DONE; P3.A the branch popup — DONE (651f5ed); P4.A colour in the marks — DONE (401537f, tokens mark-1…mark-8); P5.C monochrome tool icons — DONE (71904b7). `Scripts/check.sh` passed after P5 (Core 324, unit 288, Debug and Release built); snapshots looked at (scratchpad, not kept). The Design System republished (1793195523-c0be, T27); validation T21–T27. The user's request of 2026-10-28 (screenshots of the IDE): a repository row's and a repository folder's context menu switch branches; with several repositories the popup lists them and a click opens that repository's branches beside it (the IDE's cascade) — DONE (T28); the user's look (2026-10-28): the native context menu and the popup differed in style — the row's right click is now the same Islands popup at the pointer, Branches… in Files opens the top bar's popup on that repository (the user's choice; T29). Then the user's request: every menu in the Islands look (dialogs stay native) and each repository's worktrees nested under its row (the user's choices 2026-10-28: a repository's row is its main folder; straight to code) — the tree DONE (T30); the menus DONE (T31); a submenu past the screen's right edge fixed (T32); a third-level row not selected when shown fixed (T33). A worktree in two projects' trees drawn at the wrong depth or not at all fixed (T34). Then the user's choice after the IDE's popup: under a repository only its worktrees opened in the project, any row but the project's folder hideable, one row per folder (T35). A menu at the screen's right edge kept on the screen after it grows (T36). Still past the edge in the user's build: the hosting view resized the panel without telling; fixed and tested with the menu itself (T37). Copy Path/Reference a submenu in the Islands look instead of a native popover (T38). The user's look at the Release build after T38 (2026-10-28): "all OK for now" — DONE |
| 11.6 | DONE | `raw/beta-day-1/`, `raw/beta-day-2/` (the activity logs and Export Diagnostics, outside Git); 11.7 below | Day 1: the user's day on the second Mac (M1 Pro, 32 GB, macOS 26.7.1) 2026-10-29 05:57–12:33 with the zip of 30feb93, 5–7 projects, up to 10 live sessions, 36 runs; "not at full strength, many tasks still in PhpStorm" (the user). Day 2: 2026-10-30 05:49–14:00 with the zip of f04b719, "almost 99% of the day in AIDesk only", up to 21 live sessions, 49 runs |
| 11.7 | DONE | "11.7 — the first beta day", "11.7 — the second beta day" below; 10c27c8 | The user's requests and the logs' numbers classified (F1–F12, F13–F23); scope agreed with the user; phases 17 (security audit) and 18 (scenarios) created |
| 11.8 | DONE | 02c72c5, 051410f, d09f0af, 5e81bc6, 2360116, 1ca767f; T41–T57 | Day 1: F1–F8 fixed (the user approved the list 2026-10-29). F4's cause: the working ring's SwiftUI `repeatForever` drew the window on every display frame (one hidden agent 10.4% → 0.5% of a core, 141 → 0.9 wakeups/s); shown, measured by the user with the window uncovered: one agent 53.8% → 11.5%, three 61.2% → 12.2% (T47). F9–F12 → `phases/16-beta-requests.md`. Day 2: F13 (the attention queue kept across Quit, a setting row, no migration), F15, F16, F18, F20–F22 fixed (T53–T55); F17 → phase 16; F23 → BACKLOG B02. The user's short check passed but for two small requests, fixed in 1ca767f (T56); the user's look at `AIDesk-beta-1ca767f.zip` passed (T57, "да все ок") |
| 11.9 | DONE | T58; `app/docs/KNOWN-ISSUES.md`, `app/docs/BUILD.md` "A beta build for the user", BACKLOG B03 | The limits brought up to date after the beta and agreed with the user 2026-10-30 (M6; four questions, all as recommended); the release checklist of a beta zip; the unknown provider capabilities in "What the CLIs do not report"; A26 / A28 met |
| 11.10 | DONE | T59; `validation/perf-smoke.md` 7cf1c0a; STATUS | The final perf-smoke on the phase 10 row's screen: no regression against it (footprint +5%, switch p95 −31%); against the phase's first row the footprint +22 MB, analysed, its cause to phase 16.6 (the user's decision); STATUS, the report and the handoff updated; DONE with the user's result of the working days |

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
- **The list before the beta day (2026-10-28):** the user chose on the boards P1 (as drawn), P2.A (repositories under the project), P3.A (the branch popup from the top bar's branch), P4.A (colour in the marks) and P5.C (monochrome tool icons), all **before** the working day. Branch checkout and New Branch from the UI are allowed (PRODUCT.md, extended 2026-10-28); commit / push / pull / merge still not.
- **Codex 0.165.0** (the version the update prompt installed, RISKS Q45): the user keeps it (2026-10-28).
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

## 11.7 — the first beta day (2026-10-29)

The user: "the IDE did very well, but needs improvements". The log (`raw/beta-day-1/`, `Scripts/activity-summary.py`): footprint 160–178 MB without growth; up to 10 live sessions, 36 runs, 2031 agent events, 0 refused; store problems, failed recordings: none; Git commands 3012, file-watcher reports 670. **AIDesk's own CPU 4232 s in 6.6 h (18% of a core on average, 100–160 wakeups/s while agents work, also in the background) against 1875 s of the terminals' programs** — the fixture workday (soak: 2.7%) does not reproduce it; likely the real Claude TUI's constant redraws. Main thread: worst 906 ms, up to 120 ticks over 100 ms an hour, together with a system load average up to 990 on 10 cores from outside AIDesk (PhpStorm beside it). The user: "smooth, no hangs".

Classified by the categories of 11.7:

| # | The user's request | Category | Where |
|---|---|---|---|
| F1 | Links in a Claude session not highlighted, not clickable (`TERM_PROGRAM=AIDesk` makes Claude print them as text; only http/https/mailto opened) | defect (terminal) | 11.8 |
| F2 | ⌘V does not paste an image into Claude (both CLIs paste an image with Ctrl+V and read the clipboard themselves) | loss of input | 11.8 |
| F3 | A Claude session with background work shown as done (`Stop` carries `background_tasks`; `TaskCompleted`, `SubagentStop`) | false status / notification | 11.8 |
| F4 | AIDesk's CPU twice the agents' own while they work | resource behaviour (R11) | 11.8 (profile, fix the measured cause) |
| F5 | The right panel's segments as text again (Files, Changes, Session, Timeline), not icons (P5.C) | cosmetics, the user's request | 11.8 |
| F6 | A close button on each tab (as the IDE); Yes/No; the session stopped and moved to History; Archive / Stop / Force Stop / Delete off the tab's menu | access to tabs | 11.8 |
| F7 | The new-session `+` right after the last tab (as the IDE) | access to tabs | 11.8 |
| F8 | About: version 1.0.0, developer Greceanii Nicolai, greceanii89@gmail.com | cosmetics | 11.8 |
| F9 | Projects sorted by drag and drop | extension | phase 16 |
| F10 | Hide project until… (30 min, 1 h, 3 h, tomorrow 9:00, Monday 9:00, Custom… date and time, as Slack); shown again after it | extension | phase 16 |
| F11 | An app icon in the design system (prototypes, the user chooses) | extension, design | phase 16 |
| F12 | The right panel split in height: the lower half Claude and Codex usage (5-hour and weekly limits) with their logos (prototypes) | extension, design | phase 16 |

The user's decisions (2026-10-29): F1–F8 in 11.8, then a short second beta day and the phase closed; F9–F12 a new phase 16 (prototypes shown early). The tab's close button: Yes/No, a graceful stop that becomes a forced one after a few seconds, the session to History (resumable), Delete only in History. The usage limits only from AIDesk's own sessions — Claude's status-line data (`rate_limits.five_hour` / `seven_day`, Claude Code 2.1.312) with the user's own status line kept, Codex's `rate_limits` events — no tokens, no network.

## 11.7 — the second beta day (2026-10-30)

The user: "almost 99% of the day in AIDesk only, and I liked it, especially CPU and RAM — it seems many times better than PhpStorm, though too early to say for sure". The log (`raw/beta-day-2/`, the zip of f04b719, the M1 Pro): a quit and a launch at 05:49–05:51, then 8 h 10 min to the diagnostics at 14:00; up to 21 live sessions, 49 runs, 2520 agent events, 0 refused; store problems, failed recordings: none. **AIDesk's own CPU 1771 s against 3618 s of the terminals' programs** (day 1: 4232 s against 1875 s): 4–9% of a core on average in the working hours, at most 17.7%, wakeups median 32/s; footprint 137–213 MB, falling back after peaks. Main thread: p99 ~11 ms, but up to 29 ticks over 100 ms an hour, worst 721 ms (06h), with the system load average 20–70 — not felt by the user (F23).

| # | The user's request | Category | Where |
|---|---|---|---|
| F13 | Stop & Quit loses the Attention queue: sessions not read yet are not marked after the next launch (by design so far: the queue starts empty, DATA-MODEL) | false status / notification (lost attention) | 11.8 |
| F14 | Scenarios across sessions (e.g. a code review in Claude and Codex, then Codex's findings sent to Claude to fix and push) | extension | phase 18 |
| F15 | Links clickable in the agents' output but not in the user's own prompt (plain text; only ⌘-click finds it) | defect (terminal) | 11.8: plain http(s) links always clickable |
| F16 | "N running" in the projects list more visible (bolder) | cosmetics | 11.8 |
| F17 | Tabs reordered left / right | access to tabs | phase 16 (with F9) |
| F18 | A finished Claude session shown "working in the background" while it only keeps an artifact's subscription open (`background_tasks` of type `monitor`) | false status | 11.8 |
| F19 | A full security audit | extension | phase 17 |
| F20 | History (All sessions) sorted by Last activity | unclear dates | 11.8 |
| F21 | The session search finds a session by its ID (AIDesk's and the agent's) | access to tabs | 11.8 |
| F22 | About: "Developer: Greceanii Nicolai with Claude & Codex", build 2 → 1.0.0 (2) | cosmetics | 11.8 |
| F23 | (the log) main-thread stalls of 100–720 ms, a few an hour; not felt | resource behaviour | `BACKLOG.md` with the numbers |

The user's decisions (2026-10-30): F13, F15, F16, F18, F20–F22 in 11.8; F17 in phase 16; the security audit a new phase 17 and the scenarios a new phase 18, in the order 16 → 17 → 18 → 12; after the fixes a short check of the fixed items on a new zip (no third full day), then 11.9.

## Running and manual checks

Nothing here is marked done without the user's confirmation. Before M3 / the working day: no database migration in phase 11 and nothing of the user's recordings is deleted at the first launch (T07); a copy of the data folder is still advised.

- **M1 — UI tests (11.2, Automation Mode) — DONE by the user 2026-10-28 05:58: 36 of 36 passed (T14).** Close other apps' dialogs, then `cd /Users/macbook/Sites/aidesk/app && Scripts/test.sh ui`; approve Automation Mode with the password or Touch ID; do not touch the Mac for ~15 minutes. Result: the last lines (`Test run with N tests … passed/failed`).
- **M2 — DONE 2026-10-28 06:03–06:23 at the user's "go" (T15–T19; RISKS Q45).** With the screen on and the user away ~25 minutes (11.3, 11.4), the session runs them at the user's go:** P-B / P-C again (`Scripts/perf-scale.sh b` under `caffeinate -d`), `ReadabilityMeasureTests` again (T13), `Scripts/test.sh cli-look` (real CLIs, no model request), then the paid ones only after the user's explicit go: `Scripts/test.sh cli-resume` (one short turn per CLI) and `Scripts/test.sh cli-kill` (Claude one turn; Codex **two** short turns — the second proves the resumed Codex's hooks, phase 10's fix — so the user decides: allow the second Codex turn, or count phase 10's T20 of 2026-10-27 20:37 on the same CLI versions and the same runtime code). SHA-256 of `~/.claude/settings.json`, `~/.codex/config.toml`, `~/.codex/hooks.json` before and after (at the start of the phase: 737ffed5…, 5e69ab99…, bfc538d6…).
- **M3 — DONE by the user 2026-10-28: every step passed (validation, "Manual checks"); a second double-click only brings the running window to the front (macOS starts no second process), the guide corrected. The Release app from Finder and the end-to-end scenario (11.2, 11.3) on the user's Mac**, on the fixture project `/private/tmp/aidesk-fixtures/phase-11/e2e` (a Git repository with a README and a PHP file; macOS may empty `/private/tmp` — the session recreates it). Steps for the user: quit the phase 10 AIDesk; `ditto ~/Library/Application\ Support/dev.aidesk.AIDesk ~/Desktop/aidesk-backup-20261027`; `open -R /Users/macbook/Sites/aidesk/app/build/DerivedData/Build/Products/Release/AIDesk.app` and double-click it; then the scenario (in the reply to the user and below in "Next actions"). One or two short Claude requests, the user's own.
- **M4 — DONE by the user overnight 2026-10-28 21:34 → 2026-10-29 05:35 ("8 часовая проверка прошла"; T40). The soak (11.4), run by the user overnight:** `cd /Users/macbook/Sites/aidesk/app && Scripts/perf-soak.sh --duration 8h --out ../validation/11-beta-acceptance/raw/soak-$(date +%Y%m%d-%H%M)`. Conditions: on power, the display on (the script holds `caffeinate` while the app runs; a locked screen stops the drawing part, so the lock should not come — or note when it did), nothing else heavy, AIDesk's window not covered; the user's own AIDesk may keep running (the soak has its own data folder). The recordings' limit is 8 MB so the rotation by the total limit runs within the night (A23).
- **M5 — DONE by the user 2026-10-29 and 2026-10-30 (two beta days): the working day (11.6):** the projects are asked at that step; nothing is launched or edited in them on the user's behalf.
- **M6 — DONE by the user 2026-10-30 (T58): the agreement with `app/docs/KNOWN-ISSUES.md`** ("proposed" rows) after the working day (A26, A28).

## Next actions

1. (done, T47) 11.8, F4: the shown stages run by the user 2026-10-29 18:09 with the window uncovered: one shown agent 53.8% → 11.5% of a core, three working 61.2% → 12.2%.
2. (done, T49–T52) The UI suite after phase 11's changes: 36 of 36 (the tab's accessibility, the Files root's label, F6's close in the tabs test, the split test's side panel by its button).
3. (done) The second beta day 2026-10-30 on the zip of f04b719; classified above (F13–F23).
4. (done, T56) The user's short check of build 2 (zip 5e81bc6): all passed but two small requests, fixed in 1ca767f (plain addresses blue as links; About on two lines). The user looks at `app/build/AIDesk-beta-1ca767f.zip` (SHA-256 7f7d73ee…e8e5): an address in a new prompt is blue, About on two lines. Looked at by the user: "да все ок" (T57).
5. (done, T58) 11.9: the known limits agreed with the user; A26 / A28 met.
6. (done, T59) 11.10: the final perf-smoke recorded; phase 11 DONE.
7. Next: the user pushes `phase-11` and opens the PR. Then phase 16 (F9–F12, F17, and 16.6: B02 with the footprint offset), 17, 18, 12.

## Completion criteria

- [x] All mandatory acceptance rows are closed, or scope changes are agreed and marked separately.
- [x] No blocking loss of data / processes / input.
- [x] The personal working day is done and the feedback is classified.
- [x] The user has received clear limitations and recovery instructions.
