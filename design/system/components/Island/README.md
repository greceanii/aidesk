An island: an opaque work area on `island-background` with `island-radius`, lying on the window frame.

Swift: `View.island()`, `ResizeGap`, `IslandLayout`.

- Projects, the workspace, the side panel and the editor are islands. `island-gap` (6 pt) separates them from each other and from the window's edge; the gap is the resize handle (resize pointer, no divider line).
- No border and no shadow: the frame's colour separates islands.
- Split: two workspace islands side by side; the editor island sits above the terminals with the same gap.
