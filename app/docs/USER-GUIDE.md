# AIDesk — a short guide for the personal beta

AIDesk is one window for the terminals of many projects: Claude Code, Codex and a shell in each project's folder, with the agent that waits for you always visible. This guide is for the beta build of phase 11 (macOS 15+, Apple silicon, built locally). The limits it has are in [`KNOWN-ISSUES.md`](KNOWN-ISSUES.md).

## Start

1. Build: `cd /Users/macbook/Sites/aidesk/app && Scripts/build.sh Release`.
2. Open it from Finder: `open -R build/DerivedData/Build/Products/Release/AIDesk.app`, then double-click **AIDesk.app**. A Finder launch reads PATH and LANG from your login shell, so `claude` and `codex` are found as in Terminal.
3. Only one AIDesk runs on your data. Opening AIDesk.app again while it runs just brings the open window to the front (macOS starts no second process). A second copy that does start (`open -n`, or a build at another path, such as a Debug run) says "AIDesk is already running", switches to the first one and quits without touching anything.

The first launch with projects shows your earlier projects and sessions as histories; **nothing starts by itself**.

## Everyday work

- **Projects** — the left column. "+" (or File → Add Project…) adds a folder. Pin, group, rename and hide from the row's menu. Removing a project from the list deletes its finished sessions and their recordings, never the folder.
- **Sessions** — the tabs. The "+" right after the last tab (⌘T for the current agent) starts Shell, Claude Code or Codex in the project's folder or one of its worktrees. A tab's × (or ⌘W) closes the session: a running one asks "Close …?", then is stopped and moved to **History**, where Resume continues its conversation; a finished one goes there without a question. Delete Session… is in History (⌘E, the History filter, a row's right click) and in the Session menu, which also has Stop and Force Stop; they always ask first.
- **Who waits for you** — an agent waiting for permission or input, or one that finished, gets a ring on its tab, a badge on its project, a row in the Attention island, a macOS notification (not for the session you are looking at) and the Dock counter. ⇧⌘U opens the next one. **Mark as Unread** (the tab's menu, right click) puts a session back there yourself, to come back to it: a row in Attention, the project's badge and the Dock counter, but no notification; it goes when you open the session again after leaving it. What waits for you is kept across Quit and a restart, also after Stop & Quit (a question an agent asked is gone with its agent, your own mark stays). Statuses come only from the CLIs' own hooks and terminal signals; without them the state is "unknown", never guessed.
- **Background work** — when Claude Code ends a turn but left commands running in the background, the session stays *working in the background* and does not call you, for as long as those commands run (build 8 and later; before, the ring went after 15 minutes); it does when that work wakes Claude and the turn after it ends.
- **Links and images** — links in a terminal are underlined; a click opens them, and a plain web address (one in your own prompt, too) is shown blue as the agent's links are and opens with a click as well; a plain-text file path opens with ⌘-click (hold ⌘ to see it underlined). A file of the project opens in the editor, any other file or folder in Finder. ⌘V with a screenshot on the clipboard attaches it in Claude Code and Codex (as their own ⌃V); so does ⌘V after ⌘C on an image file in Finder (build 8 and later).
- **Finding a session** — ⌘E lists the project's sessions, ⌘K searches every project by title, agent, folder, notes and the session's ID (six characters or more of AIDesk's or the agent's, e.g. Claude Code's `/status` Session ID). The list shows the latest activity first. Picking a distant session brings its tab into view.
- **Split** — ⌘D shows a second session beside the first; ⌘⇧D closes the split, nothing stops.
- **Files** — the side panel (⌘B, its tabs Files, Changes, Session, Timeline): the tree of the shown session's folder, Find File (⌘P), the Changes tab with the Git diff, the Session tab and the Timeline. A file opens editable and **is saved as you type** (after 1.5 s, when the focus leaves, on close and at Quit). A file another program (an agent) changed is never written over: you get "The file changed on disk" and choose Reload from Disk or Overwrite. ⌘J returns to the terminal.
- **Worktrees** — a project whose repository has other worktrees shows them under its row from the start; fold a tree with its chevron, and it stays folded after a restart (build 8 and later).
- **Git** — AIDesk only reads Git, except what you ask: from a worktree's menu, create a worktree or a branch, or remove a worktree (`git worktree remove`, never forced); from the branch popup (the top bar's branch, ⌥⌘B) a right click on a repository row, or Branches… on a repository's folder in Files, switch branches or create one (`git switch`, never forced: when your uncommitted changes would be overwritten, Git refuses and AIDesk shows its words). With several repositories in the project, the popup lists them first; a click on one opens its branches beside it. The project's tree then lists those repositories as the IDE does, each with its branch; under one are only its worktrees made or opened in AIDesk, and any row but the project's own folder can be hidden from its menu. Commit, push and the rest stay in the terminal.
- **History and resume** — a session whose program ended shows its recorded output read-only ("History"). **Resume** continues the agent's conversation in a new run with the CLI's own resume; **New Run** starts the program again. A history is never a live process.
- **Dates** — the Timeline tab shows each event with its full date, time and zone; a tooltip gives UTC.

Phase 16 adds:

- **Order:** drag a project within its section, or a tab left and right; ⇧⌥⌘↑ ↓ and ⇧⌥⌘[ ] do the same. The order stays after a restart.
- **Hide Until…** in a project's menu: the row hides until that moment; its sessions keep running and a waiting agent still reaches you.
- **Usage,** under the side panel: the 5-hour and weekly limits as Claude Code and Codex reported them in sessions AIDesk started, with when and from which session. Nothing is fetched: before a CLI reports, the island says so. A status line set in a project's own `.claude` files does not run in AIDesk; the one in your global settings does, unchanged.

## Hotkeys

| Action | Keys |
|---|---|
| New session (the current tab's agent) | ⌘T |
| Close the session (a running one asks, then stops; it goes to History) | ⌘W |
| Tab 1–9 / previous / next | ⌘1…⌘9 / ⌘⇧[ / ⌘⇧] |
| The project's sessions ("All N") | ⌘E |
| Search projects and sessions | ⌘K |
| Previous / next project | ⌘⌥↑ / ⌘⌥↓ |
| The next agent that waits | ⌘⇧U |
| Find file (side panel) / Go to File (popup) | ⌘P / ⇧⌘O |
| Find in the open file / next / previous | ⌘F / ⌘G / ⇧⌘G |
| Find in Files | ⇧⌘F |
| Add the tab to a new group / collapse or expand its group | ⌥⇧⌘G / ⌥⌘G |
| Side panel | ⌘B |
| Branches (switch, new branch) | ⌥⌘B |
| Copy path / reference of the tree's row | ⇧⌘C |
| Split / close the split | ⌘D / ⌘⇧D |
| Back to the terminal from the tree or the editor | ⌘J |
| Save the file now | ⌘S |
| Terminal font bigger / smaller / actual size | ⌘+ / ⌘− / ⌘0 |
| Settings | ⌘, |

With the terminal focused, Ctrl, Option, Esc and Tab go to the program; ⌘C / ⌘V / ⌘A copy, paste and select. In Claude Code and Codex a new line is ⇧↩ or ⌥↩; an image on the clipboard is pasted with ⌘V (or the CLIs' own ⌃V). About AIDesk (the AIDesk menu) shows the version and the developer.

## Your data, retention and backups

Everything is in `~/Library/Application Support/dev.aidesk.AIDesk/`, readable by your user only:

| What | Where | In Time Machine |
|---|---|---|
| Projects, sessions, runs, the event log, notes, the window's layout | `metadata.sqlite` (+ `-wal`, `-shm`) | yes |
| The terminal recordings (what the terminals showed: output and the echo of typing, never keystrokes or the environment) | `transcripts/` | **no** — excluded by an attribute on the folder itself |
| The editor's unwritten text (drafts) | `drafts/` | yes |
| The theme and settings | the app's preferences (`defaults read dev.aidesk.AIDesk`) | yes |

**Retention** (Settings → Terminal history): all recordings together at most **2 GB** ("Keep at most": 1–20 GB) and a finished run's recording at most **90 days** after the run ended ("Delete after": Never / 30 / 90 / 180 / 365 days). The age limit goes first, then the oldest finished runs while above the size limit. A run that is still recording is never touched. The check runs at launch, when a run ends, when you change a setting (at once — it cannot be undone) and every 6 hours. A removed recording keeps its session and says so: "The recording was removed after the retention period of 90 days on …". "Used now" shows the recordings' size.

**Why the recordings are not in Time Machine:** they are large, change all day and can contain secrets a program printed. To have them in the backup again: `xattr -d com.apple.metadata:com_apple_backup_excludeItem ~/Library/Application\ Support/dev.aidesk.AIDesk/transcripts` — AIDesk sets the attribute again at its next launch, so this lasts only until then. To check: `tmutil isexcluded ~/Library/Application\ Support/dev.aidesk.AIDesk/transcripts`.

**Before a new build or going back to an older one:** quit AIDesk and copy the whole folder (`ditto ~/Library/Application\ Support/dev.aidesk.AIDesk ~/Desktop/aidesk-backup-$(date +%Y%m%d)`). A build older than your data refuses a database a newer one changed ("written by a newer AIDesk") and saves nothing; the copy is the way back.

## A project you do not trust

Showing a folder in AIDesk does not run anything of it: status and diff turn off the filters its own Git configuration defines. Git actions you choose (Switch, New Branch, a new worktree) behave as in a terminal, so they run the repository's hooks and filters; do not use them on a repository you do not trust. An agent runs with your rights: AIDesk does not sandbox it. A file that is a link to somewhere outside the project opens read-only, with its real path, until you choose **Edit Anyway**. The threat model is in `SECURITY.md`.

## When something goes wrong

- **AIDesk crashed or was force-quit.** Its programs ended with it (the app owns them; nothing runs on in the background). Start AIDesk again: every session comes back as a history marked "interrupted", nothing starts, and Resume continues an agent's conversation. Codex may leave its MCP servers running after a crash — see KNOWN-ISSUES.
- **A file you were typing.** Text that could not be written (a conflict, a full disk, the last second before a crash) is kept as a draft: the file reopens with "Unsaved changes recovered" and Restore Changes / Discard. Neither your text nor the file on disk is lost.
- **"The file changed on disk".** An agent or another program wrote the file while you had changes: Reload from Disk takes theirs, Overwrite keeps yours. Autosave of that file waits until you choose.
- **"Not saved — …" or a store problem in the sidebar** (a full disk, no permission): the reason is shown once; nothing retries in a loop. Free space or fix the permission, then type again or choose Try Again.
- **Quit with sessions running** asks first ("Stop and Quit" / Cancel); closing the window does not quit.
- **For a bug report or the resources:** Help → Export Diagnostics… saves a text file with versions, settings and counters only (no names, paths, output or environment), and the memory and CPU of AIDesk itself and of the terminals' programs (the CLIs, their MCP servers, shells) apart. Look at it before sending it anywhere.
- **The app's log:** `log show --last 30m --info --predicate 'subsystem == "dev.aidesk.AIDesk"'`.
- **The activity log (beta):** from the launch on, AIDesk writes one line every 5 minutes to `~/Library/Logs/dev.aidesk.AIDesk/activity-YYYY-MM-DD.jsonl` (Help → Show Activity Log opens the folder): the memory and CPU of AIDesk and, apart, of the terminals' programs; how many projects, sessions, live sessions by agent, agents by state, agents waiting for you; the main window's worst hang while AIDesk was in front; the Mac's free memory, load and heat (PhpStorm or anything else running shows there too); plus a line at the launch (the Mac's model, chip, memory, macOS), at sleep, at wake and at Quit. Numbers, states and versions only — no names, paths, output or environment; nothing is sent anywhere. A day is about 250 KB; days older than 30 are deleted. After a working day, send the day's file; `python3 -I app/Scripts/activity-summary.py <file>` prints it by hour.

## Beta working day: what to notice

Write down, with the time, anything in these groups (the categories of phase 11.7); a short line is enough:

1. **Focus and input** — a keystroke that went to the wrong place or got lost, a terminal that lost the focus, a paste or a line break that went wrong.
2. **Notifications and statuses** — an agent that waited without a mark or a notification, a mark or a notification without a reason, a status that stayed wrong.
3. **Dates and times** — a time you could not understand or that was wrong, a timeline row in the wrong place.
4. **Distant tabs** — a session that was hard to find or to reach (⌘E, ⌘K, ⇧⌘U, the Attention island).
5. **Editor and conflicts** — a save you did not expect, a conflict banner, text you think was lost, a file an agent read in the middle of your typing.
6. **Resources** — the Mac getting slow or warm, with the time (the activity log notes AIDesk's memory and CPU and the Mac's load by itself every 5 minutes; note what you felt). At the end of the day send that day's `activity-….jsonl` (Help → Show Activity Log).
7. **Anything else** — something missing, confusing or ugly; a crash (what you did just before).

Mark each one **blocking** (it lost data, a process or input, or stops the work) or not. Blocking ones are fixed before the beta is accepted; the rest go to the backlog.

## The second beta day (after the fixes of 11.8)

A shorter day, the same notes as above, and in particular:

- a link printed by Claude Code (underlined) opens with a click; a path in plain text opens with ⌘-click;
- a screenshot pasted with ⌘V reaches Claude Code and Codex as an image;
- an agent that left work in the background says "working in the background" and does not call you until it is done;
- the tab's ×: the question, the session in History, Resume from there;
- AIDesk's CPU while agents work (the activity log; it was about 20–35% of a core on the first day).

## The short check after the second beta day (build 2)

About 15 minutes on the zip of build `1.0.0 (2)`; each line is one fix of the second day (`handoffs/11-beta-acceptance.md`, "11.7 — the second beta day"):

1. **Attention after Stop & Quit (F13)** — leave two sessions unread (one finished, one with Mark as Unread), then AIDesk → Stop & Quit and open AIDesk again: both are back in Attention with the project's badge and the Dock counter, and no notification comes.
2. **A watch is not work (F18)** — in a Claude session, a turn that publishes or updates an artifact (or anything that keeps a subscription open) ends as **finished**, not "working in the background".
3. **Links in your prompt (F15)** — type a prompt with a web address in it; once Claude shows it, the address is blue as Claude's own links, and a click on it opens the browser; a file path in plain text still needs ⌘-click.
4. **"N running" (F16)** — stands out in the projects list.
5. **History by last activity (F20)** — ⌘E → History: the newest "Last activity" first.
6. **Search by ID (F21)** — `/status` in a Claude session, copy the first 8 characters of its Session ID, ⌘K and paste: that session is found.
7. **About (F22)** — AIDesk → About AIDesk: "Developer: Greceanii Nicolai" with "with Claude & Codex" on the next line, and version 1.0.0 (2).

## The check of build 8 (phase 20, the first week's fixes)

About 15 minutes on the zip of build `1.0.0 (8)`; each line is one fix (`handoffs/20-week-one-fixes.md`). Quit AIDesk and copy the data folder first (see "Before a new build"): build 8 adds one setting to the database, no migration, and build 7 still opens it.

1. **Pin and Unpin (F24)** — Pin a project from its row's menu: it moves to "Pinned" with the pin icon, and its menu says **Unpin**; Unpin brings it back. Do it twice, also with a project in a group.
2. **Worktrees at launch (F25)** — quit and open AIDesk: every project with worktrees has its chevron and tree at once, without a click on it. Fold one tree, quit, open: it is still folded. `git worktree add` in a terminal for a project not shown: its tree shows the new worktree.
3. **An image file from Finder (F27)** — in `~/Screenshots`, ⌘C on a screenshot, then ⌘V in a Claude Code prompt and in a Codex prompt: `[Image #1]` (or Codex's image) appears; ⌃C clears it.
4. **Long background work (F30)** — ask Claude Code to run a long command in the background (for example `sleep 1200` with `run_in_background`); switch to another project: the project keeps its working ring past 15 minutes, until the command ends.
5. **The highlight (F35)** — add two projects and sort them by dragging; choose another project: only the chosen row is filled blue.
6. **The crash (F34)** — popups (menus, the branch popup) on the external 1x screens, opened and grown (a submenu): no crash.

## The check of build 14 (phase 21, the first week's features)

About 20 minutes on the zip of build `1.1.0 (14)` (9 was the same features before the fixes of F26, 10 before the tab groups' Chrome look, 11 before the selected tab's open outline, 12 before the ▶ of a long session's code blocks, 13 before the fixes of PR 25's reviews); each line is one feature (`handoffs/21-week-one-features.md`, `UX.md`, "The first week's features"). Quit AIDesk and copy the data folder first (see "Before a new build"): builds 9 to 14 add four settings to the database (tab groups, the notification history, the Markdown views, the Full Access tabs), no migration, and build 8 still opens it.

1. **Logos (F36)** — the tabs and the sessions popup (⌘E) show the Claude Code and Codex logos; a shell tab keeps `$`.
2. **Codex — Full Access (F31)** — "+ Session" → Codex — Full Access: the tab has the amber shield, the pane header says "Full Access · no sandbox, no approvals"; an ordinary Codex tab beside it has neither. Quit and open: the shield is still there.
3. **▶ for a suggested command (F26)** — ask Claude Code something that makes it suggest a `!` command (for example "how do I list this folder's files? suggest a ! command, do not run it"); when it waits for you, hover the ▶ left of the command, then click it: the command runs in Claude's shell mode, also with a path in it, and Claude then answers its output (a model turn, as when you type `!` yourself). Also in a long or resumed session, in a code block, and for each of several steps whose commands differ only after the wrap (each ▶ runs its own). A recap or text naming `!222` gets no ▶. While Claude works, the ▶ is off and its tooltip says why. Build 14: Return is pressed only when the input holds exactly the clicked command, so click one ▶ in Claude Code and one in Codex (Codex shows the output only, no model turn); a double click runs it once; scrolled back to an older command, its ▶ still runs.
4. **Notification history (F28)** — let two agents finish while another project is shown; the clock button after "Attention" lists both; a click opens the session; Clear History empties it.
5. **Tab groups (F29)** — a tab's menu → Add Tab to Group → New Group (or ⌥⇧⌘G); name it, pick a colour (the ring in the panel moves to it; the chip is filled with it as in Chrome, one line of it runs under the group's tabs, and goes up round the group's selected tab, whose outline is open at the bottom with rounded feet); drag another tab into it and one out; click the chip to collapse it (⌥⌘G); let an agent in it wait: the chip shows its dot. Collapsed: ⇧⌘] / ⇧⌘[ and ⌘1…9 pass its tabs by; New Session in Group opens it. Quit and open: the groups are back.
6. **Markdown (F32)** — open a project's `README.md`: Split; switch to Preview and back; a link to another `.md` of the project opens it, a web link opens the browser. Quit and open: each file keeps its view.
7. **Search (F33)** — in an open file ⌘F, type a word, ↩ / ⇧↩ and ⌘G / ⇧⌘G walk the matches, Aa / W / .* narrow them, Esc closes. In a terminal ⌘F opens the terminal's find bar. ⇧⌘F: a word from the project — results by file, the line's neighbours on the right; ↩ opens the file at the line; nothing from `vendor` or `node_modules`. ⇧⌘O: a file name, ↩ opens it; ⌘P still focuses the side panel's search.
8. **Version** — AIDesk → About AIDesk: version 1.1.0 (14).

## The check of build 15 (phase 22, the third batch, version 1.1.1)

About 20 minutes on the zip of build `1.1.1 (15)`; each line is one item of the list of 2026-11-26 (`handoffs/22-third-batch.md`, `UX.md`, "The third batch"). Quit AIDesk and copy the data folder first (see "Before a new build"): build 15 adds two settings to the database (the groups of projects and In Work), no migration, and build 14 still opens it.

1. **Menus (F37)** — a tab's right click → move the pointer between Add Tab to Group and Remove from Group: the menu stays where it is.
2. **▶ for a long command (F39)** — in Claude Code, ask for a long `!` command that wraps over two or three lines; when it waits for you, click its ▶: it runs.
3. **History keeps the group (F42)** — close a group (Close Group…); ⌘E → History: its sessions show the group's label; Resume one: its tab comes back into the group.
4. **Images (F38)** — open a PNG and a JPG from the tree: the picture fits; Fit / 100 %, − / +, ⌘+ / ⌘− / ⌘0 while it has the focus, a pinch. A GIF: its first frame and ▶. An SVG: Split shows the code and the picture; edit the code, the picture follows. A broken image says why, with Open as Text.
5. **Groups of projects (F40)** — the + at the bottom of the projects island → New Group…, type a name, Return; drag a project onto it; right click its header: Rename Group…, Move Group Up / Down; drag the header above another group; Delete Group…: its projects go to Projects. Quit and open: the groups and their order are back.
6. **In Work (F43)** — hover a project: ☆ on the right; click it (★ stays); switch to In Work (⌃⌘2): the project is there; drag to reorder; ★ again removes it. Quit and open: the list and the chosen tab are back.
7. **Tab Overview (F44)** — in a project with several groups, the 2×2 button before All N (or ⇧⌘\\): "Needs you" first, then the groups in columns; type a word, ↑↓←→ move, Return opens the tab, Esc closes and your terminal has the focus again.
8. **The project icons** — projects with and without worktrees: the folder icons line up in one column.
9. **Version** — AIDesk → About AIDesk: version 1.1.1 (15).
