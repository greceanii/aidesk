The Attention island: the bottom island of the left column, listing the sessions of every project that need the user.

Swift: `AttentionIsland`, rows `AttentionRow`; `LeftColumn` stacks it under the projects island.

- Height `attention-island-height` 200 by default, under the projects island; the `island-gap` between them resizes it. Its list scrolls; the header stays.
- A session is listed when it waits for permission or an answer, finished, failed, sent a terminal signal or was marked; oldest first. The header shows the count.
- A row is a `ListRow` with the session's `StatusDot` and its unread ring, the session's title, "lumen-shop · needs permission" (the project and the reason, else the state's words; a session in a worktree names it: "lumen-shop › fix-cart · needs permission") and the time.
- With nothing to show it says "No session needs you" in one line and keeps its height, so the column does not jump.
- The consumer provides the sessions in order; opening a row selects that session and clears its unread ring.
