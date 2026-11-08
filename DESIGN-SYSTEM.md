# Design system — the engineering contract

AIDesk's look is its own design system, **Refined Islands**, evolved from the JetBrains Islands look of phase 14 ([ADR-010](decisions/ADR-010-design-system.md)) in phase 15 ([ADR-012](decisions/ADR-012-product-design.md)). The design lives in `design/`:

| What | Where | Artifact (private to the user's claude.ai account) |
|---|---|---|
| Every value, in both themes, with a usage note | `design/system/tokens.json` | "AIDesk" (Design System) — https://claude.ai/artifact/HQsBh7Axitjek3AM5r1mak |
| The brand book: principles, voice, colour, type, geometry, layout, states, motion, icons, accessibility | `design/system/README.md` | the same |
| The components, each with its guidelines and a live preview | `design/system/components/` | the same |
| Every screen and state in both themes (the visual reference) | `design/prototype/` | "AIDesk — prototype" (Design) — https://claude.ai/artifact/W6R4QiBFGVRPx15Cj4VBRQ |

Frozen by the user on 2026-10-22 (gate 2): system version `1792642630-690a`, prototype version `1792642082-6c5e`.

This document holds no values. It says how the code takes them: the names, the layout and geometry rules, the terminal behaviour and which controls are native. The behaviour of every screen stays in [UX.md](UX.md).

## The source of values

- **`design/system/tokens.json` is the only place of values.** A change of a colour, a size or a font starts there; `DesignTokens` follows in the same commit; the system artifact is published again (`design/README.md`, "Publishing").
- **One Swift place.** Views read `DesignTokens` (`app/AIDesk/Design/DesignTokens.swift`) and nothing else: no raw colours, hex literals, system colours (`.secondary`, `textBackgroundColor`) or literal sizes for anything a token covers. The lint rule of phase 14 (`app/Scripts/check.sh`) enforces it.
- **A unit test keeps them equal.** `DesignTokensTests` reads `tokens.json` (copied into the test bundle at build time) and compares every token with `DesignTokens` in the light and the dark appearance. The contrast test reads the same pairs as `design/scripts/contrast.py` (the grounds each token's note names) and holds the same thresholds.
- **Contrast.** Text ≥ 4.5:1, marks (status dots, icons, control borders, the focus ring) ≥ 3:1, terminal text ≥ 7:1, an island against the frame ≥ 1.18:1, in both themes. A pair below on purpose says "(below on purpose)" in its note (disabled text, editor line numbers, the ANSI colours).

## Token names in Swift

A token's Swift name is its `tokens.json` name in camel case. No exceptions; a token without a Swift member is a test failure, and so is a member without a token.

| `tokens.json` group | Swift | Example |
|---|---|---|
| `color` | `ThemeColor` with a light and a dark value, a dynamic `NSColor` / `Color` | `text-muted` → `DesignTokens.textMuted`; `ansi-0`…`ansi-15` → `DesignTokens.ansi[0…15]` |
| `type` styles | `<name>Font` (SwiftUI `Font` or `NSFont`) and `<name>FontSize` | `body` → `bodyFont`, `body-strong` → `bodyStrongFont`, `line-number` → `lineNumberFont`, `terminal` → `terminalFontSize` (the default of the setting) |
| `spacing`, `radius`, `size`, `stroke` | `CGFloat` in points (`px` in the file is a point) | `island-gap` → `islandGap`, `row-selection-radius` → `rowSelectionRadius`, `terminal-font-size-max` → `terminalFontSizeMax`, `stroke-focus` → `strokeFocus` |
| `opacity` | `Double`, `<name>Opacity` | `tab-unselected-title` → `tabUnselectedTitleOpacity` |
| `shadow` | none: `shadow-popup` is the designs' stand-in for the system shadow the app uses | — |

The families of `type` are the system fonts: the UI is SF Pro (`Font.system`, `NSFont.systemFont`), the terminal, the editor and values SF Mono (`NSFont.monospacedSystemFont`, `Font.system(design: .monospaced)`). Nothing is bundled. A style's `fontWeight` 600 is `.semibold`; `lineHeight` is what the designs draw, the app uses the font's own line height.

The mappings from app states to tokens are code tables, each with its test (below): a session state to its dot, an attention reason to its feedback kind, a timeline category to its symbol and colour, a syntax token and a file status to their colours.

## Session states

A session's dot in its tab, its popup row, its pane header, the Attention island and the worktree tree: a **filled** dot is what the agent itself reported (a hook or Claude Code's OSC 7501), a **ring** is what the process alone says. The dot is `status-dot-size`; a session that needs the user (an unread attention item) gets an outer `stroke-attention` ring of the same colour, `status-dot-frame` across. Every place that draws a dot also says the state in words, in its text or its accessible value. `SessionStateStyleTests` compares this table with the code.

| State | When | Dot | Token |
|---|---|---|---|
| `working` | The agent works: a prompt was submitted, a tool finished, Claude reported `working` | filled | `statusBrand` |
| `waiting` | The agent asks for a permission or an answer | filled | `statusWarning` |
| `finished` | The agent ended its turn | filled | `statusSuccess` |
| `turnFailed` | The turn ended with an error | filled | `statusError` |
| `idle` | The agent reported that it sits at its prompt: it started, or the user interrupted a turn | filled | `statusNeutral` |
| `running` | The process starts or runs and the agent reported nothing: a shell, hooks off, before the first event | ring (`stroke-ring`) | `statusNeutral` |
| `launchFailed` | The process could not start | ring | `statusError` |
| `ended` | The process ended, never started or was lost | ring | `textDisabled` |

- An unknown status has no alarm colour (`UX.md`): the ring of `running`.
- **The activity ring** (phase 15, `ProjectsIsland`): a project row and a main-folder or worktree row with a session in `working` show, after the name, a 10 pt ring in `statusBrand` with a gap and a `stroke-attention` line, turning once in 0.9 s. With Reduce Motion it is the still `working` dot. It goes the moment no session works; its accessible label is "Agents working"; it repeats what the row's second line says. It animates only while the row is on screen.

The attention reasons use the feedback kinds, for the banner in the top bar and the count badge of a project. The most urgent reason of a project picks the badge's kind. Their text is `textPrimary`; the banner's icon uses the text colour of the same kind (`textWarning`, `textError`, `textSuccess`, `textLink`).

| Reason | Feedback kind |
|---|---|
| `inputRequired` | `warning` |
| `agentError` | `error` |
| `taskCompleted` | `success` |
| `attentionSignal` | `info` |
| `userMark` | `info` |

## Timeline

Each kind of row has an SF Symbol and a colour token (`TimelineStyle.swift`; `TimelineStyleTests` compares the two and checks 3:1 for each against `islandBackground` in both themes). The row's title always names the event.

| Category | Symbol | Token |
|---|---|---|
| `session` | `plus.square` | `textMuted` |
| `run` | `play.circle` | `textMuted` |
| `input` | `return` | `textLink` |
| `output` | `text.alignleft` | `textMuted` |
| `task` | `flag` | `statusBrand` |
| `agent` | `bubble.left` | `statusNeutral` |
| `attention` | `bell` | `statusWarning` |
| `history` | `clock.arrow.circlepath` | `textLink` |
| `resume` | `arrow.uturn.forward.circle` | `textLink` |
| `reattach` | `link` | `textLink` |
| `note` | `note.text` | `textPrimary` |
| `other` | `info.circle` | `textMuted` |

## Editor, syntax, diff and file status

- A `SyntaxToken` kind takes the `syntax-*` token of its name (`.docComment` → `syntaxDocComment`); calls, class references, variables and parameters are `editorForeground`. Colours only: the highlighting never changes the font, so a long line keeps its layout. The colours are dynamic: a theme switch redraws an open document without touching its text, undo history or the highlighting already done.
- The unified diff paints removed lines `diffDeletedBackground`, added lines `diffInsertedBackground` (also inside a change that does both), marks such a block in the line-number gutter with `diffModifiedBackground`, and the `@@` row `diffSeparatorBackground`; context lines have no background. The numbers of added and removed rows use `editorLineNumberCurrent`, the others `editorLineNumber`.
- Search (phase 21, F33): every match is `searchMatch`, the current one `searchMatchCurrent` with a 1 pt `searchMatchBorder`, in the editor's find bar (Cmd+F; the current match is underlined in `searchMatchBorder`) and in Find in Files' rows and preview; the text keeps its colours, as on a selection. A terminal's find bar is SwiftTerm's own and marks with the terminal's selection.
- Markdown preview (phase 21, F32): headings `markdown-h1` 22/600, `markdown-h2` 17/600 (both with a `separator` rule under them), `markdown-h3` 14/600, deeper levels `body-strong`; text `body`; code blocks and tables on `insetBackground` with `controlRadius`; quotes `textSecondary` with a 3 pt `separator` bar; a box (`insetBackground`) names an image that is not shown and why.
- A file status takes its token: added and copied `fileStatusAdded`, modified and type change `fileStatusModified`, deleted `fileStatusDeleted`, renamed `fileStatusRenamed`, untracked `fileStatusUntracked`, conflicted `fileStatusConflict`. The letter and the accessible value say the status in words too.

## Mark colours

- `mark1` … `mark8` (phase 11): red, orange, yellow, green, teal, blue, purple, pink. Colour only in marks (the user's choice P4.A, 2026-10-28): surfaces, the selection and the accent keep their tokens. A mark is never the only sign: a name, a letter or the agent's mark is beside it. Each meets 3:1 as a mark on the island, the popup, both selections and the selected tab.
- **A project's colour:** its folder symbol in the projects island. Chosen by itself from the project's id (`ProjectColors.automatic`, the same in every launch and order) or in the project's menu → Colour (Automatic, Red … Pink), kept for the user, not in the database.
- **A repository's square** (8 pt, half the control radius): the project's colour for the first of its repositories, the next colours for the others (`AppModel.markIndex`; the ninth repeats the first) — in the repository rows, the Changes tab's repository picker, the Files tree and the branch popup.
- **A file's symbol** in the Files tree and Find File (`DesignTokens.fileTypeColor`): PHP `mark7`; JavaScript `mark3`; TypeScript, Markdown, Python `mark6`; JSON, Swift, HTML, Rust `mark2`; CSS and its kin `mark8`; shell, XML, YAML, TOML, Go `mark5`; Vue, Svelte `mark4`; Ruby `mark1`; other files `textMuted`, folders `textLink`, generated ones `textMuted`.
- **An agent's mark** in a tab and in the sessions popup: since phase 21 (F36, the user's choice B) the Claude Code and Codex logos at `agent-logo-size` 14 pt, as in the Usage island; the shell keeps `$` in `mark4` at `shellMark` 15 pt. Before: Claude Code ✳ `mark2`, Codex › `mark5`, Shell $ `mark4` at `mark` 11 pt.
- **A tab group** (phase 21, F29): Chrome's nine colours on the existing tokens — grey `statusNeutral`, blue `mark6`, red `mark1`, yellow `mark3`, green `mark4`, pink `mark8`, purple `mark7`, teal `mark5`, orange `mark2`; as in Chrome (the user's request of 2026-11-07, after the look at build 9), the chip is an 18 pt high `tabRadius` label filled with it holding the name in `secondaryStrongFont` and `tabGroupChipText` (white on the light theme, dark on the dark theme's lighter marks; below 4.5:1 on purpose on five light marks, the name is also the tooltip and the VoiceOver label), an 18 pt square without a name; one 2 pt (`strokeFocus`) line of the colour runs from the label under the group's tabs, along the tabs' bottom; at the group's selected tab it goes up round it (F29.3, the user's choice B after the look at build 11): that tab has no pill, its 2 pt outline of the colour (in place of `tabSelectedBorder`) is open at the bottom and bends into the line with feet of `tabRadius`.
- **A Full Access tab** (phase 21, F31): an amber `exclamationmark.shield` (`status-warning`) after the logo, and the pane header's warning chip "Full Access · no sandbox, no approvals".

## Layout and geometry

The prototype's boards are the visual reference for every screen; these are the rules the code follows. The token names are in `tokens.json`; the ASCII picture is in `design/system/README.md`, "The islands layout".

- **Window.** A transparent title bar with a full-size content view; the window controls sit on `windowBackground`. Never smaller than `windowMinWidth` × `windowMinHeight`; the panel minimums of phase 03 stay.
- **Top bar.** On `windowBackground`, no border, `topBarHeight` high with the window controls centred in it. Dragging its empty part moves the window and a double click zooms it. It holds the left column's toggle, the shown workspace (the project name in `bodyStrongFont`, a worktree as an `info` chip, the folder and the branch in `textMuted`), the compact attention banner, "+ Session", the split and the side panel toggles.
- **Islands.** Every work area is an island on `islandBackground` with `islandRadius`, `islandGap` from its neighbours and from the window edges, no border, no shadow, no translucency. The gap between two islands is their resize handle (resize cursor over the whole gap); native split-view dividers are not drawn.
- **Three columns** under the top bar: the left column (`sidebarWidth` by default), the workspace, the side panel (`sidePanelWidth`). The left and the right column can be hidden; the workspace takes the room.
- **The left column is two islands** stacked: the projects island (search, pinned, groups, projects with their worktree trees, Add Project) and the Attention island under it (`attentionIslandHeight` by default, resized by the gap between them; its header has the count; with no item it is one line, "No session needs you", so the column does not jump).
- **Workspace island:** the tab row (`tabRowHeight`, tabs `tabHeight` with `tabRadius` and `tabSpacing`), a `separator`, the pane header (`barHeight`), the terminal clipped by the island's corners. Split: two workspace islands side by side; the left keeps the tab row, the right has its pane header on top; the focused pane has a `strokeFocus` `accent` line and the `selectionActiveMuted` header.
- **Editor island** above the workspace island, `islandGap` between them (the row-resize handle): file tabs as session tabs, a `barHeight` path bar, the text, a `statusBarHeight` status line with a `separator` above.
- **Status bar.** On `windowBackground`, no border, `statusBarHeight`, `textMuted` at the secondary size.
- **Rows.** `rowHeight` for one line; a second line grows the row. Selection and hover are inset `rowSelectionInset` from the island edge with `rowSelectionRadius`: `selectionActive` in a focused list, `selectionInactive` when the list or the window is not focused, `rowHover` under the pointer. Tree levels indent `treeIndent`.
- **Popups** ("All N" ⌘E, ⌘K): a borderless panel next to its button, `popupBackground`, `strokeHairline` `popupBorder`, `popupRadius`, the system shadow, no arrow.
- **Menus** (phase 11, the user's request of 2026-10-28: every menu in this look, the dialogs native): a right click (or Control-click) and the ⋯, "+ Session", repository and View Options buttons open an Islands menu in the popup's chrome — at the pointer, or below the button. Rows are `rowHeight` with the popup row's hover and selection (`RowBackground`); a checkmark column when a row can be checked; the shortcut in `secondaryFont` `textSecondary` on the right; a submenu's chevron opens a second box beside its row (by the pointer, a click or →) — to the left near the screen's right edge, lifted to stay above its bottom, the menu itself staying under the pointer; dividers are `separator` hairlines; a destructive row is `textError`; a disabled one `textDisabled`. ↑ ↓ ← → Return Space Escape work as in a native menu. Written once as `MenuEntry` rows, the same rows are a native menu in the menu bar (`NativeMenuContent`). A text field keeps its native Cut / Copy / Paste menu; the menu bar, dialogs and the pickers of Settings and sheets stay native.
- **Small pieces.** Banners, chips, badges and small buttons in lists, popups and banners use `controlRadius`; top-bar and tab-row buttons are `iconButtonSize` with `tabRadius` hover and pressed backgrounds; the attention badge is `badgeHeight` high and at least `badgeMinWidth` wide.
- **Spacing** uses the `space-*` steps only, never a value between.
- **Inactive window.** The selected tab and the list selection use their inactive values; the rest of the window does not dim.

## Terminal

- **Palette.** `terminalBackground`, `terminalForeground`, `terminalCursor`, `terminalSelection` and ANSI 0–15 (`ansi`), the IDE's Reworked terminal palette (attribution in `SOURCES.md`). Selected text is drawn in `terminalForeground` (SwiftTerm draws a selection in one colour). 256-colour and truecolor output is not remapped: Claude Code and Codex choose their own colours; AIDesk tells them the theme but does not change their configuration.
- **Theme switch.** The app installs the new palette in every live terminal, hidden ones included, then calls SwiftTerm `updateColorScheme`. Programs that subscribed with `CSI ? 2031 h` get the change notice; OSC 10 / 11 / 12 queries and `CSI ? 996 n` answer with the current colours. A switch never restarts a session, recreates a terminal view or changes a PID, RunID, grid or unfinished input.
- **Font.** SF Mono at the terminal font size, ligatures off. The size is a per-user setting (user defaults, not project data): `terminalFontSize` (12) by default, from `terminalFontSizeMin` to `terminalFontSizeMax` in 1 pt steps; View → Bigger (⌘+), Smaller (⌘−), Actual Size (⌘0) and Settings → Terminal change it. One size for every terminal. A change applies live to every terminal, hidden ones included, like a theme switch: same PID and RunID, the grid gets new columns and rows and the program the new size (`SIGWINCH`), unfinished input is kept. The line height is the font's (SwiftTerm's cell metrics); the boards draw it as the size × 1.25.
- **Margin.** The terminal sits `space8` from the island's sides and `space6` from the pane header and the island's bottom, on `terminalBackground` (gate 3, the user's request; the boards' `.ad-terminal` padding). The grid is the room inside the margin.
- **The terminal is never animated** and nothing draws over it.

## Components

One Swift type per component of the system (`design/system/components/<Name>/README.md`). Native components are the system's controls, tinted by the app's `AccentColor` (`accent`); the designs draw stand-ins of them.

| Component | Swift | Kind |
|---|---|---|
| `Window` | `MainWindowView`, `WindowChrome`, `LeftColumn` | custom over the native window |
| `TopBar` | `TopBar` | custom |
| `StatusBar` | `StatusBar` | custom |
| `Island` | `View.island()`, `ResizeGap` | custom |
| `IconButton` | `HoverButtonStyle`, `HeaderToggle` | custom |
| `Icon` | `Image(systemName:)` | SF Symbols |
| `StatusDot` | `StatusDot` | custom |
| `AttentionBadge` | `AttentionBadge` | custom |
| `Chip` | `FeedbackChip` | custom |
| `Banner` | `FeedbackBanner` | custom, native buttons inside |
| `TabRow`, `Tab` | `TabStrip`, `TabButton` | custom |
| `PaneHeader` | `PaneHeader` | custom, native picker inside |
| `SectionHeader` | `SectionHeader` | custom |
| `ListRow` | `RowBackground` under `ProjectRow`, `WorktreeRow`, `AttentionRow` | custom |
| `SearchButton` | `SearchEverythingButton` | custom |
| `ProjectsIsland` | `ProjectSidebar` (`ProjectRow`, `WorktreeRow`, `ActivityRing`; the tree from `WorktreeLists`) | custom |
| `AttentionIsland` | `AttentionIsland` (`AttentionRow`) | custom |
| `Popup` | `IslandPopupChrome` | custom panel |
| `Menu` | `IslandMenuView` (`MenuEntry`, `islandContextMenu`, `IslandMenuButton`, `SecondaryClicks`) | custom panel; `NativeMenuContent` in the menu bar |
| `SessionRow` | `SessionRowContent` | custom |
| `TreeRow` | `TreeRow` | custom |
| `ChangeRow` | `ChangeRow` | custom |
| `EditorBar` | `EditorToolbar` | custom, native buttons inside |
| `CodeView` | `CodeTextView` | AppKit text view |
| `DiffView` | `DiffTextView` | AppKit text view |
| `EditorStatus` | `EditorStatusLine` | custom |
| `Terminal` | `PTYTerminalView`, `TerminalPalette` | SwiftTerm |
| `TimelineRow`, `DayHeader` | `TimelineRow`, `TimelineDayHeader` | custom in a native list |
| `Facts` | `PanelSection` of `SessionDetailsPanel` | custom |
| `Button` | SwiftUI `Button` | native |
| `SegmentedControl` | `Picker` with `.segmented` | native |
| `Field` | `TextField`, `SearchField` | native |
| `Switch` | `Toggle` | native |
| `SettingsGroup` | `Form` section | native |
| `Menu` | `Menu`, the menu bar | native |
| `Dialog` | alerts and sheets | native |
| `Notification` | `UNUserNotificationCenter` | native |

Native and never redrawn: buttons, text and search fields, checkboxes and switches, segmented controls, pickers, menus, alerts, sheets, tooltips, scroll bars and the window controls. The app's `AccentColor` is `accent`; when the user picked an accent colour in System Settings, the user's choice wins for native controls and the custom views keep `accent`.

## Themes

| Mode | Behaviour |
|---|---|
| System (default) | Follows the macOS appearance and changes with it |
| Light | The light values regardless of macOS |
| Dark | The dark values regardless of macOS |

The choice is in View → Appearance and is kept in the user defaults. The app sets `NSApp.appearance`; every colour token is dynamic, so a switch takes effect at once in every window, popup and terminal.

## Out of scope

- Custom-drawn controls, a high-contrast theme and the macOS "Increase contrast" setting, user themes, a theme editor, a font family setting, a UI or editor font size setting (ADR-012 revision conditions).
- The HTML mockup in `prototypes/` is a history of decisions; the visual reference is `design/prototype/`.
