# AIDesk app — agent instructions

The rules are the repository's: [`../AGENTS.md`](../AGENTS.md) (single source for Codex and Claude) and the phase workflow [`../START-HERE.md`](../START-HERE.md). This file adds only what is local to `app/`.

## Scope

- Code, tests, fixtures and scripts of the app live here; the plan, ADRs, handoffs and validation reports live in the repository root. A phase commits both together, from the root, with `git add` by path.
- `Packages/AIDeskCore` is the domain and the UI-free runtime parts: Foundation, Darwin and the toolchain's own Dispatch and Synchronization only, no SwiftUI / AppKit / SwiftTerm (`Scripts/lint.sh` fails otherwise). Its `AIDeskStore` target (phase 05) is the only place that imports GRDB; its `AIDeskSyntax` target (phase 06, ADR-011) the only one that imports tree-sitter and its grammars. UI and the terminal engine are in `AIDesk/`.
- Interfaces in `AIDeskCore` (`SessionRuntime`, `TerminalAdapter`, `SessionStore`, `AgentAdapter`, `AttentionCenter`, `FileWorkspace`, `GitService`, `LaunchProfileResolver`, `ProcessTreeController`) are contracts for later phases; the phase that implements one may refine it and records the change in its handoff.
- Colours, sizes and fonts of the UI come only from `AIDesk/Design/DesignTokens.swift`, which mirrors `../design/system/tokens.json` (ADR-012; names and rules in `../DESIGN-SYSTEM.md`): change `tokens.json` first, then the tokens in the same commit (`DesignTokensTests` compares them, the build copies `tokens.json` into the test bundle), and publish the system artifact again (`../design/README.md`). `Scripts/lint.sh` fails on system or raw colours, hex literals, literal radii and system fonts elsewhere. Native controls keep their system styles.
- Do not edit `experiments/`: they are evidence of earlier phases.

## Commands

Run from `app/`; details in [`docs/BUILD.md`](docs/BUILD.md).

```sh
Scripts/check.sh                 # lint, Core + unit tests, Debug and Release builds
Scripts/lint.sh                  # swift format lint --strict, domain layering
Scripts/build.sh Release         # prints the .app path
Scripts/test.sh core unit        # Scripts/test.sh ui needs the user's Automation Mode approval
Scripts/test.sh cli              # real Claude / Codex smoke: opt-in, paid requests, fixture directory only
Scripts/test.sh cli-attention    # real Claude / Codex permission and finish through the app's hooks (phase 04): opt-in, paid
Scripts/test.sh recovery         # second copy, kill -9 and restart of whole app processes on temporary data (phase 10)
Scripts/test.sh cli-resume       # real Claude / Codex saved, restored and resumed (phase 05), timeline and a refused resume (08): opt-in, paid
Scripts/perf-store.sh            # launch with 1000 saved sessions, in a temporary directory (phase 05)
Scripts/perf-files.sh            # tree, Find File, large files with highlighting, a watcher storm (phase 06)
Scripts/perf-git.sh              # a 40 000-file repository's status and diffs, an agent writing, closed projects (phase 07)
Scripts/perf-timeline.sh [n]     # a session of n (5000) events: the Timeline tab, and the task time's cost (phase 08)
Scripts/perf-smoke.sh --phase NN # P-S row for validation/perf-smoke.md (--record appends it)
Scripts/verify-dependencies.sh   # clean resolve against the pins (network)
```

## Logs and data that stay out of Git and out of reports

- `app/build/` — derived data, cloned packages, build and test logs. Summarize results in `validation/NN-name.md`; large raw output goes to `validation/NN-name/raw/` (ignored).
- The app's launch diagnostics are allow-listed, but build and test logs contain local paths: quote only the lines needed.
- Never read, print or commit the user's app data (`~/Library/Application Support/dev.aidesk.AIDesk`: `metadata.sqlite`, the terminal recordings in `transcripts/`, the imported `projects.json`); tests and UI tests use their own data directory (`--data-root`, temporary directories), CLI histories and configs (`~/.claude`, `~/.claude.json`, `~/.codex`) or shell startup files. Terminal recordings can contain secrets a program printed: never attach them to a report.
- Tests create their own temporary directories and processes (`AIDeskTestSupport`) and clean them up; real CLIs run only in fixture directories from a phase assignment. The file tests (phase 06) write their projects into temporary folders (`FileFixtures`, `UITestData.write`); no test opens, lists or saves a folder of the user's. The Git tests (phase 07) make their repositories in temporary folders (`GitFixture`, `GitRepoFixture`, `GitUITests`) with a Git home of their own; no test runs Git in a repository of the user's.
- Git (phase 07): the app only reads, except `git worktree add` when the user creates a worktree and the branch popup's `git switch` / `git switch -c`, never forced (user decision 2026-10-28, `PRODUCT.md`). Run Git only through `GitTool` (absolute path, built environment, `--no-optional-locks`, literal pathspecs); never add another command that stages, commits, pushes, checks out, resets, stashes, fetches, cleans, prunes or removes, or a `--force` (`GitReadOnlyTests` checks the commands).
