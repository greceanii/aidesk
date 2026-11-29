using System.Collections.Concurrent;
using AIDesk.Spike.Core.Hooks;

namespace AIDesk.Spike.App.Sessions;

/// <summary>The sessions of the app, the hook server and the status each event gives.</summary>
internal sealed class SessionManager : IDisposable
{
    readonly List<ConPtySession> sessions = [];
    readonly ConcurrentDictionary<Guid, ConPtySession> bySession = new();
    readonly ConcurrentQueue<ReceivedEvent> events = new();
    readonly ConcurrentQueue<string> signals = new();

    public HookServer Hooks { get; } = new();
    public ConPtySource Source { get; }
    public string WorkFolder { get; }
    public IReadOnlyList<LaunchProfile> Profiles { get; }

    public IReadOnlyList<ConPtySession> Sessions => sessions;
    public IReadOnlyCollection<ReceivedEvent> Events => events;
    public IReadOnlyCollection<string> Signals => signals;
    public ConcurrentDictionary<Guid, AgentObservation> Status { get; } = new();
    public int MismatchedEvents;
    public int RejectedEvents;

    /// <summary>Raised on a background thread; the window marshals to the UI.</summary>
    public event Action? Changed;

    public SessionManager(ConPtySource source)
    {
        Source = source;
        WorkFolder = Path.Combine(Path.GetTempPath(), "aidesk-spike", "fixture");
        Directory.CreateDirectory(WorkFolder);
        Profiles = LaunchProfiles.Load(Path.Combine(AppContext.BaseDirectory, "launch-profiles.json"));
        Hooks.Received += OnEvent;
        Hooks.Rejected += _ => Interlocked.Increment(ref RejectedEvents);
        Hooks.Start();
    }

    public LaunchProfile Profile(string id) => Profiles.First(p => p.Id == id);

    public ConPtySession Start(LaunchProfile profile, ushort cols = 120, ushort rows = 32)
    {
        // The IDs are made first, so the environment and the CLI flags carry them.
        var session = Guid.NewGuid();
        var run = Guid.NewGuid();
        var spec = LaunchProfiles.Build(profile, session, run, Hooks.PipeName, WorkFolder);
        var created = new ConPtySession(spec, cols, rows, Source, session, run);
        Register(created);
        return created;
    }

    void Register(ConPtySession created)
    {
        created.Signal += (s, what) => signals.Enqueue($"{s.Pid} {what}");
        created.Exited += _ => Changed?.Invoke();
        sessions.Add(created);
        bySession[created.SessionId] = created;
        Changed?.Invoke();
    }

    /// <summary>
    /// Off the UI thread: CreatePseudoConsole and CreateProcess start a host and
    /// a program (the first start of a new exe waits for the antivirus scan);
    /// the list changes back on the caller's (UI) thread. Step 23.6.
    /// </summary>
    public async Task<ConPtySession> StartAsync(LaunchProfile profile, ushort cols = 120, ushort rows = 32)
    {
        var session = Guid.NewGuid();
        var run = Guid.NewGuid();
        var spec = LaunchProfiles.Build(profile, session, run, Hooks.PipeName, WorkFolder);
        var created = await Task.Run(() => new ConPtySession(spec, cols, rows, Source, session, run));
        Register(created);
        return created;
    }

    /// <summary>
    /// Off the UI thread: ClosePseudoConsole and the reader's end can take
    /// tens of milliseconds (the package's OpenConsole.exe more), step 23.6.
    /// </summary>
    public Task CloseAsync(ConPtySession session)
    {
        sessions.Remove(session);
        bySession.TryRemove(session.SessionId, out _);
        Changed?.Invoke();
        return Task.Run(() =>
        {
            session.Dispose();
            Changed?.Invoke();
        });
    }

    void OnEvent(ReceivedEvent received)
    {
        events.Enqueue(received);
        // Bound to a session only when both IDs match a live launch.
        if (!bySession.TryGetValue(received.Message.Session, out var session) || session.RunId != received.Message.Run)
        {
            Interlocked.Increment(ref MismatchedEvents);
            return;
        }
        if (received.Observation is { } observation) Status[session.SessionId] = observation;
        Changed?.Invoke();
    }

    public void Dispose()
    {
        foreach (var session in sessions.ToArray()) session.Dispose();
        sessions.Clear();
        Hooks.Dispose();
    }
}
