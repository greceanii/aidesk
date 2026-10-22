A row of the Changes tab: the status letter and the name in the file status colour, the folder, a rename's old name.

Swift: `ChangeRow`, `ChangesHeader`.

| Kind | Letter | Token |
|---|---|---|
| added, copied | A, C | `file-status-added` |
| modified, type change | M, T | `file-status-modified` |
| deleted | D | `file-status-deleted` |
| renamed | R | `file-status-renamed` |
| untracked | ? | `file-status-untracked` |
| conflict | U | `file-status-conflict` |

- The letter and the accessible value say the status in words too. Groups: Conflicts, Staged, Changes, Untracked with their counts (`SectionHeader`).
