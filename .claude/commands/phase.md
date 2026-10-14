---
description: Run an AIDesk plan phase according to START-HERE.md
argument-hint: "<NN — phase number, for example 03>"
---

Run phase `$ARGUMENTS` of the AIDesk development.

If no number is given, take from `STATUS.md` the first phase in IN_PROGRESS, otherwise the first TODO phase whose hard dependencies are met; name it to the user and wait for confirmation.

Repository: `/Users/macbook/Sites/aidesk` (the plan in the root, app code in `app/`, experiments in `experiments/`).

Follow `START-HERE.md` strictly: mandatory reading, hard dependency check, questions for the user from the phase file, handoff with the step table, checks, perf-smoke, report and final commit. If `handoffs/` already contains a report of this phase, first compare it with `git log` and the files and continue from the first unfinished step.

You must carry out the implementation / experiment and the checks of exactly this phase, not write yet another general plan. Work only in this repository and in fixture directories created for tests. Do not start subagents or parallel phases without a separate request. Do not push, publish, do destructive cleanup, change the global CLI configuration, run mass paid AI tasks or install a helper silently.

Mark DONE only by the phase criteria; on interruption leave a clear checkpoint in the handoff. In the reply briefly state the result, what was checked, the limitations, the report path and the next ready phase. Write all files in English; reply to the user in the user's language.
