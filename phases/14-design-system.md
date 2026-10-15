# Phase 14 — Design system: Islands look, light and dark themes

Effort: 2–3 days. Status — `../STATUS.md`. General workflow — `../START-HERE.md`.

## Goal

Give the app the JetBrains Islands look in a light and a dark theme, from one set of tokens that every later UI phase uses, without changing how the app behaves.

## Dependencies

Hard: 03. Recommended right after 03 and before 04 (user decision 2026-10-15, ADR-010): phases 04, 06, 07 and 08 add UI and should build on the tokens instead of being restyled later.

## Questions for the user before starting

None: the depth (Islands look, native controls), the token location (one Swift file checked against `DESIGN-SYSTEM.md`) and the terminal font (SF Mono) were decided on 2026-10-15 (ADR-010). Ask only if a source value contradicts `DESIGN-SYSTEM.md` in a way that changes what the user sees.

## Inputs

- [DESIGN-SYSTEM.md](../DESIGN-SYSTEM.md)
- [ADR-010](../decisions/ADR-010-design-system.md)
- [UX.md](../UX.md)
- [ARCHITECTURE.md](../ARCHITECTURE.md)
- [TESTING.md](../TESTING.md)
- [PERFORMANCE.md](../PERFORMANCE.md)
- `references/phpstorm-workflow.jpg` — the visual reference (Islands Light); local only
- `handoffs/03-projects-tabs.md` — the shell views, snapshots and perf-smoke row this phase changes

## Steps

- **14.1** Check `DESIGN-SYSTEM.md` against the JetBrains sources at the pinned commit (`cc8a0a8`): every token table, the tab geometry and the ANSI 7 / 8 / 15 mapping of the IDE terminal. Fix a mismatch in `DESIGN-SYSTEM.md` first and record it in the handoff; ask the user only if it changes a visible choice. Do not copy JetBrains files into the repository.
- **14.2** `DesignTokens` in the app target (not in `AIDeskCore`, which stays Foundation only): the colour tokens as dynamic `NSColor` with SwiftUI `Color` accessors, the terminal palette, the geometry and the fonts. One file is the only place with colour values and sizes covered by `DESIGN-SYSTEM.md`.
- **14.3** A unit test reads the token tables of `DESIGN-SYSTEM.md` (colours, terminal palette, ANSI, geometry) and compares them with `DesignTokens` in both appearances; a contrast test checks the thresholds under "Checks". A changed value fails the test until the document and the code agree.
- **14.4** Appearance: System / Light / Dark in the View menu ("Appearance"), kept in the user defaults, applied through `NSApp.appearance`; a launch argument forces a theme for tests and snapshots. `AccentColor` = `accent`.
- **14.5** Window chrome: a transparent title bar with a full-size content view; the top bar on `windowBackground` takes the project header (name, folder, branch, actions) from the centre column and keeps window dragging and the double-click zoom; the status bar on `windowBackground` without a border.
- **14.6** Islands layout: projects, workspace and side panel as opaque islands (`islandRadius`, `islandGap` to each other and to the window edges); the gaps are the resize handles with a resize cursor; no native split-view dividers, no vibrant sidebar material. The minimum window size 1000×680, the panel minimums, hiding and the restored panel settings of phase 03 keep working.
- **14.7** Tabs per `DESIGN-SYSTEM.md`: a 28 pt pill with `tabRadius` and a 1 pt border for the selected tab, inactive colours when the window is not key, hover fill, 75% title opacity for unselected tabs; the scroll arrows, "All N" and "+" with hover / pressed backgrounds. The behaviour of phase 03 (one row, scrolling, the active tab visible) does not change.
- **14.8** Lists, popups, banners and dots: project rows (`rowHeight`, `rowHover`, `selectionActive` / `selectionInactive`, rounded selection), the "All N" and Cmd+K popups (`popupBackground`, `popupBorder`, `popupRadius`, inset search field), the problem banner with the feedback tokens; the existing run states (running / exited / failed / unknown) use the status tokens until phase 04 decides the agent states.
- **14.9** Split as two islands separated by the gap: the left island keeps the tab row, the right island has its pane header; the focused pane is marked with the `accent` line and the `selectionActiveMuted` header.
- **14.10** Terminal: SF Mono `terminalFontSize`, the palette of the current theme (background, foreground, cursor, selection, 16 ANSI colours) on every new terminal; on a theme switch install the new palette in every live terminal, hidden ones included, then `updateColorScheme` so programs subscribed with `CSI ? 2031 h` are notified. A switch keeps the PID, the RunID, the grid and unfinished input. The terminal is clipped by the island's rounded corners at the container layer.
- **14.11** Remove raw and system colours from the shell views (`Color.secondary`, `.foregroundStyle(.secondary)`, `textBackgroundColor`, `Color.accentColor`, hex literals, literal radii) in favour of the tokens; `Scripts/lint.sh` fails on such colours outside `DesignTokens`. Native controls keep their system styles.
- **14.12** Real CLIs in fixture directories: Claude Code and Codex started in the light and in the dark theme, then switched live. Record per CLI and theme whether the text is readable and whether it follows the switch; the global CLI configuration is not changed (checksums before / after). If a CLI is hard to read in one theme, record it in the report and `RISKS.md` (Q29) and give the user the CLI's own setting (for example `/theme` in Claude Code) — the app does not apply it.
- **14.13** Window pictures for both themes (`Scripts/test.sh snapshots`: default and minimum size, split, "All N", Cmd+K, no project, the problem banner); perf-smoke on the same screen as the phase 03 row; the user compares the Release app with PhpStorm in Islands Light (`references/phpstorm-workflow.jpg`) and Islands Dark.
- **14.14** Update `UX.md` (the top bar in "Window", the mockup as the layout reference only), `ARCHITECTURE.md` (where `DesignTokens` lives), `app/docs/BUILD.md` (the theme launch argument, the snapshot set), the report and the handoff.

## Checks

- Unit: `DesignTokens` equals every table of `DESIGN-SYSTEM.md` in both appearances (14.3).
- Contrast (WCAG formula) in both themes: `textPrimary` and `textMuted` ≥ 4.5:1 on `islandBackground` and on `windowBackground`; `textSecondary` ≥ 3:1 on `islandBackground`; `terminalForeground` ≥ 7:1 on `terminalBackground`; `islandBackground` vs `windowBackground` ≥ 1.18:1 (the Islands Dark value; the SDK recommends 1.20:1). The ANSI table is not checked (`DESIGN-SYSTEM.md`, known limitation).
- Lint: no raw or system colours, hex literals or literal radii in the shell views outside `DesignTokens`.
- UI: the View → Appearance items switch the theme and stay checked after a relaunch; the existing UI tests of phases 02–03 pass in the light and in the dark theme.
- Terminal integration: a fixture shell session survives 10 theme switches with the same PID / RunID, grid content and unfinished input; its background and foreground change; a fixture program that enabled `CSI ? 2031 h` receives `CSI ? 997 ; 1 n` / `2 n`; an OSC 11 query returns the current background.
- Layout: at 1000×680 with the sidebar, the centre and the side panel shown, nothing overlaps; dragging a gap resizes the neighbouring islands; hidden panels leave no empty gap.
- perf-smoke: a new row compared with the phase 03 row (≤ 20%, analysed otherwise), including the tab-switch p95 (Q28) and a visible terminal with continuous output (Q27); 10 theme switches with 10 live terminals leave no lasting CPU load.
- Real CLIs (14.12) and the user's visual comparison (14.13).

## Outputs

- `DesignTokens`, the Islands components (island, tab, popup) and the appearance setting
- The Islands window layout with the top bar, the islands, the gaps and the split
- The terminal palette and font in both themes with a live switch
- Token, contrast, lint, UI and terminal tests; window pictures of both themes
- `validation/14-design-system.md`, a perf-smoke row and the handoff

## Completion criteria

- [ ] The light and the dark theme follow `DESIGN-SYSTEM.md`; System / Light / Dark switches at once without restarting sessions or terminals.
- [ ] The token test and the contrast checks pass; the shell views use no colours outside `DesignTokens`.
- [ ] The window has the Islands layout (top bar, islands, gaps as resize handles, status bar, split) and keeps the phase 03 behaviour and minimum size.
- [ ] The terminal uses the theme palette and SF Mono; a live switch keeps the run and the input; Claude Code and Codex readability in both themes is recorded.
- [ ] The user confirmed the comparison with PhpStorm in Islands Light and Islands Dark.
- [ ] perf-smoke is recorded and compared with phase 03.

Related criteria: A35, A33; A04–A09 must still hold.

## Out of scope

- Custom-drawn native controls, the high-contrast theme, user themes, a font setting (`DESIGN-SYSTEM.md`, "Out of scope").
- Agent statuses and their colour mapping (phase 04), editor syntax colours (phase 06), diff colours (phase 07).
- Restyling the HTML mockup.
