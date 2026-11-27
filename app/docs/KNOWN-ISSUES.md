# Known issues and accepted limits of the beta

What AIDesk does not do, or does with a known limit, in the phase 11 beta. Each row names its source; "accepted" means the user agreed to it (with the date), "proposed" means it waits for the user's agreement. Every row was agreed with the user at the end of the beta, 2026-10-30 (A28). Ideas and wishes are in [`../../BACKLOG.md`](../../BACKLOG.md).

## Processes and recovery

| Limit | What it means for you | Status | Source |
|---|---|---|---|
| No live reattach after Quit or a crash | The app owns the terminals' programs: Quit asks and stops them; a crash ends them. After a restart a session is a read-only history; Resume continues an agent's conversation with the CLI's own resume in a new run | accepted 2026-10-13, confirmed 2026-10-22 | ADR-002; A30 not applicable |
| Codex leaves its MCP servers after a crash or `kill` of AIDesk | 2 processes of a killed Codex (its MCP servers, in a group of their own) keep running until you end them (Activity Monitor, or `pkill -f <server>`); the same happens when any terminal closes on a live Codex. AIDesk does not end them at the next launch (a PID from a dead app proves nothing) | accepted 2026-10-27 | RISKS Q22 |
| A downgrade refuses newer data | A build older than your database (after a migration) refuses it and saves nothing. Copy the data folder before trying a new build (USER-GUIDE, "Your data") | accepted (phase 08 design) | RISKS Q38 |

## Agents and statuses

| Limit | What it means for you | Status | Source |
|---|---|---|---|
| A status needs the CLI's hooks | Without hooks (Settings → Agent events off, or Codex refusing its trust hashes) a session's state is "unknown" with the reason; AIDesk never guesses from silence | by design | ADR-005, RISKS Q04, Q24 |
| Your global CLI hooks run in AIDesk sessions too | Sounds or notifications of your own `~/.claude` / `~/.codex` hooks fire beside AIDesk's; AIDesk never edits them (a filter by `AIDESK_SESSION_ID` was given in phase 04) | by design | RISKS Q21 |
| Codex does not follow a live theme switch | After View → Appearance changes, Codex's blocks keep the old background until a new session or a resume; Claude Code follows | accepted 2026-10-30 | RISKS Q29 |
| A wait for your answer does not survive Quit | The Attention list comes back after Quit with what you had not read and your own marks; a question or a permission request is not, because the agent that asked ended with the app | by design (F13) | the second beta day |
| Hook order changes between CLI versions | A CLI update may change what a status shows until AIDesk is checked against it (`Scripts/test.sh cli-resume`) | accepted 2026-10-30 | RISKS Q39 |

## Terminal

| Limit | What it means for you | Status | Source |
|---|---|---|---|
| A visible streaming terminal draws on the CPU | About 7–9% of a core while a shown terminal prints continuously on the Retina screen (two in a split ~16%); hidden terminals cost almost nothing | accepted as the budget of phase 09 | RISKS Q27, PERFORMANCE.md |
| VoiceOver cannot read the terminal | SwiftTerm 1.99.0 exposes no text to accessibility; the rest of the window is accessible | accepted 2026-10-30 | RISKS Q25 |
| ⌘V attaches an image only when the clipboard holds just an image, or image files copied in Finder | ⌘V then sends the CLIs' own ⌃V and Claude Code or Codex attaches the image; image files copied in Finder are pasted as their quoted paths, which both CLIs attach (build 8, F27); a clipboard with other text and an image pastes the text | by design (F2, F27) | A03, the first beta day; phase 20 |
| A plain address is blue only when the whole of it arrives at once | AIDesk draws a web address of plain text (your prompt, a log) as the agents draw their links; one cut between two pieces of output, or typed into Claude's input field letter by letter, stays plain until it is drawn again — a click still opens it | accepted 2026-10-30 | F15, T56 |
| A history shows 2500 lines at a time | Earlier Output / Later Output page through a long run; a page that starts inside a full-screen program may lack that program's modes; a pane narrower than the recorded one re-wraps lines | accepted (phase 05 design) | ADR-004 |
| No search across terminal output | ⌘F finds in the output of the terminal you are in (its own find bar, since 1.1.0 (9), phase 21 F33); ⌘K searches titles, agents, folders and notes, not output, and no index of the recordings exists. The editor and the diff have ⌘F too | accepted 2026-10-30 | PRODUCT.md, BACKLOG B03 |

## Files and editor

| Limit | What it means for you | Status | Source |
|---|---|---|---|
| An agent may read a file in the middle of your typing | Save as you type writes within 1.5 s of a pause; an agent in the same folder can see a half-made change. Its own change is never overwritten (a conflict) | accepted 2026-10-22 | RISKS Q44 |
| Build 5 only: a change can show late | In the zip of build 5, when opening a file in another folder comes within 0.3 s of a write, the Changes list or the tree may not show that write until the next change or a refresh | fixed in build 6 | `validation/17-security-audit.md` |
| No version history of files (Local History) | Only the drafts of unwritten text and Revert to Opened Version; Git is the history | backlog (P1) | BACKLOG B01 |
| Large and binary files are read-only | Above 10 MB, binary, not UTF or unreadable files open read-only; above 1 Mi characters without highlighting | by design (phase 06) | ADR-011 |
| Copy Path / Copy Reference froze the app once (F41) | Seen once on the user's work Mac in 1.1.0; not reproduced there again nor here on 108 006 files (each step 7–33 ms). If it comes back: `sleep 5 && sample AIDesk 25 -mayDie -file ~/Desktop/aidesk-freeze.txt` while it hangs, and send the file | not reproduced (2026-11-27) | `handoffs/22-third-batch.md` 22.3 |
| An SVG's preview leaves out scripts and anything outside the file | Remote images, other files, `@import` and fonts are not drawn; a chip counts them. Editing images is not offered | by design (phase 22, F38) | SECURITY.md |
| No commit, push or checkout from the UI | AIDesk shows changes and diffs; worktrees and branches only by an explicit action | by design (2026-10-20, 2026-10-22) | PRODUCT.md |

## Resources and data

| Limit | What it means for you | Status | Source |
|---|---|---|---|
| Sessions made in the same second may swap places after a restart | Their creation time is kept in seconds; while no tab of theirs was dragged, two made within one second come back in the store's order. A dragged order is always kept | accepted 2026-11-27 | `handoffs/22-third-batch.md` 22.4 |
| Short stalls of the window under a heavily loaded Mac | The beta log showed a few main-thread pauses of 100–720 ms an hour with the system load at 20–70; not felt in the day's work. Measured again in phase 16 (BACKLOG B02) | accepted 2026-10-30 | F23, BACKLOG B02 |
| Tab Overview takes about 0.13 s to open with 40+ tabs | With 11 groups and 44 tabs the sheet appears 130–180 ms after ⇧⌘\\ (one pause of the window per opening, above the 100 ms stall budget); nothing runs while it is open or closed. The time is SwiftUI laying out the 44 rows and 11 group menus, no code of AIDesk stands out in a profile | accepted for 1.1.1, to measure again (phase 22) | `validation/22-third-batch.md` |
| The footprint grows for the first 2–3 hours, then holds | ~155 MB plateau in an 8-hour workday soak; memory the allocator keeps after peaks, not a leak | accepted 2026-10-21 | RISKS Q42 |
| A large highlighted file costs memory while shown | ~60 MB for 1 MB of dense PHP, freed when closed | accepted (phase 09) | RISKS Q36 |
| Recordings are deleted by age and size | 2 GB and 90 days by default; a change in Settings applies at once and cannot be undone | decided 2026-10-27 | ADR-004 |
| Recordings are not in Time Machine | Excluded on purpose (size, secrets); the database is backed up | decided 2026-10-27 | ADR-004 |

## What the CLIs do not report

| Limit | What it means for you | Status | Source |
|---|---|---|---|
| Codex has no "turn failed" event | A Codex turn that fails shows as finished; Claude Code reports it (StopFailure) | accepted 2026-10-30 | CLI-INTEGRATION.md, the status table |
| Background work is read only from Claude Code | A Claude session with a background shell, subagent or workflow stays "working in the background"; a watch (an artifact's comment subscription, `monitor`) does not count. AIDesk reads no background work from Codex: its session is finished at its Stop. Since build 8 (F30) the claim lasts while the processes the work left run; a background subagent without its own process, silent for 15 minutes, still becomes "status unknown"; a long-lived helper (an MCP or language server) the agent first starts in a turn that ends with background work is taken for that work, so the claim lasts until the next turn (the review of PR 24: AIDesk sees only the process tree, not what each process is for) | accepted 2026-10-30 | F3, F18, F30; Claude Code 2.1.314 |
| Other programs have no status | A shell or another CLI has no hooks: its state is unknown, a terminal's attention signal (OSC 9) still reaches Attention | by design | ADR-005 |

## Git and security

- AIDesk does not run filters a repository defines in its own configuration when it looks at it (status, diff; phase 17, `SECURITY.md` SEC-01). A repository with its own local filter (`git-crypt`, `git lfs install --local`) can therefore show a file as changed in Changes, and its diff shows the stored bytes. Filters from your `~/.gitconfig`, `git-lfs` usually, work as before.
- Switch, New Branch and the other Git actions you choose behave as in a terminal: the repository's hooks and filters run (`SECURITY.md` SEC-04). Do not act on a repository you do not trust.
- A file that is a link to somewhere outside the project opens read-only until you choose Edit Anyway (SEC-05). It lasts until the tab is closed, or until the link leads somewhere else. A file whose folder later becomes such a link turns read-only too.
- A repository with a filter whose name is not UTF-8 shows an error instead of its status (SEC-01). In a partial clone, a diff of a file not yet fetched shows Git's error: AIDesk never fetches.
- A session whose saved reference is not a valid session ID cannot be resumed: AIDesk says so, start a new one (SEC-03).
- AIDesk is not a sandbox: an agent runs with your rights. See `SECURITY.md` for the threat model.

## Not in this beta

| Limit | What it means for you | Status | Source |
|---|---|---|---|
| The beta's requests come in later phases | Projects ordered by drag and hidden for a while, the app icon, the usage limits in the side panel, tabs reordered (phase 16); a security audit (phase 17); scenarios across sessions (phase 18) | decided 2026-10-29, 2026-10-30 | F9–F12, F14, F17, F19 |

## Platform

| Limit | What it means for you | Status | Source |
|---|---|---|---|
| macOS 15+, Apple silicon only, built locally with an ad-hoc signature | Not notarized; no installer or updates (optional phase 12). Notifications of an ad-hoc build ask for permission at the first notice | accepted 2026-10-14 | ADR-006, RISKS Q12, Q30 |
| SwiftTerm 1.99.0 is a preview release | Pinned exactly; an update is a separate change with its checks | accepted (phase 00) | ADR-003, RISKS Q23 |
