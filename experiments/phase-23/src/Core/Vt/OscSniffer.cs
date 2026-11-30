using System.Text;

namespace AIDesk.Spike.Core.Vt;

/// <summary>
/// Watches the raw output stream (what ConPTY hands the app, before the engine)
/// for OSC sequences and lone BEL bytes, so step 23.11 can tell a signal ConPTY
/// drops from one the engine does not expose. It keeps only a key per sequence
/// (the OSC number, plus the field that names the command: 9;4, 9;9, 9;text,
/// 133;A, 777;notify), the count, the length and how it ended; never the
/// content, which may be a user's title or path. A sequence split across reads
/// is still seen: the state machine keeps its place between calls.
/// </summary>
public sealed class OscSniffer
{
    enum Stage { Ground, Escape, Osc, OscEscape }

    const int PrefixLimit = 32;

    Stage stage = Stage.Ground;
    readonly StringBuilder prefix = new();
    int length;
    int bells;
    readonly Dictionary<string, Entry> seen = [];
    readonly Lock gate = new();

    public sealed record Entry(int Count, int LastLength, string Terminator);

    /// <summary>BEL bytes outside any OSC.</summary>
    public int Bells { get { lock (gate) return bells; } }

    public IReadOnlyDictionary<string, Entry> Seen
    {
        get { lock (gate) return new Dictionary<string, Entry>(seen); }
    }

    public void Feed(ReadOnlySpan<byte> data)
    {
        lock (gate)
        {
            foreach (var b in data) Step(b);
        }
    }

    public void Clear()
    {
        lock (gate)
        {
            seen.Clear();
            bells = 0;
        }
    }

    void Step(byte b)
    {
        switch (stage)
        {
            case Stage.Ground:
                if (b == 0x1b) stage = Stage.Escape;
                else if (b == 0x07) bells++;
                break;
            case Stage.Escape:
                if (b == (byte)']') Begin();
                else stage = b == 0x1b ? Stage.Escape : Stage.Ground;
                break;
            case Stage.Osc:
                if (b == 0x07) { Finish("BEL"); break; }
                if (b == 0x1b) { stage = Stage.OscEscape; break; }
                if (b is 0x18 or 0x1a) { stage = Stage.Ground; break; }
                length++;
                if (prefix.Length < PrefixLimit) prefix.Append(b < 0x80 ? (char)b : '?');
                break;
            case Stage.OscEscape:
                if (b == (byte)'\\') { Finish("ST"); break; }
                // An ESC that is not ST cuts the OSC short.
                if (b == (byte)']') Begin();
                else stage = b == 0x1b ? Stage.Escape : Stage.Ground;
                break;
        }
    }

    void Begin()
    {
        stage = Stage.Osc;
        prefix.Clear();
        length = 0;
    }

    void Finish(string terminator)
    {
        stage = Stage.Ground;
        var name = Classify(prefix.ToString());
        seen[name] = seen.TryGetValue(name, out var entry)
            ? entry with { Count = entry.Count + 1, LastLength = length, Terminator = terminator }
            : new Entry(1, length, terminator);
    }

    /// <summary>The key of an OSC from its first bytes, without its content.</summary>
    public static string Classify(string head)
    {
        var fields = head.Split(';');
        var number = fields[0];
        if (number.Length == 0 || !number.All(char.IsAsciiDigit)) return "(no number)";
        var second = fields.Length > 1 ? fields[1] : "";
        return number switch
        {
            // ConEmu's commands are 9;1 to 9;12 (9;4 progress, 9;9 cwd); anything
            // else after 9; is a notification text, digits too ("9;2026 build").
            "9" => second.Length is > 0 and <= 2 && second.All(char.IsAsciiDigit) ? "9;" + second : "9;text",
            // Shell markup: the command letter only (A, B, C, D, P ...).
            "133" or "633" => second.Length > 0 ? number + ";" + second[0] : number,
            "777" or "1337" => second.Length > 0 ? number + ";" + new string(second.TakeWhile(char.IsAsciiLetter).ToArray()) : number,
            _ => number,
        };
    }
}
