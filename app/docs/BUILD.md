# Building, testing and running AIDesk

Verified on 2026-10-14 (phases 01–03), 2026-10-15 (phases 14, 04 and 05) and 2026-10-16 (phase 06) and 2026-10-20 (phases 07 and 08) on the target Mac: Apple M2 Pro, macOS 15.7.4 (24G517), Xcode 26.3 (17C529), Apple Swift 6.2.4, MacOSX SDK 26.2, `swift format` 6.2.3 (part of the Xcode toolchain). Commands run from `app/`; Git runs from the repository root.

## Layout

| Path | What it is |
|---|---|
| `AIDesk.xcodeproj` | The Xcode project; shared scheme `AIDesk`. Folders are file-system synchronized: a new file in `AIDesk/`, `AIDeskTests/` or `AIDeskUITests/` is part of its target without editing the project |
| `AIDesk/` | The app target: SwiftUI shell (`App/`, `Shell/`), the design tokens and Islands components (`Design/`, phase 14), the AppKit terminal host (`Terminal/`), the agent events and attention (`Agents/`, phase 04), the files: tree, search, documents, watcher and editor (`Files/`, phase 06) and Git: the workspace's Git state, the Changes tab, the diff and the worktree sheet (`Git/`, phase 07) |
| `AIDeskHook/` | The `aidesk-hook` command-line target (phase 04): built with the app and copied into `AIDesk.app/Contents/MacOS/` by the app's "Embed Hook Command" phase (signed on copy); Foundation only, no package dependency |
| `Packages/AIDeskCore/` | Local Swift package. `AIDeskCore` — the domain: IDs, state, events and the interfaces of the runtime, terminal, store, agents, attention, files and Git, plus the UI-free runtime parts (launch profile, process tree, exit watcher) and the terminal recordings (`Transcript/`, phase 05); Foundation and Darwin only. `AIDeskStore` (phase 05) — the SQLite store on GRDB (migrations, `SQLiteSessionStore`, the `projects.json` import); the only target that imports GRDB. `AIDeskSyntax` (phase 06, ADR-011) — the syntax highlighter on tree-sitter and ten grammars; the only target that imports them; the grammars' query files come with their resource bundles (`TreeSitterPHP_TreeSitterPHP.bundle` and so on, copied into the app's Resources). `AIDeskTestSupport` — fixture process runners, manual clock, sequential IDs, temporary Git repositories (`GitFixture`, phase 07), for the package tests. Its own lock file `Package.resolved` pins GRDB for `swift test` |
| `AIDeskTests/` | Unit and PTY integration tests of the app target (Swift Testing, hosted in the app); `RealCLISmokeTests` run only with `Scripts/test.sh cli` |
| `AIDeskUITests/` | UI smoke tests (XCTest / XCUIAutomation) |
| `Fixtures/` | Deterministic test programs, PTY fixtures included (`Fixtures/README.md`); the Python ones need `/usr/bin/python3` (Xcode command line tools) |
| `Scripts/` | Build, lint, test and dependency scripts |
| `build/` | Everything the scripts produce: derived data, cloned packages, logs. Ignored by Git; `rm -rf app/build` removes only this build output |

## Commands

| Task | Command | Notes |
|---|---|---|
| All phase checks | `Scripts/check.sh` | lint, Core tests, unit tests, Debug and Release builds (about 1 min warm). UI tests and the network check of the pins are separate |
| Lint | `Scripts/lint.sh` | `swift format lint --strict` with no findings; `AIDeskCore` must not import SwiftUI / AppKit / SwiftTerm |
| Build | `Scripts/build.sh Debug` / `Scripts/build.sh Release` | Prints the `.app` path: `build/DerivedData/Build/Products/<configuration>/AIDesk.app` |
| Core tests | `Scripts/test.sh core` | `swift test -Xswiftc -warnings-as-errors` in `Packages/AIDeskCore`: `AIDeskCoreTests` (the file workspace of phase 06 in temporary folders), `AIDeskStoreTests` (SQLite in temporary directories), `AIDeskSyntaxTests` (every highlighted language), `AIDeskTestSupportTests` |
| App unit tests | `Scripts/test.sh unit` | `xcodebuild test … -only-testing:AIDeskTests` |
| UI tests | `Scripts/test.sh ui` | Needs Automation Mode, see below. Each test gives the app its own data directory (`--data-root`) with temporary project folders; seeded sessions run `Fixtures/silent.sh`. The phase 02–03 tests run twice, in the light (`LaunchSmokeTests`, `TabsUITests`) and the dark theme (`…Dark`); `IslandsUITests` checks the Appearance menu, the top bar and the gaps; `AttentionUITests` (both themes, phase 04) plays a waiting agent in another project through `Fixtures/agent-events.sh` and the real `aidesk-hook` and checks the badge, the Attention section, the banner, the recorded notice and ⇧⌘U; `PersistenceUITests` (both themes, phase 05) quits with three seeded sessions ("Stop and Quit"), relaunches on the same data and checks the restored tabs, the History label and banner, that no run started, and New Run; `FilesUITests` (both themes, phase 06, rewritten in phase 10 for save as you type) opens a file from the tree editable, types and waits for the autosave, follows an external change, shows the conflict banner (the autosave waits, File → Save writes nothing) and reloads, opens a file with Find File, quits right after typing without a question (written first), and brings back a conflict left at a crash as a draft (Restore Changes → the conflict → Overwrite); `GitUITests` (both themes, phase 07) makes a repository in the test's project folder, checks the Changes tab's staged / changed / untracked groups and a diff, then creates a worktree with a new branch through File → New Session in Worktree… and checks the header's environment and branch and that the shared folder's status is unchanged. `ReorderUITests` (both themes, phase 16) drags a project row and a tab with the mouse and checks both orders after a restart; `Scripts/test.sh ui-reorder` runs it alone with the top bar's window drag. The tests that read the side panel's counters launch with `--side-panel session` (`UITestData`) |
| Recovery | `Scripts/test.sh recovery` | Phase 10 (`Scripts/recovery.py`): builds Debug and starts whole app processes, each on a temporary data directory: a second copy on the same data quits at once and writes nothing (RISKS Q34); a copy that cannot open the lock file runs on memory only and touches nothing of the data; `kill -9` of the app ends its runs' programs, the next launch restores the sessions with the runs interrupted and starts nothing; the killed copy's event socket is removed and a hook of an agent started after the restart is accepted. Signals only the processes it started |
| Window pictures | `Scripts/test.sh snapshots` | Opt-in: renders the window in both themes (default and minimum size, split, both side columns hidden, "All N", Cmd+K, no project, the problem banner, Settings; the files and editor of phase 06; the Changes tab, a PHP diff, the grouped changes, a folder without Git and the worktree sheet of phase 07; the components of phase 15) into `validation/14-design-system/raw/snapshots/`, or `AIDESK_SNAPSHOT_DIR` (not in Git). Phase 15 puts each picture next to its prototype board with `design/scripts/compare.py` (the boards rendered from `design/prototype/`). The window has the app's style and is drawn from its layer tree inside the test process, the terminals on top of it, so no screen recording permission is needed. For the visual comparison, not a behaviour test |
| Real CLIs without a request | `Scripts/test.sh cli-look` | Opt-in (phase 15): Claude Code and Codex in the CLI fixture project, a draft typed and never sent, a live theme switch and a font size change; pictures and measurements in `validation/15-product-design/raw/cli/` (not in Git). No model request |
| Design contrast | `python3 design/scripts/contrast.py` | Every pair the token notes of `design/system/tokens.json` name, in both themes; the same pairs run in `DesignTokensTests` |
| Real CLIs in both themes | `Scripts/test.sh cli-theme` | Opt-in (phase 14): Claude Code and Codex started in the light and the dark theme in the CLI fixture project, one short paid request each, then a live theme switch; pictures and contrast measurements in `validation/14-design-system/raw/cli/` (not in Git). Never part of `check.sh` |
| Real CLI resume | `Scripts/test.sh cli-resume` | Opt-in (phase 05): Claude Code and Codex through the app's own path with a SQLite database in a temporary directory: one short paid turn each, the CLI's exit, a new `AppModel` on the same database (the restart), the history, `startNewRun(resuming:)` (`claude --resume`, `codex resume`) and Claude's `/clear`. Phase 08 adds the session's timeline (the turn as a measured task, history and resume rows, no reattach) and a resume of a random conversation ID (refused, said as a failed resume; no request), and `claudeFollowsClearAndARefusedResumeIsSaidWithoutARequest` (Claude without a prompt: `/clear` and a random ID; no request to the model), screens in `validation/08-timeline-history/raw/cli/`. Screens in `validation/05-persistence-history/raw/cli/` (not in Git). Never part of `check.sh` |
| Real CLI attention | `Scripts/test.sh cli-attention` | Opt-in (phase 04): Claude Code and Codex through the app's own path (`AppModel`, event socket, adapters, `aidesk-hook`), one short paid turn each that asks for a permission (Claude: `--permission-mode default`, Bash `/usr/bin/touch`; Codex: read-only sandbox with `on-request` approvals for that launch), is approved with Enter and finishes; then the CLI's own exit. Screens, OSC codes and Claude's `--debug-file` log in `validation/04-attention/raw/cli/` (not in Git). Never part of `check.sh` |
| Real CLI smoke | `Scripts/test.sh cli` | Opt-in: runs the login shell startup files, the installed Claude Code and Codex and one short paid request per CLI in `AIDESK_CLI_FIXTURE` (default `/private/tmp/aidesk-fixtures/phase-00/proj-a`, whose Claude trust exists). Never part of `check.sh`. Screens of each step go to `validation/02-terminal-runtime/raw/cli-screens/` (not in Git) |
| perf-smoke | `Scripts/perf-smoke.sh [--phase NN] [--note text] [--record]` | P-S of `PERFORMANCE.md`: builds Release, launches it like Finder with `--perf-smoke`; the app puts its window on the primary screen at a fixed size and runs about 5.5 min (since phase 14 10 theme switches with the app's CPU before / after them; since phase 04 5 busy agents — `Fixtures/agent-load.sh`, title spinners and hook events — with the app's CPU before, during and after) — do not cover it or use the Mac meanwhile; prints the `validation/perf-smoke.md` row, `--record` appends it; the JSON stays in `build/perf-smoke/`. For analysis the app also takes `--warmup s`, `--sample s`, `--visible n` (see `AIDesk/Diagnostics/PerfSmoke.swift`) |
| File measurements | `Scripts/perf-files.sh` | Phase 06: builds Release, writes a project of about 58 000 files (vendor, node_modules, a 1 MB PHP file, a 6 MB JSON, a 12 MB dump) in a temporary folder and launches the app like Finder with `--data-root <tmp> --perf-files <result.json> --perf-project <folder>`: the tree's root, `vendor` and `node_modules`; Find File's index and 20 searches; opening the large files (to the text and to the first coloured page) with the main thread's longest stall and the memory; 20 edits; a storm of 25 000 file changes written by another process (the watcher's reports, the listings, the app's CPU). About a minute after the build; keep the window on screen. Prints the result; the JSON stays in `build/perf-files/` |
| Git measurements | `Scripts/perf-git.sh` | Phase 07: builds Release, writes a repository of about 40 000 tracked files (300 changed, 200 new, a changed 2 MB PHP file, a changed 6 MB dump) and five small ones in a temporary folder, with a Git home of their own, and launches the app like Finder with `--data-root <tmp> --perf-git <result.json> --perf-repos <folder>`: the status in the Changes tab (the first and five more), three diffs (small, 2 MB, above the 4 MB limit), an agent writing 20 files every 100 ms and running `git add` every 2 s for 30 s (statuses, Git commands, CPU, failed adds), five closed projects changing for 30 s, then 30 s of quiet. About two and a half minutes after the build; keep the window on screen. Prints the result; the JSON stays in `build/perf-git/` |
| Timeline measurements | `Scripts/perf-timeline.sh [events]` | Phase 08: builds Release and launches it like Finder with `--data-root <tmp> --perf-timeline <result.json> --fixtures <Fixtures> --timeline-events <n>` (default 5000): a Claude session with n logged events and 50 notes — its Timeline tab opened five times (to the rows drawn), every row scrolled, ten searches, 200 events arriving at 20 a second (app CPU, the main thread's longest stall, memory); then five fixture agents with a task open each and the app's CPU over 30 s with one shown (Files / Timeline tab) and with a shell shown. About three minutes; keep the window on screen. Prints the result; the JSON stays in `build/perf-timeline/` |
| Launch with 1000 sessions | `Scripts/perf-store.sh` | Phase 05: builds Release, seeds a temporary data directory with 50 projects and 1000 sessions (`--seed-store 50x20`), then launches the app like Finder three times on it and three times on an empty one (`--perf-launch`): the time from the process start to the restored state and the drawn window, the memory; nothing starts in a session |
| Pins, clean | `Scripts/verify-dependencies.sh` | Checks that SwiftTerm is exactly `1.99.0` in the project and that every package of `Packages/AIDeskCore/Package.swift` (GRDB and the 12 of the highlighter) is an exact requirement pinned at the same version and commit in both lock files, then resolves into an empty directory from `Package.resolved` only and checks each checkout's commit; needs GitHub access |

Logs: `build/logs/<name>.log`. The scripts print the errors, warnings and the result line.

The underlying `xcodebuild` call (what the scripts run):

```sh
xcodebuild build -project AIDesk.xcodeproj -scheme AIDesk -configuration Release \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath build/DerivedData \
  -skipPackagePluginValidation
```

- Scheme `AIDesk`: Build — the app; Test — `AIDeskTests`, `AIDeskUITests`; Run — Debug; Profile / Archive — Release. Destination `platform=macOS,arch=arm64`.
- `-skipPackagePluginValidation`: SwiftTerm 1.99.0 has a build-tool plugin (`SwiftTermBuildInfoPlugin`) that writes `SwiftTermBuildInfo.swift` / `SwiftTermTerminfo.swift` from the checkout's Git tag and commit and its terminfo entry; SwiftPM runs it in a sandbox with the checkout read-only. The source at `2dad6a1` was read in phase 01. `xcodebuild` refuses unapproved plugins; the flag approves it for one build, without changing the Xcode defaults.
- The `AIDeskCore` tests are not in the `AIDesk` scheme: Xcode does not expose the test targets of a local package to the project's schemes. Run them with `Scripts/test.sh core`, or open `Packages/AIDeskCore/Package.swift` in Xcode.
- `AIDeskTests` does not link `AIDeskTestSupport`. With a second package product in the test bundle Xcode builds `AIDeskCore` once more as a dynamic framework for it: the tests then see two copies of every domain type, and an incremental build compiled them against a stale copy (phase 02). The app tests have their own `FixturePaths` (`AIDeskTests/TestPaths.swift`).

## Warnings

The app targets are built with `SWIFT_TREAT_WARNINGS_AS_ERRORS = YES` and `GCC_TREAT_WARNINGS_AS_ERRORS = YES`, Swift 6 language mode, `SWIFT_STRICT_CONCURRENCY = complete`. Xcode builds package targets with `-suppress-warnings`, so warnings of `AIDeskCore` are checked by the SwiftPM build in `Scripts/test.sh core` (`-warnings-as-errors`). The line `appintentsmetadataprocessor … warning: Metadata extraction skipped. No AppIntents.framework dependency found.` in the build log is a tool message, not a compiler warning.

## Xcode

1. Open `app/AIDesk.xcodeproj`, scheme `AIDesk`, destination My Mac.
2. On the first build Xcode asks to trust the `SwiftTermBuildInfoPlugin` of SwiftTerm: choose "Trust & Enable" (stored per user by Xcode; it is the same plugin as above).
3. ⌘R runs the Debug app, ⌘U runs the app unit tests and the UI tests.

## UI tests and Automation Mode

macOS enables Automation Mode for UI tests only after the user's password or Touch ID (`automationmodetool` reports "This device requires user authentication to enable Automation Mode"). Run `Scripts/test.sh ui` (or ⌘U in Xcode) while at the Mac and approve the system prompt. Without the approval the runner fails with "Timed out while enabling automation mode". Do not change this system setting for the user (`automationmodetool enable-automationmode-without-authentication` needs administrator rights and turns the prompt off for every UI test runner).

## Running

- From Finder: build Release, `open -R build/DerivedData/Build/Products/Release/AIDesk.app`, then double-click `AIDesk.app` in the Finder window. `open` from a terminal passes the terminal's environment to the app, so it is not a Finder launch.
- Projects (phase 03): "Add Project…" (sidebar +, File or Project menu) adds a folder; the list is saved in `projects.json` (ADR-009). A session (Shell, Claude Code, Codex: "+ Session", Cmd+T, or the buttons of an empty project) starts in the project's folder and becomes a tab. Tabs: click, Cmd+1…9, Cmd+Shift+[ / ]; "All N" / Cmd+E lists the project's sessions, Cmd+K searches every project; Cmd+W hides a tab (the process keeps running); Cmd+D / Cmd+Shift+D open / close the split; Cmd+Option+↑ / ↓ switch projects; Cmd+B the side panel. Stop, Force Stop, Archive, Rename and Delete are in the Session menu, the tab's context menu and the pane's ⋯ menu; Stop asks first. Terminal → Use Option as Meta Key is the Option setting. Quit with live sessions asks first.
- The window shows the launch diagnostics (allow-listed values only; the rest of the environment is only counted) and, after the login shell probe, the launch profile: session PATH, probe time, the `claude` / `codex` paths and the session LANG. The same values are in the unified log:

  ```sh
  /usr/bin/log show --last 10m --info --predicate 'subsystem == "dev.aidesk.AIDesk"'
  ```

  A Finder launch shows PATH `/usr/bin:/bin:/usr/sbin:/sbin`, `LANG: not set`, `working directory: /`.
- Closing the window does not quit the app (ADR-002); quit with ⌘Q.

## A beta build for the user

What a zip handed to the user went through in phase 11 (the release of phase 12 adds signing and notarization):

1. `Scripts/check.sh` green: lint, the core and app tests, the Debug and the Release build.
2. After a change of the UI: `Scripts/test.sh ui` (the user approves Automation Mode); after a change of the runtime or the terminal: the touched perf profiles (`PERFORMANCE.md`) and a perf-smoke row.
3. A database migration in the change: say so before the user's first launch, with the folder to copy (`ditto ~/Library/Application\ Support/dev.aidesk.AIDesk ~/Desktop/aidesk-backup-<date>`); without one, the copy is still advised.
4. The build number raised when the user should tell builds apart (`CURRENT_PROJECT_VERSION`).
5. `codesign --verify --deep --strict` of the Release app, then `ditto -c -k --keepParent build/DerivedData/Build/Products/Release/AIDesk.app build/AIDesk-beta-<commit>.zip` and its SHA-256 in the handoff.
6. The user's short check of what changed (`docs/USER-GUIDE.md`), recorded in the phase's validation.

## App identity and signing

- Bundle identifier `dev.aidesk.AIDesk` (tests: `dev.aidesk.AIDeskTests`, `dev.aidesk.AIDeskUITests`); version `1.0.0 (4)` (the build number raised for each zip the user should tell apart: 2 after the second beta day, F22; 3 for phase 16; 4 after its drag was fixed).
- Deployment target macOS 15.0, `ARCHS = arm64`, no App Sandbox, no Hardened Runtime, ad-hoc signature (ADR-006). Both configurations keep `get-task-allow`, so Instruments can attach to the Release build; distribution signing is phase 12.
- Data locations: `~/Library/Application Support/dev.aidesk.AIDesk/` (`AppPaths`): `metadata.sqlite` with its `-wal` / `-shm` (phase 05, 0600; ADR-004), `transcripts/<SessionID>/<RunID>/` (phase 05, the terminal recordings, 0700 / 0600; since phase 11 kept within 2 GB and 90 days, both settings, and the folder excluded from Time Machine by its own attribute, set at every launch that opens the store), `projects.imported-<UTC time>.json` (the phase 03 `projects.json` after its one import, kept), `sockets/events-<pid>.sock` while the app runs (phase 04, the agent event socket; the user's temporary directory when the path is too long), later `diagnostics/`; caches in `~/Library/Caches/dev.aidesk.AIDesk/`. UI tests use `--data-root`, perf-smoke a temporary directory of its own, the unit-test host memory only; none of them reads the user's data.
- Launch options for tests and measurements (`AIDesk/Diagnostics/LaunchOptions.swift`, `PerfSmoke.swift`, `PerfLaunch.swift`): `--data-root <dir>` (the database, the recordings and a `projects.json` to import in `<dir>`, the theme choice in `<dir>/preferences.plist`), with it `--seed-store <projects>x<sessions>` (phase 05: an empty database filled with test data) and `--perf-launch <result.json>` (phase 05: restore, measure, quit), with it `--fixtures <dir>`, `--seed-fixture-sessions <n>`, `--seed-records <n>`, `--window-size <w>x<h>`; `--appearance system|light|dark` (phase 14: the theme for this launch; a choice in the menu is then not stored); `--side-panel files|changes|session|timeline` (phases 06–08: the side panel's tab at launch); with `--data-root`, `--perf-files <result.json> --perf-project <folder>` (phase 06: the file measurements); with `--data-root`, `--perf-git <result.json> --perf-repos <folder>` (phase 07: the Git measurements); with `--data-root`, `--perf-timeline <result.json> --fixtures <dir> [--timeline-events n]` (phase 08: the timeline measurements); with `--data-root`, `--seed-agent-sessions <n>` (phase 04: Claude Code sessions in the second project running `agent-events.sh <dir>/agents/Agent <k>`); `--notifications record|system` (phase 04: `record` keeps notices and the Dock counter in memory, the default for `--data-root`, perf-smoke and the unit-test host); `--perf-smoke <result.json> --fixtures <dir>`; with `--data-root`, `--already-running-quietly` (phase 10: a second copy says so on stderr instead of an alert). Every launch with data takes `<data root>/AIDesk.lock` first (phase 10); a copy that finds it held hands over and quits. The agent event socket goes under `--data-root`, a private temporary directory for perf-smoke, none in the unit-test host.
- Settings (phase 04): AIDesk → Settings… (⌘,), kept in the user defaults (`hooks.claude`, `hooks.codex`, `notifications`, `notifications.sound`, `dock.badge`, each `true` / `false`; a file in `--data-root` for tests). Notifications use UserNotifications: macOS asks for the permission the first time a notice is due.
- The theme (View → Appearance, phase 14) is a user preference: `defaults read dev.aidesk.AIDesk appearance` (`system`, `light`, `dark`); tests, the unit-test host and perf-smoke never write it.

## Dependencies

| Package | Requirement | Resolved | Why |
|---|---|---|---|
| SwiftTerm | exact `1.99.0` (`AIDesk.xcodeproj`) | `2dad6a1e516f755bed77cf9bbd09455062f54758` | Terminal engine, ADR-003 |
| GRDB.swift | exact `7.11.1` (`Packages/AIDeskCore/Package.swift`) | `b83108d10f42680d78f23fe4d4d80fc88dab3212` | SQLite store of `AIDeskStore`, ADR-004 (phase 05) |
| SwiftTreeSitter | exact `0.25.0` | `08ef81eb8620617b55b08868126707ad72bf754f` | The Swift wrapper of tree-sitter for `AIDeskSyntax`, ADR-011 (phase 06) |
| tree-sitter | exact `0.25.10` | `da6fe9beb4f7f67beb75914ca8e0d48ae48d6406` | The parser runtime (C) |
| tree-sitter-php | exact `0.24.2` | `5b5627faaa290d89eb3d01b9bf47c3bb9e797dea` | PHP grammar and queries |
| tree-sitter-javascript | exact `0.23.1` | `3a837b6f3658ca3618f2022f8707e29739c91364` | JavaScript / JSX |
| tree-sitter-typescript | exact `0.23.2` | `f975a621f4e7f532fe322e13c4f79495e0a7b2e7` | TypeScript and TSX |
| tree-sitter-json | exact `0.24.8` | `ee35a6ebefcef0c5c416c0d1ccec7370cfca5a24` | JSON |
| tree-sitter-yaml | exact `0.7.0` | `b733d3f5f5005890f324333dd57e1f0badec5c87` | YAML |
| tree-sitter-markdown | exact `0.5.3` | `f969cd3ae3f9fbd4e43205431d0ae286014c05b5` | Markdown (block and inline) |
| tree-sitter-bash | exact `0.25.0` | `56b54c61fb48bce0c63e3dfa2240b5d274384763` | shell |
| tree-sitter-swift | exact `0.7.3-with-generated-files` | `31d17fe7e818a2048c808b5c6fdc2dc792f4f5b5` | Swift |
| tree-sitter-css | exact `0.23.2` | `c0d581e32d183a536731ed6c3a72758b27e20411` | CSS |
| tree-sitter-html | exact `0.23.2` | `5a5ca8551a179998360b4a4ca2c0f366a35acc03` | HTML |
| swift-argument-parser, swift-png, h | through SwiftTerm | 1.8.2, 4.5.1, 1.0.1 (`Package.resolved`) | SwiftTerm's own tools; not linked into the app |

The lock files are `AIDesk.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved` (the app) and `Packages/AIDeskCore/Package.resolved` (`swift test`). `AIDeskCore` has no dependencies; `AIDeskStore` depends on GRDB; `AIDeskSyntax` on SwiftTreeSitter, tree-sitter and the grammars. The grammar packages declare test-only dependencies of their own (SwiftTreeSitter under two URLs); SwiftPM does not resolve them for a dependency, so they are not in the lock files. Some grammar releases drop their scanner from the build (ADR-011, RISKS Q35): update a grammar only with `Scripts/test.sh core` and `verify-dependencies.sh`.

To change a pin: change the requirement in Xcode (Package Dependencies), resolve, update `expected_version` / `expected_commit` in `Scripts/verify-dependencies.sh`, run it and the phase checks, and update the ADR that names the version.
