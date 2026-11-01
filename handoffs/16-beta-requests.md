# Phase 16 handoff — the beta days' larger requests

Updated: 2026-10-30 (F12 checked against the real CLIs; waiting for the user: the profile's go, Automation Mode, the look)
Status: IN_PROGRESS
Phase file: [phases/16-beta-requests.md](../phases/16-beta-requests.md)
Phase start commit: d1bc5f6 (branch `phase-16`, created from `main` fast-forwarded to `origin/main` d1bc5f6: PR #17, phase 11 DONE, and PR #18, the plan of phases 16–19)
Last commit: see `git log`
Actual effort: sessions — 1, days — 1

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 16.1 | DONE | 8446b1a, 773203f, b182035; prototype `1793378035-2071`, system `1793378040-8d30` | Page "Requests · phase 16": 16 boards (F9 / F17 ×4, F10 ×3, F11 ×5, F12 ×4) and the proposed system cards `AppIcon`, `UsagePanel`, published and read back. The user chose **F11 B**, **F12 F** (after asking for more variants: D, E, F added) with the agents' colour logos and blue bars, orange from 80% and red from 95%, and **N1**. 21 boards. **Waits for the user:** a look at the board of F's 12 states |
| 16.2 | IN_PROGRESS | 9e8d59e; unit tests | F9, F17 built with the keyboard alternative. No schema migration (setting row, existing `sortOrder`), so nothing to copy (Q38). A real drag is not yet verified: The user's first run of `Scripts/test.sh ui` (2026-11-01, 38 tests, 3 failed): `ReorderUITests` in both themes showed no drag session at all (the recording: no drag image, no drop line), so **a standard button kept the mouse to itself and dragging did not start**. Fixed with `ReorderRowButtonStyle` on the project, repository, worktree and tab rows (these rows no longer dim while pressed). The second run (`ui-reorder`, 15:22): the row now lifts and follows the pointer, but no drop line and the image flies back: the drag type was not declared, so the drop was refused. Declared in `Config/AIDesk-Info.plist`, visibility `.all`, a unit test that it is declared. Third and fourth runs (`ui-reorder`, 15:28, 15:32): the project drag and the tab drag both work in both themes (the tab test first needed a window wide enough for three tabs). The restart part of the test was then corrected, it selects `ui-one` by hand; the order of the projects after a restart was seen in the recording. The test as a whole has not passed yet. Left: `Scripts/test.sh ui-reorder`, then all of `ui`; the user's look |
| 16.3 | IN_PROGRESS | 6c32463; `HideUntilTests`, `HideUntilAppTests` on an injected clock | Built. The submenu says "Now until …" instead of a checkmark, a small difference from the board. The native menus wait for the user's look |
| 16.4 | IN_PROGRESS | f92e139; Release has `AppIcon.icns`, 256 and 16 px looked at | Built, every size. The Dock and Finder wait for the user's look |
| 16.5 | IN_PROGRESS | bcd14f2 (app), a3119b8 (design: cards `UsagePanel`, `AgentLogos`, `DragReorder`, `HideUntil`, tokens); system `1793380807-53b8`, prototype `1793380820-b277`; core 364, unit 342, `usage-*` snapshots looked at | Built against fake input and the real `aidesk-hook`. Real CLIs, the user's go ("CLI да"): `Scripts/test.sh cli-usage` passed, values match the CLIs' own screens and the user's status line is printed (report). **Left:** the user's look |
| 16.6 | IN_PROGRESS | `validation/16-beta-requests.md` | Footprint: cause named, a ~15 MB chunk a run has or has not, plus ~6 MB of real growth; nothing avoidable, nothing changed. Stalls: not load. Profile of the user's working AIDesk (their go, 10 min): the ~100 ms ones are the visible terminal's repaint in the engine and SwiftUI's update after a click; **the 300 ms ones did not occur in the profile**, so they stay unproven. No fix; B02 stays open |
| 16.7 | IN_PROGRESS | check.sh green; perf-smoke row 6736d2d, analysed; report started; zip in Next actions | Prototype read back, same as `design/` (report, row 12). Left: `Scripts/test.sh ui` with Automation Mode, the user's look; DONE only after it |

## Environment

- Dirty files / changes by other authors: none (clean tree at d1bc5f6).
- macOS / CPU / RAM: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB.
- Xcode / Swift / SDK / scheme: Xcode 26.3 (17C529), Swift 6.2.4, SDK 26.2; project `app/AIDesk.xcodeproj`, scheme `AIDesk`.
- Engine / CLI versions: SwiftTerm 1.99.0 (2dad6a1); the CLIs are recorded when the real checks run (16.5).

## Decisions

The user's answers (2026-10-30), not to be asked again:

- **Question 3, F10, Hide Until…:** the times as in Slack: 30 minutes, 1 hour, 3 hours, tomorrow 9:00, Monday 9:00, Custom… with a date and a time.
- **A hidden project's waiting agent** reaches the user as usual: the Attention island and the notifications. Only the project's row is hidden; its sessions keep running.
- **Questions 1 and 2 (F11, F12, with the state "the provider has reported nothing yet"):** asked only after 16.1, with the links to both artifacts; the session stops until the user chooses. At least three icon directions in light and dark Dock / Finder; several layouts of the lower half of the side panel.
- **F12 sources:** only sessions AIDesk started: Claude Code's status line through `--settings`, with the user's own status line printed unchanged, and Codex's `rate_limits` events. No tokens read, no network, nothing written to `~/.claude` or `~/.codex`; SHA-256 of the global configs before and after; the values compared with what the CLI itself shows at the same moment.
- **Real CLIs:** at most one short paid request per provider, only in a fixture folder, the user told before the run.
- **F9 / F17:** a schema change is announced before the user's first launch, with what to copy (Q38). Tests never touch the user's data.
- **F10:** the timer sleeps until the nearest return, no polling; the time is checked at launch, after sleep and by the timer; tested on an injected clock.
- **Manual checks** (the choice on the prototypes, Automation Mode, the `.app` from Finder, the user's look at F9–F12 / F17 in the built app) are never marked done without the user's confirmation. DONE only after the user looked and confirmed.
- **Design:** the phase 15 design system; the repository is the source of truth; artifacts compared with `design/` before a change; the user's page edits in their own commit; never force. Push is the user's.

## Implemented

See the step table.

## Not implemented

See the step table.

## Checks

Report: `validation/16-beta-requests.md` (written at 16.7; evidence so far is in the step table).

16.1, the boards (`python3 design/scripts/requests.py`, 8446b1a):

- Rendered locally with headless Chrome through a stand-in of the canvas runtime (13 of the 16 boards looked at, some in both themes); defects found and fixed before publishing: the lifted row hid the drop line, the lifted tab hid its gap, "Claude Code" ran into the table's first column. The published pages themselves were not opened in the claude.ai viewer.
- `contrast.py`: 316 pairs in 2 themes, 0 failed (the tokens are unchanged). `validate_bundle.py`: no errors.
- Published with `publish_files` (patch, base versions named, no force) and read back by SHA-256: all 17 changed prototype files and all 5 changed system files equal the repository; the installed system copy unchanged.

16.1, after the user's answer (2026-10-30): F11 B; N1; for the layout "a couple more variants" with a photo of a small device as a rough guide: a large %, the window in a pill, a thick bar, "Resets in …". Boards `Request-Usage-D`, `-E`, `-F` and `-Figures` drawn after it. Its moving status line is deliberately not taken (constant load). Bars in the provider's colour until 80%; `mark-2` is close to amber, so "high" and "limit" are said in words too. Rendered locally in both themes; defects fixed: the source line clipped, the segmented control's selection invisible outside `.ad-native`. Published and read back: the 21 changed prototype files and the 3 changed system files equal the repository by SHA-256. The live prototype version had moved from the published `1793376999-e43a` to `1793377130-feee` without a change of content: all 71 boards and `canvas.json` equalled the repository before this publish.

16.1, the user's choice of F (2026-10-30): "F", "coloured logos of the agents", "the bar blue until the critical orange and red", "more states of this variant". The logos: `design/system/brand/agents/`, from `@lobehub/icons-static-svg` 1.101.0 (MIT); the marks belong to Anthropic and OpenAI, to be looked at again before any public distribution (phase 12). No script or link in the files. Board `Request-Usage-F-States`: 12 states in both themes, rendered locally and looked at. The words: "high" from 80%, "critical" from 95%, "limit" at 100%. Published from the committed files; the file counts grew as expected (81 and 90), the last hash read-back was for the versions before it.

Before any change of the design: both artifacts listed and every content file compared with `design/` by SHA-256: the prototype `1793365718-9d2e` 56 of 56 the same, the system `1793365712-face` 83 of 83 the same; no comments on the prototype. No page edit to take in.

16.5, findings:

- Global configs, first 16 hex of SHA-256 before F12 work and after the core, unit and snapshot tests: `~/.claude/settings.json` 737ffed598c56ce5, `~/.codex/config.toml` 5e69ab99d4e1eb26, `~/.codex/hooks.json` bfc538d6ce403cca, all unchanged. `~/.claude.json` went 1b80560eb0de50ab → 2735f68259135e4b: Claude Code rewrites it itself and this session runs in it; no real CLI was started from AIDesk, so that file gets a fresh baseline right before the real run.
- Decision: only the user's global status line runs in an AIDesk session. A project's `.claude/settings*.json` is a command of that repository and AIDesk cannot know whether the user trusted the folder (`CLI-INTEGRATION.md`, "Usage limits"). Worth a line in phase 17.
- Flaky tests: `PlainLinkClickTests.aProgramThatReportsTheMouseOwnsTheClick` raced with tests holding the global `CommandKeyLinks` across an await: the suite is now serialized. Seen once each, passing on rerun, not related to this phase, not fixed: `theTotalLimitRemovesTheOldestFinishedRecording`, `RuntimeTests.gracefulTimeoutIncludesTheKeyPresses`.

16.6, the log of the second beta day: 53 stalls over 100 ms in 63 808 ticks over 35 active samples, the worst repeatedly about 300 ms. Over 35 samples `over100Ms` has r = −0.24 with the load, 0.12 with Git commands, 0.16 with agent events, 0.07 with live runs, −0.58 with the programs' CPU: not starvation by load. That log's header says MacBookPro18,1, M1 Pro, macOS 26.7.1, not this Mac (Mac14,10, M2 Pro, 15.7.4).

## Running and manual checks

None confirmed yet by the user.

## Next actions

Waiting for the user:

1. All of `Scripts/test.sh ui` with Automation Mode (~12 minutes), which includes the corrected `ReorderUITests`.
2. Whether, in the real app, a window dragged by the top bar stays under the pointer. `testTheTopBarMovesAndZoomsTheWindow` fails with +85 to +90 against +60, and **also on d1bc5f6, before this phase (+87)**, so this phase did not cause it; `WindowChrome.swift` is unchanged since 2026-10-15 and the test passed in phase 11's last full run. The recording shows the window running ahead of the pointer. If the user sees it too it is a real bug, to go to `BACKLOG.md`; if not, the synthesized drag is the cause and the test's assertion is revisited with the user's answer.
3. The look at `app/build/AIDesk-beta-0a2ad8f.zip`, SHA-256 `08dd5997982f30b3767c1fefc4bd8a9f72ab59f767a7409c5fe222380bc5ebe5`, build 1.0.0 (4): the icon, F9, F17, F10, F12. No schema migration, nothing to copy first (Q38). The older zip has the drag bug.

Then: STATUS.md DONE, this handoff's completion, the final commit `Phase 16: <result>`. Next ready phase: 17.

## Completion criteria

- [ ] The user's choices from the prototypes built and looked at by the user.
- [ ] `../ACCEPTANCE.md` rows unchanged or extended with the user's agreement.
