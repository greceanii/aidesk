# Backlog

What the personal beta (phase 11) leaves for later, by priority. A row names where it came from and why it waits; nothing here is promised. Blocking defects are not kept here: they are fixed in the phase that finds them (11.8).

Priorities: **P1** — wanted soon after the beta; **P2** — useful, no pressure; **P3** — cosmetics or an idea.

| ID | Item | Priority | Source | Why it waits / note |
|---|---|---|---|---|
| B01 | **Local History** — versions of a file as the editor saved them, as in PhpStorm: a list per file with times, a diff against the current text, restore | P1 | The user, 2026-10-27 (phase 11 decisions) | A safety net for save as you type (RISKS Q44): an agent or the user can still lose a half-typed change only through a later edit, never through AIDesk, so the beta goes without it. Needs its own storage limit beside the recordings' (ADR-004) and a design board |

| B02 | **Main-thread stalls** of 100–720 ms, a few to 29 an hour while agents work (the second beta day's log, `validation/11-beta-acceptance/raw/beta-day-2/`; p99 ~11 ms) | P2 | The activity log of 2026-10-30 (F23; resource behaviour) | Not felt by the user ("smooth"); the log has no cause. Profile with the activity log's sample times beside a Time Profiler run on a working day with many live sessions before changing anything Phase 16.6 takes it, with phase 11's footprint +22 MB against its start (perf-smoke 2026-10-30). Phase 16.6 so far: the footprint explained (`validation/16-beta-requests.md`); the stalls do not follow the Mac's load and fixtures do not reproduce them, 10 minutes of the working app showed the ~100 ms ones (the visible terminal's repaint in SwiftTerm through CoreText on the main thread; SwiftUI's update after a click), not the 300 ms ones. Next: a longer Time Profiler run of a build whose binary was not replaced meanwhile, so that AIDesk's and SwiftTerm's frames have names; a GPU renderer only if the user comes to feel it |
| B03 | **Find in a terminal and a history** — ⌘F over a terminal's output and a history's page, then perhaps a search across the recordings | P3 | KNOWN-ISSUES, accepted 2026-10-30 | Not asked for in the two beta days; select and copy work. A search across the recordings needs an index of what may hold secrets (RISKS Q07) |
| B04 | **A drag seems to stall at the drop** (projects, tabs): the system's drag image stays over the row for about 0.27 s after the rows changed place | P3 | The user's look at phase 16's build 4, 2026-11-01: "a subjective opinion", everything works | The rows move at once and the save is asynchronous; seen on a test recording with fixture data, not measured on the user's data. Removing the image's delay means replacing the system drag (`onDrag`) with an own gesture and an own lifted row, so only if the user comes to mind it |

The beta working day (11.6 / 11.7) adds its non-blocking findings here with the category of 11.7. The larger requests went to phases 16–18 (`STATUS.md`).
