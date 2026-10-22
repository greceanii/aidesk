SF Symbols by name, the app's only icon set; the prototype draws stand-ins of the same names.

Swift: `Image(systemName:)` — SF Symbols.

- Use the symbol names of `AIDesk.Icon.names`; the app passes the same name to `Image(systemName:)`.
- Sizes: 10–12 pt in rows, chips and chevrons, 14–15 pt in buttons and the tree, 40 pt for an empty window (`empty-state-icon`).
- Colour comes from the text around the icon (`currentColor`): `text-primary` for buttons, `text-muted` in rows, `text-link` for folders, a feedback kind's text colour in a banner.
- An icon never says something alone: a button with only an icon has an accessible label, a status icon sits beside its words.
- No emoji, no brand marks.
