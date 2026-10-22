The terminal: SF Mono at the user's size (12 by default, the `terminal` style) in the island, in the theme's palette.

Swift: `TerminalHostView`, `TerminalContainerView`, `TerminalPalette`; the font size `TerminalFontSetting`.

- `terminal-background` equals the island, `terminal-foreground` the default text (≥ 7:1), `terminal-cursor`, `terminal-selection` with the selected text in `terminal-foreground`; ANSI 0–15 are `ansi-0` … `ansi-15` (the IDE's Reworked terminal). 256-colour and truecolor output is the program's own.
- A theme switch installs the new palette in every live terminal and notifies programs that asked (`CSI ? 2031 h`); nothing restarts.
- Lines are arrays of segments `{ t, c }` where `c` is `t0`–`t15` (text) or `b0`–`b15` (background); `{ bg: 'diff-inserted-background' }` paints a whole line.
- **Font size.** View → Bigger (⌘+), Smaller (⌘−), Actual Size (⌘0), and Settings → Terminal → Font size (a stepper, "12 pt"). From `terminal-font-size-min` 10 to `terminal-font-size-max` 20 in 1 pt steps; the line height is the size × 1.25, rounded (12/15, 13/16, 16/20). Bigger and Smaller are off at the ends.
- The size is one for every terminal and is kept across launches; a change applies to all live terminals at once, which reflow and send their programs the new size (`SIGWINCH`). Nothing restarts. The UI, the editor and the diff keep their own sizes.
