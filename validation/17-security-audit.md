# Phase 17 — security audit: validation

Date: 2026-11-01. macOS 15.7.4, arm64, Git 2.52.0. Code at 89ce9ec. The threat model, verdicts and findings are in [`SECURITY.md`](../SECURITY.md).

## Findings and their proof

Each fix ran **failing with the fix turned off** and passing with it, on 2026-11-01.

| Finding | Decision | Test | With the fix off |
|---|---|---|---|
| SEC-01 high: status and diff run a repository's filter | Fixed | `HostileRepositoryTests` (with a control: plain Git fires the same fixture) | `filter-clean`, `filter-clean-equals`, `submodule-filter` markers appear |
| SEC-02 medium: a forged time stops the app, a stored one breaks a timeline | Fixed | `HostileHookTests`, `HostileHookAppTests` | Before the fix: `Fatal error: Double value cannot be converted to Int` (twice), to `Int64` (once); `could not decode Date from database value ""`. A date up to 2100 with `arrived` off: stored in the far future |
| SEC-03 medium: a forged `session_id` as a Resume flag | Fixed | `HostileHookTests`, `HostileHookAppTests`, `LaunchProfileTests` | `providerSessionRef` is `--dangerously-skip-permissions` |
| SEC-04 medium: explicit Git actions run hooks and filters | Accepted by the user, documented | Reproduced with the fixture, by commands; no code | — |
| SEC-05 medium: typing in a link writes outside the project | Fixed: read-only with Edit Anyway | `HostileLinkTests` | The outside file changes on save |
| SEC-07 low: a future date freezes the status | Fixed with SEC-02 | `HostileHookAppTests` | The status stays `taskCompleted` |

Clean results, tried: `HostileTerminalTests` with `Fixtures/hostile/escape-sequences.sh`. The first version of this fixture read `/dev/null`, so an empty answer passed: it now reads the terminal by name and the test requires a device report as a control. The answers held no title, no echoed string and no line break; the clipboard's change count stayed.

Low and info findings: `BACKLOG.md` B05, B07–B12; SEC-14 accepted.

## After the review of PR 20

Date: 2026-11-01. macOS 15.7.4, arm64, Git 2.52.0. Two reviews of 6048139 found the first fixes of SEC-01 and SEC-05 incomplete, and a few smaller faults; `SECURITY.md` has the details. Each fix below was turned off in turn and the named tests failed; the code was then put back.

| Fix turned off | Tests that failed |
|---|---|
| `--submodule=short` | `theStatusAndEveryDiffRunNothingOfTheRepository` |
| `GIT_NO_LAZY_FETCH` | `aLookFetchesNothingAPartialCloneLacks` |
| Protected by default | `aCommandNotNamedAnywhereIsProtected`, `onlyWhatNeverHashesAWorkTreeFileGoesWithoutTheProtection` and others |
| Names compared as bytes | `twoSpellingsOfANameAreTwoDrivers`, `namesThatLookAlikeToSwiftAreDifferentFiltersToGit` |
| A name that is not UTF-8 refused | The suite failed, with 3 issues |
| The real path looked at again | `aFolderThatBecomesALinkOutsideGuardsAnOpenFile`, `aSaveRightAfterTheFolderChangedWritesNothingOutside`, `editAnywayDoesNotFollowTheLinkElsewhere` |
| The banner gated on editable text | `aBinaryLinkOutsideOffersNoEditAnyway` |
| The draft of an outside link restored | `aDraftOfALinkOutsideComesBackReadOnly` |
| The refusal counted | `aForgedSessionNameIsNotKeptForResume` |

Not run after these fixes: `Scripts/test.sh ui` (needs the user's Automation Mode approval), `Scripts/perf-smoke.sh` and `Scripts/perf-git.sh`. The numbers in this report are from before them. The observer now also sees `git config --list`, so a later `perf-git` run counts more Git commands than the earlier ones for the same work.

## Isolation

The hostile fixtures were made only under temporary folders; `make-repo.sh` refuses any other path. Payloads only touch a marker in the fixture. The folders were removed by name afterwards, and tests remove theirs. No test touched `~/Library/Application Support/dev.aidesk.AIDesk/`; its permissions were only read with `stat`. No fix changes a permission or the database schema, so no copy is needed before the first launch (Q38).

No real CLI was run, so no paid request was made. What a real CLI does with a flag in SEC-03 was read in the code, not run; the fix refuses it before any launch.

Only public package names went to external services (OSV, web search).

## Global configuration

SHA-256 prefixes, the same at the start and after the fixes: `~/.claude/settings.json` 737ffed598c56ce5, `~/.codex/config.toml` 5e69ab99d4e1eb26, `~/.codex/hooks.json` bfc538d6ce403cca, `~/.gitconfig` 1939f773738d6c42. `~/.claude.json` is rewritten by Claude Code itself, so its sum says nothing; AIDesk's tests ran no CLI.

## Checks

| Check | Result |
|---|---|
| `Scripts/check.sh` | PASS on the final tree (2026-11-02, the `FileWatcher` fix in): core 389 tests, unit 357 tests, Debug and Release builds, lint. At e050ff5, the commit of the zip: PASS with core 389, unit 356. Before the fixes after PR 20: core 377, unit 350 |
| `Scripts/verify-dependencies.sh` | PASS, `Package.resolved` unchanged |
| `Scripts/test.sh ui` | The user's run at 7b51da6: **39 of 40**. `IslandsUITests.testGapsResizeTheIslands` failed once (the sidebar stayed 240 pt instead of 320), then passed 3 of 3 alone at load 13. The phase changed no layout code, and the failing drag was synthesized with the Mac busy (load up to 18). Likely a flake, not proven. **The user's run at decc576, 2026-11-02: 40 of 40**, load up to about 16, `testGapsResizeTheIslands` included. That is the final code, after a8ca36b's change of `EditorIsland.swift` and `TextDocument.swift`. Not run on the zip's commit e050ff5 itself, and no UI test opens the Edit Anyway banner |
| The `.app` from Finder, the user's look at the build (the Edit Anyway banner, the markers on a hostile repository) | NOT_RUN as far as reported: the user agreed the document and findings without reporting these. The logic is under unit tests; the banner was seen by nobody |

One flake, **seen twice**: `aProjectInsideALargerRepositoryFollowsTheWholeRepository` failed by timeout in a full unit run at load 14 and again at about load 9 (e050ff5, the build number's commit); six full runs in a row then passed at load about 11, and one test alone at load 50. After the first failure only, it passed in 5 of 5 repeats of its suite and in the next full run. The failures do not follow the load (9 and 14 failed; about 11 and 50 passed), so load alone does not explain them. **The cause is not known** (RISKS Q47); the extra status process, about 4 ms against a 10 s wait, is not proven unrelated either.

Checking the reading that `FileWatcher`'s restart loses a write found a different defect, now fixed. A write right after `watch()` in the newly added folder was reported in 40 of 40 rounds, so a stream started with `SinceNow` misses nothing after it starts. But replacing the stream dropped what the old one still held for its latency: with a writer running and 20 replacements `FileWatcherRestartTests` lost 2493 of 2737 writes in the folder watched throughout, 0 with the fix (the old stream now ends latency + 1 s after the new one started). In the app that was a Changes list or tree stale until the next change, whenever opening a file in another folder replaced the stream within 0.3 s of a write; the code is older than this phase. In the flaky test the write comes after the stream's change, so **this fix is not shown to cure the flake**. The zip of build 5 does not have the fix.

## Perf-smoke

Interleaved A/B, profile v2, Built-in Retina Display 120 Hz, the same screen as the last row of phase 16, `visible True/True` in all eight. The Mac in the user's use. A is d425d35, B is 89ce9ec. Raw results stay local in `validation/17-security-audit/raw/` (ignored by Git, as every `raw/`); the table has what was compared.

| Run | Load | Footprint MB | App CPU % | Switch p50 ms | Switch p95 ms |
|---|---|---|---|---|---|
| B1 | 4.6 | 136.6 | 10.77 | 48.0 | 59.8 |
| A1 | 6.39 | 132.7 | 9.73 | 40.2 | 58.3 |
| B2 | 3.95 | 132.7 | 10.06 | 45.6 | 53.5 |
| A2 | 3.99 | 114.1 | 9.44 | 28.5 | 35.0 |
| B3 | 4.43 | 118.8 | 9.43 | 32.4 | 34.6 |
| A3 | 7.98 | 118.4 | 9.02 | 31.5 | 36.9 |
| B4 | 4.0 | 117.6 | 9.28 | 31.7 | 35.4 |
| A4 | 4.46 | 117.6 | 9.29 | 33.0 | 37.6 |

**Verdict: no regression.** Two states, in both builds, as phase 16.6 found: about 115–119 MB with p95 about 35 ms, about 133–137 MB with p95 about 55 ms. B1 and B2 alone crossed the threshold against e193543 (p95 +52%, +18.3 ms), so more rounds were run. In the light state B has 34.6 and 35.4 ms against A's 35.0, 36.9, 37.6; in the heavy state 59.8 and 53.5 against 58.3. The recorded row is B4: against e193543 footprint +1%, CPU −8%, p95 +1%.

**Limit.** Eight runs show the same states in both builds, not that the state's frequency is unchanged: B had 2 of 4 heavy, A 1 of 4, which is too few to tell apart. Phase 16.6 described the state, and this phase changed nothing in the terminal, the switch or drawing; the only UI change is one editor banner.

The fix's own cost, on this repository: `git config --list --show-scope -z` median 3.8 ms, p95 4.2 ms, once per status or diff (status itself 7.3 ms), off the main thread.

`Scripts/perf-git.sh` at 89ce9ec, the 40 000-file repository: status first 133.9 ms, then 108.3 / 98.3 / 89.1 / 109.9 / 107.7 ms, stall at most 11.8 ms; quiet 30 s: 0 Git commands, app CPU 0.61%. Phase 07 (fea4e67): first 126.5 ms, then 106 / 98.8 / 85.8 / 102.2 / 105.1 ms, stall at most 15.5 ms. So about +2–5 ms a status, as the listing's cost says.

## After the review of PR 21

Reproduced on the zip of build 5: `ditto -x -k` gives an app that passes `codesign --verify --deep --strict`; `unzip` leaves the zip's 110 `._*` entries in the bundle and the check fails with "a sealed resource is missing or invalid". The SHA-256 matches either way. The same app packed with `ditto -c -k --norsrc --noextattr --keepParent` has no such entry and passes after both; `BUILD.md` step 5 now says so. The zip of build 5 was not repacked: its sum is the one in the handoff.

The build number moved to the project-level configurations, one line for all targets; `-showBuildSettings` gives 5 for AIDesk, AIDeskTests, AIDeskUITests and AIDeskHook in Debug and Release.

## Closing the phase's open items (2026-11-02, branch `phase-17-close`)

At 3cac016: `Scripts/check.sh` PASS (core 389, unit 357); `Scripts/test.sh ui` 42 of 42, with `HostileRepositoryUITests` in both themes. Zip `AIDesk-beta-3cac016.zip`, build 1.0.0 (6).

**The look at a hostile repository** is now a UI test. Made inside the UI test runner, the fixture is useless: the runner's sandbox refuses to run the hooks it writes (`cannot exec … Operation not permitted`), so no payload could ever run and an empty `markers` would prove nothing. So `Scripts/test.sh ui` makes it outside the sandbox and checks afterwards: 0 markers from AIDesk, the file behind the link unchanged, 6 markers from a plain `git status` as the control. The banner's pictures in the light and the dark theme were looked at: the real path, Read-only, Edit Anyway and Show in Finder are all there and readable. They are in the run's result bundle, not in Git.

**From Finder:** not done. The unpacked app started with `open -n` and its own data folder, stayed up and reported build 6. Finder's Control-click → Open cannot be scripted here; `spctl` rejects an ad-hoc app, as expected.

**The flaky test (Q47): not reproduced, the cause still unknown.** What was ruled out, by runs and not by reading:

| Hypothesis | Run | Result |
|---|---|---|
| A replaced stream dropped the write | A trace of the test | The model's stream is not replaced in this test: its first start comes after `showChanges`, the write about 22 ms later. The `FileWatcher` fix cannot be what cures it |
| A write soon after a new stream starts is missed under load | 150 fresh streams, a write right after each; load up to 150 | 0 missed, slowest report 0.17 s |
| The test fails alone under load | 40 iterations, load up to 300 | 40 of 40 passed |
| It fails in a full run under load | 10 full unit runs, load about 30 to 120 | It did not fail; three other tests did (Q48) |

A next failure says more: its message now has the watcher's reports and events, the watched folders, the status runs and the staleness.

## After the reviews of PR 22 (2026-11-02)

Only tests, fixtures and scripts changed; no file of the app's target. So `AIDesk-beta-3cac016.zip` stays build 1.0.0 (6) and was not made again.

| Found | Changed |
|---|---|
| A failed UI test ended `Scripts/test.sh ui` before the checks and left the fixture behind | `ui` runs `ui-hostile` even after a failure; the fixture goes in an exit trap |
| A skipped hostile test still reported "no payload ran" | The script needs the test's `passed` line for each theme |
| One marker was enough for the control, possibly the fixture's own `~/.gitconfig` filter, and no control for the diff | Nine markers by name from `status`, `diff` and `diff --no-ext-diff`, none from that filter |
| Edit Anyway checked only that the banner went; a refused edit looked like keys that never arrived | A second link: the same keys are refused, then reach the text after Edit Anyway; the script checks the saved file. The text's value is compared, the links are checked |
| One fixture for both themes: a marker could not be tied to one | One fixture per theme, a log per theme |
| `GIT_CONFIG_GLOBAL` or `XDG_CONFIG_HOME` sent the fixture's `git config --global` to the user's file | `make-repo.sh` removes `GIT_*` and `XDG_CONFIG_HOME`; the control runs under `env -i` |
| The two first waits of the Q47 test had no message | Every wait has it |

Tried: `make-repo.sh` with `GIT_CONFIG_GLOBAL` and `XDG_CONFIG_HOME` on scratch files changes neither, and the old version did change the first. A stand-in `xcodebuild` that skips, fails, touches a marker, changes the secret or replaces a link makes `ui-hostile` exit 1 with the right message and no folder left; one that behaves exits 0.

Runs: `Scripts/test.sh ui` 40 of 40, then `HostileRepositoryUITests` in both themes, no payload in AIDesk, 12 markers with plain Git. `Scripts/check.sh` failed once at load about 15, on the clipboard check of a test already in Q48, then PASS on the same tree (core 389, unit 357); that failure is not explained, see Q48.
