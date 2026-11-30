using System.Diagnostics;
using System.Text;
using AIDesk.Spike.App.Interop;
using AIDesk.Spike.Core.Input;
using AIDesk.Spike.Core.Vt;

namespace AIDesk.Spike.App.Sessions;

internal enum ConPtySource { Builtin, Package }

/// <summary>What to start in a session.</summary>
internal sealed record LaunchSpec(string Title, string CommandLine, string WorkingDirectory, IReadOnlyDictionary<string, string> Environment);

/// <summary>
/// One terminal session: a pseudoconsole, the process tree it runs in a Job
/// Object of its own (closed with the session: the whole tree ends, ADR-002's
/// rule on Windows), a reader thread that feeds the output into the
/// libghostty-vt engine off the UI thread, and the input side. A session lives
/// without a view; a view only reads <see cref="Terminal"/> when it draws.
/// </summary>
internal sealed unsafe class ConPtySession : IDisposable
{
    const uint PseudoConsoleInheritCursor = 0x1;

    readonly ConPtySource source;
    nint console;
    nint inputWrite;
    nint outputRead;
    nint job;
    nint process;
    readonly Thread reader;
    /// <summary>Held around every WriteFile and around closing <see cref="inputWrite"/>.</summary>
    readonly Lock inputGate = new();
    /// <summary>Input waiting for the pump, in the order it was given.</summary>
    readonly System.Collections.Concurrent.ConcurrentQueue<byte[]> pendingInput = new();
    int pumping;
    /// <summary>Dispose and the reader's end each count one; the second frees the native state.</summary>
    int releases;
    volatile bool closed;
    long outputBytes;

    public Guid SessionId { get; }
    public Guid RunId { get; }
    public LaunchSpec Spec { get; }
    public int Pid { get; }
    public VtTerminal Terminal { get; }
    public PrivateModeSniffer Modes { get; } = new();
    /// <summary>OSC numbers and lone BELs in the raw output, before the engine (23.11).</summary>
    public OscSniffer Osc { get; } = new();
    /// <summary>Every engine signal in order, from the first byte on: no content, lengths only.</summary>
    public System.Collections.Concurrent.ConcurrentQueue<string> SignalLog { get; } = new();
    public long OutputBytes => Interlocked.Read(ref outputBytes);
    public DateTime StartedAt { get; } = DateTime.UtcNow;
    public uint? ExitCode { get; private set; }

    /// <summary>Set by the reader after new output; the view clears it when it draws.</summary>
    public volatile bool Dirty = true;

    /// <summary>Raised on the reader thread after each chunk (no UI work there).</summary>
    public event Action<ConPtySession>? Output;
    public event Action<ConPtySession>? Exited;
    public event Action<ConPtySession, string>? Signal;

    public ConPtySession(LaunchSpec spec, ushort cols, ushort rows, ConPtySource source, Guid sessionId, Guid runId)
    {
        Spec = spec;
        SessionId = sessionId;
        RunId = runId;
        this.source = source;
        Terminal = new VtTerminal(cols, rows);
        Terminal.WriteBack += data => Write(data.Span);
        Terminal.Bell += () => Raise("BEL");
        Terminal.TitleChanged += () => Raise("title");
        Terminal.PwdChanged += () => Raise("pwd");
        Terminal.DesktopNotification += (title, body) => Raise($"notification title={title.Length}ch body={body.Length}ch");
        Terminal.ProgressReport += (state, value) => Raise($"progress state={state} value={value}");
        Terminal.SemanticPrompt += (kind, exit, command) => Raise($"prompt step={kind}" + (exit is null ? "" : $" exit={exit}") + (command > 0 ? $" command={command}ch" : ""));
        Terminal.ProgramStatus += (state, app, message) => Raise($"status state={state} app={app} message={message}ch");
        Terminal.UnknownOsc += (number, truncated) => Raise($"osc-unknown {number}");

        nint inputRead = 0, outputWrite = 0;
        try
        {
            if (!Win32.CreatePipe(out inputRead, out inputWrite, 0, 0)) throw Fail("CreatePipe input");
            if (!Win32.CreatePipe(out outputRead, out outputWrite, 0, 0)) throw Fail("CreatePipe output");

            var size = new Win32.Coord { X = (short)cols, Y = (short)rows };
            var hr = source == ConPtySource.Package
                ? Win32.CreatePseudoConsolePackage(size, inputRead, outputWrite, PseudoConsoleInheritCursor, out console)
                : Win32.CreatePseudoConsoleBuiltin(size, inputRead, outputWrite, PseudoConsoleInheritCursor, out console);
            // The pseudoconsole keeps its own duplicates.
            Win32.CloseHandle(inputRead);
            Win32.CloseHandle(outputWrite);
            inputRead = outputWrite = 0;
            if (hr != 0)
            {
                console = 0;
                throw new InvalidOperationException($"CreatePseudoConsole ({source}) failed: 0x{hr:X8}");
            }

            job = CreateKillOnCloseJob();
            (process, Pid) = Start(spec, console, job);

            reader = new Thread(ReadLoop, maxStackSize: 256 * 1024) { IsBackground = true, Name = "pty-" + Pid };
            reader.Start();
        }
        catch
        {
            // Nobody gets this session, so nobody would dispose it: a profile
            // whose exe is missing left two pipes, a pseudoconsole with its host
            // and a job behind on every try.
            ReleaseFailedStart(inputRead, outputWrite);
            throw;
        }
    }

    void ReleaseFailedStart(nint inputRead, nint outputWrite)
    {
        foreach (var handle in new[] { inputRead, outputWrite, inputWrite, process }) if (handle != 0) Win32.CloseHandle(handle);
        // Kill on close: a child that did start ends with its job.
        if (job != 0) Win32.CloseHandle(job);
        // The read end first, so the host can never wait on a full output pipe.
        if (outputRead != 0) Win32.CloseHandle(outputRead);
        if (console != 0)
        {
            if (source == ConPtySource.Package) Win32.ClosePseudoConsolePackage(console);
            else Win32.ClosePseudoConsoleBuiltin(console);
        }
        inputWrite = outputRead = job = process = console = 0;
        Terminal.Dispose();
    }

    void Raise(string what)
    {
        if (SignalLog.Count < 512) SignalLog.Enqueue(what);
        Signal?.Invoke(this, what);
    }

    readonly Lock captureGate = new();
    MemoryStream? capture;

    /// <summary>Keeps the raw output from now on (at most 64 KB) for a check to read back.</summary>
    public void StartCapture()
    {
        lock (captureGate) capture = new MemoryStream();
    }

    public byte[] StopCapture()
    {
        lock (captureGate)
        {
            var bytes = capture?.ToArray() ?? [];
            capture = null;
            return bytes;
        }
    }

    static nint CreateKillOnCloseJob()
    {
        var job = Win32.CreateJobObject(0, null);
        if (job == 0) throw Fail("CreateJobObject");
        var info = new Win32.JobObjectExtendedLimitInformationData();
        info.BasicLimitInformation.LimitFlags = Win32.JobObjectLimitKillOnJobClose;
        if (!Win32.SetInformationJobObject(job, Win32.JobObjectExtendedLimitInformation, &info, (uint)sizeof(Win32.JobObjectExtendedLimitInformationData)))
        {
            var failure = Fail("SetInformationJobObject");
            Win32.CloseHandle(job);
            throw failure;
        }
        return job;
    }

    static (nint Process, int Pid) Start(LaunchSpec spec, nint console, nint job)
    {
        nint size = 0;
        Win32.InitializeProcThreadAttributeList(0, 2, 0, ref size);
        var list = System.Runtime.InteropServices.Marshal.AllocHGlobal(size);
        try
        {
            if (!Win32.InitializeProcThreadAttributeList(list, 2, 0, ref size)) throw Fail("InitializeProcThreadAttributeList");
            // The child is created inside the job (no window where it runs outside).
            var consoleValue = console;
            if (!Win32.UpdateProcThreadAttribute(list, 0, Win32.ProcThreadAttributePseudoConsole, (void*)consoleValue, sizeof(nint), 0, 0))
            {
                throw Fail("UpdateProcThreadAttribute pseudoconsole");
            }
            var jobValue = job;
            if (!Win32.UpdateProcThreadAttribute(list, 0, Win32.ProcThreadAttributeJobList, &jobValue, sizeof(nint), 0, 0))
            {
                throw Fail("UpdateProcThreadAttribute job list");
            }

            var startup = new Win32.StartupInfoEx { lpAttributeList = list };
            startup.StartupInfo.cb = sizeof(Win32.StartupInfoEx);
            var environment = EnvironmentBlock(spec.Environment);
            var commandLine = spec.CommandLine + "\0";
            var directory = spec.WorkingDirectory + "\0";
            fixed (char* cmd = commandLine)
            fixed (char* env = environment)
            fixed (char* dir = directory)
            {
                if (!Win32.CreateProcess(null, cmd, 0, 0, false,
                        Win32.ExtendedStartupInfoPresent | Win32.CreateUnicodeEnvironment, env, dir, &startup, out var info))
                {
                    throw Fail($"CreateProcess {spec.CommandLine}");
                }
                Win32.CloseHandle(info.hThread);
                return (info.hProcess, info.dwProcessId);
            }
        }
        finally
        {
            Win32.DeleteProcThreadAttributeList(list);
            System.Runtime.InteropServices.Marshal.FreeHGlobal(list);
        }
    }

    /// <summary>This process's environment plus the session's own variables, sorted as Windows wants.</summary>
    static string EnvironmentBlock(IReadOnlyDictionary<string, string> extra)
    {
        var variables = new SortedDictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        foreach (System.Collections.DictionaryEntry entry in Environment.GetEnvironmentVariables())
        {
            variables[(string)entry.Key] = (string?)entry.Value ?? "";
        }
        // An empty value removes the variable (a terminal's own TERM, 23.10).
        foreach (var (key, value) in extra)
        {
            if (value.Length == 0) variables.Remove(key);
            else variables[key] = value;
        }
        var builder = new StringBuilder();
        foreach (var (key, value) in variables) builder.Append(key).Append('=').Append(value).Append('\0');
        builder.Append('\0');
        return builder.ToString();
    }

    void ReadLoop()
    {
        var buffer = new byte[64 * 1024];
        try
        {
            fixed (byte* p = buffer)
            {
                // Until the pipe breaks, also after Dispose began: ClosePseudoConsole
                // can wait for its last frame to be read, so the reader drains it.
                while (true)
                {
                    if (!Win32.ReadFile(outputRead, p, (uint)buffer.Length, out var read, 0) || read == 0) break;
                    if (closed) continue;
                    var chunk = new ReadOnlySpan<byte>(p, (int)read);
                    Modes.Feed(chunk);
                    Osc.Feed(chunk);
                    if (capture is not null)
                    {
                        lock (captureGate)
                        {
                            if (capture is { Length: < 64 * 1024 }) capture.Write(chunk);
                        }
                    }
                    lock (Terminal.Gate) Terminal.Feed(chunk);
                    Interlocked.Add(ref outputBytes, read);
                    Dirty = true;
                    Output?.Invoke(this);
                }
            }
        }
        catch (Exception exception)
        {
            Debug.WriteLine($"reader {Pid}: {exception.Message}");
        }
        if (Win32.WaitForSingleObject(process, 0) == 0 && Win32.GetExitCodeProcess(process, out var code)) ExitCode = code;
        try
        {
            Exited?.Invoke(this);
        }
        finally
        {
            ReleaseNative();
        }
    }

    public bool HasExited => Win32.WaitForSingleObject(process, 0) == 0;

    /// <summary>
    /// Queues input for the pipe and returns at once. A WriteFile blocks while
    /// the input pipe is full; done here it held the UI thread on a paste, and
    /// the reader thread (the engine's replies come from Feed, under the
    /// terminal's lock) so that the host could not drain its output either.
    /// One pump at a time keeps keys, pastes and replies in their order.
    /// </summary>
    public void Write(ReadOnlySpan<byte> data)
    {
        if (closed || data.IsEmpty) return;
        pendingInput.Enqueue(data.ToArray());
        if (Interlocked.CompareExchange(ref pumping, 1, 0) == 0) _ = Task.Run(PumpInput);
    }

    void PumpInput()
    {
        while (true)
        {
            while (pendingInput.TryDequeue(out var data))
            {
                lock (inputGate)
                {
                    // Dispose closed the pipe: the rest has nowhere to go.
                    if (inputWrite == 0) { pendingInput.Clear(); break; }
                    WriteAll(data);
                }
            }
            Volatile.Write(ref pumping, 0);
            // Input queued after the loop's last look and before the flag cleared.
            if (pendingInput.IsEmpty || Interlocked.CompareExchange(ref pumping, 1, 0) != 0) return;
        }
    }

    void WriteAll(byte[] data)
    {
        fixed (byte* p = data)
        {
            var offset = 0;
            while (offset < data.Length)
            {
                if (!Win32.WriteFile(inputWrite, p + offset, (uint)(data.Length - offset), out var written, 0)) return;
                offset += (int)written;
            }
        }
    }

    public void Write(string text) => Write(Encoding.UTF8.GetBytes(text));

    public void Resize(ushort cols, ushort rows, uint cellWidth, uint cellHeight)
    {
        if (closed) return;
        lock (Terminal.Gate) Terminal.Resize(cols, rows, cellWidth, cellHeight);
        var size = new Win32.Coord { X = (short)cols, Y = (short)rows };
        if (source == ConPtySource.Package) Win32.ResizePseudoConsolePackage(console, size);
        else Win32.ResizePseudoConsoleBuiltin(console, size);
    }

    /// <summary>The PIDs in the session's job: the process tree it owns.</summary>
    public int[] JobProcessIds()
    {
        const int Max = 256;
        var buffer = stackalloc byte[8 + Max * sizeof(nuint)];
        if (!Win32.QueryInformationJobObject(job, Win32.JobObjectBasicProcessIdList, buffer, (uint)(8 + Max * sizeof(nuint)), out _)) return [];
        var count = *(uint*)(buffer + 4);
        var ids = (nuint*)(buffer + 8);
        var result = new int[Math.Min(count, Max)];
        for (var i = 0; i < result.Length; i++) result[i] = (int)ids[i];
        return result;
    }

    /// <summary>
    /// Closes the job (every process the session started ends, however
    /// deep), then the pseudoconsole (its host ends).
    /// </summary>
    public void Dispose()
    {
        if (closed) return;
        closed = true;
        // The job first: the tree ends at once, so the host has nothing left to wait for.
        Win32.CloseHandle(job);
        // The host's end of the input pipe goes with it, so a WriteFile the
        // pump is blocked in fails and lets go of the input lock.
        if (source == ConPtySource.Package) Win32.ClosePseudoConsolePackage(console);
        else Win32.ClosePseudoConsoleBuiltin(console);
        lock (inputGate)
        {
            Win32.CloseHandle(inputWrite);
            inputWrite = 0;
        }
        // The reader ends when the pipe breaks; ClosePseudoConsole breaks it.
        if (!reader.Join(2000)) Debug.WriteLine($"reader {Pid} did not end in 2 s; it frees the session when it does");
        ReleaseNative();
    }

    /// <summary>
    /// The output pipe, the process handle and the engine, freed by the later
    /// of Dispose and the reader's end: a reader still inside ReadFile or Feed
    /// never meets a closed handle or a freed terminal.
    /// </summary>
    void ReleaseNative()
    {
        if (Interlocked.Increment(ref releases) != 2) return;
        Win32.CloseHandle(outputRead);
        Win32.CloseHandle(process);
        lock (Terminal.Gate) Terminal.Dispose();
    }

    static Exception Fail(string what) =>
        new InvalidOperationException($"{what} failed: Win32 error {System.Runtime.InteropServices.Marshal.GetLastPInvokeError()}");
}
