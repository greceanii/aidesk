// aidesk-fixture.exe <mode> [options]
//
// The fixture program the spike runs inside its sessions instead of a real
// CLI. Every mode prints only invented text, never anything of the user's.
//
//   stream [bytesPerSecond=810] [seconds=0]   steady output (P-B of PERFORMANCE.md: 810 B/s)
//   wait                                      prints one line, then waits quietly for input or Ctrl+C
//   burst [megabytes=16]                      writes a burst as fast as it can, then a checksum line
//   signals [gapMs=1000]                      OSC 0/2, 9, 99, 777, BEL, OSC 7, 9;9, 133, 9;4, 7501 one after another
//   unicode                                   Cyrillic, emoji, wide and combining characters, box drawing
//   altscreen [seconds=5]                     enters the alternate screen, draws, leaves
//   keys [log]                                shows each console key event as Windows delivers it, also into log (23.10)
//   vtinput [log]                             the same with ENABLE_VIRTUAL_TERMINAL_INPUT, as MSYS2 / Git Bash reads (23.10)
//   modes                                     asks for win32-input-mode itself and reports the reply
//   hooks <count> [provider=claude]           starts aidesk-hook.exe <count> times, as a CLI would (23.13)
//   size                                      prints the console's columns and rows once, then exits (23.9)

using System.Diagnostics;
using System.Runtime.CompilerServices;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;

[assembly: DisableRuntimeMarshalling]

var mode = args.Length > 0 ? args[0] : "wait";
var stdout = Console.OpenStandardOutput();
Console.OutputEncoding = new UTF8Encoding(false);

void Write(string text)
{
    var bytes = Encoding.UTF8.GetBytes(text);
    stdout.Write(bytes);
    stdout.Flush();
}

int Arg(int index, int fallback) =>
    args.Length > index && int.TryParse(args[index], out var value) ? value : fallback;

switch (mode)
{
    case "stream":
        Stream(Arg(1, 810), Arg(2, 0));
        break;
    case "wait":
        Write("aidesk-fixture: waiting\r\n");
        WaitQuietly();
        break;
    case "burst":
        Burst(Arg(1, 16));
        break;
    case "signals":
        Signals(Arg(1, 1000));
        break;
    case "unicode":
        Write("Кириллица: съешь же ещё этих мягких французских булок.\r\n");
        Write("Emoji: 🙂 👍🏽 👨‍👩‍👧 🇲🇩\r\n");
        Write("Wide: 漢字かな 한국어 ｆｕｌｌｗｉｄｔｈ\r\n");
        Write("Combining: e\u0301 a\u0308 \u0438\u0306\r\n");
        Write("Box: ┌─┬─┐ │ │ │ └─┴─┘ ░▒▓█\r\n");
        Write("Ambiguous: ① ← → ★ ※\r\n");
        WaitQuietly();
        break;
    case "altscreen":
        Write("\x1b[?1049h\x1b[2J\x1b[H");
        Write("aidesk-fixture: alternate screen\r\n");
        for (var i = 0; i < 10; i++) Write($"\x1b[{i + 3};{i * 2 + 1}Hline {i}");
        Thread.Sleep(Arg(1, 5) * 1000);
        Write("\x1b[?1049l");
        Write("aidesk-fixture: back on the main screen\r\n");
        WaitQuietly();
        break;
    case "keys":
        Keys(args.Length > 1 ? args[1] : null, vtInput: false);
        break;
    case "vtinput":
        Keys(args.Length > 1 ? args[1] : null, vtInput: true);
        break;
    case "modes":
        Write("aidesk-fixture: TERM=" + Environment.GetEnvironmentVariable("TERM")
            + " TERM_PROGRAM=" + Environment.GetEnvironmentVariable("TERM_PROGRAM")
            + " WT_SESSION=" + (Environment.GetEnvironmentVariable("WT_SESSION") is null ? "(unset)" : "(set)") + "\r\n");
        Write("aidesk-fixture: console input mode = 0x" + ConsoleInputMode().ToString("X") + "\r\n");
        WaitQuietly();
        break;
    case "size":
        // What the program sees after a resize: the console's window, not the buffer.
        Write($"aidesk-fixture: size cols={Console.WindowWidth} rows={Console.WindowHeight}\r\n");
        break;
    case "hooks":
        Hooks(Arg(1, 20), args.Length > 2 ? args[2] : "claude");
        WaitQuietly();
        break;
    default:
        Write($"aidesk-fixture: unknown mode {mode}\r\n");
        return 2;
}
return 0;

void Stream(int bytesPerSecond, int seconds)
{
    // Lines of ~81 bytes; 10 a second is 810 B/s.
    const string Line = "aidesk-fixture stream ............................................. line ";
    var lineBytes = Line.Length + 10;
    var linesPerSecond = Math.Max(1, bytesPerSecond / lineBytes);
    var interval = TimeSpan.FromSeconds(1.0 / linesPerSecond);
    var clock = Stopwatch.StartNew();
    var next = TimeSpan.Zero;
    for (long n = 0; seconds == 0 || clock.Elapsed.TotalSeconds < seconds; n++)
    {
        Write(Line + (n % 100000000).ToString("D8") + "\r\n");
        next += interval;
        var wait = next - clock.Elapsed;
        if (wait > TimeSpan.Zero) Thread.Sleep(wait);
    }
    WaitQuietly();
}

void Burst(int megabytes)
{
    var total = (long)megabytes * 1024 * 1024;
    var block = new byte[64 * 1024];
    var text = "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ ._-\r\n"u8;
    for (var i = 0; i < block.Length; i++) block[i] = text[i % text.Length];
    using var hash = IncrementalHash.CreateHash(HashAlgorithmName.SHA256);
    var clock = Stopwatch.StartNew();
    long written = 0;
    while (written < total)
    {
        var count = (int)Math.Min(block.Length, total - written);
        stdout.Write(block, 0, count);
        hash.AppendData(block, 0, count);
        written += count;
    }
    stdout.Flush();
    var seconds = clock.Elapsed.TotalSeconds;
    Write($"\r\naidesk-fixture: burst done bytes={written} seconds={seconds:0.000} sha256={Convert.ToHexStringLower(hash.GetHashAndReset())[..16]}\r\n");
    WaitQuietly();
}

void Signals(int gapMs)
{
    // One per gap (a second by default), so the app's log shows which arrive.
    (string Name, string Sequence)[] signals =
    [
        ("OSC 0 title", "\u001b]0;fixture title zero\u0007"),
        ("OSC 2 title", "\u001b]2;fixture title two\u001b\\"),
        ("OSC 9 notify", "\u001b]9;fixture notification nine\u0007"),
        ("OSC 99 notify", "\u001b]99;i=1:d=0;fixture title 99\u001b\\\u001b]99;i=1:p=body;fixture body 99\u001b\\"),
        ("OSC 777 notify", "\u001b]777;notify;fixture title 777;fixture body 777\u0007"),
        ("BEL", "\u0007"),
        ("OSC 7 cwd", "\u001b]7;file://localhost/C:/fixtures/osc7\u001b\\"),
        ("OSC 9;9 cwd", "\u001b]9;9;C:\\fixtures\\osc99\u001b\\"),
        ("OSC 133 prompt", "\u001b]133;A\u0007fixture$ \u001b]133;B\u0007"),
        ("OSC 133 command", "\u001b]133;C\u0007fixture output\r\n\u001b]133;D;0\u0007"),
        ("OSC 9;4 progress", "\u001b]9;4;1;40\u0007"),
        ("OSC 9;4 progress end", "\u001b]9;4;0\u0007"),
        ("OSC 7501 status", "\u001b]7501;state=working:app=aidesk-fixture\u0007"),
        ("OSC 7501 blocked", "\u001b]7501;state=blocked:kind=permission:app=aidesk-fixture:msg=QXBwbHk/\u001b\\"),
    ];
    foreach (var (name, sequence) in signals)
    {
        Write($"aidesk-fixture: sending {name}\r\n");
        Write(sequence);
        Thread.Sleep(gapMs);
    }
    Write("aidesk-fixture: signals done\r\n");
    WaitQuietly();
}

void Hooks(int count, string provider)
{
    var hook = Path.Combine(AppContext.BaseDirectory, "aidesk-hook.exe");
    Write($"aidesk-fixture: starting {hook} {count} times\r\n");
    string[] events = provider == "claude"
        ? ["SessionStart", "UserPromptSubmit", "PermissionRequest", "PostToolUse", "Stop"]
        : ["SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "Stop"];
    var times = new List<double>();
    for (var i = 0; i < count; i++)
    {
        var name = events[i % events.Length];
        var payload = $$"""{"hook_event_name":"{{name}}","session_id":"fixture","tool_name":"Bash","prompt":"never forwarded","background_tasks":[]}""";
        var start = Stopwatch.StartNew();
        using var process = Process.Start(new ProcessStartInfo(hook, [provider, name])
        {
            RedirectStandardInput = true,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            UseShellExecute = false,
            CreateNoWindow = true,
        })!;
        process.StandardInput.Write(payload);
        process.StandardInput.Close();
        var output = process.StandardOutput.ReadToEnd() + process.StandardError.ReadToEnd();
        process.WaitForExit();
        times.Add(start.Elapsed.TotalMilliseconds);
        if (output.Length > 0 || process.ExitCode != 0) Write($"aidesk-fixture: hook {i} exit={process.ExitCode} output={output.Length} bytes\r\n");
        Thread.Sleep(50);
    }
    times.Sort();
    Write($"aidesk-fixture: hooks done count={count} process-ms p50={times[times.Count / 2]:0.0} max={times[^1]:0.0}\r\n");
}

void WaitQuietly()
{
    // Blocks on stdin without spinning: zero CPU while nothing happens.
    try
    {
        var stdin = Console.OpenStandardInput();
        var buffer = new byte[256];
        while (stdin.Read(buffer, 0, buffer.Length) > 0) { }
    }
    catch (IOException)
    {
    }
}

void Keys(string? logPath, bool vtInput)
{
    using var log = logPath is null ? null : new StreamWriter(logPath, append: false, new UTF8Encoding(false)) { AutoFlush = true };
    if (!OperatingSystem.IsWindows())
    {
        Write("aidesk-fixture: keys needs Windows\r\n");
        return;
    }
    var input = Native.GetStdHandle(-10);
    Native.GetConsoleMode(input, out var original);
    // Raw: no line input, no echo, no processed Ctrl+C, so every key arrives.
    // With vtInput the console turns keys into VT text itself (0x200), as for Git Bash.
    Native.SetConsoleMode(input, (original & ~0x0007u) | (vtInput ? 0x0200u : 0));
    Write($"aidesk-fixture: {(vtInput ? "vtinput" : "keys")} — press keys; Ctrl+D twice to leave\r\n");
    var records = new Native.InputRecord[16];
    var lastCtrlD = false;
    while (true)
    {
        if (!Native.ReadConsoleInputW(input, records, (uint)records.Length, out var read)) break;
        for (var i = 0; i < read; i++)
        {
            if (records[i].EventType != 1) continue;
            var key = records[i].Key;
            var ch = (char)key.UnicodeChar;
            var shown = ch switch { < ' ' => $"^{(char)(ch + '@')}", '\x7f' => "DEL", _ => ch.ToString() };
            var line = $"key down={key.KeyDown} vk=0x{key.VirtualKeyCode:X2} sc=0x{key.VirtualScanCode:X2} ch=U+{(int)ch:X4} '{(ch == 0 ? "" : shown)}' state=0x{key.ControlKeyState:X3} repeat={key.RepeatCount}";
            Write(line + "\r\n");
            log?.WriteLine(line);
            if (key.KeyDown != 0 && ch == '\x04')
            {
                if (lastCtrlD) { Native.SetConsoleMode(input, original); return; }
                lastCtrlD = true;
            }
            else if (key.KeyDown != 0)
            {
                lastCtrlD = false;
            }
        }
    }
    Native.SetConsoleMode(input, original);
}

uint ConsoleInputMode()
{
    if (!OperatingSystem.IsWindows()) return 0;
    Native.GetConsoleMode(Native.GetStdHandle(-10), out var value);
    return value;
}

static partial class Native
{
    [StructLayout(LayoutKind.Sequential)]
    public struct KeyEventRecord
    {
        public int KeyDown;
        public ushort RepeatCount;
        public ushort VirtualKeyCode;
        public ushort VirtualScanCode;
        public ushort UnicodeChar;
        public uint ControlKeyState;
    }

    [StructLayout(LayoutKind.Explicit, Size = 20)]
    public struct InputRecord
    {
        [FieldOffset(0)] public ushort EventType;
        [FieldOffset(4)] public KeyEventRecord Key;
    }

    [LibraryImport("kernel32.dll", SetLastError = true)]
    public static partial nint GetStdHandle(int handle);

    [LibraryImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static partial bool GetConsoleMode(nint handle, out uint mode);

    [LibraryImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static partial bool SetConsoleMode(nint handle, uint mode);

    [LibraryImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static partial bool ReadConsoleInputW(nint handle, [Out] InputRecord[] buffer, uint length, out uint read);
}
