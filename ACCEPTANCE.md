# Acceptance of requirements

Mark a row as met only after actual checks, with a link to `validation/` and the commit. So far A01 (phases 01, 02), A02, A03, A04 (phases 02, 03), A05, A06, A07, A09 (phase 03) and A34 (phase 13) are met; A08 is met within a launch (03), across restarts in 05; A33 is ongoing; A35 is met (phase 14). A01 and A04–A07, A09 were re-checked in phase 14: the Finder launch, and the UI tests of phases 02–03 in the light and the dark theme.

| ID | Verifiable result | Phase | Status / evidence |
|---|---|---|---|
| A01 | A local macOS build launches from Finder and from Xcode | 01, 02 | DONE · phase 01: Release from Finder and Debug from Xcode (⌘R), both confirmed by the user and the app log — `validation/01-foundation.md` T13, T14; phase 02: the Release build launched from Finder ran Shell, Claude and Codex — `validation/02-terminal-runtime.md` T10; phase 03: the Release build from Finder with projects, tabs and Quit — `validation/03-projects-tabs.md` T10; phase 14: the Release build from Finder with the Islands window, both themes and a relaunch — `validation/14-design-system.md` T12 |
| A02 | Claude, Codex and shell work through a PTY in the given cwd, including when the .app is launched from Finder | 00, 02 | DONE · phase 02: the app's launch profile with the Finder environment, both CLIs and the shell interactive in the fixture cwd (`RealCLISmokeTests`, T06) and in the Release app double-clicked in Finder, confirmed by the user and the app log (T10) — `validation/02-terminal-runtime.md` |
| A03 | Input / paste / Unicode / resize / Ctrl-C / selection are correct; line break in Claude and Codex (Shift+Enter / Option+Enter), Option as Meta, image paste and drag-and-drop of a path work | 00, 02 | DONE · phase 02: PTY fixtures (input, Unicode, resize, Ctrl-C as input, bracketed paste, escaped drop, selection / copy, key bytes — T03), both CLIs (line breaks, Option as Meta, normalized Ctrl+C of the Russian layout, Ctrl+V image, dropped path — T06), the real drag from Finder and the mouse selection by the user (T11, T12) — `validation/02-terminal-runtime.md`. Known: Codex does not paste an image on Cmd+V (use Ctrl+V, phase 00) |
| A04 | Switching the view does not restart or block the CLI | 02, 03 | DONE · 02: a never-shown terminal parsed a 16 MB burst without blocking; 50 attach / detach cycles kept the run, PID, output and an unfinished input line; 20 switches among 30 live PTYs in perf-smoke — `validation/02-terminal-runtime.md` T03, T08. 03 with tabs: project A → B → A ten times keeps the same terminal, leader and unfinished input and starts no run (`NavigationWithRunsTests`), 100 random tab / split switches (`WindowLayoutTests`), "runs started" unchanged through project switches and Cmd+W in the real app (`TabsUITests`) — `validation/03-projects-tabs.md` T03, T06 |
| A05 | 24+ sessions are presented in one row of tabs without losing access | 03 | DONE · 24 tabs in one row (same vertical position), arrows / scroll, "All 1024" — `TabsUITests.testTwentyFourTabsPopupSearchAndDistantChoice`, `NavigationTests`; `validation/03-projects-tabs.md` T03, T06 |
| A06 | The popup contains all sessions; search / filters / Escape / outside click work | 03 | DONE · "1024 of 1024", All / Open / History counts without closing, metadata search, Return, Escape, a click outside, Cmd+K with projects — `TabsUITests` (two tests), `SessionSearchTests`; `validation/03-projects-tabs.md` T02, T06 |
| A07 | Selecting a distant session makes its tab visible | 03 | DONE · session 20 chosen in the popup becomes the selected tab inside the strip and its terminal is shown; a closed or archived session gets its tab back — `TabsUITests`, `NavigationTests`; `validation/03-projects-tabs.md` T03, T06 |
| A08 | The last session of each project is restored | 03, 05 | PARTIAL · within a launch (03): each project keeps its active session and split — `NavigationTests`, `TabsUITests`; across restarts — phase 05 (only the project list is saved, ADR-009) |
| A09 | Split keeps independent input / focus / cwd | 03 | DONE · two panes with their own terminal, grid, input, selection, header, cwd and focus mark; never one session in both; closing the split stops nothing — `SplitPaneIndependenceTests`, `WindowLayoutTests`, `TabsUITests.testSplitShowsTwoSessionsAndClosingItStopsNothing`; `validation/03-projects-tabs.md` T03, T06 |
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
| A33 | perf-smoke was run at the end of every phase starting from 02; regressions of more than 20% were analysed | 02–11 | ONGOING · 02: baseline row (70859b4) in `validation/perf-smoke.md`, setup analysis in `validation/02-terminal-runtime.md`; 03: row 6333859, switch time analysed against the phase 02 code on the same day and accepted (RISKS Q28) — `validation/03-projects-tabs.md`; 14: row e76511e, RSS +1%, CPU −5%, switch p95 −28% (analysed: a lighter layout), 10 theme switches leave no load — `validation/14-design-system.md` |
| A34 | All project materials are in English; Cyrillic remains only in the agreed Unicode test data; agent instructions require English-only writing | 13 | DONE · `validation/13-english-translation.md` (T01–T05), phase 13 commit |
| A35 | The light and the dark theme follow `DESIGN-SYSTEM.md` (JetBrains Islands): the code values match the document, contrast checks pass, System / Light / Dark switches at once without restarting sessions, the terminal palette follows the theme; the user confirmed the comparison with PhpStorm in both themes | 14 | DONE · `DesignTokensTests` (every table of the document, both appearances, contrast), `TerminalThemeTests` (10 switches keep the run, grid and input; `CSI ? 997`; OSC 10/11/4), `AppearanceSettingTests`, `IslandsUITests` (View → Appearance and a relaunch), the phase 02–03 UI tests in both themes, the user's comparison with PhpStorm Islands Light / Dark (2026-10-15) — `validation/14-design-system.md` T04, T07, T11 |

Screenshots of the HTML mockup do not close any implementation row. An unknown status is acceptable with a documented provider limitation; invented precision is a defect.
