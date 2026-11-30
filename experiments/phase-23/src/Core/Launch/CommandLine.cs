using System.Text;

namespace AIDesk.Spike.Core.Launch;

/// <summary>
/// A Windows command line from separate arguments, quoted the way the C
/// runtime, Rust and Node split it again (CommandLineToArgvW rules). Only for
/// a program started directly: cmd.exe has rules of its own, which is why the
/// spike starts claude.exe and node.exe codex.js, never the npm .cmd shims (23.12).
/// </summary>
public static class CommandLine
{
    public static string Quote(string argument)
    {
        if (argument.Length > 0 && argument.IndexOfAny([' ', '\t', '\n', '\v', '"']) < 0) return argument;
        var builder = new StringBuilder(argument.Length + 2).Append('"');
        var backslashes = 0;
        foreach (var c in argument)
        {
            if (c == '\\') { backslashes++; continue; }
            if (c == '"') builder.Append('\\', 2 * backslashes + 1).Append('"');
            else builder.Append('\\', backslashes).Append(c);
            backslashes = 0;
        }
        // Backslashes before the closing quote are doubled, or they would escape it.
        return builder.Append('\\', 2 * backslashes).Append('"').ToString();
    }

    public static string Join(IEnumerable<string> arguments) => string.Join(" ", arguments.Select(Quote));
}
