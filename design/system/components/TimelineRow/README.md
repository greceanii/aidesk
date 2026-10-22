A row of the Timeline tab: the category's symbol, the title, a detail, "source · reliability" and the time with seconds.

Swift: `TimelineRow`, `TimelineStyle`.

| Category | Symbol | Token |
|---|---|---|
| session, run, output, other | plus.square, play.circle, text.alignleft, info.circle | `text-muted` |
| input, history, resume, reattach | return, clock.arrow.circlepath, arrow.uturn.forward.circle, link | `text-link` |
| task | flag | `status-brand` |
| agent | bubble.left | `status-neutral` |
| attention | bell | `status-warning` |
| note | note.text | `text-primary` |

- All `secondary`; a warning (a late report, a date before the row above) with `exclamationmark.triangle` in `text-warning`. The title always names the event.
