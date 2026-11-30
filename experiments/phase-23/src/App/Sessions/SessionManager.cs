using System.Collections.Concurrent;
using AIDesk.Spike.Core.Hooks;

namespace AIDesk.Spike.App.Sessions;

/// <summary>The sessions of the app, the hook server and the status each event gives.</summary>
internal sealed class SessionManager : IDisposable
{
    readonly List<ConPtySession> sessions = [];
    readonly ConcurrentDictionary<Guid, ConPtySession> bySession = new();
    /// <summary>The latest hook events, oldest dropped past <see cref="EventsKept"/> (a measuring run sends about 100).</summary>
    readonly ConcurrentQueue<ReceivedEvent> events = new();
    const int EventsKept = 4096;

    public HookServer Hooks { get; } = new();
    public ConPtySource Source { get; }
    public string WorkFolder { get; }
    public IReadOnlyList<LaunchProfile> Profiles { get; }

    public IReadOnlyList<ConPtySession> Sessions => sessions;
    public IReadOnlyCollection<ReceivedEvent> Events => events;
    public ConcurrentDictionary<Guid, AgentObservation> Status { get; } = new();
    public int MismatchedEvents;
    public int RejectedEvents;

    /// <summary>Raised on a background thread; the window marshals to the UI.</summary>
    public event Action? Changed;

    /// <summary>The variables the Mac app sets (validation/00-feasibility.md), for <c>--term mac</c> (23.10).</summary>
    public static readonly IReadOnlyDictionary<string, string> MacTerm = new Dictionary<string, string>
    {
        ["TERM"] = "xterm-256color", ["COLORTERM"] = "truecolor", ["TERM_PROGRAM"] = "AIDeskSpike",
    };

    /// <summary>
    /// What a terminal the spike was started from leaves behind (build 12 ran
    /// from Tabby: TERM_PROGRAM=Tabby reached the fixture). Removed by default,
    /// so a session sees what it would when the app starts from the Start menu.
    /// </summary>
    public static readonly string[] TerminalVariables =
        ["TERM", "TERM_PROGRAM", "TERM_PROGRAM_VERSION", "COLORTERM", "WT_SESSION", "WT_PROFILE_ID", "TERM_SESSION_ID"];

    /// <summary>
    /// What an agent session the app was started from leaves behind (23.12:
    /// the spike, started from a Claude Code session on the Surface, passed
    /// CLAUDECODE, CLAUDE_CODE_SESSION_ID, CLAUDE_CODE_CHILD_SESSION, its
    /// messaging socket and token and more to the claude.exe it launched, and
    /// that claude.exe kept no transcript, so --resume found nothing). Always
    /// removed, even with <c>--term inherit</c>: a session of the app is
    /// nobody's child session. Variables a user sets for the CLIs on purpose
    /// (CLAUDE_CODE_GIT_BASH_PATH and the like) are kept.
    /// </summary>
    public static readonly string[] AgentVariables =
        ["CLAUDECODE", "CLAUDE_PID", "CLAUDE_EFFORT", "CLAUDE_CODE_ENTRYPOINT", "CLAUDE_CODE_EXECPATH", "AI_AGENT",
         "CODEX_THREAD_ID", "CODEX_SESSION_ID", "CODEX_SANDBOX", "CODEX_SANDBOX_NETWORK_DISABLED", "CODEX_CI"];

    static readonly string[] AgentPrefixes =
        ["CLAUDE_CODE_SESSION_", "CLAUDE_CODE_CHILD_", "CLAUDE_CODE_BRIDGE_", "CLAUDE_CODE_MESSAGING_", "CLAUDE_CODE_SSE_PORT", "CODEX_MANAGED_BY_"];

    /// <summary>The agent-session variables present in the app's own environment, by name.</summary>
    public static List<string> InheritedAgentVariables() =>
        Environment.GetEnvironmentVariables().Keys.Cast<string>()
            .Where(n => AgentVariables.Contains(n, StringComparer.OrdinalIgnoreCase)
                || AgentPrefixes.Any(p => n.StartsWith(p, StringComparison.OrdinalIgnoreCase)))
            .Order(StringComparer.OrdinalIgnoreCase)
            .ToList();

    /// <summary>Sets the variables for <c>--term</c>: "clean" (the default), "inherit" or "mac".</summary>
    public void UseTerm(string? term)
    {
        ExtraEnvironment.Clear();
        foreach (var name in InheritedAgentVariables()) ExtraEnvironment[name] = "";
        if (term == "inherit") return;
        foreach (var name in TerminalVariables) ExtraEnvironment[name] = "";
        if (term == "mac") foreach (var (name, value) in MacTerm) ExtraEnvironment[name] = value;
    }

    /// <summary>Variables every launch gets on top of its own; an empty value removes one.</summary>
    public Dictionary<string, string> ExtraEnvironment { get; } = new(StringComparer.OrdinalIgnoreCase);

    LaunchSpec WithExtra(LaunchSpec spec)
    {
        if (ExtraEnvironment.Count == 0) return spec;
        var merged = new Dictionary<string, string>(spec.Environment, StringComparer.OrdinalIgnoreCase);
        foreach (var (name, value) in ExtraEnvironment) merged[name] = value;
        return spec with { Environment = merged };
    }

    /// <summary>Where a CLI profile starts instead of <see cref="WorkFolder"/>, if set.</summary>
    public string? CliFolder { get; }

    public SessionManager(ConPtySource source, string? cliFolder = null)
    {
        Source = source;
        CliFolder = cliFolder;
        UseTerm("clean");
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
        var spec = WithExtra(LaunchProfiles.Build(profile, session, run, Hooks.PipeName, WorkFolder, profile.Provider is null ? null : CliFolder));
        var created = new ConPtySession(spec, cols, rows, Source, session, run);
        Register(created);
        return created;
    }

    void Register(ConPtySession created)
    {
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
        var spec = WithExtra(LaunchProfiles.Build(profile, session, run, Hooks.PipeName, WorkFolder, profile.Provider is null ? null : CliFolder));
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
        while (events.Count > EventsKept) events.TryDequeue(out _);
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
