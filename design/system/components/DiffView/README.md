The unified diff of one change: old and new line numbers, the added and removed rows, the hunk row.

Swift: `DiffTextView`, `DiffNSTextView`, `DiffGutter`.

- Removed rows `diff-deleted-background`, added rows `diff-inserted-background`, the `@@` row `diff-separator-background`; the numbers of a block that removes and adds use `diff-modified-background`.
- The text is the editor's (`editor-foreground` and the file's syntax colours); the numbers of changed rows are `editor-line-number-current`.
