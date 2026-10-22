A list row: a lead (icon or dot), a title, a second line, an end (time) and a badge.

Swift: `ProjectRow`, `AttentionRow`, `RowBackground`.

- `row-height` 24 pt for one line; a second line grows it. The selection and hover are inset by `row-selection-inset` with `row-selection-radius`: `selection-active` focused, `selection-inactive` otherwise, `row-hover` under the pointer.
- The title `body` `text-primary`; the second line `secondary` `text-secondary` (`text-muted` on a selected row).
- Project rows: a folder or pin, "6 sessions · 3 running", the attention badge. Attention rows (the Attention island): the state dot with its ring, "lumen-shop · needs permission", the time.
- `dot` makes the lead a session's state dot with its unread ring (`unread` false hides the ring): the Attention section's rows.
- `busy` (a count or true) puts the working mark after the title: a `status-dot-size` dot in `status-brand` that pulses slowly (1.6 s) and stands still with Reduce Motion; its accessible label says "2 agents working".
