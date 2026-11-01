Reordering by drag (phase 16, F9 and F17). Dragging starts after 4 pt, so a click still selects.

Swift: `ReorderDrag`, `ReorderRows` in `Shell/ReorderDrag.swift`; the rules in `Reorder` of AIDeskCore.

- **A project row:** the row lifts under the pointer (`popup-background`, `popup-border`, `shadow-popup`), its place dims to 35%, a 2 pt `accent` line with a dot shows where it lands. It moves only within its own section (Pinned, a group, the rest); elsewhere there is no line and a drop puts it back.
- **A tab:** it lifts, and the others open a gap of `selection-active` where it lands; they slide in at most 150 ms, with Reduce Motion they jump.
- The list and the tab row scroll at their edges. The keyboard: Move Up / Move Down (⇧⌥⌘↑ ↓), Move Tab Left / Right (⇧⌥⌘[ ]); VoiceOver has the same actions on a row.
