A custom popup panel: "All N" (⌘E) and ⌘K.

Swift: `IslandPopupChrome`, `SessionListPopup`, `PopupSearchField`, `FilterButton`, `ColumnHeader`.

- `popup-background`, a 1 pt `popup-border`, `popup-radius`, the system shadow (`shadow-popup` in the prototype), no arrow.
- Head: a native search field and the All / Open / History filters with their counts; then the column header (`secondary`, `text-secondary`) and `SessionRow`s.
- Escape and a click outside close it; ↑ / ↓ move the highlighted row, Return opens it.
