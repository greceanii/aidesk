using EasyWindowsTerminalControl;
using Microsoft.UI.Xaml;

namespace AIDesk.Spike.Ready;

/// <summary>
/// EasyTerminalControl with its own TermPTY. The control exposes no signal
/// events (event_* stay -1); the raw output the TermPTY hands to the screen
/// (InterceptOutputToUITerminal) goes to the shared OSC/BEL scan.
/// </summary>
internal sealed partial class MainWindow(string[] args) : ProbeWindow("easy", args)
{
    EasyTerminalControl? control;
    TermPTY? term;

    protected override FrameworkElement CreateTerminal(string commandLine)
    {
        control = new EasyTerminalControl { StartupCommandLine = commandLine, Win32InputMode = true };
        term = control.ConPTYTerm;
        term.InterceptOutputToUITerminal = Sniff;
        return control;
    }

    void Sniff(ref Span<char> text) => CountRaw(text);

    protected override string SessionState() =>
        term is null ? "none" : $"started={term.TermProcIsStarted}";

    protected override void Shutdown()
    {
        try { term?.CloseStdinToApp(); } catch { }
        try { term?.StopExternalTermOnly(); } catch { }
    }
}
