An island: an opaque work area on `island-background` with `island-radius`, lying on the window frame.

Swift: `View.island()`, `ResizeGap`, `IslandLayout`.

- Projects, Attention (under the projects in the left column: sessions that need input, finished or failed; "No session needs you" when empty), the workspace, the side panel and the editor are islands. `island-gap` (6 pt) separates them from each other and from the window's edge; the gap is the resize handle (resize pointer, no divider line).
- No border and no shadow: the frame's colour separates islands.
- Islands stacked in one column (projects over Attention, the editor over the terminals) are separated by the same gap, which resizes them vertically.
- Split: two workspace islands side by side.
