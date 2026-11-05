# Phase 21 — The first week's features

Effort: 5–8 days. Status — `../STATUS.md`. General workflow — `../START-HERE.md`.

## Goal

Build the new features from the user's list after a week of daily use (2026-11-05, F26, F28, F29, F31, F32, F33, F36; the list in `20-week-one-fixes.md`). Design changes are shown first as prototypes (ADR-012) and built after the user's choice.

## Dependencies

Hard: 15 (the design system), 20 (the week's fixes). Recommended before 18 (the user's order 12 → 20 → 21 → 18 → 19).

## Questions for the user before starting

The user's decisions of 2026-11-05 (not asked again):

- F31: a separate item "Codex — Full Access" in "+ Session"; the tab is marked; Codex starts as before otherwise; no project setting, nothing for Claude.
- F32: as in PhpStorm — Code / Split / Preview for `.md`.
- F29: as in Chrome without "move the group to a new window": a name, nine colors, collapse and expand, add and remove a tab (also by dragging), ungroup, close the group (with the usual confirmation of closing sessions); kept across restarts; a collapsed group shows when an agent in it waits.

Asked after 21.1, on the prototypes: the layout of each feature, the size of the agent icons (F36).

## Inputs

- [UX.md](../UX.md), [DESIGN-SYSTEM.md](../DESIGN-SYSTEM.md), [design/README.md](../design/README.md), [ADR-012](../decisions/ADR-012-product-design.md)
- [CLI-INTEGRATION.md](../CLI-INTEGRATION.md), [ADR-005](../decisions/ADR-005-agent-events.md), [SECURITY.md](../SECURITY.md)
- [DATA-MODEL.md](../DATA-MODEL.md), [TESTING.md](../TESTING.md), [PERFORMANCE.md](../PERFORMANCE.md)

## Steps

- **21.1** Prototypes first (ADR-012), in both themes: F26 (the play button beside a suggested command, its disabled state while the agent works, the command shown on hover), F28 (the notification history in the Attention island), F29 (groups in the tab strip, the group's menu, a collapsed group with a waiting agent), F31 (the menu item and the tab's mark), F32 (the `.md` modes), F33 (find in file, find in files with results, go to file), F36 (two or three icon sizes in the tabs). Republish both artifacts; the user chooses.
- **21.2** F36 and F31. F31: Codex with its Full Access preset for that tab only (the exact flags taken from the installed Codex's help, recorded in CLI-INTEGRATION; never `--dangerously-bypass-hook-trust`); the mark on the tab and in its tooltip; SECURITY.md updated.
- **21.3** F26: commands Claude suggests with `!` found in what the session shows (from real recordings in fixtures; Codex too if it has the same `!` mode); a click types the command into the prompt as one line — soft wraps removed, a real multi-line command joined safely (a backslash continuation kept as one command), control and escape characters dropped — and presses Return. Only while the agent waits for input; never on its own. SECURITY.md: a command from an agent's output runs only on the user's click, shown in full before it.
- **21.4** F28: the last 20 notifications kept in the store across restarts (what the notification showed, its time, its session); a click opens the session; a clear action. No agent message content beyond what the notification itself showed (ADR-005).
- **21.5** F29: tab groups in the model and the store (a migration if needed: say before the user's first launch what to copy, Q38), the tab strip, the group's menu, drag and drop with phase 16's tab order, keyboard and menu commands.
- **21.6** F32: Markdown preview — headings, lists, tables, code blocks, links, images from the project; links outside the project opened only as SECURITY.md allows; no remote content loaded on its own.
- **21.7** F33: Cmd+F finds in the open file (and in the terminal's output when the terminal has focus, if it does not already); Shift+Cmd+F finds text in all the workspace's files (case, word, regular expression; generated and ignored folders skipped; results grouped by file; a click opens the file at the line; cancellable, off the main thread); Shift+Cmd+O goes to a file by name (as Cmd+P, which stays). Hotkey conflicts checked against UX.md. No replace in this phase.
- **21.8** Tests (unit, snapshots in both themes, UI, the real CLIs opt-in with one short request per provider and the user's go for F26 and F31), perf-smoke (Find in Files measured on a large fixture), documents (UX, USER-GUIDE, CLI-INTEGRATION, DATA-MODEL, SECURITY), the report.

## Checks

- Groups, the notification history and the `.md` mode survive a restart.
- F26 never types into a working session or one waiting for a permission; the typed command equals the shown one.
- F31: a Full Access tab is marked; other Codex tabs unchanged; the global CLI configuration unchanged (SHA-256 before and after).
- Find in Files does not block the main thread; no new constant CPU while idle.

## Outputs

- Prototype boards in `design/`, both artifacts republished
- The seven features in the app
- `validation/21-week-one-features.md` and the handoff; the zip for the user

## Completion criteria

- [ ] The user's choices from the prototypes built and looked at by the user.
- [ ] SECURITY.md covers F26, F31 and F32; no regression in perf-smoke.
- [ ] The user's checks marked done only with the user's confirmation.

## Out of scope

- Replace in files; an index of the project for search.
- "Move the group to a new window".
- Full Access as a project default or for Claude.
