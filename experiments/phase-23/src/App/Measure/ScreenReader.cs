using System.Diagnostics;
using System.Text;
using AIDesk.Spike.App.Sessions;
using AIDesk.Spike.Core.Vt;

namespace AIDesk.Spike.App.Measure;

/// <summary>
/// Reads a session's screen as text, for the checks of 23.9: the same render
/// state a view uses, without a view. <see cref="Release"/> gives it back, so
/// a session the check calls hidden really has no render state.
/// </summary>
internal sealed class ScreenReader(ConPtySession session)
{
    VtCell[] grid = [];
    bool[] dirty = [];

    /// <summary>Every row of the screen, a blank cell as a space, rows joined by '\n'.</summary>
    public string Text()
    {
        var terminal = session.Terminal;
        lock (terminal.Gate)
        {
            var cols = terminal.Cols;
            var rows = terminal.Rows;
            if (!terminal.HasRenderState || grid.Length != cols * rows)
            {
                // A new render state is all dirty: the first snapshot copies every row.
                grid = new VtCell[cols * rows];
                dirty = new bool[rows];
                terminal.DetachRender();
                terminal.AttachRender();
            }
            terminal.Snapshot(grid, dirty, out _, out _);
            var builder = new StringBuilder(cols * rows + rows);
            for (var y = 0; y < rows; y++)
            {
                for (var x = 0; x < cols; x++)
                {
                    var text = grid[y * cols + x].Text;
                    builder.Append(string.IsNullOrEmpty(text) ? " " : text);
                }
                builder.Append('\n');
            }
            return builder.ToString();
        }
    }

    public void Release()
    {
        lock (session.Terminal.Gate) session.Terminal.DetachRender();
        grid = [];
    }

    /// <summary>The text without any white space: a wide character's spacer and the wrap of a line do not matter.</summary>
    public static string Squeeze(string text)
    {
        var builder = new StringBuilder(text.Length);
        foreach (var c in text) if (!char.IsWhiteSpace(c)) builder.Append(c);
        return builder.ToString();
    }

    public static int Count(string haystack, string needle)
    {
        var count = 0;
        for (var i = haystack.IndexOf(needle, StringComparison.Ordinal); i >= 0; i = haystack.IndexOf(needle, i + needle.Length, StringComparison.Ordinal)) count++;
        return count;
    }

    /// <summary>Polls the screen until <paramref name="test"/> holds on its squeezed text; the time it took, or null.</summary>
    public async Task<double?> WaitFor(Func<string, bool> test, TimeSpan timeout)
    {
        var clock = Stopwatch.StartNew();
        while (clock.Elapsed < timeout)
        {
            if (test(Squeeze(Text()))) return clock.Elapsed.TotalMilliseconds;
            await Task.Delay(50);
        }
        return null;
    }

    /// <summary>The last non-empty rows, for a failed check; a user folder in a prompt is cut.</summary>
    public string Tail(int count = 3)
    {
        var rows = Text().Split('\n').Select(r => r.TrimEnd()).Where(r => r.Length > 0).TakeLast(count);
        var tail = string.Join(" | ", rows);
        tail = System.Text.RegularExpressions.Regex.Replace(tail, @"(?i)(C:\\Users\\|/c/Users/)[^\\/ >]*", "$1…");
        return System.Text.RegularExpressions.Regex.Replace(tail, @"\S+@\S+ (MINGW64|MSYS)", "…@… $1");
    }
}
