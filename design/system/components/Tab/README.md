A session tab: state dot, agent mark, title; a pill with a 1 pt border when selected.

Swift: `TabButton`, `TabShape`; file tabs `FileTab`.

- Props: `agent` (`shell` `$`, `claude` `✳`, `codex` `›`), `title`, `state`, `unread`, `selected`, `inactive` (window not key), `hover`, `inSecondPane`.
- `tab-height` 28 pt, `tab-radius`, 96–190 pt wide, `tab-spacing` around it. Selected: `tab-selected-background` with `tab-selected-border` (inactive colours when the window is not key); unselected: no fill, the title at `tab-unselected-title` opacity; hover `tab-hover-background`.
- File tabs (editor) use the same pill with `dirty` (an `accent` dot for unsaved changes) instead of a state dot, and a close mark.
- The accessible value says the agent, the state and "needs attention".
