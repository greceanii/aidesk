# Interface specification

Behaviour reference: this document. Visual reference since phase 15: the prototype the user froze on 2026-10-22 (`design/prototype/`, the private Design artifact "AIDesk — prototype", ADR-012), with the values and the engineering rules in [DESIGN-SYSTEM.md](DESIGN-SYSTEM.md) and `design/system/`. Where a board and this document differ on behaviour, this document wins and the board is corrected. The older HTML mockup `prototypes/agent-desk-tabs-standalone.html` (screenshots in `prototypes/screenshots/`, variants in `prototypes/source/`) is a history of decisions, not a competing specification. From phase 14 the project header sits in the top bar of the window.

The "Message the agent…" field under the terminal in the mockup is part of the terminal imitation. The app has **no separate input field**: the user types straight into the CLI terminal (R06, `CLI-INTEGRATION.md`). Time markers inside the terminal area of the mockup are also only a demonstration.

## Window

On the left — projects and global navigation. At the top of the selected project — the name, cwd / branch and actions. Below — one horizontal row of sessions. In the centre — the terminal. On the right — the file tree. Panels can be resized and hidden; the settings are restored.

As implemented in phase 14 (`DESIGN-SYSTEM.md`, "Layout"): the top bar takes the place of the title bar — the window controls, the projects toggle, the selected project's name and folder (the branch comes with Git in phase 07), "+ Session", the split and the side panel toggles; dragging its empty part moves the window and a double click zooms it. Below it the projects, the workspace and the side panel are islands; the gaps between them resize them. The status bar shows the current session's agent, folder and state and how many sessions run. View → Appearance chooses System, Light or Dark; a switch recolours every terminal and restarts nothing.

All main actions are available from the keyboard. Semantic element labels are needed both for VoiceOver and for UI tests. The minimum window size is 1000×680 pt (phase 03: the sidebar, the centre and the side panel fit at their minimum widths; the window does not get smaller). Do not turn a narrow window into a mobile interface; hide secondary panels in a controlled way.

## Session tabs

- Each tab: the task name, a distinguishable agent, a state indicator with a text description in the accessible name.
- The row does not wrap. Long titles are truncated; the full name is available on hover and in the popup.
- Arrows / horizontal scrolling let you browse the tabs. Do not create hundreds of full terminal views for the sake of tabs.
- A permanent "All N" button opens the list of the current project. It is available even when the tabs fit.
- Choosing from the popup activates the session and makes its tab visible. When a project is selected, its last session is restored.
- Switching a tab does not stop the process, does not restart the CLI and does not lose unfinished user input.
- Deleting / archiving / stopping a session are different actions. Closing a visual tab must not silently destroy the process and the history. Details — "Closing, archiving, stopping".
- The default tab title is the terminal title set by the CLI (OSC 0/2); after a manual rename the CLI title does not change it. Since phase 04 the animated mark in front of it (Claude's star, Codex's spinner) is dropped, and a tab takes at most two title changes a second.

## Popup of all sessions

Search by name, agent, cwd / worktree name. A row contains the name, the environment, the state and the last activity. Filters "All", "Open", "History". In a long list — virtualization and scrolling. The selected row is highlighted.

Escape and a click outside the list close it. Clicks on the search / filters do not close it. Enter selects a row; arrows move the focus. After closing, the focus returns to the button. Search does not change the tabs and does not switch the session on its own.

As implemented in phase 03: "All N" (Cmd+E) lists the project's sessions, Cmd+K lists matching projects and the sessions of every project. "Open" = tabs and closed tabs (their processes may run), "History" = archived sessions, "All" = both. The search field keeps the focus: ↑ / ↓ move the highlighted row, Return opens it. Closing without a choice leaves the focus where it was when the popup opened (the terminal after Cmd+E; the "All N" button only with Full Keyboard Access); choosing a session shows it as the active tab and focuses its terminal. A session chosen under "History" gets its tab back and is no longer archived. Until phase 04 the last-activity column is the last runtime event (created / started / ended), labelled as such. Since phase 14 the popup is an Islands panel without the popover's arrow; its behaviour is the same, and a click on its own button closes it.

## Terminal and split

A real terminal with selection, copy, paste, ANSI / Unicode, scrolling and resizing. App shortcuts must not intercept normal terminal input: the policy is in the "Hotkeys" section.

Input that most often breaks in embedded terminals (checked by the phase 00 matrix):

- A line break inside CLI input (Shift+Enter / Option+Enter) is passed the way the specific CLI expects it.
- Option as Meta is a setting; the default follows the phase 00 result.
- Tab / Shift+Tab with the terminal focused go to the terminal (Claude Code switches mode with Shift+Tab), not to navigation between window elements.
- Dragging a file from Finder or the tree inserts an escaped path without Enter; pasting an image from the clipboard works through the CLI's own means.

Terminal font size (phase 15): View → Bigger (⌘+), Smaller (⌘−), Actual Size (⌘0), and Settings → Terminal → Font size; 10–20 pt in 1 pt steps, 12 by default. One size for every terminal, kept for the user (not per project). A change applies at once to every terminal, hidden ones too: the session keeps its process, RunID and unfinished input; the grid gets new columns and rows and the program is told the new size. At the limit Bigger or Smaller is off. The editor's size does not change.

Split shows two independent terminals; focus, cwd and titles are visible separately. One NSView must not be attached to two parents at the same time. If the same SessionID is selected in both panes, the interface either forbids the duplicate or chooses an explicitly implemented strategy of two views of one buffer.

As implemented in phase 03: the duplicate is forbidden. Since phase 14 the two panes are two islands; the gap between them resizes them, the left one keeps the tab row, and the focused pane is marked by an accent line and a tinted header. The second pane has a session picker (the project's sessions except the one in the main pane); choosing in the tab row the session of the second pane swaps the panes. The split belongs to its project. While it is open the side panel steps aside (Cmd+B shows it). Cmd+D with no other session leaves the second pane empty with New Shell / Claude Code / Codex buttons; nothing starts by itself. The menu commands act on the session of the focused pane.

## Attention and notifications

Agent states are shown only from confirmed sources (hooks, terminal signals, runtime); otherwise — "unknown" without an alarm colour.

- Tab: a state indicator (waiting for input / permission, task finished, working, unknown) with a text description in the accessible name.
- Project in the sidebar: a counter of sessions needing attention. The "Attention" section is a combined list across all projects (as in the mockup).
- Banner in the project header: "Claude in AI Radar is waiting for a reply · Open".
- A macOS notification when a session goes to "waiting for input / permission" or "task finished", if that session is not visible in focus. It contains the project and session names, but not the output text. A click opens the project and the session.
- The Dock counter is the number of sessions needing attention.
- The "to the next waiting one" hotkey cycles through the queue by event time.
- A session is considered read when it is shown in focus.
- Settings: notifications, sound, hooks separately for each provider.

As implemented in phase 04 (ADR-005; colours in `DESIGN-SYSTEM.md`, "Session states"): the dot of a tab, a popup row and the pane header is filled with the agent's reported state (working, waiting, finished, turn failed, ready) and a ring when only the process is known; a session that needs the user gets an outer ring, and its tab and popup row say "needs attention" in their accessible value. The pane header and the status bar say the state in words; the popup's state column uses the short form ("needs permission") and its time column names the event ("Waiting since …"). The project row has a count badge in the colours of its most urgent reason. The Attention section at the top of the sidebar lists the queue across all projects, oldest first; a click opens the session. The banner in the top bar shows the oldest session that needs the user and is not on screen, with Open. A notification (title "Claude Code is waiting for permission", body "<session> · <project>") waits 300 ms so the signals of one moment give one notice; it is withdrawn when the session is read. The Dock counter is the number of queued sessions. Session → Show Next Waiting Session (⇧⌘U) opens the oldest item, which is then read; Mark as Read / Mark as Unread are in the session menus. The user's mark stays while the agent works and until the session is read; archiving a session takes it out of the queue. AIDesk → Settings… (⌘,) has Claude Code hooks, Codex hooks, notifications, their sound and the Dock counter, all on by default; a hooks change applies to sessions started after it. A shown session is read only while the window is key and the app active: in the background a finished turn of the visible session still notifies.

As changed in phase 15 (`design/prototype/`, boards of group 3): the Attention section leaves the projects list for its own island under it in the left column (`AttentionIsland`). It lists the same queue, oldest first, with its count in the header and the worktree's name in a row whose session runs in a worktree; with none it says "No session needs you" in one line. The gap between the projects island and it resizes both; the sizes are kept like the other panel sizes. Its rows, clicks, menus and accessibility identifiers are those of the phase 04 section.

## Hotkeys

Agreed with the user on 2026-10-14 (phase 03) as proposed.

Policy: shortcuts with Cmd belong to the app; Ctrl, Option, Esc, Tab and Shift+Tab with the terminal focused go to the terminal. Cmd+C / Cmd+V / Cmd+A in the terminal — copy / paste / select all.

| Action | Keys |
|---|---|
| New session in the current project | Cmd+T |
| Close tab (the process keeps running) | Cmd+W |
| Tab 1–9 | Cmd+1 … Cmd+9 |
| Previous / next tab | Cmd+Shift+[ / Cmd+Shift+] |
| "All N" list of the current project | Cmd+E |
| Global search of projects and sessions | Cmd+K |
| Previous / next project | Cmd+Option+↑ / Cmd+Option+↓ |
| To the next waiting agent | Cmd+Shift+U |
| Find file | Cmd+P |
| Show / hide tree | Cmd+B |
| Split / close split (the processes keep running) | Cmd+D / Cmd+Shift+D |
| Focus the terminal from the tree / editor | Cmd+J |
| Save file (editor only) | Cmd+S |
| Terminal font bigger / smaller / actual size (phase 15) | Cmd++ / Cmd+− / Cmd+0 |
| Rename session | double click on the tab / context menu |
| Stop session | menu / context menu only, with confirmation, no hotkey |

Details of the phase 03 implementation: Cmd+T starts a session of the current tab's agent (a shell when the project has none); "+ Session" chooses the agent. Cmd+W with no tab closes the window (not Quit). Cmd+Shift+W closes the window. Cmd+B shows / hides the right side panel, where the tree is since phase 06. Cmd+Shift+U is bound since phase 04. Since phase 06 Cmd+P is File → Find File… (the side panel's Files tab, its search field focused) and Cmd+S is File → Save, enabled only while the editor's text has the focus and has unsaved changes, so it never acts from a terminal; Cmd+J returns the focus to the terminal from the tree or the editor; Cmd+W still hides the session tab (a file is closed from its tab or the ⋯ menu). The system's own Edit items (dictation, emoji) keep their Globe-key shortcuts.

## Closing, archiving, stopping

Agreed with the user on 2026-10-14 (phase 03) as proposed: Cmd+W hides the tab and the process keeps running; a stop is only a menu action with a confirmation.

| Action | What happens to the process | What happens to the session |
|---|---|---|
| Close tab (Cmd+W) | Keeps running | Leaves the tab row; available in "All N" ("Open" filter) and in the attention queue; selecting it brings the tab back |
| Stop | A termination signal to the process group, then forced termination on timeout (escalation — phase 02); confirmation when the process is alive | Stays in the list with history, state "finished" |
| Archive | Only for a session without a live process; for a live one — an offer to stop it first | Hidden from "Open", visible in "History" |
| Delete history | Not affected | The transcript recording is deleted with confirmation and the size stated; project files and worktrees are not touched. Since phase 05 this is "Delete Session…" of a finished session: it asks, stating the size of its recordings, and deletes the session, its event log and its recordings; refused while anything of it runs. Removing a project from the list deletes its finished sessions and their recordings the same way (the folder is never touched) |
| Close window | Keeps running (ADR-002) | The app stays running without a window |

Since phase 09 a session whose run has **ended** gives up its terminal when it leaves the tab row (its tab closed, archived, or its run ending while the tab was closed), once the run's output is recorded in full: chosen again, it shows its history — the recorded output, read-only, with Resume / New Run — exactly as a session restored after a restart does. A finished session that still has a tab keeps its terminal, and so does one whose recording is incomplete (it is the only copy of the output). A running session always keeps its terminal. This bounds the memory of a launch by the open tabs, not by how many sessions finished in it (`PERFORMANCE.md`, budgets).

## History and resume

As implemented in phase 05 (`ARCHITECTURE.md`, "Recovery levels"). After a restart the projects, the sessions with their tabs, titles and folders, the session each project showed, the split and the panel sizes come back; nothing starts by itself. A session whose run is not live in this launch shows its **history**: the saved output replayed read-only, under an info banner "History · read-only output of an earlier run" with the run's start and end, how it ended and the recorded size, and a "History" label in the pane header. What the recording lacks is said in the banner on the warning colours: the app ended while the run was live (the run is "interrupted", never "running"), the per-run limit, a failed write, a recording removed by the total limit, a missing or damaged part. The history is shown a page at a time, the newest page first: at most 2500 lines (half the terminal's scrollback, so wrapped lines still fit) and 4 MiB of output; "Earlier Output" and "Later Output" move through the run, and the banner says which part is shown. A history whose recording is still being reconciled after a crash loads once its size is known. Typing in a history goes nowhere; selection and copy work.

The banner offers **Resume <agent>** (an agent session with a saved conversation reference: the CLI's own resume in a new run, in the session's folder) and **New Run** (the program again, as a new run of the same session; for an agent without a reference, a new conversation). A run of this launch that ended keeps its terminal with a "Run ended · read-only output" banner and the same actions. A resumed run shows a "Resumed" label while it runs. Since phase 08 the banner says why a resume is not offered or did not work (warning colour): no conversation reference was saved (a Codex run without hooks); the session's folder is gone (Resume and New Run off, nothing recreated); the launch of the resume failed (the CLI or the folder not found); or the CLI refused the conversation — the resumed run ended with an error within 30 s before its agent reported anything ("Resume failed · read-only output": the exit code and the time, the CLI's own message in the output, New Run for a new conversation). It is said from those runtime facts, never from the CLI's words. A resume is always a new run; a reattach to a live process does not exist (ADR-002), and the timeline has a separate row kind for it should it ever be added. The Session menu, the tab's and the pane's menus have "Resume … Conversation" and "Start New Run". The popup's state column says "interrupted" for a run lost when the app ended. Settings → Terminal history shows the total limit, the space used and what is and is not recorded.

## Time and context

Show the launch start, the last event / output, the known start and end of a task, the fact of a reconnect or resume. Full form: day, month, year, hours, minutes, seconds and timezone when needed. A short "Today" is complemented by an exact tooltip.

Time markers live in a separate history panel / app layer. The mockup draws them inside the terminal area for demonstration, but the native implementation does not append lines to the ANSI stream. Selecting an event can open the linked part of the recording, if such a link is implemented.

Last output ≠ last work on a task. The label must match the event source. A task duration is shown only if the start / end are known; process duration and active work are labelled separately.

As implemented in phase 08 (the user's decisions of 2026-10-20; `DESIGN-SYSTEM.md`, "Timeline"):

- **Where.** The side panel's fourth tab, **Timeline** (Files, Changes, Session, Timeline), and View → Show Timeline. It shows the session in the main pane, read from AIDesk's own event log and notes (never a CLI's private files); it is read when the tab shows it and dropped when the tab, the panel or the session goes, so hidden sessions and closed projects cost nothing.
- **Rows.** Under day headings with the full date and the zone ("Tuesday, 20 October 2026 · GMT+3"), in the log's order: session created, run started / ended (with the process's measured length), Return pressed in the terminal (never what was typed; at most one a second), output (one report at most a minute while the run prints, consecutive ones as one row "14:03:10–14:12:44"), task started / finished / failed / interrupted (with the task's time), waits for permission or an answer, attention requests, history opened, resume requested, the conversation changed (`/clear`, `/new`), and notes. Each row has its symbol, its title, a detail, "source · reliability" ("hook · confirmed", "terminal signal · confirmed", "AIDesk · confirmed", "you · confirmed") and its time with seconds; on a day whose zone changed (DST) the time carries its own zone. The tooltip has the exact form with UTC ("20 October 2026 at 14:03:12 GMT+3 · 11:03:12 UTC"), the end of an output range and when a late report was received. A report that arrived late and changed nothing, and a row dated before the one above (the clock was changed), say so on the warning colour; rows keep the log's order.
- **Summary.** Above the list: last output, last input and the last task event, three separate facts with the short form and the exact one in the tooltip.
- **Selection.** A click (or ↑ / ↓) on a row of an **ended** run opens that run's recording read-only in the pane (the phase 05 history), at the page that ends with what the run printed by that moment; the banner says "showing the output up to <time>, the selected event" and offers Earlier / Later Output and **Close History** (or **Back to Terminal** when the session has a terminal of this launch, live or ended; a live one keeps running behind the history, untouched). An earlier run of the session opens the same way ("output of an earlier run of this session"). A row of the **live** run is only selected: its details show under the list, nothing is replayed into or scrolled in the live terminal. The details: the exact time with UTC, the received time, the source, the task (start, end, result, time and reliability), the run (start, end, how it ended, the process's length, the resumed conversation, a failed resume), a note's text and its written / edited times, **Show in History**.
- **Search** of the list's titles, details, sources and notes (every word, any order, no case or diacritics).
- **Notes.** The pencil button writes a note about the selected row's task (or the session) at the current time; it appears in the list at that time, with Edit Note… / Delete Note in its details. Notes are saved in SQLite and searched there by the session popup too ("Note · …" under a session found by its note). No Return / Escape shortcuts in the note editor: those keys belong to the terminal.
- **Task time.** While a task whose start a hook confirmed (`UserPromptSubmit`) runs, the pane header and the status bar say the agent's state with the time, "working · 3m 12s", counted on the Mac's monotonic clock (a change of the clock does not move it) and redrawn at most once a second, only while that header or status bar is on screen; after the turn, "task finished · took 3m 12s". Without a confirmed start (hooks off, terminal signals only) there is no time — the state alone, never "0s" — and the tooltip says why. The process's run time and the task time are separate facts.

## Files

The tree matches the cwd of the active session: the shared folder or a specific worktree. No substitution of a file from another environment. Lazy loading; generated folders are excluded from search and bulk loading by default, but can be expanded manually.

Open → view. "Edit" → input. Saving is atomic; an external conflict is not silently overwritten. When switching the worktree, an unsaved buffer stays bound to the original absolute path. There are save / discard / continue editing actions. Large / binary files are not loaded into the regular editor in full.

As implemented in phase 06 (`DESIGN-SYSTEM.md`, "Files and editor"; ADR-011 for the highlighting):

- **Where.** The side panel has two tabs, Files and Session (the details and counters of phases 02–05); Files is the default. The tree is the folder of the session in the main pane (the selected project's folder when it has none), under a header with the project, the environment ("Shared folder"; worktrees with phase 07) and the folder — the same folder as the pane header. Showing another session or project shows its folder; nothing of the other one is listed again. Shown again, a folder's opened folders are read again and its Find File list is made again: it was not watched meanwhile. The tree is listed when it is first shown, one folder at a time as the user opens it, off the main thread; at most 2000 rows of one folder are drawn, the rest counted ("… more — use Find File").
- **Generated folders** (`vendor`, `node_modules`, `.git`, `build`, `dist`, `.idea` and others, `GeneratedFolders`) are shown dimmed and can be opened; Find File skips them. A symbolic link shows its mark; a link to a folder above it in its branch is shown but not opened ("leads back"), so the tree never loops; a broken link is a dimmed entry. A folder that cannot be read says why in its place; a missing project folder says so, and nothing is created.
- **Find File (⌘P)** focuses the panel's search field: the file names of this workspace only (generated folders and links to folders skipped), the name before the path, words in any order, letters in order with gaps ("bctl"); ↑ / ↓ and Return open a result, Escape clears and returns to the terminal. The list of names is made at the first search and dropped when a file in it is created, removed or renamed (a change of content, or anything inside a generated folder, keeps it); nothing indexes in the background.
- **The tree from the keyboard:** ↑ / ↓ move, → opens a folder (or goes into it), ← closes it (or goes to the folder above), Return opens a file. A click opens a file; the row's menu has Open, Insert @Path / Insert Path into the focused session, Copy Path, Show in Finder.
- **The editor** is an island above the terminals with the workspace's file tabs (a dot for unsaved changes), the file's path and mode ("Read-only", "Editing", "Editing · unsaved"), Edit / Revert / Save / Done, a ⋯ menu (Insert @Path / Path, Copy Path, Copy Relative Path, Show in Finder, Reload from Disk, Close File), the text with line numbers, and a status line (language, encoding, line endings, lines, "Saved 12:04:05"). The gap above the terminals resizes the two; the chevron or View → Hide Editor hides it with the files still open (View → Show Editor). Each workspace keeps its own tabs, selection and whether the editor shows.
- **Read-only first:** a file opens read-only; typing does nothing until Edit. Done returns to read-only once nothing is unsaved.
- **Saving (⌘S, only while the text has the focus):** the file's encoding (UTF-8 with or without BOM, UTF-16 with a BOM), its line endings (a typed or pasted line break takes the file's ending; a mixed file keeps every line as it is) and its permissions are kept; the write goes to a temporary file next to it and replaces it in one rename. A file that changed on disk since it was read is not written: the banner "The file changed on disk" offers Reload from Disk (discard yours) or Overwrite (yours over theirs). An unchanged buffer follows an external change by itself. A deleted file shows "The file was deleted on disk" with Save to Recreate and Close (which asks about unsaved changes); a file put back as it was is in sync again. Two saves at once run one after the other. A failed save (no permission, a full disk) says so in a banner and leaves the file as it was.
- **Unsaved changes are never lost without a choice:** closing a file asks Save / Don't Save / Keep Editing; Revert asks before discarding; a project with unsaved files cannot be removed from the list; Quit lists the unsaved files and offers Cancel (default) or Discard Changes and Quit. A buffer stays with its workspace and file while the window shows another session or project; there is no recovery of unsaved text after a crash yet (phase 10).
- **Limited files:** a binary file (a NUL byte near the start) is not shown, with its size; a file above 10 MB shows its first 1 MB read-only, with Show in Finder; a file that is not UTF-8 or UTF-16 is shown as ISO Latin 1, read-only, with a warning; a file that cannot be read says why and is read again when it changes. A reload never takes the text away: text typed while the file is read stays (a changed file is then a conflict), and a reload that fails keeps the text shown.
- **Highlighting:** PHP, JavaScript, TypeScript / TSX, JSON, YAML, Markdown, shell, Swift, CSS and HTML, in the colours of the IDE's editor schemes; a theme switch recolours an open file at once. Above 1 MB of text a file is shown plain, and the status line says why.
- **Paths into the terminal (06.9):** Insert @Path writes `@src/a.php ` (quoted when it has spaces) and Insert Path a shell-escaped path into the focused session's input, relative to its folder, as a paste and never followed by Enter; the terminal then has the focus.

## Git

The diff is bound to the selected environment. Staged / unstaged / untracked are distinguished. Empty / binary / renamed / deleted files have a clear presentation. The first version only reads the diff; stage / commit / push are not implied by viewing changes. No commit from the interface (user decision 2026-10-20): the agents or the user commit in the terminal.

As implemented in phase 07 (`DESIGN-SYSTEM.md`, "Git changes and diff"):

- **Environments.** A project's sessions work in its shared folder or in a worktree attached to it. "+ Session" lists the shared folder's Shell / Claude Code / Codex, then each attached worktree ("Worktree · fix-cart (fix/cart)", off with "folder not found" when its folder is gone), then **New Session in Worktree…** (also in the File menu). ⌘T starts the current tab's agent in the current tab's environment. The top bar shows the shown session's environment as a chip (worktrees only), its folder and its branch; the tree, Find File, the file tabs, the Changes tab, the diff and the terminal's folder are that environment's, and a file open in one environment is another document than the same path in another.
- **New Session in Worktree…** chooses the agent and either an existing worktree of the project's repository (listed from `git worktree list`, attached ones marked, missing ones not choosable; "Other Folder…" takes the top folder of a worktree of the same repository) or a new one: a new branch from a base (a branch, tag or commit; default the shared folder's branch) or an existing free branch, and its folder (default `<repository>.worktrees/<branch>` next to the repository, any path with spaces or Unicode). The checks run as the user types and Create stays off while one fails: the branch exists / is checked out elsewhere / already exists, an invalid name, a missing base, a folder that is a file, not empty, or already a worktree (even a missing one). Nothing is forced; a failure is shown and nothing else is tried. AIDesk never prunes a worktree; it removes one only from the worktree menu (phase 15, below).
- **Changes tab** (side panel: Files, Changes, Session; View → Show Changes): the environment, its branch with ahead / behind and the number of changes, a refresh button; the groups Conflicts, Staged, Changes, Untracked with their counts; a row has the status letter and the name in the IDE's status colour, the folder, a rename's old name. A click shows the diff; the row's menu has Show Diff, Open File, Copy Path, Copy Relative Path, Show in Finder — nothing that changes Git. A folder without Git, a missing folder ("The folder is gone … Nothing is recreated"), a folder that now belongs to another repository and a Git failure each say so.
- **Diff tab** in the editor island, one per environment, reused for the next change (as the IDE's preview): the path, "Changes · read-only", Open File, a ⋯ menu; banners for a rename, a new or deleted file, a binary file, a mode change and a diff cut at 30 000 lines; the unified diff with old and new line numbers, the added / removed backgrounds and the file's syntax colours; a file above 4 MB on either side is not diffed ("Open File"); a status line with the language and "+N −M lines". It follows its change after each status and says when the change is gone.
- **Refresh:** automatic while the Changes tab or a diff is shown (see `ARCHITECTURE.md`); nothing for environments that are not shown.

As added in phase 15 (the user's decisions of 2026-10-22, ADR-012):

- **Worktree tree in the projects island.** When a project's repository has worktrees besides its main folder — made in AIDesk or elsewhere (an IDE, `git worktree add` in a terminal) — its row gets a chevron and, unfolded, a tree one level deeper: the main folder first (its branch, "4 sessions · 2 running"), then each worktree (its name, its branch, its own sessions and attention badge). The project's row carries the totals; its badge shows only while folded, so nothing is counted twice. Each row has the activity ring while one of its sessions works. AIDesk reads the list (`git worktree list --porcelain -z`) when the project is opened or shown and when its `.git/worktrees` folder changes; a project that is not shown keeps the list of its last read, so a closed project costs nothing. A project without Git or without other worktrees has no tree.
- **Choosing a row (gate 3, 2026-10-22).** The current project's row is always marked; with its tree unfolded it takes the quieter inactive colour and the row of the environment the window shows has the selection. Choosing a main-folder or worktree row switches the window to that environment: its most recent session, or, with none, the environment itself — the tree, Changes and the top bar show it, the main pane says "No session in fix-cart yet. Start one in its folder:" with Shell / Claude Code / Codex, and ⌘T starts there. A worktree made outside AIDesk is attached on the way (AIDesk's record only; Git is not changed). Nothing starts by itself. A worktree whose folder is gone (also one Git calls prunable) keeps its row with "folder not found" and cannot be chosen.
- **The worktree menu (right click on a main-folder or worktree row, gate 3).** New Session Here (Shell, Claude Code, Codex); New Branch from "branch"… (a name; Create and Switch checks it out in that folder with `git switch -c`, Create only makes it with `git branch`; uncommitted changes stay in the folder); New Worktree from "branch"… (the New Session in Worktree sheet with a new branch from it); Show in Finder, Copy Path, Copy Branch Name; for a worktree also Hide (left out of the tree; the project's menu then has Show Hidden Worktrees) and Remove Worktree… — after a confirmation, `git worktree remove` without `--force`: Git refuses a worktree with changes that are not committed and says why; the branch stays; its sessions are archived and keep their history; refused while one of its sessions runs or one of its files is unsaved. The main folder is never removed. AIDesk never prunes.
- **Hiding a project (gate 3).** The project's menu has Hide Project: the project moves to a folded "Hidden" group at the end of the list, its sessions keep running, Unhide Project brings it back. Hidden projects and worktrees are kept for the user (not project data).
- **Changes grouped by directory.** The Changes tab's header has a view options button (an eye with a menu) → Group By → Directory. On, each group (Conflicts, Staged, Changes, Untracked) shows its files in a folder tree (folders first, foldable; a chain of folders with one child each is one node, "src/Orders"), and a row leaves out its folder; off (the default), the flat list of phase 07. The button shows that grouping is on. The choice is kept per project. No shortcut (⌃P belongs to the terminal). The rows, their menus and the diff are the same either way.

## Errors and empty states

No projects; the project was moved; the CLI was not found; PATH differs; the worktree was deleted externally; the process exited; unknown status; no saved history; a damaged archive; the file was deleted; access denied. In every case there is a concrete explanation and action, without an invented result / automatic re-creation of the working directory.
