The terminal: SF Mono 13 (`terminal`) in the island, in the theme's palette.

Swift: `TerminalHostView`, `TerminalContainerView`, `TerminalPalette`.

- `terminal-background` equals the island, `terminal-foreground` the default text (≥ 7:1), `terminal-cursor`, `terminal-selection` with the selected text in `terminal-foreground`; ANSI 0–15 are `ansi-0` … `ansi-15` (the IDE's Reworked terminal). 256-colour and truecolor output is the program's own.
- A theme switch installs the new palette in every live terminal and notifies programs that asked (`CSI ? 2031 h`); nothing restarts.
- Lines are arrays of segments `{ t, c }` where `c` is `t0`–`t15` (text) or `b0`–`b15` (background); `{ bg: 'diff-inserted-background' }` paints a whole line.
