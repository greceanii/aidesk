# Validation report 01 — app structure, build and code quality

Date / commit: 2026-10-14, branch `phase-01` from `0dbcc36` (`main` = `origin/main`); intermediate commit `cc38d9b`, final — the "Phase 01: …" commit (see `git log`).
Environment: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB; Xcode 26.3 (17C529), MacOSX SDK 26.2, Apple Swift 6.2.4, `swift format` 6.2.3; Debug and Release, destination `platform=macOS,arch=arm64`.
Engine / CLI versions: SwiftTerm 1.99.0 (`2dad6a1e516f755bed77cf9bbd09455062f54758`); GRDB.swift 7.11.1 (`b83108d10f42680d78f23fe4d4d80fc88dab3212`) only in the experiment; Claude / Codex were not run in this phase.
Fixture paths used: temporary directories under `$TMPDIR/aidesk-tests-*` created and removed by the tests; `app/Fixtures/*.sh`.

All commands run from `app/` unless stated otherwise; logs — `app/build/logs/` (outside Git).

| ID | Command / steps | Expected result | Actual result | Status |
|---|---|---|---|---|
| T01 | 01.1: read `handoffs/00-feasibility.md`, ADR-002/003/005/006/008; `xcrun --sdk macosx --show-sdk-version`; SwiftTerm `Package.swift` at 2dad6a1 | Phase 00 is GO; the SDK and the engine allow the target | Conditional GO; ADR-008 — own app (no fork adaptation needed); SDK 26.2; SwiftTerm tools 6.2, macOS 11+; SwiftTerm runs a build-tool plugin (`SwiftTermBuildInfoPlugin`) — `xcodebuild` needs `-skipPackagePluginValidation`, the plugin source was read | PASS |
| T02 | `Scripts/lint.sh` (`swift format lint --strict --recursive` over `AIDesk`, `AIDeskTests`, `AIDeskUITests`, `Packages/AIDeskCore/{Package.swift,Sources,Tests}`; import check of `AIDeskCore`) | No findings; `AIDeskCore` imports no UI framework | "swift format lint: no findings", "layering: AIDeskCore imports no UI framework". Negative check: a probe file with `import AppKit` in `AIDeskCore` made the script fail with exit 1 (file removed) | PASS |
| T03 | `Scripts/build.sh Debug` | BUILD SUCCEEDED, no compiler warnings | `** BUILD SUCCEEDED **`; no `file: warning:` lines. The only "warning" in the log is the tool message `appintentsmetadataprocessor … Metadata extraction skipped. No AppIntents.framework dependency found.` | PASS |
| T04 | `Scripts/build.sh Release` | BUILD SUCCEEDED, no compiler warnings | `** BUILD SUCCEEDED **`; no compiler warnings; app 5.2 MB | PASS |
| T05 | Release / Debug binary: `lipo -archs`, `vtool -show-build`, `codesign -dvv`, `codesign -d --entitlements -`, `plutil -p Info.plist` | arm64 only, minos 15.0, ad-hoc, no sandbox (ADR-006) | `arm64`; `minos 15.0`, `sdk 26.2`; `Signature=adhoc`, `flags=0x2(adhoc)`, no team; entitlements — only `com.apple.security.get-task-allow` (no `app-sandbox`); `CFBundleIdentifier dev.aidesk.AIDesk`, `LSMinimumSystemVersion 15.0`, `0.1.0 (1)` | PASS |
| T06 | `Scripts/test.sh core` (`swift test -Xswiftc -warnings-as-errors` in `Packages/AIDeskCore`) | All tests pass, no warnings | 33 tests in 7 suites passed (EntityID, RunLifecycle, SessionState, Time, AppPaths, LaunchDiagnostics, FixtureProcessRunner) | PASS |
| T07 | `Scripts/test.sh unit` (`xcodebuild test … -only-testing:AIDeskTests`) | All tests pass | `** TEST SUCCEEDED **`, 9 tests in 2 suites (TerminalHostTests, TerminalInputHookTests). The first run crashed (`objc_release` in an autorelease pool pop): the test closed an `NSWindow` with the AppKit default `isReleasedWhenClosed = true`; fixed in the test | PASS |
| T08 | `Scripts/test.sh ui` (`xcodebuild test … -only-testing:AIDeskUITests`) with the user's Automation Mode approval | Both UI smoke tests pass | First attempt without the user: "Timed out while enabling automation mode" (`automationmodetool`: "This device requires user authentication"). With the user's approval: run 1 — 2 failures (the SwiftTerm view is not in the accessibility tree; diagnostics text is in `value`, not `label`); after the fix (accessible terminal container, `value`, the window's close button) — `Executed 2 tests, with 0 failures`: `testMainWindowShowsTerminalAndDiagnostics`, `testClosingTheWindowKeepsTheAppRunning` | PASS |
| T09 | `Scripts/verify-dependencies.sh`: requirement in `project.pbxproj`; `xcodebuild -resolvePackageDependencies -clonedSourcePackagesDirPath <empty temp> -disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile -disablePackageRepositoryCache`; SHA-256 of `Package.resolved` before / after | SwiftTerm exactly 1.99.0 at 2dad6a1; lock file unchanged | "project: SwiftTerm requirement is exactly 1.99.0", "clean resolve: SwiftTerm 1.99.0 at 2dad6a1e516f755bed77cf9bbd09455062f54758", "Package.resolved unchanged". Other pins: swift-argument-parser 1.8.2, swift-png 4.5.1, h 1.0.1 (the same as the phase 00 spike) | PASS |
| T10 | The linked engine: generated `SwiftTermBuildInfo.swift`; the app's "terminal engine" diagnostic | Tag and commit of the pin | `tag "v1.99.0"`, `commit "2dad6a1e…"`, `hasUncommittedChanges false`; the window and the log show `SwiftTerm v1.99.0`; the UI test asserts it | PASS |
| T11 | 01.8: `cd experiments/phase-01-sqlite && swift test` (GRDB 7.11.1, Swift 6, warnings as errors in the experiment's targets) | The store needs of phase 05 are met | 7 tests passed: WAL + all migrations; v1 → v2 upgrade with data kept; a failed migration rolled back (no half column, identifier not recorded); 100 concurrent writes serialized; `backup(to:)` copy readable; FTS5 in the system SQLite 3.43.2; Unicode and a long path with a space and Cyrillic letters. 0 warnings; `swift format lint --strict` with `app/.swift-format` — no findings (after splitting one long line) | PASS |
| T12 | Launch "as from Finder" approximation: `env -i HOME USER LOGNAME SHELL=/bin/zsh TMPDIR PATH=/usr/bin:/bin:/usr/sbin:/sbin /usr/bin/open -n -g AIDesk.app` (Release), then `/usr/bin/log show --info --predicate 'subsystem == "dev.aidesk.AIDesk"'` | The app starts and logs the diagnostics without secrets | Started (RSS 74 MB, CPU 0.0% in one `ps` sample); the log has the allow-listed items only: PATH `/usr/bin:/bin:/usr/sbin:/sbin`, `LANG: not set`, `working directory: /`, `other variables: 10 (not shown)`. Stopped with `kill -TERM` of that PID | PASS |
| T13 | Launch from Finder: `open -R …/Release/AIDesk.app`, the user double-clicked `AIDesk.app` | The window opens; the diagnostics show the Finder environment | User: the window opened. Log 09:32:34, PID 24426: `AIDesk: 0.1.0 (1), Release`, `SwiftTerm v1.99.0`, `login shell: /bin/zsh`, `working directory: /`, PATH `/usr/bin:/bin:/usr/sbin:/sbin`, `LANG / LC_ALL / LC_CTYPE / TERM / TERM_PROGRAM: not set`, `other variables: 10` | PASS |
| T14 | Launch from Xcode: the user opened `app/AIDesk.xcodeproj`, chose "Trust & Enable" for the SwiftTerm plugin, ⌘R (scheme AIDesk, My Mac) | The Debug app runs from the IDE | User: the window opened. Log 09:34:50, PID 26488: `AIDesk: 0.1.0 (1), Debug`, `TERM: dumb` (set by the Xcode console), `other variables: 38`. Xcode did not change `project.pbxproj`, the scheme or `Package.resolved`; it created `xcuserdata/` (ignored) | PASS |
| T15 | `git status --short` after the builds, the tests and the Xcode launch | Only the phase's own changes; no build output, user data or tokens | Only source / document changes; `app/build/`, `xcuserdata/`, `.build/` are ignored | PASS |
| T16 | `python3 validation/check_translation.py scan`; `python3 validation/validate_bundle.py` | No new Cyrillic; the plan is consistent | `scan: PASS` (Cyrillic in the new tests is written as `\u{…}` escapes); `"status": "PASS"`, 14 phases | PASS |
| T17 | `Scripts/test.sh` with no arguments and with an unknown suite (self-review of the scripts) | Default `core unit`; an unknown suite fails | After a fix (zsh does not split `${@:-core unit}`): default ran core + unit, PASS; `bogus` → "unknown suite", exit 2 | PASS |
| T18 | PR #3 review fixes: `Scripts/check.sh`; `swift test --filter FixtureProcessRunnerTests` 5 times in a row | Lint, tests and both builds pass; no compiler warnings | "swift format lint: no findings", "layering: …"; 44 Core tests in 7 suites passed; `** TEST SUCCEEDED **`, 12 unit tests in 2 suites; Debug and Release `** BUILD SUCCEEDED **`, no `.swift:…: warning:` lines in the build and test logs; the fixture suite passed 5 of 5 runs | PASS |
| T19 | Negative layering check after the review fix: probe files in `AIDeskCore` with `@preconcurrency import AppKit`, `public import SwiftUI`, `internal import SwiftTerm`, one at a time, then `Scripts/lint.sh` | The script fails for every import form | exit 1 for each of the three probes (before the fix the pattern matched none of them); probe file removed | PASS |
| T20 | `Scripts/test.sh ui` after the review fixes (terminal container, `testClosingTheWindowKeepsTheAppRunning` now waits 3 s for a delayed quit) | Both UI smoke tests pass | With the user's Automation Mode approval: `** TEST SUCCEEDED **`, `Executed 2 tests, with 0 failures` in 14.1 s | PASS |

## PR #3 review fixes (2026-10-14)

Findings of two code reviews of PR #3 at `c933ca6`, fixed in the branch:

- Fixtures run `zsh -f` (also the inner zsh of `spawn-tree.sh`): before, a `.zshenv` changed `FIXTURE_VALUE` even with an empty environment (reproduced with a test `ZDOTDIR`; new test `fixturesIgnoreShellStartupFiles`). `spawn-tree.sh` reads the grandchild PID through a coprocess instead of `sleep 0.2`.
- `FixtureProcessRunner`: every `posix_spawn` setup call is checked (`addchdir_np` returned `ENAMETOOLONG` for a long cwd and the fixture ran in the test's directory; new test); a failed `waitid` / `waitpid` throws `FixtureWaitError` and signals no group.
- `RunLifecycle`: `exited` / `terminated` are accepted from `starting` (the process ended before its identity was read) and from `unknown`; decoding rejects fields `apply` cannot produce. `AgentStatus` decoding goes through the validating initializer.
- `TerminalContainerView`: tracks the attached view itself (a released surface no longer leaves its view under the next one); a new container has no placeholder size, so attaching does not resize the grid to 640×400 and back; the view follows the container without autoresizing deltas and keeps its grid in a zero-size container; a SwiftUI update re-attaches only a different surface; the accessibility value is computed.
- An empty or blank terminal title is stored but does not replace the session title.
- Launch diagnostics show the home directory as `~` (they are logged as public). A refused Quit shows an alert (it also cancels logout / restart). `MonotonicInstant.advanced(by:)` saturates instead of trapping. `Scripts/lint.sh` catches attributed, access-level and kind imports.

## Performance, if measured

Not part of phase 01 (perf-smoke starts in 02). One informational sample of the Release app with the empty start window: RSS 74 MB, 0.0% CPU (`ps`, T12). The phase 00 spike window (AppKit only) had ≈51 MB; the difference is the SwiftUI shell and a `List`. Phase 02 measures this properly in the first perf-smoke row.

## perf-smoke (from phase 02)

Row added to `validation/perf-smoke.md`: no — required from phase 02.

## Code quality

`swift format lint --strict`: no findings (T02). New compiler warnings: none — the app targets build with `SWIFT_TREAT_WARNINGS_AS_ERRORS = YES`, `GCC_TREAT_WARNINGS_AS_ERRORS = YES`, Swift 6 language mode, `SWIFT_STRICT_CONCURRENCY = complete`; `AIDeskCore` builds with `-warnings-as-errors` under SwiftPM (T06). Xcode builds package targets with `-suppress-warnings` (it conflicted with `.treatAllWarnings(as: .error)` in `Package.swift`, which was removed for that reason). Self-review of the phase diff `0dbcc36..HEAD`: done; findings fixed — the `test.sh` default suites (T17), the zsh builtin `log` shadowing `/usr/bin/log` in the documented command, a wrong claim in ADR-006 (`Mutex` is used in test support, not in the app), a vague spike path in a comment. No secrets, tokens or debug code; the temporary accessibility probe test was removed.

## Manual checks

- T08: the user approved the Automation Mode prompt (password / Touch ID) while the agent ran `Scripts/test.sh ui`.
- T13: the user double-clicked `AIDesk.app` (Release) in the Finder window opened by `open -R`. The window showed the terminal host and the launch diagnostics.
- T14: the user opened the project in Xcode, trusted the SwiftTerm plugin and pressed ⌘R.

The Release instance started from Finder (PID 24426) was left running for the user.

## Limitations

- SwiftTerm 1.99.0 has no accessibility on macOS (`AccessibilityService` is a stub): the terminal container is the accessibility element; VoiceOver cannot read the terminal text (RISKS Q25).
- The `AIDeskCore` tests are not part of the `AIDesk` Xcode scheme: Xcode does not expose a local package's test targets to a project scheme (`Scheme AIDeskCore is not currently configured for the test action`). They run with `Scripts/test.sh core` or by opening the package in Xcode.
- UI tests need the user at the Mac for the Automation Mode prompt; `Scripts/check.sh` therefore does not include them.
- `Scripts/verify-dependencies.sh` needs GitHub access.
- The runtime, the launch profile (02.3), the Ctrl+letter normalizer and file-drop text (02.6) and the descendant-tree stop with `FD_CLOEXEC` (02.9) are interfaces and hook points only (by the phase assignment); their tests are phase 02.
