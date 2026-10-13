# Running phases in new sessions

One assignment for all phases — only the number differs.

- **Claude Code:** open `/Users/macbook/Sites/aidesk`, run `/phase NN` (`.claude/commands/phase.md`). Without a number the command proposes the next phase from `STATUS.md`.
- **Codex and other agents:** copy the whole text of [RUN-PHASE.txt](RUN-PHASE.txt), replace `NN` with the phase number and send it to a new session.

The list of phases and their dependencies is in [STATUS.md](../STATUS.md) and [ROADMAP.md](../ROADMAP.md).

If a phase was interrupted, start it again: the agent continues from the step table in `handoffs/`. If it is DONE, a new session confirms the state instead of repeating the implementation. User acceptance and external access are not considered granted because time has passed.

Changes to the general workflow go into `START-HERE.md`, not into the assignment text.
