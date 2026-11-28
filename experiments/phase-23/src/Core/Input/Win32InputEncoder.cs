using System.Globalization;
using System.Text;

namespace AIDesk.Spike.Core.Input;

/// <summary>The modifier and lock state of a key event, as Windows' <c>KEY_EVENT_RECORD.dwControlKeyState</c>.</summary>
[Flags]
public enum ControlKeyState : uint
{
    None = 0,
    RightAlt = 0x0001,
    LeftAlt = 0x0002,
    RightCtrl = 0x0004,
    LeftCtrl = 0x0008,
    Shift = 0x0010,
    NumLock = 0x0020,
    ScrollLock = 0x0040,
    CapsLock = 0x0080,
    Enhanced = 0x0100,
}

/// <summary>One key going down or up, with what Windows knows about it.</summary>
/// <param name="VirtualKey">The VK_ code.</param>
/// <param name="ScanCode">The hardware scan code.</param>
/// <param name="Character">The UTF-16 unit the key produces with the current layout, 0 for none.</param>
/// <param name="KeyDown">True on press (and autorepeat), false on release.</param>
/// <param name="State">The modifiers and locks.</param>
/// <param name="RepeatCount">Windows' repeat count, at least 1.</param>
public readonly record struct Win32KeyEvent(
    ushort VirtualKey, ushort ScanCode, char Character, bool KeyDown, ControlKeyState State, ushort RepeatCount = 1);

/// <summary>
/// win32-input-mode (microsoft/terminal, doc/specs/#4999): once ConPTY asks for
/// it with <c>CSI ? 9001 h</c>, every key event goes to it as
/// <c>CSI Vk ; Sc ; Uc ; Kd ; Cs ; Rc _</c> and ConPTY hands the program a real
/// <c>KEY_EVENT_RECORD</c>. That is the only way Shift+Enter, Ctrl+Enter or a
/// lone Esc reach a console program exactly (RISKS Q54). All six parameters
/// are always written: the spec's defaults then never matter.
/// </summary>
public static class Win32InputEncoder
{
    public static string Encode(in Win32KeyEvent key)
    {
        var builder = new StringBuilder(24);
        builder.Append("\x1b[");
        builder.Append(key.VirtualKey.ToString(CultureInfo.InvariantCulture)).Append(';');
        builder.Append(key.ScanCode.ToString(CultureInfo.InvariantCulture)).Append(';');
        builder.Append(((int)key.Character).ToString(CultureInfo.InvariantCulture)).Append(';');
        builder.Append(key.KeyDown ? '1' : '0').Append(';');
        builder.Append(((uint)key.State).ToString(CultureInfo.InvariantCulture)).Append(';');
        builder.Append(Math.Max((ushort)1, key.RepeatCount).ToString(CultureInfo.InvariantCulture));
        builder.Append('_');
        return builder.ToString();
    }

    /// <summary>A press and its release, as a paste of one character is sent.</summary>
    public static string EncodeCharacter(char character)
    {
        var down = new Win32KeyEvent(0, 0, character, true, ControlKeyState.None);
        return Encode(down) + Encode(down with { KeyDown = false });
    }

    /// <summary>
    /// Parses one sequence back; the fixture program and the tests use it to
    /// check what was sent. Returns false for anything else.
    /// </summary>
    public static bool TryDecode(ReadOnlySpan<char> text, out Win32KeyEvent key)
    {
        key = default;
        if (text.Length < 4 || text[0] != '\x1b' || text[1] != '[' || text[^1] != '_') return false;
        Span<uint> values = [0, 0, 0, 0, 0, 1];
        var body = text[2..^1];
        var index = 0;
        foreach (var range in body.Split(';'))
        {
            if (index >= values.Length) return false;
            var part = body[range];
            if (part.Length > 0 && !uint.TryParse(part, NumberStyles.None, CultureInfo.InvariantCulture, out values[index]))
            {
                return false;
            }
            index++;
        }
        key = new Win32KeyEvent((ushort)values[0], (ushort)values[1], (char)values[2], values[3] != 0,
            (ControlKeyState)values[4], (ushort)values[5]);
        return true;
    }
}
