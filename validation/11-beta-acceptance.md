# Validation report 11 — full acceptance and personal beta

Date / commit: 2026-10-27; phase start 17cb57f (branch `phase-11` from `main` fast-forwarded to `origin/main`); see `git log`.
Environment: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB, built-in Retina 120 Hz × 2; Xcode 26.3 (17C529), SDK 26.2, Swift 6.2.4, swift-format 6.2.3; Debug for the checks, Release for the measurements.
Engine / CLI versions: SwiftTerm 1.99.0 (2dad6a1); at the start of the phase Claude Code 2.1.311, Codex CLI 0.164.0 (phase 10's T20); on 2026-10-28 Codex 0.165.0 (upgraded by its own prompt during T17 / T18, RISKS Q45) and Claude Code 2.1.312 (its own background updater).
Fixture paths used: temporary folders of each test (`aidesk-tests-*`, `aidesk-recovery-*`), a Time Machine fixture under `app/build/` (not `/private/tmp`, which macOS excludes from backups as a whole). The user's data in `~/Library/Application Support/dev.aidesk.AIDesk/` was never written; it was read once, at the user's request, for an aggregate count of what the new retention would delete (T07). The user's running AIDesk (pid 638) was never signalled.
Raw data: `validation/11-beta-acceptance/raw/` (outside Git); the measurements' JSON in `app/build/perf-smoke/`, `app/build/perf-scale/`.

## Checks

| ID | Command / steps | Expected result | Actual result | Status |
|---|---|---|---|---|
| T01 | `Scripts/check.sh` on 28bc6b3 (11.0) | Lint, layering, core, unit, Debug, Release | "swift format lint: no findings"; core "313 tests in 58 suites passed"; unit "275 tests in 43 suites passed"; Debug and Release "BUILD SUCCEEDED" | PASS |
| T02 | Core `RecordingRetentionTests`, `SQLiteSessionStoreTests` (11.0) with `ManualTimeSource` on fixture recordings | The defaults 2 GB / 90 days; finished recordings older than the age limit removed oldest first, the rest kept; no age limit keeps them; each choice (30 / 90 / 180 / 365) cuts at its day; a recording run never removed, however old; the total limit applies after the age limit, down to 90 %; an end in the future is not "old"; a run without an end is aged from its recording's last change; the removal text names the days; `transcripts/` 0700 and excluded from backups, the data folder not | Passed in T01's core run | PASS |
| T03 | App `PersistenceTests` (11.0) with an injected `TestClock` on a fixture store: `theAgeLimitRemovesOldFinishedRecordingsOnly`, `theAgeLimitIsCheckedWhileTheAppRuns` | At launch the old finished recording goes (its files and its index entry), the history says "removed after the retention period of 90 days"; a live recording run started 200 days back is kept; while the app runs, the clock moved past the limit and the scheduled check (interval injected) removes the next one, nothing in between | 24 of 24 passed | PASS |
| T04 | Time Machine (11.0): a fixture data folder under `app/build/`, `AppPaths.excludeTranscriptsFromBackup()`, then `tmutil isexcluded` (read-only) on `transcripts/` and its parent; `xattr -d com.apple.metadata:com_apple_backup_excludeItem` and `tmutil isexcluded` again | `transcripts/` excluded by the attribute on the folder, its parent included; the attribute removed → included | "[Excluded]" for `transcripts/`, "[Included]" for the data folder; after `xattr -d` "[Included]". No `tmutil addexclusion`, no system setting | PASS |
| T05 | Design (11.0, ADR-012): the prototype read back (`1793129873-3366`) and compared with `design/` before the change (`same_files.py`: 40 files, 0 differences); `Settings.dc.html` (the "Delete after" row, the text) and the new board 4.4 `History-Removed.dc.html` committed (28bc6b3), published, read back | No page edit lost; the published files equal the repository | Published `1793130068-1beb`, read back: 40 files, 0 differences. The design system artifact unchanged | PASS |
| T06 | App `DiagnosticsExportTests` (11.5, A27; 2ceb89d) | The report has the age limit among the settings, and the app's own memory / CPU apart from the terminals' programs (the processes of every live run's session), no names, paths, output or environment | 2 of 2 passed; lint clean | PASS |
| T07 | The user's existing recordings (11.0, asked by the user): one read-only aggregate query on the user's `metadata.sqlite` (counts and sums only, no names, paths or output) and `du` of `transcripts/` | Say before the first launch of the new build what the 90-day / 2 GB rules would delete | 5 runs with recordings, 197 172 bytes in the index (428 KB on disk), 1 still recording (never touched), **0 finished runs older than 90 days** (the oldest finished 2026-10-23), 0 already removed, far below 2 GB → **nothing is deleted at the first launch**. No schema migration in phase 11: the phase 10 build reads the database the phase 11 build writes (an age removal reuses the state `removedByLimit` with its own text) | PASS |
| T08 | `Scripts/perf-smoke.sh --phase 11` on 2ceb89d (11.4), profile v2, the Mac idle | No regression above the `PERFORMANCE.md` threshold against the phase 10 row | Footprint −12%, CPU −5%, switch p95 −34% against 498cc37 ("perf-smoke" below) | PASS |
| T09 | `Scripts/perf-scale.sh a` (P-A, 11.4) | The budgets of `PERFORMANCE.md` | Idle 0.01%, footprint 50.8 MB, popup opening 58.1 ms, key p95 51.1 ms, 0 runs started ("Performance") | PASS |
| T10 | `Scripts/perf-scale.sh b` (P-B, P-C, 11.4) | The budgets; window visible | The ramp (0.45 MB a run) and the hidden output (1.44% CPU) within the budgets with the window visible; the screen locked for idleness three minutes in, so the visible stream, the switches, the popup and the split were measured with nothing drawn — not valid, to run again with the screen on | PARTIAL |
| T11 | `Scripts/perf-scale.sh e` (P-E, 11.4, A22) | No growth of descriptors, threads, runtime entries, live objects; footprint on a plateau | Descriptors 27 flat, threads 6–8, runtime 0 / 0, objects 0 settled, recording folders 0, zombies 0, footprint 50–72 MB without a trend | PASS |
| T12 | `Scripts/test.sh recovery` on 2ceb89d (the phase 10 lifecycle, repeated for the retention change at launch) | 5 of 5 | "second-copy", "unlocked-copy", "kill-ui-children", "kill-ui-restart: relaunched in 2.5 s: 3 sessions restored, 3 runs interrupted (unknown), 0 runs started", "events-after-restart" — PASS | PASS |
| T13 | `Scripts/check.sh` on 2ceb89d, 22:05, the screen locked | Lint, core, unit, Debug, Release | Lint, layering and design tokens clean; core "313 tests in 58 suites passed"; unit "276 tests in 43 suites failed … with 4 issues", all four in `ReadabilityMeasureTests.theMeasurementFindsTheLowContrastColours` (a picture of a terminal window: "textCells → 0"): the Mac's screen was locked (`IOConsoleLocked`), so no window drew; the test passed in T01 on 28bc6b3 and phase 11 changes no drawing. To run again with the screen on | PARTIAL |
| T14 | `Scripts/test.sh ui` (11.2, M1), run by the user on 2026-10-28 05:46–05:58 with Automation Mode approved; app code 2ceb89d (HEAD 17d7d13) | Every UI test passes in both themes | "Executed 36 tests, with 0 failures (0 unexpected) in 674.394 seconds", "** TEST SUCCEEDED **" (`app/build/logs/test-ui.log`) | PASS |
| T15 | `Scripts/perf-scale.sh b` again (P-B, P-C, 11.4, M2) under `caffeinate -d`, 2026-10-28 06:03, the screen on, the user away, window visible in every stage | The budgets of `PERFORMANCE.md` | Per hidden run 0.42 MB; hidden output 1.89% CPU; one visible stream 11.1% (≤ 12%), footprint 109.4 MB (≤ 150); near switch p95 32.0 ms (≤ 100), far p95 56.1 ms (≤ 150); popup over 1030 sessions opening 64.7 ms (≤ 150), key p95 56.3 ms (≤ 100); split with two streams 17.2% CPU (≤ 20%), footprint 171.9 MB, pane focus p95 18.5 ms, split tab switch p95 26.2 ms; main thread worst 8.9 ms; 0 zombies, 28 descriptors after the stop | PASS |
| T16 | `ReadabilityMeasureTests` again (T13), the screen on | Passes | "1 test in 1 suite passed" — T13's failure was the locked screen | PASS |
| T17 | `Scripts/test.sh cli-look` (11.3, no model request), Claude Code 2.1.311 → see T19, Codex CLI 0.164.0 → 0.165.0 | Both CLIs readable in both themes, a draft typed and never sent, a live theme switch and a font size change | First run (06:11): Claude 4 of 4 cases passed; Codex: the light cases passed, the dark start showed Codex's own "Update available · 0.164.0 → 0.165.0" (Codex 0.165.0 was released between the two starts), the draft was not on screen — failed (RISKS Q45). After the fix, 06:21 with Codex 0.165.0 and Claude Code 2.1.312: "1 test in 1 suite passed" (8 cases); pictures and measurements in `validation/15-product-design/raw/cli/`. Codex's "⚠ 1 warning · f2 to view" is in phase 10's screens too (before the fix) | PASS (after the fix) |
| T18 | `Scripts/test.sh cli-resume` (11.3, paid, the user's go: one short turn per CLI) | Saved, restored, resumed through the app; `/clear` followed; a refused resume said | First run (06:13): Claude both tests passed (reference kept across the restart, the resume's SessionStart `source=resume`, `/clear` → a new reference logged, a refused resume said with its banner; 1 short paid turn); Codex failed — its first turn's Return answered the update prompt of T17 and Codex upgraded itself with Homebrew (no model request sent; RISKS Q45). After the fix, Codex alone (06:22, its one turn): "codexIsResumedAfterARestart() passed" — the turn completed (2 s, measured, confirmed), the reference the same after the resume, the history recorded, a refused resume said | PASS (after the fix) |
| T19 | `cli-kill`, Claude only (`-only-testing:…/claudeIsResumedAfterTheAppWasKilled()`, 11.3, one paid turn); Codex counted from phase 10's T20 (2026-10-27 20:37, Codex 0.164.0, the same runtime code), because its test needs two Codex turns and the user's limit is one per provider | Killed → interrupted, nothing started, resumed in the fixture folder, its hooks reach the new launch | "kill: 5 processes in the tree, 0 alive 5 s after SIGHUP", the resumed run's SessionStart reached the new launch, resumed in `/private/tmp/aidesk-fixtures/phase-00/proj-a`; "1 test passed after 20.0 s". Global configs: SHA-256 of `~/.claude/settings.json`, `~/.codex/config.toml`, `~/.codex/hooks.json` the same before (06:03) and after (06:17, 06:23). CLI versions: Claude Code 2.1.311 at 06:03, 2.1.312 at 06:21 — Claude Code's own background updater (it also runs in the user's own sessions; not attributable to the tests); Codex 0.165.0 from 06:14 (Q45) | PASS (Codex: phase 10 T20) |
| T20 | `Scripts/lint.sh`, `Scripts/test.sh unit` after the fix of Q45 | Clean, all pass | "swift format lint: no findings"; "276 tests in 43 suites passed" | PASS |

## Performance

Release, the built-in Retina display at 120 Hz, the Mac idle (no input for 15–23 minutes at the starts, load 4–6), the user's AIDesk (phase 10 build) running beside it; results in `app/build/perf-scale/` (local). Budgets: `PERFORMANCE.md`; the phase 09 runs: `validation/09-performance.md` 09.4, 09.8.

**P-A — 50 projects, 1000 saved sessions, no process** (`Scripts/perf-scale.sh a`, 21:55, window visible at the start and the end of the idle sample):

| Measure | Phase 11 | Phase 09 (visible) | Budget |
|---|---|---|---|
| Idle CPU 60 s / wakeups | 0.01% / 0.1/s, disk 0 | 0.04% / 0.1–0.2/s | ≤ 0.2% |
| Footprint | 50.8 MB, 20 descriptors, 4 threads, 0 renderers, 0 runs started | 53.6–62.4 MB | ≤ 90 MB |
| Popup opening | 58.1 ms | 79.2 ms | ≤ 150 ms |
| Popup key p50 / p95 (33 keys) | 14.9 / 51.1 ms | 16.0–17.3 / 32.0–44.2 ms | ≤ 100 ms |
| Store search p50 / p95 | 4.8 / 18.8 ms | 4.1–5.1 / 10.1–15.2 ms | — |
| Switch to a saved session p50 / p95 | 42.6 / 46.3 ms | 33.9–36.3 / 49.3–50.3 ms | — |
| Main thread worst | 2 ms | — | ≤ 100 ms |

**P-B / P-C — the same plus 30 fixture PTYs** (`perf-scale.sh b`, 21:57). The Mac locked its screen for idleness about three minutes into the run (P-E at 22:03 reports "screen locked True"): the ramp and the hidden-output stage ran with the window visible, the visible output (`visible [True, False]`, app CPU 3.32% — not drawing), the switches, the popup and the split did not, so they are not used for the budgets and are run again with the screen on (`Running and manual checks` of the handoff):

| Measure (valid part) | Phase 11 | Phase 09 | Budget |
|---|---|---|---|
| Footprint per hidden waiting run (ramp 5 → 25) | 0.45 MB, 6 descriptors, 2 threads per run | 0.47 MB | ≤ 1 MB |
| Hidden output (5 printing, a waiting session shown): app CPU / descendants / wakeups | 1.44% / 0.45% / 1.6/s, main thread worst 2 ms | 1.50% / 0.45% / 2.2/s | ≤ 3% |
| Footprint, 30 live, 1000 saved | 85.6 MB (hidden output), 109.2 MB with a ticker shown | 83.6 / 109.8 MB | ≤ 150 MB |
| Stages not valid (window not visible) | near switch p95 58.9, far p95 150.3, popup opening 182.7, popup key p95 116.0, split tab switch p95 59.9 ms, two streams 1.82% CPU | — | — |

**P-E — 100 create / run / close cycles** (`perf-scale.sh e`, 22:03; P-E needs no visible window): descendants 0 and zombies 0 after every cycle; descriptors 24 → 27, flat from cycle 10 to 100; threads 6–8; runtime runs / pids 0 / 0; objects of deleted cycles ≤ 1 (the latest), 0 settled; recording folders 0; footprint 34 → 52 at cycle 10, then 50–72 MB without a trend, 63.6 MB settled (phase 09: 69–77 MB from cycle 80) — no growth (A22).

## perf-smoke

Row added to `validation/perf-smoke.md`: yes — 2ceb89d, profile v2, 21:49, the Mac idle (no input for 7 minutes, load 3.0 at the start), window visible at the start and the end. Against the phase 10 row 498cc37 (same profile and screen): footprint 110.0 against 125.7 MB (−12%), CPU 9.54 against 10.08% (−5%), switch p95 28.3 against 43.0 ms (−34%), 5 busy agents 5.15 against 6.21% during, the large output recorded 3.17 s with 0 bytes lost; no regression, so no A/B was needed. RSS of the descendants 85.8 against 33.4 MB (reported, not judged): the same 30 fixture processes; the phase 15 code (24c3b6b) gave 82–84 MB in the A/B of the same evening and 32–33 MB an hour earlier, the phase 10 code 72–90 MB — the state of the Mac's memory, not the code.

## Code quality

`swift format lint`: no findings (T01, after 2ceb89d). New compiler warnings: none. Self-review of the phase diff: done for 11.0 and 11.5; the retain cycle of `RecordingSettings.onChange` capturing itself avoided (it reads the settings through the model).

## Manual checks

- M1 (the UI tests): run by the user, 36 of 36 passed (T14).
- M2 (the user's go, 2026-10-28 06:03–06:23): T15–T19; the incident of RISKS Q45 told to the user.

The rest pending. The user's checks (UI tests with Automation Mode, the Release app from Finder, the end-to-end scenario of 11.2, the soak, the working day) are listed in the handoff and are never marked done without the user's confirmation.

## Limitations

Filled in at the end of the phase.
