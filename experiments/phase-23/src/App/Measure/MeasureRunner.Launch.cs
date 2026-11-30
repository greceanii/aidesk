using System.Diagnostics;
using System.Text;
using AIDesk.Spike.App.Sessions;
using Microsoft.Win32;

namespace AIDesk.Spike.App.Measure;

/// <summary>
/// 23.14, the launch environment: what the app inherits when it is started
/// from Explorer, the Run dialog, the Start menu or the unpacked zip
/// (<c>--tag</c> says which), and how it finds the CLIs there. Then the
/// <c>cli</c> start screens with that same environment, no model request
/// (<c>--provider none</c> skips them). Paths are shown with the profile folder
/// as %USERPROFILE% and the user name as &lt;user&gt;; no variable's value but
/// HOME's, TEMP's and the PATH folders.
/// </summary>
internal sealed partial class MeasureRunner
{
    static readonly StringComparer Folders = StringComparer.OrdinalIgnoreCase;

    async Task Launch()
    {
        report.Add("tag", options.Tag ?? "none");
        report.Add("parents", string.Join(" < ", ProcessProbe.Ancestors()));
        var exeFolder = AppContext.BaseDirectory.TrimEnd('\\');
        report.Add("exe_folder", $"\"{WithoutUser(exeFolder)}\"");
        report.Add("working_folder", Place(Environment.CurrentDirectory.TrimEnd('\\'), exeFolder));
        report.Add("environment_variables", Environment.GetEnvironmentVariables().Count);
        foreach (var name in new[] { "HOME", "TEMP" })
            report.Add($"env_{name}", Environment.GetEnvironmentVariable(name) is { } value ? $"\"{WithoutUser(value)}\"" : "absent");
        string[] present = ["USERPROFILE", "APPDATA", "LOCALAPPDATA", "SHELL", "MSYSTEM", "TERM", "TERM_PROGRAM", "WT_SESSION",
            "CLAUDE_CODE_GIT_BASH_PATH", "NODE_OPTIONS", "npm_config_prefix", "CODEX_HOME"];
        report.Add("env_set", string.Join(" ", present.Where(n => Environment.GetEnvironmentVariable(n) is not null)));
        report.Add("env_absent", string.Join(" ", present.Where(n => Environment.GetEnvironmentVariable(n) is null)));
        var inherited = SessionManager.InheritedAgentVariables();
        report.Add("inherited_agent_variables", inherited.Count == 0 ? "none" : string.Join(" ", inherited));

        // PATH as the process got it against PATH as the registry has it now
        // (machine, then user: what a new Explorer would give).
        var path = Split(Environment.GetEnvironmentVariable("PATH"));
        var machine = Registry.LocalMachine.OpenSubKey(@"SYSTEM\CurrentControlSet\Control\Session Manager\Environment")?.GetValue("Path") as string;
        var user = Registry.CurrentUser.OpenSubKey("Environment")?.GetValue("Path") as string;
        var registry = Split(machine).Concat(Split(user)).ToList();
        report.Add("path_entries", path.Count);
        report.Add("path_registry_entries", registry.Count);
        report.Add("path_same_as_registry", path.SequenceEqual(registry, Folders) ? "yes, in the same order"
            : path.ToHashSet(Folders).SetEquals(registry) ? "the same folders, another order" : "no");
        report.Add("path_only_in_process", List(path.Except(registry, Folders)));
        report.Add("path_only_in_registry", List(registry.Except(path, Folders)));

        // What a name finds: cmd's order (folder by folder, PATHEXT within),
        // .ps1 added (PowerShell would see it); and what the spike starts.
        foreach (var name in new[] { "claude", "codex", "node", "git", "bash" })
            report.Add($"on_path_{name}", Hits(path, name));
        var claude = CliResolver.Claude();
        var codex = CliResolver.Codex();
        report.Add("claude_resolved", claude is null ? "not found" : $"{claude.How}: \"{WithoutUser(claude.Program)}\"");
        report.Add("codex_resolved", codex is null ? "not found" : $"{codex.How}: \"{WithoutUser(codex.Program)}\"");
        if (claude is not null) report.Add("claude_version", await Version(claude));
        if (codex is not null) report.Add("codex_version", await Version(codex));
        var git = Registry.LocalMachine.OpenSubKey(@"SOFTWARE\GitForWindows")?.GetValue("InstallPath") as string;
        report.Add("git_for_windows", git is null ? "not in the registry"
            : $"\"{WithoutUser(git)}\"" + (File.Exists(Path.Combine(git, "bin", "bash.exe")) ? ", bin\\bash.exe present" : ", no bin\\bash.exe"));

        if (options.Provider == "none") return;
        await Cli();
    }

    /// <summary>A folder named by what it is, relative to the exe's and the profile.</summary>
    static string Place(string folder, string exeFolder)
    {
        if (Folders.Equals(folder, exeFolder)) return "the exe folder";
        if (Folders.Equals(folder, Environment.SystemDirectory)) return "System32";
        if (Folders.Equals(folder, Environment.GetFolderPath(Environment.SpecialFolder.UserProfile))) return "%USERPROFILE%";
        return $"other: \"{WithoutUser(folder)}\"";
    }

    static List<string> Split(string? value) =>
        (value ?? "").Split(';', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
            .Select(f => f.TrimEnd('\\')).Where(f => f.Length > 0).ToList();

    static string List(IEnumerable<string> folders)
    {
        var items = folders.Select(f => WithoutUser(f)).ToList();
        return items.Count == 0 ? "none" : string.Join(" | ", items);
    }

    static string Hits(IReadOnlyList<string> folders, string name)
    {
        var extensions = (Environment.GetEnvironmentVariable("PATHEXT") ?? ".COM;.EXE;.BAT;.CMD")
            .Split(';', StringSplitOptions.RemoveEmptyEntries).Append(".ps1").Prepend("");
        var hits = new List<string>();
        foreach (var folder in folders)
        {
            foreach (var extension in extensions)
            {
                var candidate = Path.Combine(folder, name + extension.ToLowerInvariant());
                if (File.Exists(candidate)) hits.Add(WithoutUser(candidate));
            }
        }
        return hits.Count == 0 ? "none" : string.Join(" | ", hits.Take(6)) + (hits.Count > 6 ? $" (+{hits.Count - 6})" : "");
    }

    /// <summary><c>--version</c> of a resolved CLI (free), without the agent-session variables.</summary>
    static async Task<string> Version(CliResolver.Cli cli)
    {
        var start = new ProcessStartInfo(cli.Program, cli.Arguments(["--version"]))
        {
            UseShellExecute = false, CreateNoWindow = true, RedirectStandardInput = true,
            RedirectStandardOutput = true, RedirectStandardError = true,
            StandardOutputEncoding = new UTF8Encoding(false), StandardErrorEncoding = new UTF8Encoding(false),
        };
        foreach (var name in SessionManager.InheritedAgentVariables()) start.Environment.Remove(name);
        start.Environment["DISABLE_AUTOUPDATER"] = "1";
        var clock = Stopwatch.StartNew();
        try
        {
            using var process = Process.Start(start)!;
            process.StandardInput.Close();
            var stdout = process.StandardOutput.ReadToEndAsync();
            var stderr = process.StandardError.ReadToEndAsync();
            using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(20));
            try
            {
                await process.WaitForExitAsync(timeout.Token);
            }
            catch (OperationCanceledException)
            {
                process.Kill(entireProcessTree: true);
                return "no answer in 20 s";
            }
            var text = (await stdout).Trim();
            if (text.Length == 0) text = "stderr: " + (await stderr).Trim();
            return $"{WithoutUser(text.Split('\n')[0].Trim())} (exit {process.ExitCode}, {clock.Elapsed.TotalMilliseconds:0} ms)";
        }
        catch (System.ComponentModel.Win32Exception exception)
        {
            return "did not start: " + exception.NativeErrorCode;
        }
    }
}
