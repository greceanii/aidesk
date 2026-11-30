using AIDesk.Spike.App.Measure;
using AIDesk.Spike.Core.Measure;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;

namespace AIDesk.Spike.Ready;

/// <summary>
/// Step 23.7 (AGENTS.md rule 5): the same check for each ready-made WinUI 3
/// terminal control. It runs <c>aidesk-fixture signals</c> in the control and:
/// <list type="number">
/// <item>measures the app with no terminal, then with one terminal on screen;</item>
/// <item>takes the control out of the window for 6 s (a session without a view)
/// and checks the program goes on and its output still arrives;</item>
/// <item>puts it back and checks the same terminal is shown again;</item>
/// <item>counts the signals two ways: the control's own events, where it has
/// them, and an OSC/BEL scan of the raw output the control hands to the
/// screen (what the app could see if it parsed the stream itself).</item>
/// </list>
/// The report goes to <c>ready-&lt;control&gt;-&lt;time&gt;.txt</c> next to the exe.
/// The window stays open for a look unless <c>--exit</c> is given.
/// </summary>
internal abstract partial class ProbeWindow : Window
{
    protected readonly Grid Host = new();
    readonly string control;
    readonly string[] args;
    readonly Report report;
    protected long OutputChars;
    // The control's own events; -1 where the control has no such event.
    protected int EventTitles = -1, EventBells = -1, EventProgress = -1;
    // The raw-output scan (CountRaw); one reader thread calls it.
    int rawTitles, rawBells, rawProgress, rawNotifications, rawCwd;
    bool inOsc;

    protected ProbeWindow(string control, string[] args)
    {
        this.control = control;
        this.args = args;
        report = new Report("ready-" + control);
        Title = "AIDesk spike, ready control: " + control;
        AppWindow.Resize(new Windows.Graphics.SizeInt32(1100, 720));
        Content = Host;
        Host.Loaded += async (_, _) => await Run();
        Closed += (_, _) => Shutdown();
    }

    /// <summary>Creates the control running <paramref name="commandLine"/>.</summary>
    protected abstract FrameworkElement CreateTerminal(string commandLine);

    /// <summary>The control's own word on the session (connection state and so on).</summary>
    protected abstract string SessionState();

    protected abstract void Shutdown();

    string FixtureCommand()
    {
        var index = Array.IndexOf(args, "--fixture");
        var fixture = index >= 0 && index + 1 < args.Length
            ? args[index + 1]
            : Path.Combine(AppContext.BaseDirectory, "aidesk-fixture.exe");
        report.Add("fixture", fixture);
        return File.Exists(fixture) ? $"\"{fixture}\" signals" : "cmd.exe /k echo aidesk-fixture.exe not found";
    }

    async Task Run()
    {
        try
        {
            report.Add("aot", (!System.Runtime.CompilerServices.RuntimeFeature.IsDynamicCodeSupported).ToString());
            await Task.Delay(2000);
            Memory("no_terminal");

            var terminal = CreateTerminal(FixtureCommand());
            Host.Children.Add(terminal);
            await Task.Delay(6000);
            Memory("one_terminal");
            Children();
            report.Add("state_attached", SessionState());

            // A session without a view.
            var before = Interlocked.Read(ref OutputChars);
            var titlesBefore = rawTitles;
            Host.Children.Remove(terminal);
            await Task.Delay(6000);
            report.Add("state_detached", SessionState());
            report.Add("output_chars_while_detached", Interlocked.Read(ref OutputChars) - before);
            report.Add("raw_titles_while_detached", rawTitles - titlesBefore);
            Memory("detached");

            Host.Children.Add(terminal);
            await Task.Delay(6000);
            report.Add("state_reattached", SessionState());
            report.Add("output_chars_total", Interlocked.Read(ref OutputChars));
            report.Add("event_titles", EventTitles);
            report.Add("event_bells", EventBells);
            report.Add("event_progress", EventProgress);
            report.Add("raw_titles", rawTitles);
            report.Add("raw_bells", rawBells);
            report.Add("raw_progress", rawProgress);
            report.Add("raw_notifications", rawNotifications);
            report.Add("raw_cwd", rawCwd);
            report.Note("event_* = -1: the control has no such event; raw_* misses a sequence split across two reads");
            report.Note("look at the window: the fixture's lines must be on screen after the reattach");
        }
        catch (Exception exception)
        {
            report.Add("error", exception.GetType().FullName + ": " + exception.Message);
            // The whole chain: Easy's XamlParseException on the Surface (23.7) gave only the top message.
            for (var inner = exception.InnerException; inner is not null; inner = inner.InnerException)
                report.Add("error_inner", inner.GetType().FullName + ": " + inner.Message);
            report.Add("error_hresult", $"0x{exception.HResult:X8}");
            foreach (var line in (exception.StackTrace ?? "").Split('\n', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries).Take(12))
                report.Add("error_stack", line);
        }
        var path = Path.Combine(AppContext.BaseDirectory, $"ready-{control}-{DateTime.Now:yyyyMMdd-HHmmss}.txt");
        File.WriteAllText(path, report.Render());
        if (args.Contains("--exit")) Close();
    }

    /// <summary>Counts OSC 0/2 titles, OSC 9/99/777 notifications, OSC 9;4 progress,
    /// OSC 7 and 9;9 working directories and lone BELs in a piece of output.</summary>
    protected void CountRaw(ReadOnlySpan<char> text)
    {
        Interlocked.Add(ref OutputChars, text.Length);
        rawTitles += Count(text, "\x1b]0;") + Count(text, "\x1b]2;");
        rawNotifications += Count(text, "\x1b]9;") - Count(text, "\x1b]9;4;") - Count(text, "\x1b]9;9;") + Count(text, "\x1b]99;") + Count(text, "\x1b]777;");
        rawProgress += Count(text, "\x1b]9;4;");
        rawCwd += Count(text, "\x1b]7;") + Count(text, "\x1b]9;9;");
        // A BEL that does not end an OSC; the state carries over between reads.
        for (var i = 0; i < text.Length; i++)
        {
            if (text[i] == '\x1b' && i + 1 < text.Length && text[i + 1] == ']') inOsc = true;
            else if (text[i] == '\x1b' && i + 1 < text.Length && text[i + 1] == '\\') inOsc = false;
            else if (text[i] == '\a' && inOsc) inOsc = false;
            else if (text[i] == '\a') rawBells++;
        }
    }

    static int Count(ReadOnlySpan<char> text, string what)
    {
        var count = 0;
        for (var index = text.IndexOf(what); index >= 0; index = text.IndexOf(what))
        {
            count++;
            text = text[(index + what.Length)..];
        }
        return count;
    }

    void Memory(string label)
    {
        var self = ProcessProbe.Self();
        report.Add($"{label}_private_ws_mb", Report.Megabytes(self.PrivateWorkingSet), "MB");
        report.Add($"{label}_private_bytes_mb", Report.Megabytes(self.PrivateBytes), "MB");
        report.Add($"{label}_working_set_mb", Report.Megabytes(self.WorkingSet), "MB");
    }

    void Children()
    {
        foreach (var child in ProcessProbe.Descendants(Environment.ProcessId))
        {
            report.Add("child", $"{child.Name} private_ws_mb={Report.Megabytes(child.PrivateWorkingSet):F1} host={ProcessProbe.IsHost(child)}");
        }
    }
}
