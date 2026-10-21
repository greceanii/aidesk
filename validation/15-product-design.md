# Validation report 15 — product design: own design system, prototype and redesign

Date / commit: started 2026-10-21; phase start 29d13b6 (branch `phase-15` from `main` fast-forwarded to `origin/main`), see `git log`.
Environment: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB, one screen (built-in Retina 120 Hz × 2); Xcode 26.3 (17C529), SDK 26.2, Swift 6.2.4, swift-format 6.2.3.
claude.ai artifact types: Design System release `1792603300-3b3a`, Design release `1792603281-0088` (handoff, "Artifact types read").
Raw data: `validation/15-product-design/raw/` (outside Git): the "before" pictures (`before/`), the comparison pairs (`compare/`), CLI pictures and measurements.

| ID | Command / steps | Expected result | Actual result | Status |
|---|---|---|---|---|
| T01 | 15.1: `Artifact list scope:"types"`; `read` of both types' `SKILL.md` and references; `read` of the AI Mail system and canvas files (data only) | The tool works with the user's account; the file layout of both types recorded | Both types listed and read; AI Mail read without writing or commenting; layout in the handoff | PASS |
| T02 | 15.2: `AIDESK_SNAPSHOT_DIR=validation/15-product-design/raw/before Scripts/test.sh snapshots` on 29d13b6 (+ the directory option) | The "before" set of the current app in both themes | "Test run with 7 tests in 1 suite passed after 97.586 seconds"; 38 pictures (19 states × light / dark), listed below | PASS |

## 15.2 Inventory and the "before" set

`design/INVENTORY.md` lists the screens and states of phases 03–09, the components with their Swift types and the tokens with the files that use them.

The "before" pictures (`raw/before/<name>-light.png`, `<name>-dark.png`, 2560 × 1520 px at 2× for the window ones): `main`, `minimum`, `split`, `split-minimum`, `popup-all`, `popup-search`, `attention`, `attention-popup`, `history`, `history-ended-split`, `history-interrupted`, `files-editor`, `files-conflict`, `files-search`, `git-diff`, `timeline`, `timeline-history`, `no-project`, `problem-banner`.

States of phases 04–08 the snapshot set does not draw (they exist in the app, the prototype draws them in 15.5): the "+ Session" menu with worktrees, the worktree sheet, the Changes tab, a folder without Git / gone, the timeline's details and note composer, Settings, the Quit dialog, the macOS notification.
