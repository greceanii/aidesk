using System.Text.Json;
using System.Text.Json.Serialization;

namespace AIDesk.Spike.Core.Hooks;

/// <summary>
/// One event from the hook command <c>aidesk-hook.exe</c>: one JSON line on the
/// app's named pipe. The same envelope as the Mac app's <c>HookMessage</c>
/// (CLI-INTEGRATION.md, ADR-005):
/// <code>{"v":1,"id":"…","session":"…","run":"…","provider":"claude","event":"Stop","sentAt":1760000000.25,"fields":{…}}</code>
/// Windows adds one optional field, <c>startedAt</c>: when the hook process
/// started, so the app can measure hook start → event (step 23.13). The Mac's
/// decoder ignores unknown keys, so the line stays readable there.
/// </summary>
public sealed record HookMessage(
    Guid Id,
    Guid Session,
    Guid Run,
    string Provider,
    string Event,
    double SentAt,
    double? StartedAt,
    IReadOnlyDictionary<string, string> Fields)
{
    public const int Version = 1;
    /// <summary>A message is a few hundred bytes; anything longer is not one.</summary>
    public const int MaximumLineBytes = 64 * 1024;
    /// <summary>2000-01-01 to 2100-01-01: outside them a time is forged (the Mac's SEC-02).</summary>
    public const double EarliestTime = 946_684_800;
    public const double LatestTime = 4_102_444_800;

    public static readonly IReadOnlySet<string> Providers = new HashSet<string> { "claude", "codex" };

    public enum Problem { None, TooLong, NotAMessage, UnsupportedVersion, MissingRun, UnknownProvider, InvalidEvent, ImplausibleTime }

    /// <summary>Checks a line again on the app's side, so a hook of another version cannot bring in more.</summary>
    public static HookMessage? Parse(ReadOnlySpan<byte> line, out Problem problem)
    {
        problem = Problem.None;
        if (line.Length > MaximumLineBytes) { problem = Problem.TooLong; return null; }
        Wire? wire;
        try
        {
            wire = JsonSerializer.Deserialize(line, HookJsonContext.Default.Wire);
        }
        catch (JsonException)
        {
            wire = null;
        }
        if (wire is null) { problem = Problem.NotAMessage; return null; }
        if (wire.V != Version) { problem = Problem.UnsupportedVersion; return null; }
        if (!Guid.TryParse(wire.Session, out var session) || !Guid.TryParse(wire.Run, out var run)
            || !Guid.TryParse(wire.Id, out var id))
        {
            problem = Problem.MissingRun;
            return null;
        }
        if (wire.Provider is null || !Providers.Contains(wire.Provider)) { problem = Problem.UnknownProvider; return null; }
        if (!IsEventName(wire.Event)) { problem = Problem.InvalidEvent; return null; }
        if (wire.SentAt is < EarliestTime or > LatestTime) { problem = Problem.ImplausibleTime; return null; }
        double? startedAt = wire.StartedAt is >= EarliestTime and <= LatestTime ? wire.StartedAt : null;
        return new HookMessage(id, session, run, wire.Provider, wire.Event!, wire.SentAt, startedAt,
            HookWire.Allowed(wire.Fields ?? new Dictionary<string, string>()));
    }

    /// <summary>The line the hook command sends, without the newline.</summary>
    public byte[] Encode()
    {
        var wire = new Wire
        {
            V = Version,
            Id = Id.ToString("D").ToUpperInvariant(),
            Session = Session.ToString("D").ToUpperInvariant(),
            Run = Run.ToString("D").ToUpperInvariant(),
            Provider = Provider,
            Event = Event,
            SentAt = SentAt,
            StartedAt = StartedAt,
            Fields = new SortedDictionary<string, string>(Fields.ToDictionary(), StringComparer.Ordinal),
        };
        return JsonSerializer.SerializeToUtf8Bytes(wire, HookJsonContext.Default.Wire);
    }

    /// <summary>Letters only, as the hook events are named (<c>Stop</c>, <c>PermissionRequest</c>).</summary>
    public static bool IsEventName(string? text) =>
        !string.IsNullOrEmpty(text) && text.Length <= 40 && text.All(char.IsAsciiLetter);

    internal sealed class Wire
    {
        [JsonPropertyName("v")] public int V { get; set; }
        [JsonPropertyName("id")] public string? Id { get; set; }
        [JsonPropertyName("session")] public string? Session { get; set; }
        [JsonPropertyName("run")] public string? Run { get; set; }
        [JsonPropertyName("provider")] public string? Provider { get; set; }
        [JsonPropertyName("event")] public string? Event { get; set; }
        [JsonPropertyName("sentAt")] public double SentAt { get; set; }
        [JsonPropertyName("startedAt")]
        [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
        public double? StartedAt { get; set; }
        [JsonPropertyName("fields")] public IDictionary<string, string>? Fields { get; set; }
    }
}

[JsonSourceGenerationOptions(WriteIndented = false)]
[JsonSerializable(typeof(HookMessage.Wire))]
[JsonSerializable(typeof(SortedDictionary<string, string>))]
[JsonSerializable(typeof(Dictionary<string, string>))]
internal sealed partial class HookJsonContext : JsonSerializerContext;
