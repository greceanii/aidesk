# Phase 06 syntax highlighting probe

A throwaway experiment for ADR-011 (`decisions/ADR-011-syntax-highlighting.md`): compares tree-sitter (SwiftTreeSitter 0.25.0, tree-sitter 0.25.10 and the grammars the app pins) with highlight.js in JavaScriptCore (Highlightr 2.3.0) on generated files of 100 KB, 1 MB and 5 MB per language, in a Release build. The app does not depend on this package.

```sh
cd experiments/phase-06-syntax
swift build -c release
.build/release/SyntaxProbe 100,1024,5120
```

The output of the run on 2026-10-16 (Apple M2 Pro, macOS 15.7.4, Swift 6.2.4) is `results/run-2.txt`; the summary is in ADR-011 and `validation/06-files-editor.md`. The generated YAML sample has an error the grammar stops at above 1 MB (the "errors" column), so its 5 MB row measures less text than it says. `results/run-1.txt` is the first run, without an autorelease pool per file (its memory column grows with every file).

The probe ran with `tree-sitter-swift` 0.7.4-with-generated-files (2026-10-04); the app pins 0.7.3-with-generated-files (2026-06-01), the newest release older than two weeks on 2026-10-16. Every other version is the one the app pins.
