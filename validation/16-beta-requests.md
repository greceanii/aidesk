# Validation report 16 — the beta days' larger requests

Status: IN PROGRESS. Open: the drag UI test, the user's look at the built app.

Date / commit: 2026-10-30; phase start d1bc5f6 (branch `phase-16`); see `git log`.
Environment: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB, built-in Retina 120 Hz × 2, 3 screens; Xcode 26.3, Swift 6.2.4. Claude Code 2.1.314, Codex CLI 0.166.0.
Raw data: `validation/16-beta-requests/raw/` (the `vmmap` and `footprint` of the A/B).

## Checks

| ID | Check | Result | Status |
|---|---|---|---|
| 1 | `Scripts/check.sh`: lint, core, unit, Debug, Release (build 3) | Exit 0 | PASS |
| 2 | Project and tab order, hidden-until time survive a restart | `ProjectListTests.theOrderSurvivesARelaunch`, SQLite `theTabOrderOutlivesARestart`, `HideUntilTests` | PASS (store and model) |
| 3 | A hidden project's attention still reaches the user | `HideUntilAppTests` | PASS (model) |
| 4 | F10 sleeps until the next return, no polling, checked at launch, wake, clock change, timer | `HideUntilAppTests` on an injected clock | PASS |
| 5 | A real drag of a row and a tab | Not run: needs Automation Mode, or the user's hand | OPEN |
| 6 | F11 every size in the asset catalog | Release has `AppIcon.icns`; 256 and 16 px looked at | PASS; Dock and Finder OPEN |
| 7 | F12 the user's status line printed unchanged | `UsageTests` through the real `aidesk-hook`: colours, spaces, no last newline, stderr, exit code, the same input | PASS with a fixture command, and with the real CLI: the user's own `statusline-command.sh` printed its line in the AIDesk session (`ctx:4% \| 5h:28% 7d:78%`) |
| 8 | F12 only AIDesk's live runs report | `theLimitsReachTheBoardFromLiveSessionsOnly` | PASS |
| 9 | F12 values match the CLI's own | `Scripts/test.sh cli-usage`, 2026-10-30 21:00, the user's go, one short request per provider in the fixture folder. Table below | PASS |
| 10 | Global configs unchanged | After core, unit and snapshot tests: `~/.claude/settings.json`, `~/.codex/config.toml`, `~/.codex/hooks.json` the same. `~/.claude.json` changed: Claude Code writes it itself, this session runs in it, no CLI was started from AIDesk. Around the real run: the three the same; `~/.claude.json` e4c539d30336ef41 → 8f960e77a07d4479, the CLI's own file, which the user's and this session's Claude Code also write at any time, so this run cannot be told apart from them; AIDesk has no code that writes it. The CLIs wrote their own session files as usual | PASS, one file not attributable |
| 11 | Snapshots in both themes | `Scripts/test.sh snapshots`: 11 passed; `usage-*` looked at, one wrapped word fixed | PASS |
| 12 | Design: contrast, bundle, artifacts | 316 pairs 0 failed, no bundle errors. Before publishing: no page edits, comments none open. System `1793380807-53b8` read back the same (11 files compared). Prototype `1793380820-b277`: accepted by the service, not read back | PASS; prototype read-back OPEN |
| 13 | No new constant CPU while idle | Idle CPU 9.68% against 9.32% for the same 30-PTY profile without phase 16. No timer or poll when no report exists; with a report shown a `TimelineView(.everyMinute)` for the words about time | PASS, one wake a minute disclosed |

## F12 against the CLIs' own screens

Screens in `validation/16-beta-requests/raw/cli/` (outside Git: they hold the account's name). All at the same moment, 2026-10-30 21:00, Europe/Chisinau.

| Provider, window | AIDesk's report | The CLI's own | Same |
|---|---|---|---|
| Claude Code, 5 hours | 28%, resets 21:30 | the status line `5h:28%`; `/usage`'s reset for this window was scrolled off the saved screen | % yes, reset not compared |
| Claude Code, week | 78%, resets 3 Nov 00:00 | the status line `7d:78%`; `/usage` "78% of your weekly limit · resets Nov 3 at 12am" | yes |
| Codex, 5 hours | 0%, resets 31 Oct 02:00 | footer and `/status` "100% left (resets 02:00 on 31 Oct)" | yes |
| Codex, week | 13%, resets 4 Nov 09:34 | footer and `/status` "87% left (resets 09:34 on 4 Nov)" | yes |

Confirmed by the run: Codex's hook gives `transcript_path`; `rate_limits` of Claude Code's status-line input and Codex's `token_count` line have the fields assumed; hooks attached, no refused message.

## B02, the footprint: +22 MB against 2ceb89d

Interleaved A/B, profile v2, the same screen, the Mac busy with the user's work.

| Run | Footprint MB | Dirty malloc etc. at 50 s (vmmap) |
|---|---|---|
| 2ceb89d, 1 | 126.3 | total 123.0: `MALLOC_LARGE (empty)` 14.8 |
| 2ceb89d, 2 | 108.2 | total 107.0 |
| current bcd14f2, 1 | 116.4 | total 112.7; `footprint` a moment later 127 with IOSurface 43 against 28 |
| current bcd14f2, 2 | 116.8 | total 113.1 |

Further interleaved runs of f45cc08 (the app without phase 16's code) and of this code gave the same two states: about 116 MB and about 133 MB, in both.

**Cause named: the +22 MB of phase 11's row is not a constant offset.** About 15 MB is a chunk that a run has or has not, seen as one more window back buffer (2560 × 1520 × 4 = 15.5 MB, IOSurface 28 → 43 MB) or as a large freed malloc block kept by the allocator (`MALLOC_LARGE (empty)` 14.8 MB). The 2ceb89d row happened to be without it and the 7cf1c0a row with it. Which of the two a given run at 130+ MB had was not recorded for every run: the breakdown was taken once per A/B run, at 50 s.

The rest, about **+6 MB (+6%)** between 2ceb89d and now at the same state, is real growth: malloc nano +2.3, tiny +1.3, small +1.3, `VM_ALLOCATE` +1.2 MB. By `heap`: SwiftTerm's `CellArena` attribute caches +1.5 MB (60 instances, a newer engine), SwiftUI's graph and more views, among them about 100 more `_NSInheritedView` and 1100 more constraints. Phase 16's own share is about +3 MB. Within the 150 MB budget; nothing avoidable found, nothing changed.

## B02, the main-thread stalls

- The second day's log: 53 stalls over 100 ms in 63 808 ticks over 35 active samples, the worst repeatedly about 300 ms. `over100Ms` against the load r = −0.24, Git 0.12, agent events 0.16, live runs 0.07, the programs' CPU −0.58: **not starvation by a loaded Mac.** That log is from the second Mac (M1 Pro, macOS 26.7.1).
- This Mac's log today (read only): worst 449 ms at 15h, 8 over 100 ms, then 2–4 an hour.
- Time Profiler on a test instance, 230 s of perf-smoke's load (30 PTYs, 5 busy agents): the longest main-thread bursts are 83–97 ms, nearly all during the 10 theme switches, the session switches at 45–55 ms: **the fixtures do not reproduce the 300 ms.**

Time Profiler on the user's working AIDesk (the user's go, 2026-10-31 07:46–07:56, 600 s, 5 live runs, load about 4): 63.5 s of main-thread samples, 6 bursts of 60 ms or more, the longest 107 ms. The activity log of the same minutes: 1 stall over 100 ms (100.8 ms), the other worst values 61.8 and 55.7 ms.

- **The cluster at 480.7–482.1 s (66, 73, 107, 87, 71 ms):** 720 of 803 samples in `-[NSViewBackingLayer display]` → `_NSViewDrawRect`, with `CTLineCreateWithAttributedString` and `setAttributes:range:`: a view drawn line by line through CoreText on the main thread, driven by the display link. That is the shape of the visible terminal's repaint: the fixture trace, which has the symbols, shows the same path as `TerminalView.draw(_:)` → `drawTerminalContents` → `buildAttributedString` of SwiftTerm. The working app's own frames have no names (its binary was replaced by later builds while it ran), so this is an inference from the system frames.
- **The burst at 244 s (97 ms):** a mouse click: `sendEvent:` → `hitTest:`, then an update of the SwiftUI graph and a Core Animation commit.

**The cause as far as measured:** the stalls near 100 ms are the visible terminal's whole repaint on the main thread (SwiftTerm's drawing with CoreText) and SwiftUI's update after a click, neither of them load. **The 300 ms stalls of the beta days did not happen in these 10 minutes,** so they are not profiled, and this cause is not proven for them. No fix in this phase: the repaint is in the engine, a GPU renderer would be a change of its own, and the user does not feel these stalls ("smooth"). `BACKLOG.md` B02 stays open with what to do next.

## Perf-smoke

Row 6736d2d in `validation/perf-smoke.md`, the same screen as phase 11's last row. Against 7cf1c0a: footprint 135.2 against 132.1 MB (+2%), CPU 10.94 against 10.05% (+9%), **switch p95 49.3 against 29.6 ms (+66%, +19.7 ms): over the threshold, so analysed.** Interleaved with the code before this phase:

| Build | Runs (p95 ms / footprint MB) |
|---|---|
| f45cc08, no phase 16 code | 53.4 / 130.2; 33.7 / 116.0 |
| this code | 49.3 / 135.6; 47.7 / 134.2; 35.5 / 119.2 |
| this code without the drag modifiers | 45.0 / 135.7; 34.7 / 117.0 |
| this code without the Usage island | 57.4 / 133.5 |

Dropped: `nodrag` 109.8 (the window reported not visible, CPU 1.5%) and `pre` 52.3 (reported visible, but CPU 5.23% against about 9.5% in the others: presumably covered for part of the sample, not proven). The slow state belongs to the Mac's moment and to the footprint's 15 MB state, not to this phase; in the quiet stretch this phase costs about +2 ms of p95. Not a regression of this phase's code. The 29.6 ms of 7cf1c0a came with the Mac idle and was not reproduced with the Mac in use.

An oddity not explained: `terminalGrid` 98x41 instead of 105x41 in 3 of the first 4 A/B runs, in both builds.

## Test notes

Fixed: `PlainLinkClickTests` raced with tests holding the global `CommandKeyLinks` across an await; the suite is serialized. Seen once each, passing on rerun, unrelated, not fixed: `theTotalLimitRemovesTheOldestFinishedRecording`, `RuntimeTests.gracefulTimeoutIncludesTheKeyPresses`.
