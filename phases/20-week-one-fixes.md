# Phase 20 — The first week's fixes

Effort: 2–4 days. Status — `../STATUS.md`. General workflow — `../START-HERE.md`.

## Goal

Fix the defects the user found after about a week of daily use of builds 5–7 (the user's list of 2026-11-05, F24–F36; this phase takes the defects F24, F25, F27, F30, F34, F35, phase 21 the new features). The user decided to fix the defects first, without new design, so a corrected build reaches daily use quickly.

## Dependencies

Hard: 11 (the beta accepted). Recommended after 12 is closed and before 21 and 18 (the user's order 12 → 20 → 21 → 18 → 19).

## Questions for the user before starting

1. F24: what exactly goes wrong with pin / unpin (the row does not move, the wrong row moves, the state is lost after a restart, a drag after a pin)? Ask for the steps; reproduce before fixing.
2. F27: from where the images come that do not paste (a screenshot's thumbnail, Finder's Copy of a file, Preview, a browser) and into which agent (Claude Code, Codex).

## The user's list (2026-11-05)

| ID | Request | Phase |
|---|---|---|
| F24 | Pin / unpin in the project list works badly; check whether tests cover it | 20 |
| F25 | At launch the project list does not show that a project has worktrees until the project is clicked (the check seems to run on the first click only); keep a project's worktrees expanded or collapsed across restarts | 20 |
| F26 | A play button left of a command Claude suggests as `! bash …`: a click types it into the prompt and runs it; long commands joined into one line | 21 |
| F27 | An image does not paste into the prompt as an image with Cmd+V (the user's examples: macOS screenshots with Russian-locale names — Cyrillic, spaces and an em dash, `<Screenshot> — 2026-11-05 <at> 13.45.55.png`) | 20 |
| F28 | The Attention island keeps the history of the push notifications, for example the last 20 | 21 |
| F29 | Session tabs grouped as in Chrome (a name, a color, a group's menu) | 21 |
| F30 | When an agent works long in the background, the project's working icon disappears | 20 |
| F31 | Open a Codex tab with `/permissions` → Full Access | 21 |
| F32 | View `.md` files in the editor | 21 |
| F33 | Search as in PhpStorm: Cmd+F in the file, Shift+Cmd+F in all files, Shift+Cmd+O by file name | 21 |
| F34 | One crash (2026-11-03, build 1.0.0 (5), the app in the background 31 h after launch) | 20 |
| F35 | A newly added project stays highlighted (active, blue) until the app is restarted | 20 |
| F36 | Larger agent icons in the session tabs | 21 |

## Inputs

- [UX.md](../UX.md), [DATA-MODEL.md](../DATA-MODEL.md), [CLI-INTEGRATION.md](../CLI-INTEGRATION.md), [SECURITY.md](../SECURITY.md)
- [TESTING.md](../TESTING.md), [PERFORMANCE.md](../PERFORMANCE.md), [BACKLOG.md](../BACKLOG.md), [RISKS.md](../RISKS.md)
- The crash report of F34: the user's file `/Users/macbook/Downloads/AIDESK-error.txt` (copy it to the phase's `raw/` outside Git; it already masks the user name)

## Steps

- **20.1** F24: the user's steps reproduced; the pin / unpin paths (the row's menu, the keyboard, drag and drop of phase 16, groups, Hide Until) covered by unit and UI tests that fail before the fix; fixed.
- **20.2** F25: every project's worktrees known at launch without a click — cheaply (no Git filters or hooks of the shown project, SECURITY.md SEC-01; a bounded cost with 20+ projects, measured), refreshed when they change; the expanded / collapsed state of a project's worktrees kept in the store (a migration if needed: say before the user's first launch what to copy, Q38).
- **20.3** F27: the cause found for each source the user named (raw image data, a file URL from Finder, names with spaces, Cyrillic, U+202F and other Unicode spaces); Cmd+V with an image ends as an attached image in Claude Code (`[Image #N]` in its prompt) and in Codex where Codex supports it — by the way each CLI expects it (its own clipboard read, or a quoted path to a file AIDesk writes into its own data folder with a cleanup rule). Text paste unchanged. Checked with the real CLIs without sending a request: the prompt shows the image, then it is cleared.
- **20.4** F30: reproduced with a fixture agent working for a long time while its project or the app is in the background (and across the Mac's sleep); the cause named (status timeouts, the hidden working ring after phase 11's F4, event loss); fixed with a test.
- **20.5** F34: the crash is AppKit's `_postWindowNeedsUpdateConstraints` exception from `NSHostingView.layout` → `invalidateSizeConstraintsIfNecessary` on the main thread (no AIDesk frame in the stack; the app in the background after a wake). Find the hosting views whose size feeds back into their own layout (`sizingOptions`, intrinsic sizes that change during layout, a changing text in a sized bar); a reproduction if one is found, otherwise the most likely views made safe with the reason; a test where possible. Recorded in RISKS if the cause stays unconfirmed.
- **20.6** F35: a newly added project's highlight follows the selection like every other row; a UI test.
- **20.7** Tests (unit, UI, the user's UI run with the Automation Mode approval), perf-smoke, a zip of the build for the user, documents (UX, USER-GUIDE, KNOWN-ISSUES), the report.

## Checks

- Each fix has a test that fails without it, or the reason why one is not possible.
- Launch time and idle CPU with 20+ projects not worse than the latest perf-smoke row (F25).
- Text paste, file drop and existing image paths unchanged (F27).
- The user's data and global CLI configuration untouched (SHA-256 before and after).

## Outputs

- The six fixes with their tests
- `validation/20-week-one-fixes.md` and the handoff; the zip for the user

## Completion criteria

- [ ] F24, F25, F27, F30, F35 fixed and looked at by the user in the build.
- [ ] F34: the cause found and fixed, or the most likely cause made safe and recorded with the evidence.
- [ ] No regression in perf-smoke; the user's checks marked done only with the user's confirmation.

## Out of scope

- The new features F26, F28, F29, F31, F32, F33, F36 (phase 21).
- A redesign of the project list beyond the fixes.
