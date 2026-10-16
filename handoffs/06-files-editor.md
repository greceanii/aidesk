# Phase 06 handoff — tree, file search, viewing and a simple editor

Updated: 2026-10-16
Status: IN_PROGRESS
Phase file: [phases/06-files-editor.md](../phases/06-files-editor.md)
Phase start commit: 6f84c4d (branch `phase-06`, created from `main` = `origin/main` 6f84c4d, the merge of PR #8 with the phase 05 closing; `main` needed no fast-forward)
Last commit: see `git log`
Actual effort: sessions — 1, days — 1

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 06.1 | TODO | | Lazy tree of the active session's workspace; header = the session's folder |
| 06.2 | TODO | | Expanding, search by path / name, generated exclusions, symlinks without cycles |
| 06.3 | TODO | | Read-only by default; Edit enables the NSTextView |
| 06.4 | TODO | | Buffer bound to WorkspaceID + canonical path; encoding, line endings, baseline version kept |
| 06.5 | TODO | | Atomic save; external change → conflict, never a silent overwrite |
| 06.6 | TODO | | A dirty buffer stays bound to its source across session / project switches; save / discard / continue |
| 06.7 | TODO | | Large / binary files limited or explained; reading off the main thread |
| 06.8 | TODO | | One watcher for the selected workspace and the open documents; coalesced events |
| 06.9 | TODO | | Cmd+P, Cmd+S only in the editor, Cmd+J; `@path` / path into the terminal without Enter |
| 06.10 | TODO | | Missing / deleted / denied states; a failed or cancelled save leaves the original file |
| 06.11 | TODO | | Syntax highlighting (user decision 2026-10-16): ADR-011, exact pins, `verify-dependencies.sh`, Islands token colours in `DESIGN-SYSTEM.md`, live theme switch, off the main thread, size limit, reusable for the diff of 07 |
| 06.12 | TODO | | Checks: lint, core + unit tests, Debug / Release, snapshots; UI tests with the user's Automation Mode approval |
| 06.13 | TODO | | perf-smoke row (same main screen as the phase 05 row) and the file measurements: large file with highlighting, large tree (vendor / node_modules), watcher storm |
| 06.14 | TODO | | The user's manual checks: tree and search on a real project read-only, highlighting in both themes, the Release app from Finder |
| 06.15 | TODO | | Documents: ADR-011, INDEX, DESIGN-SYSTEM, UX, ARCHITECTURE, DATA-MODEL, RISKS, BUILD, app/AGENTS, SOURCES, report, STATUS, ACCEPTANCE |

## Environment

- Dirty files / changes by other authors: none (clean working tree at 6f84c4d).
- macOS / CPU / RAM: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB.
- Xcode / Swift / SDK / scheme: Xcode 26.3 (17C529), Swift 6.2.4, SDK 26.2, swift-format 6.2.3; project `app/AIDesk.xcodeproj`, scheme `AIDesk`.
- Engine / library / CLI versions: SwiftTerm 1.99.0 (2dad6a1), GRDB.swift 7.11.1 (b83108d); highlighting libraries — ADR-011.

## Implemented

In progress.

## Not implemented

In progress.

## Decisions

- **Scope change by user decision (2026-10-16):** basic syntax highlighting in the viewer and the editor — PHP, JS / TS, JSON, YAML, Markdown, shell, Swift, CSS / HTML; no LSP, no autocomplete. Added as step 06.11 with its checks to `phases/06-files-editor.md`; recorded in `STATUS.md` ("Latest results"). The library is chosen in ADR-011 and pinned exactly; the token colours come from the Islands editor schemes at `intellij-community` `cc8a0a8`; a theme switch recolours open files without reloading; highlighting off the main thread with a size limit; usable for the diff of phase 07.
- The user's constraints for this phase (2026-10-16): new UI on DesignTokens and the Islands components; the user's real projects are never opened or changed by tests (fixture directories only); saving is atomic and checks for external changes; the manual checks (the tree and search on a real project, read-only; highlighting in both themes; Automation Mode for the UI tests; the Finder launch) are marked done only after the user confirms; perf-smoke on the same main screen as the phase 05 row, plus a large file with highlighting, a large tree and a watcher storm.

## Checks

Not run yet.

## Running and manual checks

To be written when the implementation is ready.

## Next actions

Implement 06.1–06.11.

## Completion criteria

- [ ] The tree / file match the selected environment.
- [ ] Editing is enabled explicitly; save and conflict are checked.
- [ ] No loss of dirty data on switching.
- [ ] Search / tree are lazy; no IDE-like background indexing.
- [ ] Basic syntax highlighting of the listed languages in both themes, off the main thread, with a size limit; the library pinned (ADR-011) and its colours checked against `DESIGN-SYSTEM.md`.
