# Product requirements and boundaries

## Starting point

The user works on PHP projects in PhpStorm. In each one they usually open 3–6 terminals with Claude CLI / Codex CLI; during a day they work on 5+ projects in parallel. Slowdowns are noticeable with many open projects, even when the agents are waiting. Target Mac: Apple M2 Pro, 32 GB RAM, macOS 15.7.4.

From the workflow screenshot (`references/phpstorm-workflow.jpg`): several PhpStorm windows stacked on top of each other, each with a Terminal panel with 3+ Claude tabs; the tab titles ("✳ MR 2370 code review") are set by Claude Code itself via the terminal title; every window has the Commit panel and the project tree open. The main difficulty is figuring out in which window and which tab an agent is waiting for a reply.

Besides terminals, the user looks at the structure, files, search, Git and diff; rarely edits a file by hand. Both a shared working folder for several agents and separate Git worktrees must be supported.

## Confirmed requirements

| ID | Requirement | Priority |
|---|---|---|
| R01 | A desktop app only: macOS (phases 00–22) and, since the user's decision of 2026-11-28, a separate native Windows version that repeats the Mac app's look and functions as closely as the platform allows (ADR-014, phases 23 and later) | P0 |
| R02 | Real Claude CLI, Codex CLI and a regular shell in the project environment | P0 |
| R03 | Many projects and many sessions in one project; no hard product limit of 5 projects / 6 tabs | P0 |
| R04 | Sessions as horizontal tabs in one row | P0 |
| R05 | All tabs are reachable via a popup / list; the layout does not break when space runs out | P0 |
| R06 | The terminal is the main work area | P0 |
| R07 | The project tree is visible next to the terminal and can be hidden | P0 |
| R08 | Opening a file for viewing and occasional editing / saving | P1 |
| R09 | A shared folder and separate Git worktrees; the context of the selected session is unambiguous | P0 |
| R10 | The full date and time help to recall when and what was run in a session | P0 |
| R11 | Moderate resource usage; the app in the background creates no constant load | P0 |
| R12 | File search, viewing changes and Git diff | P1 |
| R13 | A light and a dark theme; an own design system ("Refined Islands", evolved from the JetBrains Islands look) with a prototype of every screen, frozen by the user on 2026-10-22 (ADR-012; values in `design/system/tokens.json`, contract in `DESIGN-SYSTEM.md`) | P1 |

## Proposed behaviour adopted as a working basis

These details came from the proposed mockup. They can be refined through real use; they are not additional verbatim user requirements.

- Popup of all sessions: search by title / agent / environment, statuses, last activity, history filter.
- The selected session is remembered separately for each project.
- The task title can be changed; the agent and the working folder are known.
- Pinned projects, groups, global search and a list of items needing attention.
- An agent waiting for input / permission or one that finished its task is marked with a tab and project badge, a macOS notification and a Dock counter; a hotkey jumps to the next waiting one. The source is confirmed events only (hooks, terminal signals).
- The default session title is taken from the terminal title set by the CLI; a manual title takes priority.
- Two terminals of one project side by side; the tree can be hidden then.
- ~~A file opens for viewing; a separate button enables editing.~~ **Changed 2026-10-22 (user, phase 10, ADR-013):** a file opens editable and is saved as you type, as in PhpStorm — after a 1.5 s pause in typing (1–2 s in Settings → Editor, on by default), when the focus leaves the text, when a file is switched or closed, when the window closes and at Quit; ⌘S saves at once. Every write is the phase 06 atomic save with its disk check: a file an agent changed is never overwritten silently (the conflict banner, that file's autosave paused until the user chooses). Only the limited files stay read-only (binary, above 10 MB, not UTF, unreadable). Close, window close and Quit ask only about buffers that could not be written. Accepted risk: an agent may read a file in the middle of the user's typing (RISKS Q44).
- Editor drafts (decided 2026-10-22, phase 10, ADR-013): text that could not be written (a conflict, a write error, the last seconds before a crash) is kept as a draft in AIDesk's data — never in the file itself, readable by the user only — and offered after a crash or a restart with Restore Changes / Discard; a file changed outside meanwhile is a conflict where neither the text nor the file is lost; a draft goes after Save or Discard.
- One AIDesk per data directory (decided 2026-10-22, phase 10, ADR-002, RISKS Q34): a second copy says "AIDesk is already running", brings the first to the front and quits without writing anything.
- The start of a new run, confirmed task boundaries and a resume have separate time records.
- The tooltip shows the exact date / time; the list shows a short date. Timezone from the system settings, initial example Europe/Chisinau.

## Scale

Examples in the mockup: 32 projects, 288 sessions, 24 sessions in the selected project. This is demo data, not a promise to run 288 agents at once on a Mac with 32 GB.

Test baseline: 50 projects and 1000 history records; 30 live test PTYs, of which 5 actively produce output and the rest wait; 1–2 visible terminals. Extended load — 60 PTYs. The numbers are design test scenarios, refined after phase 00.

## What the personal beta includes

Real terminals; organization of projects and tabs; the popup; the attention queue and notifications about waiting agents; storage of titles / paths / dates; bounded scrollback and a history archive; the tree; a simple editor; search; Git diff; creating / attaching worktrees; reliable statuses with an explicit unknown; recovery of the list and history after a restart; measured performance.

## What is not included yet

A mobile / Linux version, a server, accounts, cloud sync, an own IDE with PHP intelligence, a debugger, LSP indexing of all projects, a marketplace, an agent via an own API instead of the installed CLI, automatic commits / merge / deploy.

## Open decisions

- Build our own app, fork an open-source product (cmux) or take a ready-made one (Conductor, Superset)? Decided in phase 00 from the comparison results (ADR-008).
- Keep running processes after a full Quit or a UI crash? **Decided (ADR-002, 2026-10-13; confirmed for phase 10 on 2026-10-22): no — the base mode below; no helper, no reattach.** Proposal: a personal MVP with explicit termination on Quit; after a crash — provider resume (`claude --resume` with a preset `--session-id`, `codex resume`), which keeps the agent context; keeping live processes after Quit is a separate agreed mode (ADR-002). Do not end anything without a warning about live processes.
- ~~Is a commit from the interface needed?~~ **Decided 2026-10-20 (user, before phase 07): no.** AIDesk only shows the changes and their diff; the agents or the user commit in the terminal. The app never changes the Git state (no stage, commit, push, checkout, reset, stash, fetch, gc) except creating or attaching a worktree by an explicit user action (07.4). **Extended 2026-10-22 (user, gate 3 of phase 15, ADR-012):** from the worktree menu of the projects island, after a confirmation, removing a worktree with `git worktree remove` (never `--force`: Git refuses one with changes; the branch stays), and creating a branch from a row's branch, switched to in that folder or not. **Extended 2026-10-28 (user, the list before the beta day of phase 11, prototype P3.A):** switching a branch from the branch popup (⌥⌘B, the top bar's branch): `git switch` to a local branch, `git switch --track` for a remote one, `git switch --detach` for a tag or a revision, and New Branch… (`git switch -c`) — never forced: Git refuses when uncommitted changes would be overwritten and AIDesk shows its words; a confirmation when sessions run in that folder. Still not from the UI: commit, push, pull, fetch, merge, rebase, reset, stash, delete a branch. A commit from the UI would be a separate change of scope with an ADR.
- How detailed should search inside the terminal history be? MVP: metadata + limited search of the current terminal; a full index of archives is a separate extension.
- What is the minimum macOS and is an Intel build needed? Check the target Mac. Answered: macOS 15.0, arm64 (ADR-006); an Intel build at the very end, phase 19 (the user, 2026-10-30).
- Is a separate shell profile / different project environments needed? Start with the installed shell and an explicitly chosen cwd; do not invent automatic Docker management.
- ~~Log retention period and disk limit — propose a reasonable configurable default, confirm before the personal beta.~~ **Decided 2026-10-27 (user, phase 11, ADR-004):** the terminal recordings are kept within 2 GB in total and for 90 days after their run ended; both are settings (1–20 GB; Never / 30 / 90 / 180 / 365 days). A recording run is never touched; the history says honestly that a recording was removed after the retention period, and when. The recordings folder is excluded from Time Machine (the folder's own attribute); the database, the projects, the notes and the drafts stay in the backup.
- **Local History** (versions of a file as the editor saved them, as in PhpStorm) — **backlog, not in phase 11** (user, 2026-10-27): a safety net for save as you type (RISKS Q44); `BACKLOG.md`.

## Usefulness criterion

The user spends a real working day in the app on several projects, quickly finds the right session by title / date, can look at a diff / file and does not lose input or tasks when switching. In a comparable scenario the shell overhead is lower than the measured PhpStorm approach. The comparison is recorded with a caveat: the new shell does not provide all IDE functionality.
