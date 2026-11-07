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
| 21.1 Prototypes of the seven features, both artifacts republished | DONE | 9acae04 (boards, `features.py`, `render.py`), 559dc06 (search tokens), this step's commit (the choices); prototype 1793947874-35f5, system 1793947293-16c2, every sent file equal to `design/` by SHA-256 | Both artifacts equal to `design/` before the change, no page edits to take in. The user chose on 2026-11-06 (see Decisions); F28 is the user's own variant, drawn on its board |
| 21.2 F36 agent icons, F31 Codex Full Access | DONE | c87f9c7 (the models and setting rows of groups, notices, Markdown modes, Full Access), 7b01a86 (F36 logos, F31) | `FullAccessTests`, `LaunchProfileResolverTests.fullAccessIsCodexsPresetForThatLaunchOnly`, `TabGroupsTests`, `NotificationHistoryTests`, the store's restart test; SECURITY.md and CLI-INTEGRATION.md rows for F31. The user's look at the build: in 21.8 |
| 21.3 F26 run a suggested command | DONE | this step's commit; `SuggestedCommandsTests` (core, 7), `SuggestedCommandTests` (app, 7, on the real output of both CLIs) | One short paid request each to Claude Code 2.1.319 and Codex 0.166.0 in `/private/tmp/aidesk-fixtures/phase-00/proj-a` (approved), plus one `!ls -la` run in each CLI's shell mode — **corrected in 21.8:** Claude Code answered that run's output in a model turn of its own (a second short request; seen only when 21.3's recording was rendered in 21.8), Codex did not; the global CLI configs' SHA-256 equal before and after (`validation/21-week-one-features/raw/config-checksums-*.txt`, not in Git). SECURITY.md row. The click on a real CLI: in the user's look in 21.8 |
| 21.4 F28 notification history | DONE | this step's commit; `NotificationHistoryAppTests` (2), `AttentionTests.aWaitingSessionElsewhereIsBadgedNotifiedAndJumpedTo` (the real hook path records what was posted), `NotificationHistoryTests` (core) | The popup's look: in the user's look in 21.8 |
| 21.5 F29 tab groups | DONE | this step's commit; `TabGroupAppTests` (3), `TabGroupsTests` (core, 12) | ⌥⇧⌘G instead of the board's ⇧⌘G (see Decisions). The look and the drag with the mouse: in the user's look in 21.8 |
| 21.6 F32 Markdown preview | DONE | this step's commit; `MarkdownTests` (core, 5), `MarkdownAppTests` (2), `DesignTokensTests` (the new type styles) | Type styles `markdown-h1/h2/h3` added to `tokens.json` (to republish in 21.8). Not done: the preview following the editor's scroll in Split (see Not implemented). The look: in the user's look in 21.8 |
| 21.7 F33 search | DONE | this step's commit; `TextFindTests` (core, 3), `FindAppTests` (app, 3: the find bar and the Edit menu's items on a hosted text view, the menus without a shortcut on two items, Find in Files' skips, cancel and open at the line, the two popups one at a time); `FilesTests`, `AutosaveTests`, `MarkdownAppTests`, `FileMenuTests`, `PopupSizingTests` green | The app's Edit menu had no Find items at all (a hosted test's dump of `NSApp.mainMenu`): Cmd+F did nothing in the editor or a terminal before. Find in Files on a large fixture: measured in 21.8. The look: in the user's look in 21.8 |
| 21.8 Tests, perf-smoke, documents, zip, report | IN_PROGRESS: waiting for the user | 081acce (documents, snapshots), 8394da6 (perf-files), 49e7674 (version 1.1.0 (9), perf-smoke row); `check.sh` PASS (core 425, unit 391); perf-smoke A/B against c80a020: no regression (row recorded); Find in Files on 58 005 files; zip `app/build/AIDesk-beta-49e7674.zip`; [report](../validation/21-week-one-features.md) | The user's UI run: 35 of 41, the 6 failures in RISKS Q50's classes (drags, the sessions popup's keyboard focus), as on `origin/main` in phase 20. The user's look at 49e7674: ⌥⇧⌘G and ⌘P / ⇧⌘O confirmed; F26 not accepted (▶ on a recap's `!222`, "did not switch to its shell mode" with a path) — fixed in 6e3e7c2 and 9168bd3 (the hint "! for shell mode" below the input, found in a live check on both CLIs with the user's leave for paid requests: Claude one model turn, Codex none), build 10 at the user's request in 78ddb70. The user's look at build 10: F29's panel ring stayed on the old colour, and the groups to look as Chrome's — fixed in 353d396 (build 11; new token `tab-group-chip-text`; the design system artifact still to republish: the artifact tools stopped working in this session), zip `app/build/AIDesk-beta-353d396.zip`. Left: F26 and F29 again and the look at build 1.1.0 (11) by USER-GUIDE "The check of build 11"; the artifact |

## Environment

- Dirty files / changes by other authors: none at the start. `main` was already equal to `origin/main` c80a020 after `git fetch`; branch `phase-21` made from it. `phase-12` untouched.
- macOS / CPU / RAM: macOS 27.2 (26B123), Apple M2 Pro, 32 GB.
- Xcode / Swift / SDK / scheme: Xcode 27.2 (27B52), Apple Swift 6.4.2, MacOSX SDK 27.2, `swift format` 6.4.4; scheme `AIDesk`.
- Engine / CLI versions: SwiftTerm 1.99.0 (2dad6a1); Claude Code 2.1.319, Codex CLI 0.166.0 (`--version`, 2026-11-06).

## Implemented

- `TimelineTests.theSameMomentInTwoZones`: macOS 27.2 formats a zero offset with `localizedGMT(.short)` as "GMT+0" (every locale tried: en_GB, en_US, ru_RU; "GMT" up to macOS 26). The app keeps the system's words; the test accepts both.

- F36: the agents' colour logos at 14 pt (`AgentMark`) in tabs, the session list and wherever a tab's mark is shown; the shell keeps `$` at 15 pt (tokens `agent-logo-size`, `shellMark`).
- F31: "Codex — Full Access" in "+ Session" (the shared folder and each worktree): `--sandbox danger-full-access --ask-for-approval never` for that tab's runs only, kept across restarts (setting row `fullAccessSessions`); the amber shield after the tab's mark, the pane header's warning chip.
- F26: an agent session's output also goes to a second, unseen SwiftTerm `Terminal` (`ShadowScreen`, 300 lines), because SwiftTerm 1.99.0 shows the view's cell colours to no one. At most every 0.3 s while output comes, and once after it stops, `SuggestedCommandScanner` finds the runs of one non-default colour starting with `!` (`SuggestedCommands.find`: the agent's wrap and a `\` continuation joined, controls dropped, the cursor's own line skipped) and places them on the shown rows by their text. The pane draws a 16 pt ▶ at the left of each first row (`SuggestedCommandButtons`); hover shows the command or "Not now" with the reason. The click (`SuggestedCommandRun`): nothing if the prompt is already in shell mode; types the text as keys; Return (kitty-encoded when the agent asked for all keys) only after the shell mode shows within 1.5 s — the hint, or the input starting with `!` in the prompt's column and holding exactly the typed command — and once more if the input still holds it 0.5 s later; otherwise the typed text is deleted again. A `!` word inside text of its own colour (Claude Code's recap), `!` with a number and anything at or below the input row (Claude Code's pink hint "! for shell mode") are not commands (fixed in 21.8 after the user's look). An idle session parses nothing, so no idle CPU.
- F28: every posted notification is also recorded (`AppModel.remember`: its title, the session's and the project's names, the time, the session; nothing else) in `NotificationHistory`, saved in the `notificationHistory` row. The `clock.arrow.circlepath` button right after "Attention" and its count (the count only while something needs you) opens an Islands popup: the last 20, newest first, each row the session's name, its time, "project · why" and "· closed" for a closed or deleted session; a click opens the session (a closed tab comes back), Clear History empties the list without asking; "No notifications yet" when empty.

- F29: `AppModel.tabGroupsByProject` over `TabGrouping`; `tabs(of:)` keeps a group's tabs together, so Cmd+1…9, Show Next Tab and Move Tab follow the strip. The strip draws each group's chip (a square of its colour, the name; collapsed, the count and the dot of the most urgent session in the Attention queue, the tooltip listing the tabs) and a 2 pt line of its colour under the chip and its tabs. A click on the chip collapses or expands it; collapsing the group of the active tab shows the nearest tab outside it; choosing a tab of a collapsed group expands it. A right click opens the panel: the name (focused, Return keeps it), the nine colours, New Session in ▸ Shell / Claude Code / Codex, Collapse Group (⌥⌘G), Ungroup, Close Group…. The tab's menu: Add Tab to Group ▸ New Group (⌥⇧⌘G, "Group N" in the next colour, its panel open) / the project's groups, Remove from Group. Dragging: phase 16's drag through `TabGrouping.drop` (inside a group joins it, outside leaves it), a drop onto a collapsed chip joins at its end. Close Group…: ended sessions go to History at once; with some running, "Close the group “API”?" with "2 sessions in API run. Closing stops them and moves them to History." Session menu: Add Tab to New Group, Collapse / Expand Group. Saved in the `tabGroups` row with closed tabs kept in their group; a deleted session leaves it.

- F32: a Code / Split / Preview segmented control in the editor's path bar for `.md`, `.markdown`, `.mdown`, `.mkd`; Split on a file's first open; the mode per file (`markdownModes` row). The preview (`MarkdownPreview`) draws headings (type styles `markdown-h1/h2/h3`), paragraphs with emphasis, code and links, bulleted, numbered and task lists with nesting, quotes, fenced code, tables, rules and images on a line of their own; parsed off the main thread 250 ms after the last edit. Links: http(s) to the browser on a click, project files to the editor, the rest refused with the reason in a chip. Images: project bitmaps only; a remote one is a box naming the host, never fetched.

- F33: Edit → Find (Find… ⌘F, Find in Files… ⇧⌘F, Find Next ⌘G, Find Previous ⇧⌘G, Use Selection for Find) sends AppKit's text finder action along the focused window's responder chain (`FindMenu`). The editor's text (`EditorTextView`, AppKit's find bar and panel off) opens the file's own find bar (`EditorFindBar` under the path bar): the field (a one-line selection becomes its text), Aa / W / .*, "2 of 4" ("No matches", "Invalid pattern" in the error colour with the reason in its tooltip), ↑ / ↓ buttons, Done; ↩ / ⌘G next, ⇧↩ / ⇧⌘G previous, wrapping; Esc or Done closes it and gives the focus back to the text. Matches (`TextFind`, at most 10 000) are found off the main thread 80 ms after the query or the text changes, only while the bar is shown, and drawn as temporary background attributes (`searchMatch`, the current one `searchMatchCurrent` underlined in `searchMatchBorder`); a new query selects its first match from the caret and scrolls it to the middle. A focused terminal gets SwiftTerm 1.99.0's own find bar from the same items. Find in Files (⇧⌘F, `FindInFilesPopup`, 900 × 540 under the top bar): the scope "project · environment · folder", the field and Aa / W / .*, "23 matches in 6 files" ("The first 2000 matches…" at the limit), the results by file (name, folder, count; the line's number and text with the matches marked, indent trimmed) and on the right the selected line with seven lines around it read from disk off the main thread; the footer "vendor, node_modules and ignored files skipped" with the counts of large, binary and unreadable files, "↩ Open in Editor · ⌘↩ Keep Open · Esc closes". The engine (`FileContentSearch`) runs 250 ms after the last change in a detached task that the next query cancels; it walks the folder without following links, skips `GeneratedFolders` and what the `.gitignore` files met on the way ignore (read by AIDesk, no Git run), files over 10 MB and files with a NUL in the first 8000 bytes, and stops at 2000 matches. A click or ↩ opens the file with the first match of the line selected, scrolled to the middle and focused; ⌘-click or ⌘↩ keeps the popup. Reopened, it searches again (the files may have changed). Go to File (⇧⌘O, `GoToFilePopup`): Find File's name search in a popup over the window, sharing the side panel's index and query; ⌘P stays the side panel's field.

## Not implemented

See the step table.

- F33: no replace (out of scope). The terminal's find bar is SwiftTerm's own AppKit bar, not drawn on the design system. A Markdown file in Preview opened from Find in Files shows the preview; the line is selected when the user switches to Code or Split.
- F32: in Split the preview does not follow the editor's scroll yet (the board's note); each pane scrolls on its own. The blocks keep their source line (`MarkdownBlockAt.line`) for it.

## Decisions

The user's decisions of 2026-11-05 (the phase file and the start message of 2026-11-06), not asked again:

- F31: a separate item "Codex — Full Access" in "+ Session", for that tab only, the tab marked; Codex otherwise starts as before; no project setting, nothing for Claude. The exact flags from the installed Codex's help; never `--dangerously-bypass-hook-trust`.
- F32: as in PhpStorm — Code / Split / Preview for `.md`; no remote resource loaded on its own.
- F29: groups as in Chrome without "move the group to a new window": a name and nine colours; collapse and expand; add and remove a tab, also by dragging; ungroup; close the group with the usual confirmation of closing sessions; kept across restarts; a collapsed group shows that an agent in it waits.
- F28 (the plan's defaults): the last 20 notifications, kept across restarts; a click opens the session; a clear action; only what the notification itself showed.
- F26 (the plan's defaults): the button acts only on the user's click and only while the agent waits for input; the command joined into one line, control characters dropped, shown in full before the click.
- F33 (the plan's defaults): Cmd+F in the open file; Shift+Cmd+F in all files, a click opens the file at the line; Shift+Cmd+O goes to a file by name (Cmd+P stays). No replace.
- The user's choices from the boards (2026-11-06):
  - F36: B, the colour logos at 14 pt; the shell keeps `$` at 15 pt.
  - F31: A, an amber `exclamationmark.shield` after the agent's mark, with a tooltip; the pane header's "Full Access · no sandbox, no approvals".
  - F26: A, a ▶ button left of the suggested command's line; its hover shows the joined command; off while the agent works or waits for a permission, the tooltip says why.
  - F28: the user's own variant (not A, B or C): a history button (`clock.arrow.circlepath`) right after "Attention" and its count; a click opens the last 20 as a popup with Clear History; Esc or a click outside closes it.
  - F29: A, a chip with a colour square and the name, a 2 pt line of the group's colour under its tabs.
  - F32: A, Code / Split / Preview as a switch in the editor's path bar; Split on a file's first open; the mode kept per file.
  - F33: A, Find in Files as a popup over the window; Cmd+F in the file and Shift+Cmd+O go to file as drawn.
- F33: Go to File is a popup on ⇧⌘O only; ⌘P stays the side panel's Find File (the user's "Cmd+P stays"), though the board's subtitle read "⇧⌘O or ⌘P". Use Selection for Find has no shortcut: ⌘E is Show All Sessions (03.6). To confirm in the user's look.
- F29's New Group shortcut is ⌥⇧⌘G, not the board's ⇧⌘G: the F33 board (also chosen) gives ⇧⌘G to Find Previous in the find bar, as every Mac editor does; one key cannot do both. Collapse / Expand Group stays ⌥⌘G. Said to the user in the step's report.
- 21.1: prototypes of all seven features in both themes on the phase 15 design system; F36 with two or three icon sizes; both artifacts republished (ADR-012: compared with `design/`, the user's page edits taken in their own commit, never force); links given and the session stops until the user chooses; what does not depend on the choice (the group model, the notification store, the background search) may go on meanwhile.
- The version: 1.1.0 (9), not 1.0.0 (9) — the user's request of 2026-11-06 in 21.8 (`MARKETING_VERSION` of all six configurations; BUILD.md, USER-GUIDE). Build 10 after the F26 fixes — the user's request of 2026-11-07, so the zip to look at is told apart from 9 in About.
- A schema change: before the user's first launch, say what to copy (Q38). Tests never touch the user's data.
- Real CLIs for F26 and F31 are paid: at most one short request per provider, in a fixture folder, announced first; SHA-256 of the global CLI configs before and after.
- perf-smoke on the same main screen as phase 20's last row; an interleaved A/B if the Mac is busy; Find in Files measured on a large fixture; no new constant idle CPU.
- Manual checks (the prototype choice, the Automation Mode approval, the launch from Finder, the user's look at the build) marked done only with the user's confirmation. DONE only after the user looked at the features in the build.

## Checks

`Scripts/check.sh` PASS at 49e7674's tree (lint, core 425, unit 391, Debug and Release without compiler warnings); perf-smoke interleaved A/B against c80a020, no regression, row recorded; Find in Files on a 58 005-file fixture (main thread's longest stall 8.6 ms); the global configs as recorded (`~/.codex/config.toml` changed once by Codex itself, see the report). Details: `validation/21-week-one-features.md`.

## Running and manual checks

The zip: `app/build/AIDesk-beta-49e7674.zip`, 1.1.0 (9), SHA-256 `e965875d…9efb`. Done by the user: the UI run (2026-11-06): 35 of 41, `ui-hostile` passed in both themes; the 6 failures in RISKS Q50's classes. The zip with the fixes: `app/build/AIDesk-beta-353d396.zip`, 1.1.0 (11), SHA-256 `cb22a02e…a52a`. Waiting for the user: F26 and F29 again on it (the fixes of the user's looks), and the other items of USER-GUIDE "The check of build 11" (⌥⇧⌘G for New Group; ⌘P stays the side panel's Find File, ⇧⌘O is the Go to File popup).

## Next actions

Republish the design system artifact with `design/system/tokens.json` (the token `tab-group-chip-text` of 353d396) once the artifact tools work again (`design/README.md`, "Publishing"; compare first). After the user's UI run and look: record their results in the report ("The user's look at build 9") and here, fix what they find, then mark 21.8 and the phase DONE in `STATUS.md` and commit. If the UI run fails, compare the failed classes with `origin/main` as in phase 20 (RISKS Q50).

## Completion criteria

- The user's choices from the prototypes built and looked at by the user: not met yet.
- SECURITY.md covers F26, F31 and F32 (and F33); no regression in perf-smoke: met (49e7674; the A/B in the report).
- The user's checks marked done only with the user's confirmation: not met yet.
