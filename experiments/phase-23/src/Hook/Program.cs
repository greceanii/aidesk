// aidesk-hook.exe <provider> <Event> [form=<name>]
//
// The Windows counterpart of the Mac's AIDeskHook (app/AIDeskHook/main.swift),
// for step 23.13. Claude Code or Codex starts it for a hook event with the
// event's JSON on stdin. It keeps only the short fields that name what
// happened (HookWire.PayloadFields), wraps them in the envelope with the
// session and run of the launch (AIDESK_SESSION_ID / AIDESK_RUN_ID) and writes
// one line to the app's named pipe (AIDESK_EVENTS_PIPE). It never writes to
// stdout or stderr and always exits 0 within two seconds: a hook must never
// change or hold up what the CLI does. With the app closed it exits at once.

using System.Diagnostics;
using System.IO.Pipes;
using AIDesk.Spike.Core.Hooks;

const int Deadline = 2000;

// Whatever happens, the CLI waits at most two seconds for this process.
var watchdog = new Thread(() => { Thread.Sleep(Deadline); Environment.Exit(0); }) { IsBackground = true };
watchdog.Start();

try
{
    Run(args);
}
catch
{
    // Silent by design: the CLI must see nothing.
}
Environment.Exit(0);

static void Run(string[] args)
{
    if (args.Length < 2 || !HookMessage.Providers.Contains(args[0]) || !HookMessage.IsEventName(args[1])) return;
    var startedAt = ProcessStart();
    var input = ReadInput();

    var pipe = Environment.GetEnvironmentVariable(HookWire.PipeVariable);
    if (!Guid.TryParse(Environment.GetEnvironmentVariable(HookWire.SessionVariable), out var session)) return;
    if (!Guid.TryParse(Environment.GetEnvironmentVariable(HookWire.RunVariable), out var run)) return;
    if (string.IsNullOrEmpty(pipe) || !pipe.StartsWith("aidesk-events-", StringComparison.Ordinal)) return;

    // The pipe is named after the app's PID: when that process is gone the
    // app is closed, and waiting for its pipe would only delay the CLI.
    if (!int.TryParse(pipe.AsSpan("aidesk-events-".Length), out var appPid) || !IsRunning(appPid)) return;

    var fields = HookWire.Summary(input);
    // 23.12: several forms of the same hook run side by side; each names itself.
    if (HookWire.FormName(args.Length > 2 ? args[2] : null) is { } form) fields[HookWire.FormField] = form;
    var message = new HookMessage(Guid.NewGuid(), session, run, args[0], args[1],
        Now(), startedAt, fields);
    var line = message.Encode();

    using var client = new NamedPipeClientStream(".", pipe, PipeDirection.Out, PipeOptions.None,
        System.Security.Principal.TokenImpersonationLevel.Identification);
    client.Connect(500);
    client.Write(line);
    client.WriteByte((byte)'\n');
    client.Flush();
}

static ReadOnlySpan<byte> ReadInput()
{
    // Read stdin to its end, so the CLI never writes into a closed pipe, but
    // keep at most 8 MiB.
    using var stdin = Console.OpenStandardInput();
    var buffer = new MemoryStream();
    var chunk = new byte[64 * 1024];
    int read;
    while ((read = stdin.Read(chunk, 0, chunk.Length)) > 0)
    {
        if (buffer.Length + read <= HookWire.MaximumInputBytes) buffer.Write(chunk, 0, read);
    }
    return buffer.GetBuffer().AsSpan(0, (int)buffer.Length);
}

static bool IsRunning(int pid)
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

static double Now() => DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() / 1000.0;

/// <summary>When Windows created this process: the start of hook start → event.</summary>
static double ProcessStart()
{
    using var self = Process.GetCurrentProcess();
    return new DateTimeOffset(self.StartTime.ToUniversalTime()).ToUnixTimeMilliseconds() / 1000.0;
}
