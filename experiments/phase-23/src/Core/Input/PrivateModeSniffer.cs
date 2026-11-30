namespace AIDesk.Spike.Core.Input;

/// <summary>
/// Watches a terminal output stream for the DEC private modes the input layer
/// must know about but the terminal engine may not keep — first
/// win32-input-mode (<c>CSI ? 9001 h/l</c>). It also records every private
/// mode a program set or reset, so the spike can report which keyboard modes
/// ConPTY and each CLI really ask for (step 23.10). A sequence split across
/// reads is still seen: the state machine keeps its place between calls.
/// </summary>
public sealed class PrivateModeSniffer
{
    enum Stage { Ground, Escape, Csi, Private, KittyPush }

    Stage stage = Stage.Ground;
    readonly List<int> parameters = [];
    int current;
    bool hasDigit;

    readonly Dictionary<int, bool> modes = [];
    readonly List<string> log = [];

    /// <summary>Whether <c>CSI ? 9001 h</c> is in effect.</summary>
    public bool Win32InputMode => modes.TryGetValue(9001, out var on) && on;

    /// <summary>Kitty keyboard pushes (<c>CSI &gt; flags u</c>) seen, for the report.</summary>
    public int KittyKeyboardPushes { get; private set; }

    /// <summary>The last value of each private mode a program set or reset.</summary>
    public IReadOnlyDictionary<int, bool> Modes => modes;

    /// <summary>Every change in order, such as <c>?9001h</c>, at most 256 kept.</summary>
    public IReadOnlyList<string> Log => log;

    public void Feed(ReadOnlySpan<byte> data)
    {
        foreach (var b in data) Step(b);
    }

    void Step(byte b)
    {
        switch (stage)
        {
            case Stage.Ground:
                if (b == 0x1b) stage = Stage.Escape;
                break;
            case Stage.Escape:
                stage = b == (byte)'[' ? Stage.Csi : Stage.Ground;
                if (b == 0x1b) stage = Stage.Escape;
                parameters.Clear();
                current = 0;
                hasDigit = false;
                break;
            case Stage.Csi:
                if (b == (byte)'?') { stage = Stage.Private; break; }
                if (b == (byte)'>') { stage = Stage.KittyPush; break; }
                stage = b == 0x1b ? Stage.Escape : Stage.Ground;
                break;
            case Stage.Private:
                if (b >= (byte)'0' && b <= (byte)'9')
                {
                    current = Math.Min(current * 10 + (b - '0'), 1_000_000);
                    hasDigit = true;
                }
                else if (b == (byte)';')
                {
                    parameters.Add(hasDigit ? current : 0);
                    current = 0;
                    hasDigit = false;
                }
                else if (b == (byte)'h' || b == (byte)'l')
                {
                    if (hasDigit) parameters.Add(current);
                    foreach (var mode in parameters) Record(mode, b == (byte)'h');
                    stage = Stage.Ground;
                }
                else
                {
                    stage = b == 0x1b ? Stage.Escape : Stage.Ground;
                }
                break;
            case Stage.KittyPush:
                // CSI > flags u: a kitty keyboard push. Counted, not decoded.
                if (b == (byte)'u') { KittyKeyboardPushes++; stage = Stage.Ground; }
                else if (!(b >= (byte)'0' && b <= (byte)'9') && b != (byte)';') stage = b == 0x1b ? Stage.Escape : Stage.Ground;
                break;
        }
    }

    void Record(int mode, bool on)
    {
        modes[mode] = on;
        if (log.Count < 256) log.Add($"?{mode}{(on ? 'h' : 'l')}");
    }
}
