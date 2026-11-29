using System.Diagnostics;
using System.Text;
using AIDesk.Spike.Core.Hooks;
using AIDesk.Spike.Core.Launch;

namespace AIDesk.Spike.App.Sessions;

/// <summary>
/// What really runs behind the npm shims (23.12, from cli-flags.ps1 on the
/// Surface): <c>claude.cmd</c> starts
/// <c>node_modules\@anthropic-ai\claude-code\bin\claude.exe</c>, a real
/// executable; <c>codex.cmd</c> starts <c>node.exe</c> with
/// <c>node_modules\@openai\codex\bin\codex.js</c>. Starting these directly
/// leaves cmd.exe and its quoting out of the command line.
/// </summary>
internal static class CliResolver
{
    /// <summary>A program and the arguments that always come first (codex.js after node.exe).</summary>
    public sealed record Cli(string Program, IReadOnlyList<string> Prefix, string How)
    {
        /// <summary>The whole command line, the program first.</summary>
        public string Line(IEnumerable<string> arguments) => CommandLine.Join(Prefix.Prepend(Program).Concat(arguments));

        /// <summary>The arguments only, for ProcessStartInfo.Arguments.</summary>
        public string Arguments(IEnumerable<string> arguments) => CommandLine.Join(Prefix.Concat(arguments));
    }

    public static Cli? Claude()
    {
        var found = LaunchProfiles.Find("claude");
        if (found is null) return null;
        if (!found.IsShim) return new Cli(found.Path, [], "claude.exe on PATH");
        var exe = Path.Combine(Path.GetDirectoryName(found.Path)!, "node_modules", "@anthropic-ai", "claude-code", "bin", "claude.exe");
        return File.Exists(exe) ? new Cli(exe, [], "claude.exe behind the npm shim") : null;
    }

    public static Cli? Codex()
    {
        var found = LaunchProfiles.Find("codex");
        if (found is null) return null;
        if (!found.IsShim) return new Cli(found.Path, [], "codex.exe on PATH");
        var folder = Path.GetDirectoryName(found.Path)!;
        var script = Path.Combine(folder, "node_modules", "@openai", "codex", "bin", "codex.js");
        // The shim's own order: node.exe next to it first, then the one on PATH.
        var node = Path.Combine(folder, "node.exe");
        if (!File.Exists(node)) node = LaunchProfiles.Find("node")?.Path ?? "";
        return File.Exists(script) && node.EndsWith(".exe", StringComparison.OrdinalIgnoreCase)
            ? new Cli(node, [script], "node.exe codex.js behind the npm shim")
            : null;
    }

    /// <summary>The answer line of <c>hooks/list</c> (id 2), how long it took, and stderr's first line on failure.</summary>
    public sealed record Probe(string? Answer, double Milliseconds, string? Problem);

    /// <summary>
    /// <c>codex app-server &lt;arguments&gt;</c> in <paramref name="folder"/>:
    /// initialize, initialized, hooks/list, then its input is closed. No
    /// model request. The input has no BOM (Windows PowerShell's writer adds
    /// one and app-server then cannot read initialize, 23.12).
    /// </summary>
    public static async Task<Probe> AppServerHooks(Cli codex, IEnumerable<string> arguments, string folder, IReadOnlyDictionary<string, string> environment)
    {
        var start = new ProcessStartInfo(codex.Program, codex.Arguments(["app-server", .. arguments]))
        {
            WorkingDirectory = folder,
            UseShellExecute = false,
            CreateNoWindow = true,
            RedirectStandardInput = true,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            StandardInputEncoding = new UTF8Encoding(false),
            StandardOutputEncoding = new UTF8Encoding(false),
            StandardErrorEncoding = new UTF8Encoding(false),
        };
        foreach (var (name, value) in environment)
        {
            if (value.Length == 0) start.Environment.Remove(name);
            else start.Environment[name] = value;
        }
        var clock = Stopwatch.StartNew();
        using var process = Process.Start(start)!;
        var stderr = process.StandardError.ReadToEndAsync();
        await process.StandardInput.WriteAsync(CodexHookTrust.Requests(folder));
        await process.StandardInput.FlushAsync();
        string? answer = null;
        using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(10));
        try
        {
            while (await process.StandardOutput.ReadLineAsync(timeout.Token) is { } line)
            {
                if (IsAnswer(line)) { answer = line; break; }
            }
        }
        catch (OperationCanceledException)
        {
        }
        var elapsed = clock.Elapsed.TotalMilliseconds;
        process.StandardInput.Close();
        if (!process.WaitForExit(5000))
        {
            try { process.Kill(entireProcessTree: true); } catch (InvalidOperationException) { }
        }
        string? problem = null;
        if (answer is null)
        {
            var text = stderr.IsCompleted ? await stderr : "";
            problem = "no hooks/list answer in 10 s" + (text.Length > 0 ? "; stderr: " + text.Split('\n')[0].Trim() : "");
        }
        return new Probe(answer, elapsed, problem);
    }

    static bool IsAnswer(string line)
    {
        try
        {
            using var document = System.Text.Json.JsonDocument.Parse(line);
            return document.RootElement.ValueKind == System.Text.Json.JsonValueKind.Object
                && document.RootElement.TryGetProperty("id", out var id)
                && id.ValueKind == System.Text.Json.JsonValueKind.Number && id.GetInt32() == 2;
        }
        catch (System.Text.Json.JsonException)
        {
            return false;
        }
    }
}
