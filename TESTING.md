# Testing strategy

## Levels

| Level | Tool / approach | Examples |
|---|---|---|
| Domain | Swift Testing or XCTest | State machine, sorting, dates, unknown, filters |
| Storage | Temporary SQLite and real migrations | Upgrade, crash tail, search, indexes |
| Runtime | Deterministic child fixture processes in a PTY | Input, resize, exit, descendants, output flood |
| UI | XCTest / XCUIAutomation | Project → popup → distant tab, focus, file save |
| Terminal | Engine tests + our integration replay / fixtures | ANSI, alternate screen, Unicode, selection |
| Git / files | Temporary repositories and directories | Worktree, diff, external changes, atomic write |
| Performance | Release + Instruments / signposts | perf-smoke P-S in every phase from 02; P-A…P-G from PERFORMANCE.md |
| Agent events | Emulator of hooks and terminal signals, two concurrent Runs | Binding to the session, duplicate / stale / out-of-order, transport failure |
| Code quality | `swift format lint`, Swift 6 strict concurrency, build without new warnings | Every phase from 01; self-review of the phase diff |
| Real workflow | Limited manual smoke / a beta day | Claude / Codex on the target Mac |

Swift Testing — for regular logic; UI automation stays on XCTest / XCUIAutomation. The commands of the actual scheme are recorded by phase 01. Source: https://developer.apple.com/documentation/xcode/testing .

## Mandatory fixtures

- Echo / interactive input, multiline paste, Unicode / emoji, resize reporting.
- ANSI cursor movement, alternate-screen TUI, large output, a long line.
- Silent process, process waiting for input, process spawning a child / grandchild, exit with different codes.
- Controlled start / stop / input-required events for adapter tests; an emulator of the hook command with given `AIDESK_SESSION_ID` / `AIDESK_RUN_ID`.
- A process that outputs OSC 0/2 (title), OSC 9 / 99 / 777 (notification), BEL, OSC 7 and OSC 133; the same escape code inside the regular text of a file.
- Shift+Enter / Option+Enter / Option as Meta input: a fixture that prints the received bytes, to check the keyboard protocol.
- A path with spaces / Cyrillic, a missing cwd, CLI not found.
- A Git repo with staged / unstaged / untracked / rename / deletion / binary / nested worktree.
- Files in UTF-8 / CRLF / unknown encoding, a large file, a symlink, an external edit / deletion.

Fixtures do not need a real model, API keys, network or access to user sources. Tests have a timeout and are guaranteed to clean up only their own processes / directories.

## UI regressions

1. 24 sessions → one row of tabs → the popup shows all → search → select #20 → the tab is visible and the terminal is the right one.
2. Popup filters do not close the window; Escape / outside click close it; the focus returns.
3. Project A / session X → project B → A → X is restored, the process was not restarted.
4. Split of two sessions → input into the second → output only in the second → close the split without stopping the processes.
5. Open a file → edit → saved as you type → external edit → conflict flow without losing the source → Quit asks nothing once all is written; a conflict left at a crash comes back as a draft (phase 10, ADR-013; before it: readonly → edit → save).
6. Shared folder / worktree → the tree, the editor, the diff and the header agree.
7. Full dates are available; a timezone change / DST do not corrupt saved timestamps.
8. A hidden session of another project requests input → tab and project badge, a macOS notification, Cmd+Shift+U opens exactly that session; after being shown it is "read".
9. Cmd+W on a tab with a live process → the tab is hidden, the process runs, the session is available in "All N".

## Lifecycle and failures

- Closing the window, explicit Quit, cancelling Quit, killing the UI, sleep/wake, a system restart are separate scenarios.
- Distinguish expectations for history recovery, provider resume and live runtime reattach.
- Disk full / write denied, missing transcript segment, interrupted migration, runtime timeout. Phase 10: disk full only on a small disk image of the test (`hdiutil`, `SmallVolume` / `TestVolume`), never the real disk; kill UI only of copies started by the test on their own data directory (`Scripts/test.sh recovery`).
- Deleting a worktree externally while its session is open; no automatic recreate / destructive repair.
- A damaged checkpoint → a clear fallback, not a crash loop.
- Failure / absence of an event adapter → unknown and a working terminal.

## Required checks per phase

Each phase contains a concrete set. From phase 02 on, every phase runs perf-smoke at the end (`PERFORMANCE.md`, P-S). A full 4–8-hour soak is needed in phases 09 / 11, not after every cosmetic edit. Repeat real provider smoke tests on changes to the runtime / engine / adapter or on a CLI update.

## Evidence

Every check has an ID, a command / manual steps, the expected and actual result, the environment, the date and PASS / FAIL / NOT_RUN. Logs without secrets. Do not replace a failed test with a screenshot. A build cannot be considered evidence of a correct terminal lifecycle.

Test code is in `app/` (a subdirectory of this repository). Results and reports are in `validation/`. The minimal real build/test commands and the scheme are in `app/docs/BUILD.md` and STATUS.md after phase 01.
