using System.Text;
using AIDesk.Spike.Core.Hooks;
using AIDesk.Spike.Core.Launch;
using Xunit;

namespace AIDesk.Spike.Core.Tests;

/// <summary>Step 23.12: the Codex hook trust and the command lines the spike builds.</summary>
public class CliTests
{
    /// <summary>The shape of the Surface's answer (Codex 0.172.0, cli-flags.ps1 at b337786), shortened.</summary>
    const string SurfaceAnswer =
        """{"id":2,"result":{"data":[{"cwd":"C:\\Users\\u\\AppData\\Local\\Temp\\aidesk-spike\\fixture","hooks":[""" +
        """{"key":"C:\\<session-flags>\\config.toml:stop:0:0","eventName":"stop","handlerType":"command","command":"\"%AIDESK_HOOK%\" codex Stop","source":"sessionFlags","trustStatus":"untrusted","currentHash":"sha256:2f6c"},""" +
        """{"key":"C:\\<session-flags>\\config.toml:stop:0:1","eventName":"stop","handlerType":"command","command":"\"C:\\x y\\aidesk-hook.exe\" codex Stop form=path","source":"sessionFlags","trustStatus":"untrusted","currentHash":"sha256:aa"},""" +
        """{"key":"C:\\Users\\u\\.codex\\hooks.json:stop:0:0","eventName":"stop","handlerType":"command","command":"mine.exe","source":"user","trustStatus":"trusted","currentHash":"sha256:bb"}""" +
        """],"warnings":[],"errors":[]}]}}""";

    [Fact]
    public void TheTrustTableHoldsOnlyTheAppsSessionFlagHooks()
    {
        var listed = CodexHookTrust.Parse(SurfaceAnswer, out var problem);
        Assert.Null(problem);
        Assert.Equal(3, listed!.Count);
        Assert.Equal("C:\\<session-flags>\\config.toml:stop:0:0", listed[0].Key);
        var table = CodexHookTrust.TrustTable(listed);
        Assert.Equal(
            "hooks.state={\"C:\\\\<session-flags>\\\\config.toml:stop:0:0\"={trusted_hash=\"sha256:2f6c\"},\"C:\\\\<session-flags>\\\\config.toml:stop:0:1\"={trusted_hash=\"sha256:aa\"}}",
            table);
    }

    [Fact]
    public void AnErrorAnswerIsAProblem()
    {
        Assert.Null(CodexHookTrust.Parse("""{"error":{"code":-32600,"message":"Not initialized"},"id":2}""", out var problem));
        Assert.Equal("error: Not initialized", problem);
        Assert.Null(CodexHookTrust.TrustTable([]));
    }

    [Fact]
    public void HookArgumentsAreTomlWithTheWindowsOverride()
    {
        var arguments = CodexHookTrust.HookArguments(name => [new($"\"C:\\h.exe\" codex {name}", $"\"C:\\w.exe\" codex {name}")]);
        Assert.Equal(CodexHookTrust.Events.Count * 2, arguments.Count);
        Assert.Equal("-c", arguments[0]);
        Assert.Equal(
            "hooks.SessionStart=[{hooks=[{type=\"command\",command=\"\\\"C:\\\\h.exe\\\" codex SessionStart\",command_windows=\"\\\"C:\\\\w.exe\\\" codex SessionStart\",timeout=3}]}]",
            arguments[1]);
    }

    [Fact]
    public void ProjectTrustGivesBothSpellings()
    {
        Assert.Equal("projects={\"C:\\\\T\\\\f\"={trust_level=\"trusted\"},\"c:\\\\t\\\\f\"={trust_level=\"trusted\"}}", CodexHookTrust.ProjectTrust("C:\\T\\f"));
        Assert.Equal("projects={\"c:\\\\t\"={trust_level=\"trusted\"}}", CodexHookTrust.ProjectTrust("c:\\t"));
    }

    [Fact]
    public void RequestsAreOneJsonPerLine()
    {
        var lines = CodexHookTrust.Requests("C:\\T\\f").Split('\n', StringSplitOptions.RemoveEmptyEntries);
        Assert.Equal(3, lines.Length);
        Assert.Contains("\"cwds\":[\"C:\\\\T\\\\f\"]", lines[2]);
        foreach (var line in lines) System.Text.Json.JsonDocument.Parse(line).Dispose();
    }

    [Theory]
    [InlineData("plain", "plain")]
    [InlineData("", "\"\"")]
    [InlineData("C:\\Program Files\\x.exe", "\"C:\\Program Files\\x.exe\"")]
    [InlineData("a\"b", "\"a\\\"b\"")]
    [InlineData("C:\\dir with space\\", "\"C:\\dir with space\\\\\"")]
    [InlineData("tui.notification_method=\"osc9\"", "\"tui.notification_method=\\\"osc9\\\"\"")]
    public void QuoteFollowsTheCRuntime(string argument, string quoted)
    {
        Assert.Equal(quoted, CommandLine.Quote(argument));
        Assert.Equal([argument], Split(quoted));
    }

    [Fact]
    public void JsonOnTheCommandLineRoundTrips()
    {
        var json = "{\"hooks\":{\"Stop\":[{\"hooks\":[{\"type\":\"command\",\"command\":\"C:\\\\a b\\\\aidesk-hook.exe\",\"args\":[\"claude\",\"Stop\"]}]}]}}";
        string[] arguments = ["--session-id", "x", "--settings", json, "C:\\trailing\\"];
        Assert.Equal(arguments, Split(CommandLine.Join(arguments)));
    }

    [Theory]
    [InlineData("form=exec", "exec")]
    [InlineData("form=", null)]
    [InlineData("form=a b", null)]
    [InlineData("form=abcdefghijklmnopq", null)]
    [InlineData("exec", null)]
    [InlineData(null, null)]
    public void FormNames(string? argument, string? name) => Assert.Equal(name, HookWire.FormName(argument));

    /// <summary>The C runtime's rules (CommandLineToArgvW, after the program name), to check Quote against.</summary>
    static List<string> Split(string line)
    {
        var result = new List<string>();
        var i = 0;
        while (i < line.Length)
        {
            while (i < line.Length && line[i] is ' ' or '\t') i++;
            if (i >= line.Length) break;
            var current = new StringBuilder();
            var quoted = false;
            while (i < line.Length && (quoted || line[i] is not (' ' or '\t')))
            {
                var backslashes = 0;
                while (i < line.Length && line[i] == '\\') { backslashes++; i++; }
                if (i < line.Length && line[i] == '"')
                {
                    current.Append('\\', backslashes / 2);
                    if (backslashes % 2 == 1) current.Append('"');
                    else quoted = !quoted;
                    i++;
                }
                else
                {
                    current.Append('\\', backslashes);
                    if (i < line.Length && (quoted || line[i] is not (' ' or '\t'))) { current.Append(line[i]); i++; }
                }
            }
            result.Add(current.ToString());
        }
        return result;
    }
}
