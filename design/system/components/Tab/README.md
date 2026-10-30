A session tab: state dot, agent mark, title, close mark; a pill with a 1 pt border when selected.

Swift: `TabButton`, `TabShape`; file tabs `FileTab`.

- Props: `agent` (`shell` `$`, `claude` `✳`, `codex` `›`), `title`, `state`, `unread`, `selected`, `inactive` (window not key), `hover`, `inSecondPane`.
- `tab-height` 28 pt, `tab-radius`, 96–190 pt wide, `tab-spacing` around it. Selected: `tab-selected-background` with `tab-selected-border` (inactive colours when the window is not key); unselected: no fill, the title at `tab-unselected-title` opacity; hover `tab-hover-background`.
- `closable` (phase 11.8, the user after the first beta day, PhpStorm's tabs): every session tab ends with a close mark, `xmark` in a 16 pt circle, `text-secondary` (`text-muted` on the selected tab), `tab-hover-background` under the pointer; "Close Session (⌘W)". It asks for a running session (`Dialog` "Close “<title>”?", Close / Cancel), stops it and moves it to History.
- File tabs (editor) use the same pill with `dirty` (an `accent` dot for unsaved changes) instead of a state dot, and a close mark.
- The accessible value says the agent, the state and "needs attention".
