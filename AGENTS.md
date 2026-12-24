# AIDesk — development rules

This is the single Git repository of the macOS app AIDesk and of its Windows version (ADR-014): the plan in the root, the Mac app's code in `app/`, the Windows app's code in `windows/` (from its foundation phase on), throwaway experiments in `experiments/`. The project is not part of AI Radar, STARS.MD or BRTEAM-COMBINED.

1. Before starting work, follow the procedure in `START-HERE.md`: it holds the only list of mandatory reading and the steps for starting / finishing a phase.
2. **Language: English only for everything written** (user decision 2026-10-13): documentation, plans, ADRs, handoffs, validation reports, prompts, code, comments, UI strings, script messages and commit messages. The existing Russian text was translated in phase 13 (`phases/13-english-translation.md`); add no new Russian text. Russian stays only in test data that checks Cyrillic / Unicode input (exception list — `validation/13-english-translation.md`). Chat replies to the user follow the user's language.
3. Repository: `/Users/macbook/Sites/aidesk`. Builds and tests of the Mac app run from `app/`, Git from the repository root; the Windows app is built in GitHub Actions, and its portable core is also tested on the Mac (ADR-014). Do not modify neighbouring projects (`~/Sites/*`, BRTEAM-COMBINED and any user repositories) and do not run Git in them.
4. Native desktop apps. macOS: Swift + SwiftUI/AppKit. Windows (the user's decision of 2026-11-28, ADR-014): a separate native app — WinUI 3 + C# with Native AOT, unless phase 23 switches to a fallback of ADR-014; a Windows phase does not change `app/`. Do not introduce Electron, Tauri, a mobile UI, a server, cloud sync or an API replacement for Claude/Codex without a change of requirements. The "own app / fork / ready-made product" decision is ADR-008, phase 00.
5. Use a ready-made terminal engine. Record the engine and version choice after phase 00 (ADR-003). Do not start your own terminal implementation. On Windows the ready-made engine is libghostty-vt on ConPTY; only the renderer and the key input layer are our own, because no supported WinUI 3 terminal control exists, and phase 23 tries the ready-made community controls first (ADR-014).
6. A session, a PTY process and a visual terminal are different entities. A hidden tab does not end the process. Deleting history must not implicitly kill the agent.
7. Do not insert artificial timestamps into the PTY stream. Store them as separate events; details in `CLI-INTEGRATION.md`.
8. Do not guess "waiting for a reply" / "done" from missing output or keywords. Status sources are hooks, terminal signals (OSC / BEL) and runtime events with a reliability label; when data is insufficient, show an unknown state.
9. CLI history, environment and paths may contain secrets. Do not print configs / tokens. Do not upload logs anywhere automatically. Do not store the full environment in SQLite.
10. Do not stop invisible processes for the sake of nice measurements. Any termination of a running session is a separate, clear user action.
11. Deterministic test processes come first. Real agent checks run in isolated fixture projects with a task bounded in advance. Do not run a load of dozens of paid requests without an explicit user assignment.
12. Do not change the global CLI configuration (`~/.claude/settings.json`, `~/.codex/config.toml`, hook trust; the same files under `%USERPROFILE%` on Windows). Attach hooks only to the session being launched (`claude --settings`, `codex -c`) and only after the user enables them.
13. Do not push / publish / notarize / install a helper automatically. Do not delete user worktrees, do not reset / clean / force checkout. Commits are local, `git add` by path, not `-A`. Exception (the user, 2026-11-28): the working branch of a Windows phase may be pushed without asking each time, because its builds run in GitHub Actions; `main` changes only through a PR, and a workflow is started by hand, not on every push.
14. Do not delegate to subagents and do not run parallel repository changes unless the user asked for it.
15. Swift code quality: Swift 6 language mode with strict concurrency checking, `swift format lint` with no findings, no new compiler warnings. The code is read by people who are not Swift specialists: short types with a single responsibility, clear names, comments on non-obvious decisions. The Windows app gets its own rule of this kind (compiler, analyzer and formatter settings) in its foundation phase.
16. Finish every phase with a report, a status update and a commit. If the checks were not run, do not mark the phase DONE.
17. Document the real commands, Xcode, macOS, CPU architecture, library and CLI versions (for the Windows app: the Windows build, the .NET SDK, the Windows App SDK and the runner image). Version numbers from internet sources do not replace verified compatibility.

## Outside contributions

For a pull request from outside (see `CONTRIBUTING.md`), the phase workflow does not apply:

- Skip rules 1 and 16: no `START-HERE.md` procedure, phase report or status update. Do not edit `STATUS.md`, `phases/`, `handoffs/` or `validation/`.
- The path in rule 3 is the maintainer's; use your own clone.
- Rule 13 still holds: push to your fork only when the person you work for asks for it.
- The other rules apply as written.

## Starting work

These instructions are not a request to start development just because the folder was opened. Run the phase that the user explicitly starts (`/phase NN` or `prompts/RUN-PHASE.txt`).
