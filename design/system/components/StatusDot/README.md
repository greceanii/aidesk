A session's state: a filled dot for what the agent reported (a hook or a terminal signal), a ring for what only the process says, and an outer ring when the session needs the user.

Swift: `StatusDot`, `SessionIndicator.color`; the activity ring `ActivityRing`.

| State | Dot | Token |
|---|---|---|
| `working` | filled | `status-brand` |
| `waiting` | filled | `status-warning` |
| `finished` | filled | `status-success` |
| `turnFailed` | filled | `status-error` |
| `idle` | filled | `status-neutral` |
| `running` | ring | `status-neutral` |
| `launchFailed` | ring | `status-error` |
| `ended` | ring | `text-disabled` |

- 7 pt dot in a 13 pt frame (`status-dot-size`, `status-dot-frame`); the unread ring is 1.5 pt (`stroke-attention`) so a tab does not move when it appears.
- The words of the state are always beside it or in the accessible value; an unknown state is the `running` ring, never an alarm colour.
