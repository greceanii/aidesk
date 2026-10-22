The header of a terminal pane: the agent and session, its folder, its state in words, the session menu.

Swift: `PaneHeader`, `SecondaryPicker`, `AgentStateText`.

- `bar-height` 30 pt with a `separator` under it; the title `body-strong`, the folder `secondary` `text-muted`.
- The state: the dot and the words; with a confirmed task start, "working · 3m 12s", after it "task finished · took 3m 12s" (tabular figures); without a confirmed start, the state alone.
- Chips: History, Resumed. In a split the focused pane's header is `selection-active-muted` with a 2 pt `accent` line (`stroke-focus`).
- From a canvas (`x-import`): `chip` `{ kind, text }` and `picker-label` take the place of the `chips` and `picker` nodes.
