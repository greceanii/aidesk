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
    }

    protected override void OnLaunched(LaunchActivatedEventArgs args)
    {
        var options = SpikeOptions.Parse(Environment.GetCommandLineArgs().Skip(1).ToArray());
        window = new MainWindow(options);
        window.Activate();
    }
}

internal sealed record SpikeOptions(ConPtySource Source, string? Measure, int Seconds, int Sessions, string? Theme)
{
    public static SpikeOptions Parse(string[] args)
    {
        var source = ConPtySource.Builtin;
        string? measure = null, theme = null;
        int seconds = 60, sessions = 30;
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
            }
        }
        return new SpikeOptions(source, measure, seconds, sessions, theme);
    }
}
