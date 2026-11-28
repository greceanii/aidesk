# Phase 23 handoff — Windows: stack, terminal and CLI check on the Surface

Updated: 2026-11-28
Status: IN_PROGRESS
Phase file: `phases/23-windows-feasibility.md`
Phase start commit: eeb3059 (`main` = `origin/main`, PR #28 merged)
Last commit: see `git log phase-23`
Actual effort: sessions — 1 (running), days — 1

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 23.1 | TODO | | Environment of the Surface and the Mac in `STATUS.md` |
| 23.2 | IN_PROGRESS | 6ddfbe6, PR #29 | The workflow file; waits for the user's merge of PR #29, then the first run |
| 23.3 | TODO | | The spike in `experiments/phase-23/` |
| 23.4 | TODO | | Empty window, AOT and JIT (first gate) |
| 23.5 | TODO | | Look probe: own top bar, islands, both themes |
| 23.6 | TODO | | ConPTY session, Job Object, packaged against built-in ConPTY |
| 23.7 | TODO | | Ready-made WinUI 3 terminal controls (half a day at most) |
| 23.8 | TODO | | libghostty-vt bindings and the minimal renderer |
| 23.9 | TODO | | Shell fixtures in cmd, PowerShell, Git Bash |
| 23.10 | TODO | | Input matrix for Claude Code and Codex; win32-input-mode encoder |
| 23.11 | TODO | | Terminal signals through ConPTY |
| 23.12 | TODO | | Real CLIs in a fixture folder; config hashes before and after |
| 23.13 | TODO | | Event transport: `aidesk-hook.exe` and the named pipe |
| 23.14 | TODO | | Launch environment and CLI discovery |
| 23.15 | TODO | | Scale baseline, the gate table |
| 23.16 | TODO | | Portable core and SQLite under Native AOT |
| 23.17 | TODO | | Only if a gate fails |
| 23.18 | TODO | | ADR-014 decision, next Windows phases, bundle check |

## Environment

- Dirty files / changes by other authors: none at the start (clean tree on `plan-23-windows`, aad9f06).
- Mac: Apple M2 Pro, 32 GB, macOS 27.2 (26B123). The .NET SDK: not installed (question 1).
- Surface (as reported by the user, to be confirmed in 23.1): Surface Pro 7+, Windows 11 Pro 25H2 (10.0.26200), i5-1135G7, 7.8 GB RAM; Git and Node installed; projects in `C:\Sites\…`; the user works in cmd.
- Versions seen at the start (2026-11-28): Windows App SDK 2.7.0 (2026-11-17; the recon saw 2.4.0), ConPTY package 1.25.261109001, libghostty-vt 1.0.2 (tag `vt-1.0.2`, 573c4a2; the project's own Windows x86_64 zip, SHA-256 `f16ec4c1…f8a8`), .NET SDK 10.0.404 (LTS) and 11.0.100 (STS), runner image `windows-2025` 20261124.341.2.

## Implemented

- `.github/workflows/windows-spike.yml` (6ddfbe6): `workflow_dispatch` only, `windows-2025`, actions pinned by commit, `contents: read`, no secrets, artifact kept 3 days. In its own PR #29 because GitHub starts a `workflow_dispatch` workflow only when the file is on the default branch.

## Not implemented

Everything after 23.2; see the table.

## Decisions

- Not asked again (phase file, "Dependencies", 2026-11-28): a separate native app, stack A of ADR-014, fallbacks B and C, the agents natively without WSL, the Mac app unchanged.
- The six questions of the phase file asked at the start (2026-11-28); answers recorded here when they come.

## Checks

`validation/23-windows-feasibility.md` (not yet written).

## Running and manual checks

Not yet.

## Next actions

The user merges PR #29; the answers to the six questions; then 23.3 (the spike) and the first workflow run.

## Completion criteria

Not yet checked.
