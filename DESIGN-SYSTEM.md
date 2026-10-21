# Design system

The visual style of AIDesk follows the **Islands** theme of the JetBrains IDEs (the default look of the IntelliJ Platform since 2025.3), in a light and a dark variant. The behaviour stays native macOS. Decision and alternatives — [ADR-010](decisions/ADR-010-design-system.md); implementation — [phase 14](phases/14-design-system.md).

Phase 15 ([ADR-012](decisions/ADR-012-product-design.md)) replaces this look with an own design system: its values move to `design/system/tokens.json` and this document becomes the engineering contract. Until phase 15 is DONE the tables below stay the source of truth.

This document is the source of truth for colours, geometry and type. The code keeps every value in one place (`DesignTokens`), and a unit test compares that code with the tables below, so the two cannot drift apart. A change of a value starts here.

## Principles

1. **Islands look, macOS behaviour.** The window background, the islands, the gaps, the radii, the palette, the tabs, the popups, the status bar and the terminal follow Islands. Native buttons, text fields, checkboxes, menus, alerts, sheets, tooltips and the window controls stay native; they take the Islands blue through the app's accent colour.
2. **Measured, not guessed.** Every value comes from the JetBrains sources listed below. Values that are not in the sources (for example the height of the top bar) are marked as AIDesk values.
3. **Two themes, one set of names.** Each token has a light and a dark value and resolves through the current appearance. Views never use raw colours, system colours (`.secondary`, `textBackgroundColor`) or literal sizes for anything this document covers.
4. **No JetBrains branding.** No JetBrains name, logo or icon in the app. Icons are SF Symbols. The colour values are taken from Apache-2.0 sources with attribution (`SOURCES.md`).
5. **Colour never carries meaning alone.** Statuses keep their text label and accessible name (`UX.md`).

## Sources

- JetBrains `intellij-community`, commit `cc8a0a837382f0d9ea7fca7602533a2f0e6cf7a9` (2026-10-13), Apache License 2.0:
  - `platform/platform-resources/src/themes/islands/ManyIslandsLight.theme.json` — "Islands Light", UI keys and named colours;
  - `platform/platform-resources/src/themes/islands/ManyIslandsDark.theme.json` — "Islands Dark";
  - `platform/platform-resources/src/themes/islands/IslandSchemeDark.xml` — the dark editor scheme (parent Darcula), and `platform/platform-resources/src/themes/expUI/expUI_lightScheme.xml` — the light editor scheme (parent Default);
  - `platform/platform-resources/src/DefaultColorSchemesManager.xml` — the Default and Darcula schemes: the terminal ANSI colours (`BLOCK_TERMINAL_*`), the console colours and the defaults the two Islands schemes inherit;
  - `plugins/terminal/src/org/jetbrains/plugins/terminal/TerminalOptionsProvider.kt` (the default terminal engine is `REWORKED`), `plugins/terminal/frontend/src/com/intellij/terminal/frontend/view/impl/TerminalSessionColorSchemeUpdating.kt` and `plugins/terminal/src/org/jetbrains/plugins/terminal/block/ui/BlockTerminalColorPalette.kt` (the 16 ANSI colours of that terminal), `platform/execution-impl/src/com/intellij/terminal/BlockTerminalColors.kt` (their order), `plugins/terminal/src/org/jetbrains/plugins/terminal/block/ui/TerminalUi.kt` (the default foreground and background), `plugins/terminal/src/org/jetbrains/plugins/terminal/block/output/TerminalCaretPainter.kt` (the cursor);
  - `platform/platform-impl/src/com/intellij/openapi/application/impl/islands/IslandsTabPainter.kt` and `platform/util/ui/src/com/intellij/util/ui/JBUI.java` — the tab geometry;
  - the editor and syntax colours (phase 06): the two editor schemes above with `DefaultColorSchemesManager.xml`, resolved as the IDE does (`platform/editor-ui-ex/src/com/intellij/openapi/editor/colors/impl/EditorColorsSchemeImpl.java`, `DefaultColorsScheme.java`, `AbstractColorsScheme.java`), the fallback keys of `platform/core-api/src/com/intellij/openapi/editor/DefaultLanguageHighlighterColors.java` and of the language keys used: `json/src/com/intellij/json/highlighting/JsonSyntaxHighlighterFactory.java`, `plugins/yaml/src/YAMLHighlighter.java`, `plugins/markdown/core/src/org/intellij/plugins/markdown/highlighting/MarkdownHighlighterColors.java`, `plugins/sh/core/src/com/intellij/sh/highlighter/ShHighlighterColors.java`, `xml/xml-psi-impl/src/com/intellij/openapi/editor/XmlHighlighterColors.java`.
  - the diff and file status colours (phase 07): `DIFF_INSERTED`, `DIFF_DELETED`, `DIFF_MODIFIED`, `DIFF_SEPARATORS_BACKGROUND` and `FILESTATUS_*` of the two editor schemes and their parents, and how the unified diff viewer uses them: `platform/diff-impl/src/com/intellij/diff/util/DiffDrawUtil.java`, `platform/diff-impl/src/com/intellij/diff/util/TextDiffTypeFactory.java`.
- [Supporting Islands theme — IntelliJ Platform Plugin SDK](https://plugins.jetbrains.com/docs/intellij/supporting-islands-theme.html): the meaning of the `Island.*` keys; arcs are diameters (`Island.arc` 20 → radius 10), the gap is `Island.borderWidth` − 1.
- [Islands theme announcement](https://blog.jetbrains.com/platform/2025/09/islands-theme-the-new-look-coming-to-jetbrains-ides/) and [Islands becomes the default](https://blog.jetbrains.com/platform/2025/12/meet-the-islands-theme-the-new-default-look-for-jetbrains-ides/): the intent — clear separation of the work areas, a more visible active tab, distinct borders that make resizing easier.
- Visual reference: `references/phpstorm-workflow.jpg` — the user's PhpStorm in Islands Light (local only, do not publish).

The JSON gives arcs as diameters and colours as named palette entries; the tables below list the resolved values. `#RRGGBBAA` is a colour with alpha (`12` hex = 7%).

## Themes

| Mode | Behaviour |
|---|---|
| System (default) | Follows the macOS appearance and changes with it |
| Light | Islands Light regardless of macOS |
| Dark | Islands Dark regardless of macOS |

- The choice is in the View menu ("Appearance") and is kept in the user defaults; it is a per-user preference, not project data.
- The app sets `NSApp.appearance`; every token is a dynamic colour, so a switch takes effect at once in every window, popup and terminal. A switch never restarts a session, recreates a terminal view or changes a RunID.
- When the window is not key, the selected tab and the list selection use their inactive values (as in the IDE). The rest of the window does not dim.
- The app's `AccentColor` is `accent`. macOS uses it for native controls unless the user picked a specific accent colour in System Settings — then the user's choice wins for native controls; the custom views keep `accent`.

## Colour tokens

Token names are the Swift names in `DesignTokens`. "Source" is the Islands named colour (UI key in brackets where it helps).

### Surfaces

| Token | Source | Light | Dark | Use |
|---|---|---|---|---|
| `windowBackground` | `main-window-bg` (`MainWindow.background`) | `#E9EAEE` | `#26282C` | Window, top bar, status bar, gaps between islands |
| `islandBackground` | `tool-window-bg` / `editor-bg` | `#FFFFFF` | `#191A1C` | Every island: projects, workspace, side panel; the terminal |
| `insetBackground` | `tool-window-bg-inline` | `#F7F8F9` | `#212326` | Fields and blocks inside an island (search field, empty states, code) |
| `separator` | `editor-border` (`EditorTabs.underTabsBorderColor`) | `#E9EAEE` | `#26282C` | Lines inside an island (under the tab row, under a pane header) |
| `popupBackground` | `popup-bg` | `#FFFFFF` | `#26282C` | "All N", Cmd+K and other custom popups |
| `popupBorder` | `popup-border-windows` / `popup-border` | `#D1D3D9` | `#33353B` | 1 pt border of custom popups |
| `controlBackground` | `control-bg` | `#FFFFFF` | `#191A1C` | Custom fields and chips |
| `controlBorder` | `control-border` | `#D1D3D9` | `#40434A` | 1 pt border of custom fields and chips |

### Text

| Token | Source | Light | Dark | Use |
|---|---|---|---|---|
| `textPrimary` | `text-default` | `#000000` | `#D1D3D9` | Main text, titles, the selected tab |
| `textMuted` | `text-muted` | `#5F6269` | `#9FA2A8` | Secondary rows (paths, counts, times) |
| `textSecondary` | `text-secondary` | `#73767C` | `#73767C` | Hints and shortcuts; only on `islandBackground` |
| `textDisabled` | `text-disabled` | `#9FA2A8` | `#4C4F56` | Disabled items |
| `textLink` | `text-link` | `#2F5EB9` | `#71A1FE` | Links, "Open" actions |
| `textError` | `text-error` | `#C54E58` | `#F57E84` | Error text |
| `textWarning` | `text-warning` | `#A56906` | `#D59637` | Warning text |
| `textSuccess` | `text-success` | `#338555` | `#6DB083` | Success text |
| `textOnAccent` | `text-over-accent` | `#FFFFFF` | `#FFFFFF` | Text on `accent` |

### Accent, selection, interaction

| Token | Source | Light | Dark | Use |
|---|---|---|---|---|
| `accent` | `control-brand-bg` | `#3871E1` | `#3871E1` | `AccentColor`, focus ring, the focused-pane line, primary custom buttons |
| `selectionActive` | `selection-bg-active` | `#D0DFFE` | `#2A4371` | Selected row of a focused list (projects, popups) |
| `selectionActiveMuted` | `selection-bg-active-muted` | `#E3EBFE` | `#233558` | Focused-pane header, highlighted search row |
| `selectionInactive` | `selection-bg-inactive` | `#E9EAEE` | `#33353B` | Selected row when the list or the window is not focused |
| `rowHover` | `selection-bg-hovered` | `#00000008` | `#FFFFFF10` | Hovered list row |
| `hoverBackground` | `toolbar-bg-hovered` | `#00000012` | `#FFFFFF17` | Hovered icon button, tab, scroll arrow |
| `pressedBackground` | `toolbar-bg-pressed` | `#00000020` | `#FFFFFF29` | Pressed icon button |

### Tabs

| Token | Source | Light | Dark | Use |
|---|---|---|---|---|
| `tabSelectedBackground` | `tab-selected-bg-active` (`EditorTabs.underlinedTabBackground`) | `#E3EBFE` | `#233558` | Selected tab, window key |
| `tabSelectedBorder` | `tab-selected-border-active` (`EditorTabs.underlinedBorderColor`) | `#A7C5FF` | `#2E4D89` | Its 1 pt border |
| `tabSelectedInactiveBackground` | `tab-selected-bg-inactive` | `#E9EAEE` | `#26282C` | Selected tab, window not key |
| `tabSelectedInactiveBorder` | `tab-selected-border-inactive` | `#D1D3D9` | `#40434A` | Its 1 pt border |
| `tabHoverBackground` | `tab-bg-hovered` | `#00000012` | `#FFFFFF17` | Hovered unselected tab |

An unselected tab has no fill and no border; its title is `textPrimary` at 75% opacity (`EditorTabs.unselectedAlpha` 0.75).

### Feedback and statuses

Banners (the problem banner and the attention banner) and the attention badge use a background and a 1 pt border. The status dots use the solid colours; which session state gets which one is in "Session states" below (phase 04).

| Token | Source | Light | Dark | Use |
|---|---|---|---|---|
| `infoBackground` | `feedback-brand-bg` | `#F7F8FF` | `#233558` | Info banner |
| `infoBorder` | `feedback-brand-border` | `#BDD3FF` | `#2E4D89` | Info banner border |
| `warningBackground` | `feedback-warning-bg` | `#FFF6E9` | `#44321D` | Warning / waiting banner |
| `warningBorder` | `feedback-warning-border` | `#F4CD9A` | `#694820` | Its border |
| `errorBackground` | `feedback-error-bg` | `#FFF6F5` | `#56272B` | Error banner |
| `errorBorder` | `feedback-error-border` | `#FFC4C5` | `#80383E` | Its border |
| `successBackground` | `feedback-success-bg` | `#F5FAF3` | `#203B2A` | Success banner |
| `successBorder` | `feedback-success-border` | `#BBDBC2` | `#29583C` | Its border |
| `statusBrand` | `accent-brand-bg` | `#3871E1` | `#3871E1` | Status dot |
| `statusWarning` | `accent-warning-bg` | `#C28013` | `#A56906` | Status dot |
| `statusError` | `accent-error-bg` | `#E4656E` | `#C54E58` | Status dot |
| `statusSuccess` | `accent-success-bg` | `#4E9D6C` | `#338555` | Status dot |
| `statusNeutral` | `accent-neutral-bg` | `#8B8E94` | `#73767C` | Status dot (exited, unknown) |

## Session states

Phase 04 decided the dot of a session: in its tab, its popup row, its pane header and the Attention section of the sidebar. A **filled** dot is what the agent itself reported (a hook or Claude Code's OSC 7501); a **ring** is what the process alone says. The dot is 7 pt; a session that needs the user (an unread attention item) gets an outer 1.5 pt ring of the same colour, 13 pt across. Every place that draws a dot also says the state in words, in its text or its accessible value (principle 5). `SessionStateStyleTests` compares this table with the code.

| State | When | Dot | Token |
|---|---|---|---|
| `working` | The agent works: a prompt was submitted, a tool finished, Claude reported `working` | filled | `statusBrand` |
| `waiting` | The agent asks for a permission or an answer | filled | `statusWarning` |
| `finished` | The agent ended its turn | filled | `statusSuccess` |
| `turnFailed` | The turn ended with an error | filled | `statusError` |
| `idle` | The agent reported that it sits at its prompt: it started, or the user interrupted a turn | filled | `statusNeutral` |
| `running` | The process starts or runs and the agent reported nothing: a shell, hooks off, before the first event | ring | `statusNeutral` |
| `launchFailed` | The process could not start | ring | `statusError` |
| `ended` | The process ended, never started or was lost | ring | `textDisabled` |

- The filled colours keep at least 3:1 against `islandBackground` in both themes (a non-text element, WCAG 1.4.11). `textDisabled` is below that on purpose: an ended session is inactive, and its text says "exited".
- An unknown status has no alarm colour (`UX.md`): the ring of `running`.

The attention reasons use the feedback colours, for the banner in the top bar and the count badge of a project. The most urgent reason of a project picks the badge's colours. Their text is `textPrimary`; the icon of the banner uses the text colour of the same kind (`textWarning`, `textError`, `textSuccess`, `textLink`).

| Reason | Feedback kind |
|---|---|
| `inputRequired` | `warning` |
| `agentError` | `error` |
| `taskCompleted` | `success` |
| `attentionSignal` | `info` |
| `userMark` | `info` |

## History and resume

Phase 05 adds no token. The banner above a history or an ended run (`RunBanner`) is a feedback banner: `info` when the recording is whole, `warning` when it lacks something; its icon uses the text colour of the kind, its title `textPrimary` semibold at the secondary size, its facts `textMuted`, its problems `textWarning`. Its actions are native buttons at the small control size; Resume is the prominent one (the accent). The "History" and "Resumed" labels of a pane header (`FeedbackChip`) are a word on the `info` feedback background with its 1 pt border and `controlRadius`, in `textLink` at the secondary size. The replayed terminal uses the terminal palette like a live one and changes with the theme.

## Timeline

Phase 08 adds no colour token: the side panel's Timeline tab and the task time use the existing ones. Each kind of row has an SF Symbol and a colour from this table (`TimelineStyle.swift`; `TimelineStyleTests` compares the two and checks that each symbol's colour keeps at least 3:1 against `islandBackground` in both themes, as a non-text element). The row's title always names the event, so the colour never carries the meaning alone (principle 5).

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

- A row: the symbol, the title in `textPrimary`, the detail in `textMuted`, "source · reliability" in `textSecondary`, all at the secondary size; a warning (a late report, a date before the row above) with `exclamationmark.triangle` in `textWarning`; the time with seconds at the right in `textMuted` with monospaced digits, and the zone after it on a day whose zone changed (DST).
- A day's heading: its full date and zone ("Tuesday, 20 October 2026 · GMT+3") in `textMuted` semibold at the secondary size. The list is the native sidebar list, so its selection is the system's (with the app's accent).
- The summary above the list (last output, last input, last task event) and the details of the selected row use the side panel's fact style (`textMuted` names, `factFont` values in `textPrimary`). Notes are written in native text fields; Save Note is the prominent button.
- The task time in the pane header and the status bar ("working · 3m 12s") is the same text as the agent's state, in its colour; it has no colour or badge of its own.

## Files and editor

Phase 06 adds no UI token besides the editor and syntax colours below. The side panel's tabs are a native segmented control (Files, Session). The tree's rows are `rowHeight` high with the `RowBackground` selection and hover, 14 pt of indent per level, a `disclosureFont` chevron in `textMuted`, an SF Symbol in `textLink` for a folder and `textMuted` for a file; a generated folder's name and icon are `textMuted`, a link has a small arrow (a U-turn when it leads back). A folder that cannot be read and the highlighting note use `textWarning` at the secondary size. The search field is a native search field; its results are rows with the name in `textPrimary` and the folder in `textMuted`.

The editor is an island above the workspace island, separated by `islandGap` (the gap is the row-resize handle). Its file tabs are the session tabs' pills (`tabHeight`, `tabRadius`, the tab colours) with an `accent` dot for unsaved changes; under them, a 30 pt bar with the path in `textMuted`, the mode as a feedback chip (`info` read-only, `warning` editing) and native small buttons (Save prominent); the conflict, deleted, not saved, large file and encoding notices are feedback banners (`warning`, `error`, `info`); the text uses `editorFont` on `editorBackground` with line numbers in `lineNumberFont`; the status line is `statusBarHeight` high with a `separator` above it, in `textMuted` at the secondary size.

## Editor and syntax

Phase 06 adds the file viewer and editor (`UX.md`, "Files") and its syntax highlighting (step 06.11, ADR-011). The colours are the IDE editor's: the light scheme "Light" (`expUI_lightScheme.xml`, parent Default) and "Islands Dark" (`IslandSchemeDark.xml`, parent Darcula), each key resolved as the IDE resolves it — the key in the scheme, else its fallback chain in the same scheme, else the parent scheme. `DesignTokensTests` compares both tables with the code.

| Token | Source | Light | Dark | Use |
|---|---|---|---|---|
| `editorBackground` | `TEXT` background | `#FFFFFF` | `#191A1C` | The text and its line numbers (the gutter has no colour of its own in either scheme) |
| `editorForeground` | `TEXT` foreground | `#080808` | `#BCBEC4` | Text without a syntax token |
| `editorCaret` | `CARET_COLOR` | `#000000` | `#CED0D6` | The insertion point |
| `editorCaretRow` | `CARET_ROW_COLOR` | `#F5F8FE` | `#1F2024` | The line with the insertion point, while editing |
| `editorSelection` | `SELECTION_BACKGROUND` | `#A6D2FF` | `#214283` | Selected text; the text keeps its colours (`SELECTION_FOREGROUND` is empty) |
| `editorLineNumber` | `LINE_NUMBERS_COLOR` | `#AEB3C2` | `#4B5059` | Line numbers |
| `editorLineNumberCurrent` | `LINE_NUMBER_ON_CARET_ROW_COLOR` | `#767A8A` | `#A1A3AB` | The number of the insertion point's line |

The syntax tokens are the kinds of `SyntaxToken` (`AIDeskSyntax`). Each takes one IDE key: a language key where the language has one in the open sources, through its fallback, otherwise the language default. Calls, class references, variables and parameters resolve to the text colour in both schemes, so they have no token.

| Token | Source | Light | Dark | Use |
|---|---|---|---|---|
| `syntaxKeyword` | `DEFAULT_KEYWORD` | `#0033B3` | `#CF8E6D` | Keywords, `true` / `false` / `null`, built-in types, PHP tags, YAML keys (`YAML_SCALAR_KEY`), Markdown markers (`MARKDOWN_HEADER_MARKER`, `MARKDOWN_LIST_MARKER`, `MARKDOWN_CODE_FENCE_MARKER`) |
| `syntaxString` | `DEFAULT_STRING` | `#067D17` | `#6AAB73` | Strings, HTML attribute values (`HTML_ATTRIBUTE_VALUE`) |
| `syntaxEscape` | `DEFAULT_VALID_STRING_ESCAPE` | `#0037A6` | `#CF8E6D` | Escapes inside strings |
| `syntaxNumber` | `DEFAULT_NUMBER` | `#1750EB` | `#2AACB8` | Numbers |
| `syntaxComment` | `DEFAULT_LINE_COMMENT` | `#8C8C8C` | `#7A7E85` | Comments (`DEFAULT_BLOCK_COMMENT` has the same colours) |
| `syntaxDocComment` | `DEFAULT_DOC_COMMENT` | `#8C8C8C` | `#5F826B` | `/** … */` and `///` comments, YAML comments (`YAML_COMMENT`) |
| `syntaxFunction` | `DEFAULT_FUNCTION_DECLARATION` | `#00627A` | `#56A8F5` | The name of a function or method where it is declared |
| `syntaxConstant` | `DEFAULT_CONSTANT` | `#871094` | `#C77DBB` | Constants (`LIMIT`, `MAX_SIZE`) |
| `syntaxProperty` | `DEFAULT_INSTANCE_FIELD` | `#871094` | `#C77DBB` | Properties and fields, JSON keys (`JSON.PROPERTY_KEY`), CSS properties |
| `syntaxMetadata` | `DEFAULT_METADATA` | `#9E880D` | `#B3AE60` | Swift attributes (`@MainActor`) |
| `syntaxTag` | `HTML_TAG_NAME` | `#0033B3` | `#D5B778` | HTML tags, CSS element selectors |
| `syntaxAttribute` | `HTML_ATTRIBUTE_NAME` | `#174AD4` | `#BCBEC4` | HTML attribute names, CSS pseudo-classes |
| `syntaxEntity` | `HTML_ENTITY_REFERENCE` | `#174BE6` | `#56A8F5` | HTML entities (`&amp;`) |
| `syntaxHeading` | `MARKDOWN_HEADER_LEVEL_1` | `#871094` | `#C77DBB` | Markdown headings, every level (`MARKDOWN_HEADER_LEVEL_2`–`6` have no colour of their own in either scheme) |
| `syntaxLink` | `MARKDOWN_LINK_TEXT` | `#006DCC` | `#56A8F5` | Markdown link targets and references |

- Colours only. The IDE's font styles (italic comments in the light scheme, italic constants) are not applied: the highlighting draws temporary colour attributes and never changes the text's font, so a long line keeps its layout.
- The languages whose IDE colours come from closed plugins (PHP in PhpStorm, CSS in WebStorm) use the language defaults above; a PHP variable is the text colour.
- The colours are dynamic: a theme switch redraws an open document in the new colours without touching its text, its undo history or the highlighting already done.
- Contrast against `editorBackground`: every syntax colour has at least 3:1 in both themes (the lowest are the light comment 3.36:1 and the light metadata 3.51:1); the text 20:1 / 9.4:1. The line numbers are below that on purpose, as in the IDE (2.1:1 in both themes); the contrast tests check everything else of this section.
- The editor uses SF Mono 13 pt, the terminal's font (`editorFontSize`).

## Git changes and diff

Phase 07 adds the Changes tab of the side panel and the diff of a change in the editor island (`UX.md`, "Git"). The colours are the IDE's, resolved from the same two editor schemes as "Editor and syntax" (`expUI_lightScheme.xml` → Default, `IslandSchemeDark.xml` → Darcula; neither Islands scheme sets `DIFF_INSERTED` or `DIFF_DELETED`, so both come from the parent; the light scheme sets its own `DIFF_MODIFIED`). The IDE's unified diff viewer (`platform/diff-impl/src/com/intellij/diff/util/DiffDrawUtil.java`, `createUnifiedChunkHighlighters`) paints the removed lines of a change with `DIFF_DELETED` and its added lines with `DIFF_INSERTED`, also when a change both removes and adds; AIDesk does the same and marks such a modified block in the line-number gutter with `DIFF_MODIFIED`, as the IDE's side-by-side viewer and gutter mark a modified range. The file status colours are the IDE's colours of file names in its Commit and Changes views. `DesignTokensTests` compares this table with the code.

| Token | Source | Light | Dark | Use |
|---|---|---|---|---|
| `diffInsertedBackground` | `DIFF_INSERTED` background | `#BEE6BE` | `#294436` | Added lines and their line numbers |
| `diffDeletedBackground` | `DIFF_DELETED` background | `#D6D6D6` | `#484A4A` | Removed lines and their line numbers |
| `diffModifiedBackground` | `DIFF_MODIFIED` background | `#C2D8F2` | `#385570` | The line numbers of a block that removes and adds lines |
| `diffSeparatorBackground` | `DIFF_SEPARATORS_BACKGROUND` | `#E4E6EB` | `#2B2D30` | The `@@` row that starts a hunk |
| `fileStatusAdded` | `FILESTATUS_ADDED` | `#067D17` | `#73BD79` | An added or copied file's name and letter |
| `fileStatusModified` | `FILESTATUS_MODIFIED` | `#0033B3` | `#70AEFF` | A modified file (also a type change) |
| `fileStatusDeleted` | `FILESTATUS_DELETED` | `#6C707E` | `#6F737A` | A deleted file |
| `fileStatusRenamed` | `FILESTATUS_RENAMED` | `#0033B3` | `#70AEFF` | A renamed file |
| `fileStatusUntracked` | `FILESTATUS_UNKNOWN` | `#B23247` | `#E88F89` | An untracked file (the IDE's "unversioned") |
| `fileStatusConflict` | `FILESTATUS_IDEA_FILESTATUS_MERGED_WITH_CONFLICTS` | `#DE1B2E` | `#DE6A66` | A file with a merge conflict |

- The diff text is the editor's: `editorFont`, `editorForeground` and the syntax colours of the file's language (ADR-011) over the line backgrounds; `editorForeground` keeps at least 4.5:1 on the added, removed and `@@` rows in both themes (the lowest is the dark removed row, 4.8:1). `diffModifiedBackground` is under line numbers only; the numbers of added and removed rows use `editorLineNumberCurrent` so they stay readable on the diff backgrounds, the others `editorLineNumber`. Context lines have no background.
- A row of the Changes list is `rowHeight` high with the `RowBackground` selection: a one-letter status (M, A, D, R, C, T, U, ?) and the file name in the status colour, the folder in `textMuted`, the old name of a rename after an arrow; the letter and the accessible value say the status in words too (principle 5). Each status colour keeps at least 3:1 against `islandBackground` in both themes. Group headers (Conflicts, Staged, Changes, Untracked) are `textMuted` semibold at the secondary size with their count.
- What a diff cannot show as lines (a binary file, a new empty file, a mode change, a rename, a file above the size limit, a diff cut at its line limit) is a feedback banner above it (`info`, or `warning` for a limit); a worktree whose folder is gone is a `warning` banner, a Git failure an `error` banner.

## Terminal palette

The terminal uses the colours of the IDE's terminal — the Reworked terminal, the default engine at the pinned commit (PhpStorm 2026.2 included). It takes the editor scheme of the theme: Islands Dark (parent Darcula), Islands Light (scheme "Light", parent Default). The Classic terminal and the Run console use other ANSI colours (`CONSOLE_*`); they are not the reference (user decision 2026-10-15, phase 14).

| Token | Source | Light | Dark |
|---|---|---|---|
| `terminalBackground` | `CONSOLE_BACKGROUND_KEY` (`TerminalUi.defaultBackground`) | `#FFFFFF` | `#191A1C` |
| `terminalForeground` | `CONSOLE_NORMAL_OUTPUT` foreground (`TerminalUi.defaultForeground`) | `#000000` | `#BCBEC4` |
| `terminalCursor` | `CARET_COLOR` | `#000000` | `#CED0D6` |
| `terminalSelection` | `SELECTION_BACKGROUND` | `#A6D2FF` | `#214283` |

| ANSI | Source | Light | Dark |
|---|---|---|---|
| 0 black | `BLOCK_TERMINAL_BLACK` | `#000000` | `#000000` |
| 1 red | `BLOCK_TERMINAL_RED` | `#C93645` | `#F27481` |
| 2 green | `BLOCK_TERMINAL_GREEN` | `#357D1F` | `#6BCC62` |
| 3 yellow | `BLOCK_TERMINAL_YELLOW` | `#B2A400` | `#E0CE70` |
| 4 blue | `BLOCK_TERMINAL_BLUE` | `#225CD6` | `#5594FA` |
| 5 magenta | `BLOCK_TERMINAL_MAGENTA` | `#6E32E5` | `#C092FA` |
| 6 cyan | `BLOCK_TERMINAL_CYAN` | `#007A80` | `#47CCBD` |
| 7 white | `BLOCK_TERMINAL_WHITE` | `#BEC0C5` | `#CED0D6` |
| 8 bright black | `BLOCK_TERMINAL_BLACK_BRIGHT` | `#6C707E` | `#4E5157` |
| 9 bright red | `BLOCK_TERMINAL_RED_BRIGHT` | `#FF5462` | `#FF6B7A` |
| 10 bright green | `BLOCK_TERMINAL_GREEN_BRIGHT` | `#3DCC3D` | `#67FF59` |
| 11 bright yellow | `BLOCK_TERMINAL_YELLOW_BRIGHT` | `#D4BB00` | `#FFEC1A` |
| 12 bright blue | `BLOCK_TERMINAL_BLUE_BRIGHT` | `#009DFF` | `#3399FF` |
| 13 bright magenta | `BLOCK_TERMINAL_MAGENTA_BRIGHT` | `#D659FF` | `#D970FF` |
| 14 bright cyan | `BLOCK_TERMINAL_CYAN_BRIGHT` | `#31C4B3` | `#40FFE9` |
| 15 bright white | `BLOCK_TERMINAL_WHITE_BRIGHT` | `#D2D4D9` | `#FFFFFF` |

- ANSI 0–15 follow the order of `BlockTerminalColors.KEYS` (7 = `WHITE`, 8 = `BLACK_BRIGHT`, 15 = `WHITE_BRIGHT`), the palette `TerminalSessionColorSchemeUpdating` sends to the Reworked terminal; the Islands schemes override none of these keys. Checked at the pinned commit in phase 14.
- The default foreground and background come from `CONSOLE_NORMAL_OUTPUT` / `CONSOLE_BACKGROUND_KEY` because neither scheme sets `BLOCK_TERMINAL_DEFAULT_FOREGROUND` / `_BACKGROUND`. The light scheme does not override `CONSOLE_NORMAL_OUTPUT`, so the light foreground is Default's `#000000`, not the editor text `#080808`.
- Selected text is drawn in `terminalForeground`. The IDE keeps each cell's colour in a selection (`SELECTION_FOREGROUND` is empty in both schemes); SwiftTerm 1.99.0 draws a selection in one colour, black by default, which would be unreadable on the dark selection.
- 256-colour and truecolor output is not remapped. Claude Code and Codex draw most of their UI in truecolor and choose their own palette; the app tells them the theme (below) but does not change their configuration.
- Known limitation inherited from the IDE palette: some ANSI colours are low-contrast on their background — on light ANSI 7 (≈1.8:1), 11 (≈1.9:1) and 15 (≈1.5:1), on dark ANSI 0 (≈1.2:1) and 8 (≈2.2:1). Accepted as in the IDE; the contrast tests do not cover the ANSI table.
- On a theme switch the app installs the new palette in every live terminal, hidden ones included, then calls SwiftTerm `updateColorScheme`. Programs that subscribed with `CSI ? 2031 h` get the change notice; OSC 10 / 11 / 12 queries and `CSI ? 996 n` answer with the current colours (SwiftTerm 1.99.0, ADR-003).

## Typography

- **UI:** the system font (SF Pro), as the IDE uses on macOS. Body 13 pt; secondary rows 11 pt; the project name in the top bar 13 pt semibold. No custom UI font.
- **Other UI text:** the empty window's title 15 pt, its icon 40 pt; a group's chevron 9 pt semibold; in SF Mono, the agent mark of a tab at the secondary size and the side panel's values 12 pt.
- **Terminal:** SF Mono 13 pt (`NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)`). A font setting is out of scope; the size is one token (`terminalFontSize`).
- **Editor (phase 06):** SF Mono 13 pt as well (`editorFontSize`); line numbers in SF Mono at the secondary size.

## Geometry

| Token | Value | Source |
|---|---|---|
| `islandRadius` | 10 pt | `Island.arc` 20 |
| `islandGap` | 5 pt | `Island.borderWidth` 6 − 1 |
| `controlRadius` | 4 pt | `Component.arc` / `Button.arc` 8 |
| `tabHeight` | 28 pt | `IslandsTabPainter` full height |
| `tabRadius` | 6 pt | `MainToolbar.Button.arc` 12 |
| `tabSpacing` | 4 pt each side | `IslandsTabPainter` horizontal offset |
| `tabRowHeight` | 36 pt | 28 + the 8 pt minimum vertical offset |
| `rowHeight` | 24 pt | `Tree.rowHeight` |
| `rowSelectionRadius` | 4 pt, inset 4 pt from the island edge | AIDesk value, after the IDE's rounded selection |
| `popupRadius` | 10 pt | AIDesk value, equal to the island |
| `topBarHeight` | 40 pt | AIDesk value |
| `statusBarHeight` | 24 pt | AIDesk value |

- `rowHeight` is the height of a one-line row. The project rows and the popup's session rows keep the second line of the mockup (counts, folder) and grow with it.
- `tabRadius` also rounds the hover and pressed backgrounds of the top-bar and tab-row buttons: the IDE draws its toolbar buttons with the same `MainToolbar.Button.arc`. Small buttons inside lists, popups and banners use `controlRadius`.

Compact mode (`Island.arc.compact`, `Island.borderWidth.compact`) is not adopted.

## Layout

```
┌───────────────────────────────────────────────────────────── windowBackground ──┐
│ ● ● ●  [sidebar]  Project · ~/path · branch            [+ Session] [split] [▥] │  top bar
│ ╭─────────────╮ ╭───────────────────────────────────────╮ ╭───────────────────╮ │
│ │ Projects    │ │ [ Tab 1 ] Tab 2  Tab 3  …    All N  +  │ │ Side panel        │ │
│ │             │ │───────────────────────────────────────│ │                   │ │
│ │  island     │ │ pane header                           │ │  island           │ │
│ │             │ │ terminal (terminalBackground)         │ │                   │ │
│ ╰─────────────╯ ╰───────────────────────────────────────╯ ╰───────────────────╯ │
│ status bar                                                                      │
└─────────────────────────────────────────────────────────────────────────────────┘
```

- **Window:** transparent title bar with a full-size content view; the window controls sit on `windowBackground`. The top bar keeps dragging the window and the double-click zoom of a native title bar.
- **Top bar:** on `windowBackground`, no border, `topBarHeight` high with the window controls centred in it. It takes over the project header (name, folder, branch, actions) that phase 03 placed above the tab row — as the IDE's main toolbar does. Since phase 07 it shows the shown workspace: a worktree's name as an `info` feedback chip, its folder in `textMuted`, and the branch with the `arrow.triangle.branch` symbol in `textMuted`.
- **Islands:** projects, workspace and side panel are islands on `islandBackground` with `islandRadius`, separated from each other and from the window edges by `islandGap`. No island shadow or border (`Island.borderColor` equals the island colour).
- **Resizing:** the gap between two islands is the resize handle (resize cursor over the whole gap). Native split-view dividers are not drawn. The minimum window size 1000×680 and the panel minimums of phase 03 stay.
- **Workspace island:** the tab row (`tabRowHeight`), a `separator`, the pane header, the terminal. The terminal fills the island and is clipped by its rounded corners.
- **Split:** the two panes become two islands side by side, separated by `islandGap`. The left island keeps the tab row; the right island has its pane header (the session picker) on top. The focused pane is marked by the 2 pt `accent` line and the `selectionActiveMuted` header.
- **Status bar:** on `windowBackground`, no border, `textMuted`: the current session's agent, folder and process state on the left, the number of running sessions on the right.
- **Popups ("All N", Cmd+K):** `popupBackground`, 1 pt `popupBorder`, `popupRadius`, the system shadow, no arrow (a borderless panel next to its button, with the behaviour of the phase 03 popover). Rows use `rowHeight`, `rowHover`, `selectionActive`.
- **No translucency:** islands are opaque; the sidebar does not use the vibrant sidebar material.

## Out of scope

- Custom-drawn buttons, text fields, checkboxes, scroll bars and a tool-window icon stripe (ADR-010, option "full copy").
- The Islands high-contrast theme and the macOS "Increase contrast" setting (revision condition of ADR-010).
- User themes, a theme editor, a font family setting.
- Restyling the HTML mockup in `prototypes/`: it stays the reference for layout and behaviour; this document is the reference for the visual style.
