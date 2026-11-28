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
/// <item>counts the signals (title, BEL, progress, notifications) the app got.</item>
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
    protected int Titles, Bells, Progress, Notifications, CurrentDirectory;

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
            : Path.GetFullPath(Path.Combine(AppContext.BaseDirectory, "..", "aidesk-fixture.exe"));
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
            var titlesBefore = Titles;
            Host.Children.Remove(terminal);
            await Task.Delay(6000);
            report.Add("state_detached", SessionState());
            report.Add("output_chars_while_detached", Interlocked.Read(ref OutputChars) - before);
            report.Add("titles_while_detached", Titles - titlesBefore);
            Memory("detached");

            Host.Children.Add(terminal);
            await Task.Delay(6000);
            report.Add("state_reattached", SessionState());
            report.Add("output_chars_total", Interlocked.Read(ref OutputChars));
            report.Add("signal_titles", Titles);
            report.Add("signal_bells", Bells);
            report.Add("signal_progress", Progress);
            report.Add("signal_notifications", Notifications);
            report.Add("signal_cwd", CurrentDirectory);
            report.Note("look at the window: the fixture's lines must be on screen after the reattach");
        }
        catch (Exception exception)
        {
            report.Add("error", exception.GetType().FullName + ": " + exception.Message);
        }
        var path = Path.Combine(AppContext.BaseDirectory, $"ready-{control}-{DateTime.Now:yyyyMMdd-HHmmss}.txt");
        File.WriteAllText(path, report.Render());
        if (args.Contains("--exit")) Close();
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
