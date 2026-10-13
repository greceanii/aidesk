# Phase 13 — Translate the project to English

Effort: 1–2 days (about 19,600 Russian words in 61 tracked files on 2026-10-13; the amount grows with every phase that is completed first). Status — `../STATUS.md`. General workflow — `../START-HERE.md`.

## Goal

Every project material — plan, agent instructions, ADRs, handoffs, validation reports, prompts, code comments, script messages and the HTML mockup — is in English. After this phase nothing new is written in Russian (`AGENTS.md`, rule 2).

## Dependencies

Hard: none. Recommended order (user decision 2026-10-13): right after 00, before 01, while the amount of text is smallest.

## Questions for the user before starting

1. Chat language: do agents keep replying to the user in the user's language (Russian), with only files in English? Proposal: yes.
2. Mockup and future UI: translate the mockup UI strings and demo data to English; is a Russian UI localization needed later? Proposal: English UI strings now, localization as a separate later decision.
3. Closed reports (phase 00 handoff and validation): translate in full or keep with an English summary? Proposal: translate in full, so search and references work in one language.

## Inputs

- `AGENTS.md` (rule 2), `START-HERE.md`, `CLAUDE.md`, `prompts/`, `.claude/commands/phase.md`
- All root documents, `phases/`, `handoffs/`, `decisions/`, `validation/`, `prototypes/`, `experiments/`

## Steps

- **13.1** Inventory: list tracked files containing Cyrillic with a script and classify each as *translate* or *keep*. Keep only test data that checks Cyrillic / Unicode input (`experiments/phase-00/fixtures/unicode.txt`, the `кадр 1.png` drop path and the Russian sample strings in `experiments/phase-00/tests/`). Record the exception list in the validation report.
- **13.2** Glossary of recurring terms (session, run, attention queue, launch profile, provider resume, conditional GO, etc.) so every file uses the same English words. IDs (R01, A01, Q01, ADR-NNN, step IDs NN.k), statuses (TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED / DEFERRED / NOT_RUN / PASS / FAIL) and file names stay unchanged.
- **13.3** Agent instructions first: `AGENTS.md`, `CLAUDE.md`, `START-HERE.md`, `prompts/README.md`, `prompts/RUN-PHASE.txt`, `.claude/commands/phase.md`.
- **13.4** Root documents: `README.md`, `STATUS.md`, `PRODUCT.md`, `ROADMAP.md`, `ARCHITECTURE.md`, `DATA-MODEL.md`, `CLI-INTEGRATION.md`, `UX.md`, `PERFORMANCE.md`, `TESTING.md`, `RISKS.md`, `ACCEPTANCE.md`, `SOURCES.md`.
- **13.5** `phases/00–13`, `handoffs/` (template and reports), `decisions/` (template, index, ADRs), `validation/` (template, protocols, `perf-smoke.md`, `BUNDLE-CHECK.md`, `prototype-checks.md`, messages of `validate_bundle.py`).
- **13.6** Mockup: `prototypes/*.html` and `prototypes/source/*.html` (UI strings and demo data), `prototypes/README.md`. Screenshots in `prototypes/screenshots/` are regenerated or marked as showing the earlier Russian UI — per the answer to question 2.
- **13.7** Code and scripts: comments and messages in `experiments/phase-00/` and comments in `.gitignore`, except the test data from 13.1.
- **13.8** Links: translated headings change Markdown anchors; fix every relative link and anchor, and section references such as "§ 00.7".
- **13.9** Verification (below), `STATUS.md`, handoff, commit.

## Checks

- Cyrillic scan of `git ls-files`: only files and lines from the exception list remain.
- Per file, the sets of IDs, versions, commands, paths, URLs and numbers are identical before and after translation (script compares extracted tokens).
- Relative Markdown links and anchors resolve (script).
- The phase 00 spike still builds, `swift format lint` is clean, `tests/test_runtime.py` passes (scripts and comments were touched).
- The mockup opens in a browser without console errors.

## Outputs

- Translated files; updated language rule in `AGENTS.md`
- `validation/13-english-translation.md`: inventory, exception list, glossary, check results
- `handoffs/13-english-translation.md`

## Completion criteria

- [ ] Answers to questions 1–3 recorded.
- [ ] Cyrillic remains only in the agreed exceptions.
- [ ] IDs, versions, commands, paths, URLs and numbers match the originals.
- [ ] Links and anchors work.
- [ ] Agent instructions state English-only writing; the next phases follow it.
- [ ] Spike builds and lint is clean.

## Out of scope

- App localization (ru / en) beyond the decision in question 2.
- Rewriting content or changing decisions: translation only; a factual error found on the way is reported, not silently fixed.
- Git history: commit messages and past commits are not rewritten.
- Translating external sources.
