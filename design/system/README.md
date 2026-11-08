AIDesk is a native macOS workspace for terminal agents: Claude Code, Codex and shells, many projects at once. The look is **Refined Islands** — work areas as islands on a quiet frame, one blue accent, the density of an IDE, and colour spent on what the agents are doing. It grew from the JetBrains Islands look the user works in, made legible in every level of text and in both themes.

## Principles

1. **The terminal is the work.** Islands frame it; nothing draws over it, nothing writes into it. Chrome is quiet so the agents' output reads first.
2. **Know what every agent is doing.** A session's state is shown the same way everywhere — tab, row, pane header, status bar — and comes only from a confirmed source. Unknown is said as unknown, never with an alarm colour.
3. **Colour repeats, words say.** Every state, status and kind has its words or its letter; colour and shape only repeat them.
4. **Native where macOS has it.** Buttons, fields, switches, segmented controls, menus, alerts, sheets, tooltips and the window controls stay the system's, tinted by `accent`.
5. **Two themes, one set of names.** Every colour has a light and a dark value; a theme switch recolours everything at once and restarts nothing.

## Voice and texts

- English only, sentence case, no exclamation marks, no emoji.
- **A button is a verb:** Resume Claude Code, New Run, Reload from Disk, Overwrite, Show in Finder, Save Note, Create. A menu item ending in "…" asks for more before acting (New Session in Worktree…).
- **A state message says what happened, what it means and what to do:** "The file changed on disk. Your edits are kept here. Reload from Disk discards them; Overwrite writes yours over the new version." "The folder is gone. Nothing is recreated." Never blame the user, never guess.
- **Name the source and its reliability** where a fact could be doubted: "hook · confirmed", "terminal signal · confirmed", "AIDesk · confirmed", "you · confirmed".
- **Times and counters** use tabular figures (`font-variant-numeric: tabular-nums` / `.monospacedDigit()`): "14:02:10", "working · 3m 12s", "All 24", "+12 −3 lines". A short time ("Today, 14:02") always has the exact one in its tooltip ("21 October 2026 at 14:02:10 GMT+3 · 11:02:10 UTC").
- Agent names are written as the products write them: Claude Code, Codex. In tabs and the sessions popup the agents show their logos at `agent-logo-size` 14 pt (phase 21); the shell shows `$` in `shellMark`. A "Codex — Full Access" tab adds an amber shield.
- Examples in designs use invented projects (`lumen-shop`, `harbor-api`, `quill-cms`, `orbit-docs`) and paths under `~/work/`.

## Colour

- **Frame and islands.** The window is `window-background`; the top bar and the status bar sit on it directly. Every work area is an island on `island-background` (≥ 1.21:1 against the frame). Blocks inside an island (the search button, empty states) are `inset-background`; lines inside an island are `separator`. Popups are `popup-background` with `popup-border`.
- **Text, three levels.** `text-primary` for names and titles, `text-muted` for paths, counts and second lines, `text-secondary` for hints, shortcuts, times and sources. All three read at ≥ 4.5:1 on islands, the frame, inset blocks and popups in both themes. On a selected row the third level gives way to `text-muted`. `text-disabled` is for inactive items only.
- **One accent.** `accent` is the app's AccentColor: native buttons, switches, the focus ring, the focused pane's 2 pt line, a shown panel's toggle, the unsaved dot. Text on it is `text-on-accent`. Links and Open actions are `text-link`, not `accent`.
- **Selection.** `selection-active` for the selected row of a focused list, `selection-inactive` when the list or the window is not focused, `row-hover` under the pointer; `selection-active-muted` for the focused pane's header.
- **Tabs.** The selected tab is `tab-selected-background` with `tab-selected-border`, its inactive pair when the window is not key; unselected tabs have no fill and a title at `tab-unselected-title` opacity.
- **Feedback.** Four kinds — `info`, `warning`, `error`, `success` — each a `*-background` with a `*-border`, its icon and short words in `text-link`, `text-warning`, `text-error`, `text-success`; the banner's title stays `text-primary`.
- **Agent states.** `status-brand` (working), `status-warning` (waiting), `status-success` (finished), `status-error` (failed), `status-neutral` (idle or unknown). Each keeps ≥ 3:1 on islands, the frame, popups, the selected tab and a selected row.
- **Marks (phase 11).** `mark-1` … `mark-8` (red, orange, yellow, green, teal, blue, purple, pink) colour only small marks, never surfaces: a project's folder symbol (its colour, automatic or chosen in the project's menu), its repositories' squares (starting from the project's colour), file symbols by type (PHP purple, TypeScript and Markdown blue, JSON orange, scripts teal), the agents' marks in tabs (✳ orange, › teal, $ green). Each keeps ≥ 3:1 on islands, popups, both selections and the selected tab; the name beside it says the meaning.
- **Terminal, editor, diff.** The terminal and the editor take the IDE's colours (the Reworked terminal's ANSI 0–15, the Light / Islands Dark editor schemes, the IDE's diff and file status colours), so code looks as it does in the IDE next to AIDesk. Their grounds equal the island.
- **Search (phase 21).** Every match of a search is `search-match`, the current one `search-match-current` with a 1 pt `search-match-border`; the text keeps its colours, as on a selection. The same three in the editor's find, the terminal's find and Find in Files.

## Type

- **SF Pro** (the system font) for the UI, **SF Mono** for the terminal, the editor and values. Nothing is bundled.
- `body` 13/16 for rows, buttons and tabs; `body-strong` for the project name and a pane's title; `secondary` 11/14 for paths, counts, times, chips, banners and the status bar; `secondary-strong` for section headers and badges; `empty-title` 15 for an empty window; `disclosure` 9 semibold chevrons.
- Mono: `terminal` 12 (the default of a setting), `editor` 13, `line-number` 11, `fact` 12 (side panel values), `mark` 11 (status letters), `shellMark` 15 (the shell's `$` beside the agents' logos).
- **The terminal font size is a setting:** View → Bigger ⌘+, Smaller ⌘−, Actual Size ⌘0, or Settings → Terminal; 10–20 pt (`terminal-font-size-min`, `-max`), 12 by default, line height × 1.25. One size for every terminal, applied live. The family stays SF Mono; ligatures are off.

## Geometry

- Islands: `island-radius` 10, `island-gap` 6 between islands and from the window edge. Popups: `popup-radius` 10.
- Bars: `top-bar-height` 40, `tab-row-height` 36 with `tab-height` 28 pills (`tab-radius` 6, `tab-spacing` 4), `bar-height` 30 for pane headers and the editor's path bar, `status-bar-height` 24.
- Rows: `row-height` 24 for one line (a second line grows it), selection inset `row-selection-inset` 4 with `row-selection-radius` 4; tree levels `tree-indent` 14.
- Small pieces: `control-radius` 4 for banners, chips, badges and small buttons; the status dot `status-dot-size` 7 in a `status-dot-frame` of 13.
- Spacing steps: `space-2`, `space-4`, `space-6`, `space-8`, `space-10`, `space-12`, `space-16`, `space-20`. Use the step, never a value between.
- Lines: `stroke-hairline` 1 for borders and separators, `stroke-focus` 2 for the focused pane, `stroke-ring` 1.2 for a process-only dot, `stroke-attention` 1.5 for the needs-you ring.
- The window is never smaller than `window-min-width` × `window-min-height` (1000 × 680).

## The islands layout

```
┌─────────────────────────────────────────────────────── window-background ──┐
│ ● ● ●  [▤] lumen-shop ~/work/lumen-shop ⎇ main   [banner]  [+ Session ▾][◫][▥] │ top bar 40
│ ╭ projects ╮ ╭ workspace ─────────────────────────────╮ ╭ side panel ──────╮ │
│ │ Search ⌘K│ │ ‹ [● ✳ Checkout totals ×] ◉ › Fix flaky … × +  › ≡ All 24 │ │ Files Changes … │ │
│ │ Pinned   │ │ Claude Code · Checkout totals   ● working · 3m 12s │ │ lumen-shop …    │ │
│ │ Projects │ │ terminal                                            │ │ tree            │ │
│ ╰──────────╯ │                                                     │ │                 │ │
│ ╭ attention╮ │                                                     │ │                 │ │
│ │ ◉ waiting│ │                                                     │ │                 │ │
│ │ ● finished│ │                                                    │ │                 │ │
│ ╰──────────╯ ╰─────────────────────────────────────────────────────╯ ╰─────────────────╯ │
│ Claude Code · ~/work/lumen-shop   ● working · 3m 12s           5 sessions running │ status bar 24
└──────────────────────────────────────────────────────────────────────────────┘
```
- Three columns under the top bar: the left column (`sidebar-width` 240), the workspace, the side panel (`side-panel-width` 260). The left and the right column can be hidden; the workspace takes the room.
- The left column is two islands stacked (`ProjectsIsland` over `AttentionIsland`): **projects** on top (search, pinned, groups, projects, Add Project) and **Attention** under it (`attention-island-height` 200 by default; the gap between them resizes them). Attention lists the sessions that need the user across every project — waiting for permission or an answer, finished, failed, signalled, marked — oldest first, with the count in its header; with none it says "No session needs you" in one line, so the column does not jump.
- The workspace island: the tab row (each tab with its close mark, "+" after the last tab, the forward arrow and "All N" at the right edge; phase 11.8), a `separator`, the pane header, the terminal clipped by the island's corners. The editor is its own island above it; the gap between them resizes them.
- Split: two workspace islands side by side; the left keeps the tab row; the focused pane has the accent line and the tinted header.
- Islands have no border and no shadow; popups and menus have the system shadow (`shadow-popup` in designs). No translucency.

## States

| Situation | How it shows |
|---|---|
| Agent working | `StatusDot` `working` (filled, `status-brand`) in its tab and rows; pane header and status bar "working · 3m 12s" when a hook confirmed the start, "working" otherwise |
| Waiting for permission or an answer | Dot `waiting` (`status-warning`) with the unread ring; the session in the Attention island under the projects; the project's `AttentionBadge` (warning); the top bar's compact `Banner` "Codex in lumen-shop is waiting for permission · Open"; a macOS `Notification` when the session is not in focus; the Dock counter |
| Task finished | Dot `finished` (`status-success`), ring while unread; "task finished · took 3m 12s" |
| Turn failed / could not start | Dot `turnFailed` filled / `launchFailed` ring (`status-error`); the words in the header and rows |
| Ready, unknown, ended | `idle` filled neutral; `running` ring (nothing reported: hooks off, a shell); `ended` ring in `text-disabled`, "exited" |
| History of an earlier run | `Banner` info "History · read-only output of an earlier run" with start, end, how it ended, size; `Chip` "History" in the pane header; Resume <agent> (prominent), New Run, Earlier / Later Output |
| Lacking recording | The same banner in `warning`: interrupted, the per-run limit, a failed write, removed, damaged |
| Resumed run | `Chip` info "Resumed" while it runs |
| Resume refused / unavailable | `Banner` warning: no reference saved, the folder is gone, the launch failed, "Resume failed · read-only output" with the exit code and New Run |
| Git: changes | `ChangeRow` with the status letter and colour, grouped Conflicts / Staged / Changes / Untracked |
| Git: no repository, folder gone, another repository, failure | A one-line `Banner` in the Changes tab: info, warning ("The folder is gone. Nothing is recreated."), warning, error |
| Worktree | `Chip` info "Worktree · fix-cart" in the top bar; a missing worktree is off in the "+ Session" menu with "folder not found" |
| Files: saved as you type (phase 10) | No chip; `EditorStatus` "Saving…" then "Saved 14:04:05"; the file tab's accent dot while a change waits. A limited file: `EditorBar` chip "Read-only" (info). Save as you type off: chip "Unsaved" (warning) and Save |
| Files: recovered draft (phase 10) | `Banner` info "Unsaved changes recovered" with Restore Changes / Discard; `warning` "… · the file changed since" when the restore would be a conflict; status "Not saved — recovered changes" |
| Files: not saved | Conflict: `Banner` warning "The file changed on disk" (Reload from Disk, Overwrite), status "Not saved — the file changed on disk", autosave waits; a failed write (no permission, disk full): `Banner` error "Not saved" with the reason, Try Again, Dismiss, never retried by itself. Close and Quit ask only about such files (`Dialog`) |
| Files: conflict, deleted, save failed | `Banner` warning / warning / error with Reload from Disk, Overwrite / Save to Recreate, Close |
| Files: large, binary, not UTF | `Banner` info: first 1 MB read-only, not shown with its size, shown as ISO Latin 1 read-only |
| Store problem | `Banner` error in the sidebar: what could not be read or written and what AIDesk does now; the recording's banner says it stopped on a full disk |
| A second AIDesk on the same data (phase 10) | Native `Dialog` "AIDesk is already running", one button Switch to AIDesk; the copy brings the first to the front and quits without writing anything |
| Export Diagnostics (phase 10) | The native save panel with the message "Versions, settings and counters only: no terminal output or history, no environment, no names, no notes, no paths, no tokens. Nothing is sent anywhere." |
| No project | Empty window: `empty-state-icon`, `empty-title`, one line, Add Project |

## Motion

- Changes are immediate or short: popups and menus appear as the system's (≤ 150 ms), a theme switch recolours at once, the task time ticks once a second only while shown.
- No animation carries meaning: a state change is visible without it. With Reduce Motion on, nothing moves that the system would not move.
- The terminal is never animated by AIDesk.

## Icons

- SF Symbols only, by name (`AIDesk.Icon.names` in designs, `Image(systemName:)` in the app): `sidebar.left`, `sidebar.right`, `rectangle.split.2x1`, `plus`, `list.bullet`, `chevron.left` / `.right` / `.down`, `ellipsis`, `xmark`, `magnifyingglass`, `folder`, `doc`, `arrow.triangle.branch`, `bell.fill`, `exclamationmark.triangle.fill`, `arrow.clockwise`, `square.and.pencil`, `eye` / `eye.slash` (hidden worktrees, View Options), the tool icons of phase 11 (`plus.forwardslash.minus` Changes in the diff; the side panel's tabs are words again since phase 11.8; `gearshape` Settings, `stop.circle`, `arrow.uturn.forward`, `star.fill` the current branch, `tag`), and the timeline set (`plus.square`, `play.circle`, `return`, `text.alignleft`, `flag`, `bubble.left`, `bell`, `clock.arrow.circlepath`, `arrow.uturn.forward.circle`, `link`, `note.text`, `info.circle`).
- Sizes: 10–12 pt in rows, chips and chevrons; 14–15 pt in buttons and the tree; 40 pt for an empty window.
- **Flag:** SF Symbols cannot be embedded in a web page; the designs draw outline stand-ins of the same names. The app uses the real symbols.

## Accessibility

- Contrast (WCAG 2), checked by `design/scripts/contrast.py` on every pair the token notes name, in both themes: text ≥ 4.5:1, marks (status dots, icons, control borders, the focus ring) ≥ 3:1, terminal text ≥ 7:1, an island against the frame ≥ 1.18:1. Pairs below on purpose say so in their notes (disabled text, line numbers, the ANSI colours).
- Focus: the system's focus ring in `accent`; every main action is reachable from the keyboard; Tab and Shift+Tab in a terminal go to the terminal.
- VoiceOver: each tab, row and banner has a label and a value that say the agent, the state and "needs attention"; icon-only buttons have labels (their tooltips).
- Colour is never the only carrier of a meaning (principle 3).

## Platform

- macOS 15 and later, Apple silicon, one window with the top bar in place of the title bar. Light, Dark and System (View → Appearance).
- Native controls stay native; the design never redraws a button, field, switch, scroll bar, menu or alert. The prototype draws stand-ins of them so the boards read like the app.
- Not covered: a high-contrast theme, user themes, a font family setting, a UI or editor font size setting, other platforms.

## Consuming this system

- The components are `window.AIDesk` (React 18 from the page): load `tokens.css`, `components/bundle.css`, then `components/bundle.js`. A screen's root gets `data-theme="light"` or `"dark"`; `AIDesk.Window` sets it from its `theme` prop.
- On a Design canvas: the same three files from the installed copy (`ds/aidesk/…`), components mounted as `AIDesk.<Name>`.
- In the app (Swift): every value here is a `DesignTokens` member of the same name in camel case (`text-muted` → `textMuted`); a unit test compares the two. Change a value here first.
