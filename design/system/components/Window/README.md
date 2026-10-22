The main window: the frame (`window-background`) holding the top bar, the islands and the status bar.

Swift: `WindowChrome`, `MainWindowView`.

- Children: `TopBar`, a `div.ad-window-body` with the islands, `StatusBar`.
- `theme` sets `data-theme` (`light` or `dark`); `inactive` draws the window as not key (the selected tab and rows take their inactive colours, the window controls grey).
- Minimum size 1000 × 680 (`window-min-width`, `window-min-height`).
- The app draws the frame itself under a transparent title bar; the window controls sit in the top bar.
