using System.Diagnostics;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using AIDesk.Spike.App.Sessions;
using AIDesk.Spike.Core.Hooks;
using AIDesk.Spike.Core.Input;
using AIDesk.Spike.Core.Measure;

namespace AIDesk.Spike.App.Measure;

internal sealed partial class MeasureRunner
{
    /// <summary>The one short task per provider of 23.12 (the user's "yes" first, then <c>--paid</c>).</summary>
    const string CliPrompt = "Reply with the single word ok and nothing else. Do not use any tools.";

    /// <summary>
    /// Step 23.12: the installed Claude Code and Codex in the spike's fixture
    /// folder (<c>%TEMP%\aidesk-spike\fixture</c>) with per-launch hooks only.
    /// Each hook event is sent in several forms side by side, each naming
    /// itself (<c>form=…</c>), so one launch shows which forms Windows runs.
    /// Without <c>--paid</c> only the start screens (no model request); with
    /// it one short prompt per provider, then a resume of that conversation.
    /// The global CLI files are compared before and after, by file, by
    /// config.toml section and by .claude.json key: names only, never values.
    /// </summary>
    async Task Cli()
    {
        var manager = window.StartManager();
        var folder = manager.WorkFolder;
        report.Add("cli_folder", $"\"{WithoutUser(folder)}\"");
        report.Add("paid", options.Paid ? "yes: one short prompt per provider" : "no: start screens only, no model request");
        // No self-update from a spike launch: the spike must not install anything
        // (Claude Code's own variable, for these launches only; Codex gets -c below).
        manager.ExtraEnvironment["DISABLE_AUTOUPDATER"] = "1";
        var inherited = SessionManager.InheritedAgentVariables();
        report.Add("inherited_agent_variables_removed", inherited.Count == 0 ? "none" : string.Join(" ", inherited));
        if (inherited.Any(n => !manager.ExtraEnvironment.TryGetValue(n, out var v) || v.Length > 0))
            report.Add("inherited_agent_variables", "FAILED: not all removed");
        var before = ConfigDetail();
        // The user has no hooks of their own on the Surface (no "hooks" in
        // settings.json, no hooks.json), so the merge is seen against project
        // hooks in the fixture folder instead, on the free run only.
        var projectFiles = options.Paid ? [] : ProjectHooks(folder);
        string[] providers = options.Provider is { } only ? [only] : ["claude", "codex"];
        foreach (var provider in providers)
        {
            try
            {
                if (provider == "claude") await ClaudeCli(manager, folder);
                else if (provider == "codex") await CodexCli(manager, folder);
                else report.Add(provider, "unknown provider");
            }
            catch (Exception exception)
            {
                report.Add($"{provider}_error", exception.GetType().Name + ": " + WithoutUser(exception.Message));
            }
        }
        foreach (var file in projectFiles)
        {
            try { File.Delete(file); } catch (IOException) { }
            // The folder too, when the spike made it and nothing else is in it.
            try { Directory.Delete(Path.GetDirectoryName(file)!, recursive: false); } catch (IOException) { }
        }
        if (projectFiles.Count > 0) report.Note("merge: a project hook in the fixture folder (form=project; Claude .claude\\settings.json SessionStart and SessionEnd, Codex .codex\\hooks.json SessionEnd) next to the per-launch ones, removed afterwards; the app gives trust only to its own Codex hooks");
        ReportConfig(before, ConfigDetail());
        report.Note("hook forms: claude exec = command + args (no shell), bash = shell form through Git Bash, powershell = \"shell\": \"powershell\"; codex path = the hook's quoted path (cmd or bash would run it, PowerShell not), pwshpath = & \"<hook>\", psDesktop/psCore = & $env:AIDESK_HOOK naming the PowerShell edition, windows = command_windows & \"<hook>\" (its command is POSIX, posix if that ran)");
        report.Note("events are counted per launch (its AIDESK_SESSION_ID and AIDESK_RUN_ID); latency = the hook process's start to the app's receipt");
    }

    /// <summary>Project-level hooks in the fixture folder, each naming itself form=project; the files written.</summary>
    static List<string> ProjectHooks(string folder)
    {
        var hook = Path.Combine(AppContext.BaseDirectory, "aidesk-hook.exe");
        var written = new List<string>();
        var claude = Path.Combine(folder, ".claude", "settings.json");
        var codex = Path.Combine(folder, ".codex", "hooks.json");
        if (File.Exists(claude) || File.Exists(codex)) return written;
        string Exec(string name) => $"{{\"type\":\"command\",\"command\":\"{JsonEncodedText.Encode(hook)}\",\"args\":[\"claude\",\"{name}\",\"form=project\"],\"timeout\":5}}";
        Directory.CreateDirectory(Path.GetDirectoryName(claude)!);
        File.WriteAllText(claude, $"{{\"hooks\":{{\"SessionStart\":[{{\"hooks\":[{Exec("SessionStart")}]}}],\"SessionEnd\":[{{\"hooks\":[{Exec("SessionEnd")}]}}]}}}}");
        written.Add(claude);
        Directory.CreateDirectory(Path.GetDirectoryName(codex)!);
        var command = "\"" + JsonEncodedText.Encode($"& \"{hook}\" codex SessionEnd form=project") + "\"";
        File.WriteAllText(codex, $"{{\"hooks\":{{\"SessionEnd\":[{{\"hooks\":[{{\"type\":\"command\",\"command\":{command},\"timeout\":3}}]}}]}}}}");
        written.Add(codex);
        return written;
    }

    // ---------------- Claude Code ----------------

    async Task ClaudeCli(SessionManager manager, string folder)
    {
        var claude = CliResolver.Claude();
        if (claude is null) { report.Add("claude", "skipped: claude.exe not found behind the npm shim"); return; }
        report.Add("claude_program", $"{WithoutUser(claude.Program)} ({claude.How})");
        var hook = Path.Combine(AppContext.BaseDirectory, "aidesk-hook.exe");
        var profile = manager.Profile("claude");

        // 1. --settings as inline JSON on the command line (exec form only), start screen only.
        var inline = manager.Start(profile with { Command = claude.Line(["--session-id", "{session}", "--settings", ClaudeHooks(hook, allForms: false)]) });
        try
        {
            if (await ClaudeStart(manager, inline, "claude_inline") is false) return;
            report.Add("claude_inline_exit", await Leave(inline));
        }
        finally
        {
            report.Add("claude_inline_closed", (await CloseTree(manager, inline)).Text);
        }

        // 2. --settings as a per-launch file with every form; the prompt with --paid.
        var settings = Path.Combine(folder, ".aidesk", $"claude-settings-{Guid.NewGuid():N}.json");
        Directory.CreateDirectory(Path.GetDirectoryName(settings)!);
        File.WriteAllText(settings, ClaudeHooks(hook, allForms: true));
        var session = manager.Start(profile with { Command = claude.Line(["--session-id", "{session}", "--settings", settings]) });
        var sessionId = session.SessionId.ToString("D");
        var asked = false;
        try
        {
            if (await ClaudeStart(manager, session, "claude_file") is false) return;
            if (options.Paid)
            {
                asked = await Ask(manager, session, "claude");
                var ids = EventsOf(manager, session).Select(e => e.Message.Fields.GetValueOrDefault("session_id")).Where(v => v is not null).Distinct().ToList();
                report.Add("claude_hook_session_id", ids.Count == 0 ? "none" : ids.All(v => v == sessionId) ? "= --session-id" : "differs: " + ids.Count + " values");
            }
            var beforeExit = EventsOf(manager, session).Count;
            report.Add("claude_file_exit", await Leave(session));
            await Task.Delay(1000);
            report.Add("claude_file_events_on_exit", EventSummary(EventsOf(manager, session).Skip(beforeExit)));
        }
        finally
        {
            report.Add("claude_file_closed", (await CloseTree(manager, session)).Text);
        }

        // 3. --resume of that conversation (only after a prompt: an empty one is not kept).
        if (!asked) return;
        var resumed = manager.Start(profile with { Command = claude.Line(["--resume", sessionId, "--settings", settings]) });
        var screen = new ScreenReader(resumed);
        try
        {
            var start = await WaitEvent(manager, resumed, "SessionStart", TimeSpan.FromSeconds(40));
            report.Add("claude_resume_session_start", start is null ? "none in 40 s" : $"source={start.Message.Fields.GetValueOrDefault("source") ?? "?"} session_id {(start.Message.Fields.GetValueOrDefault("session_id") == sessionId ? "= the first launch's" : "differs")}");
            var shown = await screen.WaitFor(text => text.Contains(Squeezed(CliPrompt)[..24], StringComparison.Ordinal), TimeSpan.FromSeconds(10));
            report.Add("claude_resume_shows_prompt", shown is null ? "no: " + screen.Tail(2) : "yes");
            await Task.Delay(1500);
            report.Add("claude_resume_events", EventSummary(EventsOf(manager, resumed)));
            report.Add("claude_resume_exit", await Leave(resumed));
        }
        finally
        {
            screen.Release();
            report.Add("claude_resume_closed", (await CloseTree(manager, resumed)).Text);
        }
    }

    /// <summary>Until the start screen; false (and the reason reported) when the folder question is up.</summary>
    async Task<bool> ClaudeStart(SessionManager manager, ConPtySession session, string key)
    {
        var screen = new ScreenReader(session);
        try
        {
            await Quiet(session, TimeSpan.FromSeconds(3), TimeSpan.FromSeconds(40));
            if (TrustQuestion(ScreenReader.Squeeze(screen.Text())))
            {
                report.Add($"{key}_trust_question", "SHOWN: not answered by the spike; accept it once by hand (claude in this folder), then run again");
                report.Add($"{key}_exit", await Leave(session));
                return false;
            }
            report.Add($"{key}_trust_question", "not shown");
            if (await UpdateOffered(session, screen, key)) return false;
            var start = await WaitEvent(manager, session, "SessionStart", TimeSpan.FromSeconds(15));
            await Task.Delay(1500);
            var events = EventsOf(manager, session);
            report.Add($"{key}_session_start", start is null ? "none in 15 s" : "received");
            report.Add($"{key}_events", EventSummary(events));
            report.Add($"{key}_latency", Latency(events));
            if (start is null) report.Add($"{key}_screen", screen.Tail(3));
            return true;
        }
        finally
        {
            screen.Release();
        }
    }

    /// <summary>
    /// The per-launch hooks: exec form (command + args, the real .exe, no
    /// shell) for every event; with <paramref name="allForms"/> also the
    /// shell form through Git Bash and through PowerShell.
    /// </summary>
    static string ClaudeHooks(string hook, bool allForms)
    {
        using var stream = new MemoryStream();
        using (var w = new Utf8JsonWriter(stream))
        {
            w.WriteStartObject();
            w.WriteStartObject("hooks");
            foreach (var name in ClaudeStatusTable.HookEvents)
            {
                w.WriteStartArray(name);
                w.WriteStartObject();
                w.WriteStartArray("hooks");
                w.WriteStartObject();
                w.WriteString("type", "command");
                w.WriteString("command", hook);
                w.WriteStartArray("args");
                w.WriteStringValue("claude");
                w.WriteStringValue(name);
                w.WriteStringValue("form=exec");
                w.WriteEndArray();
                w.WriteNumber("timeout", 5);
                w.WriteEndObject();
                if (allForms)
                {
                    w.WriteStartObject();
                    w.WriteString("type", "command");
                    w.WriteString("command", $"\"${HookWire.HookVariable}\" claude {name} form=bash");
                    w.WriteNumber("timeout", 5);
                    w.WriteEndObject();
                    w.WriteStartObject();
                    w.WriteString("type", "command");
                    w.WriteString("shell", "powershell");
                    w.WriteString("command", $"& $env:{HookWire.HookVariable} claude {name} form=powershell");
                    w.WriteNumber("timeout", 5);
                    w.WriteEndObject();
                }
                w.WriteEndArray();
                w.WriteEndObject();
                w.WriteEndArray();
            }
            w.WriteEndObject();
            w.WriteEndObject();
        }
        return Encoding.UTF8.GetString(stream.ToArray());
    }

    // ---------------- Codex ----------------

    async Task CodexCli(SessionManager manager, string folder)
    {
        var codex = CliResolver.Codex();
        if (codex is null) { report.Add("codex", "skipped: node.exe codex.js not found behind the npm shim"); return; }
        report.Add("codex_program", $"{WithoutUser(codex.Program)} {WithoutUser(codex.Prefix.FirstOrDefault() ?? "")} ({codex.How})");
        var hook = Path.Combine(AppContext.BaseDirectory, "aidesk-hook.exe");
        var hooks = CodexHookTrust.HookArguments(name =>
        [
            // Build 17 (free run): of path, %VAR%, & $env: and command_windows "<hook>" only
            // & $env: ran, so Codex runs hook commands through PowerShell on Windows.
            // Now: the plain path again, PowerShell's call operator on the path, its
            // edition named by the form, and command_windows written for PowerShell.
            new($"\"{hook}\" codex {name} form=path"),
            new($"& \"{hook}\" codex {name} form=pwshpath"),
            new($"& $env:{HookWire.HookVariable} codex {name} form=ps$($PSVersionTable.PSEdition)"),
            new($"\"${HookWire.HookVariable}\" codex {name} form=posix", $"& \"{hook}\" codex {name} form=windows"),
        ]);
        string[] common = ["-c", "tui.notification_method=\"osc9\"", "-c", "check_for_update_on_startup=false", "-c", CodexHookTrust.ProjectTrust(folder)];

        // 1. The trust of these hooks, from Codex itself.
        var environment = new Dictionary<string, string>(manager.ExtraEnvironment, StringComparer.OrdinalIgnoreCase);
        var probe = await CliResolver.AppServerHooks(codex, [.. common, .. hooks], folder, environment);
        report.Add("codex_trust_probe_ms", probe.Milliseconds, "ms");
        if (probe.Answer is null) { report.Add("codex_trust_probe", "FAILED: " + WithoutUser(probe.Problem ?? "")); return; }
        var listed = CodexHookTrust.Parse(probe.Answer, out var problem);
        if (listed is null) { report.Add("codex_trust_probe", "FAILED: " + WithoutUser(problem ?? "")); return; }
        report.Add("codex_hooks_listed", string.Join(" ", listed.GroupBy(h => $"{h.Source}/{h.Trust}").Select(g => $"{g.Key}x{g.Count()}")));
        report.Add("codex_hooks_listed_other_sources", listed.Count(h => h.Source != "sessionFlags"));
        report.Add("codex_hook_key_example", WithoutUser(listed.FirstOrDefault()?.Key ?? "none"));
        report.Add("codex_hook_listed_commands", string.Join(" | ", listed.Where(h => h.Event == "stop").Select(h => Regex.Replace(WithoutUser(h.Command), @"\S*aidesk-hook\.exe", "<hook>"))));
        var trust = CodexHookTrust.TrustTable(listed);
        if (trust is null) { report.Add("codex_trust_table", "FAILED: no hook of the app listed"); return; }
        report.Add("codex_trust_table_entries", Regex.Matches(trust, "trusted_hash").Count);
        string[] launch = [.. common, .. hooks, "-c", trust];
        report.Add("codex_command_line_chars", codex.Line(launch).Length);

        // 2. The start screen: no folder question, no hook review; the sandbox in effect.
        var session = manager.Start(manager.Profile("codex") with { Command = codex.Line(launch) });
        string? conversation = null;
        var asked = false;
        var screen = new ScreenReader(session);
        try
        {
            await Quiet(session, TimeSpan.FromSeconds(3), TimeSpan.FromSeconds(40));
            var text = screen.Text();
            if (TrustQuestion(ScreenReader.Squeeze(text)))
            {
                report.Add("codex_trust_question", "SHOWN: the -c projects trust did not take; not answered");
                report.Add("codex_exit", await Leave(session));
                return;
            }
            report.Add("codex_trust_question", "not shown");
            if (await UpdateOffered(session, screen, "codex")) return;
            // Build 20: an untrusted project hook puts Codex on "Hooks need review"
            // with "1. Review hooks" selected, and the typed /status + Enter opened
            // that list (no trust given: config.toml unchanged). Nothing is typed under it now.
            var review = Rows(text, @"(?i)hooks need review|review hooks|continue without trusting");
            if (review != "none")
            {
                report.Add("codex_hook_review", "SHOWN, nothing typed: " + review);
                report.Add("codex_start_events", EventSummary(EventsOf(manager, session)));
                var beforeLeave = EventsOf(manager, session).Count;
                report.Add("codex_exit", await Leave(session));
                await Task.Delay(1000);
                report.Add("codex_events_on_exit", EventSummary(EventsOf(manager, session).Skip(beforeLeave)));
                return;
            }
            report.Add("codex_hook_lines_on_screen", Rows(text, @"(?i)hook"));
            Type(session, "/status");
            await Task.Delay(400);
            PressEnter(session);
            await Quiet(session, TimeSpan.FromMilliseconds(1500), TimeSpan.FromSeconds(10));
            report.Add("codex_status", Rows(screen.Text(), @"(?i)sandbox|approval|permission|read-only|full access|agents\.md"));
            report.Add("codex_start_events", EventSummary(EventsOf(manager, session)));
            if (options.Paid)
            {
                asked = await Ask(manager, session, "codex");
                conversation = EventsOf(manager, session).Select(e => e.Message.Fields.GetValueOrDefault("session_id")).FirstOrDefault(v => v is not null);
                report.Add("codex_conversation_id", conversation is null ? "none from the hooks" : "from the hooks");
                report.Add("codex_osc9_notifications", session.SignalLog.Count(s => s.StartsWith("notification", StringComparison.Ordinal)));
            }
            var beforeExit = EventsOf(manager, session).Count;
            report.Add("codex_exit", await Leave(session));
            await Task.Delay(1000);
            report.Add("codex_events_on_exit", EventSummary(EventsOf(manager, session).Skip(beforeExit)));
        }
        finally
        {
            screen.Release();
            report.Add("codex_closed", (await CloseTree(manager, session)).Text);
        }

        // 3. codex resume <id> (--last when no hook named the conversation).
        if (!asked) return;
        string[] resume = conversation is null ? ["resume", "--last", .. launch] : ["resume", conversation, .. launch];
        report.Add("codex_resume_by", conversation is null ? "--last" : "the id from the hooks");
        var resumed = manager.Start(manager.Profile("codex") with { Command = codex.Line(resume) });
        var again = new ScreenReader(resumed);
        try
        {
            var shown = await again.WaitFor(text => text.Contains(Squeezed(CliPrompt)[..24], StringComparison.Ordinal), TimeSpan.FromSeconds(40));
            report.Add("codex_resume_shows_prompt", shown is null ? "no: " + again.Tail(2) : $"yes in {shown.Value:0} ms");
            await Task.Delay(2000);
            report.Add("codex_resume_events", EventSummary(EventsOf(manager, resumed)));
            report.Add("codex_resume_exit", await Leave(resumed));
        }
        finally
        {
            again.Release();
            report.Add("codex_resume_closed", (await CloseTree(manager, resumed)).Text);
        }
    }

    // ---------------- shared ----------------

    /// <summary>Types the prompt, waits for the turn's Stop hook (or the screen's "ok"), reports what came.</summary>
    async Task<bool> Ask(SessionManager manager, ConPtySession session, string key)
    {
        var already = EventsOf(manager, session).Count;
        Type(session, CliPrompt);
        await Task.Delay(500);
        var clock = Stopwatch.StartNew();
        PressEnter(session);
        var stop = await WaitEvent(manager, session, "Stop", TimeSpan.FromSeconds(180), skip: already);
        report.Add($"{key}_prompt_to_stop_ms", stop is null ? double.NaN : clock.Elapsed.TotalMilliseconds, "ms");
        // The other forms of the same Stop, and anything after it.
        await Task.Delay(3000);
        var events = EventsOf(manager, session);
        report.Add($"{key}_turn_events", EventSummary(events.Skip(already)));
        report.Add($"{key}_turn_latency", Latency(events.Skip(already).ToList()));
        report.Add($"{key}_bell_or_notification", Summary(session));
        if (stop is null)
        {
            var screen = new ScreenReader(session);
            report.Add($"{key}_turn", "no Stop hook in 180 s: " + screen.Tail(3));
            screen.Release();
        }
        return events.Count > already || stop is not null;
    }

    /// <summary>
    /// An update offer on the start screen ends the check before anything is
    /// typed: Enter there could install a new version.
    /// </summary>
    async Task<bool> UpdateOffered(ConPtySession session, ScreenReader screen, string key)
    {
        var rows = Rows(screen.Text(), @"(?i)update available|new version|update now|npm install|winget|upgrade");
        if (rows == "none") return false;
        report.Add($"{key}_update_offer", "SHOWN, nothing typed: " + rows);
        report.Add($"{key}_exit", await Leave(session));
        return true;
    }

    static List<ReceivedEvent> EventsOf(SessionManager manager, ConPtySession session) =>
        manager.Events.Where(e => e.Message.Session == session.SessionId && e.Message.Run == session.RunId).ToList();

    static async Task<ReceivedEvent?> WaitEvent(SessionManager manager, ConPtySession session, string name, TimeSpan limit, int skip = 0)
    {
        var clock = Stopwatch.StartNew();
        while (clock.Elapsed < limit)
        {
            var found = EventsOf(manager, session).Skip(skip).FirstOrDefault(e => e.Message.Event == name);
            if (found is not null) return found;
            await Task.Delay(100);
        }
        return null;
    }

    static string EventSummary(IEnumerable<ReceivedEvent> events)
    {
        var groups = events
            .GroupBy(e => e.Message.Event + "/" + (e.Message.Fields.GetValueOrDefault(HookWire.FormField) ?? "?"))
            .OrderBy(g => g.Key, StringComparer.Ordinal)
            .Select(g => $"{g.Key}x{g.Count()}")
            .ToList();
        return groups.Count == 0 ? "none" : string.Join(" ", groups);
    }

    static string Latency(IReadOnlyList<ReceivedEvent> events)
    {
        var values = events.Where(e => e.LatencyMs is not null).Select(e => e.LatencyMs!.Value).ToList();
        if (values.Count == 0) return "none";
        var byForm = events.Where(e => e.LatencyMs is not null)
            .GroupBy(e => e.Message.Fields.GetValueOrDefault(HookWire.FormField) ?? "?")
            .OrderBy(g => g.Key, StringComparer.Ordinal)
            .Select(g => $"{g.Key} p50 {Stats.Percentile(g.Select(e => e.LatencyMs!.Value).ToList(), 50):0} max {g.Max(e => e.LatencyMs!.Value):0}");
        return $"{values.Count} events, " + string.Join("; ", byForm) + " ms";
    }

    static bool TrustQuestion(string squeezed)
    {
        var text = squeezed.ToLowerInvariant();
        return text.Contains("doyoutrust") || text.Contains("oneyoutrust") || text.Contains("trustthisfolder") || text.Contains("trustthefiles");
    }

    static string Squeezed(string text) => ScreenReader.Squeeze(text);

    /// <summary>Screen rows matching <paramref name="pattern"/>, without the user's name and without any row holding an address.</summary>
    static string Rows(string text, string pattern)
    {
        var rows = text.Split('\n')
            .Select(r => r.Trim())
            .Where(r => r.Length > 0 && Regex.IsMatch(r, pattern) && !r.Contains('@') && !Regex.IsMatch(r, @"(?i)chatgpt|account|organi[sz]ation|e-?mail|workspace:"))
            .Select(r => WithoutUser(Regex.Replace(r, @"\s{2,}", " ")))
            .Distinct()
            .Take(8)
            .ToList();
        return rows.Count == 0 ? "none" : string.Join(" | ", rows);
    }

    static void Type(ConPtySession session, string text)
    {
        if (!session.Modes.Win32InputMode) { session.Write(text); return; }
        foreach (var c in text) session.Write(Win32InputEncoder.EncodeCharacter(c));
    }

    static void PressEnter(ConPtySession session)
    {
        var enter = Press(0x0D, 0x1C, '\r');
        session.Write(session.Modes.Win32InputMode ? Win32InputEncoder.Encode(enter) + Win32InputEncoder.Encode(enter with { KeyDown = false }) : "\r");
    }

    /// <summary>Ctrl+C twice, 0.7 s apart, in the encoding the CLI asked for; how it ended.</summary>
    static async Task<string> Leave(ConPtySession cli)
    {
        var ctrlC = Press('C', 0x2E, '\x03', CtrlKey);
        var interrupt = cli.Modes.Win32InputMode ? Win32InputEncoder.Encode(ctrlC) + Win32InputEncoder.Encode(ctrlC with { KeyDown = false }) : "\x03";
        var clock = Stopwatch.StartNew();
        for (var press = 0; press < 3 && IsAlive(cli.Pid); press++)
        {
            cli.Write(interrupt);
            var wait = Stopwatch.StartNew();
            while (IsAlive(cli.Pid) && wait.Elapsed < TimeSpan.FromMilliseconds(700)) await Task.Delay(50);
        }
        while (IsAlive(cli.Pid) && clock.Elapsed < TimeSpan.FromSeconds(8)) await Task.Delay(100);
        return IsAlive(cli.Pid) ? "still running 8 s after Ctrl+C" : $"exited {clock.Elapsed.TotalMilliseconds:0} ms after the first Ctrl+C";
    }

    // ---------------- the global configuration ----------------

    static readonly string[] CliFiles = [@".claude\settings.json", @".claude\settings.local.json", ".claude.json", @".codex\config.toml", @".codex\hooks.json"];

    /// <summary>
    /// Hashes of the global CLI files, and of each config.toml section and
    /// each .claude.json key (projects one level deeper): a change can then
    /// be named without reading out any value.
    /// </summary>
    static SortedDictionary<string, string> ConfigDetail()
    {
        var home = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        var detail = new SortedDictionary<string, string>(StringComparer.Ordinal);
        foreach (var file in CliFiles)
        {
            byte[] bytes;
            try
            {
                using var stream = new FileStream(Path.Combine(home, file), FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
                using var copy = new MemoryStream();
                stream.CopyTo(copy);
                bytes = copy.ToArray();
            }
            catch (Exception exception) when (exception is FileNotFoundException or DirectoryNotFoundException)
            {
                detail[file] = "absent";
                continue;
            }
            catch (Exception exception) when (exception is IOException or UnauthorizedAccessException)
            {
                // Held without sharing by a CLI mid-write: noted, the run goes on.
                detail[file] = "unreadable: " + exception.GetType().Name;
                continue;
            }
            detail[file] = Hash(bytes);
            if (file.EndsWith(".toml", StringComparison.Ordinal))
            {
                foreach (var (section, text) in TomlSections(Encoding.UTF8.GetString(bytes)))
                {
                    detail[$"{file} {WithoutUser(section)}"] = Hash(Encoding.UTF8.GetBytes(text));
                }
            }
            else if (file == ".claude.json")
            {
                try
                {
                    using var document = JsonDocument.Parse(bytes);
                    foreach (var property in document.RootElement.EnumerateObject())
                    {
                        detail[$"{file} .{property.Name}"] = Hash(Encoding.UTF8.GetBytes(property.Value.GetRawText()));
                        if (property.Name != "projects" || property.Value.ValueKind != JsonValueKind.Object) continue;
                        foreach (var project in property.Value.EnumerateObject())
                        {
                            detail[$"{file} .projects[{WithoutUser(project.Name)}]"] = Hash(Encoding.UTF8.GetBytes(project.Value.GetRawText()));
                        }
                    }
                }
                catch (JsonException)
                {
                    detail[$"{file} (not JSON)"] = "";
                }
            }
        }
        return detail;
    }

    static string Hash(byte[] bytes) => Convert.ToHexStringLower(SHA256.HashData(bytes))[..16];

    static IEnumerable<(string Section, string Text)> TomlSections(string toml)
    {
        var name = "(top level)";
        var text = new StringBuilder();
        foreach (var line in toml.Split('\n'))
        {
            var header = Regex.Match(line, @"^\s*(\[\[?[^\]]+\]\]?)\s*(#.*)?$");
            if (header.Success)
            {
                yield return (name, text.ToString());
                name = header.Groups[1].Value;
                text.Clear();
            }
            text.Append(line).Append('\n');
        }
        yield return (name, text.ToString());
    }

    void ReportConfig(SortedDictionary<string, string> before, SortedDictionary<string, string> after)
    {
        foreach (var file in CliFiles)
        {
            var was = before.GetValueOrDefault(file, "absent");
            var now = after.GetValueOrDefault(file, "absent");
            report.Add($"config {file}", was == now ? $"unchanged {now}" : $"CHANGED {was} -> {now}");
        }
        var changed = before.Keys.Union(after.Keys)
            .Where(k => !CliFiles.Contains(k) && before.GetValueOrDefault(k) != after.GetValueOrDefault(k))
            .Select(k => before.ContainsKey(k) ? after.ContainsKey(k) ? k : k + " (removed)" : k + " (added)")
            .ToList();
        report.Add("config_parts_changed", changed.Count == 0 ? "none" : string.Join(" | ", changed));
        report.Note("~/.claude.json is rewritten by Claude Code itself on every start, and Codex rewrote config.toml on each start in 23.11: the parts changed name what moved (section and key names only)");
    }
}
