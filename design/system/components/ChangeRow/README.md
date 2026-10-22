A row of the Changes tab: the status letter and the name in the file status colour, the folder, a rename's old name.

Swift: `ChangeRow`, `ChangesHeader`; grouped by directory `ChangeTree`, `ChangeFolderRow`, the View Options menu `ViewOptionsButton`, the choice per project `ChangesGrouping`.

| Kind | Letter | Token |
|---|---|---|
| added, copied | A, C | `file-status-added` |
| modified, type change | M, T | `file-status-modified` |
| deleted | D | `file-status-deleted` |
| renamed | R | `file-status-renamed` |
| untracked | ? | `file-status-untracked` |
| conflict | U | `file-status-conflict` |

- **Group By Directory.** The Changes tab's toolbar has a view options button (`IconButton` `eye` with its menu chevron) opening a `Menu` with the section "Group By" and the checkbox item Directory. Off (the default): each group is a flat list and every row names its folder in `text-secondary`. On: inside each group the files sit in a folder tree of `TreeRow` folders (chevron, `folder` in `text-link`, foldable); a chain of folders with one child each is one node ("src/Orders"); folders come first, then the files at that level; a row then leaves out its folder and is indented by `tree-indent` a level (`depth`). The button shows `on` (`accent`) while grouping is on. The choice is kept per project.
- No shortcut on the item: ⌃P is the previous-command key in the shell and in Claude Code, so AIDesk does not take it.
- The letter and the accessible value say the status in words too. Groups: Conflicts, Staged, Changes, Untracked with their counts (`SectionHeader`).
