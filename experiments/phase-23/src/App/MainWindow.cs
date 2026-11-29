using System.Diagnostics;
using AIDesk.Spike.App.Measure;
using AIDesk.Spike.App.Sessions;
using AIDesk.Spike.App.Views;
using AIDesk.Spike.Core.Design;
using Microsoft.UI;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Text;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Windows.UI;

namespace AIDesk.Spike.App;

/// <summary>
/// The spike window, built in code (no bindings at all, so nothing for
/// reflection): our own top bar in place of the system title bar, with the
/// window buttons inside it; a sidebar island with the sessions; a terminal
/// island. Colours and sizes come from tokens.json, in the light and the dark
/// theme, following the system theme without a restart (step 23.5).
/// </summary>
internal sealed partial class MainWindow : Window
{
    readonly SpikeOptions options;
    readonly Tokens tokens;
    readonly Grid root = new();
    readonly Grid topBar = new();
    readonly Grid dragRegion = new();
    readonly TextBlock title = new();
    readonly TextBlock status = new();
    readonly Border sidebar = new();
    readonly StackPanel sessionList = new() { Spacing = 2 };
    readonly Border terminalIsland = new();
    readonly DispatcherQueue dispatcher;
    int refreshScheduled;

    internal SessionManager? Manager { get; private set; }
    internal TerminalView? Terminal { get; private set; }
    internal DateTime? FirstFrameAt { get; private set; }
    internal DateTime? LoadedAt { get; private set; }
    internal bool Dark => root.ActualTheme == ElementTheme.Dark;
    internal event Action? FirstFrame;

    public MainWindow(SpikeOptions options)
    {
        this.options = options;
        dispatcher = DispatcherQueue.GetForCurrentThread();
        tokens = Tokens.Parse(File.ReadAllBytes(Path.Combine(AppContext.BaseDirectory, "tokens.json")));
        Title = "AIDesk spike";
        AppWindow.Resize(new Windows.Graphics.SizeInt32(1280, 800));

        // Our own top bar: the content reaches the top edge, the caption
        // buttons stay Windows' own and sit inside the bar.
        ExtendsContentIntoTitleBar = true;
        AppWindow.TitleBar.PreferredHeightOption = TitleBarHeightOption.Standard;

        BuildLayout();
        Content = root;
        SetTitleBar(dragRegion);
        if (options.Theme is "light") root.RequestedTheme = ElementTheme.Light;
        if (options.Theme is "dark") root.RequestedTheme = ElementTheme.Dark;
        root.ActualThemeChanged += (_, _) => ApplyTheme();
        root.Loaded += (_, _) =>
        {
            LoadedAt = DateTime.UtcNow;
            ApplyTheme();
            Microsoft.UI.Xaml.Media.CompositionTarget.Rendering += OnFirstRendering;
        };
        Closed += (_, _) => Manager?.Dispose();

        if (options.Measure is not null)
        {
            _ = new MeasureRunner(this, options).Run();
        }
        else
        {
            StartManager();
        }
    }

    void OnFirstRendering(object? sender, object e)
    {
        Microsoft.UI.Xaml.Media.CompositionTarget.Rendering -= OnFirstRendering;
        FirstFrameAt = DateTime.UtcNow;
        FirstFrame?.Invoke();
    }

    internal SessionManager StartManager()
    {
        if (Manager is not null) return Manager;
        Manager = new SessionManager(options.Source, options.CliFolder);
        Manager.UseTerm(options.Term);
        Manager.Changed += ScheduleRefresh;
        Terminal = new TerminalView(TerminalFont(), 12 /* tokens.json: type group Monospace, style "terminal" */);
        Terminal.FocusNote += note => status.Text = note;
        terminalIsland.Child = Terminal;
        ApplyTheme();
        Refresh();
        return Manager;
    }

    /// <summary>
    /// The first installed family of the list. DirectWrite takes one family
    /// name, not a CSS list: "Cascadia Mono, Consolas" matched no font and fell
    /// back to a proportional one (the look check of 23.8 on the Surface).
    /// The Mac uses SF Mono; Cascadia Mono is installed only as Windows
    /// Terminal's private copy on the Surface (23.5), so this is Consolas there.
    /// </summary>
    internal static string TerminalFont()
    {
        string[] wanted = ["Cascadia Mono", "Consolas"];
        try
        {
            var installed = new HashSet<string>(Microsoft.Graphics.Canvas.Text.CanvasTextFormat.GetSystemFontFamilies(), StringComparer.OrdinalIgnoreCase);
            foreach (var family in wanted) if (installed.Contains(family)) return family;
        }
        catch (Exception)
        {
            // Under AOT or on an odd system: Consolas ships with every Windows.
        }
        return "Consolas";
    }

    void BuildLayout()
    {
        var topHeight = tokens.Size("top-bar-height", 40);
        var gap = tokens.Size("island-gap", 6);
        var radius = tokens.Size("island-radius", 10);

        root.RowDefinitions.Add(new RowDefinition { Height = new GridLength(topHeight) });
        root.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });

        // Top bar: [title + status] [buttons] [drag region] [room for the caption buttons].
        // The title column shrinks first and the status is cut with an ellipsis,
        // so in a narrow window the buttons never slide under the caption
        // buttons (the user's check on build 15).
        topBar.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star), MaxWidth = 560 });
        topBar.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        topBar.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star), MinWidth = 24 });
        topBar.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(140) });
        var titleStack = new Grid { ColumnSpacing = 10, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(14, 0, 14, 0) };
        titleStack.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        titleStack.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        title.Text = "AIDesk spike";
        title.FontWeight = FontWeights.SemiBold;
        title.FontSize = 13;
        status.FontSize = 12;
        status.TextTrimming = TextTrimming.CharacterEllipsis;
        status.TextWrapping = TextWrapping.NoWrap;
        Grid.SetColumn(status, 1);
        titleStack.Children.Add(title);
        titleStack.Children.Add(status);
        topBar.Children.Add(titleStack);

        var buttons = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6, VerticalAlignment = VerticalAlignment.Center };
        Grid.SetColumn(buttons, 1);
        var newButton = new Button { Content = "New session", FontSize = 12, Padding = new Thickness(10, 3, 10, 4) };
        newButton.Click += (_, _) => ShowNewMenu(newButton);
        var closeButton = new Button { Content = "Close session", FontSize = 12, Padding = new Thickness(10, 3, 10, 4) };
        closeButton.Click += (_, _) => CloseActive();
        var themeButton = new Button { Content = "Theme", FontSize = 12, Padding = new Thickness(10, 3, 10, 4) };
        themeButton.Click += (_, _) => CycleTheme(themeButton);
        buttons.Children.Add(newButton);
        buttons.Children.Add(closeButton);
        buttons.Children.Add(themeButton);
        topBar.Children.Add(buttons);

        Grid.SetColumn(dragRegion, 2);
        dragRegion.Background = new SolidColorBrush(Colors.Transparent);
        topBar.Children.Add(dragRegion);
        root.Children.Add(topBar);

        // The two islands.
        var body = new Grid { Margin = new Thickness(gap, 0, gap, gap), ColumnSpacing = gap };
        Grid.SetRow(body, 1);
        body.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(tokens.Size("sidebar-width", 240)) });
        body.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        sidebar.CornerRadius = new CornerRadius(radius);
        sidebar.Padding = new Thickness(6);
        sidebar.Child = new ScrollViewer { Content = sessionList };
        terminalIsland.CornerRadius = new CornerRadius(radius);
        terminalIsland.Padding = new Thickness(4);
        Grid.SetColumn(terminalIsland, 1);
        body.Children.Add(sidebar);
        body.Children.Add(terminalIsland);
        root.Children.Add(body);
    }

    internal void ApplyTheme()
    {
        var dark = Dark;
        Brush B(string name) => new SolidColorBrush(ToColor(tokens.Color(name, dark)));
        root.Background = B("window-background");
        topBar.Background = B("window-background");
        sidebar.Background = B("island-background");
        terminalIsland.Background = B("terminal-background");
        title.Foreground = B("text-primary");
        status.Foreground = B("text-secondary");
        var bar = AppWindow.TitleBar;
        bar.ButtonBackgroundColor = Colors.Transparent;
        bar.ButtonInactiveBackgroundColor = Colors.Transparent;
        bar.ButtonForegroundColor = ToColor(tokens.Color("text-primary", dark));
        bar.ButtonHoverBackgroundColor = ToColor(tokens.Color("hover-background", dark));
        bar.ButtonPressedBackgroundColor = ToColor(tokens.Color("pressed-background", dark));
        bar.ButtonInactiveForegroundColor = ToColor(tokens.Color("text-disabled", dark));
        Terminal?.SetTheme(tokens.Color("terminal-foreground", dark), tokens.Color("terminal-background", dark),
            tokens.Color("terminal-cursor", dark), tokens.Color("terminal-selection", dark));
        Refresh();
    }

    void CycleTheme(Button button)
    {
        root.RequestedTheme = root.RequestedTheme switch
        {
            ElementTheme.Default => ElementTheme.Light,
            ElementTheme.Light => ElementTheme.Dark,
            _ => ElementTheme.Default,
        };
        button.Content = root.RequestedTheme switch
        {
            ElementTheme.Light => "Theme: light",
            ElementTheme.Dark => "Theme: dark",
            _ => "Theme: system",
        };
    }

    void ShowNewMenu(Button anchor)
    {
        var manager = StartManager();
        var menu = new MenuFlyout();
        foreach (var profile in manager.Profiles)
        {
            var item = new MenuFlyoutItem { Text = profile.Title };
            item.Click += async (_, _) => await OpenAsync(profile);
            menu.Items.Add(item);
        }
        menu.ShowAt(anchor);
    }

    /// <summary>The user's path: the session starts off the UI thread.</summary>
    async Task OpenAsync(LaunchProfile profile)
    {
        var manager = StartManager();
        try
        {
            var session = await manager.StartAsync(profile);
            Terminal!.Attach(session);
            Refresh();
            Terminal.FocusSoon();
        }
        catch (Exception exception)
        {
            status.Text = $"{profile.Title}: {exception.Message}";
        }
    }

    internal ConPtySession Open(LaunchProfile profile)
    {
        var manager = StartManager();
        var session = manager.Start(profile);
        Terminal!.Attach(session);
        Refresh();
        Terminal.FocusSoon();
        return session;
    }

    void CloseActive()
    {
        if (Manager is null || Terminal?.Session is not { } session) return;
        Terminal.Detach();
        _ = Manager.CloseAsync(session);
        if (Manager.Sessions.Count > 0) Terminal.Attach(Manager.Sessions[^1]);
        Refresh();
    }

    void ScheduleRefresh()
    {
        if (Interlocked.Exchange(ref refreshScheduled, 1) == 1) return;
        dispatcher.TryEnqueue(DispatcherQueuePriority.Low, () =>
        {
            Interlocked.Exchange(ref refreshScheduled, 0);
            Refresh();
        });
    }

    /// <summary>The session list; cheap enough for a spike to rebuild.</summary>
    internal void Refresh()
    {
        if (Manager is null)
        {
            status.Text = "no sessions";
            return;
        }
        var dark = Dark;
        status.Text = $"{Manager.Sessions.Count} sessions · ConPTY {Manager.Source.ToString().ToLowerInvariant()} · events {Manager.Events.Count}";
        if (options.Measure is not null) return;
        sessionList.Children.Clear();
        foreach (var session in Manager.Sessions)
        {
            var active = Terminal?.Session == session;
            Manager.Status.TryGetValue(session.SessionId, out var observation);
            var state = session.HasExited ? $"exited {session.ExitCode}" : observation is null ? "running" : $"{observation.State} {observation.Detail}".Replace(" None", "");
            var row = new Button
            {
                HorizontalAlignment = HorizontalAlignment.Stretch,
                HorizontalContentAlignment = HorizontalAlignment.Left,
                Background = new SolidColorBrush(active ? ToColor(tokens.Color("selection-active", dark)) : Colors.Transparent),
                BorderThickness = new Thickness(0),
                Padding = new Thickness(8, 4, 8, 5),
                Content = new StackPanel
                {
                    Spacing = 2,
                    Children =
                    {
                        new TextBlock { Text = session.Spec.Title, FontSize = 13, Foreground = new SolidColorBrush(ToColor(tokens.Color("text-primary", dark))) },
                        new TextBlock { Text = $"PID {session.Pid} · {state}", FontSize = 11, Foreground = new SolidColorBrush(ToColor(tokens.Color("text-secondary", dark))) },
                    },
                },
            };
            row.Click += (_, _) =>
            {
                Terminal?.Attach(session);
                Refresh();
                Terminal?.FocusSoon();
            };
            sessionList.Children.Add(row);
        }
    }

    static Color ToColor(uint argb) => Color.FromArgb((byte)(argb >> 24), (byte)(argb >> 16), (byte)(argb >> 8), (byte)argb);

    internal static string Stamp() => DateTime.Now.ToString("yyyyMMdd-HHmmss");

    internal static long FolderBytes(string folder) =>
        new DirectoryInfo(folder).EnumerateFiles("*", SearchOption.AllDirectories).Sum(f => f.Length);

    internal static void Log(string text) => Debug.WriteLine(text);
}
