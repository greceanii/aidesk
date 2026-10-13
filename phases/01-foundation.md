# Phase 01 — App structure, build and code quality

Effort: 1–2 days. Status — `../STATUS.md`. General workflow — `../START-HERE.md`.

## Goal

Create a native project in `app/` that builds reproducibly and is checked by the linter and the tests in new sessions.

## Dependencies

Hard: 00 (GO or conditional GO; ADR-008 — "own app" or "fork").

## Inputs

- [ARCHITECTURE.md](../ARCHITECTURE.md)
- [DATA-MODEL.md](../DATA-MODEL.md)
- [TESTING.md](../TESTING.md)
- [decisions/INDEX.md](../decisions/INDEX.md)

## Steps

- **01.1** Check the GO of phase 00, read the ADRs and the real SDK requirements. Do not start on a NO-GO. With ADR-008 "fork" — adapt the steps to the structure of the fork and record the differences in the handoff.
- **01.2** Create `app/` inside the repository (ADR-007; no separate `git init`). Carry over from `experiments/phase-00/` only the verified solutions, without experimental global state.
- **01.3** Create the Xcode project / scheme and a small Core split according to `ARCHITECTURE.md`. Set up the bundle identifier, the deployment target (ADR-006) and pinned dependencies.
- **01.4** Enable the Swift 6 language mode with strict concurrency checking; set up `swift format` (configuration in `app/.swift-format`) and the `swift format lint` command.
- **01.5** Define domain IDs and independent interfaces SessionRuntime, TerminalAdapter, SessionStore, AgentAdapter, AttentionCenter, FileWorkspace, GitService; do not implement empty layers for the sake of the number of packages.
- **01.6** Create the base SwiftUI window and an AppKit bridge with stable ownership for the terminal host.
- **01.7** Add test targets for the domain and the UI, a fixture process runner, dependency injection for clocks / paths / data.
- **01.8** Choose a SQLite wrapper by migration / compatibility needs; write ADR-004. Do not write all migrations before phase 05.
- **01.9** Make Debug / Release builds and a minimal launch of the .app. Record the actual build / test / lint / run commands, the scheme and the destination in `app/docs/BUILD.md` and `STATUS.md`.
- **01.10** Add `app/AGENTS.md` and `app/CLAUDE.md`: a link to the root rules, local commands, the directory scope, log exclusions.
- **01.11** Extend the root `.gitignore` for build artifacts, user data and secrets; check `git status` after the build.

## Checks

- Debug and Release builds of the actual scheme; `swift format lint` with no findings; no compiler warnings.
- Unit tests of the core identifiers / state and a UI smoke test of the window launch.
- A clean check of dependency resolution against the pinned versions.
- Launching the app from Finder without an IDE; initial shell diagnostics without secrets.

## Outputs

- `app/` with a reproducible Xcode project, a dependency lock, test targets and the formatter configuration
- `app/docs/BUILD.md` and agent instructions in `app/`
- ADR-004 and updated `STATUS.md` / `ARCHITECTURE.md`
- `validation/01-foundation.md` and the handoff

## Completion criteria

- [ ] A new session can build, lint and test the app from the saved instructions.
- [ ] Tests run and have an actual result.
- [ ] The domain does not depend on the UI; runtime ownership is compatible with ADR-002.
- [ ] No real user data / tokens in the repository; `git status` is clean after the build.

Related criteria: A01 (initial build).

## Out of scope

- The functional terminal runtime implementation of the next phase.
- Signing for distribution, an updater, a server or a mobile target.
