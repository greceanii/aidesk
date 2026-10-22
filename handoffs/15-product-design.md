# Phase 15 handoff — product design: own design system, prototype and redesign

Updated: 2026-10-22
Status: DONE
Phase file: [phases/15-product-design.md](../phases/15-product-design.md)
Phase start commit: 29d13b6 (branch `phase-15`, created from `main` fast-forwarded to `origin/main` 29d13b6 — the merges of PR #12 with phase 09 and PR #13 with the plan of this phase)
Last commit: see `git log`
Actual effort: sessions — 1, days — 1

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 15.1 | DONE | this handoff, "Artifact types read (15.1)" | The Artifact tool works with the user's account; both types' instructions and references read; the AI Mail example read as data |
| 15.2 | DONE | `design/INVENTORY.md`; report T02 (38 "before" pictures) | |
| 15.3 | DONE | c8f80a7; prototype version `1792610432-deeb`; report T03 | Gate 1 decided by the user on 2026-10-22: **A · Refined Islands**, native controls stay native (ADR-012) |
| 15.4 | DONE | d0563fc; system version `1792638395-62c3`; report T04 | 94 colour tokens (both themes, notes naming grounds), type, spacing, radius, size, stroke, opacity, shadow; brand book; 36 components; cover; contrast 220 pairs pass |
| 15.5 | DONE | 384cd77, prototype version `1792639036-5b27`; report T05 | 28 boards on the page "Screens" (8 groups), each with a light / dark switch, mounting `AIDesk.*`; the system installed as `ds/aidesk` (system version `1792639001-347e`) |
| 15.6 | DONE | review rounds in "Review (15.6)" | The user said the design edits are done (2026-10-22); both artifacts equal the repository |
| 15.7 | DONE | 9133454 (the worktree text); the 15.7 documents commit | Gate 2 decided by the user on 2026-10-22: frozen at system `1792642630-690a`, prototype `1792642082-6c5e`; the three new functions built in this phase; the tree lists every worktree, also made in an IDE |
| 15.8 | DONE | the 15.8 commit | `DesignTokens` = `tokens.json` (94 colours, 40 metrics, 11 type styles, 1 opacity); `AccentColor` light / dark; `tokens.json` a resource of `AIDeskTests`; `DesignTokensTests` compares every token in both appearances and checks the 110 named contrast pairs; no font bundled |
| 15.9 | DONE | 52e560e, 919f52a | Components on tokens: `StatusDot`, `AttentionBadge`, `SectionHeader` (with a count), `SearchEverythingButton` (28 pt, `tabRadius`), list rows' second line `textSecondary`; new `WorktreeRow`, `ActivityRing`, `AttentionIsland`, `LeftColumn`, `ChangeFolderRow`, View Options; literal bar / button sizes replaced by tokens |
| 15.10 | DONE | 52e560e, 919f52a | The left column as two islands; the worktree tree (`WorktreeLists`: `git worktree list` for the shown project, `.git/worktrees` watched); Changes grouped by directory; the Settings → Terminal row |
| 15.11 | DONE | 919f52a | The font size setting live in every terminal (`TerminalFontSetting.change`: SwiftTerm's own font change soft-resets the terminal — a mutation run showed application cursor keys lost; the zero-frame change keeps them). Real CLIs measured without a request (`cli-look`, report T10): readable as in phase 14, Codex's live-switch limitation unchanged (Q29); configs unchanged |
| 15.12 | DONE | 0f04ba5; report T11, "15.12" | 50 pairs in `raw/compare/`; fixed: popup rows, run banner, no-Git banner, panel height, empty list text, the editor's first characters under the line numbers (phase 06 defect); kept differences listed for gate 3 |
| 15.13 | DONE | report T12–T15 | Lint, unit, contrast, perf-smoke (A/B with 29d13b6), UI tests 34 of 34 in both themes, the Release app from Finder checked by the user, gate 3 confirmed by the user on 2026-10-22 with seven differences accepted |
| 15.14 | DONE | report T16; the final commit | Both artifacts published again and read back equal (system `1792680073-2e16`, prototype `1792680104-734a` with board 6.5); `ARCHITECTURE.md`, `app/docs/BUILD.md`, `app/AGENTS.md`, `ACCEPTANCE.md` (A36 met, A35 behaviour part re-checked, A33 row), the report, `STATUS.md` |

## Environment

- Dirty files / changes by other authors: none (clean tree at 29d13b6).
- macOS / CPU / RAM: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB.
- Xcode / Swift / SDK / scheme: Xcode 26.3 (17C529), Swift 6.2.4, SDK 26.2; project `app/AIDesk.xcodeproj`, scheme `AIDesk`.
- Engine / CLI versions: SwiftTerm 1.99.0 (2dad6a1); the CLIs are recorded when 15.11 runs.
- claude.ai artifact types: Design System release `1792603300-3b3a`, Design release `1792603281-0088` (contract 0.2.47 both).

## Artifact types read (15.1)

Read on 2026-10-21 with the Artifact tool (`read` with the type links, `list scope:"types"`):

- **Design System** (`https://claude.ai/artifact/5M7UeXXcx16TP3vzVFNDzd`, release `1792603300-3b3a`): `SKILL.md`, `artifact-type/reference/format.md`, `craft.md`, `cover.md`, `from-code.md`, and the worked example `artifact-type/demo.json`.
- **Design** (`https://claude.ai/artifact/QKN21svewxgyPb6SYRqWnd`, release `1792603281-0088`): `SKILL.md`, `artifact-type/reference/format.md`, `craft.md`, `design-system-components.md`.
- **AI Mail example, as data only** (nothing written, nothing commented): the system `https://claude.ai/artifact/9Fdmk6LsBE46BBE2x1dkM3` (version `1792608949-1210`: `project/design-system.json`, `README.md`, `tokens.json`, `tokens.css`, the components `Islands`, `Button`, `Cover`, `bundle.js` header, `index.d.ts`, and the file list) and the canvas `https://claude.ai/artifact/ETBZa6btc1HjkDGT8yb936` (version `1792608923-bfcb`: `project/canvas.json`, `project/Mac-Inbox.dc.html`, the file list). Only the format and the process are taken.

The file layout both types expect — `design/system/` mirrors the system's `project/`, `design/prototype/` the canvas's `project/`:

```
design/system/                      (Design System artifact, project/…)
  design-system.json                the index: {"v":3,"layout":"files","createdOnFiles",title,namespace,libraries,sections,groups,assetGroups,blobs,docs,lastChange}; sent LAST in a publish
  README.md                         the brand book (no title; usage rules that name tokens)
  tokens.json                       color{themes,tokens[{name,value{light,dark},usage}]}, type{fonts,families,groups[styles]}, spacing/radius/shadow/size {tokens[…]} — lists, never name→value maps
  components/bundle.js              ONE classic script: line 1 /* @ds-bundle: {"format":4,"namespace":…,"components":[…]} */, assigns window.<Ns>, React 18 from window.React
  components/bundle.css             the components' stylesheet (loaded after tokens.css)
  components/index.d.ts             the props as documentation
  components/<Comp>/README.md       guidelines; first sentence = summary
  components/<Comp>/preview.html    line 1 <!-- @dsCard group="…" height=N -->, renders one component
  components/Cover/preview.html     the cover (no README beside it), written last
  (generated by the page, not kept: tokens.css, api/, manifest.json)

design/prototype/                   (Design artifact, project/…)
  canvas.json                       {"v":3,"createdOnFiles",title,launch,pages,boards{path:{x,y,w,h,title,page}},order,notes,designSystems}
  <Board>.dc.html                   one artboard each: <script src="./support.js"></script>, <x-dc> markup, the data-dc-script class
  (installed copy of the system: project/ds/aidesk/… — copied from the system artifact at publish, not kept)
```

Publishing: `root` = `design/system` or `design/prototype` (relative paths under the working directory), `files` maps `project/<path>` → the file; at most 255 paths a call; the index (`design-system.json` / `canvas.json`) read again right before and sent in the last call. The artifacts are private; nothing is shared or pinned.

Conflicts with the phase rules, resolved by the user's request: the Design type says "never verify" (no read-back, no rendering) unless the user asked — the user asked for both (the byte comparison of the published files with `design/` in "Checks", and rendering the boards for 15.12), so both are done.

## Implemented

- `design/INVENTORY.md` (15.2): screens and states of phases 03–09, components with their Swift types, tokens and where they are used.
- `app/Scripts/test.sh`: `snapshots` writes to `AIDESK_SNAPSHOT_DIR` when it is set.

- `design/scripts/contrast.py` (the contrast of every pair the token notes name), `same_files.py` (the repository against a read-back), `directions.py` (the boards of 15.3); `design/README.md` (the folders, the links, the publishing steps).
- 15.3: the private Design artifact "AIDesk — prototype" (https://claude.ai/artifact/W6R4QiBFGVRPx15Cj4VBRQ) with the page "Directions": three boards, each the main window in the light and the dark theme with invented fixture data (projects `lumen-shop`, `harbor-api`, `quill-cms`, `atlas-billing`, `orbit-docs`, `sandbox`; paths `~/work/…`), and a note per direction with what it keeps, what it changes and its contrast numbers:
  - **A · Refined Islands** — the phase 14 look sharpened: islands 10 pt, gap 6 pt, pill tabs with a border, IDE density, blue accent, SF Pro / SF Mono 13, the IDE terminal palette; every text level ≥ 4.5:1 on islands and the frame.
  - **B · Graphite** — colour only for the agents: graphite ink accent (native controls graphite), neutral selection, folder tabs joined to the terminal, full-width square rows, compact (22 pt rows, 36 pt top bar, 4 pt gaps, 8 pt islands), a deeper dark terminal with its own palette.
  - **C · Studio** — warm neutrals, teal accent, roomy (14 pt islands, 8 pt gaps, 28 pt rows, 44 pt top bar), capsule tabs, inset rounded rows, JetBrains Mono 13 in the terminal (SIL OFL 1.1, would be bundled with `SOURCES.md` and hash checks; SF Mono the fallback), a warm terminal palette.

  All three keep native macOS controls; custom-drawn controls are not proposed (the user may ask for them at the gate).

- 15.4: `design/system/` — `tokens.json` (direction A; Swift names are the kebab names in camel case), `README.md` (brand book), `components/bundle.js` / `bundle.css` / `index.d.ts` (`window.AIDesk`, 36 components: native controls drawn as stand-ins), a README and a preview per component, the cover, `design-system.json`; `design/scripts/tokens_css.py`. Published as the private Design System artifact "AIDesk" (https://claude.ai/artifact/HQsBh7Axitjek3AM5r1mak). Values changed against the direction board while writing the tokens (contrast): dark `accent` `#3871E1` (white on it 4.55:1 for native buttons), `control-border` darker (3:1), light `status-neutral` `#7C8088` (3:1 on the frame), dark `file-status-deleted` `#878B93` (3:1 on a selected row).

- 15.5: `design/prototype/` — 28 boards (`design/scripts/prototype.py` writes them once; afterwards the files are the source, a page edit is taken into the file): window (main with a talking agent, split, minimum 1000 × 680, panels hidden), popups (All 24, ⌘K, + Session with worktrees), attention (section, banner, rings, badges; notification), history and resume (history, interrupted + resumed, refused), files (tree and read-only editor, Find File, unsaved, conflict, large file), Git (Changes and diff, no Git, folder gone, worktree chip and sheet), timeline (rows and details, search and a note), the rest (Settings, View → Appearance, first launch, Quit dialog, store problem). Texts follow the app's strings; data invented (`lumen-shop`, `harbor-api`, `quill-cms`, `atlas-billing`, `orbit-docs`, `sandbox`, `~/work/…`). The system got three data props for canvases (`ListRow.dot`, `PaneHeader.chip`, `PaneHeader.pickerLabel`): an `x-import` attribute cannot carry a React node.

## 15.8 notes

- Renamed by the kebab → camel rule: `projectNameFont` → `bodyStrongFont`, `emptyStateTitleFont(Size)` → `emptyTitleFont(Size)`, `emptyStateIconSize` → `emptyStateIcon`, `unselectedTabTitleOpacity` → `tabUnselectedTitleOpacity`. New: spacing steps, `treeIndent`, `barHeight`, `iconButtonSize`, the dot and badge sizes, the default column widths, `attentionIslandHeight`, the window minimum, the terminal size limits, the strokes, `secondaryStrongFont`, `lineNumberFontSize`, `markFontSize`.
- Values that change what the app draws: 41 colours (the direction A palette), the island gap 5 → 6, the terminal font 13 → 12, the dark accent unchanged but the light one `#2E6BE6`. With 6 pt gaps the default widths (240 + 260 + 480) need 1004 pt: at the minimum window the side panel gives 4 pt (`IslandLayoutTests` updated; the board "1.3 Minimum size" draws 476 for the workspace — a difference for 15.12).
- The first full unit run had one failure outside the tokens, `AttentionTests.oneTurnGivesOneNotification` (a 300 ms coalescing window under the full suite's load); it passed when run again with its suite. Watched in 15.13.

## Text changes (15.10) and the UI tests that read them

| Where | Before | After | UI test |
|---|---|---|---|
| Sidebar footer button | "Add Project" | "Add Project…" (visible text; the accessibility label stays "Add Project", identifier `add-project`) | `LaunchSmokeTests` (by identifier) |
| Sidebar | the "Attention" section at the top of the project list | the Attention island under it: header "Attention" with the count, "No session needs you" when empty (rows keep `attention-row`; the island is `attention-island`) | `AttentionUITests` (by identifier) |
| Sidebar group header | "Clients" | "Clients 2" (the count after the name) | — |
| Settings | — | a new section "Terminal" with "Font size" (`setting.terminal.fontSize`) | — |
| View menu | — | Bigger, Smaller, Actual Size | `HotkeyTests` (unit: every shortcut has ⌘) |
| Changes tab | — | a View Options button (`changes-view-options`) with Group By → Directory | — |

Not changed although the board differs (kept on purpose, for gate 3): the Settings explanations stay the app's longer texts; the Attention row's time stays "Today, 14:21" with the exact time in its tooltip (the board shows "14:21").

## Not implemented

Everything from 15.6 on (the review loop runs).

## Review (15.6)

| Round | Comment (thread) | Change | Commit / versions |
|---|---|---|---|
| 1 | The user on the system's Island card (thread `1e844154…`, 2026-10-22): split the left block in two by height like the right one — projects on top, the sessions' activity (finished, needs input…) below | The left column is two islands: projects on top, an Attention island under them (the queue across projects, oldest first, count in the header; one line "No session needs you" when empty); new token `attention-island-height` 200; brand book layout and states, Island / Window / ListRow / SectionHeader cards, all boards; replied on the thread and resolved it | 01c3c5a, d44f83a; system `1792639779-5000`, prototype `1792639807-c7bd`, both read back equal |

| — | A page edit of the system, version `1792640198-0cd1` (lastChange 03:36 "via Claude Code": another session, not this one) | Taken into `design/system/` as is: components `ProjectsIsland` and `AttentionIsland` (the left column's two islands as components), `bundle.*`, `index.d.ts`, the Island / Window cards, README wording; contrast still 220 / 220 | 2e7e776 |
| 2 (open) | The user on `ProjectsIsland` (thread `3d84f750…`, 2026-10-22): when a project has worktrees (also created in the IDE), show a tree under the project — the main folder and each worktree — with their activity | **Waiting for the user:** the auto-reply asked five questions (row text, what activity is, the project row's summary, expanded or folded, a missing / prunable worktree); and a scope question in the chat — this is a new function (listing worktrees not attached in AIDesk means reading `git worktree list` for projects in the sidebar), out of phase 15's scope unless the user moves it in | — |

| — | Page edit `1792640733-681d` (03:45): the worktree tree in `ProjectsIsland` (main folder and worktrees made from AIDesk, each with its activity and badge; the badge of a project only while folded), worktree names in Attention rows | Taken as is | d19f05f |
| 4 (open) | The user on `ChangeRow` (thread `d8cb049a…`, 03:56): sorting of the Changes list by directory or not; screenshots to follow | Nothing changed yet: waiting for the screenshots (the auto-reply describes a "group by directory" toggle with a folder tree inside each group, flat otherwise) | — |
| 3 | The user on `ProjectsIsland` (thread `2d48af2e…`, 03:49): mark a project whose sessions have work under way (a loading sign or similar) | This session made a pulsing dot (569c122) while the page side made an activity ring; the publish was refused (a newer version), and the page's version `1792641068-4b3a` was taken instead of this session's (7651c63). The page side resolved the thread with the ring ("a loading sign", as asked); a dot or a count stays possible on request | 569c122, 7651c63 |

| — | Page edit `1792641711-ee9f` (04:02): Changes grouped by directory (View Options → Group By → Directory, kept per project; no ⌃P), the terminal font size as a setting (10–20 pt, default 12, View → Bigger / Smaller / Actual Size, Settings → Terminal), tokens `terminal-font-size-min` / `-max` | Taken as is (85dde44); this session fixed an empty terminal line's height (`min-height: 1lh`) | 85dde44, e94be06 |
| — | The user (2026-10-22, chat): "the design edits are done, what next?" | The prototype brought to the reviewed system: the left column mounts `ProjectsIsland` / `AttentionIsland` (worktree tree under `lumen-shop`, activity ring, worktree names in Attention), a new board "6.1b Changes grouped by directory", View Options in the Changes tab, the font size in Settings and Bigger / Smaller / Actual Size in the View menu; 29 boards. Both artifacts read back in full: system `1792642054-4ce8` 83 / 83 files equal, prototype `1792642082-6c5e` 33 / 33 equal, installed copy equal. **This is the candidate for the freeze (gate 2).** | e94be06, prototype canvas install |

Two writers work on the system: this session from the repository and the comment auto-replies on the page. Rule kept: a refused publish is never forced; the page's newer version is taken into the repository with its own commit. The prototype's boards are brought to the left-column components once the review settles.

Before round 1 both artifacts were at the versions published last (no page edits). For the app (15.10): the Attention section leaves the projects list for its own island under it, resized by the gap; behaviour and identifiers stay.

## Checkpoint (gate 2, candidate ready) — decided, see "Decisions"

- Candidate: system `1792642054-4ce8`, prototype `1792642082-6c5e` (both equal to `design/` at e94be06 + the install record).
- Waiting for the user: (1) an explicit freeze; (2) the scope of the three new functions the review added (worktree tree in the sidebar, Changes grouped by directory, terminal font size): phase 15 or a separate phase after it; (3) whether the tree also lists worktrees created outside AIDesk (`git worktree list`).

## Checkpoint (gate 2, 2026-10-22, first)

- Done: 15.1–15.5. Both artifacts published from the repository and read back equal: the system "AIDesk" `1792639001-347e`, the prototype "AIDesk — prototype" `1792639036-5b27` (report T04, T05).
- Waiting for: the user's review of both artifacts (comments on the pages or in the chat) and the freeze of the design (15.7). Each comment is answered on its thread; a change goes into `design/` with a commit and is published again.
- After the freeze: 15.7 documents (ADR-012 with the date and both versions, ADR-010 superseded in part, `DESIGN-SYSTEM.md` as the engineering contract, `UX.md`, `SOURCES.md`, `PRODUCT.md` R13, `START-HERE.md`), then 15.8 tokens in code.

## Checkpoint (gate 1, 2026-10-21)

- Done: 15.1, 15.2; 15.3 published (prototype version `1792610432-deeb`, read back and equal to `design/prototype/` — report T03).
- Waiting for: the user's choice of a direction (A, B, C or a mix), and whether a bundled terminal font (C) is wanted. The answer goes into ADR-012 ("Phase 15 record") with the date.
- After the answer: 15.4 — the design system in `design/system/` from the chosen direction, published as the private "AIDesk" Design System artifact.
- Publishing note: `file_path` is published at its path relative to `root`, so a publish runs from a scratch copy with the `project/` level (`design/README.md`, "Publishing"); the first publish from `design/prototype` left a stray root `canvas.json`, removed in the next version.

## Decisions

- **Gate 2 (2026-10-22, the user: "1 да / 2 можешь сразу в фазе 15 делать / 3 давай и созданные в IDE"):** the design is frozen; the three functions the review added (the worktree tree in the projects island, Changes grouped by directory, the terminal font size setting) are built in phase 15 (15.10, 15.11); the tree lists every worktree of the repository, also those made outside AIDesk. Before recording it both artifacts were compared with the repository: unchanged since the candidate. The `ProjectsIsland` text was brought to the decision (9133454) and the system published as `1792642630-690a` (the three changed files read back equal); thread `3d84f750…` answered with the decisions and resolved. The prototype stays `1792642082-6c5e`: its boards already show the tree; its installed system copy `1792642054-4ce8` differs from `690a` only in that text and the index.
- 15.7 documents: ADR-012 (gate 2 and the scope change), ADR-010 status, `DESIGN-SYSTEM.md` rewritten as the engineering contract (no values; the kebab → camel rule without exceptions, so `projectNameFont` becomes `bodyStrongFont` and `unselectedTabTitleOpacity` becomes `tabUnselectedTitleOpacity` in 15.8), `UX.md` (the visual reference, the Attention island, the worktree tree, Changes grouping, the terminal font size and its shortcuts), `SOURCES.md` (the 53 JetBrains colour values that remain, their files, the system fonts), `PRODUCT.md` R13, `START-HERE.md` (rule 5), `STATUS.md`, the phase file (15.10, 15.11). `DesignTokensTests` still reads the old tables of `DESIGN-SYSTEM.md`: it fails until 15.8 replaces it with the test against `tokens.json` (no test run between the two commits).

- **Gate 1 (2026-10-22, the user: "1 A, 2 да"):** direction A "Refined Islands"; native controls stay native. Before recording it the prototype was compared with the repository: a newer version `1792636067-28d0` existed (a release of the type's own files), its `project/` files equal to `design/prototype/` (no edit by the user); no comment threads.

- ADR-012 (accepted 2026-10-21): the format, the style goal, the scope, the source of truth and the place in the plan. The three gates are the user's.
- The user's rules for this phase (2026-10-21, the start of this session): exactly two private artifacts ("AIDesk" Design System, "AIDesk — prototype" Design), not shared, not pinned, nothing else published; the AI Mail artifacts only read; the repository is the source of truth (compare before every change, take the user's page edits with their own commit or ask, never `force`); comments read and answered with `ArtifactComments`; fixture data only in the prototype; rendering the boards for 15.12 allowed, pictures in `validation/15-product-design/raw/`; fonts: system ones need nothing, a bundled one only under OFL or a similar free licence with `SOURCES.md` and hash checks, else ask; behaviour, keyboard, focus, accessibility identifiers and labels unchanged; native controls stay native unless the user decides otherwise at 15.3; real CLIs only in fixture directories, no model requests, config checksums before and after; manual checks and the gates never marked done without the user.

## Checks

Report: `validation/15-product-design.md` (started with 15.2).

## Running and manual checks

Nothing yet.

## Gate 3 review (2026-10-22, the user)

The user's remarks on the app, before confirming gate 3:

1. "when there are worktrees, clicking the project in the sidebar does not make it active" — fixed: the current project is always marked (inactive colour while its tree is open).
2. "clicking a branch or worktree should switch to it and mark which is active" — fixed: a row switches the window to that environment (attached on the way when made outside AIDesk; nothing starts); the empty pane and ⌘T start there (`GitWorkspaceTests.choosingATreeRowSwitchesToItsEnvironment`).
3. "right-click actions (hide, delete) and the like" — the user chose (AskUserQuestion): Remove Worktree… with `git worktree remove` (recommended option), hide a worktree from the tree and hide a project into a "Hidden" group, New Session Here, Show in Finder / Copy Path, Copy Branch Name, and in their words "new branch, new worktree from this branch". Done: `WorktreeActions`, `WorktreeDialogs`, `SidebarVisibility`; core `removeWorktree` / `createBranch` (`WorktreeRemovalAndBranchTests`), app `theWorktreeMenuHidesBranchesAndRemoves`, `hiddenProjectsAndWorktreesAreKept`. The Git write rule of 2026-10-20 is extended (ADR-012, `PRODUCT.md`).

Checks after the changes: lint, core 288, app 244 passed. The UI tests and the Finder launch run again with gate 3.

Second round (the user, 2026-10-22, with a screenshot):

4. "while a worktree is removed for a few seconds nothing shows it" — the row dims, says "removing…" with a spinner and takes no clicks from the click until Git is done (`WorktreeLists.removing`).
5. "I hid some worktrees and cannot find them" — the project row shows an eye with their number; a click shows them dimmed with an eye that unhides each (`HiddenWorktreesToggle`, `hiddenWorktreeCount`).
6. "the session does not stretch over the free room; add margins at the edges" — margins added (`TerminalContainerView.margin`: 8 pt at the sides, 6 pt top and bottom, on the terminal background). The empty room in the screenshot is a **history**: a recording drawn as the CLI printed it at the width of its pane then (narrower, and at 13 pt); a recording cannot be laid out again for a wider pane. A live or resumed session fills the width. Answered to the user.

The user's UI test run on 3dd1761: 33 of 34 — `IslandsUITests.testTheTopBarMovesAndZoomsTheWindow` failed twice (dragging the top bar 60 pt moved the window about 90 pt). Bisected in a scratchpad worktree: passes on 45e8fd0 and fbe87d1, fails on 3dd1761. Cause: the terminal container drew its margin through `wantsUpdateLayer`, which changed how AppKit dragged the window from the top bar. Fixed by painting the layer's background on appearance changes instead; `TerminalHostTests.theMarginFollowsTheTheme`; `IslandsUITests` 4 of 4 again.

## Gate 3 decision (2026-10-22)

The user: "1 проверил ок" (the Release app from Finder), the seven differences kept on purpose all accepted (AskUserQuestion: popup as is, "Today, 14:21", detailed Settings, the first launch as is, 256 pt, the split as is, one side panel width), gate 3 "Подтверждаю", and "gate 3 => Direction A" (the app follows direction A). Recorded in ADR-012. 15.14 then: the worktree tree's hidden and removing states and the eye of hidden worktrees added to the system (`ProjectsIsland`, `ListRow.trail`, `eye.slash`), board 6.5 "Worktree menu · hidden worktrees · removing" added to the prototype (`prototype.py`; the other 29 boards unchanged), both published and read back equal.

## Checkpoint (gate 3, 2026-10-22) — decided, see "Gate 3 decision"

- Done: 15.1–15.12; 15.13 lint, unit, contrast, perf-smoke. The prototype's newer version `1792646601-690d` (after the freeze) has the same 33 `project/` files as the repository: a release of the type's own files, no edit by the user. The system is still `1792642630-690a`.
- Done by the user: (1) `Scripts/test.sh ui` — 34 of 34 in both themes (T14). Waiting for the user: (2) the Release app from Finder; (3) gate 3 — the app against the prototype in both themes, starting from the differences kept on purpose (report, "15.12").
- After the answers: 15.14 — `ACCEPTANCE.md` (A36, A33, A35's behavioural part), both artifacts published again from the repository (the system's component READMEs name their Swift types, c791ad5) and read back, the report, `STATUS.md`, the final commit.

## Next actions

None in this phase. Next ready phase: 10 (`STATUS.md`). The branch `phase-15` is not pushed: the user pushes it and opens the PR.

## Completion criteria

- [x] The user chose the direction and froze the design; the dates and the artifact versions are in ADR-012 (gates 1, 2 and 3 on 2026-10-22).
- [x] The design system and the prototype are in `design/` in the two types' format and published as private artifacts equal to the repository files (T16).
- [x] Every screen and state of phases 03–09 is in the prototype in both themes (30 screen boards, report T05, "15.12").
- [x] `DesignTokens` equals `tokens.json`; the contrast checks and the lint pass (T07, T12).
- [x] The app matches the prototype in both themes, confirmed by the user; behaviour, keyboard and accessibility unchanged except the listed text changes and the functions the user added at gates 2 and 3; the UI tests pass (T14, T15).
- [x] The terminal uses the system's palette and font with the live switch; Claude Code and Codex readability is recorded (T10).
- [x] perf-smoke is recorded and compared with phase 09 (T13).
