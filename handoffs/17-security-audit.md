# Phase 17 handoff — Security audit

Updated: 2026-11-02
Status: DONE
Phase file: [phases/17-security-audit.md](../phases/17-security-audit.md)
Phase start commit: d425d35
Last commit: see `git log phase-17`
Actual effort: sessions — 1, days — 1

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 17.1 Threat model | DONE | `SECURITY.md` | Agreed by the user, 2026-11-01 |
| 17.2 Review by area | DONE | `SECURITY.md` "Verdict by area"; `app/Fixtures/hostile/`, `Hostile*Tests` | Every area has a verdict that says tried or read |
| 17.3 Findings list | DONE, agreed by the user | `SECURITY.md` "Findings" | The user's decisions below |
| 17.4 Fixes | DONE | `HostileRepositoryTests`, `HostileHookTests`, `HostileHookAppTests`, `HostileLinkTests`, `LaunchProfileTests`; each ran failing with its fix turned off | SEC-01, 02, 03, 05, 07 fixed |
| 17.5 Docs, perf-smoke, report | DONE | [report](../validation/17-security-audit.md) | Docs and perf-smoke done (no regression); two manual checks not confirmed, see below |

## Environment

- Dirty files / changes by other authors: none at the start; the tree was clean.
- macOS / CPU / RAM: macOS 15.7.4 24G517, arm64.
- Xcode / Swift / SDK / scheme: as in `app/docs/BUILD.md`.
- Engine / CLI versions: git 2.52.0 (Homebrew). No real CLI run so far.

## Implemented

- SEC-01 (high): `GitTool.run` runs `status` and `diff` with the filters of the repository's own configuration turned off through `GIT_CONFIG_*`, the user's global values kept; diff has `--ignore-submodules=dirty`. Limit in `app/docs/KNOWN-ISSUES.md`.
- Hostile fixtures: `app/Fixtures/hostile/make-repo.sh`, `escape-sequences.sh`; both write only under a temporary folder.
- SEC-02, SEC-07: a hook line's time outside 2000–2100 is refused, one over a minute ahead counts as its arrival; whole-number conversions bounded.
- SEC-03: a session reference must look like a session's ID, on adoption and at launch (`LaunchProblem.invalidSessionReference`).
- SEC-05: a link outside the workspace opens read-only with a banner and Edit Anyway.
- `SECURITY.md`, the low and info findings in `BACKLOG.md`, RISKS Q46, USER-GUIDE, KNOWN-ISSUES.

After the reviews of PR 20: `GitTool` parses the configuration as bytes and protects every command but user actions and a short list, diffs pin `--submodule=short`, looks run with `GIT_NO_LAZY_FETCH=1`, the document guard resolves the real path again, a draft of an outside link comes back, and a refused session name is counted and not logged. Proof: `validation/17-security-audit.md`, "After the review of PR 20".

After the review of PR 21: replacing the `FileWatcher` stream no longer drops what the old stream held (`FileWatcherRestartTests`, red before); `BUILD.md`'s zip without `._*` entries; the build number in one place. Not in the zip of build 5. Proof: the report's "Checks" and "After the review of PR 21".

## Not implemented

The manual checks. No real CLI was run: what a CLI does with a flag in SEC-03 was read, and the fix refuses it before the launch either way.

## Decisions

- The user agreed `SECURITY.md` and the findings on 2026-11-01. The repeat of the failed UI test alone was the recommendation given with that question, so the whole suite was not rerun. The agreement did not report a run from Finder or a look at the hostile repository: they are not marked done.
The user's answers to the phase questions (2026-11-01):

- **Bar:** critical and high are fixed in this phase; medium one by one (the finding, the reproduction and the proposed fix are shown, the user decides); low and info go to `BACKLOG.md` with an estimate.
- **Second look:** only the phase session. No external reviewer and no `/code-review ultra`; the user's usual PR review is the second check.
- **Signature:** the personal beta stays ad hoc (ADR-006). Hardened Runtime and notarization are not turned on; `SECURITY.md` records what they would change (entitlements, PTY, hooks, Instruments / `get-task-allow`) as input for phase 12.
- 17.3: the whole list is shown before fixes, and the session stops for the decision on each medium. Critical and high may be fixed right after the list was shown.
- Mediums (the user, 2026-11-01): SEC-02 fix, SEC-03 fix, SEC-04 leave and document, SEC-05 read-only with Edit Anyway. The same recommendation was chosen each time.
- Branch `phase-17` from `main` fast-forwarded to `origin/main` d425d35; the user pushes and opens the PR.

## Checks

`Scripts/check.sh` PASS on the final tree, 2026-11-02 (core 389, unit 357 tests, Debug and Release builds, lint); at e050ff5, the zip's commit, core 389, unit 356. `Scripts/test.sh ui` 42 of 42 at 3cac016, see below; check.sh there: core 389, unit 357. `verify-dependencies.sh` PASS. Without the fix `HostileRepositoryTests` fail (run on 2026-11-01).

Baseline SHA-256 prefixes at the start: `~/.claude/settings.json` 737ffed598c56ce5; `~/.codex/config.toml` 5e69ab99d4e1eb26; `~/.codex/hooks.json` bfc538d6ce403cca; `~/.gitconfig` 1939f773738d6c42. `~/.claude.json` is rewritten by Claude Code itself, this session included: a fresh baseline right before any real CLI run.

The perf-smoke row: 89ce9ec, interleaved A/B with d425d35, no regression (footprint +1%, CPU −8%, p95 +1% against e193543).

## Running and manual checks

NOT_RUN, the user's:

1. DONE at 3cac016, 2026-11-02: `Scripts/test.sh ui` 42 of 42. At decc576, the user's run: 40 of 40. Earlier at 7b51da6: 39 of 40; `testGapsResizeTheIslands` failed once, then passed 3 of 3 alone (see the report).
2. Partly done: the app unpacked from the zip of build 6 starts through LaunchServices (`open -n`, its own data folder) and shows build 6. **Still the user's, if wanted:** the first open from Finder itself, Control-click → Open. `spctl` rejects an ad-hoc app, as expected (ADR-006), and that dialog cannot be scripted here.
3. DONE as a UI test, 2026-11-02: `HostileRepositoryUITests` in both themes does this look on every `Scripts/test.sh ui` (alone: `ui-hostile`), and the script checks that the test passed, that no payload ran, that the read-only file and the links are unchanged, that Edit Anyway saved through its link and, as a control, that plain Git does run the payloads it names. The banner's pictures in both themes were looked at.

**The zip for the user: `app/build/AIDesk-beta-3cac016.zip`, build 1.0.0 (6), SHA-256 3981990b416dba1541c95102f5aea63298955deb0bbd8fd787e8060a18c651fb.** `Scripts/check.sh` and `Scripts/test.sh ui` (42 of 42) PASS at that commit; no `._*` entries, the signature and build number verified after both `ditto -x -k` and `unzip`. No database migration; copying the data folder first is still advised.

Earlier, replaced by it: `app/build/AIDesk-beta-e050ff5.zip`, build 1.0.0 (5), SHA-256 9008f2e032abff33e3c5bf71396e11fe044cb7c7057befd113d3c70dc812fe9b. `Scripts/check.sh` PASS at that commit (one earlier run failed, see the report); the signature and the build number verified after unpacking with `ditto -x -k`. **Unpack it by a double-click or `ditto`:** `unzip` leaves `._*` files in the bundle and breaks the signature (the report). UI tests ran at decc576, not at this commit; decc576 adds the `FileWatcher` fix and no UI change (`BUILD.md` step 2). No database migration in this phase; copying the data folder first is still advised (step 3). The zip has neither the `FileWatcher` fix (a Changes list can stay stale until the next change, KNOWN-ISSUES) nor a clean packing: build 6 has both.

## Next actions

After the reviews of PR 22 (tests and scripts only, so the zip of build 6 stays what the app is): `Scripts/test.sh ui` 40 of 40 and `HostileRepositoryUITests` in both themes; `Scripts/check.sh` failed once on the clipboard check of a test in RISKS Q48, then PASS (core 389, unit 357). See the report.

Next ready phase: 18. Still open from this phase: the first open from Finder (above), and the tests that failed: RISKS Q47 and Q48.

## Completion criteria

- `SECURITY.md` and the findings agreed with the user: met, 2026-11-01 ("согласен").
- Each area has a written verdict with evidence: met (`SECURITY.md`).
- Critical and high fixed, each with a test failing without it: met (SEC-01; no critical).
- Hostile fixtures kept: met (`app/Fixtures/hostile/`, `Hostile*Tests`).
- ACCEPTANCE rows unchanged: met, none touched.
