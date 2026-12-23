# Mockups and images

## Current variant

`agent-desk-tabs-standalone.html` — the browser-openable version of the latest mockup.

- Projects on the left, the terminal in the centre, the tree on the right.
- Sessions as horizontal tabs in one row.
- The "All 24" button: a popup with search, filters, statuses and last activity.
- Selecting a distant session makes its tab visible.
- Hovering shows details and the exact date.
- An example of viewing / editing a file, Git diff, split and a 30-second demo.

The data and terminals are demo ones. No CLI runs, no real files are edited. This is a behaviour reference, not a ready frontend of the native app. The native app will store timestamps separately from the PTY, even though the mockup places them inside the terminal area.

## Screenshots

| File | State |
|---|---|
| `screenshots/main.png` | Terminal, horizontal tabs, tree |
| `screenshots/sessions-popup.png` | The list of all sessions is open |
| `screenshots/dark.png` | Dark theme with the session list |

The screenshots were regenerated on 2026-10-13 from the English mockup (phase 13), viewport 1056×1200.

## Variant history

| Source | Purpose |
|---|---|
| `source/agent-desk.html` | Initial concept for a small number of projects |
| `source/agent-desk-scale.html` | More projects and sessions |
| `source/agent-desk-editor.html` | Exploring the tree and the editor |
| `source/agent-desk-desktop.html` | Terminal by default, dates, tree and split; a vertical session list |
| `source/agent-desk-tabs.html` | The latest version, horizontal tabs; the source of the current standalone |

The sources are inline HTML fragments, not full HTML documents. The latest standalone contains a preview shell for the browser. For native development take the requirements and the layout; do not embed this HTML as the main UI.

## Preview dependency

The HTML uses auxiliary resources from an external CDN. Without a network some shell elements / icons may be missing; the PNGs remain available. This is a limitation of the mockup, not of the future app.

## Original workflow

`../references/phpstorm-workflow.jpg` — an example of PhpStorm windows sent by the user. The content was used only as local context; the image is not part of this repository.
