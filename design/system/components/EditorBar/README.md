The editor's path bar: the file's path, a chip only when the file is not simply editable, the native buttons and the ⋯ menu.

Swift: `EditorToolbar`, `FileTabRow`.

- `bar-height` 30 pt with a `separator` under it. Modes (phase 10, ADR-013): `editable` (the default: no chip, the file is saved as you type), `read-only` (info chip "Read-only" for the limited files — binary, above 10 MB, not UTF, unreadable — with the reason in its tooltip), `unsaved` (warning chip "Unsaved", only while save as you type is off), `diff` ("Changes · read-only").
- Buttons: none while save as you type is on; Save (prominent) while it is off; Open File in a diff. The ⋯ menu has Save Now, Revert to Opened Version…, Reload from Disk and Close File. Edit and Done are gone (phase 10).
