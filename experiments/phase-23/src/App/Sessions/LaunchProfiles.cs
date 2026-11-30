using System.Text;
using System.Text.Json;
using AIDesk.Spike.Core.Hooks;

namespace AIDesk.Spike.App.Sessions;

internal sealed record LaunchProfile(string Id, string Title, string Command, string? Provider);

/// <summary>
/// The profiles of <c>launch-profiles.json</c> and how a CLI is found (23.14):
/// an absolute path from PATH, an <c>.exe</c> before a <c>.cmd</c> shim, and a
/// shim started through <c>cmd.exe /c</c>, since CreateProcess cannot run one.
/// </summary>
internal static class LaunchProfiles
{
    public static IReadOnlyList<LaunchProfile> Load(string path)
    {
        using var document = JsonDocument.Parse(File.ReadAllBytes(path));
        var result = new List<LaunchProfile>();
        foreach (var item in document.RootElement.GetProperty("profiles").EnumerateArray())
        {
            result.Add(new LaunchProfile(
                item.GetProperty("id").GetString()!,
                item.GetProperty("title").GetString()!,
                item.GetProperty("command").GetString()!,
                item.TryGetProperty("provider", out var provider) ? provider.GetString() : null));
        }
        return result;
    }

    /// <summary>Where a command is found, and how it has to be started.</summary>
    public sealed record Found(string Path, bool IsShim);

    /// <summary>
    /// An npm .cmd shim needs cmd.exe, and with /s cmd drops the first and the
    /// last quote of everything after /c: so the whole command line, arguments
    /// included, goes inside one more pair of quotes.
    /// </summary>
    public static string WrapShim(string commandLine) => $"cmd.exe /d /s /c \"{commandLine}\"";

    public static Found? Find(string name)
    {
        var folders = (Environment.GetEnvironmentVariable("PATH") ?? "").Split(';', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);
        foreach (var extension in new[] { ".exe", ".cmd", ".bat" })
        {
            foreach (var folder in folders)
            {
                var candidate = System.IO.Path.Combine(folder, name + extension);
                if (File.Exists(candidate)) return new Found(candidate, extension != ".exe");
            }
        }
        return null;
    }

    /// <summary>Builds what a session starts, with the IDs and the hook in its environment.</summary>
    /// <param name="startFolder">The current folder of the program, if not <paramref name="workFolder"/>; the per-launch files stay in the work folder.</param>
    public static LaunchSpec Build(LaunchProfile profile, Guid session, Guid run, string pipeName, string workFolder, string? startFolder = null)
    {
        var fixture = AppContext.BaseDirectory.TrimEnd('\\');
        var hook = System.IO.Path.Combine(fixture, "aidesk-hook.exe");
        var command = profile.Command
            .Replace("{fixture}", fixture)
            .Replace("{work}", workFolder)
            .Replace("{session}", session.ToString("D"))
            .Replace("{run}", run.ToString("D"));
        var shim = false;
        foreach (var cli in new[] { "claude", "codex" })
        {
            var token = "{" + cli + "}";
            if (!command.Contains(token)) continue;
            var found = Find(cli);
            command = command.Replace(token, found is null ? cli + "-not-found" : $"\"{found.Path}\"");
            shim |= found?.IsShim == true;
        }
        if (command.Contains("{settings}"))
        {
            var settings = System.IO.Path.Combine(workFolder, ".aidesk", $"claude-settings-{run:N}.json");
            Directory.CreateDirectory(System.IO.Path.GetDirectoryName(settings)!);
            File.WriteAllText(settings, ClaudeSettings());
            command = command.Replace("{settings}", settings);
        }
        if (shim) command = WrapShim(command);
        var environment = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase)
        {
            [HookWire.SessionVariable] = session.ToString("D"),
            [HookWire.RunVariable] = run.ToString("D"),
            [HookWire.PipeVariable] = pipeName,
            [HookWire.HookVariable] = hook,
        };
        return new LaunchSpec(profile.Title, command, startFolder ?? workFolder, environment);
    }

    /// <summary>
    /// The per-launch hooks for Claude Code, the same events and form as the
    /// Mac's (CLI-INTEGRATION.md): the command runs the hook named by
    /// AIDESK_HOOK. Checked against the installed Windows version in 23.12.
    /// </summary>
    public static string ClaudeSettings()
    {
        var builder = new StringBuilder();
        builder.Append("{\"hooks\":{");
        var first = true;
        foreach (var name in ClaudeStatusTable.HookEvents)
        {
            if (!first) builder.Append(',');
            first = false;
            builder.Append('"').Append(name).Append("\":[{\"hooks\":[{\"type\":\"command\",\"command\":\"\\\"$AIDESK_HOOK\\\" claude ")
                .Append(name).Append("\",\"timeout\":5}]}]");
        }
        builder.Append("}}");
        return builder.ToString();
    }
}
