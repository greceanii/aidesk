# Design inventory (phase 15, step 15.2)

What the app draws at the start of phase 15 (commit 29d13b6, the end of phase 09): every screen and state of phases 03–09, every component with its Swift type, and every token of `DesignTokens` with where it is used. The design system (`design/system/`) and the prototype (`design/prototype/`) are built from this list; nothing here is a new feature.

Sources: `UX.md` (behaviour), `DESIGN-SYSTEM.md` (the phase 14 look and the tokens of 04–08), the views in `app/AIDesk/`, the snapshot set `AIDeskTests/SnapshotTests.swift`. The "before" pictures are listed at the end; the files stay local (`validation/15-product-design/raw/before/`).

## Screens and states

The window is one: a top bar, three islands (projects, workspace, side panel) and a status bar. The rest are states of its parts, popups, sheets and dialogs. Phase numbers say where each came from.

### Window (03, 14)

| Screen / state | What it shows | Swift view |
|---|---|---|
| Main window | Top bar (window controls, projects toggle, project name, folder, branch, "+ Session", split, side panel toggles), projects island, workspace island (tab row, pane header, terminal), side panel island, status bar | `MainWindowView`, `WindowChrome`, `TopBar`, `StatusBar` |
| Minimum window 1000 × 680 | The same, every island at its minimum width | `IslandLayout` |
| Panels hidden | Projects and / or side panel hidden (toolbar toggles, ⌘B); the workspace takes the room | `MainWindowView` |
| Split | Two workspace islands; the left keeps the tab row; the focused pane has a 2 pt accent line and a tinted header; the second pane has a session picker; empty second pane with New Shell / Claude Code / Codex | `WorkspaceView`, `TerminalPane`, `PaneHeader`, `SecondaryPicker`, `EmptyPane` |
| Window not key | Selected tab and list selection in their inactive colours | `TabButton`, `RowBackground` |
| No project (first launch) | Empty window: icon, title, one line, Add Project | `NoProjectView` |
| Store problem | Warning banner in the sidebar (the saved list or the database could not be read / written) | `ProblemBanner` |

### Projects sidebar (03, 04)

| State | Swift view |
|---|---|
| Sections: Attention (04), Pinned, groups (folded / open), other projects | `ProjectSidebar`, `SectionHeader` |
| Project row: name, second line (sessions, folder), selected / hover / not key, attention count badge in the colour of the most urgent reason | `ProjectRow`, `AttentionBadge` |
| Attention row: status dot with the unread ring, session, project, reason, time | `AttentionRow`, `StatusDot` |
| Search button (⌘K) | `SearchEverythingButton` |
| Footer: Add Project | `SidebarFooter`, `AddProjectButton` |
| Rename, group, remove dialogs | `ProjectDialogs` |

### Tab row and terminal (02, 03, 04, 05, 08)

| State | Swift view |
|---|---|
| Tab: agent mark, title (75% when unselected), status dot (filled = agent reported, ring = process only), unread ring; selected / hover / pressed / not key | `TabButton`, `TabShape`, `StatusDot` |
| Overflow: scroll arrows, "All N", "+" | `ScrollArrow`, `AllSessionsButton`, `TabStrip` |
| Pane header: session title, agent, folder, state in words ("working · 3m 12s", "task finished · took 3m 12s"), History / Resumed chips, focus mark | `PaneHeader`, `AgentStateText`, `FeedbackChip` |
| Terminal: live, talking agent, theme palette, SF Mono | `TerminalHostView`, `TerminalContainerView`, `PTYTerminalView` |
| History (05): read-only output under "History · read-only output of an earlier run" (info), lacking parts (warning: interrupted, limit, write failed, removed, damaged), Earlier / Later Output, Resume <agent>, New Run | `HistoryPane`, `RunBanner` |
| Run ended (05): "Run ended · read-only output" with the same actions | `RunBanner` |
| Resume refused / unavailable (08): no reference saved, folder gone, launch failed, "Resume failed · read-only output" | `RunBanner` |
| Timeline history (08): "showing the output up to <time>, the selected event", Close History / Back to Terminal | `RunBanner` |
| Rename / stop / archive / delete dialogs | `SessionDialogs` |

### Popups (03, 04)

| State | Swift view |
|---|---|
| "All N" (⌘E): search field, All / Open / History filters with counts, column header, rows (dot, name, agent, environment, state short form, last activity), highlighted row, empty result | `SessionListPopup`, `PopupSearchField`, `FilterButton`, `ColumnHeader`, `SessionRowContent`, `IslandPopupChrome` |
| ⌘K: projects and the sessions of every project, notes found ("Note · …") | `SessionListPopup` |
| "+ Session" menu: Shell / Claude Code / Codex, each worktree ("Worktree · fix-cart (fix/cart)", off when its folder is gone), New Session in Worktree… | `NewSessionMenu` (native menu) |

### Attention (04)

| State | Swift view |
|---|---|
| Attention section in the sidebar | `AttentionRow` |
| Top-bar banner: "Claude Code in <project> is waiting for permission · Open" in the reason's colours | `AttentionBanner` |
| Tab ring and the accessible "needs attention" | `StatusDot` |
| Project badge | `AttentionBadge` |
| macOS notification ("Claude Code is waiting for permission", "<session> · <project>") | system (`AttentionNotifier`) |
| Dock counter | system |

### Files and editor (06)

| State | Swift view |
|---|---|
| Side panel tabs Files / Changes / Session / Timeline (native segmented control) | `SidePanel` |
| Files header: project, environment, folder | `FilesHeader` |
| Tree: lazy rows, chevrons, folder / file symbols, generated folders dimmed, links, "leads back", broken link, unreadable folder, missing folder, "… more — use Find File" | `FileTreeList`, `TreeRow`, `EntryLabel` |
| Find File (⌘P): search field, results (name, folder), no result | `FileSearchBox`, `FileSearchField`, `FileSearchResults`, `SearchRow` |
| Editor island: file tabs (unsaved dot), path bar, mode chip (Read-only / Editing / Editing · unsaved), Edit / Revert / Save / Done, ⋯ menu, text with line numbers, status line | `EditorIsland`, `FileTabRow`, `FileTab`, `EditorToolbar`, `EditorContent`, `CodeTextView`, `LineNumberRuler`, `EditorStatusLine` |
| Editor banners: conflict (Reload from Disk / Overwrite), deleted (Save to Recreate / Close), save failed, large file (first 1 MB, Show in Finder), not UTF (Latin 1), binary, unreadable | `EditorBanners` |
| Highlighting off above 1 MB (status line says why) | `EditorStatusLine` |
| Editor hidden (chevron, View → Hide Editor) | `EditorIsland` |
| Close / revert / quit with unsaved files | `DocumentDialogs` |

### Git (07)

| State | Swift view |
|---|---|
| Changes tab: environment, branch with ahead / behind, count, refresh; groups Conflicts / Staged / Changes / Untracked; rows (letter, name in the status colour, folder, old name) | `ChangesPanel`, `ChangesHeader`, `ChangesList`, `ChangeRow` |
| No Git, folder gone ("Nothing is recreated"), another repository, Git failure, loading | `ChangesBody` |
| Diff tab in the editor island: path, "Changes · read-only", Open File, ⋯; banners (rename, new, deleted, binary, mode change, cut at 30 000 lines, above 4 MB, change gone); unified diff with old / new numbers and the inserted / deleted / modified / hunk backgrounds; status line "+N −M lines" | `DiffTab`, `DiffPane`, `DiffNotice`, `DiffTextView`, `DiffGutter` |
| Worktree chip, folder and branch in the top bar | `ProjectTitle`, `FeedbackChip` |
| New Session in Worktree… sheet: agent, existing worktree or a new one (branch, base, folder), live checks, Create | `WorktreeSheet` |

### Timeline (08)

| State | Swift view |
|---|---|
| Summary: last output, last input, last task event | `TimelineSummary` |
| Day headings with date and zone | `TimelineDayHeader` |
| Rows: symbol, title, detail, "source · reliability", time with seconds; warning rows (late report, date before the row above) | `TimelineRow` |
| Search, no match, "Earlier rows" | `TimelineContent` |
| Details of the selected row, Show in History | `TimelineDetails` |
| Note writing / editing / deleting | `NoteComposer` |
| Task time in the pane header and status bar | `AgentStateText` |

### The rest (02–09)

| State | Swift view |
|---|---|
| Session tab of the side panel: details and counters (agent, folder, PATH, versions, run, theme) | `SessionDetailsPanel`, `PanelSection` |
| Settings (⌘,): agent events (hooks per provider), attention (notifications, sound, Dock), terminal history (limit, used) | `SettingsView` (native `Form`) |
| View → Appearance: System / Light / Dark | `AppCommands` (native menu) |
| Quit with live runs; Quit with unsaved files | `AppDelegate` alerts, `DocumentDialogs` |
| Stop / archive / delete confirmations | `SessionDialogs` (native alerts) |

## Components

Custom components are drawn by AIDesk; native ones are macOS controls tinted by the accent (they stay native, ADR-010 / ADR-012).

| Component | Swift type | File | Kind |
|---|---|---|---|
| Island | `View.island()` | `Design/IslandComponents.swift` | custom |
| Separator line | `View.separatorBelow()` | `Design/IslandComponents.swift` | custom |
| Resize gap | `ResizeGap` | `Design/IslandComponents.swift` | custom |
| Toolbar / icon button | `HoverButtonStyle`, `HoverBackground` | `Design/IslandComponents.swift` | custom |
| List row background | `RowBackground` | `Design/IslandComponents.swift` | custom |
| Banner | `FeedbackBanner`, `FeedbackKind` | `Design/IslandComponents.swift` | custom |
| Chip | `FeedbackChip` | `Design/IslandComponents.swift` | custom |
| Status dot | `StatusDot`, `SessionIndicator.color` | `Design/SessionStateStyle.swift` | custom |
| Attention badge | `AttentionBadge` | `Design/SessionStateStyle.swift` | custom |
| Popup panel | `IslandPopupChrome`, `IslandPopupAnchorView` | `Design/IslandPopup.swift` | custom |
| Timeline row style | `TimelineEntry.Category.symbol` / `.color` | `Design/TimelineStyle.swift` | custom |
| Window chrome (title bar, controls, drag, zoom) | `WindowChrome`, `WindowChromeView` | `Shell/WindowChrome.swift` | custom over native |
| Top bar | `TopBar`, `ProjectTitle`, `HeaderToggle`, `NewSessionMenu`, `AttentionBanner` | `Shell/TopBar.swift` | custom |
| Status bar | `StatusBar`, `RunningSummary` | `Shell/TopBar.swift` | custom |
| Tab | `TabButton`, `TabShape` | `Shell/TabStrip.swift` | custom |
| Tab row | `TabStrip`, `ScrollArrow`, `AllSessionsButton` | `Shell/TabStrip.swift` | custom |
| Project row / section | `ProjectRow`, `SectionHeader`, `AttentionRow`, `SearchEverythingButton`, `SidebarFooter`, `ProblemBanner` | `Shell/ProjectSidebar.swift` | custom |
| Session popup rows | `SessionRowContent`, `ColumnHeader`, `FilterButton`, `PopupSearchField`, `PopupRowStyle` | `Shell/SessionListPopup.swift` | custom (search field native inside) |
| Pane header / empty pane | `PaneHeader`, `SecondaryPicker`, `EmptyPane` | `Shell/TerminalDeck.swift` | custom (picker native) |
| Run banner | `RunBanner` | `Shell/HistoryPane.swift` | custom + native buttons |
| Side panel sections | `SidePanel`, `SessionDetailsPanel`, `PanelSection` | `Shell/SidePanel.swift` | custom + native segmented control |
| Empty state | `NoProjectView` | `Shell/MainWindowView.swift` | custom |
| Tree row | `TreeRow`, `EntryLabel` | `Files/FilesPanel.swift` | custom |
| File search | `FileSearchField`, `SearchRow` | `Files/FilesPanel.swift` | native field + custom rows |
| Editor tabs and bar | `FileTab`, `FileTabRow`, `EditorToolbar`, `EditorStatusLine` | `Files/EditorIsland.swift` | custom + native buttons |
| Code text | `CodeTextView`, `EditorTextView`, `LineNumberRuler` | `Files/CodeTextView.swift` | AppKit |
| Change row | `ChangeRow`, `ChangesHeader` | `Git/ChangesPanel.swift` | custom |
| Diff lines | `DiffTextView`, `DiffNSTextView`, `DiffGutter`, `DiffNotice` | `Git/DiffTextView.swift`, `Git/DiffPane.swift` | AppKit + custom banners |
| Timeline row | `TimelineRow`, `TimelineDayHeader`, `TimelineSummary`, `TimelineDetails`, `NoteComposer` | `Timeline/TimelinePanel.swift` | custom + native list and fields |
| Agent state text | `AgentStateText` | `Timeline/TaskTimeText.swift` | custom |
| Worktree sheet | `WorktreeSheet` | `Git/WorktreeSheet.swift` | native sheet, pickers, fields |
| Settings rows | `SettingsView` | `Shell/SettingsView.swift` | native `Form` |
| Dialogs | `SessionDialogs`, `ProjectDialogs`, `DocumentDialogs` | `Shell/Dialogs.swift` | native alerts and sheets |
| Terminal | `TerminalHostView`, `TerminalContainerView`, `PTYTerminalView`, `TerminalPalette` | `Terminal/`, `Runtime/` | SwiftTerm |

Native controls in use: `Button` (bordered, `.borderedProminent` for Resume / Save / Save Note, small control size in banners and bars), `Picker` (segmented in the side panel and the worktree sheet; menu in the second pane), `TextField`, the search fields (`NSSearchField` through SwiftUI), `Toggle` (Settings, menus), `Menu` and `.contextMenu`, `.alert` / `.sheet`, `ProgressView`, `Form`, tooltips (`.help`), the window controls, the macOS notification and the Dock badge.

SF Symbols in the views: `plus`, `xmark`, `ellipsis`, `chevron.down`, `magnifyingglass`, `list.bullet`, `doc.text`, `folder`, `folder.badge.plus`, `folder.badge.questionmark`, `square.and.pencil`, `rectangle.righthalf.filled`, `plus.forwardslash.minus`, `arrow.clockwise`, `bell.fill`, `exclamationmark.triangle(.fill)`, `arrow.triangle.branch`, and the timeline set (`plus.square`, `play.circle`, `return`, `text.alignleft`, `flag`, `bubble.left`, `bell`, `clock.arrow.circlepath`, `arrow.uturn.forward.circle`, `link`, `note.text`, `info.circle`).

## Tokens of `DesignTokens` and where they are used

Values are in `DESIGN-SYSTEM.md` (the phase 14 tables). "Used in" lists the Swift files (without `.swift`) that name the token; a token used by none is marked "—".

| Token | Used in |
|---|---|
| `windowBackground` | IslandComponents, MainWindowView, WindowChrome |
| `islandBackground` | IslandComponents |
| `insetBackground` | ProjectSidebar |
| `separator` | ChangesPanel, DiffPane, EditorIsland, FilesPanel, IslandComponents, SessionListPopup |
| `popupBackground`, `popupBorder` | IslandPopup |
| `controlBackground`, `controlBorder` | — (defined for custom fields; the fields are native) |
| `textPrimary` | 17 views (every island) |
| `textMuted` | 17 views (every island) |
| `textSecondary` | ProjectSidebar, SessionListPopup, TimelinePanel |
| `textDisabled` | IslandComponents, SessionStateStyle, WorktreeSheet |
| `textLink` | FilesPanel, HistoryPane, IslandComponents, TerminalDeck, TimelineStyle |
| `textError` | IslandComponents, TimelinePanel |
| `textWarning` | EditorIsland, FilesPanel, HistoryPane, IslandComponents, ProjectSidebar, TimelinePanel, TopBar |
| `textSuccess` | IslandComponents |
| `textOnAccent` | — |
| `accent` | EditorIsland, IslandComponents, TerminalDeck, WorktreeSheet; the `AccentColor` asset |
| `selectionActive`, `selectionInactive`, `rowHover`, `pressedBackground` | IslandComponents |
| `selectionActiveMuted` | TerminalDeck |
| `hoverBackground` | IslandComponents, ProjectSidebar |
| `tabSelectedBackground`, `tabSelectedBorder`, `tabSelectedInactiveBackground`, `tabSelectedInactiveBorder`, `tabHoverBackground`, `unselectedTabTitleOpacity` | DiffPane, EditorIsland, TabStrip |
| `infoBackground` … `successBorder` (8) | IslandComponents (`FeedbackKind`) |
| `statusBrand`, `statusWarning`, `statusNeutral` | SessionStateStyle, TimelineStyle |
| `statusError`, `statusSuccess` | SessionStateStyle |
| `terminalBackground`, `terminalForeground`, `terminalCursor`, `terminalSelection`, `ansi` 0–15 | TerminalPalette |
| `editorBackground`, `editorForeground`, `editorSelection`, `editorLineNumber`, `editorLineNumberCurrent` | CodeTextView, DiffTextView (`editorForeground` also TextDocument) |
| `editorCaret`, `editorCaretRow` | CodeTextView |
| `syntax*` (15) | through `syntaxColor(for:)`: CodeTextView, DiffTextView |
| `diffInsertedBackground`, `diffDeletedBackground`, `diffModifiedBackground`, `diffSeparatorBackground` | DiffTextView |
| `fileStatus*` (6) | through `fileStatusColor(for:)`: ChangesPanel |
| `bodyFont` | ChangesPanel, FilesPanel |
| `secondaryFont` | 15 views |
| `projectNameFont` | SessionListPopup, TopBar |
| `emptyStateTitleFont` | MainWindowView, WorktreeSheet |
| `emptyStateIconFont` | MainWindowView |
| `disclosureFont` | FilesPanel, ProjectSidebar |
| `markFont` | ChangesPanel, TabStrip |
| `factFont` | SidePanel, TimelinePanel |
| `terminalFont` | HistoryTerminal, RunTerminal |
| `editorFont`, `lineNumberFont` | CodeTextView, DiffTextView (`editorFont` also TextDocument) |
| `islandRadius` | IslandComponents, TerminalHostView |
| `islandGap` | IslandComponents, IslandLayout, MainWindowView |
| `controlRadius` | ChangesPanel, DiffPane, EditorIsland, IslandComponents, ProjectSidebar, SessionListPopup, SessionStateStyle, TerminalDeck, TopBar |
| `tabHeight`, `tabSpacing` | DiffPane, EditorIsland, TabStrip |
| `tabRadius` | IslandComponents, TabStrip |
| `tabRowHeight` | EditorIsland, TabStrip |
| `rowHeight`, `rowSelectionInset` | ChangesPanel, FilesPanel, ProjectSidebar, SessionListPopup |
| `rowSelectionRadius` | IslandComponents |
| `popupRadius` | IslandPopup |
| `topBarHeight` | TopBar, WindowChrome |
| `statusBarHeight` | DiffPane, EditorIsland, TopBar |

Not tokens yet (found while listing): paddings and small sizes written in the views (banner padding 8, chip padding 6 × 1, badge minimum 18 × 16, status dot 7 / 13, tree indent 14, editor bar 30 pt). Phase 15 gives them spacing and size tokens (15.4, 15.9).

## "Before" pictures

`Scripts/test.sh snapshots` with `AIDESK_SNAPSHOT_DIR=validation/15-product-design/raw/before` on 29d13b6 + the snapshot-directory option: see the list in `validation/15-product-design.md` (15.2).
