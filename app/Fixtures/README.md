# Fixtures

Deterministic test programs. They need no network, model, API key or user sources, and they exit or are killed by the test that started them (`AIDeskTestSupport`: `FixtureProcessRunner`, `SessionFixture`, or the PTY runtime in the app tests). Every zsh here runs with `-f`, so the user's shell startup files (`~/.zshenv` and the rest) never change what a fixture does. The Python fixtures use `/usr/bin/python3 -I` (Xcode command line tools), not the user's Python.

| File | What it does |
|---|---|
| `exit-with.sh <code>` | Prints `EXIT <code>` and exits with that code |
| `print-context.sh` | Prints the working directory, PATH, `FIXTURE_VALUE` and whether `TMPDIR` was inherited |
| `spawn-tree.sh [--wait]` | Starts a child and a grandchild in its process group; without `--wait` exits and leaves them behind |
| `own-group-tree.sh [--ignore-term]` | Starts a child, a grandchild and a process in its own process group (like Codex MCP servers), prints `CHILD` / `GRANDCHILD` / `OWN-GROUP <pid>`, then `TREE-READY`, and waits; with `--ignore-term` it survives SIGTERM and SIGHUP |
| `silent.sh` | Prints `SILENT-READY` and waits for one line of input, like an agent waiting for the user |
| `interrupt-twice.sh` | Prints `INTERRUPT-READY`; exits with code 0 on the second Ctrl+C (SIGINT from the terminal), like the CLIs with an empty input field |
| `ticker.sh [interval]` | Prints a numbered 80-byte line every interval seconds (default 0.1) until killed |
| `burst.sh [n]` | Prints n numbered 80-byte lines (default 100000) as fast as the terminal reads them, then `BURST-DONE n`, then waits for Enter |
| `winch.sh` | Prints `SIZE <rows> <cols>` at start and after every SIGWINCH |
| `agent-events.sh <dir> [provider]` | Plays an agent CLI (phase 04): prints `AGENT-READY`, then runs the actions in `<dir>/*.event` files as they appear, in name order — `hook <Event>` through the real `$AIDESK_HOOK` (provider `claude` by default), `hookjson <Event> <fields>` with more JSON fields, `spawn <seconds>` (a `sleep` child in the background, phase 20), `osc <payload>` (OSC 7501), `title <text>` (OSC 2), `notify` (OSC 9), `bell` — and prints `DID <action>` after each |
| `agent-load.sh [provider]` | A busy agent for perf-smoke (phase 04): an OSC 2 title spinner ten times a second with the topic changing every 5 s, and a hook event through the real `$AIDESK_HOOK` every half second (a prompt, tool uses, a Stop every 5 s); prints `LOAD-READY` |
| `osc-emitter.sh` | Prints OSC 0/2/7/9/99/777/133/52 and BEL, then `cat`s `escape-in-file.txt`, which has the same codes inside ordinary text |
| `altscreen.py` | Enters the alternate screen, draws a box, exits it on `x` |
| `keybytes.py [--kitty N] [--bracketed]` | Prints the bytes it receives as hex, one line per read; exits on `QUIT` |
| `colorscheme.py` | Subscribes to colour-scheme updates (`CSI ? 2031 h`), asks for the scheme (`CSI ? 996 n`) and the colours (OSC 10, 11 and OSC 4 for ANSI 0–15), prints each answer escaped on its own line (`REPLY \x1b[?997;1n`), asks again after each scheme notice; exits on `q` |
| `ansi-colors.sh` | Prints the 16 ANSI colours as text and as backgrounds, the text attributes, a truecolor and a 256-colour sample, then `ANSI-READY`, and waits for a line |
| `unicode.txt` | Cyrillic, CJK, emoji, combining marks, RTL and box drawing (Cyrillic test data, `validation/13-english-translation.md`) |
| `red-square.png` | A small PNG for the image paste and drop checks |
| `suggested-commands/` | What Claude Code 2.1.319 (`claude-2.1.319.ans`) and Codex 0.166.0 (`codex-0.166.0.ans`) printed when asked to suggest `ls -la` with `!` (phase 21, F26): the reply segment of a real recording, verbatim, after a screen clear; the rest of the recording (the account, the limits, the MCP servers) is left out. `SuggestedCommandTests` feeds them to a terminal and expects `! ls -la` and `!ls -la` |
| `highlight-samples/` | One file per highlighted language (phase 06): PHP, JavaScript, TypeScript, TSX, JSON, YAML, Markdown, shell, Swift, CSS, HTML, and a plain text file — for the visual check of the highlighting in both themes. Copy it to a temporary folder before adding it as a project, so editing never changes the repository |

The PTY fixtures are the verified versions of `experiments/phase-00/fixtures/`, rewritten in zsh where that needs no Python.
