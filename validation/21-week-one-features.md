# Phase 21 — the first week's features: validation

Date: 2026-11-06. macOS 27.2 (26B123), Apple M2 Pro (Mac14,10), 32 GB; screens: the built-in Retina display (main) and two 1920 × 1080 displays at 1x. Branch `phase-21` from `origin/main` c80a020; build `1.1.0 (9)`. Claude Code 2.1.319, Codex CLI 0.166.0, SwiftTerm 1.99.0. The handoff: [`handoffs/21-week-one-features.md`](../handoffs/21-week-one-features.md). Raw files stay local in `validation/21-week-one-features/raw/` (ignored by Git, as every `raw/`).

## The features and their proof

The user's choices on the boards (2026-11-06) are in the handoff's "Decisions". Each feature has tests through the core and the app; the look is the user's (below).

| Feature | Built | Tests |
|---|---|---|
| F36 agent logos (B) | The Claude Code and Codex logos at `agent-logo-size` 14 pt in tabs and the sessions popup; the shell's `$` at `shellMark` 15 pt | `DesignTokensTests` (the tokens), snapshots |
| F31 Codex — Full Access (A) | A separate "+ Session" item per environment; `--sandbox danger-full-access --ask-for-approval never` for that tab's runs only (the flags from the installed Codex's `--help`; never `--dangerously-bypass-hook-trust`); the amber shield and the pane header's chip; setting row `fullAccessSessions` | `FullAccessTests`, `LaunchProfileResolverTests.fullAccessIsCodexsPresetForThatLaunchOnly`, the store's restart test |
| F26 ▶ for a suggested command (A) | A second, unseen SwiftTerm `Terminal` reads the agent's output (SwiftTerm 1.99.0 exposes no cell colours); a `!` command in one colour is found, joined into one line, controls dropped, and gets a ▶; the click types it and presses Return only when the CLI shows its shell mode, else deletes what it typed; nothing while the agent works or asks for a permission | `SuggestedCommandsTests` (core, 7), `SuggestedCommandTests` (app, 7) on recordings of the real CLIs (`app/Fixtures/suggested-commands/`) |
| F28 notification history (the user's variant) | A history button after "Attention"; a popup with the last 20 (title, session, project, time), a click opens the session, Clear History; setting row `notificationHistory` | `NotificationHistoryTests` (core), `NotificationHistoryAppTests` (2), `AttentionTests.aWaitingSessionElsewhereIsBadgedNotifiedAndJumpedTo` |
| F29 tab groups (A) | Chrome's groups without "move to a new window": chip and 2 pt line, nine colours, collapse (a waiting agent's dot on a collapsed chip), the group panel, the tab's menu, drag in and out, Close Group with the usual question; ⌥⇧⌘G / ⌥⌘G; setting row `tabGroups` | `TabGroupsTests` (core, 12), `TabGroupAppTests` (3) |
| F32 Markdown (A) | Code / Split / Preview in the path bar per file (`markdownModes`); the preview parsed off the main thread; links and images as SECURITY.md allows | `MarkdownTests` (core, 5), `MarkdownAppTests` (2) |
| F33 search (A) | Edit → Find routes Find / Next / Previous / Use Selection to the focused view: the editor's own find bar (Aa / W / .*, "2 of 4") or a terminal's SwiftTerm bar; Find in Files (⇧⌘F) as a popup with a cancellable background search; Go to File (⇧⌘O) as a popup; no replace | `TextFindTests` (core, 3), `FindAppTests` (app, 3, including "no shortcut on two menu items") |

The app's Edit menu had no Find items before this phase (a hosted test's dump of `NSApp.mainMenu`): Cmd+F did nothing in the editor or a terminal. SwiftUI's default Edit menu on this macOS has none.

## Find in Files on a large project

`Scripts/perf-files.sh` (Release, started like Finder on a data folder of its own; the measurement added in this phase): a generated project of 58 005 files — `vendor` (25 000), `node_modules` (30 000), 3000 sources, a 1 MB PHP file, a large JSON file and a 12 MB SQL dump. Load 34–40 (a virtual machine running).

| Query | Time to the result | Found |
|---|---|---|
| `zz9qq` (nothing: the whole walk, the first search, cold cache) | 383.1 ms | 0 |
| `payment` | 5.0 ms | 2000 (the limit) in 1 file |
| `paginate`, whole words | 13.8 ms | 2000 (the limit) in 1 file |
| `class \w+Job\d+`, regex, match case | 110.8 ms | 300 in 300 files |
| `BillingReportController`, match case | 116.4 ms | 2 in 2 files |

3004 files searched, `vendor` and `node_modules` skipped, the 12 MB dump skipped as over 10 MB. The main thread's longest stall during the five searches **8.6 ms** (a 10 ms timer's lateness); a search cancelled 30 ms in returned in 0.1 ms. Find File on the same project for comparison: first result 89.9 ms, p50 76.2 ms. JSON in `app/build/perf-files/20261106-102936/`.

## Perf-smoke

`Scripts/perf-smoke.sh`'s profile v2 (the same main screen as phase 20's last row: the built-in Retina display, 1280 × 760, 30 fixture PTYs, 1000 saved sessions), run as an interleaved A/B because the Mac was in the user's use (a VM, load 3–17): A = `origin/main` c80a020 (the code before phase 21, a `git archive` copy built apart in the scratchpad), B = 8394da6 (this phase's code; built before the version became 1.1.0 (9), so it reports build 8). Eight rounds a side, 10:34–12:02. A run counts only with the window visible at the sample's start and end; ten were dropped (the window covered). The JSON of all sixteen: `raw/perf-smoke-ab/`.

| Run | Footprint MB | Idle CPU % | Switch p50 / p95 ms | 5 busy agents during % | Load |
|---|---|---|---|---|---|
| A1 | 116.5 | 10.51 | 17.5 / 23.3 | 10.7 | 3.45 |
| B2 | 122.2 | 11.05 | 17.9 / 20.5 | 6.2 | 2.61 |
| B4 | 136.8 | 8.28 | 35.8 / 37.9 | 5.1 | 5.67 |
| A6 | 132.2 | 7.88 | 11.7 / 15.5 | 5.2 | 5.21 |
| B7 | 121.9 | 10.03 | 16.2 / 18.5 | 6.3 | 3.25 |
| B8 (the row) | 121.5 | 8.59 | 12.0 / 15.7 | 4.4 | 2.99 |

- The adjacent pair A1 / B2: footprint +5.7 MB (+5%, the seven features' code and views), idle CPU +0.54 points (+5%), switch p95 −2.8 ms. B4 / A6 (30 min apart) both in the heavier state of about 133 MB phases 16–20 saw: footprint +4.6 MB, CPU +0.40 points.
- B4's 37.9 ms p95 is the Mac's state, not the code: B7 and B8, the same app later, gave 18.5 and 15.7 ms.
- Against the phase 20 row 085ece0: footprint 121.5 against 137.9 MB, idle CPU 8.59 against 11.69%, p95 15.7 against 49.0 ms. **No regression; no new constant idle CPU** (+0.54 points in the adjacent pair, inside the 7.9–11.1% both codes spread over). The row is recorded in `validation/perf-smoke.md` (B8).
- Large output (1 000 000 lines, a hidden run): B 3.96–6.04 s recorded, A 5.54–5.85 s; lost 0 bytes in every run.

## The build

`app/build/AIDesk-beta-49e7674.zip`, build **1.1.0 (9)** (the version raised from 1.0.0 at the user's request), 9 107 247 bytes, SHA-256 `e965875d4dbfdf1d4f7998c04657e432ef2f188b709030a8ff75cd23148d9efb`; the Release app of `check.sh` on the tree committed as 49e7674; `ditto -c -k --norsrc --noextattr --keepParent`; `codesign --verify --deep --strict` passes on the app and on a copy unpacked with `ditto -x -k`, whose `Info.plist` says 1.1.0 / 9 (ad-hoc signature, as the earlier beta zips). The database: build 9 adds four settings rows (`tabGroups`, `notificationHistory`, `markdownModes`, `fullAccessSessions`) to the existing settings table — no new table, no migration, no new schema version, so build 8 still opens it; copying the data folder before the first launch is still advised (`USER-GUIDE.md`, "Before a new build").

## Checks

| Check | Result |
|---|---|
| `Scripts/check.sh` (12:03–12:07, load 3.6) | PASS: lint no findings, layering and design tokens clean; core 425 tests (7 + 14 + 28 + 376); unit **391 tests in 71 suites passed**; Debug and Release built, no compiler warnings (Release: only `appintentsmetadataprocessor`'s "no AppIntents.framework dependency"). Log: `raw/check-21.8.log`. `TimelineTests.theSameMomentInTwoZones` passes since 21.0 |
| UI tests (`Scripts/test.sh ui`) | The user's run (2026-11-06, 12:20–12:34, at 8cbe22c, Automation Mode approved): **35 of 41 passed**; `ui-hostile` in both themes passed (no payload ran in AIDesk, 12 with plain Git). Failed 6, every one in a class that failed the same on `origin/main` in phase 20's control run (RISKS Q50): the drags — `IslandsUITests.testGapsResizeTheIslands` ("the sidebar did not widen"), `testTheTopBarMovesAndZoomsTheWindow` ("did not move the window"), `ReorderUITests` and `…Dark` `testDraggedProjectsAndTabsKeepTheirOrderAfterARestart`; and typing into the sessions popup's search — `TabsUITests` and `…Dark` `testEscapeAndClickOutsideClosePopup` ("Neither element nor any descendant has keyboard focus"). Against phase 20's 31 and 27 of 41 fewer fail: `TimelineUITests` and four `TabsUITests` pass now, among them `testTwentyFourTabsPopupSearchAndDistantChoice`, which types into the same popup's search. No new failure; phase 21 touches neither the drags nor the sessions popup's field. Logs: `raw/ui/` |
| Snapshots of the new views | `SnapshotTests.weekOneFeatures(dark:)` in both themes, looked at: the main screen of the week-one features; Find in Files; Go to File; the notification history (`raw/snapshots/`) |
| Real CLIs | One short request each to Claude Code 2.1.319 and Codex 0.166.0 for F26's recordings (21.3, approved); none since |
| Global configuration | SHA-256 before the phase and now: `~/.claude/settings.json`, `~/.codex/hooks.json`, `~/.gitconfig` the same. `~/.codex/config.toml` changed once at 09:47:16, after F26's run (09:14, equal then) and 74 s after the user's ChatGPT / Codex app started (09:46:02); no test of the phase runs Codex since: Codex's own write, not this phase. Equal to that value at the end (`raw/config-checksums-21.8.txt`). `~/.claude.json` is Claude Code's own file, this session runs in it |
| The user's data | Not read or written by any test: the tests use temporary data folders and in-memory or temporary SQLite stores |
| Artifacts (ADR-012) | Both republished in 21.8 with the search colours and the Markdown type styles: system 1793953107-1595, prototype 1793953118-7f61; before, the served files equal to `design/` (no page edits); after, the server's SHA-256 equal to the files sent |

## The user's look at build 9

(1) The UI run: done by the user, 35 of 41 (see Checks).

(2) The look at `AIDesk-beta-49e7674.zip`, launched from Finder (2026-11-06, the user's words in the session):
- F29 New Group on ⌥⇧⌘G, and ⌘P still the side panel's Find File with ⇧⌘O the Go to File popup: **confirmed** ("работают").
- F26: **not accepted** — "не нравится как работает play на shell команду, было пару раз что не запускает команду и часто ставит кнопку play где на самом деле не команда shell", with four screenshots. Both causes found and fixed in 6e3e7c2:
  - A ▶ on Claude Code's recap ("recap: … MR !221 … !222 …"): the recap draws each word in its grey and moves the cursor over the spaces, so every word is a run of its own and `!221` / `!222` (merge requests) passed as commands. Now a `!` run whose nearest character on the line has its colour is text, not inline code, and `!` with a number is never a command (`SuggestedCommandsTests.aBangWordInColouredProseIsNotACommand`, `SuggestedCommandTests.aRecapNamingMergeRequestsHasNoButton`).
  - "Claude Code did not switch to its shell mode, so nothing ran" on `! bash /private/tmp/…/lite-today3.sh`: Claude Code was in its shell mode (the pink `!` on the input row of the user's screenshot), but with a path in the command it shows its completion list where the hint "! for shell mode" was, and the click looked only for the hint. Claude Code 2.1.319 draws its shell mode's input as `!` + no-break space in the prompt's column (21.3's recording), Codex 0.166.0 as `!` there too; the click now also accepts the input row holding exactly the typed command after that `!`. If the completion list takes the first Return, the input still holds the command at five looks over 0.5 s and Return is pressed once more, never a third time, and not when a completion changed the text (`SuggestedCommandsTests.theShellModeIsSeenOnTheInputRowWhenTheHintIsHidden`, `SuggestedCommandTests.aCommandWithAPathRunsThoughTheCompletionHidesTheHint`, red without the fix: "did not switch" exactly as on the user's screen). Checked on the real CLIs afterwards with the user's leave for paid requests ("если нужны платные запросы то делай"), see the live check below. Before that, a `!` run in Claude Code 2.1.319 was known to start a model turn: 21.3's recording, rendered now, shows Claude Code answering the output of `! ls -la` ("The directory is empty…", 113 tokens) — so 21.3 made two short Claude requests, not one as its row said (corrected there); Codex 0.166.0 only showed the output. A ▶ click on Claude Code therefore always ends in a model turn, as the user's own `!` does (SECURITY.md, USER-GUIDE).
- Checks after the fix: `SuggestedCommandsTests` 9 of 9, `SuggestedCommandTests` 9 of 9; core 427 passed; unit 393 with `PopupSizingTests.thePopupsSearchFieldHasTheFocus` failing in two full runs at load 9–11 (with `HostileTerminalTests`, RISKS Q48, and `FilesTests.findFileFocusesTheSearchFieldItShows` once) and passing alone 2 of 2 each — a focus test of a panel other tests' windows can take the key from, seen in 21.3 too, not touched by the fix; Debug and Release built without compiler warnings (`raw/check-21.8-f26*.log`).
- **Live check of the click** (22:00–22:04, the fixture folder `/private/tmp/aidesk-fixtures/phase-00/proj-a`, a script there printing `hello-from-aidesk-f26`, removed after): `raw/f26-live/ptyclick.py` does the click's steps in a 120 × 40 PTY and asks AIDeskCore's own `showsShellMode` / `inputHolds` / `find` about each screen (`raw/f26-live/main.swift`, SwiftTerm 1.99.0). Claude Code 2.1.319, `! bash /private/tmp/…/hello.sh`: after typing, the completion list `❯ /private/tmp/…/hello.sh` stood where the hint was (the hint: false — the old code's "did not switch"), the input row `!  bash …` held the command (true); the first Return ran it, no second needed; Claude Code then answered the output in a model turn ("hello.sh ran without errors…", 6 s): one paid request. Codex 0.166.0, `!bash …`: the hint "Shell mode" and the input row both seen, the first Return ran it, "Worked for <1s", no model turn. The global configs' SHA-256 the same before and after.
- Found in that check and fixed in 9168bd3: Claude Code draws its hint "! for shell mode" below the input in the mode's pink, so it was a "command" with a ▶ while the user is in shell mode. Only rows above the input count now (`SuggestedCommandTests.theShellModesHintBelowTheInputHasNoButton`, red before). `check.sh` PASS after it at load 33–51: lint, core 427, unit 394, Debug and Release (`raw/check-21.8-f26-3.log`).
- The zip to look at: `app/build/AIDesk-beta-9168bd3.zip`, still 1.1.0 (9), 9 110 898 bytes, SHA-256 `c7bceeb9b2cd9d916e1c43c1541135cb1e1ee7cf1813d923a87982cef5f95915`; `codesign --verify --deep --strict` passes on the app and on a copy unpacked with `ditto -x -k`. (`AIDesk-beta-6e3e7c2.zip` before it lacks this last fix.)

- Build 10 at the user's request (2026-11-07: "давай может после исправлений повысим билд с 9 до 10"), so the fixed zip is told apart from 9 in About: 78ddb70 (`CURRENT_PROJECT_VERSION = 10`, BUILD.md, USER-GUIDE), nothing else changed. Release built without compiler warnings (`raw/build-10-release.log`). The zip to look at: `app/build/AIDesk-beta-78ddb70.zip`, **1.1.0 (10)**, 9 110 895 bytes, SHA-256 `70304a02264dad52f0b593c8df739525e05c88441678fd6b96708fddcefa19a6`; `codesign --verify --deep --strict` passes on the app and on a copy unpacked with `ditto -x -k`, whose Info.plist says 10. It replaces `AIDesk-beta-9168bd3.zip`.
- F29, the user's two remarks on build 10's tab groups (2026-11-07, two screenshots):
  - "при попытке выбрать другой цвет для группы черный ободок не смещается к другому цвету, но сам цвет меняется у группы": the chip's panel is an Islands popup, which keeps the view it was shown with (`IslandPopup.swift`, "a shown popup keeps its view"), and `TabGroupPanel` held a copy of the group taken then, so its ring stayed on the first colour while the chip took the new one. The panel now reads its group from the model by ID (`TabGroupAppTests`: a panel made before a recolour sees the new colour).
  - "попробуй по стилистике сделать точно как в chrome": the chip is now Chrome's label filled with the group's colour holding the name (an 18 pt square without one), in the new token `tab-group-chip-text` (white on the light theme, `#18191C` on the dark theme's lighter marks); one 2 pt line from the chip under the group's tabs, rounded only at its two ends; the group's selected tab outlined in the colour at 2 pt. The white name is below 4.5:1 on five of the light theme's marks (3.96–4.33:1), marked "below on purpose" in its note: Chrome's look at the user's request, the name also in the tooltip and VoiceOver label; `contrast.py` and `DesignTokensTests` (106 colours, 174 pairs) pass. Seen in `SnapshotTests.weekOneFeatures` in both themes (not in Git). DESIGN-SYSTEM.md and UX.md say so.
  - Checks: `check.sh` at load 9–20 failed once on `FilesTests.findFileFocusesTheSearchFieldItShows` (the focus test seen before in this phase), which passed alone 2 of 2; the second full run PASS: lint, core 427, unit 394, Debug and Release without compiler warnings (`raw/check-21.8-groups*.log`). Build 11 for the zip with these fixes (BUILD.md, USER-GUIDE "The check of build 11").
  - Not done: the design system artifact is not republished with the new token — the artifact tools stopped working in this session ("aren't available to this session"); to do after a restart of Claude Code (`design/README.md`, "Publishing"). The prototype's F29 board stays the record of the choice of 2026-11-06.
- The zip with the F29 fixes (353d396): `app/build/AIDesk-beta-353d396.zip`, **1.1.0 (11)**, 9 120 538 bytes, SHA-256 `cb22a02e0d88ccf1f15dd662f6f29bea73136f165ec816591649b17d7bf7a52a`; `codesign --verify --deep --strict` passes on the app and on a copy unpacked with `ditto -x -k`, whose Info.plist says 11. It replaces `AIDesk-beta-78ddb70.zip`.

Waiting for the user: F26 and F29 again on `AIDesk-beta-353d396.zip`, and the other items of `app/docs/USER-GUIDE.md`, "The check of build 11". Not marked done until the user says so.
