# Phase 14 handoff — design system: Islands look, light and dark themes

Updated: 2026-10-15
Status: DONE
Phase file: [phases/14-design-system.md](../phases/14-design-system.md)
Phase start commit: 1369fbe (branch `phase-14`, created from the local `design-system-plan`: `origin/main` = 9544b47 does not contain the plan commit)
Last commit: see `git log`
Actual effort: sessions — 1, days — 1

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 14.1 | DONE | 1f8a269; "Check of the sources" below | Every colour token, the geometry and the tab painter match `cc8a0a8`; the terminal palette was the Classic terminal's — replaced by the Reworked terminal's (user decision), light foreground `#080808` → `#000000` |
| 14.2 | DONE | d8545af; `AIDesk/Design/DesignTokens.swift`, `DesignTokensTests` | Colour tokens as `ThemeColor` (SwiftUI shape style + dynamic `NSColor`), terminal palette, geometry, type; `AccentColor` asset = `accent` |
| 14.3 | DONE | `DesignTokensTests` (8 tests, both appearances) | Reads every table of `DESIGN-SYSTEM.md` (42 colours, 4 terminal, 16 ANSI, 12 geometry, type) and the accent asset; WCAG contrast thresholds |
| 14.4 | DONE | `Design/Appearance.swift`, View → Appearance; `AppearanceSettingTests`, `IslandsUITests` (needs Automation Mode) | System / Light / Dark through `NSApp.appearance`, kept in the user defaults (a plist in `--data-root` for tests), `--appearance` forces one for a launch |
| 14.5 | DONE | `Shell/WindowChrome.swift`, `Shell/TopBar.swift`; snapshots; e76511e | `.hiddenTitleBar`, window controls centred in the 40 pt top bar, drag and double-click zoom (`IslandsUITests`; the double click needed a window event monitor, see the report), status bar |
| 14.6 | DONE | `Shell/IslandLayout.swift`, `MainWindowView`; `IslandLayoutTests`, snapshots | Islands with 10 pt radius, 5 pt gaps as resize handles (`.columnResize` pointer), no `HSplitView`, no vibrant material; 1000 × 680 fits |
| 14.7 | DONE | `Shell/TabStrip.swift`; snapshots | 28 pt pills, 1 pt border on the selected tab, inactive colours when the window is not key, hover fill, 75% titles; arrows / All N / + with hover and pressed backgrounds |
| 14.8 | DONE | `ProjectSidebar`, `SessionListPopup`, `Design/IslandPopup.swift`; snapshots | Rows with rounded inset selection and hover; popups as Islands panels (no arrow, `popupBorder`, radius 10) with the phase 03 behaviour; warning banner; status dots on status tokens |
| 14.9 | DONE | `WorkspaceView`; snapshots `split-*` | Two islands with a resize gap; the left keeps the tab row; focused pane: 2 pt accent line and `selectionActiveMuted` header |
| 14.10 | DONE | `Terminal/TerminalPalette.swift`; `TerminalThemeTests` (3) | SF Mono 13, palette on every new terminal, live switch into every terminal (hidden too), `updateColorScheme` → `CSI ? 997 ; 1/2 n`, OSC 10/11/4 answer the new colours; bottom corners clipped at the container layer |
| 14.11 | DONE | `Scripts/lint.sh` | No system / raw colours, hex literals or literal radii outside `DesignTokens.swift` (checked to fail on a probe file) |
| 14.12 | DONE | `RealCLIThemeTests` (`Scripts/test.sh cli-theme`), raw pictures; config checksums unchanged | Claude Code 2.1.300 readable in both themes and follows a live switch; Codex 0.162.1 readable when started in the theme, does not follow a live switch (RISKS Q29) |
| 14.13 | DONE | T06 snapshots, T07 UI tests 20 of 20 (e76511e), T10 perf-smoke row e76511e, T11 / T12 confirmed by the user (2026-10-15) | Both themes compared with PhpStorm Islands Light / Dark by the user; Finder launch and the theme kept across a relaunch |
| 14.14 | DONE | `UX.md`, `ARCHITECTURE.md`, `app/docs/BUILD.md`, `app/AGENTS.md`, `DESIGN-SYSTEM.md`, `RISKS.md` Q29, `validation/14-design-system.md` | Final STATUS / ACCEPTANCE after the manual checks |

## Environment

- Dirty files / changes by other authors: none (clean working tree at 1369fbe).
- macOS / CPU / RAM: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB.
- Xcode / Swift / SDK / scheme: Xcode 26.3 (17C529), Swift 6.2.4, SDK 26.2, swift-format 6.2.3; project `app/AIDesk.xcodeproj`, scheme `AIDesk`.
- Engine / CLI versions: SwiftTerm 1.99.0 (2dad6a1); Claude Code 2.1.300, Codex CLI 0.162.1 (14.12).
- Visual reference: the user's PhpStorm 2026.2.1 (PS-262.9437.196).

## Check of the sources (14.1)

JetBrains `intellij-community` at `cc8a0a837382f0d9ea7fca7602533a2f0e6cf7a9`, files downloaded into a temporary directory outside the repository (not copied into it) and resolved with a script:

- Colour tokens: every named colour of the four tables resolves to the documented light / dark value through the theme's `colors` map (`ManyIslandsLight.theme.json`, `ManyIslandsDark.theme.json`), the UI keys named in the "Source" column point to those names (`MainWindow.background`, `EditorTabs.*`, `Popup.borderColor` = `popup-border-windows` light / `popup-border` dark, `Island.borderColor` = `tool-window-bg`). No mismatch.
- Geometry: `Island.arc` 20, `Island.borderWidth` 6 (the SDK page: the visible gap is 1 px less), `Component.arc` / `Button.arc` 8, `Tree.rowHeight` 24, `EditorTabs.unselectedAlpha` 0.75 in both themes. `IslandsTabPainter`: full height 28, minimum vertical offset 8, horizontal offset 4, arc `MainToolbar.Button.arc` default 12 (`JBUI.java`; neither the Islands themes nor their parents set it), drawn as a diameter; the selected tab draws its border, the unselected one has no fill (`EditorTabs.regularBackground` unset). No mismatch.
- Terminal: the default engine at the commit is `REWORKED` (`TerminalOptionsProvider`). It takes its 16 ANSI colours from `BlockTerminalColorPalette` (`BLOCK_TERMINAL_*`, order of `BlockTerminalColors.KEYS`: 7 = `WHITE`, 8 = `BLACK_BRIGHT`, 15 = `WHITE_BRIGHT`), not from the console keys (`CONSOLE_*`, `ColoredOutputTypeRegistryImpl`: 7 = `GRAY`, 8 = `DARKGRAY`, 15 = `WHITE`) that the document listed — those are the Classic terminal's and the Run console's. **Mismatch, visible:** asked the user; the user chose the Reworked terminal's palette (2026-10-15). `DESIGN-SYSTEM.md` now lists the `BLOCK_TERMINAL_*` values of Default (light) and Darcula (dark); the Islands schemes override none of them.
- Terminal foreground: `TerminalUi.defaultForeground` = `BLOCK_TERMINAL_DEFAULT_FOREGROUND` (unset) → `CONSOLE_NORMAL_OUTPUT` foreground. The light scheme does not override it, so the value is Default's `#000000`, not the editor text `#080808` (not a visible difference: 21:1 vs 20:1; fixed without asking). Dark `#BCBEC4` (`IslandSchemeDark.xml`) matched. Background `#FFFFFF` / `#191A1C`, cursor `CARET_COLOR` (`TerminalCaretPainter`) `#000000` / `#CED0D6`, selection `#A6D2FF` / `#214283` (Darcula) matched.
- Updated with it: the known-limitation note (low-contrast ANSI colours of the new palette), the "Sources" list, ADR-010 (decision text, evidence), `SOURCES.md`.

## Implemented

- `AIDesk/Design/`: `DesignTokens.swift` (every colour, size and font of `DESIGN-SYSTEM.md`; `ThemeColor` is a SwiftUI shape style resolved by the colour scheme and a dynamic `NSColor` for AppKit; `RGBA` written as in the document), `Appearance.swift` (`AppearanceMode`, `AppearanceSetting` — `NSApp.appearance`, the effective appearance followed by KVO, `onThemeChange`; `PreferenceStore`: user defaults, or `preferences.plist` in `--data-root`), `IslandComponents.swift` (`.island()`, `separatorBelow()`, `HoverButtonStyle`, `HoverBackground`, `RowBackground`, `ResizeGap`, `FeedbackBanner`), `IslandPopup.swift` (borderless key panel for "All N" / Cmd+K: outside click, Escape, focus back), `Assets.xcassets/AccentColor` (= `accent`, `ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME`).
- Window: `.windowStyle(.hiddenTitleBar)`; `Shell/WindowChrome.swift` (window background, transparent title bar, the window controls centred in the top bar after every resize / full-screen change; `WindowDragArea`: drag, double click per `AppleActionOnDoubleClick`), `Shell/TopBar.swift` (top bar with the projects toggle, project name and folder, "+ Session", split and side panel toggles; status bar with the session and the running count), `Shell/IslandLayout.swift` (widths of the islands, gap drags, split panes), `MainWindowView` / `WorkspaceView` rewritten as islands (no `HSplitView`); `ShellState` keeps the island widths, the split fraction and the popup toggle.
- Restyled with tokens: tabs (Islands pills), project list (own rows instead of the sidebar `List`), side panel, session popup (rows, filters, separators), pane headers and focus mark, empty states, problem banner, status dots. `running-summary` moved from the sidebar footer to the status bar; the footer keeps "Add Project".
- Terminal: `Terminal/TerminalPalette.swift`; `RunTerminal` starts with SF Mono 13 and the current palette (scheme recorded, not announced); `PTYSessionRuntime.palette` installs a new palette in every terminal and announces it; `AppModel` connects it to `AppearanceSetting`; `TerminalContainerView` clips the terminal with the island's bottom corners.
- Commands: View → Appearance (System / Light / Dark). Launch option `--appearance`. Side panel: "theme" fact (`runtime.theme`).
- Tests: `DesignTokensTests`, `TerminalThemeTests`, `IslandLayoutTests`, `AppearanceSettingTests`, `ReadabilityMeasureTests`, opt-in `RealCLIThemeTests` (`Scripts/test.sh cli-theme`), `SnapshotTests` rewritten (both themes, the app's window style, `validation/14-design-system/raw/snapshots/`); UI: the phase 02–03 classes run in both themes (`…Dark` subclasses), `IslandsUITests` (Appearance menu and relaunch, top bar drag and zoom, gaps, popup button). Fixtures `ansi-colors.sh`, `colorscheme.py`.
- Scripts: `lint.sh` design-token rule; `perf-smoke.sh` / `PerfSmoke` add 10 theme switches with the app's CPU before / after.
- Docs: `DESIGN-SYSTEM.md` (terminal palette, notes on rows, button radius, selection text, popup, top bar, status bar), ADR-010, `SOURCES.md`, `UX.md`, `ARCHITECTURE.md`, `app/docs/BUILD.md`, `app/AGENTS.md`, `RISKS.md` Q29, `app/Fixtures/README.md`.

## Not implemented

- The branch in the top bar: there is no Git yet (phase 07); the top bar shows name and folder.
- Agent status colours (phase 04), editor and diff colours (06, 07), the high-contrast theme and "Increase contrast" (out of scope, ADR-010).
- The app does not change the CLIs' themes (by design): Codex does not follow a live switch (RISKS Q29).
- Pending manual checks (T07, T10, T11, T12): see "Running and manual checks".

## Decisions

- Phase questions: none (ADR-010, decided 2026-10-15): Islands look with native controls, tokens in one Swift file checked against `DESIGN-SYSTEM.md`, SF Mono in the terminal.
- 14.1: the terminal ANSI palette is the Reworked terminal's (`BLOCK_TERMINAL_*`), user decision 2026-10-15.

Routine decisions (reversible, recorded in `DESIGN-SYSTEM.md` where they touch the look): the popups are a borderless panel instead of a popover (a popover has an arrow and its own material); the project list uses its own rows instead of the sidebar `List` (its selection and material cannot take the Islands colours); `rowHeight` is the height of a one-line row and the two-line rows of the mockup grow with their second line; `tabRadius` also rounds the toolbar-like buttons; the selection text in the terminal is `terminalForeground`; the window has no `NSToolbar` (its view takes every click in the title bar region) and the window controls are moved to the middle of the 40 pt top bar; the status bar shows the current session and the running count (moved from the sidebar footer); tab and list selections use the inactive colours when the window is not key; the island widths default to the phase 03 ideal widths (240 / 260 pt) and stay within their phase 03 ranges; perf-smoke gained the 10 theme switches of the phase checks.

Contract changes: `RunTerminal.init` takes the palette; `PTYSessionRuntime.palette` (like `optionAsMeta`); `AppModel.init` takes an `AppearanceSetting`; `LaunchOptions.appearance`, `preferenceStore()`. The domain (`AIDeskCore`) is unchanged.

## Checks

Report: [validation/14-design-system.md](../validation/14-design-system.md) — T01–T12 PASS (T11, T12 confirmed by the user on 2026-10-15).

```sh
cd /Users/macbook/Sites/aidesk/app
Scripts/check.sh                    # T02–T05: lint (+ design tokens), 99 core + 97 app tests (89 run, 8 opt-in), Debug + Release
Scripts/test.sh snapshots           # T06: 16 pictures in validation/14-design-system/raw/snapshots/
Scripts/test.sh cli-theme           # T08: real CLIs, 8 short paid requests in total; raw/cli/
Scripts/test.sh ui                  # T07: needs Automation Mode (the user's password / Touch ID)
Scripts/perf-smoke.sh --phase 14    # T10: about 3.5 min, the Mac idle; --record after the analysis
```

UI tests (T07): the user's run on 94e0f3c passed 19 of 20; the top bar's double click did not zoom (fixed in e76511e: a window event monitor, the report has the analysis); then "Executed 20 tests, with 0 failures" on e76511e.

perf-smoke row (e76511e, visible True/True): RSS 82.5 MB (+1% vs phase 03), descendants 32.3 MB, app CPU 9.64% (−5%), switch p95 34.2 ms (−28%, analysed: no `HSplitView`, lighter side panel), 1 renderer; 10 theme switches with 30 live terminals 30–49 ms each, app CPU 9.14% → 9.62% (no lasting load). A first run on d8545af had the window covered and is not recorded.

Side effects: none on the user's data or the global CLI configuration (checksums unchanged). The real CLI sessions are in the CLIs' usual history; the user's global Claude hooks ran for them (Q21). Tests keep the theme in their own data directory; the app's user defaults were not written by any check.

## Running and manual checks

All done on 2026-10-15 (the user confirmed item 3). Repeat these after changes to the shell or the theme.

1. **UI tests (T07)** — done: `cd /Users/macbook/Sites/aidesk/app && Scripts/test.sh ui` with the user's Automation Mode approval; 20 of 20 on e76511e. Repeat after changes to the shell.
2. **perf-smoke (T10)** — done: `Scripts/perf-smoke.sh --phase 14` with nothing covering the window (`visible True/True`), row e76511e.
3. **Visual comparison with PhpStorm (T11) and the Finder launch (T12)** — confirmed by the user ("done").
   1. `cd /Users/macbook/Sites/aidesk/app && Scripts/build.sh Release && open -R build/DerivedData/Build/Products/Release/AIDesk.app`, then double-click `AIDesk.app` in Finder.
   2. Use the fixture projects (`/private/tmp/aidesk-fixtures/phase-00/proj-a`, `proj-b`); in one, open a shell, a Claude Code and a Codex session; in the shell run `zsh -f /Users/macbook/Sites/aidesk/app/Fixtures/ansi-colors.sh` (the 16 ANSI colours).
   3. View → Appearance → Light; PhpStorm in Islands Light next to it (Settings → Appearance & Behavior → Appearance → Theme). Compare: the window background and the islands with their gaps and corners, the top bar (window controls centred, name and folder), the tab row (the selected tab a pill with a border; hover; the inactive look when another app is in front), the project list selection, "All N" (Cmd+E) and Cmd+K popups, the status bar, the terminal colours and font.
   4. View → Appearance → Dark; PhpStorm in Islands Dark; the same comparison.
   5. With the three sessions running, switch Light ↔ Dark a few times: nothing restarts, typed but unsent text stays; Claude Code redraws in the new theme; Codex keeps its old blocks (known, RISKS Q29).
   6. Drag the window by the empty top bar, double-click it (zoom and back); drag the gaps between the islands; hide / show the panels (toolbar buttons, Cmd+B); the minimum window; Cmd+D split.
   7. Quit (Stop and Quit), launch again from Finder: the theme chosen is back.

CLI themes (RISKS Q29), for the user: Claude Code follows the app's theme; if it ever looks wrong, Claude Code's own `/theme` command chooses its theme (stored in Claude's settings; the app never sets it). Codex takes its colours from the terminal when it starts: after switching the app's theme, start a new Codex session in that project, or quit Codex (Ctrl+C twice) and run `codex resume` to continue the same conversation in the new theme; Codex's `/theme` only changes its syntax highlighting.

## Review fixes (PR #5)

Two reviews of 6f7ae1a (a Claude review and another agent's review with reproduction tests) found these problems; fixed on the same branch:

- A launch that failed showed the neutral "ended" dot: `SessionItem.processStatus` now gives `failed` (the error colour) when the launch has a problem; a cancelled launch stays "ended". `runsStarted` counts a run only after it started.
- Removing a project ignored a session the runtime refused to discard (the item's state lagged), so a session outlived its project: `removeProject` asks the runtime first (`PTYSessionRuntime.canDiscard`) and removes nothing unless every session can go.
- The popup state went stale: "All N" now closes when another project is selected, Cmd+K when the sidebar hides, either when the window closes. A popup asked for in the same update that made its anchor (Cmd+K with the sidebar hidden, the split moving the tab row) did not appear; it is now shown once the anchor is in the window (`IslandPopupAnchorView`).
- With the main window closed, Cmd+T, Cmd+W and the Session and Project menus acted on the invisible window (Stop / Rename / Delete dialogs appeared on reopen): those commands are off while the window is closed (`ShellState.isWindowOpen`, set by `WindowChromeView`); Cmd+W then closes the window in front.
- "Add Project…" in the menus and the sidebar footer worked before the saved list was read, so a project added then was lost from memory and missed its duplicate check: all of them wait for the list, as the empty window's button did.
- Closing the session of the focused second pane left the focus on the empty pane, and Cmd+J reached no terminal: the focus goes to the main pane. A closed split's remembered session no longer keeps the next tab from being the closed tab's neighbour, and it leaves the second pane when it becomes the main one.
- A top bar button that went away (no project) kept its frame and blocked the title bar double click there: its frame is removed. The double click monitor is removed when the window closes or the view leaves it, and comes back when the window is shown again; before, a closed window could leave it registered.
- Switching projects re-sorted the list and queued a full write of `projects.json` each time: the opening time is set in place, and switches faster than the writes are saved once, with the project opened last.
- The popup searched every record again on each ↑ / ↓: the rows and the highlight are a child view (`SessionRows`), so moving the highlight does not search again; project names are looked up once per search.
- Fonts outside `DesignTokens` (the empty window's title and icon, the group chevron, the tab's agent mark, the side panel's values) are tokens now, in `DESIGN-SYSTEM.md` ("Typography") and `DesignTokensTests`; `Scripts/lint.sh` fails on system fonts outside the tokens file.
- Russian text in this handoff and the validation report (the user's reply) is in English (`AGENTS.md`, rule 2).

Not changed: `navigationRevision` stays. A single navigation struct would not cover the changes outside it in one action (a session's visibility, the focused pane), which the counter also brings up to date. The window controls are still placed by resizing their title bar container: an `NSToolbar` was tried in this phase and took every click in the title bar region (`validation/14-design-system.md`, "Found and fixed during the checks"), and its height is AppKit's by toolbar style, not the 40 pt top bar the user compared with PhpStorm (T11).

Checks: `validation/14-design-system.md`, "Review fixes (PR #5)".

## Next actions

Phase 14 is DONE. The next ready phase is **04 attention** (recommended order; hard dependency 03 met); 05 and 06 are ready too. Every UI phase uses `DesignTokens` and the Islands components (`DESIGN-SYSTEM.md`, `app/AGENTS.md`); phase 04 maps the agent states to the status tokens. Carry over: RISKS Q29 (Codex and a live theme switch; re-check with new CLI versions), Q27 / Q28 (phase 09). The branch also carries the phase 03 commits and the plan commit, which are not on `origin/main` yet.

## Completion criteria

- [x] The light and the dark theme follow `DESIGN-SYSTEM.md`; System / Light / Dark switches at once without restarting sessions or terminals — tokens, switching and the real app's menu (T04, T07, `TerminalThemeTests`); the look against PhpStorm confirmed by the user (T11).
- [x] The token test and the contrast checks pass; the shell views use no colours outside `DesignTokens` (T02, T04).
- [x] The window has the Islands layout and keeps the phase 03 behaviour and minimum size — unit, pictures and the UI tests of phases 02–03 in both themes plus `IslandsUITests` (T04, T06, T07).
- [x] The terminal uses the theme palette and SF Mono; a live switch keeps the run and the input; Claude Code and Codex readability in both themes is recorded (T04, T08).
- [x] The user confirmed the comparison with PhpStorm in Islands Light and Islands Dark (T11, 2026-10-15).
- [x] perf-smoke is recorded and compared with phase 03 (T10, row e76511e).
