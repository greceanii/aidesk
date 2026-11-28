using Microsoft.UI.Xaml;

namespace AIDesk.Spike.Ready;

/// <summary>The 23.7 probe: <c>Ready*.exe [--fixture path] [--exit]</c>.</summary>
public partial class App : Application
{
    Window? window;

    public App()
    {
        InitializeComponent();
    }

    protected override void OnLaunched(LaunchActivatedEventArgs args)
    {
        window = new MainWindow(Environment.GetCommandLineArgs().Skip(1).ToArray());
        window.Activate();
    }
}
