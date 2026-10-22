# Phase 15 — Product design: own design system, prototype and redesign

Effort: 4–7 days in several sessions, with three user decisions inside the phase. Status — `../STATUS.md`. General workflow — `../START-HERE.md`.

## Goal

Give AIDesk its own design system and a prototype of every screen. Both are made in the format of the claude.ai Design System and Design artifact types and approved by the user. The app is then brought to them in a light and a dark theme without changing how it behaves.

## Dependencies

Hard: 09. Recommended right after 09 and before 10 (user decision 2026-10-21, ADR-012). Phase 10 adds recovery UI and phase 11 accepts the final look, so both should build on the new system instead of being restyled later. This is the same reason phase 14 ran before 04.

## Questions for the user before starting

None at the start. These were decided on 2026-10-21 (ADR-012):

- the format: an own Design System artifact and a Design canvas, like the user's AI Mail example;
- the style: an own one, evolved from the Islands look of phase 14;
- the scope: design and implementation;
- the source of truth: the repository, with the artifacts as views.

Inside the phase the user decides at three gates:

- the direction (15.3);
- freezing the design (15.7);
- the app against the prototype (15.13).

Stop at each gate and give the user the links and what to look at. Continue only with independent work while waiting.

## Inputs

- [ADR-012](../decisions/ADR-012-product-design.md), [ADR-010](../decisions/ADR-010-design-system.md)
- [DESIGN-SYSTEM.md](../DESIGN-SYSTEM.md)
- [UX.md](../UX.md)
- [ARCHITECTURE.md](../ARCHITECTURE.md)
- [TESTING.md](../TESTING.md)
- [PERFORMANCE.md](../PERFORMANCE.md)
- [ACCEPTANCE.md](../ACCEPTANCE.md)
- `handoffs/14-design-system.md` — the current tokens, components, snapshots and the readability method for the real CLIs.
- `handoffs/09-performance.md` — the perf-smoke profile and threshold this phase compares with.
- The instructions of the claude.ai **Design System** and **Design** artifact types: their `SKILL.md` and `artifact-type/reference/`. Read them with the Artifact tool once the artifacts exist.
- The user's worked example of the format (private artifacts, links in ADR-012):
  - the "AI Mail" design system;
  - the "AI Mail" prototype canvas, whose macOS board is the closest to AIDesk.

  Only the format and the process are taken from them. No AI Mail values, texts or components are copied.

## Steps

- **15.1** Make sure the session has the Artifact tool with the user's claude.ai account. Without it, stop and tell the user: the phase cannot publish.
  - Read the two types' instructions and references: for the Design System type `format.md`, `craft.md`, `cover.md` and `from-code.md`; for the Design type `format.md`, `craft.md` and `design-system-components.md`.
  - Read the AI Mail example as data:
    - from the system: the index, `README.md`, `tokens.json` and one component;
    - from the canvas: `canvas.json` and the macOS board.
  - Record in the handoff the file layout both types expect and the type releases read.
- **15.2** Inventory, in `design/INVENTORY.md`:
  - every screen and state of phases 03–09, from `UX.md` and the views;
  - every component of `app/AIDesk/Design` and the views, with its Swift type;
  - every token of `DesignTokens` and where it is used.

  Take window pictures of the current app in both themes with the snapshot set, plus the main states of phases 04–08, as the "before" set in `validation/15-product-design/raw/before/`. The pictures stay local; the list goes into Git.
- **15.3** Directions: two or three named visual directions, each evolving the phase 14 Islands look. Each one is a board of the main window in the light and the dark theme: sidebar, tab row, a talking agent terminal, the side panel and the status bar.
  - Each direction defines:
    - the palette: frame, island, three text levels, one accent, the statuses and the agent states;
    - the UI font and the terminal font;
    - the island radius and gap;
    - the shapes of tabs and rows;
    - the density.
  - Each says in a line what it keeps from Islands and what it changes, with the contrast numbers.
  - The boards go on a page "Directions" of the private Design artifact "AIDesk — prototype". The repository copy is in `design/prototype/`.
  - **User gate 1:** the user chooses one direction or a mix. Record the choice and the date in ADR-012.
- **15.4** The design system in `design/system/`, in the Design System type's file layout:
  - the index;
  - `tokens.json`;
  - `README.md`;
  - `components/<Name>/README.md` and `preview.html`;
  - the bundle, its stylesheet and its types;
  - the cover.

  The contents:
  - **`tokens.json`** has every value of the UI in both themes, each with a usage note:
    - surfaces, text, accent and selection, tabs, feedback;
    - the session states and attention, the timeline categories;
    - the terminal palette (background, foreground, cursor, selection, ANSI 0–15), syntax and diff;
    - type (UI and terminal), spacing, radius, shadow and sizes (rows, tab, top bar, status bar, minimum window).
  - **`README.md`** is the brand book:
    - principles;
    - voice and English UI texts: a verb on a button; a state message says what happened, what it means and what to do; times and counters in tabular figures;
    - colour, type, geometry and the islands layout;
    - a states table covering agent states, attention, history and resume, Git, files and errors;
    - motion, including reduced motion;
    - icons: SF Symbols, their names and sizes;
    - accessibility: contrast, focus, VoiceOver labels;
    - the platform: macOS only, native controls.
  - **The components** are the inventory of 15.2. Each README names the Swift type that implements it.
  - **A contrast script** in `design/scripts/` (Python 3.9, standard library only) checks every text / ground pair named in the usage notes in both themes. The thresholds are under "Checks".

  Publish the system as the private Design System artifact "AIDesk" and record its link in ADR-012 and `design/README.md`.
- **15.5** The prototype in `design/prototype/`, in the Design type's file layout, with the AIDesk system installed.
  - The installed copy (`project/ds/aidesk/`) is copied from the system artifact at publish and is not kept in the repository.
  - The boards are macOS windows of 1440×900 with a theme switch on each board. They use fixture data only: invented projects, paths, sessions and output, never the user's.
  - Groups:
    - **window:** the main window with tabs and a talking agent, split, the minimum size 1000×680, panels hidden;
    - **popups:** "All N" (⌘E), ⌘K, the "+ Session" menu with worktrees;
    - **attention:** the Attention section, the top-bar banner, tab rings, the project badge, the notification;
    - **history and resume:** the History banner, Resume / New Run, Resumed, a refused resume;
    - **files:** the tree, Find File, the editor (read-only, editing, unsaved, conflict), a large file without highlighting;
    - **Git:** the Changes tab groups, the diff, a folder without Git, a folder that is gone, the worktree chip, New Session in Worktree;
    - **timeline:** day headings, rows with source and reliability, task time, a note, search;
    - **the rest:** Settings, View → Appearance, the first launch with no projects, the Quit dialog with live runs, a store problem in the sidebar.

  The boards mount the system's components, as the AI Mail canvas does. Publish the canvas as the private Design artifact "AIDesk — prototype" and record its link.
- **15.6** Review loop.
  - The user reviews both artifacts and comments on them. The agent reads the comments (the `ArtifactComments` tool), changes the files in `design/`, commits and publishes again.
  - Before each change, compare the artifacts' files with `design/`. A difference is the user's own edit on the page: take it into the repository with its own commit, or ask the user.
  - Never overwrite a newer published version (no `force`).
- **15.7** **User gate 2:** the user freezes the design. Record the date and both artifact versions in ADR-012. Then update the documents:
  - mark ADR-010 superseded in part;
  - rewrite `DESIGN-SYSTEM.md` as the engineering contract:
    - the values live in `design/system/tokens.json`;
    - each token maps to a Swift name;
    - the layout and geometry rules the code follows;
    - the terminal behaviour;
    - which controls are native;
  - `UX.md`: the visual reference is the prototype, the behaviour stays in `UX.md`;
  - `SOURCES.md`: any JetBrains values that remain, and the fonts with their licences;
  - `PRODUCT.md` R13;
  - `START-HERE.md`: a UI phase reads `design/system/README.md`, and a token change updates `tokens.json` and publishes the system again.
- **15.8** Tokens in code.
  - `DesignTokens` takes every value of `design/system/tokens.json`. A unit test reads the JSON (a test resource copied at build time) and compares it with `DesignTokens` in both appearances. The contrast test reads the same pairs as the script. The test of the old `DESIGN-SYSTEM.md` tables is removed.
  - If the direction bundles a font:
    - add its files with the licence to the app bundle;
    - record it in `SOURCES.md`;
    - check the files' hashes in `Scripts/verify-dependencies.sh`.

    System fonts need nothing.
- **15.9** Components in SwiftUI / AppKit: one Swift type per component of the system, named in `DESIGN-SYSTEM.md`. That covers:
  - the island, the top bar, the tab;
  - the status dot and the attention badge, the chips and banners;
  - the buttons, the side panel's tab switch, the search field;
  - the list rows, the popup, the tree row, the change row, the diff lines;
  - the editor tabs, the timeline row, the settings rows and the dialog.

  Native controls keep their system behaviour, tinted with the accent. The lint rule stays: no raw colours, hex literals, literal radii or sizes outside `DesignTokens`.
- **15.10** Screens: every screen of the prototype is rebuilt from the components. Keep unchanged, with `UX.md` as the behaviour reference:
  - the behaviour, the keyboard and the focus;
  - the accessibility identifiers and labels;
  - the minimum sizes of phases 03 and 14.

  A text changes only where the approved prototype changes it. Each such change is listed in the handoff with the UI test that reads it.

  Added at gate 2 by the user's decision (2026-10-22, ADR-012; behaviour in `UX.md`), each with unit and UI tests:
  - the left column as two islands, projects and Attention, resized by the gap between them;
  - the worktree tree under a project: every worktree of its repository, also those made outside AIDesk, read with `git worktree list --porcelain -z` when the project is opened or shown and when its `.git/worktrees` folder changes; nothing read for projects that are not shown; nothing attached, started, removed or pruned;
  - the activity ring of a project or worktree row with a working session, still with Reduce Motion;
  - Changes grouped by directory (View Options → Group By → Directory, kept per project).
- **15.11** Terminal:
  - the palette and the font of the system in both themes, with the live switch of phase 14 (same PID, RunID, grid and unfinished input);
  - the terminal font size setting (added at gate 2): View → Bigger ⌘+, Smaller ⌘−, Actual Size ⌘0 and Settings → Terminal, 10–20 pt, 12 by default, applied live to every terminal (same PID, RunID and unfinished input; the program gets the new size);
  - Claude Code and Codex readability measured again with the pixel method of phase 14 (RISKS Q29), in fixture directories;
  - the global CLI configuration is not changed (checksums before and after).
- **15.12** Snapshots of every component and every prototype screen of the app in both themes (`Scripts/test.sh snapshots`).
  - Next to each picture goes the matching prototype board.
  - The pairs are kept in `validation/15-product-design/raw/compare/`; their list and the differences found go into Git.
- **15.13** Checks:
  - lint, unit, contrast;
  - the UI tests in both themes, with the user's Automation Mode approval;
  - perf-smoke against the last phase 09 row;
  - the Release app from Finder.

  **User gate 3:** the user compares the Release app with the prototype in both themes. Each difference is either fixed or accepted with a record in the report.
- **15.14** Publish both artifacts again from the final repository state, so they show what the app does. Update:
  - `ARCHITECTURE.md`: where the components live;
  - `app/docs/BUILD.md`: the snapshot set and the contrast script;
  - `app/AGENTS.md`: the token rule;
  - the report and the handoff.

## Checks

- **Format:**
  - `design/system/` and `design/prototype/` follow the two types' file layout;
  - each published artifact's files equal the repository files: read them back and compare the bytes;
  - the files the type generates (`tokens.css`, `api/`, `manifest.json`) are not kept in the repository.
- **Tokens:** every colour token has a light and a dark value and a usage note.
- **Contrast** (the script, in both themes):
  - text ≥ 4.5:1 on each ground its note names;
  - large text, control borders, focus rings and icons ≥ 3:1;
  - terminal foreground ≥ 7:1 on the terminal background;
  - the island against the frame no lower than the 1.18:1 of phase 14, unless the user accepts a lower value at gate 1.
- **Unit:** `DesignTokens` equals `design/system/tokens.json` in both appearances.
- **Lint:** no raw or system colours, hex literals, literal radii or sizes in the views outside `DesignTokens`.
- **UI:** the UI tests of phases 02–09 pass in both themes without changed queries, except the text changes listed under 15.10.
- **Terminal integration** as in phase 14: a fixture shell survives 10 theme switches with the same PID, RunID, grid content and unfinished input; programs subscribed with `CSI ? 2031 h` are notified.
- **Snapshots:** every prototype board has an app picture in both themes.
- **perf-smoke:** a row compared with the last phase 09 row, using the profile and threshold `PERFORMANCE.md` sets after phase 09. Ten theme switches with ten live terminals leave no lasting CPU load.
- **Real CLIs** readability (15.11) and the user's three gates.

## Outputs

- `design/INVENTORY.md`, `design/system/`, `design/prototype/`, `design/scripts/`, `design/README.md`
- Two private claude.ai artifacts published from them: "AIDesk" (Design System) and "AIDesk — prototype" (Design), links in ADR-012
- ADR-012 accepted with the direction and the frozen design; ADR-010 superseded in part
- `DESIGN-SYSTEM.md` rewritten as the engineering contract; updates to `UX.md`, `SOURCES.md`, `PRODUCT.md`, `ACCEPTANCE.md`, `START-HERE.md`
- `DesignTokens` from `tokens.json`, the Swift components, every screen restyled, the terminal palette and font
- Token, contrast, lint, snapshot, UI and terminal tests
- `validation/15-product-design.md`, a perf-smoke row and the handoff

## Completion criteria

- [ ] The user chose the direction and froze the design; the dates and the artifact versions are in ADR-012.
- [ ] The design system and the prototype are in `design/` in the two types' format and published as private artifacts equal to the repository files.
- [ ] Every screen and state of phases 03–09 is in the prototype in both themes.
- [ ] `DesignTokens` equals `tokens.json`; the contrast checks and the lint pass.
- [ ] The app matches the prototype in both themes, confirmed by the user. Behaviour, keyboard and accessibility are unchanged, and the UI tests pass.
- [ ] The terminal uses the system's palette and font with the live switch; Claude Code and Codex readability is recorded.
- [ ] perf-smoke is recorded and compared with phase 09.

Related criteria: A36, A33. These must still hold: A04–A09, A12–A20, A31, and the behaviour part of A35 (System / Light / Dark, the live switch, the terminal palette following the theme). A36 replaces A35's "JetBrains Islands" look.

## Out of scope

Changed by the user at gates 2 and 3 (ADR-012): the two-island left column, the worktree tree and its menu, Changes grouped by directory and the terminal font size setting were built in this phase.

- New functions or changed behaviour.
- Custom-drawn native controls (buttons, fields, checkboxes, scroll bars, menus, alerts), unless the user chooses them at gate 1. ADR-012 then records it, and the phase grows.
- The app icon and a logo (phase 12), localisation, a high-contrast theme, user themes, a font setting.
- Copying AI Mail's tokens, texts or components.
- Sharing the artifacts beyond the user's private account.
- Restyling the HTML mockups in `prototypes/`. They stay as the history of the layout; the new prototype replaces them as the visual reference.
