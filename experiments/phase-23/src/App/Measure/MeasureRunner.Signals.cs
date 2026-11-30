using System.Diagnostics;
using System.Text;
using AIDesk.Spike.App.Sessions;
using AIDesk.Spike.Core.Input;

namespace AIDesk.Spike.App.Measure;

internal sealed partial class MeasureRunner
{
    /// <summary>
    /// Step 23.11: which terminal signals get through ConPTY and which of them
    /// libghostty-vt exposes. Each session is looked at twice: the raw output
    /// ConPTY hands the app (OSC numbers and lone BELs, <see cref="ConPtySession.Osc"/>)
    /// and the engine's callbacks (<see cref="ConPtySession.SignalLog"/>). The
    /// fixture sends every signal of the list; the shells and, with
    /// --cli-folder, the CLIs at their start screen show what real programs
    /// send without a task. Titles are shown with the user's name taken out;
    /// notification texts and commands only as lengths.
    /// </summary>
    async Task Signals()
    {
        var manager = window.StartManager();
        var failed = 0;

        // 1. The fixture: every signal of 23.11, 300 ms apart.
        var profile = manager.Profile("fixture-signals");
        var session = manager.Start(profile with { Command = profile.Command + " 300" });
        var screen = new ScreenReader(session);
        try
        {
            var done = await screen.WaitFor(text => text.Contains("signalsdone"), TimeSpan.FromSeconds(20));
            report.Add("fixture_signals_done", done is null ? "FAIL: " + screen.Tail(3) : $"pass {done.Value:0} ms");
            if (done is null) failed++;
            await Task.Delay(300);
            var raw = session.Osc.Seen;
            foreach (var key in new[] { "0", "2", "9;text", "99", "777;notify", "7", "9;9", "133;A", "133;B", "133;C", "133;D", "9;4", "7501" })
            {
                report.Add($"raw_osc_{key}", raw.TryGetValue(key, out var entry) ? $"{entry.Count} ({entry.Terminator})" : "DROPPED");
            }
            var extra = raw.Keys.Except(["0", "2", "9;text", "99", "777;notify", "7", "9;9", "133;A", "133;B", "133;C", "133;D", "9;4", "7501"]).ToArray();
            report.Add("raw_osc_other", extra.Length == 0 ? "none" : string.Join(" ", extra.Select(k => $"{k}x{raw[k].Count}")));
            report.Add("raw_bel", session.Osc.Bells);
            string title, pwd;
            lock (session.Terminal.Gate)
            {
                title = session.Terminal.Title;
                pwd = session.Terminal.Pwd;
            }
            report.Add("engine_title", $"\"{title}\"");
            report.Add("engine_pwd", $"\"{pwd}\"");
            report.Add("engine_signals", Summary(session));
        }
        finally
        {
            screen.Release();
            report.Add("fixture_closed", (await CloseTree(manager, session)).Text);
        }

        // 2. The shells at their prompt, one command each.
        foreach (var shell in Shells23())
        {
            var id = shell.Id;
            if (shell.Missing is not null) { report.Add($"{id}_signals", "skipped: " + shell.Missing); continue; }
            var started = manager.Start(manager.Profile(id));
            try
            {
                await Quiet(started, TimeSpan.FromMilliseconds(700), TimeSpan.FromSeconds(30));
                started.Write(shell.Echo("aidesk-signals") + "\r");
                await Quiet(started, TimeSpan.FromMilliseconds(700), TimeSpan.FromSeconds(10));
                Signals(id, started);
                if (id == "gitbash") await GitBashEcho(started);
            }
            finally
            {
                report.Add($"{id}_closed", (await CloseTree(manager, started)).Text);
            }
        }

        // 3. The CLIs at their start screen, without a task (only with --cli-folder).
        if (options.CliFolder is { } folder && Directory.Exists(folder))
        {
            var before = ConfigHashes();
            foreach (var id in new[] { "claude", "codex" })
            {
                if (LaunchProfiles.Find(id) is null) { report.Add($"{id}_signals", "skipped: not on PATH"); continue; }
                var cli = manager.Start(manager.Profile(id));
                try
                {
                    await Quiet(cli, TimeSpan.FromSeconds(3), TimeSpan.FromSeconds(40));
                    Signals(id, cli);
                    var ctrlC = Press('C', 0x2E, '\x03', CtrlKey);
                    var interrupt = cli.Modes.Win32InputMode
                        ? Win32InputEncoder.Encode(ctrlC) + Win32InputEncoder.Encode(ctrlC with { KeyDown = false })
                        : "\x03";
                    cli.Write(interrupt);
                    await Task.Delay(600);
                    cli.Write(interrupt);
                    var exit = Stopwatch.StartNew();
                    while (IsAlive(cli.Pid) && exit.Elapsed < TimeSpan.FromSeconds(8)) await Task.Delay(100);
                    // What a CLI sends as it leaves (a title reset, a bell) counts too.
                    report.Add($"{id}_signals_after_exit", Summary(cli));
                }
                finally
                {
                    report.Add($"{id}_closed", (await CloseTree(manager, cli)).Text);
                }
            }
            var after = ConfigHashes();
            foreach (var (name, hash) in before)
            {
                report.Add($"config {name}", hash == after[name] ? $"unchanged {hash}" : $"CHANGED {hash} -> {after[name]}");
            }
            report.Note("~/.claude.json is rewritten by Claude Code itself on every start; the others must stay unchanged");
        }
        else
        {
            report.Add("cli_signals", "skipped: no --cli-folder");
        }

        report.Add("checks_failed", failed);
        report.Note("raw_* is what ConPTY hands the app; engine_* what libghostty-vt reports from the same bytes. Titles without the user's name; notification texts and commands as lengths only");
        if (failed > 0) Environment.ExitCode = 2;
    }

    void Signals(string id, ConPtySession session)
    {
        var raw = session.Osc.Seen;
        report.Add($"{id}_raw_osc", raw.Count == 0 ? "none" : string.Join(" ", raw.OrderBy(p => p.Key).Select(p => $"{p.Key}x{p.Value.Count}({p.Value.Terminator})")));
        report.Add($"{id}_raw_bel", session.Osc.Bells);
        string title;
        lock (session.Terminal.Gate) title = session.Terminal.Title;
        report.Add($"{id}_title", $"\"{WithoutUser(title)}\"");
        report.Add($"{id}_engine_signals", Summary(session));
    }

    static string Summary(ConPtySession session)
    {
        var log = session.SignalLog.ToArray();
        if (log.Length == 0) return "none";
        return string.Join("; ", log.GroupBy(s => s).Select(g => g.Count() > 1 ? $"{g.Key} x{g.Count()}" : g.Key));
    }

    static string WithoutUser(string text)
    {
        var home = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        var user = Environment.UserName;
        text = text.Replace(home, "%USERPROFILE%", StringComparison.OrdinalIgnoreCase);
        if (user.Length > 0) text = text.Replace(user, "<user>", StringComparison.OrdinalIgnoreCase);
        return text.Length > 80 ? text[..80] + "…" : text;
    }

    /// <summary>Until the output has stopped for <paramref name="quiet"/>, at most <paramref name="limit"/>.</summary>
    static async Task Quiet(ConPtySession session, TimeSpan quiet, TimeSpan limit)
    {
        var clock = Stopwatch.StartNew();
        var since = Stopwatch.StartNew();
        long seen = -1;
        while (clock.Elapsed < limit)
        {
            await Task.Delay(50);
            var now = session.OutputBytes;
            if (now != seen) { seen = now; since.Restart(); }
            else if (now > 0 && since.Elapsed >= quiet) return;
        }
    }

    /// <summary>
    /// 23.10's open item: emoji on Git Bash's edit line showed on black cells
    /// until Enter. The raw bytes bash echoes for an emoji typed as the view
    /// sends Win+. text tell whether the black comes from the output.
    /// </summary>
    async Task GitBashEcho(ConPtySession session)
    {
        session.StartCapture();
        foreach (var unit in "🙂") session.Write(Win32InputEncoder.EncodeCharacter(unit));
        await Quiet(session, TimeSpan.FromMilliseconds(500), TimeSpan.FromSeconds(3));
        var bytes = session.StopCapture();
        report.Add("gitbash_emoji_echo", Escaped(bytes));
        // Leave the edit line empty: Ctrl+U (bash's kill-line).
        session.Write(Win32InputEncoder.Encode(Press('U', 0x16, '\x15', CtrlKey)) + Win32InputEncoder.Encode(Press('U', 0x16, '\x15', CtrlKey) with { KeyDown = false }));
    }

    static string Escaped(byte[] bytes)
    {
        var text = Encoding.UTF8.GetString(bytes);
        var result = new StringBuilder();
        foreach (var rune in text.EnumerateRunes())
        {
            if (result.Length > 400) { result.Append('…'); break; }
            var value = rune.Value;
            if (value == 0x1b) result.Append("\\e");
            else if (value == '\r') result.Append("\\r");
            else if (value == '\n') result.Append("\\n");
            else if (value < 0x20 || value == 0x7f) result.Append($"\\x{value:X2}");
            else if (value < 0x7f) result.Append((char)value);
            else result.Append($"<U+{value:X4}>");
        }
        return result.Length == 0 ? "nothing" : result.ToString();
    }
}
