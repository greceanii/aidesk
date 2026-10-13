# Phase 00 — Environment, terminal, CLI and ready-made products

Effort: 2–3 days. Status — `../STATUS.md`. General workflow — `../START-HERE.md`.

## Goal

Get a proven answer: (1) whether to build our own app or take / fork a ready-made one; (2) whether the familiar Claude/Codex can run on the chosen terminal engine with all their input specifics; (3) which agent state signals are available to the app without reading private formats.

## Dependencies

None hard. The app implementation has not started yet.

## Questions for the user before starting

1. ADR-002: are live agents needed after a full Quit and after a UI crash? Proposed default: no — the app owns the processes, warns on Quit, offers provider resume after a crash. Continue the research regardless of the answer.
2. May cmux / Conductor / Superset be run on a fixture project in 00.2 (installation into `/Applications` or a launch from a downloaded archive)? Without consent — comparison from documentation and code.

## Inputs

- [PRODUCT.md](../PRODUCT.md)
- [ARCHITECTURE.md](../ARCHITECTURE.md)
- [CLI-INTEGRATION.md](../CLI-INTEGRATION.md)
- [PERFORMANCE.md](../PERFORMANCE.md)
- [RISKS.md](../RISKS.md)
- [SOURCES.md](../SOURCES.md)

## Steps

- **00.1** Confirm and complete the environment from `STATUS.md`: Mac, macOS, RAM, Xcode / Swift / SDK, shell, CLI versions and paths. Do not print authorization configs or the whole env.
- **00.2** Compare ready-made products (cmux, Conductor, Superset; `SOURCES.md`) with requirements R01–R12 in a "requirement → yes / no / partly" table. For open source (cmux) assess: the license, the stack, the code quality, the difficulty of adding what is missing (horizontal tabs, tree, diff, history). No more than half a day.
- **00.3** Prepare ADR-008 with a recommendation "own / fork / ready-made product" and put the decision to the user. Steps 00.4–00.12 are needed for any decision except "ready-made product"; in that case stop and agree on the further scope.
- **00.4** Create a spike in `experiments/phase-00/`: a minimal AppKit terminal host with a real PTY and two switchable views. Do not create `app/`.
- **00.5** Add a specific SwiftTerm version (tag / commit, license). Check attach/detach without restarting the process.
- **00.6** Shell fixtures: Unicode, multiline paste, alternate screen, resize, Ctrl-C, copy/selection, an output stream and quiet waiting.
- **00.7** Input matrix for Claude and Codex: line break (Shift+Enter, Option+Enter, `\` + Enter), Option as Meta, image paste from the clipboard, drag-and-drop of a file path, the value of `TERM` / `TERM_PROGRAM` and its effect on CLI behaviour. Record which keyboard protocol (CSI u / kitty) is needed and whether the engine supports it.
- **00.8** Terminal signals: which sequences Claude and Codex emit (OSC 0/2 title, OSC 9 / 99 / 777 notifications, BEL, OSC 7 cwd, OSC 133 shell markup) and whether the app receives them through the engine API. Record examples (without the content of user tasks).
- **00.9** Interactive Claude and Codex in a fixture directory on short tasks. Check the flags of the installed versions: `claude --session-id <uuid>`, `--resume`, `--settings` (hooks only for this session; how they merge with the user's hooks), `-n`; `codex resume <id>`, `codex -c key=value`, the trust model for Codex hooks. Do not change the global configuration.
- **00.10** Binding events to a session: the hook command gets `AIDESK_SESSION_ID` / `AIDESK_RUN_ID` from the PTY environment and passes the event to the spike's local unix socket. Check on two concurrent sessions that events do not get mixed.
- **00.11** Launch from Xcode and from Finder: PATH, cwd, shell init. Confirm that `~/.local/bin/claude` and `/opt/homebrew/bin/codex` are not found without a launch profile, and choose a way to discover them.
- **00.12** Release baseline: an empty window, one visible terminal, 10 hidden fixture PTYs. Separate the app/runtime from the child processes.
- **00.13** On a blocking SwiftTerm defect (including 00.7–00.8) — a minimal comparison with libghostty on the same fixtures; cmux is a working embedding example. Do not create two full terminal backends without need.
- **00.14** Create ADR-002, ADR-003, ADR-008 and preliminary ADR-005, ADR-006; update the minimum OS, the engine version and the decisions in `STATUS.md`. Give GO, conditional GO with limitations, or NO-GO.

## Checks

- The comparison table of ready-made products and ADR-008 with a recommendation.
- The shell / Claude / Codex matrix: input, line break, images, resize, Unicode, exit, OSC / BEL signals, hooks, resume.
- Switch the view 50 times: the same PID / RunID, the output continues, no orphan processes.
- A hidden terminal under burst output: the PTY does not block, the screen is correct after returning.
- Two concurrent sessions: hook events arrive with the right IDs.
- A measurement baseline and every NOT_RUN with a reason.

## Outputs

- `experiments/phase-00/` with a reproducible spike and launch instructions
- `validation/00-feasibility.md`: product comparison, capability matrix, input and signal matrix, baseline
- ADR-002, ADR-003, ADR-008 (decisions), ADR-005, ADR-006 (preliminary)
- `handoffs/00-feasibility.md` with a GO / NO-GO recommendation

## Completion criteria

- [ ] The ADR-008 decision is made by the user, or the phase stays IN_PROGRESS on this criterion.
- [ ] There is a reproducible terminal integration and a check of both CLIs, including line break and image paste, or an explicit external blocker.
- [ ] An engine is chosen with a version and an explanation; access to OSC / BEL signals is confirmed or its absence is accounted for in the phase 04 plan.
- [ ] A way to bind hooks to a session without changing the global CLI configuration is confirmed.
- [ ] The process ownership policy (ADR-002) is decided, or the phase stays IN_PROGRESS on this criterion.
- [ ] The baseline separates the UI from the CLI; risks and limitations are carried over into the plan.

Related criteria: A02, A03 (technical evidence; final acceptance in 02).

## Out of scope

- A full UI shell, an editor, SQLite and Git integration.
- Changing global hooks and the CLI configuration, installing a helper, buying tools.
