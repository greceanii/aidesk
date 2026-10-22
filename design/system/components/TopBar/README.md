The window's top bar, where a title bar would be: window controls, the projects toggle, the shown project and workspace, the attention banner and the window's actions.

Swift: `TopBar`, `ProjectTitle`, `HeaderToggle`, `NewSessionMenu`, `AttentionBanner`.

- Props: `project`, `folder`, `branch`, `environment` (a worktree's chip, `info`), `missing` (the folder is gone), `attention` (`{ kind, text }`), `sidebar`, `split`, `sidePanel` (shown panels draw their toggle in `accent`), `fullScreen`.
- `top-bar-height` 40 pt on `window-background`, no border. Its empty part moves the window; a double click zooms it.
- The project name is `body-strong`; folder and branch are `secondary` in `text-muted`.
- The attention banner is the oldest session that needs the user and is not on screen, in its reason's feedback colours, with Open.
