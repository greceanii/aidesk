using System.Text;
using System.Text.Json;

namespace AIDesk.Spike.Core.Hooks;

/// <summary>
/// The Mac's <c>CodexHookTrust</c> for Windows (step 23.12): the per-launch
/// hooks as <c>-c hooks.&lt;Event&gt;=…</c>, and their trust for this launch
/// only as <c>-c hooks.state={…}</c> with the keys and hashes Codex itself
/// gives through <c>codex app-server</c> → <c>hooks/list</c> (no model
/// request). Nothing is written to <c>%USERPROFILE%\.codex</c>, and
/// <c>--dangerously-bypass-hook-trust</c> is never used.
///
/// On the Surface (Codex 0.172.0) a key reads
/// <c>C:\&lt;session-flags&gt;\config.toml:stop:0:0</c>; on the Mac
/// <c>/&lt;session-flags&gt;/config.toml:stop:0:0</c>.
/// </summary>
public static class CodexHookTrust
{
    /// <summary>The events the Mac app listens to.</summary>
    public static readonly IReadOnlyList<string> Events =
        ["SessionStart", "UserPromptSubmit", "PermissionRequest", "PostToolUse", "Stop", "Interrupt", "SessionEnd"];

    /// <summary>
    /// One handler of an event. <paramref name="CommandWindows"/> is Codex's
    /// Windows override (<c>command_windows</c>); <paramref name="Command"/> runs where it is absent.
    /// </summary>
    public sealed record Handler(string Command, string? CommandWindows = null, int TimeoutSeconds = 3);

    /// <summary><c>-c hooks.&lt;Event&gt;=[{hooks=[…]}]</c> for every event, its handlers in order.</summary>
    public static List<string> HookArguments(Func<string, IReadOnlyList<Handler>> handlers)
    {
        var arguments = new List<string>();
        foreach (var name in Events)
        {
            var list = string.Join(",", handlers(name).Select(h =>
                "{type=\"command\",command=" + Toml(h.Command)
                + (h.CommandWindows is null ? "" : ",command_windows=" + Toml(h.CommandWindows))
                + ",timeout=" + h.TimeoutSeconds + "}"));
            arguments.Add("-c");
            arguments.Add($"hooks.{name}=[{{hooks=[{list}]}}]");
        }
        return arguments;
    }

    /// <summary>Directory trust for one launch, without the dialog and without writing config.toml.</summary>
    /// <remarks>Codex keeps Windows paths lower-cased in config.toml ([projects.'c:\sites\aidesk']): both spellings are given.</remarks>
    public static string ProjectTrust(string folder)
    {
        var spellings = new[] { folder, folder.ToLowerInvariant() }.Distinct(StringComparer.Ordinal);
        return "projects={" + string.Join(",", spellings.Select(s => Toml(s) + "={trust_level=\"trusted\"}")) + "}";
    }

    /// <summary>What hooks/list said about one hook (no command text kept beyond the form).</summary>
    public sealed record Listed(string Key, string Event, string Source, string Trust, string Hash, string Command);

    /// <summary>The hooks of the <c>hooks/list</c> answer (the JSON-RPC line with id 2), or null with the reason.</summary>
    public static List<Listed>? Parse(string answerLine, out string? problem)
    {
        problem = null;
        try
        {
            using var document = JsonDocument.Parse(answerLine);
            var root = document.RootElement;
            if (root.TryGetProperty("error", out var error))
            {
                problem = "error: " + (error.TryGetProperty("message", out var m) ? m.GetString() : error.GetRawText());
                return null;
            }
            var result = new List<Listed>();
            if (!root.TryGetProperty("result", out var answer) || !answer.TryGetProperty("data", out var data)) { problem = "no result.data"; return null; }
            foreach (var group in data.EnumerateArray())
            {
                if (!group.TryGetProperty("hooks", out var hooks)) continue;
                foreach (var hook in hooks.EnumerateArray())
                {
                    result.Add(new Listed(Text(hook, "key"), Text(hook, "eventName"), Text(hook, "source"),
                        Text(hook, "trustStatus"), Text(hook, "currentHash"), Text(hook, "command")));
                }
            }
            return result;
        }
        catch (JsonException exception)
        {
            problem = "not JSON: " + exception.Message;
            return null;
        }
    }

    /// <summary>
    /// <c>hooks.state={"&lt;key&gt;"={trusted_hash="&lt;hash&gt;"},…}</c> for the app's
    /// hooks (session flags, a command that names the hook); null when none is listed.
    /// </summary>
    public static string? TrustTable(IEnumerable<Listed> listed)
    {
        var entries = listed
            .Where(h => h.Source == "sessionFlags" && h.Key.Length > 0 && h.Hash.Length > 0
                && (h.Command.Contains("aidesk-hook", StringComparison.OrdinalIgnoreCase) || h.Command.Contains(HookWire.HookVariable, StringComparison.Ordinal)))
            .Select(h => Toml(h.Key) + "={trusted_hash=" + Toml(h.Hash) + "}")
            .Order(StringComparer.Ordinal)
            .ToList();
        return entries.Count == 0 ? null : "hooks.state={" + string.Join(",", entries) + "}";
    }

    /// <summary>The JSON-RPC requests: initialize, initialized, hooks/list for <paramref name="folder"/>; one per line.</summary>
    public static string Requests(string folder) =>
        "{\"id\":1,\"method\":\"initialize\",\"params\":{\"clientInfo\":{\"name\":\"aidesk\",\"version\":\"1\"}}}\n"
        + "{\"method\":\"initialized\"}\n"
        + "{\"id\":2,\"method\":\"hooks/list\",\"params\":{\"cwds\":[" + JsonString(folder) + "]}}\n";

    /// <summary>A TOML basic string.</summary>
    public static string Toml(string text)
    {
        var builder = new StringBuilder(text.Length + 2).Append('"');
        foreach (var c in text)
        {
            switch (c)
            {
                case '"': builder.Append("\\\""); break;
                case '\\': builder.Append("\\\\"); break;
                case '\n': builder.Append("\\n"); break;
                case '\r': builder.Append("\\r"); break;
                case '\t': builder.Append("\\t"); break;
                default:
                    if (c < 0x20 || c == 0x7f) builder.Append($"\\u{(int)c:X4}");
                    else builder.Append(c);
                    break;
            }
        }
        return builder.Append('"').ToString();
    }

    static string JsonString(string text)
    {
        // TOML basic strings and JSON strings escape these the same way.
        return Toml(text);
    }

    static string Text(JsonElement element, string name) =>
        element.TryGetProperty(name, out var value) && value.ValueKind == JsonValueKind.String ? value.GetString() ?? "" : "";
}
