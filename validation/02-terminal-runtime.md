# Validation report 02 — PTY, terminal engine, processes and perf-smoke

Date / commit: 2026-10-14; phase start bff47fd; automated checks at 44bbadf / f069324 and repeated on the final code, manual checks at f07b111, perf-smoke baseline at 70859b4 (see `git log`).
Environment: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB, mains power; Xcode 26.3 (17C529), SDK 26.2, Swift 6.2.4, swift-format 6.2.3; Debug for the tests, Release for perf-smoke.
Engine / CLI versions: SwiftTerm 1.99.0 (2dad6a1); Claude Code 2.1.299 (`~/.local/bin/claude`, updated since phase 00: 2.1.296); Codex CLI 0.162.1 (`/opt/homebrew/bin/codex`); zsh 5.9; `/usr/bin/python3` for two fixtures.
Fixture paths used: test-owned temporary directories (`$TMPDIR/aidesk-tests-*`); for the real CLIs `/private/tmp/aidesk-fixtures/phase-00/proj-a` and `/private/tmp/aidesk-fixtures/phase-00/drop dir/<Cyrillic> 1.png` (created in phase 00; reused because its Claude directory trust already exists, so no new `~/.claude.json` record was needed).
Raw data: `validation/02-terminal-runtime/raw/` (outside Git): perf-smoke JSON, test logs, CLI screens of each step, config checksums.

| ID | Command / steps | Expected result | Actual result | Status |
|---|---|---|---|---|
| T01 | `cd app && Scripts/lint.sh` | No findings; `AIDeskCore` imports no UI framework | "swift format lint: no findings", "layering: AIDeskCore imports no UI framework" | PASS |
| T02 | `Scripts/test.sh core` | Core and test-support tests pass, warnings as errors | 76 tests in 13 suites passed (launch profile, child environment, LANG, dropped paths, login shell probe with a test ZDOTDIR, process tree, exit watcher, descriptors, resource usage, and the phase 01 tests) | PASS |
| T03 | `Scripts/test.sh unit` | App unit and PTY integration tests pass | 46 tests in 6 suites: 41 passed, 5 real-CLI tests skipped without `AIDESK_REAL_CLI` (by design) | PASS |
| T04 | `Scripts/build.sh Debug`, `Scripts/build.sh Release` (both in `Scripts/check.sh`) | Builds without warnings | Both "BUILD SUCCEEDED"; 0 compiler errors / warnings (only the known `appintentsmetadataprocessor` tool line) | PASS |
| T05 | `Scripts/verify-dependencies.sh` | Clean resolve gives the pinned engine | "clean resolve: SwiftTerm 1.99.0 at 2dad6a1…", "Package.resolved unchanged" | PASS |
| T06 | `Scripts/test.sh cli` (`RealCLISmokeTests`, 5 tests) | Both CLIs work interactively through the PTY in the fixture cwd from a Finder environment | 5 passed in 32.6 s — see "Real CLIs" | PASS |
| T07 | Checksums of `~/.claude/settings.json`, `~/.codex/config.toml`, `~/.codex/hooks.json`, `~/.zshrc`, `~/.zprofile` before / after T06 (`shasum -a 256`) | Unchanged | Identical (`raw/config-checksums-*.txt`) | PASS |
| T08 | `Scripts/perf-smoke.sh --phase 02` (three runs), the setup analysis, then `Scripts/perf-smoke.sh --phase 02 --note baseline --record` at 70859b4 | One command, a row; the numbers explained | Baseline row recorded; see "Performance" | PASS |
| T09 | `Scripts/test.sh ui`, run by the user with the Automation Mode approval | 3 UI tests pass, including the new shell session + Quit confirmation test | First run: the new test failed on its own query — "Cancel" matched the alert button and its Touch Bar copy (the app showed the dialog correctly); after scoping the query to the alert window: "Executed 3 tests, with 0 failures" (25.5 s) | PASS |
| T10 | Release `.app` (f07b111) launched by the user with a double-click in Finder; working directory chosen with "Choose…" (Cmd+Shift+G); Shell, Claude, Codex | Diagnostics show the session PATH with `~/.local/bin` and `/opt/homebrew/bin`; all three work in the fixture directory; Quit asks | Confirmed by the user: in the shell `pwd` printed the fixture path and `command -v` found both CLIs; Claude and Codex answered a short request; Shift+Enter gave two lines, Ctrl+C cleared the input. App log (pid 73461): launch PATH `/usr/bin:/bin:/usr/sbin:/sbin`, LANG not set, cwd `/` (a real Finder launch); PATH probe 1.12 s; `claude: ~/.local/bin/claude`, `codex: /opt/homebrew/bin/codex`; session PATH contains `~/.local/bin` and `/opt/homebrew/bin`; session LANG `en_US.UTF-8`; three runs started; "Quit cancelled with 3 live runs", then "Quit: stopping 3 live runs" → the shell exited(1) (SIGHUP), Claude and Codex exited(0) (their own exit on Ctrl+C) | PASS |
| T11 | The user dragged `drop dir/<Cyrillic> 1.png` from Finder onto a Claude and a Codex session | `[Image #N]`, no Enter sent | Confirmed by the user: `[Image #1]` in both, nothing sent | PASS |
| T12 | Mouse selection in a terminal and Cmd+C, pasted into the shell session | The selected text is copied | Confirmed by the user | PASS |

## PTY fixtures and the runtime (T03, `AIDeskTests/RuntimeTests.swift`, `InputTests.swift`)

| Check (phase file) | Test | Result |
|---|---|---|
| Input and exit code | `inputReachesTheProgramAndTheExitCodeIsKept` — `silent.sh`, typed line echoed, events launchRequested → started → exited(0) | PASS |
| Nonzero exit | `nonzeroExitIsAnExitNotAFailure` — `exit-with.sh 3` → exited, code 3, output parsed before the end is reported | PASS |
| Unicode | `unicodeArrivesIntact` — `cat unicode.txt`: Cyrillic, CJK, emoji with ZWJ and a flag, combining, RTL, box drawing | PASS |
| cwd and environment | `runsInTheGivenDirectoryWithItsOwnEnvironment` — a cwd with a space and Cyrillic; `AIDESK_SESSION_ID` / `AIDESK_RUN_ID`, `TERM=xterm-256color`, `TERM_PROGRAM=AIDesk`; `CLAUDECODE`, `ITERM_SESSION_ID`, `DYLD_*`, `XCTest*` of the test process not inherited | PASS |
| Alternate screen | `alternateScreenSurvivesHidingAndRestoresTheNormalScreen` — detach / attach to another window during the alt screen, exit restores the normal buffer | PASS |
| Resize | `resizeReachesTheProgram` — `winch.sh`: 30×100 → `resize` 24×80 → attached to a window: the window's grid, each with SIGWINCH | PASS |
| Burst, hidden | `hiddenBurstDoesNotBlockTheProgramOrTheMainThread` — 200,000 lines (16 MB) in a terminal never shown; finished, longest main-thread gap < 500 ms (Debug), last line on screen when shown | PASS |
| Silent idle | `silentRunStaysRunning` — no events, still running after 1 s | PASS |
| 50 attach / detach | `fiftyAttachDetachCyclesKeepTheRunAndItsState` — two windows, a ticker and an interactive zsh: same leader identity, 2 live runs, no new lifecycle events, ticks consecutive, the unfinished input `echo kept-input` still there and runs on Enter | PASS |
| Child / grandchild / own group, stop | `forcedStopEndsTheOwnTreeAndNothingElse` — `own-group-tree.sh`: survivors none, interrupted with "stop requested", child, grandchild and the own-group process gone, a bystander process of the same user alive, no zombie | PASS |
| Escalation | `forcedStopEscalatesToKill` — the leader traps SIGHUP and SIGTERM: ended by SIGKILL after the grace period | PASS |
| Graceful stop | `gracefulStopPressesCtrlC` (exits with 0 on the 2nd Ctrl+C); `gracefulStopHangsUpAShell` (interactive zsh: SIGHUP, its `sleep` job gone; zsh 5.9 exits with code 1 on SIGHUP) | PASS |
| Ctrl-C is input | `ctrlCIsInputNotAStop` — interrupts `sleep 100` (`$?` 130), the shell keeps running, `exit 3` → code 3 | PASS |
| External signal | `externalSignalIsReportedWithItsName` — `kill -9` from outside → interrupted by SIGKILL, not "stop requested" | PASS |
| Descriptors | `runsInheritOnlyTheirOwnTerminal` — a `/bin/sleep` run started after another run has descriptors exactly 0, 1, 2. **Found and fixed:** before the fix it had 4, 8, 10, 11 (and in another run 14–16): `savedState/data.data` of the app window, QuartzCore `default.metallib`, the Metal shader cache — files system frameworks opened without close-on-exec, passed on by `forkpty` | PASS |
| One start per run | `aRunStartsOnce` — a second `start` of the same run → `spawnFailed(EBUSY)`, still one live run | PASS |
| Failed exec | `unexecutableProgramLeavesNoLiveRun` — exit 127 at once, no live run, the terminal can be discarded | PASS |
| Live run never discarded | `liveRunIsNeverDiscarded` | PASS |
| Selection / Copy | `selectionCopiesTheTerminalText` — `selectAll` + `copy` put the terminal text on the pasteboard (the mouse gesture is T12) | PASS |
| Terminal signals | `terminalSignalsReachTheAdapterAndClipboardAccessIsDenied` — OSC 0/2 titles, OSC 7, OSC 9/99/777, OSC 133, BEL, two denied OSC 52 requests, the codes inside a `cat` file too; the clipboard unchanged | PASS |
| Ctrl+letter normalizer | `ControlKeyNormalizerTests` (Russian layout simulated, the user's input source untouched): Ctrl+C → `CSI 99;5u` (+ release for flags 7), Ctrl+V / Ctrl+J, Shift, Option as Meta on / off; legacy mode, Command, non-letters and a Latin layout left to SwiftTerm; `russianCtrlCReachesTheProgramAsTheLatinKey` through a real key event, the app's key routing and the PTY | PASS |
| Keys and paste | `KeyBytesTests`: Shift+Enter `CSI 13;2u`, Option+Enter `CSI 13;3u` (kitty 1); Option+B `ESC b` with Meta, `∫` without (the setting); paste in `ESC[200~ … ESC[201~`; dropped paths escaped, a newline in a name sent as `$'…\n…'`, no CR / LF byte | PASS |

Also found while writing the tests: the test runner process ignores SIGTERM and children inherit an ignored signal unless it is reset — the `SessionFixture` helper now resets signal masks and dispositions, as SwiftTerm's `forkpty` child does; and the app test bundle must not link `AIDeskTestSupport` (two copies of `AIDeskCore`, `app/docs/BUILD.md`).

## Real CLIs (T06, `AIDeskTests/RealCLISmokeTests.swift`)

Launch through the app's `LoginShellLaunchProfileResolver` with the environment of a launch from Finder (PATH `/usr/bin:/bin:/usr/sbin:/sbin`, launchd variables, no LANG) and the real login shell probe:

- Claude: `/bin/zsh -l -c 'exec "$@"' zsh ~/.local/bin/claude --session-id <uuid>`; Codex: `/bin/zsh -l -c 'exec "$@"' zsh /opt/homebrew/bin/codex --no-daemon -c 'projects={"<fixture>"={trust_level="trusted"}}'`. The leader is the CLI, its cwd is the fixture (`proc_pidinfo`).

| Input | Claude Code 2.1.299 | Codex 0.162.1 |
|---|---|---|
| TUI up (kitty flags) | 5 — PASS | 7 — PASS |
| Typed text | PASS | PASS |
| Shift+Enter, Option+Enter (line breaks) | PASS (three rows in the input) | PASS |
| Option+B (Meta, word back) | PASS (`third Xline`) | PASS |
| Ctrl+C on the Russian layout through the normalizer (clears the input) | PASS | PASS |
| Image paste, Ctrl+V | `[Image #1]` — PASS | `[Image #1]` — PASS |
| Drop of `drop dir/<Cyrillic> 1.png` (handler; the Finder gesture is T11) | `[Image #2]` — PASS | `[Image #2]` — PASS |
| One request ("Reply with only the word OK, a hyphen and the number forty-two in digits.") | `OK-42` — PASS | `OK-42` — PASS |
| Graceful stop (Ctrl+C presses) | exited with code 0, no survivors — PASS | exited with code 0, no survivors — PASS |
| Provider session reference | the exit hint `claude --resume <uuid>` names the preset `--session-id` — PASS | — (taken from the hook in phase 04) |
| Forced stop | — | 7 descendants in 6 process groups (MCP servers, helpers) before; survivors none, nothing left in the session — PASS |

Notes: with only image tokens in the input, Claude's Ctrl+C shows "Press Ctrl-C again to exit" instead of clearing them (CLI behaviour, the first test version assumed otherwise); after Ctrl+C Codex shows its idle logo for about a second, a paste right after it is lost, so the test waits 2 s. Paid requests in the phase: Claude 2, Codex 3 (one per CLI per full run, plus one Codex request in the first, failed version of the test). The user's global Claude hooks (sound, `~/.agentdesk`, iTerm status) also run for these sessions (RISKS Q21).

## Performance

### perf-smoke (P-S)

`cd app && Scripts/perf-smoke.sh --phase 02` (Release, launched like Finder; profile in the header of `validation/perf-smoke.md`); raw JSON in `raw/`.

First three runs (16:32–16:40, before the window placement was fixed; the window opened where it was last, most likely on a 1080p external screen):

| Run | App RSS, MB | App footprint, MB | Descendants RSS, MB (30 processes) | App CPU, % of a core | Descendants CPU, % | Switch p50 / p95 / max, ms | Renderers | After stop |
|---|---|---|---|---|---|---|---|---|
| 1 | 59.6 | 80.9 | 31.6 | 1.03 | 0.46 | 30.8 / 51.4 / 73.2 | 1 | 0 live, 0 zombies |
| 2 | 56.5 | 58.1 | 32.0 | 0.85 | 0.39 | 33.1 / 56.3 / 151.9 | 1 | 0 live, 0 zombies |
| 3 | 59.5 | 58.8 | 31.6 | 0.96 | 0.43 | 30.7 / 50.7 / 73.1 | 1 | 0 live, 0 zombies |

The fourth run (17:01, `--record`) gave 7.84% CPU and 69.6 MB RSS; the row was withdrawn and the difference analysed. The Mac has three screens (built-in Retina XDR at 120 Hz × 2, two 1080p × 1) and the user's background load at the time (a virtual machine ≈108% of a core, WindowServer ≈50%, PhpStorm ≈44%). perf-smoke now puts the window on the primary screen at 1280 × 760 points and records the screen, refresh rate, scale, visibility, terminal grid and load average. Short analysis runs on that screen (10 s warm-up, 20 s sample, `--visible n`):

| Visible session | Screen | App CPU, % of a core | App RSS, MB |
|---|---|---|---|
| a waiting one (`--visible 10`) | Built-in Retina, 120 Hz, × 2 | 0.95 | 60.3 |
| a ticker (the profile) | Built-in Retina, 120 Hz, × 2 | 8.50 | 74.4 |

So the app CPU is the drawing of the one visible terminal with output (SwiftTerm draws with CoreText on the CPU; about 8.5 ms per redraw of a 78 × 43 grid at 2×, 10 redraws per second); the 29 hidden terminals, 4 of them printing, and the runtime stay below 1% together. On a 1080p screen the same profile costs about 1%. The retained memory follows the drawing too (backing store, glyph caches). Recorded as RISKS Q27 for phase 09 (Metal renderer of SwiftTerm, redraw coalescing).

Baseline row (70859b4, primary screen): app RSS 71.5 MB, footprint 90.1 MB, descendants 32.2 MB (30 processes), app CPU 8.53% of a core with the visible ticker, descendants 0.45%, switch p50 / p95 / max 20.8 / 24.5 / 26.3 ms, 1 renderer, load average 5.5, window visible at the start and end of the sample, after the stop 0 live runs and 0 zombies. Against `PERFORMANCE.md`: switch p95 is far below 150 ms; the "about 1% idle" hypothesis is about no output and holds with a waiting terminal visible (0.95%); with a streaming terminal visible on Retina it is 8.5%. Against phase 00 (1 visible + 10 hidden silent PTYs ≈ 58 MB RSS): 30 PTYs cost about the same memory with a waiting terminal visible. The switch time is measured differently from 00.12 (there a socket round trip).

### perf-smoke row

Recorded with `Scripts/perf-smoke.sh --phase 02 --note baseline --record`: the first row of `validation/perf-smoke.md`, the baseline for the next phases. There is no previous row, so no regression analysis applies; compare later rows only on the same screen.

## Code quality

`swift format lint --strict`: no findings. New compiler warnings: none (Swift 6, strict concurrency, warnings as errors in the app targets; `-warnings-as-errors` for the package). Self-review of `git diff bff47fd..HEAD`: done; fixed during it — the order of terminal signals across kinds is approximate (titles via the delegate, the rest via the observer), now stated in `TerminalAdapter`; no debug output, no secrets, no user paths in the committed code except the documented fixture default.

## Manual checks

Done by the user on 2026-10-14 with the instructions of the handoff ("Running and manual checks"): T09 UI tests with the Automation Mode approval, T10 the Finder launch with Shell / Claude / Codex and the Quit dialog, T11 the drag of a PNG from Finder onto both CLIs, T12 the mouse selection and Cmd+C — all PASS (table above). Each used one short request per CLI.

## Review fixes (PR #4)

After two reviews of 42a7220 (problems and fixes: `handoffs/02-terminal-runtime.md`, "Review fixes"). Commands from `app/`, 2026-10-14, the same Mac and Xcode as above:

| Check | Command | Result | Status |
|---|---|---|---|
| Lint | `Scripts/lint.sh` | no findings; AIDeskCore imports no UI framework | PASS |
| Core | `Scripts/test.sh core` | 79 tests in 13 suites passed (new: the CLI wrapper keeps the probed PATH and the directory under `/bin/zsh` and `/bin/bash` with the system's `/etc/zprofile`, refuses a missing directory; `forget()` during a probe) | PASS |
| App | `Scripts/test.sh unit` | 52 tests in 7 suites: 47 passed, 5 real-CLI tests skipped by design (new: leftovers of a leader killed from outside are counted, kept from Close and stopped; a missing directory is refused at the start; the graceful timeout includes the key presses; Stop while resolving; Close right after the start; a failed start) | PASS |
| The other reviewer's reproduction tests | `app/build/review/ReviewRegressionTests.swift`, copied into `AIDeskTests` for one run (`-only-testing:AIDeskTests/ReviewRegressionTests`), then removed | 3 of 3 passed: missing cwd, Stop while resolving, Stop after the leader's exit | PASS |
| Builds | `Scripts/build.sh Debug`, `Scripts/build.sh Release` | succeeded, no warnings | PASS |
| `Scripts/check.sh` | full run | lint and core passed; the unit step failed once in `hiddenBurstDoesNotBlockTheProgramOrTheMainThread` (main-thread gap 1.02 s, limit 0.5 s), then passed once and failed once (0.52 s) alone, while the Mac had a load average of 12–20 (an IDE, Spotlight indexing, a VM and Docker). The measured burst runs no code these fixes changed; the same suite passed in the run above | FLAKY under load |

Not re-run: UI tests, real CLIs, perf-smoke (the stop and launch paths changed, the rendering path did not). Run `Scripts/test.sh cli` and `Scripts/test.sh ui` before the merge to see Claude and Codex through the new wrapper.

## Limitations

- Sleep / wake and a UI crash with live PTYs are not checked (phase 10).
- `SessionRuntime.resize` changes only a terminal that no window shows; an attached one follows its container (SwiftTerm's `resize(cols:rows:)` soft-resets the terminal).
- A run that cannot be executed reports `exited(127)`, not `failed`: the fork succeeded; the resolver checks the executable before.
- The perf-smoke switch time includes up to ~1 ms of polling for SwiftUI's update; it measures the window's draw on the main thread, not the GPU frame.
- Only one version of each CLI is checked; Claude Code updated itself from 2.1.296 to 2.1.299 between phases 00 and 02 and passed the same matrix.
- perf-smoke numbers depend on the screen and on the user's background load; the row records both. A streaming visible terminal on Retina costs 8.5% of a core (Q27, phase 09).
- Session LANG follows the app's locale (English UI, system region): `en_US.UTF-8` on the target Mac, not the Russian system language.
