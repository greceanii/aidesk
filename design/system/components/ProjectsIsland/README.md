The projects island: the top island of the left column, with search, pinned projects, groups, the other projects and Add Project.

Swift: `ProjectSidebar`, rows `ProjectRow`.

- Takes the left column's width (`sidebar-width` 240) and every height above the Attention island; the `island-gap` between them resizes both.
- Order: `SearchButton` (⌘K), Pinned, the groups (each folds with its chevron and shows its count), Projects. Only the list scrolls; search stays on top and Add Project… stays at the bottom under a `separator` line.
- A row is a `ListRow`: `folder` (a pinned one `pin.fill`), the name, "6 sessions · 3 running", the project's `AttentionBadge` when its sessions need the user.
- **Work under way.** While an agent is working in any session of a project (state `working`), its row shows the activity ring after the name: a 10 pt ring in `status-brand` with a gap, turning once in 0.9 s; with Reduce Motion it is the still `working` dot. It goes the moment no session works. The ring only repeats what the second line says ("3 running"), and its accessible label is "Agents working". With worktrees, the project's row has it when any of them works, and each main folder or worktree row has its own.
- **Worktrees.** When worktrees of a project were made from AIDesk, its row gets a `disclosure` chevron and, open, a tree one `tree-indent` deeper: the main folder first (`folder`, its branch, "4 sessions · 2 running"), then each worktree (`arrow.triangle.branch`, its branch, its own sessions and `AttentionBadge`). The project's row then carries the totals; its badge shows only while folded, so nothing is counted twice. A worktree whose folder is gone keeps its row with "folder not found". Selecting a worktree row shows its sessions.
- A project whose folder is gone keeps its row: `folder.badge.questionmark` and "folder not found"; nothing is recreated.
- The consumer provides the projects and their counts; the island does not sort them.
