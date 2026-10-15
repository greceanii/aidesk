# Phase 04 handoff — attention: agent statuses, notifications and auto-title

Updated: 2026-10-15
Status: IN_PROGRESS
Phase file: [phases/04-attention.md](../phases/04-attention.md)
Phase start commit: 60ec045 (branch `phase-04`, created from `main` fast-forwarded to `origin/main` = 60ec045, the merge of PR #5 with phases 03 and 14)
Last commit: see `git log`
Actual effort: sessions — 1, days — 1

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 04.1 | IN_PROGRESS | `validation/04-attention/raw/` (help texts, hook names) | Claude Code 2.1.300, Codex 0.162.1 |
| 04.2 | TODO | | ADR-005 accepted |
| 04.3 | TODO | | Unix socket transport, hook command |
| 04.4 | TODO | | Claude adapter |
| 04.5 | TODO | | Codex adapter, trust from `hooks/list` |
| 04.6 | TODO | | Terminal signals |
| 04.7 | TODO | | Agent states |
| 04.8 | TODO | | AttentionCenter, badges, banner, status tokens |
| 04.9 | TODO | | Notifications, Dock, Cmd+Shift+U |
| 04.10 | TODO | | Auto-title |
| 04.11 | TODO | | Fixtures |
| 04.12 | TODO | | Checks: lint, tests, UI tests, real CLI smoke, config checksums, perf-smoke, manual checks |
| 04.13 | TODO | | Documents, report, STATUS, ACCEPTANCE |

## Environment

- Dirty files / changes by other authors: none (clean working tree at 60ec045).
- macOS / CPU / RAM: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB.
- Xcode / Swift / SDK / scheme: Xcode 26.3 (17C529), Swift 6.2.4, SDK 26.2, swift-format 6.2.3; project `app/AIDesk.xcodeproj`, scheme `AIDesk`.
- Engine / CLI versions: SwiftTerm 1.99.0 (2dad6a1); Claude Code 2.1.300 (`~/.local/bin/claude`), Codex CLI 0.162.1 (`/opt/homebrew/bin/codex`).

## Decisions

The user's answers to the phase questions (2026-10-15, given with the phase assignment):

1. Hooks for Claude and Codex sessions are on — only through launch parameters (`claude --settings`, `codex -c` with trust from `hooks/list`, as in phase 00 and ADR-005), without `--dangerously-bypass-hook-trust` and without writing global configs. The app settings have a switch; when it is off, statuses come only from terminal signals, with an honest unknown.
2. macOS notifications and the Dock counter are on by default, except for a session that is visible and in focus; a click on a notification opens the right project and session.
3. The user's global Claude hooks (Q21: `afplay`, `~/.agentdesk/hooks/send.sh`, iTerm `cc-status`) are not touched. The phase checks which of them fire in AIDesk sessions and gives the user a ready filter line (for example by `AIDESK_SESSION_ID`) and the scripts to add it to; the user edits them.

## Next actions

Continue with 04.1.
