# Phase 16 handoff — the beta days' larger requests

Updated: 2026-10-30 (16.1: F11 B, F12 F with logos and blue bars, N1 chosen; the board of F's states published for the user to look at)
Status: IN_PROGRESS
Phase file: [phases/16-beta-requests.md](../phases/16-beta-requests.md)
Phase start commit: d1bc5f6 (branch `phase-16`, created from `main` fast-forwarded to `origin/main` d1bc5f6: PR #17, phase 11 DONE, and PR #18, the plan of phases 16–19)
Last commit: see `git log`
Actual effort: sessions — 1, days — 1

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 16.1 | IN_PROGRESS | 8446b1a, 773203f, b182035; prototype `1793378035-2071`, system `1793378040-8d30` | Page "Requests · phase 16": 16 boards (F9 / F17 ×4, F10 ×3, F11 ×5, F12 ×4) and the proposed system cards `AppIcon`, `UsagePanel`, published and read back. The user chose **F11 B**, **F12 F** (after asking for more variants: D, E, F added) with the agents' colour logos and blue bars, orange from 80% and red from 95%, and **N1**. 21 boards. **Waits for the user:** a look at the board of F's 12 states |
| 16.2 | TODO | | F9 project order, F17 tab order; say what to copy before the first launch if the schema changes (Q38) |
| 16.3 | TODO | | F10 Hide Until… |
| 16.4 | TODO | | F11 the chosen icon, after the user's choice |
| 16.5 | TODO | | F12 usage, after the user's choice; real CLIs only with the user told first |
| 16.6 | TODO | | B02: main-thread stalls under load, footprint +22 MB A/B against 2ceb89d |
| 16.7 | TODO | | Tests, perf-smoke, documents, report; the user's look at F9–F12 / F17 in the built app; DONE only after it |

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

## Running and manual checks

None yet.

## Next actions

The session stopped for the user's look at `Request-Usage-F-States`. Chosen: F11 B; F12 F with the logos and blue bars; N1. Then 16.2 (F9, F17), 16.3 (F10), 16.4 (F11), 16.5 (F12), 16.6 (B02), 16.7. Before `16.5`'s real CLIs and before a build that migrates the database, tell the user first.

## Completion criteria

- [ ] The user's choices from the prototypes built and looked at by the user.
- [ ] `../ACCEPTANCE.md` rows unchanged or extended with the user's agreement.
