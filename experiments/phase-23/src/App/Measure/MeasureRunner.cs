using System.Diagnostics;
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
/// <item><c>hooks</c> — two concurrent sessions, 40 hook events each: latency and binding (23.13)</item>
/// <item><c>store</c> — the fixture database: create, open, migrate, read (23.16)</item>
/// </list>
/// </summary>
internal sealed class MeasureRunner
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
                case "hooks": await Hooks(); break;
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
        var path = Path.Combine(AppContext.BaseDirectory, $"measure-{options.Measure}-{conpty}-{MainWindow.Stamp()}.txt");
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

    async Task Hooks()
    {
        var manager = window.StartManager();
        var a = manager.Start(manager.Profile("fixture-hooks"));
        var b = manager.Start(manager.Profile("fixture-hooks"));
        var clock = Stopwatch.StartNew();
        while (manager.Events.Count < 80 && clock.Elapsed < TimeSpan.FromSeconds(60)) await Task.Delay(100);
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
        report.Add("fields_seen", string.Join(",", events.SelectMany(e => e.Message.Fields.Keys).Distinct().Order()));
        report.Add("prompt_forwarded", events.Any(e => e.Message.Fields.ContainsKey("prompt")).ToString());

        // With the app closed the hook must exit at once: start it with a
        // pipe name whose PID is not running.
        var hook = Path.Combine(AppContext.BaseDirectory, "aidesk-hook.exe");
        var start = new ProcessStartInfo(hook, ["claude", "Stop"])
        {
            RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true, UseShellExecute = false, CreateNoWindow = true,
        };
        start.Environment["AIDESK_EVENTS_PIPE"] = "aidesk-events-1";
        start.Environment["AIDESK_SESSION_ID"] = Guid.NewGuid().ToString();
        start.Environment["AIDESK_RUN_ID"] = Guid.NewGuid().ToString();
        var closedClock = Stopwatch.StartNew();
        using var process = Process.Start(start)!;
        await process.StandardInput.WriteAsync("{\"hook_event_name\":\"Stop\"}");
        process.StandardInput.Close();
        var output = await process.StandardOutput.ReadToEndAsync() + await process.StandardError.ReadToEndAsync();
        await process.WaitForExitAsync();
        report.Add("hook_with_app_closed_ms", closedClock.Elapsed.TotalMilliseconds, "ms");
        report.Add("hook_with_app_closed_exit", process.ExitCode);
        report.Add("hook_with_app_closed_output_bytes", output.Length);
    }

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
