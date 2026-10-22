# ADR-010 — Design system: JetBrains Islands look, light and dark

Date: 2026-10-15
Status: accepted 2026-10-15 — Islands look with native macOS controls; superseded in part by [ADR-012](ADR-012-product-design.md): decided 2026-10-21, in effect from the frozen design of 2026-10-22 (phase 15) — the goal "as close as possible to Islands" gives way to the own design system "Refined Islands" with its values in `design/system/tokens.json`; the themes, native controls, one Swift place for values, the token test and the lint rule stay
Phase: 14

## Context and requirement

After phase 03 the window uses the macOS system colours, native split-view dividers and SwiftTerm's default terminal colours. The user asked for a light and a dark theme and for a design system "as close as possible" to the JetBrains Islands theme — the look of the PhpStorm they work in today (`references/phpstorm-workflow.jpg`, Islands Light). The UI phases after 03 (04 attention, 06 editor, 07 diff, 08 timeline) build on whatever style exists, so the style is settled before them.

Islands is defined by JetBrains in open sources (Apache 2.0): two theme JSON files with the palette and the `Island.*` keys, the editor schemes with the terminal colours, and the tab painter. The values are listed in `DESIGN-SYSTEM.md`.

## Options

Depth of the copy:

1. **Islands look, native controls** — window background, islands, gaps, radii, palette, tabs, popups, status bar and terminal as in Islands; native macOS buttons, fields, menus, alerts and window controls tinted with the Islands accent. About 90% of the visual similarity — what makes Islands recognisable is the islands, the palette and the tabs — with native keyboard, focus and VoiceOver behaviour.
2. **Full copy** — additionally custom-drawn buttons, text fields, checkboxes, scroll bars and a tool-window icon stripe. The closest look, but much more code, and every custom control has to re-implement focus, keyboard and accessibility behaviour that macOS gives for free.

Where the tokens live:

1. **One Swift file (`DesignTokens`)** with light / dark pairs resolved by dynamic `NSColor`, a few components (island, tab, popup), and the token tables in `DESIGN-SYSTEM.md`, checked against the code by a unit test. Easy for agents to read and review, easy to test for contrast.
2. **Xcode asset catalog colour sets** — the standard Xcode way, but 60+ JSON files with diffs that are hard to review and an awkward contrast test.
3. **A JSON token file with a generator for Swift and for the mockup's CSS** — one source for the mockup and the app, but an extra tool for a mockup that is no longer the visual reference.

Terminal font: JetBrains Mono (the IDE's font, OFL, would be bundled) or SF Mono (system, nothing bundled).

## Decision

**User decision (2026-10-15): depth option 1, tokens option 1, SF Mono.**

- Light and dark themes with a System / Light / Dark choice in the View menu; System is the default. A switch is immediate and never restarts a session.
- `DESIGN-SYSTEM.md` is the source of truth for colours, geometry, type and layout; the code keeps every value in `DesignTokens`; a unit test compares the two.
- Islands layout: opaque islands on the window background, 10 pt radius, 5 pt gaps that act as resize handles; the project header moves into the top bar; the split shows two terminal islands.
- The terminal takes the palette of the IDE's default (Reworked) terminal from the Default / Darcula schemes (phase 14 check, user decision 2026-10-15: not the Classic terminal's console colours) and SF Mono 13; on a switch the palette is installed in every live terminal and SwiftTerm notifies programs that subscribed to colour-scheme updates (mode 2031, OSC 10/11).
- No JetBrains name, logo or icons; the colour values are attributed in `SOURCES.md`.
- The HTML mockup keeps defining layout and behaviour; it is not restyled.

Unknown until phase 14: how Claude Code and Codex look on the light background and whether they follow a live switch. The app does not change their configuration; if one of them is hard to read, the phase records it and gives the user the CLI's own setting.

## Evidence

- JetBrains `intellij-community` at `cc8a0a837382f0d9ea7fca7602533a2f0e6cf7a9` (paths in `DESIGN-SYSTEM.md`, "Sources").
- IntelliJ Platform SDK, "Supporting Islands theme" (key meanings, arc and gap conversion, recommended 1.20:1 contrast between islands and the window background — Islands Dark itself has 1.18:1).
- SwiftTerm 1.99.0 (2dad6a1) sources in the app build: `updateColorScheme`, `notifyColorScheme`, OSC 10/11/12 replies, `CSI ? 996 n`.
- Contrast of the chosen pairs (WCAG formula): `textPrimary` on islands 21:1 light / 11.6:1 dark, `textMuted` 6.1:1 / 6.8:1, terminal text 21:1 / 9.4:1 (phase 14 check).

## Affected contracts

`DESIGN-SYSTEM.md` (new), `UX.md` (visual reference), `START-HERE.md` (mandatory reading for UI phases), `PRODUCT.md` (R13), `ACCEPTANCE.md` (A35), `SOURCES.md`, `phases/14-design-system.md`, `STATUS.md`, `ROADMAP.md`, `validation/validate_bundle.py`; in the app — the shell views of phase 03 and the terminal setup of phase 02.

## Revision conditions

- The user wants the full copy (custom controls) or a high-contrast variant / the macOS "Increase contrast" setting supported.
- JetBrains changes the Islands palette or geometry in a way the user wants to follow — update `DESIGN-SYSTEM.md` from the new commit first.
- Claude Code or Codex is unreadable in one theme with no CLI-side setting to fix it.
- A SwiftTerm update changes the colour or colour-scheme API (ADR-003).
