# Building, testing and running AIDesk

Verified on 2026-10-14 (phase 01) on the target Mac: Apple M2 Pro, macOS 15.7.4 (24G517), Xcode 26.3 (17C529), Apple Swift 6.2.4, MacOSX SDK 26.2, `swift format` 6.2.3 (part of the Xcode toolchain). Commands run from `app/`; Git runs from the repository root.

## Layout

| Path | What it is |
|---|---|
| `AIDesk.xcodeproj` | The Xcode project; shared scheme `AIDesk`. Folders are file-system synchronized: a new file in `AIDesk/`, `AIDeskTests/` or `AIDeskUITests/` is part of its target without editing the project |
| `AIDesk/` | The app target: SwiftUI shell (`App/`, `Shell/`) and the AppKit terminal host (`Terminal/`) |
| `Packages/AIDeskCore/` | Local Swift package. `AIDeskCore` — the domain: IDs, state, events and the interfaces of the runtime, terminal, store, agents, attention, files and Git; Foundation only. `AIDeskTestSupport` — fixture process runner, manual clock, sequential IDs |
| `AIDeskTests/` | Unit tests of the app target (Swift Testing, hosted in the app) |
| `AIDeskUITests/` | UI smoke tests (XCTest / XCUIAutomation) |
| `Fixtures/` | Deterministic test programs (`Fixtures/README.md`) |
| `Scripts/` | Build, lint, test and dependency scripts |
| `build/` | Everything the scripts produce: derived data, cloned packages, logs. Ignored by Git; `rm -rf app/build` removes only this build output |

## Commands

| Task | Command | Notes |
|---|---|---|
| All phase checks | `Scripts/check.sh` | lint, Core tests, unit tests, Debug and Release builds (about 1 min warm). UI tests and the network check of the pins are separate |
| Lint | `Scripts/lint.sh` | `swift format lint --strict` with no findings; `AIDeskCore` must not import SwiftUI / AppKit / SwiftTerm |
| Build | `Scripts/build.sh Debug` / `Scripts/build.sh Release` | Prints the `.app` path: `build/DerivedData/Build/Products/<configuration>/AIDesk.app` |
| Core tests | `Scripts/test.sh core` | `swift test -Xswiftc -warnings-as-errors` in `Packages/AIDeskCore` |
| App unit tests | `Scripts/test.sh unit` | `xcodebuild test … -only-testing:AIDeskTests` |
| UI tests | `Scripts/test.sh ui` | Needs Automation Mode, see below |
| Pins, clean | `Scripts/verify-dependencies.sh` | Resolves into an empty directory from `Package.resolved` only; checks SwiftTerm `1.99.0` at `2dad6a1`; needs GitHub access |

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
- The window shows the launch diagnostics (allow-listed values only; the rest of the environment is only counted). The same values are in the unified log:

  ```sh
  /usr/bin/log show --last 10m --info --predicate 'subsystem == "dev.aidesk.AIDesk"'
  ```

  A Finder launch shows PATH `/usr/bin:/bin:/usr/sbin:/sbin`, `LANG: not set`, `working directory: /`.
- Closing the window does not quit the app (ADR-002); quit with ⌘Q.

## App identity and signing

- Bundle identifier `dev.aidesk.AIDesk` (tests: `dev.aidesk.AIDeskTests`, `dev.aidesk.AIDeskUITests`); version `0.1.0 (1)`.
- Deployment target macOS 15.0, `ARCHS = arm64`, no App Sandbox, no Hardened Runtime, ad-hoc signature (ADR-006). Both configurations keep `get-task-allow`, so Instruments can attach to the Release build; distribution signing is phase 12.
- Data locations (none are created yet): `~/Library/Application Support/AIDesk/` (`AppPaths`: `metadata.sqlite`, `transcripts/`, `checkpoints/`, `diagnostics/`) and `~/Library/Caches/dev.aidesk.AIDesk/`.

## Dependencies

| Package | Requirement | Resolved | Why |
|---|---|---|---|
| SwiftTerm | exact `1.99.0` (`AIDesk.xcodeproj`) | `2dad6a1e516f755bed77cf9bbd09455062f54758` | Terminal engine, ADR-003 |
| swift-argument-parser, swift-png, h | through SwiftTerm | 1.8.2, 4.5.1, 1.0.1 (`Package.resolved`) | SwiftTerm's own tools; not linked into the app |

The lock file is `AIDesk.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`. `AIDeskCore` has no dependencies. GRDB (ADR-004) is added in phase 05.

To change a pin: change the requirement in Xcode (Package Dependencies), resolve, update `expected_version` / `expected_commit` in `Scripts/verify-dependencies.sh`, run it and the phase checks, and update the ADR that names the version.
