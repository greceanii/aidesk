# ADR-011 — Syntax highlighting library

Date: 2026-10-16
Status: accepted 2026-10-16 — tree-sitter through SwiftTreeSitter, one pinned grammar per language
Phase: 06

## Context and requirement

User decision (2026-10-16), added to phase 06 as step 06.11: basic syntax highlighting in the file viewer and the editor for PHP, JS / TS, JSON, YAML, Markdown, shell, Swift, CSS / HTML; no LSP and no autocomplete. The library is chosen here (options, size, licence, performance on large files), pinned to an exact version and checked by `app/Scripts/verify-dependencies.sh`. The token colours come from the Islands editor schemes at `intellij-community` `cc8a0a8` (`DESIGN-SYSTEM.md`, "Editor and syntax"); a theme switch recolours open files without reloading them; highlighting runs off the main thread and has a size limit; the same highlighter serves the diff of phase 07.

Constraints from earlier decisions: native Swift, Swift 6 with strict concurrency (rule 15), no Electron / web view (rule 4), a pinned exact version of every dependency (ADR-003, ADR-004), colours only from `DesignTokens` (ADR-010).

## Options

Measured with `experiments/phase-06-syntax` (Release, Apple M2 Pro, macOS 15.7.4, Swift 6.2.4; generated files; median of three runs; `results/run-2.txt`).

1. **tree-sitter through SwiftTreeSitter** (ChimeHQ, BSD 3-Clause) with the official grammars (MIT): one Swift wrapper, the tree-sitter C runtime and one SPM package per language, each with its own `queries/highlights.scm`. Incremental-capable parser in C; the highlight query can run on any range of the tree.
   - Speed: the parse takes 60–120 ms per MB (Markdown 200 ms); the query over a whole file 130–600 ms per MB; the query over one page (about 200 lines) 1–4 ms at any file size (5 MB included). A 100 KB file: 30–65 ms in all.
   - Memory: the tree of a 1 MB file 2–10 MB, of a 5 MB file 10–75 MB.
   - Size: about 9 MB of parse tables in the binary (PHP 2.2 MB, Swift 4.3 MB, TypeScript + TSX 3 MB of objects); the queries are kilobytes.
   - Cost: 13 exact pins. Three grammar lines (JavaScript 0.25.0, CSS 0.25.0, YAML 0.7.1 and newer) have a manifest that drops the external scanner when SwiftPM evaluates it in its sandbox (`FileManager.fileExists` with a relative path), which fails to link; the pins are the newest releases with an explicit source list (JavaScript 0.23.1, CSS 0.23.2, YAML 0.7.0). The queries mix two conventions of which pattern wins for the same node; the highlighter handles it per language and the tests check each language.
   - Token kinds come from the queries' capture names, so the app maps them to its own tokens and colours them with dynamic colours: a theme switch needs no new highlighting.
2. **highlight.js in JavaScriptCore** — Highlightr 2.3.0 (MIT, highlight.js BSD 3-Clause, 1 MB of JavaScript and 2 MB of CSS themes) or HighlightSwift 1.1.0 (MIT, the same engine with fewer languages).
   - Speed: PHP 190 ms per 100 KB, 2.5 s per MB, 26 s for 5 MB; JavaScript 3.0 s per MB; JSON 6.8 s per MB, 92 s for 5 MB — 6–40 times slower than option 1, and only for the whole text (no range).
   - It returns attributed text with the theme's colours baked in: a theme switch means highlighting again or mapping colours back to kinds; a JSContext is bound to one thread.
3. **CodeEditLanguages** (CodeEdit, MIT): the same tree-sitter grammars prebuilt in one binary xcframework (a 64 MB checkout). One pin, but an opaque binary of many more languages than needed, built outside this repository.
4. **Own lexers** — no dependency; regular expressions per language. Weak on nested constructs (strings with interpolation, heredocs, Markdown, HTML), a parser per language to maintain; the user asked for a library.

## Decision

**Option 1: tree-sitter through SwiftTreeSitter**, in a new target `AIDeskSyntax` of `Packages/AIDeskCore` — the only target that imports tree-sitter (`Scripts/lint.sh`), as `AIDeskStore` is for GRDB.

| Package | Exact version | Commit | Licence | Language |
|---|---|---|---|---|
| ChimeHQ/SwiftTreeSitter | 0.25.0 | `08ef81e` | BSD 3-Clause | Swift wrapper |
| tree-sitter/tree-sitter | 0.25.10 | `da6fe9b` | MIT | runtime (also a direct requirement, so it is exact) |
| tree-sitter/tree-sitter-php | 0.24.2 | `5b5627f` | MIT | PHP (with the HTML around `<?php`) |
| tree-sitter/tree-sitter-javascript | 0.23.1 | `3a837b6` | MIT | JavaScript, JSX |
| tree-sitter/tree-sitter-typescript | 0.23.2 | `f975a62` | MIT | TypeScript, TSX |
| tree-sitter/tree-sitter-json | 0.24.8 | `ee35a6e` | MIT | JSON, `composer.lock` |
| tree-sitter-grammars/tree-sitter-yaml | 0.7.0 | `b733d3f` | MIT | YAML |
| tree-sitter-grammars/tree-sitter-markdown | 0.5.3 | `f969cd3` | MIT | Markdown (block and inline) |
| tree-sitter/tree-sitter-bash | 0.25.0 | `56b54c6` | MIT | shell |
| alex-pinkus/tree-sitter-swift | 0.7.3-with-generated-files | `31d17fe` | MIT | Swift |
| tree-sitter/tree-sitter-css | 0.23.2 | `c0d581e` | MIT | CSS |
| tree-sitter/tree-sitter-html | 0.23.2 | `5a5ca85` | MIT | HTML |

Amended 2026-12-24: upstream removed SwiftTreeSitter's tag `0.25.0`, and `xcodebuild` could no longer resolve the packages. The requirement is now the commit `08ef81eb8620617b55b08868126707ad72bf754f`, the one the lock files already pinned, so the code is the same.

Every version is older than two weeks on 2026-10-16 (tree-sitter-swift 0.7.4, 2026-10-04, is not taken yet).

How it is used:

- `SyntaxHighlighter` is an actor: the parse and the queries run on the concurrency pool, never on the main thread; the tree-sitter objects stay inside it. A document parses its whole text once per change and asks for the spans of the visible part only; a short text or a diff asks for all of it (`SyntaxHighlighter.spans(of:language:)`).
- Limit: texts above 1 Mi UTF-16 units (about 1 MB) are not parsed; the editor says why and shows the text plain. The tree's memory follows the code's density: the probe's PHP took 7–8 MB per MB, the app's denser measurement file about 60 MB for 1 MB (and 118 MB for 2 MB, which is why the limit is 1 Mi, not the 2 Mi first chosen). A document keeps its tree only while a view shows it (`SyntaxHighlighter.forget`); shown again, it is parsed again. Measured in the Release app (`Scripts/perf-files.sh`): a 1 MB PHP file shows its text in 74 ms and its first coloured page in 238 ms, the main thread stalls at most 36 ms while it opens.
- Tokens: the queries' capture names map to 15 tokens (`SyntaxToken`), each one IDE colour key; captures the IDE draws in the text colour (calls, class references, variables) get none. The colours are `DesignTokens` dynamic colours drawn as temporary attributes, so a theme switch recolours an open document without touching its text or highlighting it again.
- Not used: language injections (JavaScript inside HTML, HTML inside PHP, code inside Markdown fences), folding, the incremental parse (a change parses the text again; a debounce keeps typing fast), the `locals` and `tags` queries.

## Evidence

- `experiments/phase-06-syntax` (probe and `results/run-2.txt`), `validation/06-files-editor.md`.
- `AIDeskSyntaxTests`: every language produces its tokens on a fixture; a page gives the same spans as the whole text there; a text above the limit is not parsed; the highlighter never runs on the main thread. `FilesTests` (app): a theme switch redraws an open document in the dark colours with no new parse and no change of its text or undo history; a hidden document drops its tree and is parsed again when shown; a file above the limit says why it is plain.
- `Scripts/perf-files.sh` (Release, `validation/06-files-editor.md`): the opening times and the memory above.
- `Scripts/verify-dependencies.sh`: the 13 exact requirements, the same commits in both lock files, a clean resolve into an empty directory.
- Licences read in the checkouts: SwiftTreeSitter BSD 3-Clause, tree-sitter and every grammar MIT.

## Affected contracts

`app/Packages/AIDeskCore/Package.swift` (target `AIDeskSyntax`), `app/AIDesk.xcodeproj` (the app links it), both `Package.resolved`, `Scripts/verify-dependencies.sh`, `Scripts/lint.sh`, `DESIGN-SYSTEM.md` ("Editor and syntax"), `ARCHITECTURE.md`, `app/docs/BUILD.md`, `SOURCES.md`, phase 07 (the diff uses `SyntaxHighlighter`).

## Revision conditions

- A grammar or tree-sitter update: check the manifest still lists its scanner, run the syntax tests and the probe again; a query convention change shows in the per-language tests.
- Typing in a file near the limit feels slow: use the incremental parse (`InputEdit`) before raising the limit.
- The user wants more languages, injections (HTML in PHP) or a language-specific colour the open sources do not have (PhpStorm's own PHP keys).
- Swift 6 or SwiftPM stops building a grammar's C sources, or the binary size matters for distribution (phase 12).
