# Acceptance of requirements

Mark a row as met only after actual checks, with a link to `validation/` and the commit. So far A01 (phase 01) and A34 (phase 13) are met.

| ID | Verifiable result | Phase | Status / evidence |
|---|---|---|---|
| A01 | A local macOS build launches from Finder and from Xcode | 01, 02 | DONE · phase 01: Release from Finder and Debug from Xcode (⌘R), both confirmed by the user and the app log — `validation/01-foundation.md` T13, T14; phase 02 repeats the Finder launch with real CLIs (A02) |
| A02 | Claude, Codex and shell work through a PTY in the given cwd, including when the .app is launched from Finder | 00, 02 | TODO · technical evidence from 00 (spike): shell, Claude, Codex through a PTY in a fixture cwd with the Finder launch environment — `validation/00-feasibility.md` § 00.4–00.11; acceptance — 02 |
| A03 | Input / paste / Unicode / resize / Ctrl-C / selection are correct; line break in Claude and Codex (Shift+Enter / Option+Enter), Option as Meta, image paste and drag-and-drop of a path work | 00, 02 | TODO · technical evidence from 00 (spike): input matrix of both CLIs, Unicode, resize, Ctrl-C, paste, image, path drop — § 00.6–00.7; open: drag gesture from Finder, mouse selection, Codex Cmd+V; acceptance — 02 |
| A04 | Switching the view does not restart or block the CLI | 02, 03 | TODO |
| A05 | 24+ sessions are presented in one row of tabs without losing access | 03 | TODO |
| A06 | The popup contains all sessions; search / filters / Escape / outside click work | 03 | TODO |
| A07 | Selecting a distant session makes its tab visible | 03 | TODO |
| A08 | The last session of each project is restored | 03, 05 | TODO |
| A09 | Split keeps independent input / focus / cwd | 03 | TODO |
| A10 | An app restart restores metadata and history | 05, 10 | TODO |
| A11 | Viewing history is not presented as a live process or AI context | 05, 08, 10 | TODO |
| A12 | The tree matches the active shared folder / worktree | 06, 07 | TODO |
| A13 | A file opens readonly; edit / save / conflict do not lose data | 06, 10 | TODO |
| A14 | File search does not index the contents of all projects in the background | 06, 09 | TODO |
| A15 | The diff reflects staged / unstaged / untracked and the selected worktree | 07 | TODO |
| A16 | Worktree create / attach are safe, without force-cleanup | 07 | TODO |
| A17 | The full date / time / timezone are available in the session history | 08 | TODO |
| A18 | The agent status (04) and the task duration (08) have a confirmed source or are explicitly unknown | 04, 08 | TODO |
| A19 | An event of one provider run does not change another session | 04 | TODO |
| A20 | App timestamps and statuses do not corrupt ANSI / alternate screen | 04, 08 | TODO |
| A21 | 50 projects / 1000 saved / 30 fixture PTYs work per P-A…P-C | 09 | TODO |
| A22 | No steady growth of retained state / descriptors over 100 cycles | 09 | TODO |
| A23 | Over 4–8 hours RAM / disk stay within the accepted bounded policy | 09, 11 | TODO |
| A24 | Closing the window / Quit / crash / sleep have a verified policy | 10 | TODO |
| A25 | Disk full / denied / missing archive give a visible correct error | 10 | TODO |
| A26 | The user spent a working day on several projects | 11 | TODO |
| A27 | The resource report separates the app costs from the CLI descendants | 09, 11 | TODO |
| A28 | The list of known limitations is accepted and there are no blocking bugs | 11 | TODO |
| A29 | Install / update / rollback keep the local data | 12 | TODO · optional |
| A30 | Operation after Quit / UI crash is verified, if that mode is chosen | 10 | TODO · depends on ADR-002 |
| A31 | An agent waiting for input / permission or one that finished its task is visible in any project: tab and project badge, macOS notification, Dock counter, jump to the next waiting one from the keyboard; the event source is confirmed | 04 | TODO |
| A32 | The session title is suggested from the terminal title (OSC 0/2) without reading a private transcript; a manual name takes priority and is not overwritten | 04 | TODO |
| A33 | perf-smoke was run at the end of every phase starting from 02; regressions of more than 20% were analysed | 02–11 | TODO |
| A34 | All project materials are in English; Cyrillic remains only in the agreed Unicode test data; agent instructions require English-only writing | 13 | DONE · `validation/13-english-translation.md` (T01–T05), phase 13 commit |

Screenshots of the HTML mockup do not close any implementation row. An unknown status is acceptable with a documented provider limitation; invented precision is a defect.
