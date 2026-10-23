The editor's status line: language, encoding, line endings, lines, and whether the file is saved.

Swift: `EditorStatusLine`.

- `status-bar-height` with a `separator` above it, `secondary` `text-muted`, tabular figures. A diff shows "+N −M lines"; a large file "Highlighting off above 1 MB".
- The save state at the end (phase 10): "Saving…" while a write runs, "Saved 14:04:05" after it, "Not saved — the file changed on disk", "Not saved — No space left on device", "Not saved — recovered changes" in `text-warning`.
