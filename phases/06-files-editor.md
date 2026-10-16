# Phase 06 — Tree, file search, viewing and a simple editor

Effort: 2–3 days. Status — `../STATUS.md`. General workflow — `../START-HERE.md`.

## Goal

Cover the frequent navigation through the structure and the occasional manual editing without the cost of a full IDE.

## Dependencies

Hard: 03. Does not depend on persistence (05): recovery of unsaved drafts is phase 10.

## Inputs

- [UX.md](../UX.md)
- [DESIGN-SYSTEM.md](../DESIGN-SYSTEM.md)
- [PRODUCT.md](../PRODUCT.md)
- [ARCHITECTURE.md](../ARCHITECTURE.md)
- [DATA-MODEL.md](../DATA-MODEL.md)
- [TESTING.md](../TESTING.md)

## Steps

- **06.1** A lazy tree of the selected WorkspaceID; the canonical path and the header agree with the active session.
- **06.2** Expanding folders, search by paths / names, generated exclusions and handling of symlinks without cycles.
- **06.3** Opening text read-only; a separate action enables NSTextView editing.
- **06.4** The document buffer is bound to WorkspaceID + canonicalPath; the encoding / line endings and the baseline file version are kept.
- **06.5** Atomic save and an external conflict flow; a file changed externally is not silently overwritten.
- **06.6** When the session / worktree changes, a dirty buffer stays bound to its source; clear save / discard / continue actions.
- **06.7** Large / binary files open in a limited way or with an explanation; reading is not on the UI thread.
- **06.8** A watcher only for the selected workspace and open documents; event coalescing without scanning all projects.
- **06.9** Hotkeys per `UX.md`: find file, save only in the editor, return to the terminal; inserting `@path` or a path into the terminal input without sending.
- **06.10** Missing / deleted / denied file state and cancel without losing the original file.
- **06.11** Basic syntax highlighting in the viewer and the editor (added by user decision 2026-10-16): PHP, JS / TS, JSON, YAML, Markdown, shell, Swift, CSS / HTML; no LSP and no autocomplete. The library is chosen in ADR-011 (options, size, licence, performance on large files), pinned to an exact version and checked by `app/Scripts/verify-dependencies.sh`. The token colours come from the Islands editor schemes (`IslandSchemeDark.xml` and the light scheme) at the same `intellij-community` commit `cc8a0a8` and are a table of `DESIGN-SYSTEM.md` that the token test compares with the code. A theme switch recolours open files without reloading them. Highlighting runs off the main thread; above a size limit a file is shown without highlighting, with an explanation. The highlighter must serve the diff of phase 07 as well.

## Checks

- Readonly → edit → save and re-reading from disk; the original encoding / CRLF is kept.
- An external edit during a dirty buffer: a conflict and no silent overwrite.
- Different files with the same relative path in shared / worktree do not get mixed.
- Large / binary / symlink / generated tree, a watcher storm and no loading of all projects.
- Highlighting (06.11): each of the listed languages produces its tokens on a fixture file; the syntax token table of `DESIGN-SYSTEM.md` equals the code in both themes; a theme switch recolours an open document without reloading it or changing its text; the highlighter never runs on the main thread; a file above the limit opens without highlighting and says why; the pinned versions resolve cleanly (`verify-dependencies.sh`); the time to open a large file with highlighting is measured in Release.

## Outputs

- FileWorkspace, the tree and the NSTextView adapter
- File fixtures and safe-save tests
- Documented editor limitations
- `validation/06-files-editor.md` and the handoff

## Completion criteria

- [ ] The tree / file match the selected environment.
- [ ] Editing is enabled explicitly; save and conflict are checked.
- [ ] No loss of dirty data on switching.
- [ ] Search / tree are lazy; no IDE-like background indexing.
- [ ] Basic syntax highlighting of the listed languages in both themes, off the main thread, with a size limit; the library pinned (ADR-011) and its colours checked against `DESIGN-SYSTEM.md`.

Related criteria: A12–A14.

## Out of scope

- LSP, PHP autocomplete, a debugger, a refactoring engine. Highlighting (06.11) is colours only: no semantic analysis, no folding, no language injections required.
- Executing a command directly when a path is simply added to the input.
