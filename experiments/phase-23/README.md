# Phase 23 spike: the Windows stack on the Surface

An experiment for ADR-014 (stack A: WinUI 3 + C# Native AOT, libghostty-vt,
ConPTY). It is not the Windows product and nothing in it is promised to stay.
Steps, gates and the report live in `phases/23-windows-feasibility.md` and
`handoffs/23-windows-feasibility.md` at the repository root.

## What is here

| Path | What it is |
| --- | --- |
| `src/Core` | Code with no Windows API (net10.0): the hook envelope, the Claude status table, win32-input-mode, the libghostty-vt bindings, the SQLite schema, the design tokens, the report format. Builds on the Mac too. |
| `src/App` | `AIDeskSpike.exe`: the WinUI 3 window (unpackaged, self-contained, x64, Native AOT), ConPTY sessions in Job Objects, the libghostty-vt renderer on Win2D, the hook pipe, `--measure`. |
| `src/Hook` | `aidesk-hook.exe`: the hook command (Native AOT). Always silent, always exit 0, at most 2 s. |
| `src/Fixture` | `aidesk-fixture.exe`: the test programs (`stream`, `wait`, `burst`, `signals`, `unicode`, `altscreen`, `keys`, `modes`, `hooks`). |
| `src/Ready.XamlToolkit`, `src/Ready.Easy` | Step 23.7: the two ready-made WinUI 3 terminal controls with the same probe (`src/Ready/Shared/ProbeWindow.cs`). |
| `tests/Core.Tests` | Tests of `src/Core` (xunit.v3). |
| `scripts/` | `ci.ps1` (the build), `fetch-ghostty-vt.ps1`, and the cmd scripts for the Surface. |
| `vendor.json` | libghostty-vt: version, tag, commit, license, URL and SHA-256. |

Exact versions: `global.json` (the .NET SDK) and `Directory.Packages.props`
(every package, in `[x]` form).

## Building

The spike is built by the `windows-spike` workflow, started by hand only
(Actions → windows-spike → Run workflow, branch `phase-23`; variant `aot`, or
`aot+jit` to also get the same window without AOT). On a Windows machine with
the .NET SDK of `global.json` and Visual Studio's C++ build tools:

```cmd
pwsh -File experiments\phase-23\scripts\ci.ps1 -Variants aot
```

The result is `out\artifact\` (ignored by Git): `aot\`, `jit\` (with
`aot+jit`), `ready-xamltoolkit\`, `ready-easy\` and `logs\` (`build-info.txt`, test output, the 23.7 build logs).

### On the Mac (checks only)

The spike's own SDK lives in `.dotnet/` (ignored by Git), installed with
Microsoft's `dotnet-install.sh --version 10.0.404 --install-dir
experiments/phase-23/.dotnet --no-path`; `scripts/dotnet-local.sh` keeps its
home folder, NuGet cache and telemetry setting inside that folder. The core
builds and its tests run; the WinUI projects get a C#-only compile
(`Directory.Build.targets`, `SpikeCSharpOnly`): no XAML compiler, no
manifest, nothing that runs.

```sh
scripts/dotnet-local.sh run --project tests/Core.Tests -c Release
scripts/dotnet-local.sh build src/App -c Release -r win-x64 -p:Platform=x64 -t:Compile \
  -p:SpikeCSharpOnly=true -p:EnableWindowsTargeting=true -p:WindowsAppSDKSelfContained=false
```

## On the Surface

1. Download the artifact from the workflow run (the zip at the bottom of the
   run page) and unpack it into
   `C:\Sites\aidesk\experiments\phase-23\out\surface\` (ignored by Git).
2. The builds are not signed. On the first start Windows SmartScreen shows
   "Windows protected your PC": **More info → Run anyway**. Nothing is
   installed; deleting the folder removes everything.
3. In `cmd`, from the `aot` folder:

```cmd
cd /d C:\Sites\aidesk\experiments\phase-23\out\surface\aot
collect-env.cmd
AIDeskSpike.exe
```

### The window

- **New session**: a menu of `launch-profiles.json` (shells, the fixtures,
  `claude` and `codex` when they are on PATH). **Close session** ends the
  session's whole process tree. **Theme** goes system → light → dark.
- The sidebar lists the sessions with their PID and status; a click shows a
  session. The others go on without a view.
- Copy: select with the mouse, then Ctrl+Shift+C. Paste: Ctrl+Shift+V or a
  right click (bracketed when the program asked for it). Dropping files types
  their quoted paths.
- `--theme light|dark` fixes the theme; `--conpty package` uses the ConPTY of
  the NuGet package (its own `OpenConsole.exe`) instead of the one built into
  Windows.

### Measurements

```cmd
measure-all.cmd empty
measure-all.cmd
```

The first line is the first gate (23.4): the empty window only. The second
runs every profile, one process each, about 20 minutes, and moves the
`measure-*.txt` reports into `raw\`. Before it: the charger on, the Balanced
power mode, other apps closed; do not touch the keyboard or mouse while it
runs. A single profile: `AIDeskSpike.exe --measure <profile>`, with
`--seconds N`, `--sessions N` and `--conpty builtin|package`. The profiles are
listed in `src/App/Measure/MeasureRunner.cs`.

Memory is the private working set, with private bytes and the working set
beside it; CPU is percent of one logical core. ConPTY hosts
(`conhost.exe` / `OpenConsole.exe`) and the programs are counted apart from
the app.

### The process tree (23.6)

```cmd
powershell -NoProfile -ExecutionPolicy Bypass -File tree-check.ps1 -Mode close
powershell -NoProfile -ExecutionPolicy Bypass -File tree-check.ps1 -Mode kill
```

Starts the `tree` profile (cmd, Windows PowerShell, a nested cmd → PowerShell
→ fixture tree, two fixtures; `-Profiles` picks others), closes the window or
kills the app, and lists every process of its tree still alive 3 s later in
`raw\tree-check-*.txt`. `-ConPty package` does the same with the package's
ConPTY. `-ExecutionPolicy Bypass` applies to that one process only.

### The renderer (23.8)

`measure-all.cmd render` runs the empty window, then `--measure stream` in
each render mode: `--render direct` (the default: every row's text laid out
in every frame), `rows` (a row is recorded once into a command list and
replayed while its cells stay the same) and `bitmaps` (a bitmap per row; out
of the series since build 7, the most expensive).
The stream is the Mac's load by default, a shown ticker of 810 B/s
(`fixture-stream`); `--profiles fixture-fast` gives 200 KB/s; `--fps 30`
caps the frame rate (60 by default). The report adds the CPU per frame, the
UI-thread time per frame and the rows drawn and reused per frame.

### The shells (23.9)

`measure-all.cmd shells` runs `--measure shells` on the built-in ConPTY and on
the package. Each shell (cmd, Windows PowerShell, PowerShell 7 when `pwsh.exe`
is on PATH, Git Bash when `C:\Program Files\Git\bin\bash.exe` exists) gets
its own session; the check types into it and reads the screen back as text
(`Measure/ScreenReader.cs`, the render state a view uses). A check passes when
the shell's own answer is on the screen (a sum like `1000+1` → `1001`, never
the typed text), and its line gives the time. The checks: a command, Unicode
(Cyrillic, emoji, a ZWJ family, CJK: the typed line and the output),
a multiline paste (bracketed when the shell asks for mode 2004; then it runs
after one Enter, as in a terminal), the alternate screen (entered and left,
the main screen kept), Ctrl+C in the alternate screen and in a long command,
a resize to 80×24 and back (the fixture's `size` reports what the program
sees), then hidden: an 810 B/s stream, 10 s of quiet waiting (the app's and
the children's CPU) and a 16 MB burst, after which the screen must show the
fixture's `burst done bytes=16777216`. A failed check adds `_screen` with the
last rows, the user's folder and `user@host` cut. Selection and copy stay
the user's check: open each shell from the menu, select with the mouse,
Ctrl+Shift+C, paste somewhere else.

### Keys (23.10)

`measure-all.cmd keys` runs `--measure keys` four times: the built-in ConPTY
and the package, each with the keys sent as win32-input-mode (what the view
does once ConPTY asks with `CSI ? 9001 h`) and as VT (`--keys vt`, the view's
own xterm table, to show what plain VT loses). The fixture's `keys` mode reads
the raw console input and also writes each event to a log, which the check
compares with what it sent: vk, the character and Shift / Ctrl / Alt. The
matrix: Enter with each modifier, `\` + Enter, Esc, Ctrl+C and other
Ctrl+letters, Alt+B / Alt+F as Meta, the arrows, Home and End with each
modifier, Tab, Shift+Tab, Backspace, Delete, "привет" on the Russian layout
and an emoji typed as text (Win+.). The report also has TERM / TERM_PROGRAM /
WT_SESSION as a program sees them and every private mode ConPTY sets.

`measure-all.cmd cli-modes "<folder>"` starts Claude Code and Codex in a folder
both already trust (no trust question is answered), each with the variables
ConPTY gives and with the Mac's (`--term mac`: `TERM=xterm-256color`,
`COLORTERM=truecolor`, `TERM_PROGRAM=AIDeskSpike`), records the modes they ask
for and leaves them with Ctrl+C twice. No prompt is typed. It hashes the
global CLI files before and after.

The keys a real keyboard gives through the view, image paste and drag-and-drop
stay the user's check: `AIDeskSpike.exe --cli-folder "<folder>"`, then the
menu's fixture keys, Claude Code and Codex.

### Signals (23.11)

`measure-all.cmd signals` runs `--measure signals` on both ConPTY sources (about 2 minutes, no typing: Git Bash gets a typed emoji). `measure-all.cmd signals "C:\Sites\aidesk"` also starts Claude Code and Codex there and looks at their start screen, without a task, then leaves with Ctrl+C twice.

- The fixture (`aidesk-fixture.exe signals 300`) sends OSC 0 / 2 (title), OSC 9 / 99 / 777 (notifications), BEL, OSC 7 and OSC 9;9 (cwd), OSC 133 A / B / C / D (shell markup), OSC 9;4 (progress) and OSC 7501 (program status).
- `raw_*` is what ConPTY hands the app (`OscSniffer`: the OSC number and the field naming the command, the count and the terminator, never the content). `engine_*` is what libghostty-vt reports from the same bytes: title, pwd, notifications, bell, progress, semantic prompt, program status, and the numbers of OSCs it does not implement.
- The shells: each at its prompt after one `echo`; their raw OSCs, title (the user's name taken out) and engine signals.
- `gitbash_emoji_echo`: the raw bytes Git Bash echoes for an emoji typed as the view sends Win+. text, for the black cells seen on its edit line in 23.10.
- With a folder: the CLIs' raw OSCs, title and engine signals at the start screen and after they leave; the global CLI files hashed before and after.

### The ready-made controls (23.7)

When they build, `ready-xamltoolkit\ReadyXamlToolkit.exe` and
`ready-easy\ReadyEasy.exe` (next to `aot\`, each with its own
`aidesk-fixture.exe`) each open a window, run the `signals` fixture, take
the terminal out of the window for 6 s and put it back, and write
`ready-<control>-<time>.txt` next to their exe after about 20 s; the window
stays open unless started with `--exit`. Look whether the terminal shows the
fixture's lines again after it comes back. A failed probe writes the
exception chain and the first stack lines (`error_*`).

### Real CLIs (23.12, 23.13)

`scripts\cli-flags.ps1` is the free part: the versions, the flags from
`--help`, and `codex app-server` → `hooks/list` for the spike's hooks (no
model request), with the global CLI files hashed before and after.

`measure-all.cmd cli [claude|codex]` starts each CLI in the fixture folder
(`%TEMP%\aidesk-spike\fixture`) on the package ConPTY, start screens only:

- **Claude Code** runs as `claude.exe` behind the npm shim. It starts twice:
  first with `--settings` as inline JSON, then as a per-launch file in
  `.aidesk\`.
- **Codex** runs as `node.exe codex.js`. Its folder trust comes from
  `-c projects=…`, and its hook trust from the `hooks/list` hashes as
  `-c hooks.state=…`.
- **Each hook event in several forms.** Every form passes `form=<name>` to
  `aidesk-hook.exe`, so the report shows which forms Windows ran:
  - Claude: exec form, Git Bash shell form, PowerShell;
  - Codex: quoted path, `%AIDESK_HOOK%`, PowerShell, `command_windows`.

`measure-all.cmd cli paid [claude|codex]` adds one short prompt per
provider, then a resume of that conversation. Run it only after the user's
explicit "yes" for each provider.

Claude Code asks once whether to trust the new folder. The spike never
answers that question: the user does, once, by running `claude` there by
hand. The report compares the global CLI files by file, by config.toml
section and by .claude.json key, naming the parts that changed but never
their values. The spike never writes the CLIs' global settings.

### The event transport (23.13)

`measure-all.cmd hooks` runs `--measure hooks`, no CLI and no model request:

- two concurrent fixture sessions each start `aidesk-hook.exe` 40 times:
  events bound to their own session and run, the time from the hook's start
  to the event in the app, the hook's own process time;
- 20 hooks at once: none lost, none waiting on another;
- the app closed (a PID that is not running) and a running PID with no pipe:
  the hook's time to exit, its exit code and output;
- the pipe's protections (`src/App/Interop/EventPipe.cs`): its DACL, a second
  "first instance" of the same name refused, and a client over
  `\\<this machine>\pipe\…` next to three controls (no protection, the
  remote-client flag alone, the network-logon denial alone) and .NET's
  `PipeOptions.CurrentUserOnly`. The report gives the error codes, never the
  path, as it names the machine.

### The launch environment (23.14)

`launch.cmd explorer` has Explorer start the app (`explorer.exe
AIDeskSpike.exe`, as a double click does); `launch.cmd terminal` starts it from
the console. Explorer passes no arguments, so the script leaves them in
`launch-check.txt`, which the app takes once and deletes. `launch.cmd prepare
<tag>` does only that, for a start by hand (double click, Win+R, the Start
menu), and `launch.cmd collect` moves the report. `--measure launch` reports
the parent processes, the working folder, PATH against the registry's, what
`claude`, `codex`, `node`, `git` and `bash` find on PATH in cmd's order, what
the spike starts and its `--version`, Git for Windows from the registry; then
the `cli` start screens with that environment (no model request).

## Known limits of the spike

- No scrollback viewport (only the screen is drawn) and a simple linear
  selection.
- A `SwapChainPanel` is not clipped by the island's rounded corners.
- The Codex hook flags in `launch-profiles.json` are not verified; edit the
  file next to the exe if Codex on Windows wants others.
- Claude Code on Windows may run hook commands through Git Bash; the hook
  command line `"$AIDESK_HOOK" claude <Event>` assumes it does.
