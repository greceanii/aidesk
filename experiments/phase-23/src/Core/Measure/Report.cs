using System.Globalization;
using System.Text;

namespace AIDesk.Spike.Core.Measure;

/// <summary>
/// The text report a measurement profile writes next to the exe: one
/// <c>key = value</c> line per number, in the order written, plus free notes.
/// Plain text, so the user can paste it and the Mac session can parse it.
/// </summary>
public sealed class Report
{
    readonly List<(string Key, string Value)> lines = [];

    public Report(string profile) => Add("profile", profile);

    public Report Add(string key, string value)
    {
        lines.Add((key, value.Replace('\n', ' ').Replace('\r', ' ')));
        return this;
    }

    public Report Add(string key, double value, string unit = "") =>
        Add(key, value.ToString("0.###", CultureInfo.InvariantCulture) + (unit.Length > 0 ? " " + unit : ""));

    public Report Add(string key, long value, string unit = "") =>
        Add(key, value.ToString(CultureInfo.InvariantCulture) + (unit.Length > 0 ? " " + unit : ""));

    public Report Note(string text) => Add("note", text);

    public IReadOnlyList<(string Key, string Value)> Lines => lines;

    public string Render()
    {
        var builder = new StringBuilder();
        foreach (var (key, value) in lines) builder.Append(key).Append(" = ").Append(value).Append('\n');
        return builder.ToString();
    }

    public static double Megabytes(long bytes) => bytes / (1024.0 * 1024.0);
}

public static class Stats
{
    /// <summary>The nearest-rank percentile (p in 0…100) of the values; NaN when empty.</summary>
    public static double Percentile(IReadOnlyCollection<double> values, double p)
    {
        if (values.Count == 0) return double.NaN;
        var sorted = values.Order().ToArray();
        var rank = (int)Math.Ceiling(p / 100.0 * sorted.Length);
        return sorted[Math.Clamp(rank - 1, 0, sorted.Length - 1)];
    }

    /// <summary>CPU time over wall time, as percent of one logical core (the phase's CPU definition).</summary>
    public static double PercentOfOneCore(TimeSpan cpu, TimeSpan wall) =>
        wall <= TimeSpan.Zero ? double.NaN : cpu.TotalMilliseconds / wall.TotalMilliseconds * 100.0;
}
