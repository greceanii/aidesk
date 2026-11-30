using System.IO.Pipes;
using AIDesk.Spike.App.Interop;
using AIDesk.Spike.Core.Hooks;

namespace AIDesk.Spike.App.Sessions;

/// <summary>One event as the app received it.</summary>
internal sealed record ReceivedEvent(HookMessage Message, double ReceivedAt, AgentObservation? Observation)
{
    /// <summary>Hook process start → event in the app, in milliseconds; null when the hook did not say.</summary>
    public double? LatencyMs => Message.StartedAt is { } started ? (ReceivedAt - started) * 1000.0 : null;
}

/// <summary>
/// The app's end of the event transport (23.13): the named pipe
/// <c>\\.\pipe\aidesk-events-&lt;pid&gt;</c>, made by <see cref="EventPipe"/>:
/// remote clients refused (PIPE_REJECT_REMOTE_CLIENTS), a DACL for the
/// current user alone with network logons denied, and the first instance
/// made with FILE_FLAG_FIRST_PIPE_INSTANCE, so a process that took the name
/// first is noticed. Several instances listen at once, so hooks of concurrent
/// sessions do not queue behind each other. Each connection carries one line.
/// Events are routed by their session and run IDs.
/// </summary>
internal sealed class HookServer : IDisposable
{
    const int Instances = 4;
    readonly CancellationTokenSource stop = new();
    readonly List<Task> listeners = [];

    public string PipeName { get; } = HookWire.PipeName(Environment.ProcessId);

    public event Action<ReceivedEvent>? Received;
    public event Action<string>? Rejected;

    /// <summary>The first instance's DACL as SDDL, the user's SID shown as &lt;user&gt;.</summary>
    public string Dacl { get; private set; } = "not created";

    /// <summary>The Win32 error of the first instance; 0 when the app owns the name.</summary>
    public int FirstInstanceError { get; private set; }

    public void Start()
    {
        var first = EventPipe.Create(PipeName, first: true, out var error);
        FirstInstanceError = error;
        if (first is null)
        {
            // Someone else holds the name: never listen next to it.
            Rejected?.Invoke($"pipe: the first instance failed, error {error}");
            return;
        }
        Dacl = EventPipe.Dacl(first);
        listeners.Add(Task.Run(() => Listen(first, stop.Token)));
        for (var i = 1; i < Instances; i++) listeners.Add(Task.Run(() => Listen(null, stop.Token)));
    }

    async Task Listen(NamedPipeServerStream? initial, CancellationToken token)
    {
        while (!token.IsCancellationRequested)
        {
            var error = 0;
            var server = initial ?? EventPipe.Create(PipeName, first: false, out error);
            initial = null;
            if (server is null)
            {
                Reject("pipe: error " + error);
                await Task.Delay(100, token).ConfigureAwait(false);
                continue;
            }
            // Only the server's own stop ends a listener: a slow client, a bad
            // line or a throwing subscriber costs one connection, never the pipe
            // (a timed-out read used to return here and silence the instance).
            await using (server)
            {
                try
                {
                    await server.WaitForConnectionAsync(token).ConfigureAwait(false);
                    var line = await ReadLine(server, token).ConfigureAwait(false);
                    var receivedAt = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() / 1000.0;
                    if (line is null) continue;
                    var message = HookMessage.Parse(line, out var problem);
                    if (message is null)
                    {
                        Reject(problem.ToString());
                        continue;
                    }
                    Received?.Invoke(new ReceivedEvent(message, receivedAt, ClaudeStatusTable.Observe(message)));
                }
                catch (OperationCanceledException) when (token.IsCancellationRequested)
                {
                    return;
                }
                catch (OperationCanceledException)
                {
                    Reject($"pipe: no line within {LineTimeoutMs} ms");
                }
                catch (IOException)
                {
                    // The hook went away mid-line: nothing to record.
                }
                catch (Exception exception)
                {
                    Reject("listener: " + exception.GetType().Name);
                }
            }
        }
    }

    const int LineTimeoutMs = 2000;

    void Reject(string what)
    {
        try
        {
            Rejected?.Invoke(what);
        }
        catch (Exception)
        {
            // A subscriber's failure must not end the listener either.
        }
    }

    static async Task<byte[]?> ReadLine(Stream stream, CancellationToken token)
    {
        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(token);
        timeout.CancelAfter(LineTimeoutMs);
        var buffer = new MemoryStream();
        var chunk = new byte[4096];
        while (buffer.Length <= HookMessage.MaximumLineBytes)
        {
            var read = await stream.ReadAsync(chunk, timeout.Token).ConfigureAwait(false);
            if (read == 0) break;
            var newline = Array.IndexOf(chunk, (byte)'\n', 0, read);
            buffer.Write(chunk, 0, newline >= 0 ? newline : read);
            if (newline >= 0) return buffer.ToArray();
        }
        return buffer.Length is > 0 and <= HookMessage.MaximumLineBytes ? buffer.ToArray() : null;
    }

    public void Dispose()
    {
        stop.Cancel();
        try
        {
            Task.WaitAll([.. listeners], 1000);
        }
        catch (AggregateException)
        {
        }
    }
}
