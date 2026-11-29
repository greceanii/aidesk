using System.Runtime.CompilerServices;
using System.Runtime.InteropServices;

namespace AIDesk.Spike.Core.Vt;

/// <summary>
/// Hand-written bindings to libghostty-vt 1.0.2 (include/ghostty/vt/*.h of the
/// release in vendor.json). Only what the spike uses. No reflection, no
/// marshalling of managed types: every call is blittable, so Native AOT keeps
/// them as direct calls. Enums in the C API are 4-byte ints.
/// </summary>
public static unsafe partial class GhosttyVt
{
    public const string Library = "ghostty-vt";

    public const int Success = 0;
    public const int OutOfSpace = -3;
    public const int NoValue = -4;

    // --- terminal.h: GhosttyTerminalOption ---
    public const int OptUserData = 1;
    public const int OptWritePty = 2;
    public const int OptBell = 3;
    public const int OptTitleChanged = 6;
    public const int OptColorForeground = 12;
    public const int OptColorBackground = 13;
    public const int OptColorCursor = 14;
    public const int OptColorPalette = 15;
    public const int OptPwdChanged = 26;
    public const int OptScrollbackMaxBytes = 28;
    public const int OptDesktopNotification = 30;
    public const int OptProgressReport = 31;
    public const int OptUnknownSequence = 36;
    public const int OptUnknownMaxBytes = 37;
    public const int OptSemanticPrompt = 43;
    public const int OptProgramStatus = 47;

    // --- terminal.h: GhosttyTerminalData ---
    public const int DataCols = 1;
    public const int DataRows = 2;
    public const int DataCursorX = 3;
    public const int DataCursorY = 4;
    public const int DataActiveScreen = 6;
    public const int DataTitle = 12;
    public const int DataPwd = 13;
    public const int DataTotalRows = 14;
    public const int DataScrollbackRows = 15;
    public const int DataMemoryUsage = 42;

    // --- render.h ---
    public const int StateDirty = 3;
    public const int StateRowIterator = 4;
    public const int StateCursor = 18;
    public const int StateColors = 19;
    public const int RowDirty = 1;
    public const int RowCells = 3;
    public const int CellStyle = 2;
    public const int CellGraphemesLen = 3;
    public const int CellBgColor = 5;
    public const int CellFgColor = 6;
    public const int CellGraphemesUtf8 = 9;

    public const int DirtyFalse = 0;
    public const int DirtyPartial = 1;
    public const int DirtyFull = 2;

    [LibraryImport(Library, EntryPoint = "ghostty_terminal_new")]
    public static partial int TerminalNew(nint allocator, out nint terminal, ushort cols, ushort rows);

    [LibraryImport(Library, EntryPoint = "ghostty_terminal_free")]
    public static partial void TerminalFree(nint terminal);

    [LibraryImport(Library, EntryPoint = "ghostty_terminal_resize")]
    public static partial int TerminalResize(nint terminal, ushort cols, ushort rows, uint cellWidthPx, uint cellHeightPx);

    [LibraryImport(Library, EntryPoint = "ghostty_terminal_set")]
    public static partial int TerminalSet(nint terminal, int option, void* value);

    [LibraryImport(Library, EntryPoint = "ghostty_terminal_get")]
    public static partial int TerminalGet(nint terminal, int data, void* output);

    [LibraryImport(Library, EntryPoint = "ghostty_terminal_vt_write")]
    public static partial void TerminalVtWrite(nint terminal, byte* data, nuint length);

    [LibraryImport(Library, EntryPoint = "ghostty_render_state_new")]
    public static partial int RenderStateNew(nint allocator, out nint state);

    [LibraryImport(Library, EntryPoint = "ghostty_render_state_free")]
    public static partial void RenderStateFree(nint state);

    [LibraryImport(Library, EntryPoint = "ghostty_render_state_update")]
    public static partial int RenderStateUpdate(nint state, nint terminal);

    [LibraryImport(Library, EntryPoint = "ghostty_render_state_get")]
    public static partial int RenderStateGet(nint state, int data, void* output);

    [LibraryImport(Library, EntryPoint = "ghostty_render_state_row_iterator_new")]
    public static partial int RowIteratorNew(nint allocator, out nint iterator);

    [LibraryImport(Library, EntryPoint = "ghostty_render_state_row_iterator_free")]
    public static partial void RowIteratorFree(nint iterator);

    [LibraryImport(Library, EntryPoint = "ghostty_render_state_row_iterator_next")]
    [return: MarshalAs(UnmanagedType.U1)]
    public static partial bool RowIteratorNext(nint iterator);

    [LibraryImport(Library, EntryPoint = "ghostty_render_state_row_iterator_next_dirty")]
    [return: MarshalAs(UnmanagedType.U1)]
    public static partial bool RowIteratorNextDirty(nint iterator, out ushort y);

    [LibraryImport(Library, EntryPoint = "ghostty_render_state_clean")]
    public static partial int RenderStateClean(nint state);

    [LibraryImport(Library, EntryPoint = "ghostty_render_state_row_get")]
    public static partial int RowGet(nint iterator, int data, void* output);

    [LibraryImport(Library, EntryPoint = "ghostty_render_state_row_set")]
    public static partial int RowSet(nint iterator, int option, void* value);

    public const int RowOptDirty = 1;

    [LibraryImport(Library, EntryPoint = "ghostty_render_state_row_cells_new")]
    public static partial int RowCellsNew(nint allocator, out nint cells);

    [LibraryImport(Library, EntryPoint = "ghostty_render_state_row_cells_free")]
    public static partial void RowCellsFree(nint cells);

    [LibraryImport(Library, EntryPoint = "ghostty_render_state_row_cells_next")]
    [return: MarshalAs(UnmanagedType.U1)]
    public static partial bool RowCellsNext(nint cells);

    [LibraryImport(Library, EntryPoint = "ghostty_render_state_row_cells_get")]
    public static partial int RowCellsGet(nint cells, int data, void* output);

    // --- callback signatures (all cdecl; x64 has one convention anyway) ---
    // WritePty: void (*)(GhosttyTerminal, void* userdata, const uint8_t* data, size_t len)
    // Bell / TitleChanged / PwdChanged: void (*)(GhosttyTerminal, void* userdata)
    // DesktopNotification: void (*)(GhosttyTerminal, void*, const GhosttyDesktopNotification*)
    // UnknownSequence: void (*)(GhosttyTerminal, void*, const GhosttyTerminalUnknownSequence*)
}

[StructLayout(LayoutKind.Sequential)]
public struct GhosttyString
{
    public nint Ptr;
    public nuint Len;

    public readonly unsafe string Text() =>
        Ptr == 0 || Len == 0 ? "" : System.Text.Encoding.UTF8.GetString((byte*)Ptr, checked((int)Len));
}

[StructLayout(LayoutKind.Sequential)]
public struct GhosttyBuffer
{
    public nint Ptr;
    public nuint Cap;
    public nuint Len;
}

[StructLayout(LayoutKind.Sequential, Pack = 1)]
public struct GhosttyRgb
{
    public byte R, G, B;
    public readonly uint Argb => 0xFF000000u | ((uint)R << 16) | ((uint)G << 8) | B;
}

[StructLayout(LayoutKind.Sequential)]
public struct GhosttyDesktopNotification
{
    public GhosttyString Title;
    public GhosttyString Body;
}

/// <summary>GhosttyTerminalProgressReport (OSC 9;4): frozen, 8 bytes.</summary>
[StructLayout(LayoutKind.Sequential)]
public struct GhosttyProgressReport
{
    public int State;
    public sbyte Progress;
}

/// <summary>GhosttyTerminalSemanticPrompt (OSC 133): frozen, 48 bytes on 64-bit.</summary>
[StructLayout(LayoutKind.Sequential)]
public struct GhosttySemanticPrompt
{
    public int Kind;
    public int PromptKind;
    [MarshalAs(UnmanagedType.U1)] public bool HasExitCode;
    public int ExitCode;
    public GhosttyString Command;
    public GhosttyString Error;
}

/// <summary>GhosttyTerminalProgramStatus (OSC 7501): frozen, 80 bytes on 64-bit.</summary>
[StructLayout(LayoutKind.Sequential)]
public struct GhosttyProgramStatus
{
    public int State;
    public int Kind;
    public sbyte Progress;
    public GhosttyString Id;
    public GhosttyString App;
    public GhosttyString Title;
    public GhosttyString Message;
}

/// <summary>GhosttyTerminalUnknownSequence: a tag and a 128-byte union (OSC: truncated, content, terminator).</summary>
[StructLayout(LayoutKind.Explicit, Size = 136)]
public struct GhosttyUnknownSequence
{
    public const int TagApc = 0;
    public const int TagOsc = 1;

    [FieldOffset(0)] public int Tag;
    [FieldOffset(8)][MarshalAs(UnmanagedType.U1)] public bool Truncated;
    [FieldOffset(16)] public GhosttyString Content;
    [FieldOffset(32)] public int Terminator;
}

/// <summary>GhosttyRenderStateCursor: a sized struct, <c>Size</c> set by the caller.</summary>
[StructLayout(LayoutKind.Sequential)]
public struct GhosttyRenderCursor
{
    public nuint Size;
    [MarshalAs(UnmanagedType.U1)] public bool ViewportHasValue;
    public ushort X;
    public ushort Y;
    [MarshalAs(UnmanagedType.U1)] public bool WideTail;
    [MarshalAs(UnmanagedType.U1)] public bool Visible;
    [MarshalAs(UnmanagedType.U1)] public bool Blinking;
    [MarshalAs(UnmanagedType.U1)] public bool PasswordInput;
    public int VisualStyle;

    public static GhosttyRenderCursor Create() => new() { Size = (nuint)Unsafe.SizeOf<GhosttyRenderCursor>() };
}

/// <summary>GhosttyRenderStateColors: a sized struct; the palette is 256 RGB triples.</summary>
[StructLayout(LayoutKind.Sequential)]
public unsafe struct GhosttyRenderColors
{
    public nuint Size;
    public GhosttyRgb Background;
    public GhosttyRgb Foreground;
    public GhosttyRgb Cursor;
    [MarshalAs(UnmanagedType.U1)] public bool CursorHasValue;
    public fixed byte Palette[256 * 3];

    public static GhosttyRenderColors Create() => new() { Size = (nuint)sizeof(GhosttyRenderColors) };
}

/// <summary>GhosttyStyleColor: a tag (none / palette / rgb) and a 3-byte union.</summary>
[StructLayout(LayoutKind.Sequential, Pack = 1)]
public struct GhosttyStyleColor
{
    public byte Tag;
    public byte A, B, C;
}

[StructLayout(LayoutKind.Sequential)]
public struct GhosttyStyle
{
    public GhosttyStyleColor Foreground;
    public GhosttyStyleColor Background;
    public GhosttyStyleColor Underline;
    public ushort Flags;
    public ushort Reserved;

    public const ushort Bold = 1, Italic = 2, Faint = 4, Blink = 8, Inverse = 16, Invisible = 32, Strikethrough = 64;

    public readonly int UnderlineStyle => (Flags >> 8) & 0x7;
}

/// <summary>
/// GhosttyTerminalMemoryUsage (terminal.h), a sized struct: Size must be set
/// before ghostty_terminal_get, or it returns GHOSTTY_INVALID_VALUE (-2).
/// </summary>
[StructLayout(LayoutKind.Sequential)]
public struct GhosttyMemoryUsage
{
    public nuint Size;
    public byte CompressionSupported;
    public ulong PrimaryPages, PrimaryVirtualBytes, PrimaryResidentBytes, PrimaryCompressedPages, PrimaryCompressedBytes, PrimaryImageBytes;
    public ulong AlternatePages, AlternateVirtualBytes, AlternateResidentBytes, AlternateCompressedPages, AlternateCompressedBytes, AlternateImageBytes;
}
