<p align="center">
  <img src="app/AIDesk/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="112" height="112" alt="AIDesk icon">
</p>

<h1 align="center">AIDesk</h1>

<p align="center">
  <strong>Every coding agent, one window.</strong><br>
  A native Mac app for running Claude Code, Codex and shells across all your projects,<br>
  and for seeing at once which agent is waiting for you.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/status-beta-c0690a" alt="Status: beta">
  <img src="https://img.shields.io/badge/macOS-15%2B-2f64e0" alt="macOS 15 or later">
  <img src="https://img.shields.io/badge/Apple%20silicon-M1%2B-2f64e0" alt="Apple silicon, M1 or later">
  <img src="https://img.shields.io/badge/Swift-6-1f8a4c" alt="Swift 6">
</p>

<p align="center">
  <a href="#know-who-needs-you">Attention</a> ·
  <a href="#run-what-the-agent-suggests">▶ Run</a> ·
  <a href="#tab-groups">Tab groups</a> ·
  <a href="#history-and-resume">History</a> ·
  <a href="#find-anything">Find</a> ·
  <a href="#changes-worktrees-and-branches">Changes</a> ·
  <a href="#a-light-editor-that-respects-your-agents">Editor</a> ·
  <a href="#keyboard">Keyboard</a> ·
  <a href="#install">Install</a>
</p>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="app/docs/images/overview-dark.png">
  <img src="app/docs/images/overview-light.png" alt="The AIDesk window: projects with attention badges on the left; in the middle a Claude Code terminal under tab groups, with a ▶ beside the command it suggests; the file tree and usage limits on the right.">
</picture>

<p align="center"><sub>All screenshots show demo projects and demo sessions, drawn by the app's own views. They follow your GitHub theme where both versions exist.</sub></p>

## Why AIDesk

AIDesk began as a way out of a stack of PhpStorm windows that stayed open mostly for their terminals. It keeps the real terminals you already know and adds what a window per project cannot give you: one place that knows every session of every project.

It is a small tool of our own, written in Swift for our own process. When something gets in the way, we change it.

| You want to | With an IDE window per project | With AIDesk |
|---|---|---|
| Work across many projects | Windows on top of each other, each with its own terminal tabs | One window, projects in a column, <kbd>⌘</kbd><kbd>⌥</kbd><kbd>↑</kbd> <kbd>⌘</kbd><kbd>⌥</kbd><kbd>↓</kbd> to switch |
| Know who waits for you | Look through the windows and tabs | Attention list, notification, Dock counter, <kbd>⇧</kbd><kbd>⌘</kbd><kbd>U</kbd> opens the next one |
| Find a session | Remember its window and tab | <kbd>⌘</kbd><kbd>K</kbd> searches all projects by title, agent, folder, notes and session ID |
| Run a command the agent suggests | Copy it out of the reply and retype it | A ▶ beside it runs it in the agent's shell mode |
| Keep many tabs in order | Scroll through a long row of tabs | Tab groups with a name and a colour, collapsed with a click |
| Return to a conversation | Find the ID, type `--resume` by hand | History with the recorded output and a Resume button |
| See what an agent changed | A full IDE for its changes panel | The Changes tab beside the terminal, with worktree and branch |
| Check your limits | Ask each CLI separately | 5-hour and weekly limits, as the CLIs reported them |

AIDesk does not replace a full IDE: it has no inspections, refactorings or debugger. Keep your IDE for that work.

## Know who needs you

<table>
<tr>
<td>

An agent that waits for permission or finishes its turn gets a ring on its tab, a badge on its project, a row in the Attention list, a macOS notification and the Dock counter. <kbd>⇧</kbd><kbd>⌘</kbd><kbd>U</kbd> opens the next one.

- **Statuses come from facts.** They are read from the CLIs' own hooks and terminal signals. Without them the state is "unknown", never a guess from silence.
- **Background work is understood.** A Claude Code session with commands still running stays "working in the background" and does not call you until it is really done.
- **Mark as Unread** puts a session back in the list, so you can return to it later. It survives Quit and a restart.
- **No notification** for the session you are looking at, and sound and the Dock counter can be turned off.
- **Notification history.** The clock button after "Attention" lists the last 20 notifications, also after a restart. A click opens the session, and Clear History empties the list.

</td>
<td width="34%">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="app/docs/images/notification-history-dark.png">
  <img src="app/docs/images/notification-history-light.png" alt="Notification History: four sessions that finished, failed or need permission, with their projects and times, and a Clear History button.">
</picture>
</td>
</tr>
</table>

## Sessions side by side

Each session is a real terminal tab with Claude Code, Codex or a shell, in the project's folder or one of its worktrees. <kbd>⌘</kbd><kbd>D</kbd> shows a second session beside the first, and hidden tabs keep running.

![Two sessions in a split: Claude Code working on the left, another one asking for permission on the right.](app/docs/images/split.png)

- Links in a terminal open with a click, and file paths with <kbd>⌘</kbd>-click: a project's file opens in the editor.
- <kbd>⌘</kbd><kbd>V</kbd> with a screenshot on the clipboard attaches it in Claude Code and Codex.
- <kbd>⌘</kbd><kbd>F</kbd> finds text in the output of the terminal you are in.
- <kbd>⌘</kbd><kbd>+</kbd> <kbd>⌘</kbd><kbd>−</kbd> <kbd>⌘</kbd><kbd>0</kbd> change the terminal font size.
- Tabs show the Claude Code and Codex logos, and a shell tab shows `$`.

## Run what the agent suggests

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="app/docs/images/run-command-dark.png">
  <img src="app/docs/images/run-command-light.png" alt="The end of a Claude Code reply that suggests ! php artisan migrate, with a round ▶ button in the margin of that line.">
</picture>

When Claude Code or Codex suggests a command to run with `!`, a ▶ appears beside it, also when the command is in a code block or wraps over several lines. Hover it to see the whole command. A click types it into the agent's shell mode and runs it, only while the agent waits for you. Nothing runs by itself.

## Tab groups

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="app/docs/images/tab-groups-dark.png">
  <img src="app/docs/images/tab-groups-light.png" alt="A tab bar with the blue group Billing holding Payment history and Export, a Codex tab Release with an amber shield, and the collapsed orange group Checkout with two tabs and a waiting dot.">
</picture>

Group a project's tabs as in Chrome: a tab's menu → Add Tab to Group, or <kbd>⌥</kbd><kbd>⇧</kbd><kbd>⌘</kbd><kbd>G</kbd>. A group has a name and one of nine colours, and a line of its colour runs under its tabs. Drag tabs in and out. Click the chip to collapse the group (<kbd>⌥</kbd><kbd>⌘</kbd><kbd>G</kbd>). A collapsed group still shows the dot of an agent in it that waits for you. Groups stay after a restart.

**Codex — Full Access.** A separate item in "+ Session" starts Codex without its sandbox and approvals, for that one tab. The tab has an amber shield, as Release above, and its header says "Full Access". Other Codex tabs stay as they were.

## Your projects, in your order

- Drag projects and tabs to reorder them. The order stays after a restart.
- Pin the projects you use most, group the rest, rename any of them.
- **Hide** a project, or **Hide Until** a chosen moment. Its sessions keep running, and a waiting agent still reaches you.

## History and Resume

Sessions are saved when you quit. Quitting asks first and then ends the programs still running. After a restart, every session comes back as a read-only history with its recorded output, and nothing starts by itself. **Resume** continues the agent's conversation with the CLI's own resume, and **New Run** starts the program again.

![A finished session shown as history, with the Resume and New Run buttons above its recorded output.](app/docs/images/history.png)

## Find anything

<table>
<tr>
<td width="50%"><img src="app/docs/images/search.png" alt="The search popup, listing the Claude Code sessions of all projects with their states."></td>
<td>

<kbd>⌘</kbd><kbd>K</kbd> searches every project by title, agent, folder, notes and session ID, including the ID that Claude Code's `/status` shows.

<kbd>⌘</kbd><kbd>E</kbd> lists the current project's sessions, latest activity first.

<kbd>⌘</kbd><kbd>P</kbd> finds a file in the shown folder.

<kbd>⌘</kbd><kbd>F</kbd> finds text in the open file, or in the output of the terminal you are in.

</td>
</tr>
</table>

**Go to File** (<kbd>⇧</kbd><kbd>⌘</kbd><kbd>O</kbd>) opens any file of the project by name. **Find in Files** (<kbd>⇧</kbd><kbd>⌘</kbd><kbd>F</kbd>) finds text in all the project's files, with case, whole words or a regular expression. Results are grouped by file with a preview of the match, `vendor` and `node_modules` are skipped, and <kbd>↩</kbd> opens the file at the line.

<table>
<tr>
<td width="38%">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="app/docs/images/go-to-file-dark.png">
  <img src="app/docs/images/go-to-file-light.png" alt="Go to File with the query bill, finding BillingController.php in app/Http/Controllers.">
</picture>
</td>
<td>
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="app/docs/images/find-in-files-dark.png">
  <img src="app/docs/images/find-in-files-light.png" alt="Find in Files with the query payment: 7 matches in 3 files grouped by file on the left, and the selected match in README.md previewed on the right.">
</picture>
</td>
</tr>
</table>

## Changes, worktrees and branches

The Changes tab shows the Git status and diff next to the terminal. AIDesk only reads Git unless you ask: viewing a diff never stages or commits. On request it creates or removes a worktree, creates a branch and switches branches, never by force. Projects with several repositories list each one with its branch. Commit, push and the rest stay in the terminal.

![A read-only diff of a PHP file in a worktree above the terminal, with the list of changed files on the right.](app/docs/images/changes.png)

## A light editor that respects your agents

A file tree and an editor with syntax highlighting, for the small fixes that do not need an IDE. Files are saved as you type, and a file that another program changed is never written over: you choose what to keep. Text that could not be written is kept as a draft and offered back.

![The editor with the banner "The file changed on disk", offering Reload from Disk and Overwrite.](app/docs/images/editor-conflict.png)

A Markdown file has Code, Split and Preview views, as in PhpStorm. Links to the project's other `.md` files open them, and nothing is loaded from the internet by itself.

![A README.md in the Split view: the Markdown source on the left and its preview with headings, a task list and a table on the right.](app/docs/images/markdown.png)

## Timeline and usage

The Timeline tab lists a session's tasks and events, with the full date, time and zone, and you can add your own notes to them. The Usage panel shows the 5-hour and weekly limits as Claude Code and Codex reported them in sessions AIDesk started, with when and from which session. AIDesk fetches nothing for this.

![The Timeline tab of a session on the right: Task started, Working, Task finished and a note, each with its source and time, above the Usage panel.](app/docs/images/timeline.png)

## Light and dark themes

AIDesk follows macOS, or stays Light or Dark if you choose, from View → Appearance. The whole window changes at once, the terminals get a palette of their own, and nothing restarts. Claude Code follows the switch in a running session. Codex keeps its old background until a new session or a resume.

<table>
<tr>
<td width="50%"><img src="app/docs/images/overview-light.png" alt="The AIDesk window in the light theme."></td>
<td width="50%"><img src="app/docs/images/overview-dark.png" alt="The same AIDesk window in the dark theme."></td>
</tr>
</table>

## Made to be left alone

<table>
<tr>
<td>

- **Your CLI settings stay yours.** Hooks attach only to the sessions AIDesk starts, and only while you keep them on. `~/.claude` and `~/.codex` are not changed.
- **Your data stays on your Mac.** There is no account, and AIDesk sends nothing of its own to any server.
- **Nothing an agent prints runs by itself.** A suggested command runs only when you click its ▶, and Full Access is only for the tab where you chose it.
- **Opening a project runs nothing of it.** Status and diff turn off the filters a repository defines in its own Git configuration. A link to a file outside the project opens read-only until you choose otherwise.
- **Recordings have limits.** By default 2 GB in all and 90 days per run, and you can change both. They stay out of Time Machine, because they can hold secrets a program printed.

</td>
<td width="36%"><img src="app/docs/images/settings.png" alt="The Settings window: agent events, attention, terminal font size, editor and terminal history."></td>
</tr>
</table>

## Fast with a large archive

| Measure | Result |
|---|---|
| Switching tabs, p95, with 30 running sessions and 1000 saved | 38.5 ms |
| Memory of the app itself in the same run, without the programs in it | 128 MB |
| Launch with 1000 saved sessions | up to 303 ms |
| Find in Files in a project of 58 005 files, the first search with a cold cache | 383 ms |

Measured on an M2 Pro: the sessions with deterministic test programs instead of real agents, Find in Files on a generated project with `vendor` and `node_modules`. The method and budgets are in [PERFORMANCE.md](PERFORMANCE.md).

## Keyboard

| Action | Keys | Action | Keys |
|---|---|---|---|
| New session | <kbd>⌘</kbd><kbd>T</kbd> | Next agent that waits | <kbd>⇧</kbd><kbd>⌘</kbd><kbd>U</kbd> |
| Close session | <kbd>⌘</kbd><kbd>W</kbd> | Search everything | <kbd>⌘</kbd><kbd>K</kbd> |
| Tab 1–9 | <kbd>⌘</kbd><kbd>1</kbd>…<kbd>9</kbd> | Project's sessions | <kbd>⌘</kbd><kbd>E</kbd> |
| Previous / next tab | <kbd>⇧</kbd><kbd>⌘</kbd><kbd>[</kbd> <kbd>⇧</kbd><kbd>⌘</kbd><kbd>]</kbd> | Find file | <kbd>⌘</kbd><kbd>P</kbd> |
| Previous / next project | <kbd>⌘</kbd><kbd>⌥</kbd><kbd>↑</kbd> <kbd>⌘</kbd><kbd>⌥</kbd><kbd>↓</kbd> | Go to file | <kbd>⇧</kbd><kbd>⌘</kbd><kbd>O</kbd> |
| Split / close the split | <kbd>⌘</kbd><kbd>D</kbd> <kbd>⇧</kbd><kbd>⌘</kbd><kbd>D</kbd> | Find | <kbd>⌘</kbd><kbd>F</kbd> |
| Terminal font size | <kbd>⌘</kbd><kbd>+</kbd> <kbd>⌘</kbd><kbd>−</kbd> <kbd>⌘</kbd><kbd>0</kbd> | Find in files | <kbd>⇧</kbd><kbd>⌘</kbd><kbd>F</kbd> |
| New tab group | <kbd>⌥</kbd><kbd>⇧</kbd><kbd>⌘</kbd><kbd>G</kbd> | Side panel | <kbd>⌘</kbd><kbd>B</kbd> |
| Collapse / expand the group | <kbd>⌥</kbd><kbd>⌘</kbd><kbd>G</kbd> | Branches | <kbd>⌥</kbd><kbd>⌘</kbd><kbd>B</kbd> |
| | | Back to the terminal | <kbd>⌘</kbd><kbd>J</kbd> |

## Install

You need an Apple silicon Mac (M1 or later) with macOS 15 or later. Claude Code and Codex are not included: install and sign in to them as usual.

1. Open `AIDesk-<version>-<build>.dmg` and drag AIDesk to Applications.
2. Double-click AIDesk. The build is signed with a Developer ID but not notarized, so macOS refuses the first time: choose **Done**, not Move to Trash.
3. Open System Settings → Privacy & Security, scroll to the message about AIDesk and choose **Open Anyway**.

Updating, going back and removing the app are described in [INSTALL.md](app/docs/INSTALL.md). There is no automatic update.

To build from source (commands and tool versions are in [BUILD.md](app/docs/BUILD.md)):

```sh
cd app
Scripts/build.sh Release
Scripts/check.sh
```

## Good to know

- **It is a beta.** The full list of limits is in [KNOWN-ISSUES.md](app/docs/KNOWN-ISSUES.md).
- **Programs do not survive Quit or a crash.** AIDesk owns its terminals, so they end with it. Resume continues an agent's conversation in a new run.
- **<kbd>⌘</kbd><kbd>K</kbd> does not search terminal output.** It searches titles, agents, folders, notes and IDs. <kbd>⌘</kbd><kbd>F</kbd> finds text in the output of the terminal you are in.
- **AIDesk is not a sandbox.** Like Terminal, it and what you run in it can reach what your user can. See [SECURITY.md](SECURITY.md).
- **Terminal recordings can hold secrets** that a program printed. Do not send the data folder to anyone.

The everyday guide is in [USER-GUIDE.md](app/docs/USER-GUIDE.md).

## Built with

Swift 6, SwiftUI and AppKit, [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) for the terminal, [GRDB](https://github.com/groue/GRDB.swift) over SQLite for storage, and the Git CLI you already have installed. There is no Electron, no server and no cloud sync.

## Contributing

Bug reports and pull requests are welcome. [CONTRIBUTING.md](CONTRIBUTING.md) explains how to build AIDesk, run the checks and send a change.

## License

AIDesk is released under the [MIT License](LICENSE).

## Developing AIDesk

The project is built in phases, and a phase is run by an agent in its own session. Start one with `/phase NN` in Claude Code, or with [prompts/RUN-PHASE.txt](prompts/RUN-PHASE.txt) in Codex. The procedure is in [START-HERE.md](START-HERE.md), and the current state is in [STATUS.md](STATUS.md).

| File / folder | Purpose |
|---|---|
| [START-HERE.md](START-HERE.md) | The single procedure for starting, running, finishing and resuming a phase |
| [STATUS.md](STATUS.md) | Environment, current phase, hard dependencies, results and blockers |
| [AGENTS.md](AGENTS.md), [CLAUDE.md](CLAUDE.md) | General rules for agents in this project |
| [PRODUCT.md](PRODUCT.md) | User requirements, boundaries and priorities |
| [UX.md](UX.md) | Interface behaviour, hotkeys, close policy, notifications |
| [DESIGN-SYSTEM.md](DESIGN-SYSTEM.md) | The own design system in `design/`, light and dark themes, tokens, terminal palette |
| [ARCHITECTURE.md](ARCHITECTURE.md) | Modules, processes, data flows, storage |
| [DATA-MODEL.md](DATA-MODEL.md) | Entities, events, states and migrations |
| [CLI-INTEGRATION.md](CLI-INTEGRATION.md) | Real terminals, CLI flags, hooks, terminal signals, time |
| [PERFORMANCE.md](PERFORMANCE.md) | Load, perf-smoke, measurement method, budgets |
| [TESTING.md](TESTING.md) | Automated tests, manual checks, load and recovery |
| [ROADMAP.md](ROADMAP.md) | Phase order, dependency graph, scope and checkpoints |
| [BACKLOG.md](BACKLOG.md) | Ideas and wishes |
| [RISKS.md](RISKS.md) | Open decisions and technical risks |
| [ACCEPTANCE.md](ACCEPTANCE.md) | Verifiable acceptance of requirements |
| [SOURCES.md](SOURCES.md) | Official sources and ready-made products for comparison |
| `phases/` | Phase assignments: goal, steps with IDs, checks, criteria |
| `prompts/`, `.claude/commands/` | The single phase launch assignment |
| `handoffs/` | Template and phase reports with the step table |
| `decisions/` | Register of architecture decisions, ADRs and template |
| `validation/` | Report template, perf-smoke, plan check |
| `prototypes/` | Screenshots, sources of the variants and the openable mockup |
| `app/` | App code; build, test and run: [BUILD.md](app/docs/BUILD.md) |
| `experiments/` | Throwaway phase spikes |
