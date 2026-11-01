Hide Until… (phase 16, F10): the times as in Slack, the user's decision of 2026-10-30. Only the row hides: its sessions keep running, and a waiting agent still reaches the Attention island and the notifications.

Swift: `HideUntilChoice`, `HideUntilText` in AIDeskCore; `AppModel+HideUntil`; the sheet `HideUntilSheet`.

- **The submenu** is native: 30 Minutes, 1 Hour, 3 Hours, Tomorrow 9:00, Monday 9:00, Custom…; on a row hidden until a time its first line says until when, and Show Now comes first.
- **A hidden row** is in the folded Hidden group; its second line says until when, its tooltip the exact moment. At that moment it goes back to its place, with no notification.
- **Custom…** is a native sheet with date and time; a moment in the past keeps Hide off and says why.
