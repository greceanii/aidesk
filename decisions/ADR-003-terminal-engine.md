# ADR-003 — Terminal engine and version

Date: 2026-10-13
Status: accepted
Phase: 00

## Context and requirement

A ready-made embeddable terminal for AppKit is needed (R02, R06), compatible with the TUIs of Claude Code and Codex CLI: line break (Shift+Enter / Option+Enter), Option as Meta, image paste, drag-and-drop of a path, Unicode, alternate screen, resize; app access to the OSC 0/2/7/9/99/133/777 and BEL signals; a cheap state for a hidden terminal.

## Options

1. **SwiftTerm 1.99.0** (MIT, Swift, AppKit `TerminalView` / `LocalProcessTerminalView`). Verified by the spike with Claude Code 2.1.296 and Codex 0.162.1. The version is a "preview before 2.0": a new IO pipeline (output parsing off the main thread), the kitty keyboard protocol, `observeOscEvents`, OSC 133 / 7501, bracketed paste. In 1.99 the kitty keyboard was reworked (PR "Kitty2") and `keyboardEnhancementFlags` was added; without the kitty protocol Shift+Enter is indistinguishable from Enter. The 1.19.x line was not checked in the spike.
2. **libghostty** — a working embedding example in cmux, but a Zig build and a C API; noticeably more expensive to integrate. Step 00.13 was not performed: SwiftTerm has no blocking defect.

## Decision

SwiftTerm **1.99.0**, `exact` in SwiftPM, commit `2dad6a1e516f755bed77cf9bbd09455062f54758` (2026-10-08). Moving to 2.0.x is a separate change after the release (the 2.0 API is already used, the migration is expected to be small).

How to use it (confirmed by the spike):

- A session owns a `LocalProcessTerminalView` (process + terminal state); a window only attaches / detaches the view. A hidden view keeps receiving and parsing output; the renderer draws only the view in the window.
- Signals: `observeOscEvents` (all OSC, asynchronously), `setTerminalTitle` / `hostCurrentDirectoryUpdate` / `processTerminated` via `processDelegate`, BEL — via a `terminalDelegate` proxy (the BEL handler in SwiftTerm is a default protocol implementation; a subclass does not override it). BELs within 100 ms are merged. The same proxy denies OSC 52 (`clipboardRead` / `clipboardCopy`): `LocalProcessTerminalView` would let any terminal output read the clipboard back through the PTY or replace it. Denied requests are recorded as signals without the payload; the user's own Copy / Paste do not use these calls. OSC 5522 stays denied by the default `LocalProcessTerminalViewDelegate` implementation.
- Environment: `TERM=xterm-256color`, `COLORTERM=truecolor`, `TERM_PROGRAM=AIDesk`. Do not substitute another terminal's name (iTerm.app and the like): it changes the CLI behaviour implicitly. Enable the needed effects explicitly — Codex: `-c tui.notification_method="osc9"`; Claude: hooks and OSC 7501.
- Keyboard: both CLIs enable the kitty protocol (Claude — flags 5, Codex — 7); Option as Meta by default. **Mandatory workaround:** with a non-Latin keyboard layout SwiftTerm encodes Ctrl+letter with the code of the layout character (`CSI 1089::99;5u` for Ctrl+C on the Russian layout, 1089 = U+0441, Cyrillic es); Codex 0.162.1 does not read the base-layout key — Ctrl+C / Ctrl+V / Ctrl+J do not work. The app intercepts such key presses and sends the code of the Latin key (spike `ControlKeyNormalizer`, verified). Reporting the problem to SwiftTerm / Codex is up to the user (an external publication).
- SwiftTerm does not handle drag-and-drop of files: the app registers `.fileURL` and inserts shell-escaped paths via `pasteText` (bracketed paste). A path with control characters is sent as `$'…'` with escapes: outside bracketed paste a raw newline would arrive as Enter.
- Image paste: Claude — Ctrl+V and Cmd+V; Codex — only Ctrl+V (it does not react to Cmd+V without text).

Performance (Release, M2 Pro): empty window ≈51 MB RSS / 19 MB footprint; 1 visible + 10 hidden PTYs ≈58 MB RSS / 37 MB footprint, app CPU at idle ≤0.25% of a core; parsing of a hidden burst ≈50 MB/s. Details with repetitions — `validation/00-feasibility.md`, 00.12.

## Evidence

`validation/00-feasibility.md`: 00.4–00.8, 00.12; `experiments/phase-00/` (spike, fixtures, tests). Phase 01: the app pins the same version (`app/AIDesk.xcodeproj`, `exactVersion 1.99.0`; `Package.resolved` — revision `2dad6a1`); a clean resolve into an empty directory with `-onlyUsePackageVersionsFromResolvedFile` gives the same commit, and the linked engine reports `SwiftTermBuildInfo` tag `v1.99.0`, commit `2dad6a1` (`app/Scripts/verify-dependencies.sh`, `validation/01-foundation.md`, 01.3). SwiftTerm 1.99.0 runs a build-tool plugin that writes its build information from the checkout's Git tag and commit; `xcodebuild` needs `-skipPackagePluginValidation` (Xcode: "Trust & Enable" once), see `app/docs/BUILD.md`.

Phase 02 (2026-10-14): the app runs every session in a `LocalProcessTerminalView` owned by the run (`RunTerminal`); the delegate proxy reports BEL, denies OSC 52 and opens only web / mail links; `ControlKeyNormalizer` and the file drop handler are in the app (`app/AIDesk/Terminal/ControlKeyNormalizer.swift`). Verified again with Claude Code 2.1.299 (updated since phase 00) and Codex 0.162.1: Shift+Enter / Option+Enter line breaks, Option as Meta, the normalized Ctrl+C of the Russian layout, image paste with Ctrl+V and a dropped image path. Found: SwiftTerm's `resize(cols:rows:)` also soft-resets the terminal (cursor visibility, application cursor keys, scroll region), so a live run is resized through the view frame only. Evidence — `validation/02-terminal-runtime.md`.

## Affected contracts

`ARCHITECTURE.md` (TerminalAdapter), `CLI-INTEGRATION.md` (TERM / TERM_PROGRAM, terminal signals), `STATUS.md` (engine), phase 01 (dependency), phase 02 (02.5, 02.6 — Ctrl normalization, drag-and-drop), phase 04 (OSC 7501, OSC 9).

## Revision conditions

Release of SwiftTerm 2.0.x (update and repeat of the 00.7 / 00.8 matrix); a perf-smoke regression of more than 20% related to the engine; a new blocking input or TUI rendering defect; Codex starts reading the base-layout key (the workaround can be removed).

Phase 11.8 (2026-10-29, the first beta day, F1): the link policy widens from "web and mail only". Claude Code printed its links as plain text in AIDesk (its hyperlink check does not know `TERM_PROGRAM=AIDesk`); Claude's launch now has `FORCE_HYPERLINK=1` (in the whole child environment until the PR 17 review), and Claude 2.1.312 prints OSC 8 links (one in the real-CLI test's recording, `validation/11-beta-acceptance.md`). The view underlines OSC 8 links and opens them with a click (`linkHighlightMode = .always`); while ⌘ is held it switches to SwiftTerm's hover-with-modifier mode, which also finds plain-text URLs and paths under the pointer. What a link opens is decided by the app (`TerminalLink`): `http`, `https` and `mailto` in their apps; a `file:` URL or a path (absolute, `~`, or relative to the run's folder, with an optional `:line[:column]`) only if it exists — a file of the session's project in AIDesk's editor, anything else revealed in Finder, never executed; every other scheme is refused and logged. OSC 52 stays denied.
