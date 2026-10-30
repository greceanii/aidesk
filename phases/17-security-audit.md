# Phase 17 — Security audit

Effort: 3–5 days. Status — `../STATUS.md`. General workflow — `../START-HERE.md`.

## Goal

A full security audit of AIDesk before scenarios (phase 18) send text into agent sessions and before any distribution (phase 12): the user's request of the second beta day (2026-10-30, `../handoffs/11-beta-acceptance.md`, "11.7 — the second beta day", F19). The result is a written threat model, every finding with its severity and evidence, the fixes of the findings the user decides to fix, and tests that keep them fixed.

## Dependencies

Hard: 11 (the beta accepted). Recommended after 16 (the user's order 16 → 17 → 18 → 12).

## Questions for the user before starting

1. The bar: which severities are fixed in this phase and which may go to the backlog (proposed: critical and high fixed, medium decided one by one, low to the backlog)?
2. External help: the audit is done by the session in this repository only, or a second, independent review is wanted as well (for example the user's own `/code-review ultra` or a person)?
3. Signing: stay ad hoc for the personal beta (ADR-006) and only record what notarization and the hardened runtime would change, or move that into this phase?

## Inputs

- [ARCHITECTURE.md](../ARCHITECTURE.md), [DATA-MODEL.md](../DATA-MODEL.md), [CLI-INTEGRATION.md](../CLI-INTEGRATION.md), [RISKS.md](../RISKS.md)
- [ADR-002](../decisions/ADR-002-process-ownership.md), [ADR-005](../decisions/ADR-005-agent-events.md), [ADR-006](../decisions/ADR-006-platform-distribution.md), [ADR-013](../decisions/ADR-013-editor-autosave-drafts.md)
- `app/AGENTS.md` (the hard rules on the user's data, CLI configuration and Git)

## Steps

- **17.1** Threat model (`SECURITY.md`): assets (the user's code, recordings that may hold secrets, the store, notes and drafts, the CLIs' credentials and configuration), actors (a local process of the same user, another user on the Mac, a malicious repository or file the user opens, text an agent or a remote server prints into a terminal, a malicious dependency), trust boundaries (the terminal, the hook socket, the file tree and editor, Git, links, notifications, the activity log and diagnostics).
- **17.2** Review by area, each with a written verdict and evidence:
  - the hook path: `aidesk-hook`, the unix socket (permissions, the per-launch path, message validation, a forged or replayed event, flooding), what the CLIs receive through `--settings` / `-c`;
  - process launch: arguments and the environment passed to the CLIs and shells, `PATH` lookup, the login shell, quoting;
  - terminal input from programs: escape sequences (OSC 8 links and their schemes, OSC 7, OSC 52 clipboard, title and notification sequences), what a printed sequence can make AIDesk do;
  - links and paths opened from the terminal (F1, F15): schemes allowed, files and folders, the project boundary;
  - files: the tree's New / Rename / Delete, the editor's atomic save, drafts, symbolic links and paths outside the project;
  - Git: the command line, `GIT_*` environment, pathspecs, hooks and configuration of an untrusted repository, worktree removal;
  - data at rest: file permissions of the store, recordings, notes, drafts, logs and diagnostics; what they hold; Time Machine; what leaves the Mac (nothing expected);
  - privacy of the activity log and Export Diagnostics (no names, paths, content);
  - dependencies: SwiftTerm, GRDB and anything else pinned (versions, known advisories, the update path);
  - the app bundle: entitlements, the sandbox decision, signing, the hardened runtime (recorded, decided by question 3).
- **17.3** Findings: one list with severity (CVSS-like: critical / high / medium / low / info), reproduction in a fixture, the proposed fix; reviewed with the user.
- **17.4** Fixes of the agreed findings, each with a test that fails without it (unit, the hook command against the socket, a terminal fixture printing hostile sequences, a hostile fixture repository).
- **17.5** Documents (SECURITY.md, RISKS, KNOWN-ISSUES, USER-GUIDE where the user must know something), perf-smoke, the report.

## Checks

- Every area of 17.2 has a verdict with evidence; no finding left without a decision.
- Hostile fixtures (a repository with a malicious Git configuration and hooks, a program printing hostile escape sequences and links, a forged hook event) change nothing beyond what the threat model allows.
- The user's data and global CLI configuration untouched (SHA-256 before and after).

## Outputs

- `SECURITY.md`: the threat model and the verdict of every area
- The findings list with severities and decisions; fixes with their tests
- Hostile fixtures kept for later phases
- `validation/17-security-audit.md` and the handoff

## Completion criteria

- `SECURITY.md` and the findings list agreed with the user; the agreed fixes built and tested.
- `../ACCEPTANCE.md` rows unchanged or extended with the user's agreement.


## Out of scope

- Penetration testing of the CLIs themselves, Anthropic's or OpenAI's services, or the user's projects.
- Buying a Developer ID or notarizing (phase 12), unless the user moves it here in question 3.
- Fixing findings the user sent to the backlog.
