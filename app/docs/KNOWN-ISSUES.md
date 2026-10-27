# Known issues and accepted limits of the beta

What AIDesk does not do, or does with a known limit, in the phase 11 beta. Each row names its source; "accepted" means the user agreed to it (with the date), "proposed" means it waits for the user's agreement at the end of the beta (A28). Ideas and wishes are in [`../../BACKLOG.md`](../../BACKLOG.md).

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
| Codex does not follow a live theme switch | After View → Appearance changes, Codex's blocks keep the old background until a new session or a resume; Claude Code follows | proposed | RISKS Q29 |
| Hook order changes between CLI versions | A CLI update may change what a status shows until AIDesk is checked against it (`Scripts/test.sh cli-resume`) | proposed | RISKS Q39 |

## Terminal

| Limit | What it means for you | Status | Source |
|---|---|---|---|
| A visible streaming terminal draws on the CPU | About 7–9% of a core while a shown terminal prints continuously on the Retina screen (two in a split ~16%); hidden terminals cost almost nothing | accepted as the budget of phase 09 | RISKS Q27, PERFORMANCE.md |
| VoiceOver cannot read the terminal | SwiftTerm 1.99.0 exposes no text to accessibility; the rest of the window is accessible | proposed | RISKS Q25 |
| Codex pastes an image with ⌃V, not ⌘V | ⌘V pastes text | by design of Codex | A03 |
| A history shows 2500 lines at a time | Earlier Output / Later Output page through a long run; a page that starts inside a full-screen program may lack that program's modes; a pane narrower than the recorded one re-wraps lines | accepted (phase 05 design) | ADR-004 |
| No search inside terminal output | ⌘K searches titles, agents, folders and notes; a terminal or a history has no find bar (select and copy work), and no index of the recordings exists. The editor and the diff have ⌘F | proposed | PRODUCT.md |

## Files and editor

| Limit | What it means for you | Status | Source |
|---|---|---|---|
| An agent may read a file in the middle of your typing | Save as you type writes within 1.5 s of a pause; an agent in the same folder can see a half-made change. Its own change is never overwritten (a conflict) | accepted 2026-10-22 | RISKS Q44 |
| No version history of files (Local History) | Only the drafts of unwritten text and Revert to Opened Version; Git is the history | backlog (P1) | BACKLOG B01 |
| Large and binary files are read-only | Above 10 MB, binary, not UTF or unreadable files open read-only; above 1 Mi characters without highlighting | by design (phase 06) | ADR-011 |
| No commit, push or checkout from the UI | AIDesk shows changes and diffs; worktrees and branches only by an explicit action | by design (2026-10-20, 2026-10-22) | PRODUCT.md |

## Resources and data

| Limit | What it means for you | Status | Source |
|---|---|---|---|
| The footprint grows for the first 2–3 hours, then holds | ~155 MB plateau in an 8-hour workday soak; memory the allocator keeps after peaks, not a leak | accepted 2026-10-21 | RISKS Q42 |
| A large highlighted file costs memory while shown | ~60 MB for 1 MB of dense PHP, freed when closed | accepted (phase 09) | RISKS Q36 |
| Recordings are deleted by age and size | 2 GB and 90 days by default; a change in Settings applies at once and cannot be undone | decided 2026-10-27 | ADR-004 |
| Recordings are not in Time Machine | Excluded on purpose (size, secrets); the database is backed up | decided 2026-10-27 | ADR-004 |

## Platform

| Limit | What it means for you | Status | Source |
|---|---|---|---|
| macOS 15+, Apple silicon only, built locally with an ad-hoc signature | Not notarized; no installer or updates (optional phase 12). Notifications of an ad-hoc build ask for permission at the first notice | accepted 2026-10-14 | ADR-006, RISKS Q12, Q30 |
| SwiftTerm 1.99.0 is a preview release | Pinned exactly; an update is a separate change with its checks | accepted (phase 00) | ADR-003, RISKS Q23 |
