A state message on a feedback colour: what happened, what it means, what to do.

Swift: `FeedbackBanner`, `RunBanner`, `ProblemBanner`, `AttentionBanner`, `EditorBanners`, `DiffNotice`.

- `kind`: `info` (history, a read-only file, a binary file), `warning` (waiting for permission, a lacking recording, a conflict, a limit), `error` (a failed save, a store problem, a Git failure), `success`.
- The title in `secondary-strong`, the facts in `secondary` `text-muted`, the icon in the kind's text colour; actions are native small buttons, the main one prominent.
- `compact` is the one-line form of the top bar's attention banner, with Open.
- Words carry the meaning; colour only repeats it.
- Phase 10: the editor's recovered draft (info, or warning when the file changed since) with Restore Changes / Discard, and "Not saved" (error) with Try Again / Dismiss.
