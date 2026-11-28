# Sources for the implementation

The selection was prepared on 2026-10-09. Library and CLI documentation changes: when starting a phase, check it together with the actually installed version. An internet source does not confirm compatibility on the target Mac.

## Native interface and tests

- [NSViewRepresentable — Apple](https://developer.apple.com/documentation/swiftui/nsviewrepresentable): a bridge for an AppKit view in SwiftUI.
- [Testing — Apple](https://developer.apple.com/documentation/xcode/testing): Swift Testing, XCTest and UI automation.
- [Writing and running performance tests — Apple](https://developer.apple.com/documentation/xcode/writing-and-running-performance-tests): measurements in tests.
- [NSTextView — Apple](https://developer.apple.com/documentation/appkit/nstextview): the editor of phase 06 (TextKit 1 with non-contiguous layout, temporary attributes for the highlighting, a ruler for the line numbers).
- [File System Events — Apple](https://developer.apple.com/documentation/coreservices/file_system_events): the watcher of phase 06 (one stream, file events, `MustScanSubDirs`).

## Syntax highlighting (ADR-011)

- [tree-sitter](https://github.com/tree-sitter/tree-sitter) (MIT) and its [syntax highlighting documentation](https://tree-sitter.github.io/tree-sitter/3-syntax-highlighting.html): the parser and the highlight queries.
- [SwiftTreeSitter](https://github.com/ChimeHQ/SwiftTreeSitter) (BSD 3-Clause): the Swift wrapper.
- The grammars, each MIT with its `queries/highlights.scm`: [PHP](https://github.com/tree-sitter/tree-sitter-php), [JavaScript](https://github.com/tree-sitter/tree-sitter-javascript), [TypeScript](https://github.com/tree-sitter/tree-sitter-typescript), [JSON](https://github.com/tree-sitter/tree-sitter-json), [YAML](https://github.com/tree-sitter-grammars/tree-sitter-yaml), [Markdown](https://github.com/tree-sitter-grammars/tree-sitter-markdown), [Bash](https://github.com/tree-sitter/tree-sitter-bash), [Swift](https://github.com/alex-pinkus/tree-sitter-swift), [CSS](https://github.com/tree-sitter/tree-sitter-css), [HTML](https://github.com/tree-sitter/tree-sitter-html). Versions and commits — ADR-011.
- Compared and not chosen: [Highlightr](https://github.com/raspu/Highlightr) and [HighlightSwift](https://github.com/appstefan/HighlightSwift) (highlight.js in JavaScriptCore), [CodeEditLanguages](https://github.com/CodeEditApp/CodeEditLanguages) (prebuilt grammars).

## Visual style (ADR-010, ADR-012)

Since phase 15 the look is AIDesk's own design system "Refined Islands" (`design/system/`, frozen 2026-10-22). Its UI colours (frame, islands, text, accent, selection, tabs, feedback, statuses) are AIDesk values evolved from the Islands look, and its geometry keeps the Islands island radius 10 and the tab geometry. The IDE's values that remain unchanged in `design/system/tokens.json` (53 of 94 colour tokens) are:

- the terminal: foreground, cursor, selection and ANSI 0–15 of the Reworked terminal (the background equals the island, `#18191C` dark instead of the IDE's `#191A1C`);
- the editor and syntax colours of the Light / Islands Dark editor schemes (the background equals the island);
- the diff backgrounds and the file status colours (except the dark `file-status-deleted`, lightened to `#878B93` for 3:1 on a selected row);
- `text-on-accent`, the hover and pressed backgrounds and the tab hover.

Their sources:

- [JetBrains intellij-community](https://github.com/JetBrains/intellij-community) (Apache License 2.0), commit `cc8a0a837382f0d9ea7fca7602533a2f0e6cf7a9` (2026-10-13). Attribution: colour and geometry values after JetBrains Islands and the IntelliJ Platform editor schemes, Copyright JetBrains s.r.o. The files:
  - `platform/platform-resources/src/themes/islands/ManyIslandsLight.theme.json`, `ManyIslandsDark.theme.json` — the Islands themes (UI keys and named colours; the phase 14 values the own system evolved from);
  - `platform/platform-resources/src/themes/islands/IslandSchemeDark.xml` (parent Darcula) and `platform/platform-resources/src/themes/expUI/expUI_lightScheme.xml` (parent Default) — the editor schemes; `platform/platform-resources/src/DefaultColorSchemesManager.xml` — Default and Darcula (the terminal ANSI colours `BLOCK_TERMINAL_*`, the console colours and the defaults the two schemes inherit);
  - the terminal: `plugins/terminal/src/org/jetbrains/plugins/terminal/TerminalOptionsProvider.kt` (the Reworked engine is the default), `plugins/terminal/frontend/src/com/intellij/terminal/frontend/view/impl/TerminalSessionColorSchemeUpdating.kt`, `plugins/terminal/src/org/jetbrains/plugins/terminal/block/ui/BlockTerminalColorPalette.kt`, `platform/execution-impl/src/com/intellij/terminal/BlockTerminalColors.kt` (the order of ANSI 0–15), `plugins/terminal/src/org/jetbrains/plugins/terminal/block/ui/TerminalUi.kt`, `plugins/terminal/src/org/jetbrains/plugins/terminal/block/output/TerminalCaretPainter.kt`;
  - the tab geometry: `platform/platform-impl/src/com/intellij/openapi/application/impl/islands/IslandsTabPainter.kt`, `platform/util/ui/src/com/intellij/util/ui/JBUI.java`;
  - the editor and syntax colours, resolved as the IDE does: `platform/editor-ui-ex/src/com/intellij/openapi/editor/colors/impl/EditorColorsSchemeImpl.java`, `DefaultColorsScheme.java`, `AbstractColorsScheme.java`, `platform/core-api/src/com/intellij/openapi/editor/DefaultLanguageHighlighterColors.java`, and the language keys of `json/src/com/intellij/json/highlighting/JsonSyntaxHighlighterFactory.java`, `plugins/yaml/src/YAMLHighlighter.java`, `plugins/markdown/core/src/org/intellij/plugins/markdown/highlighting/MarkdownHighlighterColors.java`, `plugins/sh/core/src/com/intellij/sh/highlighter/ShHighlighterColors.java`, `xml/xml-psi-impl/src/com/intellij/openapi/editor/XmlHighlighterColors.java`;
  - the diff and file status colours: `DIFF_*` and `FILESTATUS_*` of the editor schemes, used as `platform/diff-impl/src/com/intellij/diff/util/DiffDrawUtil.java` and `TextDiffTypeFactory.java` use them.
- [Supporting Islands theme — IntelliJ Platform Plugin SDK](https://plugins.jetbrains.com/docs/intellij/supporting-islands-theme.html): the `Island.*` keys, arc and gap conversion, the recommended contrast between islands and the window background.
- [Islands theme announcement](https://blog.jetbrains.com/platform/2025/09/islands-theme-the-new-look-coming-to-jetbrains-ides/), [Islands becomes the default](https://blog.jetbrains.com/platform/2025/12/meet-the-islands-theme-the-new-default-look-for-jetbrains-ides/): the design intent.
- [NSAppearance — Apple](https://developer.apple.com/documentation/appkit/nsappearance): light / dark appearance and dynamic colours.
- Fonts: SF Pro and SF Mono, the macOS system fonts, used through the system APIs; nothing is bundled, so no font licence or file applies. Direction C's JetBrains Mono (SIL OFL 1.1) was not chosen.
- [WCAG 2.2 contrast](https://www.w3.org/TR/WCAG22/#contrast-minimum) and [non-text contrast](https://www.w3.org/TR/WCAG22/#non-text-contrast): the thresholds of `design/scripts/contrast.py` and the contrast test.
- Phase 15 (ADR-012): the file format of the claude.ai Design System and Design artifact types (their `SKILL.md` and `artifact-type/reference/`, read through the Artifact tool), and the user's AI Mail design system and prototype as a worked example of that format (private artifacts, links in ADR-012). No AI Mail values, texts or components are copied.

## Terminal engine

- [SwiftTerm — official repository](https://github.com/migueldeicaza/SwiftTerm): embedding in macOS, TerminalView and LocalProcessTerminalView, testing, Unicode and terminal recording.
- [SwiftTerm releases](https://github.com/migueldeicaza/SwiftTerm/releases): choose a compatible version, do not rely on a moving main.
- [Ghostty — official repository](https://github.com/ghostty-org/ghostty): libghostty as a candidate embeddable engine. The API/build/integration cost is checked by a spike; performance is compared with the same fixtures. A working example of embedding into Swift/AppKit is cmux (below).

## Terminal protocols

- [kitty keyboard protocol](https://sw.kovidgoyal.net/kitty/keyboard-protocol/): CSI u, unambiguous transfer of Shift+Enter and modifiers.
- [kitty desktop notifications](https://sw.kovidgoyal.net/kitty/desktop-notifications/): OSC 99.
- [iTerm2 proprietary escape codes](https://iterm2.com/documentation-escape-codes.html): OSC 9 notifications, OSC 133 / shell integration and other extensions that CLIs may use.

## CLI and events

- [Claude Code CLI reference](https://code.claude.com/docs/en/cli-reference): the `--session-id`, `--resume`, `--settings`, `--name` flags; check against `claude --help` of the installed version.
- [Claude Code hooks reference](https://code.claude.com/docs/en/hooks): official events and their semantics. Stop/Notification cannot be considered universal task-completed/permission-required without checking: a specific subtype and the current version are needed.
- [Codex developer commands / CLI reference](https://learn.chatgpt.com/docs/developer-commands?surface=cli): launch, available commands and modes.
- [Codex hooks](https://learn.chatgpt.com/docs/hooks): check availability in the installed version and compatibility with the interactive TUI.
- [Codex — official repository](https://github.com/openai/codex): the current implementation and releases, when contracts need clarifying.

Do not copy other people's documents into this bundle in full; keep links and our own verified capability matrices. Do not treat private internal provider transcript formats as an API.

## Git and SQLite

- [git-worktree](https://git-scm.com/docs/git-worktree): create, attach and a machine-readable list.
- [git-status](https://git-scm.com/docs/git-status): format reference; check the concrete parser with the phase 07 fixtures.
- [git-diff](https://git-scm.com/docs/git-diff): staged/unstaged, paths and diff limitations.
- [git (options)](https://git-scm.com/docs/git): `--no-optional-locks` / `GIT_OPTIONAL_LOCKS`, `--literal-pathspecs` and the environment variables AIDesk leaves out (phase 07); [git-status](https://git-scm.com/docs/git-status) porcelain v2 with `-z` and [git-worktree](https://git-scm.com/docs/git-worktree) `list --porcelain -z` were checked against Git 2.52.0 (Homebrew) and 2.50.1 (Apple) in the phase 07 fixtures.
- [SQLite WAL](https://sqlite.org/wal.html): concurrency and checkpoint; WAL does not mean several concurrent writers.
- [SQLite backup API](https://sqlite.org/backup.html): a reference for a consistent backup; choose the implementation according to the wrapper.

## Ready-made products — compare in phase 00 (ADR-008)

Found during the review on 2026-10-13. The descriptions are taken from the READMEs and comparison pages of the vendors (marketing); verify features, licenses and prices on site.

- [cmux](https://github.com/manaflow-ai/cmux): open source, Swift/AppKit + libghostty (the same stack). Vertical tabs with branch / cwd / last notification, notifications via OSC 9/99/777 and the `cmux notify` CLI for agent hooks, jump to the latest unread (Cmd+Shift+U). It does not isolate changes via worktrees. A candidate for a fork or a source of solutions for embedding libghostty.
- [Conductor](https://www.conductor.build/workflows/run-parallel-codexes): a Mac app, Claude Code and Codex in isolated worktrees, diff, checks, PR flow; closed source, Apple Silicon only.
- [Superset](https://superset.sh/compare/conductor-alternative): any CLI agents, a worktree per task, macOS; source-available (ELv2), has a paid plan.
- Crystal (continued under the name Nimbalyst), Orca: open source, cross-platform — according to the [Superset comparison](https://superset.sh/compare/conductor-vs-crystal).

Comparison criteria: R01–R12 from `PRODUCT.md`, especially horizontal tabs per project, a shared folder without a mandatory worktree, the tree and the editor, reliable statuses, resources with 30 PTYs.

## Windows version (ADR-014)

Found on 2026-11-28. As everywhere in this file, a source does not confirm compatibility on the test machine: phase 23 measures.

- [Libghostty 1.0 — Mitchell Hashimoto](https://mitchellh.com/writing/libghostty-1-0): libghostty-vt, its C API, the platforms, and what the host writes itself (renderer, input).
- [Ghostty — official repository](https://github.com/ghostty-org/ghostty): the releases and the Windows build of libghostty-vt.
- [Microsoft.Windows.Console.ConPTY — NuGet](https://www.nuget.org/packages/Microsoft.Windows.Console.ConPTY): the official ConPTY package (`conpty.dll`, `OpenConsole.exe`).
- [Creating a pseudoconsole session — Microsoft](https://learn.microsoft.com/en-us/windows/console/creating-a-pseudoconsole-session): the ConPTY API.
- [win32-input-mode specification — microsoft/terminal](https://github.com/microsoft/terminal/blob/main/doc/specs/%234999%20-%20Improved%20keyboard%20handling%20in%20Conpty.md): full key events through ConPTY.
- [Windows App SDK 1.6 release notes — Microsoft](https://learn.microsoft.com/en-us/windows/apps/windows-app-sdk/release-notes/windows-app-sdk-1-6): Native AOT support.
- [XamlToolkit.WinUI.Terminal](https://www.nuget.org/packages/XamlToolkit.WinUI.Terminal/) and [EasyWindowsTerminalControl](https://github.com/MitchCapper/EasyWindowsTerminalControl): the community terminal controls tried first in phase 23.
- [Claude Code setup](https://code.claude.com/docs/en/setup) and [hooks reference](https://code.claude.com/docs/en/hooks): the native Windows install, the hooks' `shell` field and exec form.
- [Codex on Windows](https://developers.openai.com/codex/windows) and [Codex hooks](https://developers.openai.com/codex/hooks): the native run, the Windows sandbox, the hook files and the Windows override of a hook command.
- [swift-winui](https://github.com/thebrowsercompany/swift-winui): the Swift bindings considered and rejected.
- [GitHub Actions billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions) and [runner pricing](https://docs.github.com/en/billing/reference/actions-runner-pricing): the included amount and the price of a Windows runner minute.

## Shell alternatives considered

- [Tauri architecture](https://v2.tauri.app/concept/architecture/).
- [Electron introduction](https://www.electronjs.org/docs/latest/).

They are kept to explain the choice. Development in this plan is native; revising the stack is a separate ADR, not a side optimization.
