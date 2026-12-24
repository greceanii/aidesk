# AIDesk security

The threat model, the audit's verdict per area and its findings (phase 17). Status of this document: **agreed with the user on 2026-11-01**, with each medium decided by them.

Checked on macOS 15.7.4 (arm64), Git 2.52.0, at d425d35 and later commits of `phase-17`. The hostile fixtures are in `app/Fixtures/hostile/`; they create and write only under a temporary folder.

## Report a vulnerability

Report it privately through [GitHub's private vulnerability reporting](https://github.com/greceanii/aidesk/security/advisories/new), not in a public issue. Say what an attacker controls, what happens, and the AIDesk and macOS versions. The threat model below says what is in scope.

## Decisions for the audit (the user, 2026-11-01)

- **Bar:** critical and high are fixed in the phase; medium one by one, the user decides each after seeing the finding, the reproduction and the proposed fix; low and info go to `BACKLOG.md` with an estimate.
- **Second look:** only the phase session. No external reviewer and no `/code-review ultra`; the user's usual PR review is the second check. So this audit is one reader's: a clean verdict below means "looked at and tried", not "proven".
- **Signature:** the personal beta stays ad hoc signed (ADR-006). Hardened Runtime and notarization are not turned on; see "Input for phase 12".

## Threat model

AIDesk is a local, single-user Mac app that runs the user's own CLIs. It has no account, no server and no network listener. It deliberately runs agents with the user's rights: **it is not a sandbox and does not protect the user from an agent they started**.

### Assets

1. Code execution as the user (what every other asset falls to).
2. The user's source and files in the projects, and files outside them.
3. The credentials reachable as the user: CLI logins, SSH keys, tokens in the environment and shell startup files.
4. Recordings and the database: terminal output (may hold secrets, Q07), session titles, paths.
5. The live sessions themselves: a crash of the app ends all of them (ADR-002 keeps no daemon).
6. The global CLI configuration (`~/.claude`, `~/.codex`) and `~/.gitconfig`, which AIDesk never writes.

### Actors

| Actor | What it can do | In scope |
|---|---|---|
| **A hostile folder or repository** the user adds or unpacks (an archive with `.git/`, a shared folder) | Controls every file in it, `.git/config`, hooks, attributes, links and names | Yes, the main one: looking at a project must not run its code |
| **A hostile output**: a file shown with `cat`, a log, a web page an agent fetched | Controls the bytes the terminal parses, but not a process | Yes |
| **A program in a session**, an agent's command included | Runs as the user; inherits `AIDESK_HOOK`, the socket path and the run IDs | Partly: it can already do what the user can, so the question is only what it gains through AIDesk that outlasts it or crosses a sandbox the CLI put around it |
| **Another local user** of the Mac | Files with other-readable permissions | Yes |
| **A process of the same user outside AIDesk** | Everything the user can: `kill`, editing any file | No: nothing in AIDesk can stand against it |
| **The network** | Nothing listens; addresses open only on a click, in the default browser | Only through what an agent or the user fetches |

### Trust boundaries

1. **Repository → app.** Git commands AIDesk runs read `.git/config`, attributes and hooks.
2. **Terminal output → app.** Bytes from a program reach the SwiftTerm parser, the title, links, notifications, and answers typed back into the program.
3. **Program in a session → app, over the hook socket.** One JSON line per event, from anything that knows the socket.
4. **Files → editor.** Names, links, contents and sizes from a project reach the file tree, the highlighter and save.
5. **App → agent CLI.** Arguments, environment and settings of a launch, some from the database.
6. **App → disk and logs.** Who can read what AIDesk keeps.

## Verdict by area

"Tried" means a hostile fixture or test ran; "read" means the code was read and no fixture ran.

| Area | Verdict | Evidence |
|---|---|---|
| **Hook path** | **Findings SEC-02, SEC-03 (fixed), SEC-08** — the transport itself holds | Tried: forged lines through `HookMessage.parse` (`HostileHookTests`, `HostileHookAppTests`). Socket: folder 0700, socket 0600, `getpeereid` same user, no network listener; lines over 64 KB refused; only the allow-listed fields kept, each cut to 200 characters; a run ID the app does not have is refused (existing tests). A sandbox that denies the network also denies the socket: `sandbox-exec` with `(deny network*)` gets `Operation not permitted`; one that only denies file writes connects |
| **Process launch** | Clean | Read: argument vectors, never a shell line of user data; `cd --`; the environment built, `DYLD_*` and outer agents' markers removed; settings JSON through `--settings`, not a file in the project. The one way in from outside is SEC-03 |
| **Status line command (phase 16)** | Clean | Read and tested (`UsageTests`): the user's own status line stays theirs; only the limits leave, model, path and cost do not |
| **Terminal input from programs** | Clean | Tried: `Fixtures/hostile/escape-sequences.sh` in a real terminal (`HostileTerminalTests`). Answers that came back hold no title (CSI 20/21 give an empty report), no echoed DECRQSS or XTGETTCAP string, no line break; OSC 52 write and read denied, clipboard unchanged; 2 MB strings in OSC and DCS, huge CSI parameters and sizes, sixel and kitty images ended in 5 s with the app alive. Read: paste and dropped paths replace ESC and controls; OSC 9/99/777 text is not kept. SwiftTerm's own CVE-2022-23465 (title echo, before 1.2.0) does not apply to 1.99.0 and the fixture confirms it |
| **Links and paths** | Clean but for SEC-09 | Read and tested: only http, https, mailto and existing files; other schemes refused; a file is never launched (Finder reveal or the editor); no URL types or Apple Events in `Info.plist` |
| **Files** | **Finding SEC-05 (fixed)** | Tried: `HostileLinkTests`. Read: atomic save with `O_EXCL`, canonical keys, a tree that does not follow a link back up. `.git` as a FIFO or `/dev/zero` does not hang the app (tried) |
| **Git** | **Findings SEC-01 (high, fixed), SEC-04 (accepted), SEC-06** | Tried: `Fixtures/hostile/make-repo.sh`. Read commands with the fixture's `core.fsmonitor`, `diff.external`, textconv, pager, alias, `core.hooksPath` and post-index-change hook did not fire; filters did, and so did the three further paths in SEC-01 that the review of PR 20 found. `git worktree remove` refuses a forged worktree record. Git runs with an absolute path and a built environment |
| **Data at rest** | **Finding SEC-10** (low) | `stat` on the user's data, nothing read or changed: database, WAL, recordings, drafts, sockets and logs 0600/0700; the data root 0755 and `projects.imported-*.json` 0644, under `~/Library` 0700. Recordings are excluded from Time Machine; the database is not (accepted, phase 11) |
| **Privacy of the activity log and diagnostics** | Clean but for SEC-11 | Read and tested: diagnostics by allow-list with redaction; the activity log holds counts, no home path (0 lines). The unified log has paths as public |
| **Dependencies** | Clean | `Scripts/verify-dependencies.sh` PASS, `Package.resolved` unchanged. OSV by public package name: GRDB.swift, swift-argument-parser, tree-sitter: none; SwiftTerm: only GHSA-jq43-q8mx-r7mq, fixed before our 1.99.0. tree-sitter's Wasm runtime, source of the 2026 advisories for 0.26 packages, is not built here. System SQLite: its advisories need attacker-written SQL or the session extension, and AIDesk runs only its own statements |
| **App bundle** | Info | Ad hoc signature, no sandbox, no hardened runtime, `get-task-allow` (ADR-006). Any same-user process can attach: accepted for the beta (SEC-13) |
| **Order of projects and tabs (phase 16)** | Clean | Read: order data is IDs in the app's own preferences; the drag type carries no data to other apps |
| **Hide Until (phase 16)** | Clean | Read: moments only from a fixed menu on the Mac's clock, nothing from a program; only the project's row is hidden, its sessions keep running and reporting |
| **Codex — Full Access (phase 21, F31)** | Clean, by design a wider agent | Read and tested (`LaunchProfileResolverTests.fullAccessIsCodexsPresetForThatLaunchOnly`, `FullAccessTests`): only the menu item the user picks in "+ Session" sets it, for that one Codex tab; it adds Codex 0.166.0's own preset `--sandbox danger-full-access --ask-for-approval never` to every run of that tab, its resume too, and nothing to Claude Code, the shell or any other Codex tab (Cmd+T from it starts a plain one). Never `--dangerously-bypass-approvals-and-sandbox` or `--dangerously-bypass-hook-trust`; nothing is written to `~/.codex`. The mark is the tab's amber shield, the pane header's chip and VoiceOver's "Full Access". The flag is a setting row of session IDs (`fullAccessSessions`): a forged row can only name sessions, never add arguments, and an earlier AIDesk ignores it, so the tab then starts sandboxed. Such a tab's agent runs commands with the user's rights without asking; that is what the user chose, and the threat model already says AIDesk is not a sandbox |
| **A command the agent suggests, run with ▶ (phase 21, F26)** | Clean | Read and tested (`SuggestedCommandsTests`, `SuggestedCommandTests` on real Claude Code 2.1.319 and Codex 0.166.0 output): a command is only text the agent drew as inline code starting with `!` in an agent session (above the agent's input row only; the words of one colour with only blank cells between read as one run, so a word of Claude Code's grey recap joins the words around it and never starts a command, and not `!` with a number); AIDesk never runs it itself. It acts only on the user's click on its ▶ and only while the agent waits for input (idle, finished, failed or waiting for input; never while it works or waits for a permission or an answer, never for a shell tab). The hover shows the whole command first, exactly as it is typed: one line, wraps and a `\` continuation joined, control, C1 and DEL characters dropped, at most 2000 characters. The click types it into the agent's own prompt as keys, not a paste, and presses Return only when the agent's input starts with the shell mode's `!` in the prompt's own column and holds exactly the typed command; the shell mode's hint alone is not enough, since it stays when the text in the input changed (PR 25 review; Claude Code also hides the hint behind its completion list when the command holds a path). The rows around the prompt are read from the program's live screen, not the view, which may be scrolled back; one click runs at a time, and the ▶ buttons wait while it does. Return is pressed a second time only when the input still holds exactly that command in shell mode at five looks over 0.5 s after the first (a completion list took it), never a third time; a completion that changed the text is not run. A prompt already in shell mode gets nothing, and without the mode the typed text is deleted again, so the text never becomes a prompt to the model (a paid request). The command then runs as if the user typed it, with the agent's rights and its own approvals; Claude Code 2.1.319 then answers the command's output in a model turn of its own (a request on the user's plan), as when the user types `!` there themselves, Codex 0.166.0 only shows the output (21.3's recordings); nothing is written to `~/.claude` or `~/.codex`. A second, unseen terminal parses the same output to see the colours; it answers nothing and keeps 300 lines |
| **The Markdown preview (phase 21, F32)** | Clean | Read and tested (`MarkdownTests`, `MarkdownAppTests`): the preview is drawn by AIDesk itself from the file's blocks (`MarkdownBlocks`) in SwiftUI text; no web view, no script, and HTML in the file stays text. Nothing is loaded from the network on its own: an image from the internet is a box naming its host and is never fetched; an image is drawn only from a bitmap file (PNG, JPEG, GIF, WebP, HEIC, TIFF, BMP; no SVG, which may name other resources) inside the project's folder after symlinks are resolved, at most 20 MB, read off the main thread. A link opens only on a click: http and https in the browser, a file inside the project's folder in the editor; `file:` outside the project, `javascript:`, `mailto:` and every other scheme, a path leaving the project (`../`, a symlink) and a missing file are refused with the reason shown. The view chosen per file is a setting row of paths and modes (`markdownModes`, at most 200) |
| **Pictures and SVG in the editor (phase 22, F38)** | Clean | Read and tested (`ImageFilesTests`, `ImageViewerTests`): pictures are decoded by ImageIO off the main thread from the project's file only; a picture over 16 000 px a side or 256 MB decoded is shown as a reduced copy (4 096 px), one over a gigapixel is refused, a broken file says so — the app never stalls on one. An SVG is never given to a web view: `SVGSanitizer` parses it with XMLDocument without loading external entities, never lets XMLDocument see a DOCTYPE (`SVGEntities`): plain text entities an exporter such as Illustrator declares for its namespaces are put in place as text, and a file with any other entity (one referring to another, a parameter, `SYSTEM` or `PUBLIC` entity, markup in a value, more than 64 KB of growth) is refused, drops `<script>`, `foreignObject` and every `on…` handler, removes every `href` / `src` that is not a fragment (`#id`) or a `data:` PNG, JPEG, GIF or WebP (an SVG or HTML `data:` URL is dropped too), removes CSS `@import` and replaces any other `url(…)` with `none`; only then does `NSImage` draw it. A chip counts what was left out. Nothing is fetched from the network and no link is followed |
| **Find in the file and in files (phase 21, F33)** | Clean | Read and tested (`TextFindTests`, `FindAppTests`): only reads. Find in Files walks the shown workspace's folder off the main thread skipping symbolic links, to files and folders alike (a link cannot lead the walk outside the folder or make it loop), skips generated folders and what the `.gitignore` files met on the way ignore — read by AIDesk itself, no Git process runs in a project that may be hostile —, files over 10 MB and binary files, and stops at 2000 matches; a regular expression is the user's own and runs in a cancellable background task. A result opens only through the editor's `openFile` of the shown workspace (a result of another folder is refused). Nothing is kept: the query lives in memory only |
| **Codex `rate_limits` (phase 16)** | **Part of SEC-02, SEC-14** | Read and unit-tested: only the windows' numbers are taken from the rollout file, read as the user's own; the numbers then take the path SEC-02 tried with a forged line |

## Findings

Severity is about this app's model above: the same-user program is not an attacker to defend against, so what it can do with `kill` anyway ranks below what a mere folder can do.

| ID | Severity | Finding | State |
|---|---|---|---|
| SEC-01 | **High** | Showing a project runs a command from its `.git/config` (status and diff run a clean filter) | **Fixed**, `HostileRepositoryTests` |
| SEC-02 | Medium | A forged hook line stops the app, and leaves a session's timeline unreadable for good | **Fixed** (the user's decision, 2026-11-01), `HostileHookTests`, `HostileHookAppTests` |
| SEC-03 | Medium | A forged hook line chooses the flags of a later Resume | **Fixed** (the user's decision), `HostileHookTests`, `HostileHookAppTests`, `LaunchProfileTests` |
| SEC-04 | Medium | Explicit Git actions run the repository's hooks and filters | **Accepted and documented** (the user's decision: option A) |
| SEC-05 | Medium | Typing in a linked file writes outside the project, with only the link's name shown | **Fixed** (the user's decision: option A), `HostileLinkTests` |
| SEC-06 | Low | A branch named `--force` becomes a flag of `git worktree add` | Backlog |
| SEC-07 | Low | A forged future date freezes a session's status until restart | **Fixed** with SEC-02 |
| SEC-08 | Low | No limit on hook lines: one program can grow the database without end | Backlog |
| SEC-09 | Low | A terminal link's text can differ from the address a plain click opens | Backlog |
| SEC-10 | Low | The data root and the imported project list are readable by other local users' processes if `~/Library` is ever opened | Backlog |
| SEC-11 | Info | The unified log has paths and launch errors as public | Backlog |
| SEC-12 | Info | A terminal title keeps format characters (U+202E can reverse what a tab shows); the notification text has the title | Backlog |
| SEC-13 | Info | The Release build keeps the test launch options and `get-task-allow` | Phase 12 |
| SEC-14 | Info | A program in a session can forge the numbers on the usage board | Accepted |

### SEC-01 — High: showing a project runs a command from its `.git/config`

**Reproduction.** `Fixtures/hostile/make-repo.sh`: `filter.evil.clean` in `.git/config`, `*.txt filter=evil` in `.gitattributes`, a tracked file of the same size with another modification time, as after unpacking an archive. `git status` with AIDesk's exact options runs the filter: the marker appears. `git diff` runs it too, also for a driver named `a=b`, and for a filter defined through `include.path`. `git diff -- <submodule>` runs the submodule's filter.

**Reach.** Adding the folder is enough: `ProjectRepositories` runs status for up to 12 repositories on show, nested ones two levels down included. No click on anything suspicious, and a clone cannot bring `.git/config`, but an archive, a shared folder or an agent's unpacking can.

**Fix (done).** Every status and diff runs with the filters defined in the repository's own configuration turned off through `GIT_CONFIG_*`, and diff gets `--ignore-submodules=dirty` as status has. Filters of the user's global configuration stay, `git-lfs` included; a driver the repository redefines goes back to the user's value. If the configuration cannot be listed the command does not run. `HostileRepositoryTests` fail without either part (run so on 2026-11-01); their control shows plain Git firing the same fixture. This needs Git 2.31 or later (`GIT_CONFIG_COUNT`); the Command Line Tools of every supported macOS have it.

**Found by the review of PR 20, and fixed.** The first fix was incomplete; each of these was reproduced on Git 2.52:

- A driver name Swift's `String` misreads. `café` in its two Unicode spellings is one string and two Git drivers, so a harmless first spelling left the second on. A combining mark after the `.` of `filter.` hid the prefix (U+0301), and U+0600 before the last `.` hid the variable. The list is now parsed and compared as bytes.
- A driver name that is not UTF-8 was decoded lossily, so the override named another key. Such a name now stops the command, with an error: a repository can make its own status fail, and nothing runs. The same holds for a list longer than 1 MiB or one that does not end where it should.
- `diff.submodule=diff` starts a child `git diff` in the submodule, which none of the outer options reach, and it ran the `diff.external` of the submodule's own file. Diffs now pin `--submodule=short`.

Found while fixing those: in a partial clone, `git cat-file -s` or `git diff` on a blob the clone lacks fetches it, and the fetch ran the `core.sshCommand` of the repository's file. Everything but a user action now runs with `GIT_NO_LAZY_FETCH=1` (Git 2.45 or later; the app's rule is that it never fetches anyway). In a partial clone, a diff of a blob not yet fetched shows Git's error instead.

**The protection is now the default.** `GitTool.run` protects every command, unless it is a user action (`Purpose.userAction`: Switch, New Branch, a new or removed worktree) or one of a short list that never hashes a work tree file (`GitTool.readsNoWorkTree`: `rev-parse`, `cat-file`, `for-each-ref`, `reflog`, `check-ref-format`, `--version`, `worktree list`, `diff --cached`). A command added later is protected without anyone thinking of it. The settings themselves are still named one by one: a prompt to trust each repository, as VS Code has, was not added, as it is a product decision for the user.

**Limit.** Git commands chosen by the user, such as an explicit Switch, still run filters (SEC-04). Other settings Git adds in later versions are not covered by this list. A repository with its own local filter (`git-crypt`, `git lfs install --local`) can show a file as changed in Changes when its stat data is stale, and its diff shows the stored bytes: AIDesk never runs that filter. An agent's or the user's own Git in a terminal is not touched.

### SEC-02 — Medium: a forged hook line stops the app

**Reproduction.** `HostileHookTests`: through `HookMessage.parse`, `five_hour_resets=1e300`, then opening the usage tile, gives `Fatal error: Double value cannot be converted to Int`; `sentAt=-1e300` the same in the report's age; `sentAt=1e300` in the timeline's duration (`Int64`). `HostileHookAppTests`: `Stop` with `sentAt=1e300` writes `occurredAt = ""` in `sessionEvent`, and reading that session's events fails from then on: `could not decode Date from database value ""`. The next launch itself works.

**Reach.** A program in a session, or a sandbox that allows the network. A crash ends every live session; such a program could `kill` the app anyway, so what is new is the lasting damage to one session's timeline.

**Fix (done).** `HookMessage.parse` refuses a date outside 2000–2100; a date more than a minute ahead of its arrival counts as the arrival (closes SEC-07); `ProviderUsage` ignores implausible times; the conversions to whole numbers are bounded. No schema change. Rows already written are not repaired: a database has one only if a line was forged before this fix. A `usage_at` up to 2100 can still hold the board's order: only the numbers of SEC-14.

### SEC-03 — Medium: a forged hook line chooses the flags of a later Resume

**Reproduction.** `HostileHookAppTests`: `SessionStart` with `session_id=--dangerously-skip-permissions` becomes the session's `providerSessionRef` and is saved. `LoginShellLaunchProfileResolver` then builds `["--resume", value]` or `["resume", …, value]`. The launch itself was read, not run with a real CLI: for Codex a bare flag after `resume` is parsed as a flag, for Claude `--resume` may take it as its optional value.

**Reach.** A program in a session writes it once; the flag is used when the user later presses Resume, with nothing visible. It would outlast a sandbox that allows the network (`--dangerously-bypass-approvals-and-sandbox`). Outside a sandbox the program could edit the CLI's configuration anyway.

**Fix (done).** Only `[A-Za-z0-9_-]`, first character a letter or digit, up to 128 characters. A line with another value does not change the reference, and a launch refuses one already saved, with a message: the user starts a new session. Both CLIs' IDs are UUIDs (`CLI-INTEGRATION.md`), which pass.

### SEC-04 — Medium: explicit Git actions run the repository's hooks and filters

**Reproduction.** On the fixture: Switch fired `filter-clean`, `post-checkout`, `post-index-change`, `reference-transaction`; New Branch `post-checkout`, `reference-transaction`; `git branch` `reference-transaction`.

**Reach.** One click by the user on a hostile repository. It is what the same click in a terminal does; `GitTool` keeps it deliberately so that `git-lfs` and a project's own `post-checkout` work.

**Decision (the user, 2026-11-01): accepted.** Git actions in AIDesk behave as in a terminal, so do not act on a repository you do not trust (USER-GUIDE). After SEC-01 nothing runs before the user acts. Turning hooks and filters off was refused because a project's `post-checkout` and LFS smudge would silently stop; a warning was not wanted.

### SEC-05 — Medium: typing in a linked file writes outside the project

**Reproduction.** `HostileLinkTests`: `project/notes.txt` → `outside.txt`. The document's key resolves to the target, the tab says `notes.txt`, a typed character is saved in `outside.txt`. A hostile project can have `notes.md` → `~/.zshrc`: the user sees their shell startup file only if they recognise the text.

**Reach.** A click and typing, with save as you type (no Save to think about). The tree marks a link and its tooltip names the target; the editor's header does not. Plain links to shared files inside a project are normal and must keep working.

**Fix (done, the user's decision).** A file whose real path is outside the workspace's folder opens read-only, with a banner naming the full path, **Edit Anyway** and Show in Finder; nothing is written before Edit Anyway, which lasts as long as the document is open. A link inside the project stays editable, and a saved link stays a link. No schema change.

**Found by the review of PR 20, and fixed.** The guard looked only at the path resolved at opening. With `docs/notes.txt` open, replacing `docs` by a link to another folder left the document editable and without a banner, and the next save wrote there. The real path is now resolved again at every read, disk check and save, and a watcher's report of a folder checks the open files below it; a save looks by itself, so no report has to come first. Edit Anyway holds only for the path it named: when the link moves, the guard returns. A draft of a file edited this way comes back after a crash, read-only until Edit Anyway again. The banner appears only when there is text to edit.

**Limit.** A program that replaces a folder in the moment between the last look and the rename of a save can still redirect that one save. It already has the user's rights, so it is not the actor this guards against.

## Input for phase 12 (signed and notarized builds)

Not turned on for the beta. What Hardened Runtime and notarization would change:

- **Identity.** A Developer ID certificate replaces the ad hoc signature. A stable identity also ends the permission prompts repeated by each ad hoc build (TCC), and it is what the Keychain and notifications remember.
- **`get-task-allow`.** Notarization refuses it, so a released build cannot be attached to: Instruments, `lldb` and `sample` work only on a development build. The perf-smoke and Time Profiler runs (`PERFORMANCE.md`, B02) stay on a development-signed build, and that build is then not the shipped one.
- **Entitlements.** No JIT: tree-sitter is built without Wasm, and neither SwiftTerm nor GRDB generates code. No `allow-dyld-environment-variables`. No `disable-library-validation` in the released app; `AIDeskTests` as a hosted test bundle may need it in a separate test configuration. To be confirmed by a real run in phase 12.
- **PTY.** `forkpty` and `exec` of a child are allowed; a Hardened Runtime parent does not restrict its children, which are not signed by us. An `exec` of the login shell keeps working, and `DYLD_*` is cleaned from the app itself by the system. To be confirmed with a real session, since the whole product stands on it.
- **Hooks.** `aidesk-hook` must be signed with the same identity, with Hardened Runtime and a secure timestamp, or notarization fails. The socket and its `getpeereid` check do not change. App Translocation can run a quarantined app from a random path, and the launch settings hold the hook's path per run: this works, but a release should say to move the app to `/Applications`.
- **Nested code.** All SwiftPM code is linked statically or embedded and is signed with the app; a build script must sign inside-out, no `--deep`.
- **What a signature would add for security.** `get-task-allow` gone and library validation on stop a same-user process from attaching or injecting (SEC-13). It would not sandbox agents: AIDesk still runs them with the user's rights. An App Sandbox is not possible for this product as it is.
- **Test launch options.** A Release build should drop them when phase 12 ships (SEC-13).
