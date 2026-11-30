using AIDesk.Spike.App.Sessions;
using Microsoft.UI.Xaml;

namespace AIDesk.Spike.App;

/// <summary>
/// Command line:
/// <code>
/// AIDeskSpike.exe [--conpty builtin|package] [--measure &lt;profile&gt;] [--seconds N]
/// </code>
/// Without <c>--measure</c> it is the interactive spike for the manual checks.
/// The profiles are listed in <see cref="MeasureRunner"/>.
/// </summary>
public partial class App : Application
{
    MainWindow? window;

    public App()
    {
        InitializeComponent();
        // A managed exception in a XAML callback ends the process as a stowed
        // exception (0xc000027b) whose WER report has no managed stack; write it
        // first, next to the exe. Not handled: the crash stays a crash.
        UnhandledException += (_, e) => Crash.Write("xaml", e.Exception, e.Message);
        AppDomain.CurrentDomain.UnhandledException += (_, e) => Crash.Write("domain", e.ExceptionObject as Exception, null);
        TaskScheduler.UnobservedTaskException += (_, e) => Crash.Write("task", e.Exception, null);
    }

    /// <summary>
    /// The command line; with none, the one-shot <c>launch-check.txt</c> next
    /// to the exe (23.14): a start from Explorer or the Run dialog passes no
    /// arguments, so <c>launch.cmd</c> leaves them there and the app takes them
    /// once and deletes the file. Only <c>--measure launch</c> is accepted from it.
    /// </summary>
    static string[] Arguments()
    {
        var given = Environment.GetCommandLineArgs().Skip(1).ToArray();
        if (given.Length > 0) return given;
        var file = Path.Combine(AppContext.BaseDirectory, "launch-check.txt");
        try
        {
            if (!File.Exists(file)) return given;
            var line = File.ReadLines(file).FirstOrDefault() ?? "";
            File.Delete(file);
            var words = line.Split(' ', StringSplitOptions.RemoveEmptyEntries);
            return words.Length >= 2 && words[0] == "--measure" && words[1] == "launch" ? words : given;
        }
        catch (IOException)
        {
            return given;
        }
    }

    protected override void OnLaunched(LaunchActivatedEventArgs args)
    {
        var options = SpikeOptions.Parse(Arguments());
        Views.TerminalView.Mode = options.Render;
        Views.TerminalView.FrameIntervalMs = Math.Max(1, 1000 / Math.Clamp(options.Fps, 1, 240));
        window = new MainWindow(options);
        window.Activate();
    }
}

internal sealed record SpikeOptions(ConPtySource Source, string? Measure, int Seconds, int Sessions, string? Theme, string? Profiles = null, int Cycles = 100,
    Views.TerminalView.RenderMode Render = Views.TerminalView.RenderMode.Direct, int Fps = 60,
    string? CliFolder = null, bool VtKeys = false, string? Term = null, string? Provider = null, bool Paid = false, string? Tag = null)
{
    public static SpikeOptions Parse(string[] args)
    {
        var source = ConPtySource.Builtin;
        string? measure = null, theme = null, profiles = null, cliFolder = null, term = null, provider = null, tag = null;
        var vtKeys = false;
        var paid = false;
        int seconds = 60, sessions = 30, cycles = 100, fps = 60;
        var render = Views.TerminalView.RenderMode.Direct;
        for (var i = 0; i < args.Length; i++)
        {
            var next = i + 1 < args.Length ? args[i + 1] : "";
            switch (args[i])
            {
                case "--conpty": source = next == "package" ? ConPtySource.Package : ConPtySource.Builtin; i++; break;
                case "--measure": measure = next; i++; break;
                case "--seconds": seconds = int.TryParse(next, out var s) ? s : seconds; i++; break;
                case "--sessions": sessions = int.TryParse(next, out var n) ? n : sessions; i++; break;
                case "--theme": theme = next; i++; break;
                case "--profiles": profiles = next; i++; break;
                case "--cycles": cycles = int.TryParse(next, out var c) ? c : cycles; i++; break;
                case "--fps": fps = int.TryParse(next, out var f) ? f : fps; i++; break;
                // Where Claude Code and Codex start: a folder they already trust (23.10, the user's choice).
                case "--cli-folder": cliFolder = next; i++; break;
                // The keys check without win32-input-mode: what plain VT input loses.
                case "--keys": vtKeys = next == "vt"; i++; break;
                // "clean" (default): no TERM / TERM_PROGRAM / WT_SESSION of the terminal the spike was
                // started from; "inherit": keep them; "mac": TERM, COLORTERM, TERM_PROGRAM as on the Mac.
                case "--term": term = next; i++; break;
                // --measure cli (23.12): one provider only, and the one short prompt each (only after the user's yes).
                case "--provider": provider = next; i++; break;
                case "--paid": paid = true; break;
                // --measure launch (23.14): how the app was started (explorer, run, startmenu, zip, terminal), letters only.
                case "--tag": tag = next.All(char.IsAsciiLetter) && next.Length is > 0 and <= 16 ? next : null; i++; break;
                case "--render":
                    render = next switch
                    {
                        "rows" => Views.TerminalView.RenderMode.Rows,
                        "bitmaps" => Views.TerminalView.RenderMode.RowBitmaps,
                        _ => Views.TerminalView.RenderMode.Direct,
                    };
                    i++;
                    break;
            }
        }
        return new SpikeOptions(source, measure, seconds, sessions, theme, profiles, cycles, render, fps, cliFolder, vtKeys, term, provider, paid, tag);
    }
}

internal static class Crash
{
    public static void Write(string source, Exception? exception, string? message)
    {
        try
        {
            var path = Path.Combine(AppContext.BaseDirectory, $"crash-{MainWindow.Stamp()}.txt");
            File.AppendAllText(path,
                $"source = {source}\ntime = {DateTime.Now:O}\naot = {!System.Runtime.CompilerServices.RuntimeFeature.IsDynamicCodeSupported}\n" +
                $"args = {string.Join(' ', Environment.GetCommandLineArgs().Skip(1))}\nmessage = {message}\n{exception}\n\n");
        }
        catch
        {
        }
    }
}
