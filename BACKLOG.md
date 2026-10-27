# Backlog

What the personal beta (phase 11) leaves for later, by priority. A row names where it came from and why it waits; nothing here is promised. Blocking defects are not kept here: they are fixed in the phase that finds them (11.8).

Priorities: **P1** — wanted soon after the beta; **P2** — useful, no pressure; **P3** — cosmetics or an idea.

| ID | Item | Priority | Source | Why it waits / note |
|---|---|---|---|---|
| B01 | **Local History** — versions of a file as the editor saved them, as in PhpStorm: a list per file with times, a diff against the current text, restore | P1 | The user, 2026-10-27 (phase 11 decisions) | A safety net for save as you type (RISKS Q44): an agent or the user can still lose a half-typed change only through a later edit, never through AIDesk, so the beta goes without it. Needs its own storage limit beside the recordings' (ADR-004) and a design board |

The beta working day (11.6 / 11.7) adds its non-blocking findings here with the category of 11.7.
