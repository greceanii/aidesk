The Usage island (phase 16, F12): layout F, the user's choice of 2026-10-30, with the agents' logos, blue bars and N1 for nothing yet. It sits under the side panel and hides with it.

Swift: `UsageIsland`, its column `SideColumn`, the values `UsageBoard` and `ProviderUsage`.

- **A provider:** its logo and name; two tiles, 5 hours and Week: the window's name, the % in `usage-figure`, a bar of `usage-bar-height`, the reset as "17:40 · 3 h 18 min". Under them the source: "Reported 14:21:08 · Checkout totals", after an hour "Reported 3 h ago · Checkout totals, closed". The tile's tooltip has the full moment and the session.
- **The colour only repeats the words:** `status-brand`, `status-warning` and the word "high" from 80%, `status-error` and "critical" from 95%, "limit" at 100%.
- **What it does not know it says:** a window with no report is a dash, never 0%; a reset that passed with no report since dims the old % (`text-secondary`, a `text-disabled` bar) and says "Was reset 12:30"; nothing yet is N1, one sentence for each provider; hooks off for a provider says so.
- **The chevron** in its `bar-height` header folds it to one line: the higher % per agent with its colour and word. The gap above it resizes it (`usage-island-height` by default, at least 72 pt); it scrolls inside. Height and fold are kept with the window's layout; the values are not stored: "nothing yet" is true after a launch.
- It changes only when a CLI reports; while a report is shown its words about time follow the minute.
