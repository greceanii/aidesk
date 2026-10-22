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
| T11 | 15.12: `AIDESK_SNAPSHOT_DIR=validation/15-product-design/raw/after Scripts/test.sh snapshots` (0f04ba5); every board rendered again from `design/prototype/` (headless Chrome, both themes); `python3 design/scripts/compare.py after boards cards compare` | Every screen of the app next to its board in both themes; the differences listed | "8 tests in 1 suite passed"; 50 pictures, 50 pairs in `raw/compare/` (list below); differences below | PASS |
| T12 | 15.13: `Scripts/check.sh` on c791ad5 + the perf-smoke row; `python3 design/scripts/contrast.py --quiet` | Lint, Core, unit, Debug and Release pass; every named pair passes | Lint clean; core "286 tests in 51 suites passed"; app "241 tests in 36 suites passed"; Debug and Release "BUILD SUCCEEDED"; "contrast: 220 pairs in 2 themes, 0 failed" | PASS |
| T13 | 15.13: `Scripts/perf-smoke.sh --phase 15` (profile v2) interleaved with the phase 09 code 29d13b6 built separately (the Mac busy, load 5–16) | No regression above the `PERFORMANCE.md` threshold against the phase 09 v2 row; 10 theme switches with the live terminals leave no lasting CPU | Two valid runs per side (one more invalid, window covered): CPU +0…+6%, switch p95 −11…+6%, footprint in the same spread; theme switches 10.78% before / 10.73% after; row c791ad5 in `validation/perf-smoke.md` | PASS |
| T14 | 15.13: the UI tests of phases 02–09 in both themes (`Scripts/test.sh ui`, run by the user with the Automation Mode approval, 2026-10-22, on 7aa9316) | Pass with unchanged queries | "Executed 34 tests, with 0 failures (0 unexpected) in 650.674 seconds" (the light classes and their Dark subclasses). After the gate 3 changes: the user's run on 3dd1761 33 of 34 (the top bar drag, fixed in b3870dd, see the handoff); then on b3870dd "Executed 34 tests, with 0 failures (0 unexpected) in 653.815 seconds" (run in this session with the user's Automation Mode approval still on) | PASS |
| T15 | 15.13: the Release app from Finder, and gate 3 — the user compares it with the prototype in both themes | The user confirms, or each difference is fixed or accepted | Two rounds of the user's remarks fixed (worktree tree selection and switching, the worktree menu, hiding, the removal's progress, the terminal margin; handoff "Gate 3 review"); the Release app checked by the user ("1 проверил ок"); gate 3 confirmed on 2026-10-22, the seven differences of "15.12" accepted | PASS |
| T16 | 15.14: both artifacts published again from the repository and read back: the system (12 changed files, `design-system.json` last) and the prototype (the new board 6.5, its installed system copy copied server side, `canvas.json` last); `same_files.py` and `cmp` | The published files equal `design/` | System `1792680073-2e16`: before the publish the live `1792642630-690a` equal to the published state (83 / 83, no page edit), after it the 12 changed files equal; prototype `1792680104-734a`: "34 repository files, 34 published files, 0 differences", installed `bundle.css`, `bundle.js`, `tokens.json` and `tokens.css` equal | PASS |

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


## 15.12 The app against the prototype

Pictures (outside Git): the app `raw/after/` (25 states × light / dark), the boards `raw/boards/` (29 × 2, rendered from the frozen `design/prototype/`), the component cards `raw/cards/`, the pairs `raw/compare/` (app left, board right).

| App picture | Board |
|---|---|
| main, panels-hidden, minimum, split, split-minimum | 1.1 Main, 1.4 Panels hidden, 1.3 Minimum, 1.2 Split |
| popup-all, attention-popup, popup-search | 2.1 All 24, 2.2 ⌘K |
| attention | 3.1 Attention |
| history, history-ended-split, history-interrupted | 4.1 History, 4.2 Interrupted |
| files-editor, files-conflict, files-search | 5.3 Unsaved, 5.4 Conflict, 5.2 Find File |
| git-diff, git-grouped, git-no-repository, worktree-sheet | 6.1 Changes and diff, 6.1b Grouped, 6.2 No Git, 6.4 Worktree sheet |
| timeline, timeline-history | 7.1 Timeline, 7.2 Search and a note |
| no-project, problem-banner, settings | 8.3 First launch, 8.5 Store problem, 8.1 Settings |
| components | the StatusDot, AttentionBadge, Chip and Banner cards |

Boards without an app picture, compared by the user at gate 3 in the Release app (and 6.5 "Worktree menu", added at gate 3, with its native context menu): 1.5 "+ Session" menu, 3.2 notification, 4.3 Resume refused, 5.5 large file, 6.3 folder gone, 8.2 View → Appearance menu, 8.4 Quit dialog (native menus, alerts and notifications cannot be drawn by the snapshot set).

Found and fixed in this step:

- The popup's rows were two lines with "Session and environment"; now one line with the Session, Environment, State and Last activity columns of the board (`SessionRowContent`).
- The run banner's actions stood on its right; now under its facts, the main one first.
- The Changes tab of a folder without Git was a plain line and the panel shrank to its content; now the board's info banner, and the panel keeps its height.
- The empty project list said nothing; now "No projects yet.".
- **A defect from phase 06 that the pictures showed:** a newly shown file started with its first characters under the line numbers (the restored scroll origin ignored the ruler). Fixed in `CodeTextView`; `FilesTests.theTextStartsBesideTheLineNumbers` fails on the old code and passes on the fix.

Differences kept on purpose (for gate 3):

- The popup keeps its title row with Close and its footer with the count and the keys (UI tests read "N of M sessions"); the board shows the search, the filters and the columns only.
- Times: the app's short form ("Today, 14:21", "Started · Today, 08:20") with the exact time in the tooltip; the boards write "14:21", "Started 14:00".
- Settings keeps the app's longer explanations.
- First launch: the side panel stays (the phase 01 UI test reads the diagnostics there); the status bar says "Nothing running" where the board says "No sessions".
- At the minimum window the side panel is 256 pt (6 pt gaps), the board draws 260.
- Split: the second pane's header has its Close button and the picker as a chevron after the title; the board draws the picker as a field.
- Timeline: the side panel keeps its width (260 by default); the board draws it at 320.
- Native switches and buttons draw grey in the pictures because the snapshot window is not key; in the app they take the accent.
- The terminals show fixture output (`ansi-colors.sh`, `ticker.sh`), the boards an invented agent conversation.


## Final checks (15.14)

`Scripts/check.sh` on the final tree: lint clean, core "288 tests in 52 suites passed", app "245 tests in 36 suites passed", Debug and Release built; `python3 validation/validate_bundle.py`: no errors; `python3 design/scripts/contrast.py`: 220 pairs, 0 failed.

## Result

Phase 15 is DONE (2026-10-22). AIDesk has its own design system "Refined Islands" (`design/system/`, 94 colour tokens in two themes, 38 components) and a prototype of every screen (`design/prototype/`, 30 screen boards), both published as the user's private claude.ai artifacts and equal to the repository; the app follows them (`DesignTokens` from `tokens.json`, the restyled screens, the terminal's palette and font size setting), checked by the token and contrast tests, 50 app / board pairs, the UI tests in both themes, perf-smoke and the user's three gates. The review added functions the user asked for in this phase: the two-island left column, the worktree tree with its menu (new session, branch and worktree from a branch, hide, remove with `git worktree remove`), Changes grouped by directory, the terminal font size setting and margin.

Limitations: Codex does not follow a live theme switch until restarted (RISKS Q29, unchanged); a history shows its recording at the width it was printed at; eight boards (the "+ Session" and View menus, the notification, the Quit dialog, Resume refused, a large file, a gone worktree folder, the worktree menu) have no app picture and were compared by the user in the Release app.
