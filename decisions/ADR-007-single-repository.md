# ADR-007 — A single Git repository for the plan and the code

Date: 2026-10-13
Status: accepted
Phase: before 00 (plan review)

## Context and requirement

The original bundle lived inside the BRTEAM-COMBINED meta-repository (as an untracked directory), referred to the non-existent path `~/Sites/brteam-tasks/aideskdocs` and was not under version control. The code was planned as a separate Git repository `app/` inside the bundle. Consequences: `STATUS.md`, the handoffs and `ACCEPTANCE.md` — the source of truth between sessions — had no history; the code revision and the state of the documents could diverge; agents received the instructions of someone else's meta-repository; a nested repository is easy to add to the parent by accident.

## Options

1. Leave it as is, fixing the paths. Cheap, but the documents have no history; code and status are recorded separately.
2. The documents as one Git repository, the code as another. There is history, but a phase is two commits in two repositories with no link between them.
3. One repository: the plan in the root, the code in `app/`, the spike in `experiments/`. A phase is commit(s) containing the code, the report, the status and the ADRs together.

## Decision

Option 3. Repository `/Users/macbook/Sites/aidesk`, branch `main`, no remote. The first commit is the unchanged original bundle (checked against its `MANIFEST.json`), the second is the restructuring after the review. `MANIFEST.json` and `validate_bundle.py --verify-manifest` were removed: integrity and history are provided by Git.

## Evidence

The repository's `git log`; the review result of 2026-10-13.

## Affected contracts

`AGENTS.md` (rules 1, 3, 13, 16), `START-HERE.md` (commits along the way and the final phase commit), `README.md`, `STATUS.md`, `ARCHITECTURE.md` (structure of `app/`), phase 00 (`experiments/phase-00/`), phase 01 (creating `app/` without a separate `git init`), `validation/validate_bundle.py`.

## Revision conditions

Publishing the code (remote, CI), handing the project over to another team or choosing a fork of a ready-made product (ADR-008) — then the repository structure is revised.
