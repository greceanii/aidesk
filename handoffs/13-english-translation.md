# Phase 13 handoff — translate the project to English

Updated: 2026-10-14 (PR #2 review fixes)
Status: DONE
Phase file: [phases/13-english-translation.md](../phases/13-english-translation.md)
Phase start commit: 732256c
Last commit: the final "Phase 13: …" (see `git log`); intermediate 6b9846a, 5e7faf4, 46cca60, 772dbe1
Actual effort: sessions — 1, days — 1

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 13.1 | DONE | 5e7faf4; `validation/check_translation.py`; validation "Inventory", "Exception list" | 62 files, 19,594 Cyrillic words at 732256c; 3 files keep test data, 2 documents quote it |
| 13.2 | DONE | validation "Glossary" | English-only glossary; IDs, statuses, file names unchanged |
| 13.3 | DONE | 5e7faf4 | `AGENTS.md`, `CLAUDE.md`, `START-HERE.md`, `prompts/`, `.claude/commands/phase.md` |
| 13.4 | DONE | 5e7faf4 | 13 root documents |
| 13.5 | DONE | 46cca60 | Phases 00–12, handoffs, decisions, validation; validator: English sections, 14 phases, anchor check |
| 13.6 | DONE | 772dbe1 | 6 mockup files: 270 segments with one map, date locale `en-GB`; 3 screenshots regenerated |
| 13.7 | DONE | 772dbe1 | `experiments/phase-00/README.md`, `.gitignore`; no other Russian comments or messages in code |
| 13.8 | DONE | validation T03–T05 | Links, anchors, "§ 00.k" and quoted section names resolve |
| 13.9 | DONE | validation T01–T12; final commit | STATUS, ACCEPTANCE A34, this handoff |

## Environment

- Dirty files / changes by other authors: none (clean working tree at 732256c).
- macOS / CPU / RAM: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB.
- Xcode / Swift / SDK / scheme: Xcode 26.3 (17C529), Swift 6.2.4, `swift format` 6.2.3; phase 00 spike — SwiftPM.
- Engine / CLI versions: not used in this phase (no real CLI runs). Tools: Python 3.9.6, Node 25.2.1, Google Chrome 155.0.8059.40 via Chrome DevTools MCP.

## Implemented

- All tracked text is in English except the agreed Cyrillic test data (`validation/13-english-translation.md`, "Exception list").
- `AGENTS.md` rule 2 states English-only writing and points to the exception list; the launch assignment (`prompts/RUN-PHASE.txt`, `.claude/commands/phase.md`) repeats it.
- `validation/check_translation.py`: `scan` (Cyrillic left in `git ls-files`) and `tokens <base> [<other base>]` (IDs, numbers, versions, inline code, paths, URLs, link targets per file; code-like files may change only lines with Cyrillic, line for line, keeping the code around the text; deleted files fail). Two bases are merged first: the Russian originals are 732256c merged with main 01d023d.
- `validation/validate_bundle.py`: English phase sections, 14 phases, `#anchor` check for local links (GitHub anchors, fences skipped).
- Mockup: UI strings and demo data in English, dates via `en-GB`, screenshots regenerated at 1056×1200.

## Not implemented

- Nothing from the phase steps. Out of scope and left as is: Git history, raw data outside Git, binary images other than the mockup screenshots.
- Three stale statements found during translation and review are reported, not fixed (validation, "Factual issues found").

## Decisions

User answers to the phase questions (2026-10-13):

1. Chat language: agents keep replying to the user in the user's language (Russian); all files are written in English only.
2. UI language: English UI strings now (mockup included); a Russian UI localization is a separate later decision.
3. Closed phase 00 reports (handoff and validation): translate in full.

No ADR: the language rule is a user decision recorded in `AGENTS.md`, it does not change the architecture.

## Checks

Report: `validation/13-english-translation.md` (raw data `validation/13-english-translation/raw/`, outside Git).

- `python3 validation/check_translation.py scan` — PASS (6 kept lines, all exceptions).
- `python3 validation/check_translation.py tokens 732256c 01d023d` — PASS (58 files; intended changes listed in the script). The earlier `tokens 732256c` PASS predates the merge with main; after it that command fails on the PR #1 edits (validation, "PR #2 review fixes").
- Self-tests of both scripts: validation T04 and T13.
- `python3 validation/validate_bundle.py` — PASS (14 phases, links and anchors).
- Spike: `swift format lint -r Sources Package.swift` — 0 findings; debug build and a clean build — 0 warnings; `tests/test_runtime.py` — R01–R10 PASS.
- Mockup in Chrome: no console messages; popup, filter, session #20, permission request, 30 s demo — PASS.
- After merging `origin/main` (PR #1 review fixes) into `phase-13`: scan PASS, tokens vs `origin/main` consistent, validator PASS, spike `swift format lint --strict` 0 findings, clean build 0 warnings, R01–R12 PASS (validation, "Merge with origin/main").
- PR #2 review fixes (2026-10-14): checker gaps closed, the translated Claude auto-title corrected, the Cyrillic letter in a Swift comment written as U+0441, mockup widget-state schema bumped; re-run checks listed in validation, "PR #2 review fixes".
- perf-smoke: not applicable (`app/` and the perf-smoke script do not exist before phases 01–02).

## Running and manual checks

```sh
cd /Users/macbook/Sites/aidesk
python3 validation/check_translation.py scan
python3 validation/check_translation.py tokens 732256c 01d023d
python3 validation/validate_bundle.py
open prototypes/agent-desk-tabs-standalone.html
```

## Next actions

Phase 13 is DONE. The next ready phase is **01 foundation** (hard dependency 00 is DONE). Every later phase writes in English (`AGENTS.md`, rule 2) and can re-run `python3 validation/check_translation.py scan` to confirm that no new Cyrillic appeared outside the test data.

## Completion criteria

- [x] Answers to questions 1–3 recorded (above and in the validation report).
- [x] Cyrillic remains only in the agreed exceptions (T01).
- [x] IDs, versions, commands, paths, URLs and numbers match the originals (T02).
- [x] Links and anchors work (T03–T05).
- [x] Agent instructions state English-only writing; the next phases follow it (`AGENTS.md` rule 2, `prompts/RUN-PHASE.txt`, `.claude/commands/phase.md`).
- [x] Spike builds and lint is clean (T06–T08).
