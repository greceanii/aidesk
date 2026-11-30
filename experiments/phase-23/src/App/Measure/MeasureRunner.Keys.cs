using System.Diagnostics;
using System.Globalization;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using AIDesk.Spike.App.Sessions;
using AIDesk.Spike.App.Views;
using AIDesk.Spike.Core.Input;
using Windows.System;

namespace AIDesk.Spike.App.Measure;

/// <summary>Step 23.10: the key matrix and the keyboard modes the CLIs ask for.</summary>
internal sealed partial class MeasureRunner
{
    /// <summary>One check: the key events a user's keys give, and what a VT terminal sends for them.</summary>
    sealed record KeyCase(string Name, Win32KeyEvent[] Keys, string Vt);

    const ControlKeyState ShiftKey = ControlKeyState.Shift, CtrlKey = ControlKeyState.LeftCtrl, AltKey = ControlKeyState.LeftAlt,
        Extended = ControlKeyState.Enhanced;

    static Win32KeyEvent Press(ushort vk, ushort scan, char character, ControlKeyState state = ControlKeyState.None) =>
        new(vk, scan, character, true, state);

    /// <summary>A key of the view's own VT table, so the VT side checks what TerminalView really sends.</summary>
    static KeyCase Special(string name, VirtualKey key, ushort scan, char character, ControlKeyState state)
    {
        var vt = TerminalView.VtKey(key, (state & CtrlKey) != 0, (state & ShiftKey) != 0, (state & AltKey) != 0) ?? "";
        return new KeyCase(name, [Press((ushort)key, scan, character, state)], vt);
    }

    /// <summary>The keys of the 23.10 matrix, with the codes a US / Russian keyboard gives on Windows.</summary>
    static IEnumerable<KeyCase> KeyCases23()
    {
        yield return Special("enter", VirtualKey.Enter, 0x1C, '\r', 0);
        yield return Special("shift_enter", VirtualKey.Enter, 0x1C, '\r', ShiftKey);
        yield return Special("ctrl_enter", VirtualKey.Enter, 0x1C, '\n', CtrlKey);
        yield return Special("alt_enter", VirtualKey.Enter, 0x1C, '\r', AltKey);
        yield return new KeyCase("backslash_enter", [Press(0xDC, 0x2B, '\\'), Press(0x0D, 0x1C, '\r')], "\\\r");
        yield return Special("esc", VirtualKey.Escape, 0x01, '\x1b', 0);
        foreach (var (letter, scan) in new[] { ('C', 0x2E), ('A', 0x1E), ('E', 0x12), ('L', 0x26), ('R', 0x13), ('U', 0x16), ('W', 0x11), ('Z', 0x2C) })
        {
            var control = (char)(letter - '@');
            yield return new KeyCase($"ctrl_{char.ToLowerInvariant(letter)}", [Press(letter, (ushort)scan, control, CtrlKey)], control.ToString());
        }
        foreach (var (letter, scan) in new[] { ('B', 0x30), ('F', 0x21) })
        {
            var lower = char.ToLowerInvariant(letter);
            yield return new KeyCase($"alt_{lower}", [Press(letter, (ushort)scan, lower, AltKey)], "\x1b" + lower);
        }
        (string Name, VirtualKey Key, ushort Scan)[] moves =
            [("up", VirtualKey.Up, 0x48), ("down", VirtualKey.Down, 0x50), ("left", VirtualKey.Left, 0x4B), ("right", VirtualKey.Right, 0x4D),
             ("home", VirtualKey.Home, 0x47), ("end", VirtualKey.End, 0x4F)];
        foreach (var (name, key, scan) in moves)
        {
            yield return Special(name, key, scan, '\0', Extended);
            yield return Special("shift_" + name, key, scan, '\0', Extended | ShiftKey);
            yield return Special("ctrl_" + name, key, scan, '\0', Extended | CtrlKey);
            yield return Special("alt_" + name, key, scan, '\0', Extended | AltKey);
        }
        yield return Special("tab", VirtualKey.Tab, 0x0F, '\t', 0);
        yield return Special("shift_tab", VirtualKey.Tab, 0x0F, '\t', ShiftKey);
        yield return Special("backspace", VirtualKey.Back, 0x0E, '\b', 0);
        yield return Special("ctrl_backspace", VirtualKey.Back, 0x0E, '\x7f', CtrlKey);
        yield return Special("delete", VirtualKey.Delete, 0x53, '\0', Extended);
        // "привет" on the Russian layout: the keys G H B D T N.
        yield return new KeyCase("cyrillic",
            [Press(0x47, 0x22, 'п'), Press(0x48, 0x23, 'р'), Press(0x42, 0x30, 'и'), Press(0x44, 0x20, 'в'), Press(0x54, 0x14, 'е'), Press(0x4E, 0x31, 'т')],
            "привет");
        // Win+. and an IME give text without a key: the view sends each UTF-16 unit as a key of VK 0.
        yield return new KeyCase("emoji_text", [.. "🙂".Select(unit => Press(0, 0, unit))], "🙂");
    }

    static readonly Regex KeyLine = new(@"^key down=(\S+) vk=0x([0-9A-F]+) sc=0x([0-9A-F]+) ch=U\+([0-9A-F]+) .* state=0x([0-9A-F]+)", RegexOptions.CultureInvariant);

    readonly record struct SeenKey(ushort Vk, ushort Scan, char Character, ControlKeyState State)
    {
        public override string ToString() =>
            $"vk={Vk:X2} sc={Scan:X2} ch={(int)Character:X4} mods={Mods(State)}";
    }

    /// <summary>Shift, Ctrl and Alt, without left / right, the locks and the extended flag.</summary>
    static string Mods(ControlKeyState state)
    {
        var text = ((state & ControlKeyState.Shift) != 0 ? "S" : "") +
            ((state & (ControlKeyState.LeftCtrl | ControlKeyState.RightCtrl)) != 0 ? "C" : "") +
            ((state & (ControlKeyState.LeftAlt | ControlKeyState.RightAlt)) != 0 ? "A" : "");
        return text.Length == 0 ? "-" : text;
    }

    static bool IsModifierKey(ushort vk) => vk is 0x10 or 0x11 or 0x12 or 0x14 or 0x5B or 0x5C or (>= 0xA0 and <= 0xA5);

    /// <summary>The key-down events of the fixture's log after line <paramref name="from"/>, modifier keys left out.</summary>
    static List<SeenKey> ReadKeys(string path, int from, out int lines)
    {
        var result = new List<SeenKey>();
        lines = 0;
        if (!File.Exists(path)) return result;
        string text;
        using (var stream = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
        using (var reader = new StreamReader(stream, Encoding.UTF8)) text = reader.ReadToEnd();
        var all = text.Split('\n', StringSplitOptions.RemoveEmptyEntries);
        lines = all.Length;
        foreach (var line in all.Skip(from))
        {
            var match = KeyLine.Match(line.TrimEnd('\r'));
            if (!match.Success || match.Groups[1].Value is not ("1" or "True")) continue;
            var vk = ushort.Parse(match.Groups[2].Value, NumberStyles.HexNumber, CultureInfo.InvariantCulture);
            if (IsModifierKey(vk)) continue;
            result.Add(new SeenKey(vk,
                ushort.Parse(match.Groups[3].Value, NumberStyles.HexNumber, CultureInfo.InvariantCulture),
                (char)ushort.Parse(match.Groups[4].Value, NumberStyles.HexNumber, CultureInfo.InvariantCulture),
                (ControlKeyState)uint.Parse(match.Groups[5].Value, NumberStyles.HexNumber, CultureInfo.InvariantCulture)));
        }
        return result;
    }

    async Task Keys()
    {
        var manager = window.StartManager();
        var failed = 0;
        report.Add("term", options.Term ?? "clean");
        report.Add("keys_sent_as", options.VtKeys ? "vt (as without win32-input-mode)" : "win32-input-mode when ConPTY asks for it");

        // TERM and the console's input mode as a program sees them.
        var modes = manager.Start(manager.Profile("fixture-modes"));
        var modesScreen = new ScreenReader(modes);
        // WaitFor tests the text without white space (build 12 and 13 waited for "Ctrl+D twice" and never saw it).
        await modesScreen.WaitFor(text => text.Contains("consoleinputmode"), TimeSpan.FromSeconds(10));
        foreach (var line in modesScreen.Text().Split('\n').Where(l => l.Contains("aidesk-fixture:")))
        {
            report.Add(line.Contains("TERM=") ? "fixture_env" : "fixture_console_input", line.Trim().Replace("aidesk-fixture: ", ""));
        }
        report.Add("modes_asked_at_start", string.Join(" ", modes.Modes.Log));
        modesScreen.Release();
        await CloseTree(manager, modes);

        var log = Path.Combine(manager.WorkFolder, $"keys-{Guid.NewGuid():N}.txt");
        var profile = manager.Profile("fixture-keys");
        var session = manager.Start(profile with { Command = profile.Command + $" \"{log}\"" });
        var screen = new ScreenReader(session);
        try
        {
            var ready = await screen.WaitFor(text => text.Contains("Ctrl+Dtwice"), TimeSpan.FromSeconds(10));
            var asked = Stopwatch.StartNew();
            while (!session.Modes.Win32InputMode && asked.Elapsed < TimeSpan.FromSeconds(3)) await Task.Delay(50);
            report.Add("fixture_ready", ready is null ? "FAIL" : $"pass {ready:0} ms");
            if (ready is null)
            {
                // Build 12 failed here on every run: what was on the screen, and was the fixture alive?
                report.Add("fixture_ready_screen", screen.Tail(6));
                report.Add("fixture_alive", IsAlive(session.Pid) ? "yes" : session.HasExited ? $"no, exit code {session.ExitCode}" : "no");
                report.Add("fixture_log", File.Exists(log) ? $"exists, {new FileInfo(log).Length} bytes" : "absent");
                report.Add("fixture_output_bytes", session.OutputBytes);
            }
            report.Add("win32_input_mode_asked", session.Modes.Win32InputMode.ToString());
            report.Add("modes_log", string.Join(" ", session.Modes.Log));
            report.Add("kitty_keyboard_pushes", session.Modes.KittyKeyboardPushes);
            if (ready is null) { failed++; return; }
            var win32 = !options.VtKeys && session.Modes.Win32InputMode;

            ReadKeys(log, 0, out var position);
            int passed = 0, total = 0;
            foreach (var check in KeyCases23())
            {
                total++;
                var expected = check.Keys.Select(k => new SeenKey(k.VirtualKey, k.ScanCode, k.Character, k.State)).ToList();
                var input = win32
                    ? string.Concat(check.Keys.Select(k => Win32InputEncoder.Encode(k) + Win32InputEncoder.Encode(k with { KeyDown = false })))
                    : check.Vt;
                session.Write(input);
                // A lone Esc on the VT side waits for ConPTY's own timeout, so
                // the wait is long; then a little more for anything extra.
                var clock = Stopwatch.StartNew();
                List<SeenKey> seen;
                int lines;
                do
                {
                    await Task.Delay(30);
                    seen = ReadKeys(log, position, out lines);
                }
                while (seen.Count < expected.Count && clock.Elapsed < TimeSpan.FromSeconds(2));
                await Task.Delay(150);
                seen = ReadKeys(log, position, out lines);
                position = lines;

                // vk, the character and Shift / Ctrl / Alt must match; the scan code is reported, not judged.
                var same = seen.Count == expected.Count && seen.Zip(expected).All(p =>
                    p.First.Vk == p.Second.Vk && p.First.Character == p.Second.Character && Mods(p.First.State) == Mods(p.Second.State));
                if (same)
                {
                    passed++;
                    var scans = seen.Zip(expected).All(p => p.First.Scan == p.Second.Scan);
                    report.Add($"key_{check.Name}", scans ? "pass" : "pass (scan code differs: " + string.Join(" | ", seen) + ")");
                }
                else
                {
                    report.Add($"key_{check.Name}", seen.Count == 0
                        ? "LOST: no key event"
                        : $"DIFFERS: got {string.Join(" | ", seen)}; sent {string.Join(" | ", expected)}");
                }
            }
            report.Add("keys_passed", $"{passed} of {total}");
            // Only the win32-input-mode run is judged: the VT run shows what plain VT loses.
            if (win32) failed += total - passed;

            // Ctrl+D twice leaves the fixture.
            var ctrlD = Press('D', 0x20, '\x04', CtrlKey);
            var leave = win32 ? Win32InputEncoder.Encode(ctrlD) + Win32InputEncoder.Encode(ctrlD with { KeyDown = false }) : "\x04";
            session.Write(leave + leave);
            var exit = Stopwatch.StartNew();
            while (IsAlive(session.Pid) && exit.Elapsed < TimeSpan.FromSeconds(3)) await Task.Delay(50);
            var left = !IsAlive(session.Pid);
            // As VT, ConPTY makes the key from the active layout (a Russian one gives no D): compared, not counted.
            report.Add("ctrl_d_twice_leaves", left ? $"pass {exit.Elapsed.TotalMilliseconds:0} ms" : win32 ? "FAIL" : "differs (VT, not counted)");
            if (!left && win32) failed++;
            if (win32) await VtInputChecks(manager);
        }
        finally
        {
            screen.Release();
            var closed = await CloseTree(manager, session);
            report.Add("keys_closed", closed.Text);
            if (closed.Left > 0) failed++;
            try { File.Delete(log); } catch (IOException) { }
            report.Add("checks_failed", failed);
            report.Note("the keys a real keyboard gives through TerminalView, image paste and drag-and-drop are checked by the user, by hand");
            if (failed > 0) Environment.ExitCode = 2;
        }
    }

    /// <summary>
    /// A program that asks the console for VT input (ENABLE_VIRTUAL_TERMINAL_INPUT,
    /// as MSYS2 / Git Bash does) gets the text conhost makes of the key events,
    /// not the events. Git Bash lost a typed emoji on the built-in ConPTY (23.9,
    /// and the user's check on build 14) while the raw reader got it whole: this
    /// shows what each ConPTY makes of the same keys. Reported, not judged.
    /// </summary>
    async Task VtInputChecks(SessionManager manager)
    {
        var log = Path.Combine(manager.WorkFolder, $"vtinput-{Guid.NewGuid():N}.txt");
        var profile = manager.Profile("fixture-keys");
        var session = manager.Start(profile with { Command = profile.Command.Replace("\" keys", "\" vtinput") + $" \"{log}\"" });
        var screen = new ScreenReader(session);
        try
        {
            var ready = await screen.WaitFor(text => text.Contains("vtinput") && text.Contains("Ctrl+Dtwice"), TimeSpan.FromSeconds(10));
            if (ready is null) { report.Add("vtinput_ready", "FAIL: " + screen.Tail(3)); return; }
            ReadKeys(log, 0, out var position);
            var cases = KeyCases23().Where(c => c.Name is "emoji_text" or "cyrillic" or "enter" or "shift_enter" or "ctrl_enter" or "alt_enter" or "esc" or "alt_b" or "up" or "ctrl_left" or "shift_tab");
            foreach (var check in cases)
            {
                session.Write(string.Concat(check.Keys.Select(k => Win32InputEncoder.Encode(k) + Win32InputEncoder.Encode(k with { KeyDown = false }))));
                await Task.Delay(check.Name == "esc" ? 900 : 400);
                var seen = ReadKeys(log, position, out var lines);
                position = lines;
                var text = string.Concat(seen.Select(k => k.Character));
                var shown = text.Length == 0 ? "nothing" : string.Join(" ", text.Select(c => $"U+{(int)c:X4}"));
                var expectedText = string.Concat(check.Keys.Select(k => k.Character));
                var verdict = check.Name is "emoji_text" or "cyrillic"
                    ? (text == expectedText ? "whole" : "BROKEN") + ": "
                    : "";
                report.Add($"vtinput_{check.Name}", verdict + shown);
            }
        }
        finally
        {
            screen.Release();
            await CloseTree(manager, session);
            try { File.Delete(log); } catch (IOException) { }
        }
    }

    /// <summary>
    /// Claude Code and Codex in a folder they already trust (the user's choice
    /// on 2026-11-29): which keyboard modes they ask for, with the variables
    /// ConPTY gives and with the Mac's. No prompt is typed: nothing goes to a
    /// model. The screen is read only for a trust question, never stored.
    /// </summary>
    async Task CliModes()
    {
        var manager = window.StartManager();
        if (options.CliFolder is null || !Directory.Exists(options.CliFolder))
        {
            report.Add("error", "needs --cli-folder <a folder both CLIs already trust>");
            Environment.ExitCode = 2;
            return;
        }
        var before = ConfigHashes();
        // codex-readonly: the sandbox and approvals given on the command line,
        // which should make Codex skip its folder question without writing config.toml.
        try
        {
            foreach (var id in new[] { "claude", "codex", "codex-readonly" })
            {
                var found = LaunchProfiles.Find(manager.Profile(id).Provider ?? id);
                if (found is null) { report.Add(id, "skipped: not on PATH"); continue; }
                report.Add($"{id}_path_kind", found.IsShim ? "cmd shim" : "exe");
                foreach (var term in new[] { "clean", "mac" })
                {
                    manager.UseTerm(term);
                    var key = $"{id}_{term}";
                    var session = manager.Start(manager.Profile(id));
                    var screen = new ScreenReader(session);
                    try
                    {
                        // Until it has drawn its screen: output, then 3 s of quiet, at most 40 s.
                        var clock = Stopwatch.StartNew();
                        var quiet = Stopwatch.StartNew();
                        long seen = 0;
                        while (clock.Elapsed < TimeSpan.FromSeconds(40))
                        {
                            await Task.Delay(100);
                            var now = session.OutputBytes;
                            if (now != seen) { seen = now; quiet.Restart(); }
                            else if (seen > 0 && quiet.Elapsed >= TimeSpan.FromSeconds(3)) break;
                        }
                        report.Add($"{key}_ready_ms", (clock.Elapsed - quiet.Elapsed).TotalMilliseconds, "ms");
                        report.Add($"{key}_modes", string.Join(" ", session.Modes.Log));
                        report.Add($"{key}_win32_input_mode", session.Modes.Win32InputMode.ToString());
                        report.Add($"{key}_kitty_pushes", session.Modes.KittyKeyboardPushes);
                        var text = screen.Text();
                        // Claude asks "Do you trust the files in this folder?"; Codex "allow Codex to work in this folder".
                        report.Add($"{key}_folder_question", Regex.IsMatch(text, @"trust|allow\s+codex|without\s+asking", RegexOptions.IgnoreCase).ToString());

                        // Leave as a user does: Ctrl+C twice (both CLIs quit on it with an empty input).
                        var ctrlC = Press('C', 0x2E, '\x03', CtrlKey);
                        var interrupt = session.Modes.Win32InputMode
                            ? Win32InputEncoder.Encode(ctrlC) + Win32InputEncoder.Encode(ctrlC with { KeyDown = false })
                            : "\x03";
                        session.Write(interrupt);
                        await Task.Delay(600);
                        session.Write(interrupt);
                        var exit = Stopwatch.StartNew();
                        while (IsAlive(session.Pid) && exit.Elapsed < TimeSpan.FromSeconds(8)) await Task.Delay(100);
                        report.Add($"{key}_ctrl_c_twice_quits", IsAlive(session.Pid) ? "no, closed by the app" : $"yes, {exit.Elapsed.TotalMilliseconds:0} ms");
                    }
                    finally
                    {
                        screen.Release();
                        var closed = await CloseTree(manager, session);
                        report.Add($"{key}_closed", closed.Text);
                    }
                }
            }
        }
        finally
        {
            // A failed start must not leave the rest of the run on another TERM.
            manager.UseTerm(options.Term);
        }
        var after = ConfigHashes();
        foreach (var (name, hash) in before)
        {
            var now = after[name];
            report.Add($"config {name}", hash == now ? $"unchanged {hash}" : $"CHANGED {hash} -> {now}");
        }
        report.Note("~/.claude.json is rewritten by Claude Code itself on every start (the Mac phases saw the same); the others must stay unchanged");
    }

    /// <summary>The first 16 hex digits of SHA-256 of the global CLI files 23.12 names, "absent" for a missing one.</summary>
    static Dictionary<string, string> ConfigHashes()
    {
        var home = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        var files = new[] { @".claude\settings.json", ".claude.json", @".codex\config.toml", @".codex\hooks.json" };
        var result = new Dictionary<string, string>();
        foreach (var file in files)
        {
            var path = Path.Combine(home, file);
            string value;
            try
            {
                using var stream = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
                value = Convert.ToHexStringLower(SHA256.HashData(stream))[..16];
            }
            catch (FileNotFoundException) { value = "absent"; }
            catch (DirectoryNotFoundException) { value = "absent"; }
            // Held without sharing by a CLI mid-write: noted, the run goes on.
            catch (Exception exception) when (exception is IOException or UnauthorizedAccessException) { value = "unreadable: " + exception.GetType().Name; }
            result["%USERPROFILE%\\" + file] = value;
        }
        return result;
    }

    /// <summary>Closes a session and waits up to 5 s for its whole tree, by PID (a disposed handle cannot tell).</summary>
    async Task<(int Left, string Text)> CloseTree(SessionManager manager, ConPtySession session)
    {
        var tree = session.JobProcessIds().Append(session.Pid).Distinct().ToList();
        await manager.CloseAsync(session);
        var closing = Stopwatch.StartNew();
        while (tree.Any(IsAlive) && closing.Elapsed < TimeSpan.FromSeconds(5)) await Task.Delay(50);
        var left = tree.Count(IsAlive);
        return (left, left == 0
            ? $"all {tree.Count} processes gone after {closing.Elapsed.TotalMilliseconds:0} ms"
            : $"{left} of {tree.Count} still running after 5 s");
    }
}
