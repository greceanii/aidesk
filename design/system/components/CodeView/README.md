The editor's text: SF Mono 13 (`editor`) on `editor-background` with line numbers (`line-number`) and the syntax colours.

Swift: `CodeTextView`, `EditorTextView`, `LineNumberRuler`.

- Segments `{ t, c }` with `c` one of the syntax kinds (`keyword`, `string`, `escape`, `number`, `comment`, `doc-comment`, `function`, `constant`, `property`, `metadata`, `tag`, `attribute`, `entity`, `heading`, `link`).
- The insertion point's line is `editor-caret-row` while editing; its number `editor-line-number-current`; selected text `editor-selection` keeps its colours.
- A file above 1 MB is shown plain; the status line says why.
