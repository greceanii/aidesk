# Phase workflow

This is the only place with the general rules for starting, running and finishing a phase. The `phases/NN-*.md` files contain only what applies to a particular phase.

## Launch

- Claude Code: open `/Users/macbook/Sites/aidesk` and run `/phase NN` (for example `/phase 00`). Without a number the command proposes the next phase from `STATUS.md`.
- Codex and other agents: paste the text of `prompts/RUN-PHASE.txt`, replacing `NN` with the phase number.

## Mandatory reading

1. `AGENTS.md`, `STATUS.md`, `PRODUCT.md`, `ROADMAP.md`, `decisions/INDEX.md` and the accepted ADRs in `decisions/`.
2. `phases/NN-*.md` of the selected phase and the inputs it lists.
3. `handoffs/` of its hard dependencies and `handoffs/NN-*.md` if the phase has already been started.
4. The instructions inside `app/` (`app/AGENTS.md`, `app/docs/BUILD.md`) after phase 01.
5. For every phase that adds or changes UI: `DESIGN-SYSTEM.md` (the engineering contract: token names in Swift, layout, terminal, native controls), `design/system/README.md` (the brand book) and the matching boards of `design/prototype/`. Colours, sizes and fonts come only from `design/system/tokens.json` through `DesignTokens` (ADR-012). A phase that changes a value changes `tokens.json` and `DesignTokens` in one commit and publishes the design system artifact again (`design/README.md`, "Publishing"); a new screen gets its board in the prototype, published the same way.

Do not reconstruct decisions from conversation memory. Sources of truth: user requirements → accepted ADRs → current code and check results → plan. The mockup defines behaviour and layout but does not prove that features are implemented.

## Starting a phase

1. Make sure the phase is TODO or IN_PROGRESS and all its **hard dependencies** are DONE (`STATUS.md`). The recommended order is the default; deviating from it is allowed when the hard dependencies are met, with the reason recorded in `STATUS.md`.
2. Check `git status` and the last commit in the repository root. Preserve other people's changes; do not mix them into your commits.
3. If the phase has a "Questions for the user before starting" section, ask them in one message. Continue independent work while waiting for the answer.
4. Update the phase row in `STATUS.md` to IN_PROGRESS. Create `handoffs/NN-name.md` from the template: a table of steps `NN.1…NN.k` with status TODO.
5. Work on one phase and its necessary integration. Do not start the next phases because context is left over.

## During work

- Make small verifiable changes and commit them as you go (`git add` by path). Real CLIs run only in test directories created for that purpose.
- After each step update its row in the handoff: status, commit, evidence. Resuming starts from the first step that is not DONE.
- If a decision changes the architecture / a contract, create an ADR from `decisions/TEMPLATE.md` and update the affected documents.
- A test result without an actual run is not a PASS. If a tool is unavailable, record NOT_RUN and the reason. Do not replace a failed test with a screenshot.
- Exact commands depend on the actual scheme and environment and are kept in the report. Work with test paths, not with the user's production projects.
- A new user request takes priority; record the change of scope.
- Ask the user once about a required missing choice. Make routine reversible technical decisions yourself and record the rationale.

## End of a phase or of a session

1. Check the completion criteria in the phase file and the related rows of `ACCEPTANCE.md`.
2. Starting with phase 02, run perf-smoke (`PERFORMANCE.md`, P-S) and add a row to `validation/perf-smoke.md`. Analyse a regression beyond the threshold of `PERFORMANCE.md` (20%; since phase 09 on the footprint, the CPU and the switch p95 with at least two frames) against the previous row of the same profile before DONE.
3. Run `swift format lint`, the build and the phase tests. Review your own diff of the whole phase (`git diff <phase start>..HEAD`) for unneeded changes, secrets and debug code.
4. Save the exact commands, versions and results in `validation/NN-name.md`; large traces go to `validation/NN-name/raw/` (not in Git, see `.gitignore`), a summary goes to Git.
5. Update `handoffs/NN-name.md`: step table, commit, launch commands, known issues, actual effort (sessions / days) and the next concrete step.
6. Update `STATUS.md`. DONE is allowed only when acceptance is met. For incomplete work leave IN_PROGRESS; for an external obstacle use BLOCKED with the exact reason. In `ACCEPTANCE.md` mark only the rows that were actually checked.
7. Make the final phase commit: code, validation, handoff, STATUS, ACCEPTANCE, ADR — together. Message: `Phase NN: <result>`. No push; the one exception, the working branch of a Windows phase, is `AGENTS.md` rule 13.
8. In the reply to the user state the result, the checks, the limitations, the report path and the next ready phase. Do not start the next phase automatically.

## Resuming an interrupted phase

Start the same phase again. The agent first reads the handoff, compares the step table with `git log` and the files, then continues from the first unfinished step. Do not re-implement a DONE phase; a new task can be a check or a separate change of scope.

## If a phase cannot start

Do not mark the previous phase DONE just to move forward. Describe the missing artifact or check, fix a reversible problem within the allowed work, or record the blocker. A workaround that changes a contract requires an ADR and an update of the dependencies in `STATUS.md` / `ROADMAP.md`.
