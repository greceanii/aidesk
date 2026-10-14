# Validation report 00 — environment, terminal, CLI, ready-made products

Date: 2026-10-13. Phase start commit: 7e249ae.
Raw data: `validation/00-feasibility/raw/` (outside Git).

## 00.1 Environment

Commands: `sw_vers`, `uname -m`, `sysctl machdep.cpu.brand_string hw.memsize hw.ncpu`, `xcodebuild -version`, `swift --version`, `xcrun --show-sdk-version`, `swift format --version`, `claude --version`, `codex --version`, `git --version`, `which -a claude codex tmux`, `launchctl getenv PATH`. Authorization configs and the whole env were not printed; only key names were read from the CLI configuration files.

| Parameter | Value |
|---|---|
| Mac | Apple M2 Pro, 12 cores, 32 GB RAM, arm64; mains power |
| macOS | 15.7.4 (24G517) |
| Xcode | 26.3 (17C529), `/Applications/Xcode.app/Contents/Developer` |
| Swift | Apple Swift 6.2.4 (swiftlang-6.2.4.1.4), target `arm64-apple-macosx15.0` |
| SDK | MacOSX 26.2 (`xcrun --show-sdk-version`) |
| swift-format | 6.2.3 (`swift format`, from the toolchain) |
| Shell | `/bin/zsh`; there are `~/.zprofile`, `~/.zshrc`, `~/.profile`, `~/.bash_profile`; no `~/.zshenv`, `~/.zlogin` |
| Locale of the user's terminal | `LANG=pt_BR.UTF-8`; the user's terminal is iTerm2 (`TERM_PROGRAM=iTerm.app`, `TERM=xterm-256color`) |
| Claude Code | 2.1.296, `~/.local/bin/claude` → `~/.local/share/claude/versions/2.1.296` (native build) |
| Codex CLI | 0.162.1, `/opt/homebrew/bin/codex` → `/opt/homebrew/Caskroom/codex/0.162.1/bin/codex` (Mach-O arm64, Homebrew cask) |
| Git | 2.52.0 (`/opt/homebrew/bin/git`), also `/usr/bin/git` |
| Node | 25.2.1 (`/opt/homebrew/bin/node`) — not required for the CLIs (both CLIs are native binaries) |
| tmux | not installed |
| `launchctl getenv PATH` | empty: launchd does not set PATH for GUI apps. The actual PATH of the app from Finder is checked in 00.11 |

The discovered CLI environment that matters for the next steps (key names only, no values):

- `~/.claude/settings.json` contains user hooks on the events Notification (3 groups), PermissionRequest, PostToolUse (2), PreCompact, PreToolUse (2), SessionEnd (2), SessionStart (2), Stop (3), StopFailure, SubagentStop (2), UserPromptSubmit (2), and also `statusLine`, `enabledPlugins`, `remoteControlAtStartup`. Next to it there is a backup `settings.json.agentdesk-backup-2026-05-17…`: some "agentdesk" tool changed the global settings earlier.
- `~/.codex/config.toml` contains `notify`, a `[projects."…"]` table with `trust_level` (including `/Users/macbook`), `[hooks.state."<source>:<event>:<group>:<handler>"] trusted_hash` — this is how Codex stores hook trust. `~/.codex/hooks.json`: SessionStart, UserPromptSubmit, PreToolUse, PermissionRequest, PostToolUse, Stop; next to it a backup `hooks.json.agentdesk-backup-2026-05-23…`.
- Claude 2.1.296 has background sessions (`--bg`, `claude agents`, `attach`, `stop`); Codex 0.162.1 uses a shared background app-server daemon by default (`--no-daemon`, `codex agents`, feature `daemon_auto_start=true`). This affects ADR-002 (who owns the agent) — checked in 00.9.
- Codex: the `hooks` feature is stable/true; the `--dangerously-bypass-hook-trust` flag exists (not to be used per the plan).

Result of 00.1: PASS. The `STATUS.md` data is confirmed; refined: SDK 26.2, swift-format 6.2.3, the CLI installation method, the presence of user hooks in both CLIs.

## 00.2 Comparison of ready-made products

Sources (2026-10-13): the cmux README and sources on GitHub (`manaflow-ai/cmux`, release v0.65.1 of 2026-10-12), cmux.com/docs; conductor.build (`llms-full.txt`, pricing); github.com/superset-sh/superset (README, `apps/desktop/package.json`, desktop-v1.37.0), docs.superset.sh. Vendor descriptions are marketing; what was verified by a launch is marked below.

Launch: only cmux v0.65.1 (`cmux-macos-arm64.dmg`, sha256 `99295c3a…b233ce`, Developer ID signature of Manaflow, Inc., notarized), copied from the DMG into a temporary session directory and launched from there, without `/Applications`. Conductor and Superset were not launched (user decision: documentation only; both need an account).

Limitation of the check: the agent process has no Screen Recording and Apple Events permissions (`screencapture` → "could not create image from window", `System Events` → -1743), and the cmux socket accepts only processes started inside cmux. So the cmux interface was not inspected visually; the cmux features below are established from the documentation and the source code, the resources by measuring the process.

### Requirements R01–R12

Legend: **yes** / **partly** / **no** / **?** (no data).

| Requirement | cmux 0.65.1 | Conductor 0.90 | Superset desktop 1.37 |
|---|---|---|---|
| R01 macOS desktop only | **yes**: native Swift/AppKit + libghostty (also an iOS app and a cloud — unneeded) | **yes**: Mac app, closed source | **partly**: Electron 41 + React, macOS and Linux |
| R02 real Claude / Codex / shell | **yes**: regular libghostty terminals; for Claude / Codex — a wrapper in the terminal PATH | **partly**: the main interface is an own chat (composer); terminal tabs and a "Big Terminal Mode" exist | **yes**: xterm.js 6 + node-pty, "any CLI agent" |
| R03 many projects and sessions, no hard limit | **yes**: workspaces, groups, windows | **yes** | **yes** |
| R04 sessions as horizontal tabs in a row | **partly**: projects are a vertical sidebar (workspaces); inside a pane there is a horizontal row of surfaces (tabs). Close to the mockup, but the model is "tabs per pane", not "per project" | **no / ?**: workspace = a task with a chat | **partly**: a vertical sidebar of workspaces; terminal tabs inside a workspace (⌘T) |
| R05 all tabs via a popup / list | **partly**: command palette, ⌃1–9; the row behaviour on overflow is not described | **?** | **partly**: command palette |
| R06 the terminal is the main area | **yes** | **no**: the main area is the chat and the diff | **partly**: terminal + Changes + browser; there is a "rich prompt editor" ⌘I |
| R07 project tree alongside, hideable | **yes**: right sidebar "Files", ⌥⌘B (`Sources/RightSidebarMode.swift`, `FileExplorer*.swift`) | **?** (not found in the documentation) | **yes**: file explorer |
| R08 viewing a file, occasional editing | **partly**: file preview (`FileExplorerPreviewCoordinator`); editing not confirmed | **partly**: edits in the diff viewer | **yes**: built-in editor |
| R09 a shared folder **and** separate worktrees | **partly**: any folder as a workspace; no own worktree management (the worktree is created by the CLI itself, for example `claude -w`) | **no**: every workspace is a separate worktree; the repository root only for "Spotlight testing" | **no**: project workspaces are always worktrees; a shared folder only as a "session" without a project |
| R10 full date / time of what was run in a session | **no / ?**: layout and scrollback restore, a session Vault; no task dates in the documentation | **partly**: chat history | **partly**: board / list by state, prompt history |
| R11 moderate resources, no constant background load | **? (partly measured)**: see below; PostHog telemetry in the bundle; on the first launch it installed the "cmux Computer Use.app" helper by itself | **?** | **? / worse by design**: Electron + a background terminal daemon |
| R12 file search, changes, git diff | **yes**: Find in directory ⌘⇧F, diff viewer (`DiffViewer*.swift`, `cmux-diff-sidecar`) | **yes**: diff viewer, checks, PR flow | **yes**: Changes (side-by-side / inline, against main / unstaged), search |
| The main pain: who is waiting for a reply | **yes**: a ring on the pane, tab highlighting, a notification panel, ⌘⇧U to the latest unread; OSC 9/99/777 and hooks | **?** | **yes**: working / waiting statuses, sound, Dock badge |
| Hooks without changing the global config | **partly**: Claude — the wrapper adds `--session-id` and `--settings` only for the launch; Codex — `-c hooks.<event>=…` **plus `--dangerously-bypass-hook-trust`** (disables the trust check for all hooks of the process), or `cmux hooks codex install` into the global config | — | **no**: installs hooks and wrappers into the config of every agent |
| Live processes after Quit | no by default; opt-in `cmux local-tmux` (needs tmux); agent resume by a saved session ID | — | yes: a background terminal daemon |
| License / price | GPL-3.0-or-later (the app); server parts BUSL-1.1; free | proprietary; Free for local work, Pro $50/month; the ToS forbid reverse engineering | Elastic License 2.0 (source-available); free tier, Pro for remote access / mobile / automations; account |

### cmux: assessment for a fork

- Code: ~2,700 Swift files in `Sources/` alone (21,000 files in the repository: Swift, Zig (ghostty), Rust, TypeScript, Go, Python), an Xcode project + workspace, a vendored ghostty. The last push was today, releases almost daily. It includes a cloud, iOS, a browser, computer use, telemetry.
- Quality: extensive tests (`cmuxTests`, `cmuxUITests`, `cmuxCLITests`, `tests_v2`), detailed comments in the wrapper scripts, own skills/AGENTS for agents. By its size it does not match our rules "short modules, understandable to a non-Swift specialist".
- Difficulty of adding what is missing: horizontal tabs already exist as surfaces; "project = workspace" is close; the tree, diff, search exist; missing are dates / task history (R10) and a shared folder + worktree as an explicit model (R09). Technically weeks, but the main cost of a fork is the constant merging with a very fast upstream and the libghostty (Zig) build.
- Valuable as a source of solutions with any choice: the Claude wrapper with `--session-id` + `--settings` (our ADR-005 plan matches), layering Codex hooks via `-c`, OSC 9/99/777, the "socket only for processes inside the app" policy.

### cmux: trial launch measurements

Release v0.65.1, `open -n` from a temporary directory, 2 workspaces (one is `/private/tmp/aidesk-fixtures/phase-00/proj-a`), shell idle.

| Metric | Value |
|---|---|
| RSS of the main process after 20 s | 177 MB (`ps -o rss`) |
| phys_footprint | 155 MB, peak 226 MB (`footprint -p`) |
| Shell in each terminal | `login` 3.5 MB + `zsh` 1.1 MB |
| Extra processes | `cmux-paste-text-worker` 2 MB; `cmux-cua serve` (the Computer Use helper) 17 MB, ppid 1 |
| CPU at idle | 7.3 s of CPU over 30 s (1 min after the start), 15.3 s over 60 s (after 4 min) ≈ **25% of a core**. In `sample` the AVPlayer / coremedia threads are active: the welcome window with a video is open. It cannot be closed without GUI access, so **a stable cmux idle was not measured** |

After termination (`kill -TERM` of the test process) all cmux processes, including the helper, ended. The checksums of `~/.claude/settings.json`, `~/.codex/config.toml`, `~/.codex/hooks.json`, `~/.zshrc`, `~/.zprofile` before and after match. cmux created its own data (not deleted, can be deleted manually): `~/.cmuxterm`, `~/.config/cmux`, `~/Library/Application Support/cmux` (13 MB, including the helper), `~/Library/Preferences/com.cmuxterm.app.plist`.

Result of 00.2: the table is ready. cmux solves the main pain and most of R01–R12 with a close layout; Conductor and Superset contradict R09 (worktrees only) and partly R06 / R01. The decision is ADR-008.

## 00.4–00.6 Spike and shell fixtures

Spike: `experiments/phase-00/` (instructions — `experiments/phase-00/README.md`). A SwiftPM AppKit app (Swift 6 language mode, strict concurrency), a window with two panes. `TerminalSession` owns a SwiftTerm `LocalProcessTerminalView` (PTY process + terminal state); a pane only attaches / detaches the view. Tests are controlled through the unix socket `/private/tmp/aidesk-spike-<uid>/control.sock` (0600, JSON lines), hook events through `events.sock`. Build: `scripts/make-app.sh [debug|release]` → `build/AIDeskSpike.app` (ad-hoc signature). Launch for tests — `scripts/launch-clean.sh` (`env -i … open -n`), see 00.11.

Engine: **SwiftTerm 1.99.0** (tag, commit `2dad6a1e516f755bed77cf9bbd09455062f54758`, 2026-10-08), MIT. This is a "preview before 2.0": a new IO pipeline (output parsing on a background thread), the kitty keyboard protocol, `observeOscEvents`, OSC 133, OSC 7501, bracketed paste. The 2.0 API (no direct access to `Terminal` from the view) was chosen deliberately, so as not to migrate after phase 01.

Commands: `python3 tests/test_runtime.py <out.json> [ids]` with the spike running. Raw results: `raw/runtime-1.json` … `runtime-3.json`. All runs are a Debug build. R09–R12 below are the results after the PR #1 review fixes (`raw/runtime-review-fixes.json`, Debug); before them R09 and R10 only recorded data and could not fail. The runner exits with status 1 when any check fails.

| ID | Check | Result | Status |
|---|---|---|---|
| R01 | 50 view switches (pane 0 ↔ 1, fully hidden from time to time) of `ticker.py` (a line every 100 ms) | PID and RunID did not change; ticks 1…48 without gaps; the view is in the window after every step | PASS |
| R02 | `burst.py 200000` (16.4 MB) in a session that was never shown, then show it | The PTY did not block: the output was parsed in 9.8 s (1.7 MB/s, Debug); after showing, the last lines and `BURST-DONE` are on screen; Enter ended the process | PASS (speed — see 00.12) |
| R03 | `cat unicode.txt`: Cyrillic, CJK, emoji with ZWJ and a flag, combining, RTL, box drawing | All lines are on screen | PASS |
| R04 | Pasting multiline text with bracketed paste (`keybytes.py --bracketed`) | `ESC[200~ … ESC[201~`, the line break inside is `0a` (LF) | PASS |
| R05 | Alternate screen (`altscreen.py`), hide / show during the alt screen, exit | The alt screen is visible after re-attaching; after exit the normal buffer is restored | PASS |
| R06 | Window resize and an explicit `resize(cols:rows:)` with `winch.sh` | SIGWINCH arrives: 68×43 → 87×50 → 100×30 | PASS |
| R07 | Ctrl-C during `sleep 100` in zsh | Only the foreground process is interrupted, the shell is alive; `exit 3` → code 3 | PASS |
| R08 | Cmd+A, Cmd+C via the Edit menu | The text is copied. The menu works only when the app is active (as for the user); the test activates the window | PASS |
| R09 | `osc-emitter.sh`: OSC 0/2/7/9/52/99/777/133 and BEL, then the same codes inside a `cat` file | Asserted: every code arrives through `observeOscEvents`; titles and cwd through the delegate; BEL through the delegate proxy; codes from the `cat` file arrive too (source `terminalSignal`, not provider). OSC 52 read and write are denied and recorded, the clipboard stays unchanged, the payload is not stored | PASS |
| R10 | `spawn-tree.sh`: child, grandchild, and a process in its own process group; then terminate | Asserted: after SIGTERM to the leader, the leader, child and grandchild ended (SIGHUP when the PTY closes). The process in its own group survived and was killed by the test — the case ADR-002 covers | PASS |
| R11 | 2600 titles in one session (5202 signals, 2000 kept) | Signal numbers keep advancing after old records are dropped (`next` 5202, `dropped` 3507); the newest records are readable; negative `since` / `lastLines` are rejected without a crash | PASS |
| R12 | Drop of a path with newlines into `keybytes.py` (no bracketed paste) | Sent as `$'…\n…'` with no CR / LF bytes. The pre-fix build sent the newline as CR (Enter) | PASS |

Found and fixed in the spike: the descriptors of the control sockets were inherited by child processes (Codex had `control.sock` / `events.sock` in `lsof`) — `FD_CLOEXEC` was added. In phase 02 all app descriptors must be CLOEXEC.

## 00.7 Input

### Key bytes (fixture `keybytes.py`, SwiftTerm 1.99.0)

Command: `python3 tests/test_keybytes.py raw/keybytes.json`. Key events are real `NSEvent`s via `window.sendEvent` (the AppKit → `TerminalView.keyDown` path).

| Keys | Legacy (kitty off) | kitty flags 1 | kitty flags 31 (with release) |
|---|---|---|---|
| Enter | `0d` | `0d` | `CSI 13u` |
| Shift+Enter | `0d` (indistinguishable from Enter) | `CSI 13;2u` | `CSI 13;2u` |
| Option+Enter | `ESC 0d` | `CSI 13;3u` | `CSI 13;3u` |
| Ctrl+J | `0a` | `CSI 106;5u` | the same |
| Tab / Shift+Tab | `09` / `CSI Z` | `09` / `CSI 9;2u` | — |
| Option+b (Meta) | `ESC b` | `CSI 98;3u` | — |
| Ctrl+C / Ctrl+V | `03` / `16` | `CSI 99;5u` / `CSI 118;5u` (Latin layout) | — |

Option as Meta is on by default (`optionAsMetaKey = true`). Claude Code enables kitty flags **5**, Codex — **7** (`keyboardEnhancementFlags` while running). SwiftTerm answers XTVERSION with the string `SwiftTerm 1.99.0` (Claude detects the terminal by it).

**Non-Latin keyboard layout defect.** With the Russian layout active, SwiftTerm in kitty mode with flag 4 (report alternate keys) encodes Ctrl+C as `CSI 1089::99;5u` (1089 is the Cyrillic "es", U+0441; 99 is the base layout key). This follows the kitty specification, but Codex 0.162.1 does not use the base layout key: Ctrl+C, Ctrl+U, Ctrl+J, Ctrl+V do not work in Codex. Claude Code understands the base key. The workaround in the spike is `ControlKeyNormalizer`: for Ctrl+letter with a non-Latin current layout and kitty mode on, the app sends the code of the Latin key (`CSI 99;5u`, with flag 2 also the release). Verified: with the workaround, in Codex Ctrl+C clears the field, Ctrl+J inserts a line break, Ctrl+V pastes an image. The decision is ADR-003.

### Claude Code 2.1.296 and Codex CLI 0.162.1 matrix in the spike

Command: `python3 tests/cli_input.py <session> raw/<cli>-input.json` (the text is typed into the CLI input field without sending). Fixture directory `/private/tmp/aidesk-fixtures/phase-00/proj-a`. The Russian layout is active; for Codex — with `ControlKeyNormalizer`.

| Input | Claude | Codex |
|---|---|---|
| Shift+Enter | line break — PASS | line break — PASS |
| Option+Enter | line break — PASS | line break — PASS |
| `\` + Enter | line break, the `\` is removed — PASS | line break, the `\` stays in the text — PASS |
| Ctrl+J | line break — PASS | without the workaround — FAIL (layout); with the workaround — PASS |
| Pasting multiline text | 3 lines — PASS | 3 lines — PASS |
| Unicode (Cyrillic, emoji, CJK, combining) | PASS | PASS |
| Option+b (word back, Meta) | PASS | PASS |
| Image from the clipboard, Ctrl+V | `[Image #1]` — PASS | without the workaround — FAIL (layout); with the workaround — `[Image #1]` PASS |
| Image from the clipboard, Cmd+V (paste without text) | `[Image #2]` — PASS | nothing pasted — FAIL (Codex does not read the clipboard on an empty paste; use Ctrl+V) |
| Drag-and-drop of a PNG (a path with a space and Cyrillic) | `[Image #3]` — PASS | `[Image #1]` — PASS |
| Drag-and-drop of a text file | path inserted — PASS | path inserted — PASS |
| Shift+Tab | cycles the modes auto → manual → accept edits → plan — PASS | — |
| Ctrl+C | 1st — clear / hint, 2nd — exit, code 0 — PASS | with the workaround: clear, 2× — exit, code 0 — PASS |
| Resize | redraw without errors (R06 for the shell; for the CLIs not checked visually) | the same |

Drag-and-drop: SwiftTerm does not accept drops itself. The spike registers `.fileURL` on the pane and inserts escaped paths via `pasteText` (like Terminal.app / iTerm2: a backslash before a space and special characters, a trailing space). The automated test calls the same handler directly; the real drag gesture from Finder is NOT_RUN (the agent has no GUI access) and is moved to the manual check of phase 02.

`TERM` / `TERM_PROGRAM`: the spike sets `TERM=xterm-256color`, `COLORTERM=truecolor`, `TERM_PROGRAM=AIDeskSpike`. Effect: (a) Codex chooses the notification channel by the terminal name (OSC 9 only for Ghostty / iTerm2 / Kitty / Warp / WezTerm, otherwise BEL) — overridden per session with `-c tui.notification_method="osc9"` without substituting `TERM_PROGRAM`; (b) with `TERM_PROGRAM=iTerm.app` Claude sends OSC 9 "Claude is waiting for your input", with `AIDeskSpike` it sends neither OSC 9 nor BEL (the channel is the global setting `preferredNotifChannel` in `~/.claude.json`, it cannot be set via `--settings`). `TERM_PROGRAM` does not affect line breaks: both CLIs enable the kitty protocol themselves.

The needed keyboard protocol: kitty (CSI u) — supported by SwiftTerm 1.99.0, both CLIs enable it. The legacy mode also works for line breaks (Option+Enter, `\`+Enter), but in legacy Shift+Enter is indistinguishable from Enter.

## 00.8 Terminal signals

| Signal | Claude Code 2.1.296 | Codex 0.162.1 | App access |
|---|---|---|---|
| OSC 0 / 2 (title) | `-n <name>` → title = the name; without `-n` — the task topic (a Russian title, "Reply OK-B" in translation), before the first task "Claude Code"; on exit — empty | the directory name with a spinner (~10 changes per second while working, 48 changes per turn), after a turn — "<topic> \| proj-a" | `setTerminalTitle` of the delegate + `observeOscEvents` |
| OSC 7501 (program status) | `state=idle` → `working` → `blocked:kind=permission:msg=<base64>` → `working` → `done`; on exit `state=clear` | not emitted | `observeOscEvents` (code 7501), also `programStatusChanged` |
| OSC 9 | only with `TERM_PROGRAM=iTerm.app`: "Claude is waiting for your input" (idle_prompt) | with `-c tui.notification_method="osc9"`: at the end of a turn, text = the agent's reply | `observeOscEvents` |
| OSC 99 / 777 | not observed | not observed | fixture R09 — received |
| BEL | not observed | at the end of a turn with the default method (BEL) | the delegate proxy; SwiftTerm merges BELs within 100 ms |
| OSC 7 (cwd) | not emitted | not emitted | for the shell — `hostCurrentDirectoryUpdate` (fixture) |
| OSC 133 | not emitted | not emitted | fixture R09 — A/B/C/D received |
| Terminal queries | OSC 7501 `?`, XTVERSION | OSC 10/11 `?` (colours) | SwiftTerm answers itself |

Conclusion: the app receives all the needed signals through the SwiftTerm API. For the Claude status there is the machine-readable OSC 7501 (`working` / `blocked` / `done`) — this is a `terminalSignal`, not a provider hook. The OSC 9 text of Codex and the `msg` of OSC 7501 contain user data: store only the fact of the event.

## 00.9 Interactive CLIs and flags

Fixture: `/private/tmp/aidesk-fixtures/phase-00/proj-a` (git, 1 modified and 1 untracked file). Launch through a login shell: `/bin/zsh -l -c 'exec "$@"' zsh <cli> <args…>` (shell PID = CLI PID). Real requests: Claude — 5, Codex — 5 (the user's limit is ~10).

| Flag / capability | Result | Status |
|---|---|---|
| `claude --session-id <uuid>` | `session_id` in all hook payloads = the given UUID; the providerSessionRef is known before the launch | PASS |
| `claude --resume <uuid>` | a new Run, SessionStart `source=resume`, the same `session_id`; the reply "OK-A" from the previous turn — the context is kept | PASS |
| `claude --settings <file>` (hooks) | hooks from the file are **added** to the user's hooks: for every event both the user's hooks (`~/.config/iterm2/cc-status`, `~/.agentdesk/hooks/send.sh`, `afplay`, the superpowers plugin) and ours ran (debug log `raw/claude-A-debug.log`). The user's hooks are not disabled (Q21) | PASS |
| `claude -n <name>` | the name in the input frame and in the title (OSC 0); survives resume | PASS |
| Claude trust dialog | "No, exit" is selected by default; the answer is written to `~/.claude.json` (`projects["/private/tmp/aidesk-fixtures/phase-00/proj-a"].hasTrustDialogAccepted = true`) — with the user's permission | PASS |
| `codex -c key=value` | hooks and trust for one launch: `-c hooks.<Event>=[{hooks=[{type="command",command=…}]}]` | PASS |
| Codex hook trust model | trust is stored as `hooks.state."<key>".trusted_hash`; Codex reads it from `-c` (session flags) as well. The hash is computed by Codex itself: `codex app-server` → `hooks/list` (`scripts/codex_hooks.py`). The inline table `-c 'hooks.state={…}'` is mandatory: the key contains a dot (`config.toml`), and a dotted `-c` path splits it. Result — all our hooks are `trusted` without `--dangerously-bypass-hook-trust` and without writing to `config.toml` | PASS |
| Codex project trust | `-c 'projects={"<cwd>"={trust_level="trusted"}}'` — the dialog is not shown, `config.toml` is not changed | PASS |
| `codex resume <id>` | SessionStart `source=resume`, the same id, the reply "OK-N" from the previous turn | PASS |
| Codex daemon | the user runs a shared app-server daemon. With our `-c` the agent and the MCP servers are descendants of the TUI process; hooks get the PTY environment in both modes (default and `--no-daemon`) | PASS |
| SessionEnd | Claude (Ctrl+C×2) and Codex (Ctrl+C×2): the hook arrives before exit | PASS |
| Resources | Claude at idle ≈210–220 MB RSS per session, a `caffeinate` descendant; Codex — descendants `node_repl`, `cua_node`, the user's mysql MCP server (`npm exec … mcp-server-mysql`) | measurement |

**Orphans after SIGTERM / SIGHUP.** After SIGTERM Claude ends all its descendants. After SIGTERM (and after SIGHUP when the app exits) Codex leaves the user's MCP server in a separate process group (`npm exec …` + `node`, ppid 1). On a regular exit (Ctrl+C×2) Codex ends its descendants. The orphans created by the tests were ended with `kill -TERM -<pgid>`. Requirement for phase 02: before stopping, snapshot the descendant tree and their process groups; after the leader exits, end the remaining groups (with escalation).

Global configuration: the checksums of `~/.claude/settings.json`, `~/.codex/config.toml`, `~/.codex/hooks.json`, `~/.zshrc`, `~/.zprofile` before the phase and after all launches match.

## 00.10 Binding events to a session

The hook command `AIDeskHook <provider> <event>` (part of the bundle) reads the JSON from stdin, adds `AIDESK_SESSION_ID` / `AIDESK_RUN_ID` from the PTY environment, sends one line to `AIDESK_EVENTS_SOCKET` (0600), writes nothing to stdout and always exits with 0. The app accepts an event only if the SessionID / RunID pair exists and the Run is alive.

| Check | Result | Status |
|---|---|---|
| Claude A (resume) and Claude B at the same time, requests sent at the same time | UserPromptSubmit / Stop of each session arrived with their own SessionID, RunID and provider `session_id` (4211e31f… / 907d7b52…) | PASS |
| Codex N (`--no-daemon`) and Codex M (default) at the same time | SessionStart / UserPromptSubmit / Stop with their own IDs; the Codex id is a UUIDv7 with a common prefix (01a1359a… / 01a1359b…), compare it in full | PASS |
| All events of the run | 18 of 18 accepted, none rejected (`raw/hook-events.json`) | PASS |
| Claude events | SessionStart (startup / resume), UserPromptSubmit, PermissionRequest (≈2 s after sending), Notification `permission_prompt` (≈6 s after PermissionRequest, per the debug log), Stop, Notification `idle_prompt` (after 60 s of idle), SessionEnd | PASS |
| Codex events | SessionStart (on the first turn, not at launch), UserPromptSubmit, Stop, SessionEnd | PASS |

## 00.11 Launch from Finder and from Xcode, PATH

| ID | Check | Result | Status |
|---|---|---|---|
| L01 | `open -n AIDeskSpike.app` from a terminal (iTerm2 / Claude Code) | The app received **the whole terminal environment** (the user's PATH, `CLAUDECODE`, `CLAUDE_CODE_*`, `ITERM_*`, `TERM_PROGRAM`). A launch from a terminal does not model Finder | observation |
| L02 | A real launch by double click in Finder (done by the user), `spikectl.py ping` | PATH `/usr/bin:/bin:/usr/sbin:/sbin`, no LANG, cwd `/`, SHELL `/bin/zsh`; 12 variables (`COMMAND_MODE, HOME, LOGNAME, PATH, SHELL, SSH_AUTH_SOCK, TMPDIR, USER, XPC_FLAGS, XPC_SERVICE_NAME, __CFBundleIdentifier, __CF_USER_TEXT_ENCODING`), ppid 1 (`raw/finder-ping.json`) | PASS |
| L03 | `scripts/launch-clean.sh` (`env -i HOME USER LOGNAME SHELL TMPDIR PATH=/usr/bin:/bin:/usr/sbin:/sbin open -n`) | The same set of 12 variables as from Finder — used for automated checks | PASS |
| L04 | CLI discovery from the Finder environment: `zsh -f -c`, `zsh -l -c`, `zsh -l -i -c` + `command -v` | without init: claude — no, codex — no (0.15 s); `-l`: claude — no, codex — yes (0.55 s); `-l -i`: both yes (1.47 s). `~/.local/bin` is added in `.zshrc`, Homebrew in `.zprofile`. The same for a launch from Finder and via `launch-clean.sh` | PASS |
| L05 | Launching a CLI through a login shell: `zsh -l -c 'exec "$@"' zsh /abs/path/claude …` | The arguments are passed as separate words, shell PID = CLI PID; all Claude / Codex sessions of the phase were launched this way | PASS |
| L06 | Launch from Xcode | The spike is SwiftPM without an Xcode scheme, the agent has no GUI access. Xcode passes its own environment to the app (like L01 for a terminal), so the app must not rely on an inherited PATH. The check is phase 01 (scheme) / 02 (A01) | NOT_RUN |

The chosen discovery method (ADR-006, `CLI-INTEGRATION.md`): get PATH once from `zsh -l -i -c 'printf %s "$PATH"'` with a cache and diagnostics; absolute CLI paths from `command -v` in the same shell with fallback paths (`~/.local/bin`, `/opt/homebrew/bin`, `/usr/local/bin`); LANG — from the system locale (the user has `pt_BR.UTF-8` in iTerm2, the spike defaults to `en_US.UTF-8`); remove the variables of an outer agent / terminal from the children's environment.

## 00.12 Release baseline

Command: `scripts/make-app.sh release && scripts/launch-clean.sh && python3 tests/baseline.py raw/baseline-release-N.json 30 60`, 3 runs with an app restart (`raw/baseline-release-1..3.json`, `raw/baseline-repeats.log`). Environment: M2 Pro, macOS 15.7.4, mains power, the user's usual background apps running. Window 1100×700 pt, visible pane ≈68×43 cells, the default SwiftTerm scrollback. Warm-up 30 s, sample 60 s. CPU = the increase of the process CPU time (`ps -o time`) / the sample duration, 100% = one core. RSS — `ps -o rss`; footprint — `task_info(TASK_VM_INFO).phys_footprint`. "Descendants" — the sum of the RSS of all child processes of the app.

| Stage | App RSS, MB | Footprint, MB | App CPU, % of a core | Descendants: count / RSS, MB / CPU | Renderers (views in the window) |
|---|---|---|---|---|---|
| Empty window | 51.4 / 51.6 / 50.6 | 18.8 / 19.6 / 18.2 | 0.25 / 0.00 / 0.00 | 0 | 0 |
| 1 visible zsh | 57.8 / 60.5 / 59.6 | 35.5 / 33.2 / 35.4 | 0.00 / 0.25 / 0.00 | 1 / 1.1 / 0 | 1 |
| 1 visible + 10 hidden `silent.sh` | 58.1 / 60.8 / 60.0 | 37.5 / 34.9 / 38.0 | 0.02 / 0.00 / 0.03 | 11 / 10.6–10.8 / 0 | 1 |

| Measurement | Run 1 | Run 2 | Run 3 |
|---|---|---|---|
| Switching (show + snapshot via the control socket, 20 times): p50 / p95 / max, ms | 2.3 / 9.8 / 40.5 | 3.3 / 17.0 / 25.0 | 3.3 / 8.1 / 20.9 |
| Hidden burst of 16.4 MB (200,000 lines): time, MB/s | 0.33 s, 50.3 | 0.44 s, 37.4 | 0.43 s, 37.9 |
| App RSS after the burst, MB | 72.5 | 75.3 | 73.1 |

Conclusions: 10 hidden live PTYs without output add ≈0–3 MB of footprint to the app and give no measurable CPU load; each shell process is ≈1 MB RSS. For comparison, from 00.9: a Claude Code process at idle is ≈210–220 MB RSS, i.e. the costs are determined by the CLI, not by the shell. The switch time is the round trip of a command, not the frame render time (signposts — phase 02/09). The Debug build parses the stream ~25 times slower (1.7 MB/s) — numeric comparisons only on Release. Not measured: 30 PTYs, a growing scrollback, a long stream (perf-smoke 02, P-B / P-D 09).

## Phase 00 result

**Conditional GO.** An own app on SwiftTerm 1.99.0 is technically feasible with the real Claude Code 2.1.296 and Codex CLI 0.162.1. Conditions:

1. Normalization of Ctrl+letter with a non-Latin keyboard layout in kitty mode (otherwise Ctrl+C / Ctrl+V / Ctrl+J do not work in Codex) — phase 02.6.
2. Termination of the descendant tree and process groups when a Run stops; `FD_CLOEXEC` on all app descriptors — 02.9.
3. A launch profile per 00.11 (PATH from `zsh -l -i`, absolute paths, LANG, removal of the outer agent variables) — 02.3.
4. SwiftTerm 1.99.0 is a preview before 2.0: pinned exact, the update is a separate change with a repeat of the 00.7 / 00.8 matrices.
5. Codex: image paste only via Ctrl+V; hooks are trusted via session flags — if the trust format changes, the Codex status becomes unknown (ADR-005).

## Limitations and NOT_RUN

- Launch from Xcode — NOT_RUN (no scheme and no GUI access); phase 01 / 02.
- The real drag-and-drop gesture from Finder and mouse selection — NOT_RUN (the automated test calls the same handler / menu item); a manual check in 02.
- Resize in the Claude / Codex TUIs was checked only by the absence of errors, without visual inspection.
- A stable cmux idle — not measured (the welcome window with a video).
- OSC 99 / 777 from the real CLIs were not observed (the CLIs do not emit them); the engine accepts them (fixture R09).
- All real CLI checks are on one version of each CLI; phase 04 re-checks them.

## Repeat on the final code

The Release build of the final spike commit (with `ControlKeyNormalizer`, `FD_CLOEXEC`, `@MainActor KeyEvents`): `tests/test_runtime.py` — R01–R10 PASS (`raw/runtime-final-release.json`; hidden burst 39.4 MB/s); `tests/test_keybytes.py` (`raw/keybytes-final.json`) — with the Russian layout, Ctrl+C in kitty mode is now `CSI 99;5u` (without normalization it was `CSI 1089::99;5u`), the other bytes match the 00.7 table. `swift format lint` — 0 findings; `swift build` debug and release — no warnings in the spike code.

## PR #1 review fixes (2026-10-13)

Fixes in the spike: signal and hook-event paging by sequence number (`BoundedLog`; positions stopped at 2000); OSC 52 denied in the delegate proxy and its payload not recorded; child environment strips exact outer-agent markers only (`InheritedEnvironment`); socket directories checked for owner and mode 0700, the events directory created too; drop paths with control characters quoted as `$'…'`; negative counts in control requests rejected; `processFailedToStart` ends the session with `launchError`; `ControlKeyNormalizer` uses `kUCKeyTranslateNoDeadKeysMask` and adds Alt only when Option is Meta; `KeyEvents` keeps Shift in `charactersIgnoringModifiers`. Tests: R09 / R10 assert, R11 / R12 added, R07 / R08 wait for the output line instead of the echoed command, clipboard restore in `finally`, sessions a check started are ended after it, non-zero exit on FAIL; `codex_hooks.py` stops a silent app-server after 20 s.

Verification (Debug build of the fixed spike):

- `swift format lint --strict -r Sources` — 0 findings; `scripts/make-app.sh debug` — no warnings in spike code.
- `python3 tests/test_runtime.py raw/runtime-review-fixes.json` — R01–R12 PASS, exit 0. Three runs went to one spike instance and R01 passed in each: no sessions are left behind.
- The new R09 and R12 against the pre-fix build — both FAIL (no clipboard signals; the dropped newline arrived as CR).
- Socket directory: a pre-created directory with mode 0777 is refused (no socket created in it); a missing events directory is created with mode 0700.
- `python3 tests/test_keybytes.py` (current layout) — the same bytes as `raw/keybytes-final.json` for all 45 keys; only the split into reads differs.
- Not repeated: real Claude / Codex requests, the Release baseline, the Russian-layout key run.
