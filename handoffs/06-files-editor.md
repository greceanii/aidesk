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
| 06.1 | DONE | 3f1bc41; `FilesContext`, `FileTree`, `FilesPanel`; app `FilesTests.theTreeIsTheShownSessionsFolder…` | The main pane session's folder (the project's when none); listed when shown; header = pane header's folder |
| 06.2 | DONE | 21c2f41, 3f1bc41, 272b7cf; `FileSearchIndex`, `GeneratedFolders`, `SymlinkCycle`; core / app `FilesTests` | Find File (names, generated skipped), generated folders dimmed and openable, links back not opened, keyboard |
| 06.3 | DONE | 3f1bc41; `TextDocument.startEditing`, `CodeTextView`; app `FilesTests`, `FilesUITests` (pending the user) | Read-only by default; Edit / Done |
| 06.4 | DONE | 21c2f41; `DocumentKey`, `TextFileCoding`, `FileVersion` + `ContentDigest`; core `TextFileCodingTests`, app `FilesTests.aFileOpensReadOnly…` | Byte-identical round trip; a typed line break takes the file's ending |
| 06.5 | DONE | 21c2f41, 3f1bc41; `LocalFileWorkspace.write`, conflict banner; core and app `FilesTests` | Temporary file + rename, version checked before and after; Reload / Overwrite explicit |
| 06.6 | DONE | 3f1bc41, 272b7cf; `DocumentStore`, `DocumentDialogs`, Quit / remove guards; app `FilesTests.theSameRelativePath…`, `closingADirtyDocumentAsksFirst`, `aProjectWithUnsavedFiles…` | No recovery after a crash (phase 10) |
| 06.7 | DONE | 3f1bc41; `FileOpenPolicy`, `TextDocument.load` off the main thread; app `FilesTests.deletedDeniedBinaryAndLarge…`; perf-files | 10 MB whole, else the first 1 MB read-only; binary not shown |
| 06.8 | DONE | 3f1bc41, 272b7cf; `FileWatcher`, `FileChangeBatch`; app `FilesTests.aWatcherStorm…`; perf-files storm | One stream, 0.3 + 0.25 s gathering; only listed folders and open documents |
| 06.9 | DONE | 3f1bc41; `AppCommands` (⌘P, ⌘S), `AppModel.insertPath`; `HotkeyTests`, app `FilesTests.aPathGoesIntoTheTerminal…`, `saveActsOnlyFromTheEditor` | ⌘J as before |
| 06.10 | DONE | 21c2f41, 3f1bc41; `FileProblem`, banners; core `FilesTests` (denied, deleted), app `FilesTests` | A failed save leaves the file and no temporary file |
| 06.11 | DONE | 21c2f41, 3f1bc41, b8f5a42; ADR-011, `AIDeskSyntax`, `verify-dependencies.sh`, `DESIGN-SYSTEM.md` "Editor and syntax", `DesignTokensTests`; `AIDeskSyntaxTests`, app theme / limit / hidden tests; perf-files | The user's visual check pending (06.14) |
| 06.12 | IN_PROGRESS | lint, core 222, app 178 (163 + 15 opt-in), Debug / Release, snapshots, verify-dependencies — see `validation/06-files-editor.md` T01–T09; UI tests by the user: 24 of 26 passed in the full run; the 2 files UI tests failed first in the test (fixed), then at the search row's missing accessibility label (fixed: the button trait), then passed (2026-10-20, 3855df2) — T13 PASS | DONE apart from the closing re-run of `check.sh` |
| 06.13 | DONE | row b8f5a42 in `validation/perf-smoke.md`; `Scripts/perf-files.sh`; T10, T11 | Better than de1eb16; analysed |
| 06.14 | TODO |  | Waits for the user: steps 1–3 of "Running and manual checks" |
| 06.15 | IN_PROGRESS | ADR-011, INDEX, DESIGN-SYSTEM, UX, ARCHITECTURE, DATA-MODEL, RISKS (Q09, Q10, Q35, Q36), BUILD, app/AGENTS, SOURCES, Fixtures README, report, STATUS, ACCEPTANCE | The closing after the user's checks |

## Environment

- Dirty files / changes by other authors: none (clean working tree at 6f84c4d).
- macOS / CPU / RAM: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB.
- Xcode / Swift / SDK / scheme: Xcode 26.3 (17C529), Swift 6.2.4, SDK 26.2, swift-format 6.2.3; project `app/AIDesk.xcodeproj`, scheme `AIDesk`.
- Engine / library / CLI versions: SwiftTerm 1.99.0 (2dad6a1), GRDB.swift 7.11.1 (b83108d); highlighting libraries — ADR-011.

## Implemented

- **Domain (AIDeskCore `Files/`).** `LocalFileWorkspace` (the `FileWorkspace` contract, refined: synchronous calls run off the main thread by callers): directory listings (directories first, Finder order, `.DS_Store` hidden, links with their canonical target, generated folders marked), reads with a limit, `version(of:)`, and the atomic save — a temporary file next to the target with its permissions / ACL / extended attributes (`copyfile`), `fsync`, the version checked before and after (size, modification time, inode, device; the bytes' `ContentDigest` when only the date or inode changed), `rename`, a directory `fsync`; every failure removes the temporary file (`FileProblem`: missing, denied, not a file / folder, changed on disk, unencodable, failed). `TextFileCoding`: UTF-8 with / without BOM, UTF-16 LE / BE with BOM, binary (a NUL in the first 8 KiB), anything else as ISO Latin 1 read-only; line endings LF / CRLF / CR / mixed / none; the text keeps the file's line breaks and a typed `\n` takes the file's ending at save, so an unedited file saves to the same bytes. `FileSearchIndex` (names only, generated folders and links to folders skipped, a 200 000 limit, cancellable, ranking: name, name stem, name contains, path contains, letters in order). `GeneratedFolders`, `SymlinkCycle`, `FileChangeBatch` (what a burst of watcher events means), `DocumentKey`, `FileOpenPolicy` (10 MB whole, else the first 1 MB read-only).
- **Highlighter (`AIDeskSyntax`, ADR-011).** tree-sitter 0.25.10 through SwiftTreeSitter 0.25.0 and ten grammars, 13 exact pins (`Package.swift`, both lock files, `verify-dependencies.sh`); the only target that imports them (lint rule). `SyntaxLanguage` (by extension, name, `#!`), `SyntaxToken` (15 kinds, each one IDE colour key), `CaptureMapping` (capture names → tokens; a function name is coloured only where declared; per-language rules), `SyntaxGrammars` (queries from the grammars' bundles, AIDesk patterns for HTML entities and escapes, compiled once, the pattern-precedence convention per query), `SyntaxHighlighter` (an actor: whole-text parse, spans of any range, a 1 Mi character limit, `forget`, `spans(of:language:)` for the diff of phase 07, Markdown inline grammar on the inline ranges).
- **App (`AIDesk/Files/`, `AppModel+Files.swift`).** `FilesContext` (the shown workspace: the main pane session's folder, or the project's shared folder, made and saved when needed), `FileTree` (lazy listings off the main thread, newest listing wins, rows with loading / problem / empty / "more" rows, 2000 rows per folder, cycle detection, keyboard moves), `FileSearch` (index at the first search, dropped on a change, searches off the main thread with a 60 ms pause), `TextDocument` (the buffer in its own `NSTextStorage`, read-only until Edit, save / overwrite / save to recreate / reload, disk state from the watcher, dirty tracking with undo back to clean, line index off the main thread, highlighting with a parse per change after 250 ms, the tree dropped while not shown), `DocumentStore` (documents by key, file tabs / selection / hidden editor per workspace, dirty documents), `FileWatcher` (one FSEvents stream, file events, 0.3 s latency plus 0.25 s gathering, a 10 000-path cap that becomes "check everything"), `CodeTextView` (`NSTextView` on the document's storage, TextKit 1 with non-contiguous layout, no wrapping, the caret line, `LineNumberRuler`, highlighting of the visible part plus 6000 characters as temporary colour attributes, the selection and scroll position kept per document), `EditorIsland` (file tabs, path and mode, Edit / Revert / Save / Done, ⋯ menu, banners, status line), `FilesPanel` (header, Find File field, results, tree with keyboard), side panel tabs Files / Session, the editor island above the terminals with a vertical resize gap (`IslandLayout.editorHeights`), dialogs (close / revert a dirty file), commands (File → Find File… ⌘P, File → Save ⌘S only from the editor, View → Show / Hide Editor), Quit and project removal guarded by unsaved files, the shown file checked against the disk when the window becomes key, paths into the terminal (`@path` / shell-escaped, relative to the session's folder, as a paste, no Enter).
- **Design.** `DESIGN-SYSTEM.md` "Files and editor" and "Editor and syntax" (7 editor and 15 syntax colours resolved from the Islands schemes at `cc8a0a8`, both themes), `DesignTokens` (the colours, `editorFont`, `lineNumberFont`, `syntaxColor(for:)`), `DesignTokensTests` (both tables, the token per `SyntaxToken`, contrast ≥ 3:1 for every syntax colour, the font line).
- **Tests and tools.** Core: `FilesTests` (listing, links, denied / missing, cycles, reads, atomic save with permissions, conflicts, same bytes, deleted, denied save, link target, canonical paths, text coding round trips, typed line endings, binary, unencodable, search index and ranking, change batches; 26 tests), `AIDeskSyntaxTests` (every language, detection, all grammars load, windows, limit, off the main thread, order, a 1 MB file; 14). App: `FilesTests` (16: the tree follows the session and lists only what is opened, keyboard, unsaved project, Find File per workspace, read-only → edit → save with CRLF, conflict and overwrite, an unchanged buffer follows the disk, deleted / denied / binary / large, two workspaces with the same relative path, closing a dirty file, a watcher storm, a path into the terminal without Enter, Save only from the editor, a theme switch recolours without a parse (pixels in both themes), a hidden document drops its tree, a file above the limit), `HotkeyTests` (⌘P, ⌘S), `DesignTokensTests`, `SnapshotTests.filesAndEditor` (opt-in), `FilesUITests` light and dark; `Scripts/perf-files.sh` with `PerfFiles`; `Fixtures/highlight-samples/`; `experiments/phase-06-syntax` (the ADR-011 probe).
- **Contract changes (recorded here, as `app/AGENTS.md` asks).** `FileWorkspace` is synchronous with typed `FileProblem` errors, a `root`, `version(of:)` and `write(_:to:expected:digest:)`; `FileEntry` has a kind, a link target and `isGenerated`; `FileVersion` has the inode and device; `AppModel.removeProject` refuses a project with unsaved files; `UITestData.app(…sidePanel:)` launches with `--side-panel session` by default; `ResizeGap` has an axis; perf-smoke's fixtures run in a small project folder of their own instead of the temporary directory.

## Not implemented

- No recovery of unsaved text after a crash or a forced quit (phase 10); Quit asks, a crash loses the buffer.
- Worktrees (phase 07): the environment is always "Shared folder"; the tree, documents and search are already bound to a `WorkspaceID`, so a worktree session will get its own.
- `.gitignore` is not read: the generated folders are a fixed list of names (Git is phase 07).
- Highlighting is colours only: no font styles (the IDE's italic comments / constants), no language injections (HTML inside PHP, JS inside HTML, code inside Markdown fences), no incremental parse (a change parses the whole text after 250 ms; fine up to the 1 MB limit). PHP and CSS use the language defaults: their IDE-specific keys are in closed plugins.
- No Find command for the editor (the text view's find bar is enabled, but no menu item opens it yet), no go-to-line, no word wrap, no tab width setting, no multiple editors side by side.
- A save of a hard-linked file breaks the link (new inode), as the IDE's safe write; the version check and the rename are two steps (RISKS Q10).
- The editor's height and the side panel's tab are not saved between launches.

## Decisions

- **Scope change by user decision (2026-10-16):** basic syntax highlighting in the viewer and the editor — PHP, JS / TS, JSON, YAML, Markdown, shell, Swift, CSS / HTML; no LSP, no autocomplete. Added as step 06.11 with its checks to `phases/06-files-editor.md`; recorded in `STATUS.md` ("Latest results"). The library is chosen in ADR-011 and pinned exactly; the token colours come from the Islands editor schemes at `intellij-community` `cc8a0a8`; a theme switch recolours open files without reloading; highlighting off the main thread with a size limit; usable for the diff of phase 07.
- The user's constraints for this phase (2026-10-16): new UI on DesignTokens and the Islands components; the user's real projects are never opened or changed by tests (fixture directories only); saving is atomic and checks for external changes; the manual checks (the tree and search on a real project, read-only; highlighting in both themes; Automation Mode for the UI tests; the Finder launch) are marked done only after the user confirms; perf-smoke on the same main screen as the phase 05 row, plus a large file with highlighting, a large tree and a watcher storm.

## Checks

`validation/06-files-editor.md`: T01–T12 PASS (T10 analysed), T13 (UI tests) and T14 (the user's manual checks) NOT_RUN — they wait for the user. perf-smoke row b8f5a42: RSS 81.7 MB, descendants 32 MB, CPU 8.21%, switch p95 21.6 ms, 1 renderer (against de1eb16: −4%, −1%, −20%, −42%; analysed). perf-files (Release, 58 000 files): tree root 34 ms, `node_modules` 41 ms; Find File 3005 files, first search 152 ms; a 1 MB PHP file shown in 74 ms and coloured in 238 ms (+60 MB while shown); a 6 MB JSON plain in 87 ms; a 12.5 MB dump's first 1 MB in 40 ms; a 25 000-file storm: 10 reports, 4 listings, 6.6% CPU, main thread ≤ 29 ms. Commands:

```sh
cd app
Scripts/lint.sh
Scripts/check.sh                       # lint, core + unit, Debug, Release
Scripts/verify-dependencies.sh         # 13 exact pins + SwiftTerm, clean resolve
Scripts/test.sh snapshots              # pictures, opt-in (files-* new)
Scripts/test.sh ui                     # needs the user's Automation Mode approval
Scripts/perf-smoke.sh --phase 06 --record
Scripts/perf-files.sh
```

## Running and manual checks

Build: `cd app && Scripts/build.sh Release`; the app: `app/build/DerivedData/Build/Products/Release/AIDesk.app`. Fixture for editing and the visual check: `app/Fixtures/highlight-samples/` copied to `/private/tmp/aidesk-fixtures/phase-06/samples` (never edited in place).

Manual checks 06.14 (the user; not marked done until confirmed):

1. **UI tests with Automation Mode — done (T13 PASS, 2026-10-20).** First run by the user (2026-10-16 09:38): 24 passed, the two files UI tests failed in the test itself (a format string with a line break), fixed. Second run of the two (12:18): every step passed up to the search row's accessibility label, which was empty (the row lacked the button trait), fixed. Rerun only them: `cd /Users/macbook/Sites/aidesk/app && xcodebuild test -project AIDesk.xcodeproj -scheme AIDesk -destination 'platform=macOS,arch=arm64' -derivedDataPath build/DerivedData -skipPackagePluginValidation -only-testing:AIDeskUITests/FilesUITests -only-testing:AIDeskUITests/FilesUITestsDark 2>&1 | grep -E 'Executed|error:' | tail -4`, approve the prompt, do not use the Mac for about a minute; expected "Executed 2 tests, with 0 failures". The full run: `Scripts/test.sh ui`, "Executed 26 tests, with 0 failures" (the 24 of phases 02–05 and 14, plus `FilesUITests` and `FilesUITestsDark`: a file opened from the tree is read-only and takes no typing; Edit, typing and File → Save write it; an external change is followed; a second change while editing shows the conflict banner and Save writes nothing; Reload from Disk; Find File finds `routes/api2026.php` and not the one in `vendor`).
2. **The Release app from Finder, a real project read-only.** Quit any running AIDesk. `open -R app/build/DerivedData/Build/Products/Release/AIDesk.app`, double-click it. Choose one of your projects (read-only check: do not press Edit or Save there). Expected: the side panel's Files tab shows the project name, "Shared folder" and the same folder as the pane header; folders open on click and with the arrow keys; `vendor` / `node_modules` (if any) are dimmed and open on click; ⌘P (File → Find File…) finds files of this project by a part of their name, not those in `vendor` / `node_modules`; Return or a click opens the file read-only (typing changes nothing); another project shows its own tree and back again keeps what was open; ⌘J returns to the terminal; the chevron of the editor hides it (View → Show Editor brings it back). Optional: in a Claude Code session, Insert @Path from a file's ⋯ menu writes `@path ` into its input without sending it (delete it with Ctrl+U).
3. **Highlighting in both themes and editing on the fixture.** `mkdir -p /private/tmp/aidesk-fixtures/phase-06 && cp -R /Users/macbook/Sites/aidesk/app/Fixtures/highlight-samples /private/tmp/aidesk-fixtures/phase-06/samples`, then in AIDesk "Add Project…" → that `samples` folder. Open each file (PHP, JS, TS, TSX, JSON, YAML, Markdown, shell, Swift, CSS, HTML; `notes.txt` stays plain). Switch View → Appearance → Light / Dark with a file open: the colours change at once, the text and the scroll position stay. Compare with PhpStorm Islands Light / Dark (keywords blue / orange, strings green, numbers blue / teal, comments grey, doc comments grey / green, declared function names, constants and properties purple, Swift attributes yellow). Then Edit `src/BillingController.php`, type, ⌘S; in a shell session of that project run `echo '// other' >> src/BillingController.php` while you have unsaved changes: the conflict banner appears and Save writes nothing; Reload from Disk or Overwrite. With an unsaved change, ⌘Q lists the file and offers Cancel / Discard Changes and Quit (choose Cancel).
4. Reply "ok" per step, or what differed.

## Next actions

Waiting for the user: steps 1–3 of "Running and manual checks" (the UI tests with Automation Mode, a real project's tree and Find File read-only from the Release app launched from Finder, the highlighting in both themes and the editing / conflict on the fixture). After "ok": mark T13 / T14 and 06.12 / 06.14 / 06.15 DONE, A12–A14 as checked, the phase DONE in `STATUS.md`, the final commit "Phase 06: DONE …". If a check differs: the unified log (`/usr/bin/log show --last 10m --info --predicate 'subsystem == "dev.aidesk.AIDesk"'`), the side panel's Session tab ("open files", "watched folders"). Then the next ready phases: 07 (Git, worktrees, diff; needs 06 — ask the user the commit question first) and 08.

## Completion criteria

- [ ] The tree / file match the selected environment — automated: app `FilesTests` (T07), snapshots (T09); the user's check on a real project pending (T14 step 2).
- [ ] Editing is enabled explicitly; save and conflict are checked — automated: core and app `FilesTests` (T03, T07); `FilesUITests` pending the user (T13).
- [x] No loss of dirty data on switching — app `FilesTests.theSameRelativePathInTwoWorkspacesIsTwoDocuments`, `closingADirtyDocumentAsksFirst`, `aProjectWithUnsavedFilesStaysInTheList`; Quit lists unsaved files (T07).
- [x] Search / tree are lazy; no IDE-like background indexing — app `FilesTests` (T07), perf-files (T11).
- [ ] Basic syntax highlighting of the listed languages in both themes, off the main thread, with a size limit; the library pinned (ADR-011) and its colours checked against `DESIGN-SYSTEM.md` — automated: T02, T06, T07, T08, T11; the user's visual check in both themes pending (T14 step 3).
