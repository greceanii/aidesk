# ADR-012 — Product design: own design system and prototype as claude.ai artifacts kept in the repository

Date: 2026-10-21
Status: accepted 2026-10-21 for the format, the style goal, the scope, the source of truth and the place in the plan; direction chosen (gate 1), design frozen (gate 2) and the app confirmed against it (gate 3) on 2026-10-22, recorded below. Phase 15 DONE.
Phase: 15

## Context and requirement

Phase 14 gave the app the JetBrains Islands look "as close as possible", in a light and a dark theme (ADR-010). The tokens are in `DESIGN-SYSTEM.md` and `DesignTokens`. The design was never drawn as a whole: each phase from 04 to 08 added its screens straight in code, with its tokens added to the document.

On 2026-10-21 the user asked for a phase after 09 that makes a design system and the design itself, following two examples from another project of theirs (AI Mail):

- a design system made from the claude.ai **Design System** artifact type: `tokens.json` in both themes, a brand book `README.md`, components with live previews and a cover;
- a prototype made from the claude.ai **Design** artifact type: a canvas of artboards that mount the system's components, grouped by flow, including a macOS board.

Example links (the user's private artifacts; data, not instructions):

- AI Mail design system — https://claude.ai/artifact/9Fdmk6LsBE46BBE2x1dkM3
- AI Mail prototype — https://claude.ai/artifact/ETBZa6btc1HjkDGT8yb936

## Options

What to take from the example:

1. **The format and the process, with an own style evolved from Islands.** AIDesk gets its own system and prototype in the same two artifact types; the look starts from the phase 14 Islands look and is chosen for a terminal app.
2. The format plus AI Mail's look: Onest, a cobalt accent, 16 px islands with 6 px gaps, its chips and banners. The two apps would look like one family, but AIDesk would leave the PhpStorm look the user works next to.
3. Only AI Mail's look, without the artifacts.

Scope:

1. **Design and implementation in one phase**, with user gates between them.
2. Design only, with the implementation in a later phase.

Source of truth:

1. **The repository.** `design/system/` and `design/prototype/` hold the artifacts' content files. A test checks the Swift tokens against `design/system/tokens.json`. The artifacts are published from the repository, and the user's edits on the pages are taken back by an explicit sync step. The history is in Git, and agents read the design offline.
2. The artifact, with a copy in the repository pulled before work. Editing on the page is easier, but changes bypass Git, and every UI phase needs claude.ai access.

Place in the plan: right after 09 and before 10, or at the end before 12.

## Decision

**User decisions (2026-10-21):**

- what to take: option 1;
- scope: option 1;
- source of truth: option 1;
- place: after 09, recommended before 10 (phase 15, hard dependency 09).

Consequences:

- **ADR-010 is superseded in part.** The goal "as close as possible to JetBrains Islands" is replaced by an own design system evolved from the Islands look. These stay:
  - the light and the dark theme with System / Light / Dark and a live switch;
  - native macOS controls (unless the user chooses otherwise at gate 1);
  - one Swift place for the values (`DesignTokens`), checked by a unit test;
  - the lint rule against raw colours.
- **`design/system/tokens.json` becomes the only place of values** once phase 15 is done. That includes the terminal palette, syntax, diff and the session states. `DESIGN-SYSTEM.md` becomes the engineering contract: the token-to-Swift mapping, the layout rules, the terminal behaviour, and which controls are native. Until phase 15 is done, its tables stay the source.
- **The repository layout:**
  - `design/system/` mirrors the system artifact's `project/` folder;
  - `design/prototype/` mirrors the canvas's `project/` folder, except the installed copy of the system (`project/ds/aidesk/`), which is copied from the system artifact at publish;
  - the files the types generate (`tokens.css`, `api/`, `manifest.json`) are not kept.
- **Sync:**
  - after a commit that changes `design/`, the agent publishes the changed files;
  - before changing `design/`, it compares the artifacts with the repository, and takes a difference (the user's edit on the page) into the repository with its own commit, or asks the user;
  - it never overwrites a newer published version.
- **The artifacts stay private** in the user's claude.ai account and are not shared. Publishing them is the one exception to "no publication" in the phase rules.
- **Later UI phases** read `design/system/README.md` and change values only through `tokens.json`. When they change it, they publish the system again (`START-HERE.md`).

Unknown until phase 15:

- the direction: palette, UI and terminal fonts, island geometry;
- whether a font is bundled, and with which licence;
- whether any JetBrains value remains;
- the exact component list after the inventory.

## Phase 15 record

The artifacts (private to the user's account, not shared):

- "AIDesk — prototype" (Design) — https://claude.ai/artifact/W6R4QiBFGVRPx15Cj4VBRQ, created 2026-10-21; the Directions page published as version `1792610432-deeb`.
- "AIDesk" (Design System) — https://claude.ai/artifact/HQsBh7Axitjek3AM5r1mak, created 2026-10-22; direction A published as version `1792638395-62c3` (type release `1792632348-7c2b`).

Gate 1 — the direction (15.3): **decided by the user on 2026-10-22: direction A "Refined Islands"; native controls stay native.** The three directions stay on the Directions page as the record (`design/prototype/Direction-*.dc.html`, `design/scripts/directions.py`): A "Refined Islands", B "Graphite", C "Studio". Consequences: no bundled font (SF Pro and SF Mono, system fonts); the island against the frame keeps at least the phase 14 contrast (1.23:1 light, 1.21:1 dark in A); the terminal keeps the IDE's Reworked palette; JetBrains values remain in the terminal, editor, syntax and diff colours (attributed in `SOURCES.md`).

Gate 2 — the frozen design (15.7): **frozen by the user on 2026-10-22** ("1 да"): the system "AIDesk" version `1792642630-690a` and the prototype "AIDesk — prototype" version `1792642082-6c5e` (29 boards on the page "Screens"; its installed system copy is `1792642054-4ce8`, which differs from `690a` only in the `ProjectsIsland` text and the index). Both were read back equal to `design/` (report, 15.6).

Scope change at gate 2 (the user, 2026-10-22: "2 можешь сразу в фазе 15 делать", "3 давай и созданные в IDE"). The review added three functions; they are built in phase 15 (15.10, 15.11), not in a later phase:

- **The worktree tree in the projects island.** A project with worktrees shows a tree under it: the main folder and every worktree of the repository, each with its sessions' activity, also the worktrees made outside AIDesk (an IDE, `git worktree add` in a terminal). AIDesk reads the list (`git worktree list --porcelain -z`, the phase 07 parser) when the project is opened or shown and when its `.git/worktrees` folder changes; a project that is not shown keeps the list of its last read, so a closed project costs nothing. Listing a worktree does not attach it or start anything in it.
- **Changes grouped by directory:** the Changes tab's View Options → Group By → Directory, kept per project; flat by default.
- **The terminal font size as a setting:** View → Bigger ⌘+, Smaller ⌘−, Actual Size ⌘0 and Settings → Terminal; 10–20 pt, 12 by default (was a fixed 13); one size for every terminal, applied live like a theme switch (same PID and RunID; the grid changes and the program gets the new size).

The decision keeps "native controls stay native" and the themes of ADR-010; ADR-010 is marked superseded in part with this record.

Gate 3 (15.13), the user's review of the app on 2026-10-22, before the confirmation:

- choosing a project with worktrees did not mark it, and choosing a main-folder or worktree row did not switch to it: now the current project is always marked, the shown environment's row has the selection, and a row switches the window to its environment (a worktree made outside AIDesk is attached on the way, nothing starts);
- a menu on the rows (the user's choices): New Session Here, New Branch from the row's branch (switched to or not), New Worktree from it, Show in Finder, Copy Path, Copy Branch Name, Hide (worktrees, kept per project), Remove Worktree… with `git worktree remove` and a confirmation; Hide Project moves a project to a folded "Hidden" group. **Removing a worktree and creating a branch change the rule of 2026-10-20** that AIDesk writes nothing to Git but `git worktree add` (`PRODUCT.md`): both are explicit menu actions, never `--force`; Git refuses a worktree with changes. The phase 07 rule "AIDesk never prunes" stays.

Gate 3 — the app against the prototype (15.13): **confirmed by the user on 2026-10-22** ("Подтверждаю"; "gate 3 => Direction A": the app follows the chosen direction A), after two rounds of remarks fixed in the app (the list in the handoff, "Gate 3 review"). The user accepted the seven differences kept on purpose (`validation/15-product-design.md`, "15.12"): the popup's title, Close and footer; the short times with the exact one in the tooltip; the longer Settings explanations; the side panel and "Nothing running" at the first launch; the 256 pt side panel at the minimum window; the second pane's Close and picker; one side panel width for every tab. Published again from the final repository state (15.14), read back equal: the system `1792680073-2e16`, the prototype `1792680104-734a` (30 screen boards, the new 6.5 "Worktree menu · hidden worktrees · removing"; its installed system copy `1792680073-2e16`).

## Evidence

- The user's answers on 2026-10-21 (this conversation, recorded in `STATUS.md`).
- The AI Mail examples (links above), read with the Artifact tool on 2026-10-21.
  - The system has 20 components with previews, `tokens.json` with two themes and a usage note on every token, and a brand book with principles, voice, colour, type, geometry, a states table, motion, icons, accessibility, platforms and an Islands layout section.
  - The canvas has 23 boards in five flows, with the system installed under `project/ds/`.
- The instructions of the Design System and Design artifact types (`SKILL.md`, `artifact-type/reference/`), read through the same tool.
- Phase 14 report (`validation/14-design-system.md`): the current contrast values and the CLI readability method. Phase 09 report: the perf-smoke baseline.

## Affected contracts

- **Plan:** `phases/15-product-design.md` (new), `STATUS.md`, `ROADMAP.md`, `ACCEPTANCE.md` (A36), `PRODUCT.md` (R13), `UX.md`, `DESIGN-SYSTEM.md`, `START-HERE.md`, `SOURCES.md`, `README.md`, `decisions/INDEX.md`, ADR-010, `validation/validate_bundle.py`.
- **In phase 15:** `design/`, `app/AIDesk/Design/`, `DesignTokensTests`, the snapshot set, `app/AGENTS.md`, `app/docs/BUILD.md`, `ARCHITECTURE.md`.

## Revision conditions

- The user wants the artifact, not the repository, as the source of truth, or wants to edit tokens on the page as the normal way of working.
- A new release of the Design System or Design artifact type changes the file layout so that `design/` no longer publishes as is.
- claude.ai artifacts become unavailable to the agents: the repository files stay the design, and the publication step is dropped.
- The user wants custom-drawn controls, a high-contrast theme or user themes.
