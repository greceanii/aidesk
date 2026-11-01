The one row of a project's session tabs: the back arrow, the tabs, "+" (⌘T) right after the last tab (phase 11.8, as in PhpStorm), then at the right edge the forward arrow and "All N" (⌘E).

Swift: `TabStrip`, `ScrollArrow`, `AllSessionsButton`.

- `tab-row-height` 36 pt, a `separator` line under it; the row never wraps, arrows and horizontal scroll reach the rest, "All N" is always there.
- In a split the left island keeps the row; the second pane has its session picker in the pane header.
- Tabs are reordered by drag, per project (phase 16, card `DragReorder`; Move Tab Left / Right ⇧⌥⌘[ ]). "All N" keeps its own sort.
