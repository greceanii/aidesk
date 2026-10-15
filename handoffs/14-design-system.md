# Phase 14 handoff — design system: Islands look, light and dark themes

Updated: 2026-10-15
Status: IN_PROGRESS
Phase file: [phases/14-design-system.md](../phases/14-design-system.md)
Phase start commit: 1369fbe (branch `phase-14`, created from the local `design-system-plan`: `origin/main` = 9544b47 does not contain the plan commit)
Last commit: see `git log`
Actual effort: sessions — 1, days — 1 (in progress)

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 14.1 | DONE | this commit; "Check of the sources" below | Every colour token, the geometry and the tab painter match `cc8a0a8`; the terminal palette was the Classic terminal's — replaced by the Reworked terminal's (user decision), light foreground `#080808` → `#000000` |
| 14.2 | TODO | | |
| 14.3 | TODO | | |
| 14.4 | TODO | | |
| 14.5 | TODO | | |
| 14.6 | TODO | | |
| 14.7 | TODO | | |
| 14.8 | TODO | | |
| 14.9 | TODO | | |
| 14.10 | TODO | | |
| 14.11 | TODO | | |
| 14.12 | TODO | | |
| 14.13 | TODO | | |
| 14.14 | TODO | | |

## Environment

- Dirty files / changes by other authors: none (clean working tree at 1369fbe).
- macOS / CPU / RAM: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB.
- Xcode / Swift / SDK / scheme: Xcode 26.3 (17C529), Swift 6.2.4, SDK 26.2, swift-format 6.2.3; project `app/AIDesk.xcodeproj`, scheme `AIDesk`.
- Engine / CLI versions: SwiftTerm 1.99.0 (2dad6a1).
- Visual reference: the user's PhpStorm 2026.2.1 (PS-262.9437.196).

## Check of the sources (14.1)

JetBrains `intellij-community` at `cc8a0a837382f0d9ea7fca7602533a2f0e6cf7a9`, files downloaded into a temporary directory outside the repository (not copied into it) and resolved with a script:

- Colour tokens: every named colour of the four tables resolves to the documented light / dark value through the theme's `colors` map (`ManyIslandsLight.theme.json`, `ManyIslandsDark.theme.json`), the UI keys named in the "Source" column point to those names (`MainWindow.background`, `EditorTabs.*`, `Popup.borderColor` = `popup-border-windows` light / `popup-border` dark, `Island.borderColor` = `tool-window-bg`). No mismatch.
- Geometry: `Island.arc` 20, `Island.borderWidth` 6 (the SDK page: the visible gap is 1 px less), `Component.arc` / `Button.arc` 8, `Tree.rowHeight` 24, `EditorTabs.unselectedAlpha` 0.75 in both themes. `IslandsTabPainter`: full height 28, minimum vertical offset 8, horizontal offset 4, arc `MainToolbar.Button.arc` default 12 (`JBUI.java`; neither the Islands themes nor their parents set it), drawn as a diameter; the selected tab draws its border, the unselected one has no fill (`EditorTabs.regularBackground` unset). No mismatch.
- Terminal: the default engine at the commit is `REWORKED` (`TerminalOptionsProvider`). It takes its 16 ANSI colours from `BlockTerminalColorPalette` (`BLOCK_TERMINAL_*`, order of `BlockTerminalColors.KEYS`: 7 = `WHITE`, 8 = `BLACK_BRIGHT`, 15 = `WHITE_BRIGHT`), not from the console keys (`CONSOLE_*`, `ColoredOutputTypeRegistryImpl`: 7 = `GRAY`, 8 = `DARKGRAY`, 15 = `WHITE`) that the document listed — those are the Classic terminal's and the Run console's. **Mismatch, visible:** asked the user; the user chose the Reworked terminal's palette (2026-10-15). `DESIGN-SYSTEM.md` now lists the `BLOCK_TERMINAL_*` values of Default (light) and Darcula (dark); the Islands schemes override none of them.
- Terminal foreground: `TerminalUi.defaultForeground` = `BLOCK_TERMINAL_DEFAULT_FOREGROUND` (unset) → `CONSOLE_NORMAL_OUTPUT` foreground. The light scheme does not override it, so the value is Default's `#000000`, not the editor text `#080808` (not a visible difference: 21:1 vs 20:1; fixed without asking). Dark `#BCBEC4` (`IslandSchemeDark.xml`) matched. Background `#FFFFFF` / `#191A1C`, cursor `CARET_COLOR` (`TerminalCaretPainter`) `#000000` / `#CED0D6`, selection `#A6D2FF` / `#214283` (Darcula) matched.
- Updated with it: the known-limitation note (low-contrast ANSI colours of the new palette), the "Sources" list, ADR-010 (decision text, evidence), `SOURCES.md`.

## Implemented

(in progress)

## Not implemented

(in progress)

## Decisions

- Phase questions: none (ADR-010, decided 2026-10-15): Islands look with native controls, tokens in one Swift file checked against `DESIGN-SYSTEM.md`, SF Mono in the terminal.
- 14.1: the terminal ANSI palette is the Reworked terminal's (`BLOCK_TERMINAL_*`), user decision 2026-10-15.

## Checks

(in progress)

## Running and manual checks

(in progress)

## Next actions

14.2 `DesignTokens` in the app target.

## Completion criteria

(in progress)
