using System.Globalization;
using System.Text.Json;

namespace AIDesk.Spike.Core.Design;

/// <summary>
/// The colour and size tokens of <c>design/system/tokens.json</c>, read at
/// run time (the spike copies the file next to the exe), so the Windows look
/// comes from the same source as the Mac's. JsonDocument only: no reflection.
/// </summary>
public sealed class Tokens
{
    readonly Dictionary<string, (uint Light, uint Dark)> colors = new(StringComparer.Ordinal);
    readonly Dictionary<string, double> sizes = new(StringComparer.Ordinal);

    public static Tokens Parse(ReadOnlySpan<byte> json)
    {
        var tokens = new Tokens();
        using var document = JsonDocument.Parse(json.ToArray());
        var root = document.RootElement;
        foreach (var token in root.GetProperty("color").GetProperty("tokens").EnumerateArray())
        {
            var name = token.GetProperty("name").GetString()!;
            var value = token.GetProperty("value");
            tokens.colors[name] = (ParseColor(value.GetProperty("light").GetString()!), ParseColor(value.GetProperty("dark").GetString()!));
        }
        foreach (var group in new[] { "spacing", "radius", "size", "stroke" })
        {
            if (!root.TryGetProperty(group, out var section) || !section.TryGetProperty("tokens", out var list)) continue;
            foreach (var token in list.EnumerateArray())
            {
                var text = token.GetProperty("value").ValueKind == JsonValueKind.String ? token.GetProperty("value").GetString()! : "";
                if (text.EndsWith("px", StringComparison.Ordinal)
                    && double.TryParse(text.AsSpan(0, text.Length - 2), NumberStyles.Float, CultureInfo.InvariantCulture, out var px))
                {
                    tokens.sizes[token.GetProperty("name").GetString()!] = px;
                }
            }
        }
        return tokens;
    }

    public uint Color(string name, bool dark) =>
        colors.TryGetValue(name, out var pair) ? (dark ? pair.Dark : pair.Light) : 0xFFFF00FF;

    public double Size(string name, double fallback) => sizes.TryGetValue(name, out var value) ? value : fallback;

    public int ColorCount => colors.Count;

    /// <summary><c>#RRGGBB</c> or <c>#RRGGBBAA</c> to ARGB.</summary>
    public static uint ParseColor(string text)
    {
        var hex = text.AsSpan().TrimStart('#');
        var value = uint.Parse(hex, NumberStyles.HexNumber, CultureInfo.InvariantCulture);
        return hex.Length switch
        {
            6 => 0xFF000000u | value,
            8 => (value >> 8) | ((value & 0xFF) << 24),
            _ => throw new FormatException($"not a colour: {text}"),
        };
    }
}
