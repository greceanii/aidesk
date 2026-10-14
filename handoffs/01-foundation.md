# Phase 01 handoff — app structure, build and code quality

Updated: 2026-10-14 (PR #3 review fixes)
Status: DONE
Phase file: [phases/01-foundation.md](../phases/01-foundation.md)
Phase start commit: 0dbcc36 (branch `phase-01`, created from `main` = `origin/main`)
Last commit: the final "Phase 01: …" commit (see `git log`); intermediate cc38d9b
Actual effort: sessions — 1, days — 1

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 01.1 | DONE | validation T01 | Conditional GO of 00, ADR-008 own app — no fork adaptation; SDK 26.2; SwiftTerm needs tools 6.2 and runs a build-tool plugin |
| 01.2 | DONE | cc38d9b | `app/` inside the repository, no `.git`; carried over from the spike only verified patterns (a session-level owner of the view, pane attach / detach, the drop target on the container), no global state; the spike's delegate proxy (BEL, OSC 52 denial) belongs to the runtime of 02 |
| 01.3 | DONE | cc38d9b; T03–T05, T09, T10 | `app/AIDesk.xcodeproj` (objectVersion 77, synchronized folders), shared scheme `AIDesk`, bundle id `dev.aidesk.AIDesk`, macOS 15.0, arm64, no sandbox; SwiftTerm exact 1.99.0 at 2dad6a1; local package `Packages/AIDeskCore` |
| 01.4 | DONE | cc38d9b; T02, T06 | Swift 6 mode, strict concurrency complete, warnings as errors; `app/.swift-format`, `Scripts/lint.sh` |
| 01.5 | DONE | cc38d9b; T06 | Typed IDs, entities, the three states, events; interfaces SessionRuntime, LaunchProfileResolver, ProcessTreeController, TerminalAdapter, SessionStore, AgentAdapter, AttentionCenter, FileWorkspace, GitService — no empty implementations |
| 01.6 | DONE | cc38d9b; T07, T08 | SwiftUI `Window`, `AppModel` owned by the app delegate; `TerminalSurface` owns the SwiftTerm view, `TerminalContainerView` / `TerminalHostView` only attach / detach |
| 01.7 | DONE | cc38d9b; T06–T08 | `AIDeskCoreTests`, `AIDeskTestSupportTests`, `AIDeskTests`, `AIDeskUITests`; `FixtureProcessRunner`; injected `TimeSource`, `IDSource`, `AppPaths` |
| 01.8 | DONE | ADR-004; T11 | GRDB.swift 7.11.1 exact, verified in `experiments/phase-01-sqlite`; dependency and migrations — phase 05 |
| 01.9 | DONE | T03, T04, T08, T12–T14; `app/docs/BUILD.md` | Debug / Release builds; launches from Finder and from Xcode confirmed by the user and the app log |
| 01.10 | DONE | `app/AGENTS.md`, `app/CLAUDE.md` | |
| 01.11 | DONE | `.gitignore`; T15 | `app/build/`, `.swiftpm/`, SQLite files, keys / provisioning profiles, `.env` |

## Environment

- Dirty files / changes by other authors: none (clean working tree at 0dbcc36).
- macOS / CPU / RAM: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB.
- Xcode / Swift / SDK / scheme: Xcode 26.3 (17C529), Swift 6.2.4, SDK 26.2, swift-format 6.2.3; project `app/AIDesk.xcodeproj`, scheme `AIDesk`, destination `platform=macOS,arch=arm64`.
- Engine / CLI versions: SwiftTerm 1.99.0 (2dad6a1); GRDB 7.11.1 (b83108d) in the experiment only; the CLIs were not run.

## Implemented

- `app/` per `ARCHITECTURE.md` ("Structure of `app/`"): the Xcode project with three targets (app, unit tests, UI tests) and the local package `AIDeskCore` (domain, Foundation only) + `AIDeskTestSupport`.
- Domain (`app/Packages/AIDeskCore/Sources/AIDeskCore`): `EntityID<Entity>` (ProjectID, WorkspaceID, SessionID, RunID, SessionEventID; encoded as a UUID string), `RunIdentity`, `ProviderSessionRef`; Project, Workspace, Session (user title wins over the terminal title), Run, SessionEvent with EventSource / Confidence; `RunLifecycle` state machine (rejects impossible transitions); `AgentStatus` (a known state needs evidence, a heuristic is never confirmed); `SessionPresentation`; `QuitPolicy` (ADR-002); `LaunchDiagnostics` (allow-listed variables only); `TimeSource` (wall + monotonic, CLOCK_MONOTONIC counts sleep), `IDSource`, `AppPaths`.
- Interfaces ready for phase 02 (not implemented, per the assignment): 02.3 — `LaunchProfileResolver`, `LaunchRequest`, `ResolvedLaunch`, `LaunchProblem`; 02.6 — `TerminalKeyInterceptor` (run by `TerminalKeyRouting` from the app's local key monitor, because SwiftTerm's `keyDown` is not overridable), `TerminalFileDropHandler` (the drop target is `TerminalContainerView`, drops are refused without a handler), `TerminalSurface.paste` (bracketed paste); 02.9 — `ProcessTreeController`, `ProcessTreeSnapshot`, `EscalationPolicy`, `ProcessIdentity` (PID + start time), `StopMode`, `StopOutcome`, the `FD_CLOEXEC` contract in `SessionRuntime`.
- App (`app/AIDesk`): SwiftUI `Window` with the terminal host and the launch diagnostics; `AppDelegate` owns `AppModel` for the whole launch; closing the window does not quit; Quit consults `QuitPolicy` (no live runs yet). The diagnostics are written to the unified log (subsystem `dev.aidesk.AIDesk`). The terminal container is an accessibility group (SwiftTerm has none on macOS).
- Tests: 44 Core / test-support tests (incl. fixture runner: exit code, exact env and cwd with a space and Cyrillic, shell startup files ignored, an unusable cwd fails, killing leftover children, timeout; decoding checks of `RunLifecycle` / `AgentStatus`), 12 app unit tests (attach / detach keeps the same view and the terminal size, a released surface leaves no view, a SwiftUI update does not take a shared view back, input hook plumbing), 2 UI smoke tests (window, terminal attached, diagnostics with the pinned engine; closing the window keeps the app running).
- Scripts (`app/Scripts`): `check.sh`, `lint.sh` (+ layering check), `build.sh`, `test.sh`, `verify-dependencies.sh`; all output in `app/build/`.
- Docs: `app/docs/BUILD.md`, `app/AGENTS.md`, `app/CLAUDE.md`; ADR-004 (new), ADR-006 → accepted, ADR-003 evidence; `ARCHITECTURE.md`, `RISKS.md` (Q23, new Q25), `README.md`, `phases/02-terminal-runtime.md` (links to the interfaces), `STATUS.md`, `ACCEPTANCE.md` (A01).

## Not implemented

- By the assignment, interfaces only for 02.3 / 02.6 / 02.9: no launch profile, no Ctrl+letter normalizer, no shell-escaping drop handler, no process tree stop.
- No runtime, so the Quit confirmation dialog does not exist yet: with live runs Quit is refused, logged and explained in an alert (the refusal also cancels a logout / restart, which macOS reports only by the app name), never silent; phase 02 / 10 add the dialog.
- No hook command target (`AIDeskHook`) — phase 04, with the agent adapters.
- No SQLite in the app — phase 05 (ADR-004).

## Decisions

- ADR-004 accepted: GRDB.swift 7.11.1 exact; added with the first migration in phase 05; archive format / retention — phase 05.
- ADR-006 accepted for the platform (macOS 15.0, arm64, no App Sandbox, ad-hoc local build); the build gave no reason to change it; distribution — phase 12. Both configurations keep `get-task-allow` (Instruments on Release).
- ADR-003 unchanged; the app pins the same SwiftTerm and the clean resolve check is a script.
- Routine decisions (reversible, recorded here): bundle id `dev.aidesk.AIDesk` (consistent with the spike's `dev.aidesk.spike00`; no user data exists yet, phase 12 may revisit); one local package instead of several (no empty layers); Swift Testing for unit tests, XCTest for UI tests; the Xcode project written by hand with synchronized folders (no XcodeGen / Tuist dependency); `AIDeskCore` tests run under SwiftPM because Xcode does not expose a local package's tests to a project scheme; the SwiftTerm plugin is approved per build with `-skipPackagePluginValidation`, not through global Xcode defaults.

User assignment for this phase (2026-10-14): work in the local branch `phase-01` from the current `main`, no push (the user pushes and opens the PR); carry over the conditional-GO conditions of phase 00 — SwiftTerm 1.99.0 exact (2dad6a1) — done; confirm ADR-006 and move it to accepted — done; make the runtime interfaces ready for 02.3, 02.6, 02.9 without implementing them — done. User answers during the phase: run the UI tests now with their Automation Mode approval; they launched the app from Finder and from Xcode themselves.

## Checks

Report: [validation/01-foundation.md](../validation/01-foundation.md), T01–T17 — all PASS; PR #3 review fixes — T18–T20, all PASS.

```sh
cd /Users/macbook/Sites/aidesk/app
Scripts/check.sh                 # T02–T07, T18: lint, 44 core + 12 unit tests, Debug + Release builds
Scripts/test.sh ui               # T08: 2 UI tests; approve the Automation Mode prompt
Scripts/verify-dependencies.sh   # T09: clean resolve, SwiftTerm 1.99.0 at 2dad6a1
(cd ../experiments/phase-01-sqlite && swift test)   # T11: GRDB probe, 7 tests
```

perf-smoke: not required before phase 02.

## Running and manual checks

- Build and open in Finder: `Scripts/build.sh Release`, `open -R build/DerivedData/Build/Products/Release/AIDesk.app`, double-click. Xcode: open `app/AIDesk.xcodeproj`, "Trust & Enable" for `SwiftTermBuildInfoPlugin`, ⌘R.
- Launch diagnostics: `/usr/bin/log show --last 10m --info --predicate 'subsystem == "dev.aidesk.AIDesk"'` (in zsh, plain `log` is a shell builtin).
- No fixture project directories were needed; tests use their own temporary directories.

Known issues: SwiftTerm has no macOS accessibility (RISKS Q25); the build log line from `appintentsmetadataprocessor` is a tool message, not a warning; the app shows a terminal with no program until phase 02.

## Next actions

Phase 01 is DONE. The next ready phase is **02 terminal-runtime** (hard dependency 01 met): implement `SessionRuntime` / `TerminalAdapter` over SwiftTerm's `LocalProcessTerminalView`, `LaunchProfileResolver` (02.3), the Ctrl+letter interceptor and the drop handler (02.6), `ProcessTreeController` and `FD_CLOEXEC` (02.9), the Quit dialog with live runs, `app/Scripts/perf-smoke.sh` and the first `validation/perf-smoke.md` row. The branch `phase-01` is not pushed: the user pushes it and opens the PR.

## Completion criteria

- [x] A new session can build, lint and test the app from the saved instructions — `app/docs/BUILD.md`, `app/AGENTS.md`, `app/Scripts/*.sh`; every command was run from them (T02–T09).
- [x] Tests run and have an actual result — 33 + 9 + 2 tests PASS at the phase commit, GRDB probe 7 PASS (T06–T08, T11); after the PR #3 fixes 44 + 12 + 2 PASS (T18, T20).
- [x] The domain does not depend on the UI; runtime ownership is compatible with ADR-002 — `AIDeskCore` is Foundation only, enforced by `Scripts/lint.sh` (T02); the runtime is owned by `AppModel` / the app delegate, views only attach terminal views, closing the window does not quit (T07, T08), Quit never stops live runs silently (`QuitPolicy`).
- [x] No real user data / tokens in the repository; `git status` is clean after the build — T15; diagnostics are allow-listed (T06, T12–T14).
