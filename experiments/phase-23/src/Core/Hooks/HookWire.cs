using System.Text.Json;

namespace AIDesk.Spike.Core.Hooks;

/// <summary>
/// What the hook command and the app agree on, as the Mac's <c>HookWire</c>:
/// the payload fields kept (they name what happened, never what was said), the
/// field length, the environment variables and the pipe name.
/// </summary>
public static class HookWire
{
    public static readonly IReadOnlySet<string> PayloadFields = new HashSet<string>(StringComparer.Ordinal)
    {
        "hook_event_name", "session_id", "notification_type", "source", "reason", "tool_name", "agent_id", "turn_id",
        "error", "background_tasks", "five_hour_used", "five_hour_resets", "week_used", "week_resets", "usage_at",
        // The spike's own: which form of a hook command ran (23.12), from the hook's third argument.
        FormField,
    };

    /// <summary>The field that names the hook form, from <c>aidesk-hook.exe &lt;provider&gt; &lt;Event&gt; form=&lt;name&gt;</c>.</summary>
    public const string FormField = "hook_form";

    /// <summary>The form name of a third hook argument, or null: <c>form=</c> and up to 16 ASCII letters.</summary>
    public static string? FormName(string? argument)
    {
        if (argument is null || !argument.StartsWith("form=", StringComparison.Ordinal)) return null;
        var name = argument["form=".Length..];
        return name.Length is > 0 and <= 16 && name.All(char.IsAsciiLetter) ? name : null;
    }

    public const int MaximumFieldLength = 200;
    public const int MaximumInputBytes = 8 * 1024 * 1024;

    public const string SessionVariable = "AIDESK_SESSION_ID";
    public const string RunVariable = "AIDESK_RUN_ID";
    public const string PipeVariable = "AIDESK_EVENTS_PIPE";
    public const string HookVariable = "AIDESK_HOOK";

    /// <summary>The pipe of one app process: <c>\\.\pipe\aidesk-events-&lt;pid&gt;</c> (only the name part).</summary>
    public static string PipeName(int processId) => $"aidesk-events-{processId}";

    /// <summary>The allowed fields of a hook's JSON as short strings; a list becomes its count.</summary>
    public static Dictionary<string, string> Summary(ReadOnlySpan<byte> input)
    {
        var fields = new Dictionary<string, string>(StringComparer.Ordinal);
        JsonDocument document;
        try
        {
            document = JsonDocument.Parse(input.ToArray());
        }
        catch (JsonException)
        {
            return fields;
        }
        using (document)
        {
            if (document.RootElement.ValueKind != JsonValueKind.Object) return fields;
            foreach (var property in document.RootElement.EnumerateObject())
            {
                if (!PayloadFields.Contains(property.Name)) continue;
                string? text = property.Value.ValueKind switch
                {
                    JsonValueKind.String => property.Value.GetString(),
                    JsonValueKind.Number => property.Value.GetRawText(),
                    JsonValueKind.True => "1",
                    JsonValueKind.False => "0",
                    JsonValueKind.Array => Count(property.Value, property.Name).ToString(System.Globalization.CultureInfo.InvariantCulture),
                    _ => null,
                };
                if (text is not null) fields[property.Name] = Cut(text);
            }
        }
        return fields;
    }

    /// <summary>
    /// How many of a list the hook passes on. Claude's <c>background_tasks</c>
    /// counts only work that ends on its own: a <c>monitor</c> only waits for
    /// something from outside (the Mac's F18).
    /// </summary>
    public static int Count(JsonElement list, string field)
    {
        if (field != "background_tasks") return list.GetArrayLength();
        var count = 0;
        foreach (var item in list.EnumerateArray())
        {
            var isMonitor = item.ValueKind == JsonValueKind.Object
                && item.TryGetProperty("type", out var type)
                && type.ValueKind == JsonValueKind.String
                && type.GetString() == "monitor";
            if (!isMonitor) count++;
        }
        return count;
    }

    public static Dictionary<string, string> Allowed(IEnumerable<KeyValuePair<string, string>> fields)
    {
        var allowed = new Dictionary<string, string>(StringComparer.Ordinal);
        foreach (var (key, value) in fields)
        {
            if (PayloadFields.Contains(key)) allowed[key] = Cut(value);
        }
        return allowed;
    }

    static string Cut(string text) => text.Length <= MaximumFieldLength ? text : text[..MaximumFieldLength];
}
