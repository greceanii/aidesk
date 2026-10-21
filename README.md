# AIDesk — plan and code of a macOS app

Working name: **AIDesk**. The mockups still carry the name Agent Desk. The plan was prepared on 9 October 2026 and restructured after a review on 13 October 2026 (see `git log`).

Goal: replace the many PhpStorm windows, used mostly for Claude CLI / Codex CLI terminals, with one macOS app. Reduce the interface overhead, keep the familiar terminals, see at once which agent is waiting for a reply, and add organization of projects, sessions and task history.

Right now this is **a plan and materials**, not an implemented app. All phases have status TODO. The interactive mockup imitates terminals, processes and files.

## Quick start of a new session

1. `cd /Users/macbook/Sites/aidesk` and start Claude Code (or Codex).
2. Claude Code: `/phase 00`. Codex: the text of [prompts/RUN-PHASE.txt](prompts/RUN-PHASE.txt) with `NN` = `00`.
3. The agent works according to [START-HERE.md](START-HERE.md) and at the end of the phase makes a commit with the code, the report and the status.
4. After the phase, check `STATUS.md`, its report in `handoffs/` and `git log`.
5. Start the next phase in a separate session. An unfinished phase is continued by the same launch, from the step table in the handoff.

Each phase may take several sessions: its context lives in files and Git; the previous conversation is not needed.

## Map of materials

| File / folder | Purpose |
|---|---|
| [START-HERE.md](START-HERE.md) | The single procedure for starting, running, finishing and resuming a phase |
| [STATUS.md](STATUS.md) | Environment, current phase, hard dependencies, results and blockers |
| [AGENTS.md](AGENTS.md), [CLAUDE.md](CLAUDE.md) | General rules for agents in this project |
| [PRODUCT.md](PRODUCT.md) | User requirements, boundaries and priorities |
| [UX.md](UX.md) | Interface behaviour, hotkeys, close policy, notifications |
| [DESIGN-SYSTEM.md](DESIGN-SYSTEM.md) | Visual style: JetBrains Islands look, light and dark themes, tokens, terminal palette; from phase 15 the engineering contract of the own design system in `design/` (ADR-012) |
| [ARCHITECTURE.md](ARCHITECTURE.md) | Modules, processes, data flows, storage |
| [DATA-MODEL.md](DATA-MODEL.md) | Entities, events, states and migrations |
| [CLI-INTEGRATION.md](CLI-INTEGRATION.md) | Real terminals, CLI flags, hooks, terminal signals, time |
| [PERFORMANCE.md](PERFORMANCE.md) | Load, perf-smoke, measurement method, budgets |
| [TESTING.md](TESTING.md) | Automated tests, manual checks, load and recovery |
| [ROADMAP.md](ROADMAP.md) | Phase order, dependency graph, scope and checkpoints |
| [RISKS.md](RISKS.md) | Open decisions and technical risks |
| [ACCEPTANCE.md](ACCEPTANCE.md) | Verifiable acceptance of requirements |
| [SOURCES.md](SOURCES.md) | Official sources and ready-made products for comparison |
| `phases/` | Phase assignments 00–15: goal, steps with IDs, checks, criteria |
| `prompts/`, `.claude/commands/` | The single phase launch assignment |
| `handoffs/` | Template and phase reports with the step table |
| `decisions/` | Register of architecture decisions, ADRs and template |
| `validation/` | Report template, perf-smoke, plan check |
| `prototypes/` | Screenshots, sources of the variants and the openable mockup |
| `references/` | Original screenshot of the PhpStorm workflow |
| `app/` | App code since phase 01; build, test and run — `app/docs/BUILD.md` |
| `experiments/` | Throwaway phase spikes (phase 00) |

## Mockup

Open `prototypes/agent-desk-tabs-standalone.html` in a browser. This is the latest variant: horizontal tabs, a list of all sessions, the file tree on the right, the terminal by default. In a narrow area the mockup shows a hint; increase the preview width.

Screenshots: [main window](prototypes/screenshots/main.png), [session list](prototypes/screenshots/sessions-popup.png), [dark variant](prototypes/screenshots/dark.png).

The preview uses an external CDN for some auxiliary resources. The native app must not depend on the HTML mockup or a CDN. The "Message the agent…" field under the terminal in the mockup is part of the imitation; in the app, input goes straight into the terminal (see `UX.md`).

## Repository

One local Git repository `/Users/macbook/Sites/aidesk` (ADR-007): the plan in the root, code in `app/`, experiments in `experiments/`. The outcome of a phase is a commit that contains the code, report, status and decisions together. There is no remote repository; push only at the user's direct request.

The project is not related to AI Radar / STARS.MD / BRTEAM-COMBINED. Their sources, Git, Docker and production processes are not used.

## Main choice

Swift + SwiftUI/AppKit, a ready-made terminal engine, local SQLite storage, Git through the installed CLI. SwiftTerm is the initial candidate, libghostty an alternative with a working embedding example (cmux). Phase 00 checks the engine with real Claude/Codex and compares ready-made products (cmux, Conductor, Superset) before building our own (ADR-008).

We do not promise a fixed RAM consumption before measurements. The memory of the app, the terminal engines and the child CLIs is measured separately and together.
