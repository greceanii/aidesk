# Validation report 13 — translate the project to English

Date: 2026-10-13; PR #2 review fixes 2026-10-14. Phase start commit: 732256c.
Environment: macOS 15.7.4 (24G517), Apple M2 Pro, 32 GB RAM; Xcode 26.3 (17C529), Swift 6.2.4, `swift format` 6.2.3; Python 3.9.6; Node 25.2.1; Google Chrome 155.0.8059.40 driven through Chrome DevTools MCP.
Engine / CLI versions: not used (no real Claude / Codex runs in this phase).
Fixture paths used: `/private/tmp/aidesk-fixtures/phase-00/proj-a` (phase 00 shell fixtures).
Raw data: `validation/13-english-translation/raw/` (outside Git).

User answers to the phase questions (2026-10-13): (1) chat replies stay in the user's language (Russian), all files are written in English; (2) English UI strings now, a Russian UI localization is a separate later decision; (3) the closed phase 00 reports are translated in full.

## Checks

| ID | Command / steps | Expected result | Actual result | Status |
|---|---|---|---|---|
| T01 | `python3 validation/check_translation.py scan` | Cyrillic only in the agreed exceptions | 6 kept lines, all in the exception list below; no other Cyrillic in `git ls-files` | PASS |
| T02 | `python3 validation/check_translation.py tokens 732256c 01d023d` | Per file, the IDs, numbers, versions, inline code, paths, URLs and link targets match the Russian originals — the merge of the phase start 732256c and main 01d023d (see "PR #2 review fixes"); code-like files change only lines with Cyrillic, line for line, keeping the code around the text; no file deleted | 58 files compared, 3 binary screenshots skipped, 3 added files left to T01; no unexpected missing tokens. Intended non-translation changes (`INTENDED` / `REPLACED` of the script): the date locale in 3 mockup source files and the standalone, the widget-state schema of 2 mockups and the standalone, the code point in the `ControlKeyNormalizer.swift` comment, `validation/BUNDLE-CHECK.md` and `validation/validate_bundle.py` (see "Changes beyond translation"). Added tokens reviewed below | PASS |
| T03 | `python3 validation/validate_bundle.py` | Plan consistent; local links and `#anchor`s resolve | `PASS`, 14 phases; links and anchors resolve (no anchor links exist yet, the check is in place for future ones) | PASS |
| T04 | Anchor check self-test: a scratch Markdown file with closing `#`s, a link, emphasis, a code span, an HTML entity, duplicate headings `a`, `a`, `a-1` and `# …` lines inside indented, `~~~` and four-backtick fences; a second file links to it with valid and broken `#anchor`s (`heading_anchors` and `check_links` of `validate_bundle.py`) | Anchors equal GitHub's (github-slugger); broken anchors reported, valid ones accepted | The 13 expected anchors and no others (`foo`, `link`, `under`, `code-__init__-here`, `a-1-1`, `007-input`, `fish--chips`, …); `#foo-`, `#00.7-input`, `#_under_` and the two fenced lines reported as missing; valid anchors accepted | PASS |
| T05 | Script over the translated files: every "§ 00.k" / "section 00.k" reference resolves to a heading of `validation/00-feasibility.md`; every quoted section name ("Terminal signals", "Hotkeys", "Closing, archiving, stopping", "Processes and Quit", "Running and manual checks", "Latest results", "Questions for the user before starting") matches a heading of its target file | All resolve | 12 section-number references and 11 quoted names resolve; all 7 phases with questions use the heading "Questions for the user before starting" | PASS |
| T06 | `cd experiments/phase-00/Spike && swift format lint -r Sources Package.swift` (after the merge also with `--strict`) | No findings | 0 findings, exit 0, before and after the merge with `origin/main`; after the PR #2 review fixes again 0 findings (`--strict`) | PASS |
| T07 | `experiments/phase-00/scripts/make-app.sh debug`; clean build `swift build -c debug --scratch-path <scratchpad>/spike-build` | Builds without warnings | Both builds complete (clean build 25.8 s), 0 warnings; after the merge again 0 warnings (clean build 26.0 s); after the PR #2 review fixes again 0 warnings (clean build 24.4 s) | PASS |
| T08 | `scripts/launch-clean.sh`; `python3 tests/test_runtime.py validation/13-english-translation/raw/runtime-debug.json`; `python3 scripts/spikectl.py quit` | All checks PASS | R01–R10 PASS (Debug); after the merge R01–R12 PASS (`raw/runtime-merged-debug.json`); no spike processes left after quit | PASS |
| T09 | Chrome DevTools MCP: open `prototypes/agent-desk-tabs-standalone.html`, viewport 1056×1200, light and dark; open the "All 24" popup, "History" filter, select session #20, open STARS.MD (permission request), run the 30 s demo to 6 / 6; `list_console_messages` | No console errors; behaviour as before the translation | No console messages at all; popup stays open on a filter change, #20 closes the popup and shows its tab, the permission card and the split of demo step 6 render in English | PASS |
| T10 | Console capture self-test: a scratch page with a sandboxed `srcdoc` iframe that logs an error and throws | Both messages captured | Both captured — T09's empty console is meaningful for the sandboxed mockup iframe | PASS |
| T11 | Extract all `<script>` bodies (also from the standalone `data-srcdoc`) and run `node --check` on each | Valid JavaScript | 12 scripts OK; the script embedded in the standalone is byte-identical to `prototypes/source/agent-desk-tabs.html`. After the PR #2 review fixes: 13 script bodies (the 5 sources, the standalone and its `data-srcdoc`) OK; the embedded script is still identical to the source | PASS |
| T12 | Search Markdown for Russian typography: guillemets, the Russian year abbreviation, decimal commas | None | None | PASS |
| T13 | `check_translation.py` self-test on a scratch clone with the final tree: (1) translate a mockup line and insert `throw new Error('broken');` after it; (2) add code on a translated line outside its text; (3) delete `UX.md`; (4) rename `README.md`; (5) add a line to a Swift file without Cyrillic; (6) change the `formatStamp` line beyond `ru-RU` → `en-GB`; (7) run `tokens` and `scan` from `validation/` | (1)–(6) fail; (7) gives the same result as from the root | (1)–(6) `tokens: FAIL (1 files)`, exit 1, each naming the file (line count changed / code around Cyrillic changed / deleted / non-Cyrillic line changed); (7) 58 files compared, `tokens: PASS`, `scan: PASS`; unchanged clone `tokens: PASS`, exit 0 | PASS |

perf-smoke: not applicable — `app/` does not exist yet and there is no perf-smoke script (it is created in phase 02); no row added to `validation/perf-smoke.md` (user clarification at the phase start).

Code quality: the only code changes are `validation/validate_bundle.py` (English section names, `PHASE_COUNT = 14`, anchor check) and the new `validation/check_translation.py`; in the spike sources only the `ControlKeyNormalizer.swift` doc comment changed (lint and build above). Self-review of the phase diff `git diff 732256c..HEAD`: translation only, plus the changes listed below; no secrets or debug code.

## Merge with origin/main (PR #1 review fixes)

The branch `phase-13` merges `origin/main`, which got the PR #1 review fixes of phase 00 (0f3c6c0) after the phase 13 work started. Six documents conflicted: the review edits were made in the Russian text while this phase translated it. The resolution keeps the English translation and adds the review content (already written in English): the exact list of outer-agent variables (`CLI-INTEGRATION.md`), OSC 52 denial and `$'…'` drop quoting (ADR-003), R10 with a process in its own group (ADR-002), R09–R12 and the "PR #1 review fixes" section (`validation/00-feasibility.md`, handoff 00), the GitHub remote (`STATUS.md`). After the merge: T01 PASS; T03 PASS; spike lint, clean build and R01–R12 PASS. T02 was not re-run against 732256c after the merge: that run fails on the PR #1 edits (see "PR #2 review fixes"); T02 above compares with the merge of both bases.

## PR #2 review fixes

The review of PR #2 (2026-10-14) found that T02 had been reported PASS for the final tree, but after the merge with main `tokens 732256c` failed: 4 files (`ControlKeyNormalizer.swift`, `cli_input.py`, `test_runtime.py`, `validation/00-feasibility.md`) carry the PR #1 edits, which 732256c does not have. The checks also had gaps. Fixed:

- `check_translation.py tokens` takes a second base and compares with the merge of both (`git merge-tree --write-tree 732256c 01d023d`): the Russian originals including the PR #1 fixes. Result — T02.
- `check_translation.py`: runs from any directory (Git and files from the repository root); deleted files, renames (deleted + added) and text that turned binary fail instead of being skipped; files without Cyrillic in the base are compared too; in code-like files every changed line must have had Cyrillic, be replaced line for line and keep the code around its Cyrillic text, so inserted or removed lines fail; `INTENDED` accepts exact tokens, and code replacements (`REPLACED`) are applied to the base, so the rest of the line must still match; `KEEP` and `QUOTES` are one map. Self-test — T13. The stricter check also showed the date locale change in `prototypes/source/agent-desk-editor.html` (a line with Cyrillic, which the old check let change freely): the same intended `ru-RU` → `en-GB`.
- `validate_bundle.py`: anchors follow github-slugger (closing `#`s, link text, emphasis, code spans, HTML entities, numbering of duplicates); headings inside `~~~`, indented and longer fences are skipped; anchors are read once per file. Self-test — T04.
- Translation error: the phase 00 reports quoted the auto-title Claude set as a Russian string; the translation turned it into "Reply OK-B", a title Claude never emitted. The session transcript (`907d7b52-…`, `ai-title` entries) shows a Russian title for the English prompt "Reply with exactly the text OK-B and nothing else." `validation/00-feasibility.md`, `CLI-INTEGRATION.md` and `RISKS.md` now say that the title was Russian. For phase 04 (auto-title): titles can be non-Latin even when the prompt is English.
- `ControlKeyNormalizer.swift`: the Cyrillic letter in the doc comment is written as U+0441, as in ADR-003 — a comment is not test data (`AGENTS.md`, rule 2). It left the exception list.
- Mockups: the widget-state schema `desktop-tabs-v1` → `desktop-tabs-v2` (tabs and the standalone) and `desktop-v1` → `desktop-v2` (desktop). State saved by the Russian mockup holds Russian values (for example `catalogueGroup`); the English mockup now drops it instead of restoring a group that matches no project.
- This report: the inventory line numbers and the file count are explained; the stale `README.md` remote statement is added to "Factual issues found".

Re-run after the fixes: T01, T02, T03, T04, T06, T07, T11, T13 (rows above). T08 (runtime) and T09 (browser) were not re-run: the spike change is a comment, and the mockup change is the schema string checked only when a widget host restores state, which the browser preview does not have.

## Changes beyond translation

All of them are needed for the phase or follow from the user's answers:

- `AGENTS.md` rule 2: the language rule now states that the translation is done and points to the exception list in this report. `prompts/RUN-PHASE.txt` and `.claude/commands/phase.md` got one sentence: "Write all files in English; reply to the user in the user's language" (answer 1).
- `validation/validate_bundle.py` and `validation/BUNDLE-CHECK.md`: the validator failed at the phase start, because phase 13 (added in 732256c) has English section names and is the 14th phase. Section names are now English, `PHASE_COUNT = 14`, and local links are also checked for `#anchor`s (step 13.8).
- Mockup: `Intl.DateTimeFormat` / `toLocaleTimeString` locale `ru-RU` → `en-GB` (the same day-month-year order and 24-hour time) in 3 source files (tabs, desktop, editor) and the standalone, so dates render in English (answer 2). The widget-state schema of the tabs and desktop mockups and the standalone is bumped to `v2`, so state saved with Russian values is not restored (PR #2 review). The three screenshots in `prototypes/screenshots/` were regenerated from the English mockup at the same viewport 1056×1200 (light, popup open, dark with popup); `prototypes/README.md` notes this.
- `ControlKeyNormalizer.swift`: the Cyrillic letter in a doc comment is written as U+0441 (PR #2 review).
- `STATUS.md`, `ACCEPTANCE.md` (A34), the handoff and this report — the usual phase bookkeeping.

Added tokens reported by T02 and why they are expected: inline code and placeholders translated from Cyrillic (`<absolute path>`, `<key>`, `<app file>`, `<result>`, `<phase start>`, `<source>:<event>:<group>:<handler>`), units written in Latin letters (`MB/s`, `$50/month`), "1089 = U+0441" replacing the Cyrillic letter in the Ctrl+letter example (ADR-003, phase 00 report), the new links / paths of this phase, and the phase count 14.

## Inventory (step 13.1)

Tracked files with Cyrillic at 732256c: 62 files, 19,594 Cyrillic words (`git ls-tree` of 732256c, regex `[\u0400-\u04ff]+`). The phase file estimates 61: it was written before 732256c added the phase file itself, which names the drop-path test data. Line numbers below are at 732256c. Binary files (PNG / JPG) are not text and are not translated; the mockup screenshots were regenerated instead.

| File | Cyrillic words | Decision |
|---|---|---|
| `.claude/commands/phase.md` | 150 | translate |
| `.gitignore` | 16 | translate |
| `ACCEPTANCE.md` | 300 | translate |
| `AGENTS.md` | 329 | translate |
| `ARCHITECTURE.md` | 616 | translate |
| `CLAUDE.md` | 41 | translate |
| `CLI-INTEGRATION.md` | 947 | translate |
| `DATA-MODEL.md` | 316 | translate |
| `PERFORMANCE.md` | 424 | translate |
| `PRODUCT.md` | 635 | translate |
| `README.md` | 416 | translate |
| `RISKS.md` | 465 | translate |
| `ROADMAP.md` | 454 | translate |
| `SOURCES.md` | 286 | translate |
| `START-HERE.md` | 497 | translate |
| `STATUS.md` | 270 | translate |
| `TESTING.md` | 354 | translate |
| `UX.md` | 953 | translate |
| `decisions/ADR-002-process-ownership.md` | 295 | translate |
| `decisions/ADR-003-terminal-engine.md` | 261 | translate |
| `decisions/ADR-005-agent-events.md` | 313 | translate |
| `decisions/ADR-006-platform-distribution.md` | 136 | translate |
| `decisions/ADR-007-single-repository.md` | 177 | translate |
| `decisions/ADR-008-build-vs-adopt.md` | 361 | translate |
| `decisions/INDEX.md` | 86 | translate |
| `decisions/TEMPLATE.md` | 68 | translate |
| `experiments/phase-00/README.md` | 84 | translate |
| `experiments/phase-00/Spike/Sources/SpikeApp/ControlKeyNormalizer.swift` | 1 | translate: the letter in the doc comment is written as U+0441 (PR #2 review; first kept) |
| `experiments/phase-00/fixtures/unicode.txt` | 8 | keep (whole file: Cyrillic input test data) |
| `experiments/phase-00/tests/cli_input.py` | 2 | keep lines 49, 68 (typed text, drop path) |
| `experiments/phase-00/tests/test_runtime.py` | 3 | keep line 86 (expected Cyrillic row; line 106 after the merge with main) |
| `handoffs/00-feasibility.md` | 544 | translate |
| `handoffs/TEMPLATE.md` | 131 | translate |
| `phases/00-feasibility.md` | 500 | translate |
| `phases/01-foundation.md` | 248 | translate |
| `phases/02-terminal-runtime.md` | 302 | translate |
| `phases/03-projects-tabs.md` | 284 | translate |
| `phases/04-attention.md` | 417 | translate |
| `phases/05-persistence-history.md` | 219 | translate |
| `phases/06-files-editor.md` | 207 | translate |
| `phases/07-git-worktrees.md` | 215 | translate |
| `phases/08-timeline-history.md` | 196 | translate |
| `phases/09-performance.md` | 214 | translate |
| `phases/10-recovery.md` | 227 | translate |
| `phases/11-beta-acceptance.md` | 235 | translate |
| `phases/12-distribution.md` | 196 | translate |
| `phases/13-english-translation.md` | 1 | keep line 26 (names the drop-path test data) |
| `prompts/README.md` | 88 | translate |
| `prompts/RUN-PHASE.txt` | 123 | translate |
| `prototypes/README.md` | 194 | translate |
| `prototypes/agent-desk-tabs-standalone.html` | 696 | translate |
| `prototypes/source/agent-desk-desktop.html` | 669 | translate |
| `prototypes/source/agent-desk-editor.html` | 537 | translate |
| `prototypes/source/agent-desk-scale.html` | 480 | translate |
| `prototypes/source/agent-desk-tabs.html` | 696 | translate |
| `prototypes/source/agent-desk.html` | 333 | translate |
| `validation/00-feasibility.md` | 1991 | translate |
| `validation/BUNDLE-CHECK.md` | 103 | translate |
| `validation/TEMPLATE.md` | 89 | translate |
| `validation/perf-smoke.md` | 43 | translate |
| `validation/prototype-checks.md` | 138 | translate |
| `validation/validate_bundle.py` | 14 | translate |

## Exception list (Cyrillic that stays)

Only test data that checks Cyrillic / Unicode input, and lines that quote it:

| File:line | What | Why it stays |
|---|---|---|
| `experiments/phase-00/fixtures/unicode.txt:1` | The Cyrillic sample row of the Unicode fixture | Input test data (R03) |
| `app/Fixtures/unicode.txt:1` | The same row, copied with the fixture into the app (phase 02) | Input test data of the app's PTY tests |
| `experiments/phase-00/tests/test_runtime.py:106` | The expected Cyrillic row of R03 | Must match the fixture |
| `experiments/phase-00/tests/cli_input.py:49` | The Cyrillic word typed into the CLI input | Unicode input test (00.7) |
| `experiments/phase-00/tests/cli_input.py:68` | The drop path with a Cyrillic file name | Drop-path test (00.7) |
| `phases/13-english-translation.md:26` | Names the drop-path test data | Quotes the test data |
| `handoffs/00-feasibility.md:89` | The fixture directory with the Cyrillic drop file | Quotes the test data path |
| `app/Packages/AIDeskCore/Tests/AIDeskCoreTests/NavigationTests.swift` (3 lines) | A Cyrillic folder name, session title, project name and search query | Unicode test data of the phase 03 search and naming |
| `app/Packages/AIDeskCore/Tests/AIDeskCoreTests/ProjectStoreTests.swift` (2 lines) | A Cyrillic directory and project name in the saved list | Unicode round trip of `projects.json` (phase 03) |
| `app/Packages/AIDeskCore/Tests/AIDeskStoreTests/` (`StoreMigrationTests`, `SQLiteSessionStoreTests`, `ProjectListImportTests`) | Cyrillic database directory, project paths, names, groups, titles and event metadata | Unicode round trip of the SQLite store and the import (phase 05) |
| `app/Packages/AIDeskCore/Tests/AIDeskCoreTests/FilesTests.swift` | A Cyrillic word in a UTF-8 file and in a UTF-16 LE file | The text coding saves an unedited file to the same bytes (phase 06) |
| `app/Packages/AIDeskCore/Tests/AIDeskCoreTests/TranscriptTests.swift` (3 lines) | A Cyrillic directory and recorded output | Unicode in recording files and paths (phase 05) |
| `app/AIDeskTests/TimelineAppTests.swift`, `app/Packages/AIDeskCore/Tests/AIDeskCoreTests/TimelineTests.swift`, `app/Packages/AIDeskCore/Tests/AIDeskStoreTests/NotesStoreTests.swift` | Cyrillic notes, titles, a project folder and search queries in different case | The search of titles and notes ignores case and diacritics in Cyrillic, in SQLite and in the timeline; Unicode round trip of notes (phase 08) |
| `app/AIDeskTests/PersistenceTests.swift` (3 lines) | A Cyrillic project folder and session title | Unicode restored after a restart (phase 05) |

The same list is encoded in `KEEP` of `validation/check_translation.py`, so T01 can be repeated by any later phase.

## Glossary (step 13.2)

The English words used across the project. IDs (R01, A01, Q01, P-S, ADR-NNN, step IDs NN.k), statuses (TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED / DEFERRED / NOT_RUN / PASS / FAIL) and file names are unchanged.

| Term | Meaning / usage |
|---|---|
| session | The user-visible unit of work (title, project, workspace, history; `SessionID`). Not a tab and not a process |
| run | One launch of a process inside a session (`RunID`) |
| tab, tab row | The visual element in the one-row strip of a project; closing a tab does not stop the process |
| pane, split | A terminal area of the window; split shows two panes |
| renderer | A visible terminal surface (view in the window) |
| hidden / invisible session | A live session whose view is not in the window; its PTY keeps draining |
| attention queue | Confirmed events and user marks that need the user (waiting for input / permission, task finished) |
| waiting for input / permission, task finished, working, unknown | Agent states shown to the user |
| reliability label | `confirmed` / `inferred` / `unknown` of an event |
| terminal signals | OSC / BEL sequences received from the engine |
| per-session / per-launch hooks | Hooks attached only to the launched CLI (`claude --settings`, `codex -c`) |
| launch profile | PATH, LANG, absolute CLI paths and allowed env overrides used to start a CLI |
| provider resume | Continuing an agent through the CLI's own mechanism (`claude --resume`, `codex resume`) — a new Run |
| reattach | Reconnecting to a live process kept by a separate runtime / multiplexer |
| provider session ref | The CLI's own session ID (`providerSessionRef`) |
| descendant tree, process group | The processes started by a Run; stopping a Run ends all of them |
| shared folder | A working folder used by several agents without a worktree (R09) |
| working folder / working directory | The cwd of a session |
| auto-title | The session title suggested from the terminal title (OSC 0/2) |
| non-Latin keyboard layout | The input source (for example Russian) behind the Ctrl+letter defect |
| own app / fork / ready-made product | The three ADR-008 options |
| conditional GO | GO with conditions that later phases must meet |
| hard dependency, recommended order | What a phase cannot start without / the default phase order |
| handoff | `handoffs/NN-name.md`: step table and state of a phase |
| validation report | `validation/NN-name.md`: commands, results, PASS / FAIL / NOT_RUN |
| acceptance | The rows of `ACCEPTANCE.md` |
| goal, dependencies, inputs, steps, checks, outputs, completion criteria, out of scope | The mandatory phase sections (checked by `validate_bundle.py`) |
| questions for the user before starting | The optional phase section asked at the phase start |
| mockup | The HTML prototype in `prototypes/` |
| spike | A throwaway experiment in `experiments/` |
| fixture, fixture directory | Deterministic test program / test directory under `/private/tmp/aidesk-fixtures/` |
| personal beta, dogfooding | The user's own real use of the app (phase 11 / after 04–05) |
| perf-smoke | The P-S regression measurement from phase 02 on |

## Factual issues found (reported, not fixed)

- `README.md`: "All phases have status TODO" is outdated — phase 00 is DONE (and phase 13 after this commit). The sentence was translated as is.
- `README.md`, "Repository": "There is no remote repository" is outdated since the merge with main — the repository has the GitHub remote `origin` (`STATUS.md`). Translated as is; found in the PR #2 review.
- `CLI-INTEGRATION.md`, last section: "automatic task naming (until the terminal title is checked in 00)" — the title was checked in phase 00 (validation 00.8); the item is stale.
- The plan validator failed at the phase start (see "Changes beyond translation"); this one was fixed because the phase checks need a working validator.

## Limitations

- Git history and past commit messages are not rewritten (out of scope).
- Raw data outside Git (`validation/00-feasibility/raw/`) is not translated: it is not tracked and is not part of the scan.
- Mockup plural forms: the Russian texts had fixed plural endings; the English texts use fixed plurals ("24 sessions", "Open 6"). The demo data never shows a count of 1 in these labels; a real UI needs proper pluralization (phase 03).
- The mockup is checked in one browser (Chrome 155) at one viewport; this matches the earlier mockup checks (`validation/prototype-checks.md`).
