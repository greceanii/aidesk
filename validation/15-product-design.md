# Validation report 15 — product design: own design system, prototype and redesign

Date / commit: started 2026-10-21; phase start 29d13b6 (branch `phase-15` from `main` fast-forwarded to `origin/main`), see `git log`.
Environment: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB, one screen (built-in Retina 120 Hz × 2); Xcode 26.3 (17C529), SDK 26.2, Swift 6.2.4, swift-format 6.2.3.
claude.ai artifact types: Design System release `1792603300-3b3a`, Design release `1792603281-0088` (handoff, "Artifact types read").
Raw data: `validation/15-product-design/raw/` (outside Git): the "before" pictures (`before/`), the comparison pairs (`compare/`), CLI pictures and measurements.

| ID | Command / steps | Expected result | Actual result | Status |
|---|---|---|---|---|
| T01 | 15.1: `Artifact list scope:"types"`; `read` of both types' `SKILL.md` and references; `read` of the AI Mail system and canvas files (data only) | The tool works with the user's account; the file layout of both types recorded | Both types listed and read; AI Mail read without writing or commenting; layout in the handoff | PASS |
| T02 | 15.2: `AIDESK_SNAPSHOT_DIR=validation/15-product-design/raw/before Scripts/test.sh snapshots` on 29d13b6 (+ the directory option) | The "before" set of the current app in both themes | "Test run with 7 tests in 1 suite passed after 97.586 seconds"; 38 pictures (19 states × light / dark), listed below | PASS |
| T03 | 15.3: `python3 design/scripts/directions.py`; local render of the three boards with headless Chrome (own files, before publishing); create the private Design artifact "AIDesk — prototype" and publish `design/prototype/` (version `1792610432-deeb`); read back and `same_files.py` | Three directions, each in both themes, with fixture data only; the published files equal the repository | Boards render (JetBrains Mono's ligatures turned off in C after the look); `4 repository files, 4 published files, 0 differences` | PASS |
| T04 | 15.4: `python3 design/scripts/contrast.py`; previews of the 36 components and the cover rendered locally in both themes (headless Chrome, `tokens_css.py` + the bundle + React 18.3.1); create the private Design System artifact "AIDesk", publish `design/system/` (version `1792638395-62c3`), read back, `same_files.py` | Every pair the notes name passes in both themes; every preview renders; published files equal the repository | `contrast: 220 pairs in 2 themes, 0 failed, 0 unknown grounds`; 72 previews + cover rendered (one defect fixed before publishing: rows of buttons shrank to their content); `79 repository files, 79 published files, 0 differences` | PASS |
| T05 | 15.5: `python3 design/scripts/prototype.py`; every board rendered locally in both themes (headless Chrome with a small stand-in of the canvas runtime for `x-import` and `{{holes}}`, the bundle and React 18.3.1); publish `design/prototype/` with the system installed (`ds/aidesk`: `tokens.json`, `bundle.css`, `bundle.js` copied server side from the system, `tokens.css` from `tokens_css.py`); read back; `same_files.py`; the installed copy compared with `design/system/` | Every screen and state of phases 03–09 on a board in both themes, built from the system's components, fixture data only; published files equal the repository | 28 boards × 2 themes rendered (found and fixed before publishing: React nodes cannot pass through `x-import` attributes → data props); `32 repository files, 32 published files, 0 differences`; the four installed files equal | PASS |
| T06 | 15.7: the user's gate 2 answers recorded; documents rewritten | ADR-012 has the date and both versions; `DESIGN-SYSTEM.md` holds no values | Frozen 2026-10-22: system `1792642630-690a`, prototype `1792642082-6c5e`; 51776ed | PASS |
| T07 | 15.8: `Scripts/test.sh unit` with the new `DesignTokensTests` (`tokens.json` copied into the test bundle) | Every token of `tokens.json` equals `DesignTokens` in both appearances; the 110 named pairs pass the thresholds of `contrast.py` | Passed (a83e4bf); first run found three test mistakes of mine (6 pt gaps at the minimum window, the opacity as a string, a wrong reference ratio), fixed | PASS |
| T08 | 15.9–15.11: `Scripts/lint.sh`, `Scripts/test.sh core unit` after the left column, the worktree tree, Changes grouping and the font size (f85f174) | Everything passes | Lint clean; core "286 tests in 51 suites passed"; app "238 tests in 35 suites passed" | PASS |
| T09 | Mutation check of the font change: `TerminalFontSetting.change` replaced by SwiftTerm's plain `font =`, `aFontChangeKeepsApplicationCursorKeys` run | The test fails on the plain setter (soft reset) | Failed on the mutant (Up arrived without `ESC O A`), passes on the real code | PASS |
| T10 | 15.11: `Scripts/test.sh cli-look` (Claude Code 2.1.308, Codex 0.163.0) in `/private/tmp/aidesk-fixtures/phase-00/proj-a`; no prompt sent; `shasum -a 256` of `~/.claude/settings.json`, `~/.codex/config.toml`, `~/.codex/hooks.json`, `~/.zshrc`, `~/.zprofile`, `~/.gitconfig` before / after | Readable in the theme a CLI starts in; the font size change keeps the process, the draft and the keyboard protocol; configs unchanged | "1 test … passed" (4 cases); numbers below; `raw/config-checksums-before.txt` = `-after.txt` | PASS |

## 15.2 Inventory and the "before" set

`design/INVENTORY.md` lists the screens and states of phases 03–09, the components with their Swift types and the tokens with the files that use them.

The "before" pictures (`raw/before/<name>-light.png`, `<name>-dark.png`, 2560 × 1520 px at 2× for the window ones): `main`, `minimum`, `split`, `split-minimum`, `popup-all`, `popup-search`, `attention`, `attention-popup`, `history`, `history-ended-split`, `history-interrupted`, `files-editor`, `files-conflict`, `files-search`, `git-diff`, `timeline`, `timeline-history`, `no-project`, `problem-banner`.

States of phases 04–08 the snapshot set does not draw (they exist in the app, the prototype draws them in 15.5): the "+ Session" menu with worktrees, the worktree sheet, the Changes tab, a folder without Git / gone, the timeline's details and note composer, Settings, the Quit dialog, the macOS notification.

## 15.3 Directions

`design/scripts/directions.py` prints the numbers the canvas notes quote (WCAG 2, `contrast.py`):

| Direction | Light | Dark |
|---|---|---|
| A · Refined Islands | island / frame 1.23:1; text 17.8 / 7.6 / 5.8:1 on islands, ≥ 4.7:1 on the frame; agent dots ≥ 3.5:1; terminal 21.0:1 | 1.21:1; 13.1 / 7.3 / 6.2:1, ≥ 5.1:1; ≥ 4.5:1; 9.5:1 |
| B · Graphite | 1.23:1; 18.7 / 8.1 / 5.7:1, ≥ 4.6:1; ≥ 3.8:1; 18.7:1 | 1.19:1; 15.2 / 8.0 / 5.9:1, ≥ 5.0:1; ≥ 4.7:1; 13.4:1 |
| C · Studio | 1.23:1; 17.0 / 7.8 / 6.0:1, ≥ 4.9:1; ≥ 3.6:1; 15.9:1 | 1.21:1; 14.1 / 7.8 / 6.0:1, ≥ 4.9:1; ≥ 5.0:1; 12.1:1 |

The phase 14 Islands values for comparison: island / frame 1.20:1 light, 1.18:1 dark; its dark `textSecondary` 3.9:1 on islands. In every direction the third text level on a selected row in the dark theme is below 4.5:1 (4.0–4.1:1), so a selected row draws its secondary text in the second level.

## 15.5 Prototype boards

| Group | Boards |
|---|---|
| 1 · Window | Main (a talking agent, attention banner), Split (right pane focused, picker), Minimum 1000 × 680, Panels hidden |
| 2 · Popups | All 24 (⌘E), Search projects and sessions (⌘K, a note match), + Session menu with worktrees (a missing one off) |
| 3 · Attention | Section with four reasons, error banner, tab rings, badges in four kinds; macOS notification over an inactive window |
| 4 · History and resume | History of an earlier run, interrupted run beside a resumed one, resume refused |
| 5 · Files | Tree and read-only editor, Find File, editing · unsaved, conflict on disk, large file without highlighting |
| 6 · Git | Changes groups and a diff, no Git, a worktree whose folder is gone, worktree chip and New Session in Worktree… with a failing check |
| 7 · Timeline | Summary, day heading, rows with source and reliability, a late report, a note, details, task time; search and the note composer |
| 8 · The rest | Settings, View → Appearance, first launch, Quit with live runs, a store problem in the sidebar |

States the snapshot set of the app does not draw yet (they will be added for 15.12): the "+ Session" menu, the worktree sheet, the Changes tab, no Git / folder gone, the timeline's note composer, Settings, the Quit dialog, the notification, the Appearance menu.

## 15.6 Review

Round 1 (2026-10-22): the user's comment on the system — the left column split into the projects island and an Attention island. Checks: `contrast.py` 220 pairs pass; the six affected boards rendered locally in both themes; system `1792639779-5000` and prototype `1792639807-c7bd` read back: changed system files equal by SHA-256, `32 repository files, 32 published files, 0 differences`, the installed copy equal.

Freeze candidate (2026-10-22): the system's page edits `681d`, `4b3a`, `ee9f` taken into the repository; the prototype's boards brought to them (29 boards); full read-back of both artifacts: `83 repository files, 83 published files, 0 differences` (system `1792642054-4ce8`), `33 repository files, 33 published files, 0 differences` (prototype `1792642082-6c5e`), the installed copy equal; `contrast.py` 220 / 220.


## 15.11 The real CLIs in the design system's terminal

`Scripts/test.sh cli-look` (`RealCLILookTests`), each case: the CLI with the app's launch profile in the fixture project, a 1100 × 700 window (120 × 40 at 12 pt), started in one theme, a draft typed into its prompt and never sent (no model request), the other theme installed live, then the font size set to 15. Pictures and per-picture measurements: `raw/cli/` (outside Git). The measurement is phase 14's (now with the terminal's own font for the cell width).

| CLI | Started in | Started | Draft | After the live switch | At 15 pt |
|---|---|---|---|---|---|
| Claude Code 2.1.308 | light | 1.3% below 3:1 | 1.2% | to dark: 1.0% | 0.4% |
| Claude Code 2.1.308 | dark | 0.7% | 0.7% | to light: 0.7% | 0.4% |
| Codex 0.163.0 | light | 53.6% (the animated start logo) | 1.4% | to dark: 28.2% | 29.0% |
| Codex 0.163.0 | dark | 54.9% (start logo) | 0.9% | to light: 64.7% | 62.4% |

- As in phase 14: Claude Code follows a live switch; Codex keeps the blocks it drew for the start theme (RISKS Q29), readable again once restarted in the shown theme. The new palette (direction A changed only the UI colours; the terminal keeps the IDE's Reworked palette, background equal to the island) changes nothing here.
- The cells below 3:1 for Claude Code are its logo edges and its dim hints (`text below 4.5:1` is 37–55%: Claude Code draws its secondary text dim on purpose).
- At 15 pt both CLIs redrew for the smaller grid, kept the draft and their keyboard protocol (kitty flags 5 / 7), with the same process.
