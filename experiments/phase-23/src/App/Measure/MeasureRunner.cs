using System.Diagnostics;
using AIDesk.Spike.Core.Hooks;
using AIDesk.Spike.App.Interop;
using System.Security.Principal;
using System.IO.Pipes;
using AIDesk.Spike.App.Sessions;
using AIDesk.Spike.Core.Measure;
using AIDesk.Spike.Core.Store;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Xaml;

namespace AIDesk.Spike.App.Measure;

/// <summary>
/// <c>--measure &lt;profile&gt;</c>: runs one profile, writes
/// <c>measure-&lt;profile&gt;-&lt;conpty&gt;-&lt;time&gt;.txt</c> next to the exe and
/// closes the app. One profile per process, so one profile's memory never
/// counts in another's.
/// <list type="bullet">
/// <item><c>empty</c> — the empty window: memory, idle CPU over --seconds, start time, size on disk (23.4)</item>
/// <item><c>hidden</c> — --sessions hidden sessions, 5 printing 810 B/s, the rest waiting (P-B), and one more (23.15)</item>
/// <item><c>stream</c> — one visible terminal with a 200 KB/s stream (23.15)</item>
/// <item><c>switch</c> — 10 sessions, 50 view switches: attach → first frame, the same PID, output goes on (23.15)</item>
/// <item><c>cycles</c> — 100 create / close cycles: processes and handles left (23.15)</item>
/// <item><c>burst</c> — a 16 MB burst into a hidden session (23.9)</item>
/// <item><c>shells</c> — cmd, Windows PowerShell, PowerShell 7 and Git Bash, each: a command, Unicode, a multiline paste, the alternate screen, Ctrl+C, a resize, a stream and quiet waiting while hidden, a 16 MB burst into the hidden session (23.9)</item>
/// <item><c>keys</c> — the key matrix sent to the fixture's raw console reader, as win32-input-mode (or VT with --keys vt); TERM and the modes ConPTY asks for (23.10)</item>
/// <item><c>signals</c> — the fixture's OSC 0/2, 9, 99, 777, BEL, OSC 7, 9;9, 133, 9;4, 7501; the shells at their prompt; with --cli-folder the CLIs at their start screen: what ConPTY passes (raw) and what libghostty-vt reports (23.11)</item>
/// <item><c>cli-modes</c> — Claude Code and Codex started in --cli-folder, with and without the Mac's TERM: the keyboard modes they ask for; the global CLI configuration hashed before and after (23.10)</item>
/// <item><c>cli</c> — Claude Code and Codex in the fixture folder with per-launch hooks in several forms: flags, hook trust, the start screen; with --paid one short prompt each and a resume; the global CLI files by file, section and key (23.12)</item>
/// <item><c>hooks</c> — two concurrent sessions, 40 hook events each: latency and binding (23.13)</item>
/// <item><c>launch</c> — how the app was started and what it inherits: PATH, folders, the CLIs found; then the <c>cli</c> start screens (23.14, <c>--tag</c>)</item>
/// <item><c>store</c> — the fixture database: create, open, migrate, read (23.16)</item>
/// </list>
/// </summary>
internal sealed partial class MeasureRunner
{
    readonly MainWindow window;
    readonly SpikeOptions options;
    readonly Report report;
    readonly DispatcherQueue dispatcher;
    readonly StallProbe stalls;

    public MeasureRunner(MainWindow window, SpikeOptions options)
    {
        this.window = window;
        this.options = options;
        dispatcher = DispatcherQueue.GetForCurrentThread();
        report = new Report(options.Measure!);
        stalls = new StallProbe(dispatcher);
    }

    public async Task Run()
    {
        var conpty = options.Source.ToString().ToLowerInvariant();
        report.Add("conpty", conpty);
        report.Add("os", Environment.OSVersion.VersionString);
        report.Add("processors", Environment.ProcessorCount);
        report.Add("aot", (!System.Runtime.CompilerServices.RuntimeFeature.IsDynamicCodeSupported).ToString());
        report.Add("power", PowerLine());
        report.Add("terminal_font", MainWindow.TerminalFont());
        try
        {
            await WaitFirstFrame();
            switch (options.Measure)
            {
                case "empty": await Empty(); break;
                case "hidden": await Hidden(); break;
                case "stream": await Stream(); break;
                case "switch": await Switch(); break;
                case "cycles": await Cycles(); break;
                case "burst": await Burst(); break;
                case "shells": await Shells(); break;
                case "keys": await Keys(); break;
                case "cli-modes": await CliModes(); break;
                case "signals": await Signals(); break;
                case "cli": await Cli(); break;
                case "hooks": await Hooks(); break;
                case "launch": await Launch(); break;
                case "tree": await Tree(); break;
                case "store": Store(); break;
                default: report.Note("unknown profile"); break;
            }
        }
        catch (Exception exception)
        {
            report.Add("error", exception.GetType().Name + ": " + exception.Message);
            // A failed profile must not look like a measured one: exit code 2.
            Environment.ExitCode = 2;
        }
        var path = Path.Combine(AppContext.BaseDirectory, $"measure-{options.Measure}{(options.Tag is { } tag ? "-" + tag : "")}-{conpty}-{MainWindow.Stamp()}.txt");
        File.WriteAllText(path, report.Render());
        window.Close();
    }

    async Task WaitFirstFrame()
    {
        if (window.FirstFrameAt is null)
        {
            var done = new TaskCompletionSource();
            window.FirstFrame += () => done.TrySetResult();
            if (window.FirstFrameAt is null) await done.Task;
        }
        var created = ProcessProbe.SelfCreationTime();
        report.Add("start_to_loaded_ms", (window.LoadedAt!.Value - created).TotalMilliseconds, "ms");
        report.Add("start_to_first_frame_ms", (window.FirstFrameAt!.Value - created).TotalMilliseconds, "ms");
    }

    // ---------------- profiles ----------------

    async Task Empty()
    {
        await Task.Delay(5000);
        AddMemory("after_5s");
        var cpu = await CpuOver(TimeSpan.FromSeconds(options.Seconds));
        report.Add("idle_cpu_percent_of_core", cpu, "%");
        report.Add("idle_cpu_resolution_percent_of_core", 15.625 / (options.Seconds * 1000.0) * 100, "%");
        report.Note("process CPU time (GetProcessTimes) moves in clock ticks, 15.6 ms by default: 0 means under one tick over the interval");
        AddMemory("after_idle");
        report.Add("disk_bytes", MainWindow.FolderBytes(AppContext.BaseDirectory));
        report.Add("disk_mb", Report.Megabytes(MainWindow.FolderBytes(AppContext.BaseDirectory)), "MB");
        report.Add("files", Directory.GetFiles(AppContext.BaseDirectory, "*", SearchOption.AllDirectories).Length);
    }

    async Task Hidden()
    {
        var manager = window.StartManager();
        await Task.Delay(3000);
        AddMemory("before_sessions");
        var n = options.Sessions;
        for (var i = 0; i < n; i++)
        {
            manager.Start(manager.Profile(i < 5 ? "fixture-stream" : "fixture-wait"));
        }
        await Task.Delay(10000);
        var cpu = await CpuOver(TimeSpan.FromSeconds(options.Seconds));
        report.Add("sessions", n);
        report.Add("hidden_cpu_percent_of_core", cpu, "%");
        report.Add("ui_stall_max_ms", await StallsOver(TimeSpan.FromSeconds(10)), "ms");
        AddMemory($"with_{n}_hidden");
        AddChildren(manager);
        var before = ProcessProbe.Self();
        manager.Start(manager.Profile("fixture-wait"));
        await Task.Delay(5000);
        var after = ProcessProbe.Self();
        report.Add("one_more_waiting_session_private_ws_kb", (after.PrivateWorkingSet - before.PrivateWorkingSet) / 1024, "KB");
        report.Add("one_more_waiting_session_private_bytes_kb", (after.PrivateBytes - before.PrivateBytes) / 1024, "KB");
        report.Add("bytes_read_all_sessions", manager.Sessions.Sum(s => s.OutputBytes));
        long native = 0, reserved = 0, fed = 0;
        var results = new SortedSet<int>();
        foreach (var session in manager.Sessions)
        {
            lock (session.Terminal.Gate)
            {
                var usage = session.Terminal.MemoryUsageDetail(out var result);
                results.Add(result);
                native += (long)(usage.PrimaryResidentBytes + usage.AlternateResidentBytes);
                reserved += (long)(usage.PrimaryVirtualBytes + usage.AlternateVirtualBytes);
                fed += session.Terminal.FedBytes;
            }
        }
        report.Add("vt_engine_fed_bytes_all_sessions", fed);
        report.Add("vt_engine_memory_bytes_all_sessions", native);
        report.Add("vt_engine_reserved_bytes_all_sessions", reserved);
        report.Add("vt_engine_memory_query_results", string.Join(",", results));
    }

    async Task Stream()
    {
        var manager = window.StartManager();
        // The Mac's gate was measured with a shown ticker at 10 lines a second
        // (810 B/s, P-B, PerfScale.swift); fixture-fast (200 KB/s) is the heavy case.
        var load = options.Profiles ?? "fixture-stream";
        window.Open(manager.Profile(load));
        await Task.Delay(5000);
        var view = window.Terminal!;
        report.Add("stream_profile", load);
        var frames = view.Frames;
        var bytes = view.Session!.OutputBytes;
        var (drawn, reused, renderMs) = (view.RowsDrawn, view.RowsReused, view.RenderMilliseconds);
        var cpu = await CpuOver(TimeSpan.FromSeconds(options.Seconds));
        var frameCount = Math.Max(1, view.Frames - frames);
        report.Add("render_mode", Views.TerminalView.Mode.ToString());
        report.Add("frame_interval_ms", Views.TerminalView.FrameIntervalMs, "ms");
        report.Add("visible_stream_cpu_percent_of_core", cpu, "%");
        report.Add("frames_per_second", (view.Frames - frames) / (double)options.Seconds);
        report.Add("cpu_ms_per_frame", cpu / 100.0 * options.Seconds * 1000 / frameCount, "ms");
        report.Add("ui_render_ms_per_frame", (view.RenderMilliseconds - renderMs) / frameCount, "ms");
        report.Add("rows_drawn_per_frame", (view.RowsDrawn - drawn) / (double)frameCount);
        report.Add("rows_reused_per_frame", (view.RowsReused - reused) / (double)frameCount);
        report.Add("bytes_per_second", (view.Session!.OutputBytes - bytes) / (double)options.Seconds);
        report.Add("ui_stall_max_ms", await StallsOver(TimeSpan.FromSeconds(10)), "ms");
        AddMemory("streaming");
        AddChildren(manager);
    }

    async Task Switch()
    {
        var manager = window.StartManager();
        var sessions = new List<ConPtySession>();
        for (var i = 0; i < 10; i++) sessions.Add(manager.Start(manager.Profile(i % 2 == 0 ? "fixture-stream" : "fixture-wait")));
        await Task.Delay(5000);
        var pids = sessions.ToDictionary(s => s, s => (s.Pid, s.RunId));
        var outputBefore = sessions.ToDictionary(s => s, s => s.OutputBytes);
        stalls.Start();
        var times = new List<double>();
        var terminal = window.Terminal!;
        for (var i = 0; i < 50; i++)
        {
            var target = sessions[i % sessions.Count];
            var done = new TaskCompletionSource();
            void OnFrame(Views.TerminalView _) => done.TrySetResult();
            terminal.FramePresented += OnFrame;
            var clock = Stopwatch.StartNew();
            terminal.Attach(target);
            await done.Task.WaitAsync(TimeSpan.FromSeconds(5));
            times.Add(clock.Elapsed.TotalMilliseconds);
            terminal.FramePresented -= OnFrame;
            await Task.Delay(100);
        }
        report.Add("switches", times.Count);
        report.Add("switch_first20_p95_ms", Stats.Percentile(times.Take(20).ToList(), 95), "ms");
        report.Add("switch_p50_ms", Stats.Percentile(times, 50), "ms");
        report.Add("switch_p95_ms", Stats.Percentile(times, 95), "ms");
        report.Add("switch_max_ms", times.Max(), "ms");
        report.Add("ui_stall_max_ms", stalls.Stop(), "ms");
        report.Add("same_pid_and_run", sessions.All(s => pids[s] == (s.Pid, s.RunId) && !s.HasExited).ToString());
        report.Add("streaming_output_continued", sessions.Where((_, i) => i % 2 == 0).All(s => s.OutputBytes > outputBefore[s]).ToString());
    }

    async Task Cycles()
    {
        var manager = window.StartManager();
        await Task.Delay(3000);
        var before = ProcessProbe.Self();
        var childrenBefore = ProcessProbe.Descendants(Environment.ProcessId).Count;
        stalls.Start();
        var leftover = 0;
        var cycles = options.Cycles;
        var starts = new List<double>();
        for (var i = 0; i < cycles; i++)
        {
            var kind = i % 3 == 0 ? "cmd" : "fixture-wait";
            stalls.Label = $"start#{i} {kind}";
            var clock = Stopwatch.StartNew();
            var session = await manager.StartAsync(manager.Profile(kind));
            starts.Add(clock.Elapsed.TotalMilliseconds);
            stalls.Label = $"wait#{i}";
            await Task.Delay(150);
            var tree = session.JobProcessIds();
            stalls.Label = $"close#{i}";
            await manager.CloseAsync(session);
            stalls.Label = $"after-close#{i}";
            await Task.Delay(50);
            leftover += tree.Count(IsAlive);
        }
        await Task.Delay(3000);
        var after = ProcessProbe.Self();
        report.Add("cycles", cycles);
        report.Add("ui_stall_max_ms", stalls.Stop(), "ms");
        report.Add("ui_stall_max_during", stalls.MaxLabel);
        report.Add("ui_stalls_over_50ms", stalls.Over50.Count);
        foreach (var (ms, label) in stalls.Over50.Take(10)) report.Add("ui_stall", $"{ms:0.0} ms during {label}");
        report.Add("session_start_p50_ms", Stats.Percentile(starts, 50), "ms");
        report.Add("session_start_p95_ms", Stats.Percentile(starts, 95), "ms");
        report.Add("session_start_max_ms", starts.Max(), "ms");
        report.Add("session_start_first_ms", starts[0], "ms");
        report.Add("job_processes_alive_after_close", leftover);
        report.Add("children_before", childrenBefore);
        report.Add("children_after", ProcessProbe.Descendants(Environment.ProcessId).Count);
        report.Add("handles_before", before.Handles);
        report.Add("handles_after", after.Handles);
        report.Add("private_ws_before_mb", Report.Megabytes(before.PrivateWorkingSet), "MB");
        report.Add("private_ws_after_mb", Report.Megabytes(after.PrivateWorkingSet), "MB");
        foreach (var child in ProcessProbe.Descendants(Environment.ProcessId)) report.Add("child_left", $"{child.Name} pid={child.Pid}");
    }

    /// <summary>
    /// Step 23.6: sessions with process trees for scripts/tree-check.ps1, which
    /// closes or kills the app meanwhile and looks for what is left. The report
    /// is written before the wait, so a killed app leaves it too.
    /// </summary>
    async Task Tree()
    {
        var manager = window.StartManager();
        var ids = (options.Profiles ?? "cmd,powershell,nested,fixture-wait,fixture-stream")
            .Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);
        var started = new List<ConPtySession>();
        foreach (var id in ids)
        {
            try
            {
                started.Add(manager.Start(manager.Profile(id)));
                report.Add($"start_{id}", "ok");
            }
            catch (Exception exception)
            {
                report.Add($"start_{id}", exception.GetType().Name + ": " + exception.Message);
            }
        }
        await Task.Delay(3000);
        foreach (var session in started)
        {
            try
            {
                session.Resize(80, 24, 8, 16);
                session.Resize(120, 32, 8, 16);
                report.Add($"resize_{session.Spec.Title}", "ok");
            }
            catch (Exception exception)
            {
                report.Add($"resize_{session.Spec.Title}", exception.GetType().Name + ": " + exception.Message);
            }
        }
        await Task.Delay(2000);
        foreach (var session in started)
        {
            var state = session.HasExited ? $"exited {session.ExitCode}" : "running";
            report.Add($"session_{session.Spec.Title}", $"pid={session.Pid} {state} bytes={session.OutputBytes} job=[{string.Join(' ', session.JobProcessIds())}]");
        }
        AddChildren(manager);
        foreach (var child in ProcessProbe.Descendants(Environment.ProcessId)) report.Add("child", $"{child.Name} pid={child.Pid}");
        report.Add("app_pid", Environment.ProcessId);
        File.WriteAllText(Path.Combine(AppContext.BaseDirectory, $"tree-{options.Source.ToString().ToLowerInvariant()}-{MainWindow.Stamp()}.txt"), report.Render());
        await Task.Delay(TimeSpan.FromSeconds(options.Seconds));
    }

    async Task Burst()
    {
        var manager = window.StartManager();
        var session = manager.Start(manager.Profile("fixture-burst"));
        var clock = Stopwatch.StartNew();
        while (session.OutputBytes < 16L * 1024 * 1024 && clock.Elapsed < TimeSpan.FromSeconds(120)) await Task.Delay(50);
        report.Add("hidden_burst_seconds", clock.Elapsed.TotalSeconds, "s");
        report.Add("hidden_burst_bytes_read", session.OutputBytes);
        await Task.Delay(1000);
        AddMemory("after_burst_hidden");
        // Back to the screen: the last line must be the fixture's "burst done".
        var done = new TaskCompletionSource();
        window.Terminal!.FramePresented += _ => done.TrySetResult();
        window.Terminal.Attach(session);
        await done.Task.WaitAsync(TimeSpan.FromSeconds(5));
        await Task.Delay(500);
        report.Add("program_finished", (session.OutputBytes > 16L * 1024 * 1024).ToString());
        report.Note("look at the screen: the last line should read 'aidesk-fixture: burst done …'; the window stays open 10 s");
        AddMemory("after_burst_attached");
        await Task.Delay(10000);
    }

    /// <summary>How one shell spells the commands of the check.</summary>
    sealed record Shell(
        string Id, string? Missing, string Clear, Func<int, int, string> Sum,
        Func<string, string> Echo, string Sleep, Func<string, string, string> Run);

    static Shell[] Shells23()
    {
        static string Msys(string path) => "/" + char.ToLowerInvariant(path[0]) + path[2..].Replace('\\', '/');
        var gitBash = @"C:\Program Files\Git\bin\bash.exe";
        return
        [
            new("cmd", null, "cls", (a, b) => $"set /a {a}+{b}", t => $"echo {t}", "ping -n 30 127.0.0.1", (exe, args) => $"\"{exe}\" {args}"),
            new("powershell", null, "Clear-Host", (a, b) => $"{a}+{b}", t => $"Write-Output '{t}'", "Start-Sleep 30", (exe, args) => $"& '{exe}' {args}"),
            new("pwsh", LaunchProfiles.Find("pwsh") is null ? "pwsh.exe not on PATH" : null, "Clear-Host", (a, b) => $"{a}+{b}", t => $"Write-Output '{t}'", "Start-Sleep 30", (exe, args) => $"& '{exe}' {args}"),
            new("gitbash", File.Exists(gitBash) ? null : gitBash + " missing", "clear", (a, b) => $"echo $(({a}+{b}))", t => $"echo '{t}'", "sleep 30", (exe, args) => $"'{Msys(exe)}' {args}"),
        ];
    }

    /// <summary>
    /// Step 23.9 without a person: each shell in its own session, its screen
    /// read back as text. A check passes when the shell's own answer (a sum,
    /// not the typed command) is on the screen in time. Selection and copy
    /// are the user's part.
    /// </summary>
    async Task Shells()
    {
        var manager = window.StartManager();
        var fixture = Path.Combine(AppContext.BaseDirectory, "aidesk-fixture.exe");
        var timeout = TimeSpan.FromSeconds(10);
        var failed = 0;
        void Result(string key, double? ms, string? detail = null, ScreenReader? screen = null)
        {
            report.Add(key, ms is null ? "FAIL" : $"pass {ms.Value:0} ms" + (detail is null ? "" : $" ({detail})"));
            if (ms is null)
            {
                failed++;
                if (screen is not null) report.Add(key + "_screen", screen.Tail());
            }
        }
        foreach (var shell in Shells23())
        {
            var id = shell.Id;
            if (shell.Missing is not null) { report.Add(id, "skipped: " + shell.Missing); continue; }
            var started = Stopwatch.StartNew();
            var session = manager.Start(manager.Profile(id));
            var screen = new ScreenReader(session);
            void Send(string line) => session.Write(line + "\r");
            // Ctrl+C, then the prompt: PowerShell and bash drop what was typed
            // ahead on an interrupt (build 10), so the next command waits for
            // the output to stop. The time is to that quiet point.
            async Task<double?> Interrupt()
            {
                var clock = Stopwatch.StartNew();
                session.Write("\x03");
                long seen = session.OutputBytes;
                var quiet = Stopwatch.StartNew();
                while (clock.Elapsed < TimeSpan.FromSeconds(10))
                {
                    await Task.Delay(50);
                    var now = session.OutputBytes;
                    if (now != seen) { seen = now; quiet.Restart(); }
                    else if (quiet.ElapsedMilliseconds >= 400) return clock.Elapsed.TotalMilliseconds - 400;
                }
                return null;
            }
            try
            {
                // Ready: output came and then stopped for 700 ms (a login shell reads its profile first).
                long last = -1;
                var quietSince = Stopwatch.StartNew();
                while (started.Elapsed < TimeSpan.FromSeconds(30))
                {
                    var now = session.OutputBytes;
                    if (now != last) { last = now; quietSince.Restart(); }
                    else if (now > 0 && quietSince.ElapsedMilliseconds > 700) break;
                    await Task.Delay(50);
                }
                report.Add($"{id}_ready_ms", started.Elapsed.TotalMilliseconds - 700, "ms");
                report.Add($"{id}_pid", session.Pid);

                Send(shell.Sum(1000, 1));
                Result($"{id}_command", await screen.WaitFor(t => t.Contains("1001"), timeout), null, screen);

                const string Unicode = "привет мир 🙂 漢字 👨‍👩‍👧";
                Send(shell.Clear);
                await Task.Delay(300);
                Send(shell.Echo(Unicode));
                var squeezed = ScreenReader.Squeeze(Unicode);
                // Twice: the typed line and the shell's output.
                Result($"{id}_unicode", await screen.WaitFor(t => ScreenReader.Count(t, squeezed) >= 2, timeout), null, screen);
                if (ScreenReader.Count(ScreenReader.Squeeze(screen.Text()), ScreenReader.Squeeze("привет мир")) < 2)
                    report.Add($"{id}_unicode_cyrillic", "FAIL");
                else report.Add($"{id}_unicode_cyrillic", "pass");
                // Which line broke: the typed one (the shell's echo of input) or its output.
                var lines = screen.Text().Split('\n').Where(r => r.Contains("привет")).Select(r => r[r.IndexOf("привет", StringComparison.Ordinal)..].TrimEnd()).ToList();
                report.Add($"{id}_unicode_rows", string.Join(" | ", lines.Select(l => l.Contains('\uFFFD') ? "U+FFFD in: " + l : "ok: " + l)));

                // A native program's own UTF-8 output through the shell (the fixture writes the bytes itself).
                Send(shell.Clear);
                await Task.Delay(300);
                Send(shell.Run(fixture, "unicode"));
                Result($"{id}_unicode_program_output", await screen.WaitFor(t => t.Contains("Emoji:🙂") && t.Contains("👨‍👩‍👧") && t.Contains("漢字かな"), timeout), null, screen);
                await Interrupt();

                Send(shell.Clear);
                await Task.Delay(300);
                var bracketed = session.Modes.Modes.TryGetValue(2004, out var on) && on;
                session.Write(Views.TerminalView.PasteSequence(session, shell.Sum(2000, 1) + "\n" + shell.Sum(2000, 2) + "\n"));
                bool Both(string t) => t.Contains("2001") && t.Contains("2002");
                var pasted = await screen.WaitFor(Both, TimeSpan.FromSeconds(3));
                var how = "ran at once";
                if (pasted is null)
                {
                    // A bracketed paste waits for the user's Enter, as in a real terminal.
                    session.Write("\r");
                    pasted = await screen.WaitFor(Both, TimeSpan.FromSeconds(5));
                    how = "ran after one Enter";
                }
                Result($"{id}_paste_multiline", pasted, $"{how}, bracketed paste {(bracketed ? "on" : "off")}", screen);

                Send(shell.Run(fixture, "altscreen 2"));
                Result($"{id}_altscreen_enter", await screen.WaitFor(t => t.Contains("alternatescreen") && !t.Contains("2002"), timeout), null, screen);
                Result($"{id}_altscreen_leave", await screen.WaitFor(t => t.Contains("backonthemainscreen") && t.Contains("2002"), timeout), "the main screen kept", screen);
                await Interrupt();
                Send(shell.Sum(3000, 1));
                Result($"{id}_altscreen_ctrl_c", await screen.WaitFor(t => t.Contains("3001"), timeout), null, screen);

                Send(shell.Clear);
                await Task.Delay(300);
                Send(shell.Sleep);
                await Task.Delay(1500);
                var prompt = await Interrupt();
                Send(shell.Sum(4000, 1));
                var back = await screen.WaitFor(t => t.Contains("4001"), timeout);
                Result($"{id}_ctrl_c", back is null ? null : prompt, "Ctrl+C to the prompt; the next command answered", screen);
                report.Add($"{id}_alive_after_ctrl_c", (!session.HasExited).ToString());

                session.Resize(80, 24, 8, 16);
                await Task.Delay(300);
                Send(shell.Clear);
                await Task.Delay(300);
                Send(shell.Run(fixture, "size"));
                Result($"{id}_resize_80x24", await screen.WaitFor(t => t.Contains("cols=80rows=24"), timeout), null, screen);
                session.Resize(120, 32, 8, 16);
                await Task.Delay(300);
                Send(shell.Clear);
                await Task.Delay(300);
                Send(shell.Run(fixture, "size"));
                Result($"{id}_resize_120x32", await screen.WaitFor(t => t.Contains("cols=120rows=32"), timeout), null, screen);

                // Hidden from here: no render state while the stream, the quiet wait and the burst run.
                Send(shell.Clear);
                await Task.Delay(500);
                screen.Release();
                var before = session.OutputBytes;
                var cpu = ProcessProbe.Self().Cpu;
                var clock = Stopwatch.StartNew();
                Send(shell.Run(fixture, "stream 810 10"));
                await Task.Delay(11000);
                report.Add($"{id}_hidden_stream_bytes_per_second", (session.OutputBytes - before) / clock.Elapsed.TotalSeconds);
                report.Add($"{id}_hidden_stream_app_cpu_percent_of_core", Stats.PercentOfOneCore(ProcessProbe.Self().Cpu - cpu, clock.Elapsed), "%");
                await Interrupt();
                await Task.Delay(1500);

                TimeSpan TreeCpu() => ProcessProbe.Descendants(Environment.ProcessId).Aggregate(TimeSpan.Zero, (sum, p) => sum + p.Cpu);
                var app = ProcessProbe.Self().Cpu;
                var tree = TreeCpu();
                clock.Restart();
                await Task.Delay(10000);
                report.Add($"{id}_quiet_app_cpu_percent_of_core", Stats.PercentOfOneCore(ProcessProbe.Self().Cpu - app, clock.Elapsed), "%");
                report.Add($"{id}_quiet_children_cpu_percent_of_core", Stats.PercentOfOneCore(TreeCpu() - tree, clock.Elapsed), "%");
                report.Add($"{id}_quiet_children", string.Join(", ", ProcessProbe.Descendants(Environment.ProcessId).Select(p => p.Name).Order()));

                before = session.OutputBytes;
                app = ProcessProbe.Self().Cpu;
                clock.Restart();
                Send(shell.Run(fixture, "burst 16"));
                last = before;
                quietSince.Restart();
                while (clock.Elapsed < TimeSpan.FromSeconds(120))
                {
                    var now = session.OutputBytes;
                    if (now != last) { last = now; quietSince.Restart(); }
                    else if (now - before > 1024 * 1024 && quietSince.ElapsedMilliseconds > 1500) break;
                    await Task.Delay(50);
                }
                var burstSeconds = clock.Elapsed.TotalSeconds - quietSince.Elapsed.TotalSeconds;
                report.Add($"{id}_hidden_burst_seconds", burstSeconds, "s");
                report.Add($"{id}_hidden_burst_bytes_read", session.OutputBytes - before);
                report.Add($"{id}_hidden_burst_app_cpu_percent_of_core", Stats.PercentOfOneCore(ProcessProbe.Self().Cpu - app, TimeSpan.FromSeconds(burstSeconds)), "%");
                AddMemory($"{id}_after_burst");
                // Shown again: the fixture's last line with its byte count.
                Result($"{id}_burst_done_on_screen", await screen.WaitFor(t => t.Contains("burstdonebytes=16777216"), timeout), null, screen);
                await Interrupt();
                Send(shell.Sum(5000, 1));
                Result($"{id}_after_burst_command", await screen.WaitFor(t => t.Contains("5001"), timeout), null, screen);
            }
            catch (Exception exception)
            {
                report.Add($"{id}_error", exception.GetType().Name + ": " + exception.Message);
                failed++;
            }
            finally
            {
                screen.Release();
                // By PID: Dispose closes the process handle, so HasExited cannot
                // tell after it (build 11 read "False" for every session).
                var tree = session.JobProcessIds().Append(session.Pid).Distinct().ToList();
                await manager.CloseAsync(session);
                var closing = Stopwatch.StartNew();
                while (tree.Any(IsAlive) && closing.Elapsed < TimeSpan.FromSeconds(5)) await Task.Delay(50);
                var left = tree.Count(IsAlive);
                report.Add($"{id}_closed", left == 0 ? $"all {tree.Count} processes gone after {closing.Elapsed.TotalMilliseconds:0} ms" : $"{left} of {tree.Count} still running after 5 s");
                if (left > 0) failed++;
            }
        }
        report.Add("checks_failed", failed);
        report.Note("selection and copy are checked by the user, by hand, in each shell");
        if (failed > 0) Environment.ExitCode = 2;
    }

    async Task Hooks()
    {
        var manager = window.StartManager();
        var a = manager.Start(manager.Profile("fixture-hooks"));
        var b = manager.Start(manager.Profile("fixture-hooks"));
        var screens = new[] { new ScreenReader(a), new ScreenReader(b) };
        var done = new string?[2];
        var clock = Stopwatch.StartNew();
        try
        {
            while (clock.Elapsed < TimeSpan.FromSeconds(60))
            {
                for (var i = 0; i < 2; i++) done[i] ??= Line(screens[i].Text(), "hooks done");
                if (done[0] is not null && done[1] is not null) break;
                await Task.Delay(200);
            }
        }
        finally
        {
            foreach (var screen in screens) screen.Release();
        }
        await Task.Delay(500);
        var events = manager.Events.ToList();
        var latencies = events.Where(e => e.LatencyMs is not null).Select(e => e.LatencyMs!.Value).ToList();
        report.Add("events_received", events.Count);
        report.Add("events_for_a", events.Count(e => e.Message.Session == a.SessionId && e.Message.Run == a.RunId));
        report.Add("events_for_b", events.Count(e => e.Message.Session == b.SessionId && e.Message.Run == b.RunId));
        report.Add("events_not_bound", manager.MismatchedEvents);
        report.Add("events_rejected", manager.RejectedEvents);
        report.Add("hook_start_to_event_p50_ms", Stats.Percentile(latencies, 50), "ms");
        report.Add("hook_start_to_event_p95_ms", Stats.Percentile(latencies, 95), "ms");
        report.Add("hook_start_to_event_max_ms", latencies.Count > 0 ? latencies.Max() : double.NaN, "ms");
        // The fixture's own clock: aidesk-hook.exe started → exited, as the CLI waits for it.
        report.Add("hook_process_a", done[0] ?? "no summary line");
        report.Add("hook_process_b", done[1] ?? "no summary line");
        report.Add("fields_seen", string.Join(",", events.SelectMany(e => e.Message.Fields.Keys).Distinct().Order()));
        report.Add("prompt_forwarded", events.Any(e => e.Message.Fields.ContainsKey("prompt")).ToString());

        // 20 hooks at once, as when several sessions finish together: none
        // lost, none waiting on another.
        var hook = Path.Combine(AppContext.BaseDirectory, "aidesk-hook.exe");
        var before = manager.Events.Count;
        var burstClock = Stopwatch.StartNew();
        var burst = await Task.WhenAll(Enumerable.Range(0, 20).Select(_ =>
            RunHook(hook, manager.Hooks.PipeName, a.SessionId, a.RunId, "burst")));
        report.Add("burst_all_exited_ms", burstClock.Elapsed.TotalMilliseconds, "ms");
        await Task.Delay(1000);
        var burstEvents = manager.Events.Skip(before).Where(e => e.Message.Fields.GetValueOrDefault(HookWire.FormField) == "burst").ToList();
        var burstLatencies = burstEvents.Where(e => e.LatencyMs is not null).Select(e => e.LatencyMs!.Value).ToList();
        report.Add("burst_sent", burst.Length);
        report.Add("burst_received", burstEvents.Count);
        report.Add("burst_bound_to_a", burstEvents.Count(e => e.Message.Session == a.SessionId && e.Message.Run == a.RunId));
        report.Add("burst_hook_start_to_event_p50_ms", Stats.Percentile(burstLatencies, 50), "ms");
        report.Add("burst_hook_start_to_event_p95_ms", Stats.Percentile(burstLatencies, 95), "ms");
        report.Add("burst_hook_start_to_event_max_ms", burstLatencies.Count > 0 ? burstLatencies.Max() : double.NaN, "ms");
        report.Add("burst_process_max_ms", burst.Max(r => r.Ms), "ms");
        report.Add("burst_exit_codes_nonzero", burst.Count(r => r.Exit != 0));
        report.Add("burst_output_bytes", burst.Sum(r => r.Output));

        // With the app closed the hook must exit at once: a pipe name whose PID is not running.
        var closed = await RunHook(hook, "aidesk-events-1", Guid.NewGuid(), Guid.NewGuid(), null);
        report.Add("hook_with_app_closed_ms", closed.Ms, "ms");
        report.Add("hook_with_app_closed_exit", closed.Exit);
        report.Add("hook_with_app_closed_output_bytes", closed.Output);
        // A running PID with no pipe (the app's PID reused by another program):
        // the hook gives up after its connect timeout, never more than 2 s.
        var other = Process.GetProcessesByName("explorer").FirstOrDefault()?.Id ?? a.JobProcessIds().FirstOrDefault();
        var stray = await RunHook(hook, HookWire.PipeName(other), Guid.NewGuid(), Guid.NewGuid(), null);
        report.Add("hook_with_pid_alive_no_pipe_ms", stray.Ms, "ms");
        report.Add("hook_with_pid_alive_no_pipe_exit", stray.Exit);
        report.Add("hook_with_pid_alive_no_pipe_output_bytes", stray.Output);

        // The pipe's protections.
        report.Add("pipe_first_instance_error", manager.Hooks.FirstInstanceError);
        report.Add("pipe_dacl", manager.Hooks.Dacl);
        using (var squat = EventPipe.Create(manager.Hooks.PipeName, first: true, out var squatError))
            report.Add("pipe_second_first_instance", squat is null ? $"refused, error {squatError}" : "CREATED");
        report.Add("pipe_local_client", await Connect(".", manager.Hooks.PipeName));
        report.Add("pipe_remote_client", await Connect(Environment.MachineName, manager.Hooks.PipeName));
        // Controls on names of their own, over the same \\<machine>\pipe\ path:
        // which protection refuses a remote client, and whether the path works at all.
        foreach (var (label, reject, deny) in new[] { ("open", false, false), ("reject_remote_only", true, false), ("deny_network_only", false, true) })
        {
            var name = "aidesk-probe-" + Guid.NewGuid().ToString("N");
            using var probe = EventPipe.Create(name, first: true, out var error, reject, deny);
            report.Add($"pipe_control_{label}_remote", probe is null ? $"not created, error {error}" : await Connect(Environment.MachineName, name));
        }
        {
            var name = "aidesk-probe-" + Guid.NewGuid().ToString("N");
            using var probe = new NamedPipeServerStream(name, PipeDirection.In, 1, PipeTransmissionMode.Byte, PipeOptions.Asynchronous | PipeOptions.CurrentUserOnly);
            report.Add("pipe_control_dotnet_current_user_only_remote", await Connect(Environment.MachineName, name));
            report.Add("pipe_control_dotnet_current_user_only_dacl", EventPipe.Dacl(probe));
        }
    }

    sealed record HookRun(double Ms, int Exit, int Output);

    /// <summary>aidesk-hook.exe as a CLI starts it: an event on stdin, its time to exit.</summary>
    static async Task<HookRun> RunHook(string hook, string pipe, Guid session, Guid run, string? form)
    {
        var start = new ProcessStartInfo(hook, form is null ? ["claude", "Stop"] : ["claude", "Stop", "form=" + form])
        {
            RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true, UseShellExecute = false, CreateNoWindow = true,
        };
        start.Environment[HookWire.PipeVariable] = pipe;
        start.Environment[HookWire.SessionVariable] = session.ToString();
        start.Environment[HookWire.RunVariable] = run.ToString();
        var clock = Stopwatch.StartNew();
        using var process = Process.Start(start)!;
        await process.StandardInput.WriteAsync("{\"hook_event_name\":\"Stop\",\"prompt\":\"never forwarded\"}");
        process.StandardInput.Close();
        var stdout = process.StandardOutput.ReadToEndAsync();
        var stderr = process.StandardError.ReadToEndAsync();
        await process.WaitForExitAsync();
        var ms = clock.Elapsed.TotalMilliseconds;
        return new HookRun(ms, process.ExitCode, (await stdout).Length + (await stderr).Length);
    }

    /// <summary>A client's connect: "CONNECTED" or "refused" with the error, never the path (it names the machine).</summary>
    static async Task<string> Connect(string server, string name)
    {
        var clock = Stopwatch.StartNew();
        try
        {
            await using var client = new NamedPipeClientStream(server, name, PipeDirection.Out, PipeOptions.Asynchronous, TokenImpersonationLevel.Identification);
            await client.ConnectAsync(3000);
            return $"CONNECTED in {clock.Elapsed.TotalMilliseconds:0} ms";
        }
        catch (Exception exception) when (exception is IOException or UnauthorizedAccessException or TimeoutException)
        {
            return $"refused in {clock.Elapsed.TotalMilliseconds:0} ms: {exception.GetType().Name} 0x{exception.HResult:X8}";
        }
    }

    static string? Line(string text, string marker) =>
        text.Split('\n').Select(l => l.Trim()).FirstOrDefault(l => l.Contains(marker, StringComparison.Ordinal)) is { } line
            ? line[line.IndexOf(marker, StringComparison.Ordinal)..] : null;

    void Store()
    {
        var folder = Path.Combine(Path.GetTempPath(), "aidesk-spike", "store-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(folder);
        var path = Path.Combine(folder, "metadata.sqlite");
        var clock = Stopwatch.StartNew();
        FixtureDatabase.Create(path);
        report.Add("fixture_create_ms", clock.Elapsed.TotalMilliseconds, "ms");
        clock.Restart();
        using var store = SpikeStore.Open(path);
        report.Add("open_ms", clock.Elapsed.TotalMilliseconds, "ms");
        clock.Restart();
        var rows = store.RecentSessions();
        report.Add("read_ms", clock.Elapsed.TotalMilliseconds, "ms");
        report.Add("sqlite_version", store.SqliteVersion());
        report.Add("migrations", string.Join(",", store.Applied()));
        report.Add("sessions_read", rows.Count);
        report.Add("first_session", rows.Count > 0 ? $"{rows[0].Project} {rows[0].Provider} runs={rows[0].Runs} events={rows[0].Events}" : "none");
    }

    // ---------------- helpers ----------------

    static async Task<double> CpuOver(TimeSpan interval)
    {
        var before = ProcessProbe.Self().Cpu;
        var clock = Stopwatch.StartNew();
        await Task.Delay(interval);
        return Stats.PercentOfOneCore(ProcessProbe.Self().Cpu - before, clock.Elapsed);
    }

    void AddMemory(string label)
    {
        var self = ProcessProbe.Self();
        report.Add($"{label}_private_ws_mb", Report.Megabytes(self.PrivateWorkingSet), "MB");
        report.Add($"{label}_private_bytes_mb", Report.Megabytes(self.PrivateBytes), "MB");
        report.Add($"{label}_working_set_mb", Report.Megabytes(self.WorkingSet), "MB");
        report.Add($"{label}_handles", self.Handles);
        report.Add($"{label}_managed_heap_mb", Report.Megabytes(GC.GetTotalMemory(false)), "MB");
    }

    void AddChildren(SessionManager manager)
    {
        var children = ProcessProbe.Descendants(Environment.ProcessId);
        var hosts = children.Where(c => ProcessProbe.IsHost(c)).ToList();
        var others = children.Where(c => !ProcessProbe.IsHost(c)).ToList();
        report.Add("hosts", hosts.Count);
        report.Add("hosts_private_ws_mb_total", Report.Megabytes(hosts.Sum(h => h.PrivateWorkingSet)), "MB");
        report.Add("hosts_private_bytes_mb_total", Report.Megabytes(hosts.Sum(h => h.PrivateBytes)), "MB");
        report.Add("hosts_private_ws_mb_each_max", hosts.Count > 0 ? Report.Megabytes(hosts.Max(h => h.PrivateWorkingSet)) : 0, "MB");
        report.Add("host_names", string.Join(",", hosts.Select(h => h.Name).Distinct()));
        report.Add("programs", others.Count);
        report.Add("programs_private_ws_mb_total", Report.Megabytes(others.Sum(h => h.PrivateWorkingSet)), "MB");
        report.Add("program_names", string.Join(",", others.Select(h => h.Name).Distinct()));
    }

    static bool IsAlive(int pid)
    {
        try
        {
            using var process = Process.GetProcessById(pid);
            return !process.HasExited;
        }
        catch (ArgumentException)
        {
            return false;
        }
    }

    static unsafe string PowerLine()
    {
        Interop.Win32.SystemPowerStatus status;
        if (!Interop.Win32.GetSystemPowerStatus(&status)) return "unknown";
        var line = status.ACLineStatus switch { 0 => "battery", 1 => "ac", _ => "unknown" };
        return $"{line} battery={status.BatteryLifePercent}% saver={(status.SystemStatusFlag == 1 ? "on" : "off")}";
    }

    /// <summary>The stall probe has a cost of its own, so it runs after a CPU interval, not during it.</summary>
    async Task<double> StallsOver(TimeSpan interval)
    {
        stalls.Start();
        await Task.Delay(interval);
        return stalls.Stop();
    }
}

/// <summary>
/// The longest the UI thread was busy: a background thread posts a tiny item
/// every 20 ms and measures how late it ran. Off during the idle measurement,
/// so it does not count in idle CPU.
/// </summary>
internal sealed class StallProbe(DispatcherQueue dispatcher)
{
    volatile bool running;
    double max;
    Thread? thread;
    readonly List<(double Ms, string Label)> over = [];

    /// <summary>What the UI thread is doing now; a stall is charged to the label set when it began.</summary>
    public volatile string Label = "";
    public string MaxLabel { get; private set; } = "";

    /// <summary>The longest stalls over 50 ms with their labels, longest first.</summary>
    public IReadOnlyList<(double Ms, string Label)> Over50 => over.OrderByDescending(o => o.Ms).ToList();

    public void Start()
    {
        running = true;
        max = 0;
        MaxLabel = "";
        over.Clear();
        thread = new Thread(() =>
        {
            while (running)
            {
                var posted = Stopwatch.GetTimestamp();
                var label = Label;
                var ran = new ManualResetEventSlim();
                dispatcher.TryEnqueue(DispatcherQueuePriority.Normal, () =>
                {
                    var late = Stopwatch.GetElapsedTime(posted).TotalMilliseconds;
                    if (late > max) { max = late; MaxLabel = label; }
                    if (late > 50) over.Add((late, label));
                    ran.Set();
                });
                ran.Wait(5000);
                Thread.Sleep(20);
            }
        }) { IsBackground = true, Name = "stall-probe" };
        thread.Start();
    }

    public double Stop()
    {
        running = false;
        thread?.Join(1000);
        return max;
    }
}
