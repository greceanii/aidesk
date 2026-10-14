# Phase 03 — Projects, horizontal tabs, popup and two terminals

Effort: 2–3 days. Status — `../STATUS.md`. General workflow — `../START-HERE.md`.

## Goal

Turn the working runtime into a convenient shell for many projects and sessions.

## Dependencies

Hard: 02.

## Questions for the user before starting

1. Hotkeys: confirm or adjust the proposed table in `UX.md` ("Hotkeys").
2. Close / archive / stop policy: confirm the proposal in `UX.md` ("Closing, archiving, stopping").

## Inputs

- [PRODUCT.md](../PRODUCT.md)
- [UX.md](../UX.md)
- [ARCHITECTURE.md](../ARCHITECTURE.md)
- [TESTING.md](../TESTING.md)
- [prototypes/README.md](../prototypes/README.md)

## Steps

- **03.1** Project sidebar: add / open, name, path, favorite / group. Metadata uses an in-memory store contract for now (persistence — phase 05).
- **03.2** A horizontal tab row of the selected project; do not wrap to a second row and do not make a vertical session pane.
- **03.3** Arrows / scroll and a permanent "All N" button; the active session from the popup becomes a visible tab.
- **03.4** A popup with a virtualized list, search by metadata, status and time with an exact tooltip; filters do not close the popup.
- **03.5** Keyboard navigation, Escape, click outside, focus restoration and accessibility identifiers.
- **03.6** Hotkeys per the agreed `UX.md` table; Ctrl and Option combinations stay with the terminal.
- **03.7** Remember the active session per ProjectID; switching projects does not touch the runtimes of other projects.
- **03.8** Creating / renaming / closing a tab / archiving / stopping per the agreed `UX.md` policy; closing a tab does not stop the process.
- **03.9** Split of two independent sessions with separate focus / cwd; rule out double ownership of one NSView.
- **03.10** Panel sizes / hiding and the minimum window size; light / dark and long names.
- **03.11** Room for a status in the tab, the popup row and the project (the value comes only from the runtime for now: running / exited / unknown); agent statuses — phase 04.

## Checks

- 24+ tabs: one row, the popup shows everything, search, selecting #20, the active one is visible.
- Escape / outside / focus, a filter does not close the popup; a UI test by accessibility IDs.
- Project A → B → A: SessionID / RunID / input are kept, not a single extra CLI start.
- Split: input / resize / selection of each side are independent; 1000 fake metadata records do not create 1000 renderers.
- App hotkeys do not intercept Ctrl / Option terminal input.

## Outputs

- A native shell following the latest mockup
- UI tests of tabs / popup / focus / split / hotkeys
- An agreed hotkey table and close policy in `UX.md`
- `validation/03-projects-tabs.md`, snapshots and the handoff

## Completion criteria

- [ ] The terminals of all projects are available in one window without PhpStorm.
- [ ] Distant sessions are reachable and the selected tab is visible.
- [ ] Switching between projects keeps the processes and the input.
- [ ] The hotkeys and the close policy are agreed with the user and implemented.
- [ ] The desktop layout does not overlap elements at the accepted minimum window size.

Related criteria: A04–A09.

## Out of scope

- A mobile layout, turning the terminal into a custom chat.
- Agent statuses and notifications (phase 04), saving data between restarts (phase 05).
