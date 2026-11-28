using Microsoft.Terminal.Control;
using Microsoft.Terminal.TerminalConnection;
using Microsoft.UI.Xaml;

namespace AIDesk.Spike.Ready;

/// <summary>
/// TermControl with a ConptyConnection, wired as in the package's own .NET
/// sample (TerminalSample.DotNet/MainWindow.xaml.cs, commit 15b76b6).
/// </summary>
internal sealed partial class MainWindow(string[] args) : ProbeWindow("xamltoolkit", args)
{
    readonly TerminalSettings settings = new(isDark: true);
    ConptyConnection? connection;
    TermControl? control;

    protected override FrameworkElement CreateTerminal(string commandLine)
    {
        var connectionSettings = ConptyConnection.CreateSettings(
            cmdline: commandLine,
            startingDirectory: Path.GetTempPath(),
            startingTitle: string.Empty,
            reloadEnvironmentVariables: false,
            initialEnvironment: string.Empty,
            environmentOverrides: new Dictionary<string, string>(),
            rows: 32,
            columns: 120,
            guid: Guid.NewGuid(),
            profileGuid: Guid.NewGuid());
        var window = (ulong)Microsoft.UI.Win32Interop.GetWindowFromWindowId(AppWindow.Id);
        connection = new ConptyConnection();
        connection.Initialize(connectionSettings);
        connection.ReparentWindow(window);
        connection.TerminalOutput += output => CountRaw(output);
        control = new TermControl(settings, settings, connection) { OwningHwnd = window };
        EventTitles = EventBells = EventProgress = 0;
        control.TitleChanged += (_, _) => Interlocked.Increment(ref EventTitles);
        control.WarningBell += (_, _) => Interlocked.Increment(ref EventBells);
        control.SetTaskbarProgress += (_, _) => Interlocked.Increment(ref EventProgress);
        return control;
    }

    protected override string SessionState() =>
        connection is null ? "none" : $"connection={connection.State} title={control?.Title}";

    protected override void Shutdown()
    {
        control?.Close();
        connection?.Close();
    }
}
