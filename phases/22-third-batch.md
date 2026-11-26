# Phase 22 — The third batch (1.1.1)

Effort: 5–8 days. Status — `../STATUS.md`. General workflow — `../START-HERE.md`.

## Goal

Fix the defects and build the requests from the user's list of 2026-11-26 (F37–F44) and ship them as version 1.1.1. Defects first, so they reach daily use even if the design work takes longer; design changes shown first as prototypes (ADR-012) and built after the user's choice.

## Dependencies

Hard: 15 (the design system), 21 (tab groups, the ▶ button, the Markdown views this phase builds on). The user's order (2026-11-21, 2026-11-26): 22 → a Windows phase (not in the plan yet; added later as its own phase) → 19 (Intel) → 18 (scenarios, last).

## Questions for the user before starting

The user's decisions of 2026-11-26 (not asked again):

- One phase, version 1.1.1: the defects first, then prototypes and the features; one build at the end (an intermediate build of the fixes allowed if the user asks).
- F38: images open as `.md` does — PNG, JPG, GIF, WebP as a picture; SVG with Code / Split / Preview.
- F40: groups of projects made and changed in the app; groups arranged in any order (not by name). No automatic sorting.
- F43: how a project is added to and removed from "In Work" is chosen on the prototypes (2–3 variants).

Asked at the start:

1. F39: an example of a long command whose ▶ did nothing (copied from the session, or the session named so the agent finds it in its own recording); Claude Code or Codex.
2. F41: in which project Copy Path / Copy Reference froze the app (its path, roughly how many files), from which row (a file or a folder, deep or near the root).

Asked after 22.5, on the prototypes: F43's variant, F44's variant (3–5 shown), the look of F38 and F40.

## The user's list (2026-11-26)

| ID | Request | Kind |
|---|---|---|
| F37 | In a menu with a submenu the menu "jumps" when the pointer moves from one item to the next | defect |
| F38 | Images cannot be viewed: `.php`, `.md`, `.txt` open well, `.svg`, `.png`, `.jpg` should be shown as pictures | feature |
| F39 | The ▶ button does not run a script when the script is long | defect |
| F40 | The project list: groups and their order | feature |
| F41 | In a large project, Copy Path / Reference in the Files tab freezes the whole app for about a minute | defect |
| F42 | The session history keeps the tab group a session belonged to | feature |
| F43 | Tabs in the project list, for example "Projects / In Work", and a way to add and remove the day's projects in "In Work" | feature |
| F44 | A better way to see the groups and tabs of sessions when a project has many of both: 3–5 variants as prototypes for the user's choice | feature |

F37, what the user's recording shows (`Screen recording 2026-11-26 at 09.55.01`, 27 s; outside Git): the right-click menu of a session tab (Rename Session…, …, Add Tab to Group ›, Remove from Group, Move Tab Left). While the pointer moves between "Add Tab to Group" and "Remove from Group", the submenu (New Group, Main) opens and closes, and at least once the whole menu redraws about 70 pt to the side and comes back. The likely cause to check first: the menu is rebuilt while open because the tab strip's view updates (status, timers, the group's state), so AppKit closes and reopens it. F41's Copy Path/Reference is a submenu of the same kind (`FilesPanel.swift`, `MenuEntry.submenu`), whose items are computed when the menu is built (`pathReferences`): check whether F37 and F41 share a cause.

## Inputs

- [UX.md](../UX.md), [DESIGN-SYSTEM.md](../DESIGN-SYSTEM.md), [design/README.md](../design/README.md), [ADR-012](../decisions/ADR-012-product-design.md)
- [DATA-MODEL.md](../DATA-MODEL.md), [ADR-009](../decisions/ADR-009-project-list-before-sqlite.md), [SECURITY.md](../SECURITY.md)
- [TESTING.md](../TESTING.md), [PERFORMANCE.md](../PERFORMANCE.md), [RISKS.md](../RISKS.md)
- `../handoffs/21-week-one-features.md` (F26, F29, F32 as built)

## Steps

- **22.1** F37: reproduced (a UI test or a recording of the menu's frames) with the tab menu and every other menu with a submenu (the project's menu, the group's chip, the editor's); the cause named; the menu's content kept stable while it is open (no rebuild from status or timer updates); a test where possible.
- **22.2** F39: the user's command reproduced in a fixture recording; the cause found (the command not recognised past a soft wrap, its length, a continuation, the way it is typed into the prompt); a long command — several hundred characters, soft-wrapped over several lines, with `\` continuations and `&&` — runs as one line exactly as shown; unit tests on recordings. SECURITY.md's rule for F26 unchanged.
- **22.3** F41: reproduced on a large fixture (100 000+ files) and, if the user agrees, measured on the user's project read-only; the main-thread work found (a scan of the tree, a Git call, a resolution of the reference); Copy Path / Copy Relative Path / Copy Reference answer at once; any slow part off the main thread and cancellable; a test with a time budget.
- **22.4** F42: the group a session was in kept in its history (a migration if needed: say before the user's first launch what to copy, Q38); the history row shows it; resuming the session puts its tab back into that group while the group exists, otherwise beside the other tabs; a test across a restart.
- **22.5** Prototypes (ADR-012), in both themes: F38 (a picture with Fit / 100 % and zoom, its size and dimensions; SVG's Code / Split / Preview), F40 (a new group, renaming, deleting, moving a project into a group by its menu and by dragging, dragging a group), F43 (the "Projects / In Work" tabs with 2–3 ways to add and remove a project and what an empty "In Work" shows), F44 (3–5 variants for many groups and tabs in one project: for example a second row of groups, a group switcher, a vertical tab list, an overview of groups, an overflow menu — with 10+ groups and 40+ tabs). The design-system artifact and the prototype artifact republished; compare with `design/` first, take the user's own edits from the pages in a separate commit, no force. Stop for the user's choice; work that does not depend on it (22.1–22.4, the models) can go on meanwhile.
- **22.6** F38: an image viewer for PNG, JPG, GIF (first frame or animated, as chosen), WebP, HEIC, TIFF, BMP, ICO; SVG drawn without scripts, without remote or external references, its code editable as before; a large or broken image says so instead of hanging; nothing loaded from the network.
- **22.7** F40: groups in the store (a migration: say before the user's first launch what to copy, Q38); made, renamed and deleted in the app (deleting a group keeps its projects, moved to "Projects"); a project moved by its menu and by dragging between groups; groups dragged into any order; Pinned stays first; ADR-009 and the `projects.json` import kept consistent (groups from an import merged, not duplicated).
- **22.8** F43: the "Projects / In Work" tabs as chosen; the In Work list kept across a restart; Attention, Hide Until… and Pinned behave the same in both tabs.
- **22.9** F44: the chosen variant built on top of phase 21's tab groups; keyboard and VoiceOver reach every group and tab.
- **22.10** Version 1.1.1 (`MARKETING_VERSION`, a new build number); tests (unit, snapshots in both themes, UI with the Automation Mode approval), perf-smoke (the tab strip with 10+ groups and 40+ tabs; the image viewer with a large picture), documents (UX, USER-GUIDE, DATA-MODEL, SECURITY, KNOWN-ISSUES), the zip for the user, the report.

## Checks

- Each defect has a test that fails without the fix, or the reason why one is not possible.
- F41: Copy Path on the large fixture under the PERFORMANCE.md budget for a click; the main thread never blocked for more than a frame budget by it.
- Groups of projects, In Work and the session history's groups survive a restart.
- SVG preview runs no script and loads nothing outside the file.
- No regression in perf-smoke against the latest row of phase 21; no new constant CPU while idle.
- The user's data and global CLI configuration untouched (SHA-256 before and after).

## Outputs

- The four fixes with their tests; the four features as chosen
- Prototype boards in `design/`, both artifacts republished
- Version 1.1.1; `validation/22-third-batch.md` and the handoff; the zip for the user

## Completion criteria

- [ ] F37, F39, F41, F42 fixed and looked at by the user in the build.
- [ ] F38, F40, F43, F44 built as the user chose on the prototypes and looked at by the user.
- [ ] The app reports version 1.1.1.
- [ ] No regression in perf-smoke; the user's checks marked done only with the user's confirmation.

## Out of scope

- The Windows version (a later phase of its own).
- Automatic sorting of projects (by name or activity).
- Editing images.
