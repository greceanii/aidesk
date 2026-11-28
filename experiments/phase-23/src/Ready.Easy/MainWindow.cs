using EasyWindowsTerminalControl;
using Microsoft.UI.Xaml;

namespace AIDesk.Spike.Ready;

/// <summary>
/// EasyTerminalControl with its own TermPTY. The control exposes no signal
/// events, so the signals are counted on the raw output the TermPTY hands to
/// the screen (InterceptOutputToUITerminal): what the app could see if it
/// parsed the stream itself. A sequence split across two reads is missed.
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

    void Sniff(ref Span<char> text)
    {
        ReadOnlySpan<char> span = text;
        Interlocked.Add(ref OutputChars, span.Length);
        Titles += Count(span, "\x1b]0;") + Count(span, "\x1b]2;");
        Notifications += Count(span, "\x1b]9;") - Count(span, "\x1b]9;4;") - Count(span, "\x1b]9;9;") + Count(span, "\x1b]99;") + Count(span, "\x1b]777;");
        Progress += Count(span, "\x1b]9;4;");
        CurrentDirectory += Count(span, "\x1b]7;") + Count(span, "\x1b]9;9;");
        // A BEL that does not end an OSC; the state carries over between reads.
        for (var i = 0; i < span.Length; i++)
        {
            if (span[i] == '\x1b' && i + 1 < span.Length && span[i + 1] == ']') inOsc = true;
            else if (span[i] == '\x1b' && i + 1 < span.Length && span[i + 1] == '\\') inOsc = false;
            else if (span[i] == '\a' && inOsc) inOsc = false;
            else if (span[i] == '\a') Bells++;
        }
    }

    bool inOsc;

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

    protected override string SessionState() =>
        term is null ? "none" : $"started={term.TermProcIsStarted}";

    protected override void Shutdown()
    {
        try { term?.CloseStdinToApp(); } catch { }
        try { term?.StopExternalTermOnly(); } catch { }
    }
}
