# Earlier checks of the HTML mockup

Date: 2026-10-09. Object: `agent-desk-tabs.html`, the browser standalone; this is not the Swift app.

The checks were run with Playwright in Google Chrome on macOS. Snapshot viewport: 1056×1200; the usable width of the mockup is about 1024. The result of the corresponding run: PASS without JavaScript page errors.

Confirmed:

- 288 demo sessions; the vertical session panel is hidden.
- Horizontal tabs in one row; a part of the 24 is shown.
- All 24 rows in the popup, Codex search and the history filter.
- Selecting session #20 closes the popup and shows the active tab.
- Arrows browse the neighbouring tabs.
- Escape and an outside click close the popup.
- After switching to another project, the last session is kept.
- The full date and the agent in the tab tooltip.
- The tree on the right; a file is readonly by default, the edit button enables input.
- Two demo terminals, the tree returns after split.
- Tabs are hidden in the project catalogue and come back when a project is opened.
- The light and dark themes were inspected visually.

During the check, closing of the popup on a filter change was fixed: the outside click is checked before its DOM is redrawn.

These results describe the behaviour of the mock UI. They do not prove CLI compatibility, resource savings, process preservation, the safety of file operations or that the statuses are implemented. Native checks start with phase 00.
