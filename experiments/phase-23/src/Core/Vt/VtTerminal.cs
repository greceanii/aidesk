using System.Runtime.CompilerServices;
using System.Runtime.InteropServices;
using System.Text;

namespace AIDesk.Spike.Core.Vt;

/// <summary>One cell as the renderer needs it: text, colours (ARGB) and style flags.</summary>
public struct VtCell
{
    public string Text;
    public uint Foreground;
    public uint Background;
    public ushort Flags;
    public bool HasBackground;
}

/// <summary>
/// One terminal engine: a libghostty-vt terminal plus its render state. All
/// calls into one instance must be serialised; the owner holds <see cref="Gate"/>.
/// The reader thread only calls <see cref="Feed"/>; the UI thread only calls
/// <see cref="Snapshot"/> and <see cref="Resize"/>. The engine is native, so
/// a hidden session costs its grid and scrollback in native memory, not in the
/// managed heap (the 30-session gate counts both: private working set).
/// </summary>
public sealed unsafe class VtTerminal : IDisposable
{
    public readonly Lock Gate = new();

    nint terminal;
    nint renderState;
    nint rows;
    nint cells;
    GCHandle self;

    byte[] scratch = new byte[64];
    readonly Dictionary<ulong, string> interned = [];

    /// <summary>Bytes the terminal answers with (DA, DSR, ...): they go back to the PTY.</summary>
    public event Action<ReadOnlyMemory<byte>>? WriteBack;
    public event Action? Bell;
    public event Action? TitleChanged;
    public event Action? PwdChanged;
    public event Action<string, string>? DesktopNotification;
    /// <summary>OSC 9;4: the state (0 remove, 1 set, 2 error, 3 indeterminate, 4 pause) and the percent or -1.</summary>
    public event Action<int, int>? ProgressReport;
    /// <summary>OSC 133: the step (1 prompt, 2 input, 3 output, 4 end), the exit code if any, the command's length.</summary>
    public event Action<int, int?, int>? SemanticPrompt;
    /// <summary>OSC 7501: the state, the app name, the message's length.</summary>
    public event Action<int, string, int>? ProgramStatus;
    /// <summary>An OSC the engine does not implement: its number (the content is not kept).</summary>
    public event Action<string, bool>? UnknownOsc;

    public ushort Cols { get; private set; }
    public ushort Rows { get; private set; }

    public VtTerminal(ushort cols, ushort rows, nuint scrollbackBytes = 2 * 1024 * 1024)
    {
        Check(GhosttyVt.TerminalNew(0, out terminal, cols, rows), "terminal_new");
        Cols = cols;
        Rows = rows;

        self = GCHandle.Alloc(this);
        var userData = GCHandle.ToIntPtr(self);
        GhosttyVt.TerminalSet(terminal, GhosttyVt.OptUserData, (void*)userData);
        GhosttyVt.TerminalSet(terminal, GhosttyVt.OptScrollbackMaxBytes, &scrollbackBytes);
        GhosttyVt.TerminalSet(terminal, GhosttyVt.OptWritePty, (delegate* unmanaged<nint, nint, byte*, nuint, void>)&OnWritePty);
        GhosttyVt.TerminalSet(terminal, GhosttyVt.OptBell, (delegate* unmanaged<nint, nint, void>)&OnBell);
        GhosttyVt.TerminalSet(terminal, GhosttyVt.OptTitleChanged, (delegate* unmanaged<nint, nint, void>)&OnTitle);
        GhosttyVt.TerminalSet(terminal, GhosttyVt.OptPwdChanged, (delegate* unmanaged<nint, nint, void>)&OnPwd);
        GhosttyVt.TerminalSet(terminal, GhosttyVt.OptDesktopNotification,
            (delegate* unmanaged<nint, nint, GhosttyDesktopNotification*, void>)&OnNotification);
        GhosttyVt.TerminalSet(terminal, GhosttyVt.OptProgressReport,
            (delegate* unmanaged<nint, nint, GhosttyProgressReport*, void>)&OnProgress);
        GhosttyVt.TerminalSet(terminal, GhosttyVt.OptSemanticPrompt,
            (delegate* unmanaged<nint, nint, GhosttySemanticPrompt*, void>)&OnSemanticPrompt);
        GhosttyVt.TerminalSet(terminal, GhosttyVt.OptProgramStatus,
            (delegate* unmanaged<nint, nint, GhosttyProgramStatus*, void>)&OnProgramStatus);
        // Unknown OSCs: only the number is read, so a few bytes are enough.
        nuint unknownBytes = 16;
        GhosttyVt.TerminalSet(terminal, GhosttyVt.OptUnknownMaxBytes, &unknownBytes);
        GhosttyVt.TerminalSet(terminal, GhosttyVt.OptUnknownSequence,
            (delegate* unmanaged<nint, nint, GhosttyUnknownSequence*, void>)&OnUnknown);
    }

    /// <summary>Sets the default colours from the theme (ARGB; alpha ignored).</summary>
    public void SetColors(uint foreground, uint background, uint cursor)
    {
        var fg = Rgb(foreground);
        var bg = Rgb(background);
        var cu = Rgb(cursor);
        GhosttyVt.TerminalSet(terminal, GhosttyVt.OptColorForeground, &fg);
        GhosttyVt.TerminalSet(terminal, GhosttyVt.OptColorBackground, &bg);
        GhosttyVt.TerminalSet(terminal, GhosttyVt.OptColorCursor, &cu);
    }

    public void Feed(ReadOnlySpan<byte> data)
    {
        // Freed: native code would read a dangling handle.
        if (terminal == 0) return;
        fixed (byte* p = data) GhosttyVt.TerminalVtWrite(terminal, p, (nuint)data.Length);
        FedBytes += data.Length;
    }

    /// <summary>Bytes handed to the engine (under <see cref="Gate"/>): a hidden session is fed too.</summary>
    public long FedBytes { get; private set; }

    public void Resize(ushort cols, ushort rows, uint cellWidth, uint cellHeight)
    {
        if (cols == Cols && rows == Rows) return;
        Check(GhosttyVt.TerminalResize(terminal, cols, rows, cellWidth, cellHeight), "terminal_resize");
        Cols = cols;
        Rows = rows;
    }

    public string Title => GetString(GhosttyVt.DataTitle);
    public string Pwd => GetString(GhosttyVt.DataPwd);

    public ushort CursorX { get { ushort v = 0; GhosttyVt.TerminalGet(terminal, GhosttyVt.DataCursorX, &v); return v; } }
    public ushort CursorY { get { ushort v = 0; GhosttyVt.TerminalGet(terminal, GhosttyVt.DataCursorY, &v); return v; } }

    /// <summary>
    /// Physical bytes the engine holds for this terminal's pages, both screens
    /// (resident_bytes is the figure terminal.h says to budget against).
    /// </summary>
    public ulong MemoryUsage => MemoryUsageResult(out var bytes) == 0 ? bytes : 0;

    /// <summary>The engine's own result code for the memory query (0 = success).</summary>
    public int MemoryUsageResult(out ulong bytes)
    {
        var usage = MemoryUsageDetail(out var result);
        bytes = usage.PrimaryResidentBytes + usage.AlternateResidentBytes;
        return result;
    }

    public GhosttyMemoryUsage MemoryUsageDetail(out int result)
    {
        var usage = new GhosttyMemoryUsage { Size = (nuint)sizeof(GhosttyMemoryUsage) };
        result = GhosttyVt.TerminalGet(terminal, GhosttyVt.DataMemoryUsage, &usage);
        return usage;
    }

    public nuint ScrollbackRows
    {
        get { nuint v = 0; GhosttyVt.TerminalGet(terminal, GhosttyVt.DataScrollbackRows, &v); return v; }
    }

    /// <summary>Whether a view is attached: only then does the terminal have a render state.</summary>
    public bool HasRenderState => renderState != 0;

    /// <summary>
    /// Gives the terminal a render state for a view. A new render state is
    /// all dirty, so the first <see cref="Snapshot"/> after attaching copies
    /// the whole screen; a hidden session keeps none of this.
    /// </summary>
    public void AttachRender()
    {
        if (renderState != 0) return;
        Check(GhosttyVt.RenderStateNew(0, out renderState), "render_state_new");
        Check(GhosttyVt.RowIteratorNew(0, out rows), "row_iterator_new");
        Check(GhosttyVt.RowCellsNew(0, out cells), "row_cells_new");
    }

    public void DetachRender()
    {
        if (renderState == 0) return;
        GhosttyVt.RowCellsFree(cells);
        GhosttyVt.RowIteratorFree(rows);
        GhosttyVt.RenderStateFree(renderState);
        renderState = rows = cells = 0;
        interned.Clear();
    }

    /// <summary>
    /// Copies the changed rows into <paramref name="grid"/> (Cols × Rows,
    /// row-major) and marks them clean. Returns the dirty kind (0 none, 1
    /// partial, 2 full) and fills <paramref name="dirtyRows"/>.
    /// </summary>
    public int Snapshot(VtCell[] grid, bool[] dirtyRows, out GhosttyRenderCursor cursor, out GhosttyRenderColors colors)
    {
        if (renderState == 0) throw new InvalidOperationException("no view attached");
        Check(GhosttyVt.RenderStateUpdate(renderState, terminal), "render_state_update");
        int dirty = 0;
        GhosttyVt.RenderStateGet(renderState, GhosttyVt.StateDirty, &dirty);
        cursor = GhosttyRenderCursor.Create();
        colors = GhosttyRenderColors.Create();
        fixed (GhosttyRenderCursor* c = &cursor) GhosttyVt.RenderStateGet(renderState, GhosttyVt.StateCursor, c);
        fixed (GhosttyRenderColors* c = &colors) GhosttyVt.RenderStateGet(renderState, GhosttyVt.StateColors, c);
        Array.Clear(dirtyRows);
        if (dirty == GhosttyVt.DirtyFalse) return dirty;

        var rowsHandle = rows;
        GhosttyVt.RenderStateGet(renderState, GhosttyVt.StateRowIterator, &rowsHandle);
        var defaultFg = colors.Foreground.Argb;
        var defaultBg = colors.Background.Argb;
        // After a resize or a new render state every row counts, whatever
        // the per-row flags say.
        var all = dirty == GhosttyVt.DirtyFull;
        ushort next = 0;
        while (all ? GhosttyVt.RowIteratorNext(rowsHandle) : GhosttyVt.RowIteratorNextDirty(rowsHandle, out next))
        {
            var y = all ? next++ : next;
            if (y >= Rows) continue;
            dirtyRows[y] = true;
            var cellsHandle = cells;
            GhosttyVt.RowGet(rowsHandle, GhosttyVt.RowCells, &cellsHandle);
            var x = 0;
            while (x < Cols && GhosttyVt.RowCellsNext(cellsHandle))
            {
                ref var cell = ref grid[y * Cols + x];
                cell.Text = ReadText(cellsHandle);
                GhosttyStyle style = default;
                GhosttyVt.RowCellsGet(cellsHandle, GhosttyVt.CellStyle, &style);
                cell.Flags = style.Flags;
                GhosttyRgb rgb = default;
                cell.Foreground = GhosttyVt.RowCellsGet(cellsHandle, GhosttyVt.CellFgColor, &rgb) == 0 ? rgb.Argb : defaultFg;
                cell.HasBackground = GhosttyVt.RowCellsGet(cellsHandle, GhosttyVt.CellBgColor, &rgb) == 0;
                cell.Background = cell.HasBackground ? rgb.Argb : defaultBg;
                x++;
            }
            for (; x < Cols; x++) grid[y * Cols + x] = new VtCell { Text = "", Foreground = defaultFg, Background = defaultBg };
            byte clean = 0;
            GhosttyVt.RowSet(rowsHandle, GhosttyVt.RowOptDirty, &clean);
        }
        GhosttyVt.RenderStateClean(renderState);
        return dirty;
    }

    string ReadText(nint cellsHandle)
    {
        fixed (byte* p = scratch)
        {
            var buffer = new GhosttyBuffer { Ptr = (nint)p, Cap = (nuint)scratch.Length };
            var result = GhosttyVt.RowCellsGet(cellsHandle, GhosttyVt.CellGraphemesUtf8, &buffer);
            if (result == GhosttyVt.OutOfSpace)
            {
                scratch = new byte[(int)buffer.Len * 2];
                return ReadText(cellsHandle);
            }
            var length = (int)buffer.Len;
            if (result != 0 || length == 0) return "";
            if (length <= 7)
            {
                // A grapheme is drawn again and again, so its string is made
                // once per terminal: up to 7 bytes and the length make the key.
                ulong key = (ulong)length << 56;
                for (var i = 0; i < length; i++) key |= (ulong)p[i] << (8 * i);
                if (!interned.TryGetValue(key, out var text))
                {
                    text = Encoding.UTF8.GetString(p, length);
                    if (interned.Count < 4096) interned[key] = text;
                }
                return text;
            }
            return Encoding.UTF8.GetString(p, length);
        }
    }

    string GetString(int data)
    {
        GhosttyString value = default;
        return GhosttyVt.TerminalGet(terminal, data, &value) == 0 ? value.Text() : "";
    }

    static GhosttyRgb Rgb(uint argb) => new() { R = (byte)(argb >> 16), G = (byte)(argb >> 8), B = (byte)argb };

    static void Check(int result, string what)
    {
        if (result != GhosttyVt.Success) throw new InvalidOperationException($"libghostty-vt {what} returned {result}");
    }

    static VtTerminal? From(nint userData) =>
        userData == 0 ? null : GCHandle.FromIntPtr(userData).Target as VtTerminal;

    [UnmanagedCallersOnly]
    static void OnWritePty(nint term, nint userData, byte* data, nuint length)
    {
        var owner = From(userData);
        if (owner?.WriteBack is { } handler && length > 0)
        {
            handler(new ReadOnlySpan<byte>(data, checked((int)length)).ToArray());
        }
    }

    [UnmanagedCallersOnly]
    static void OnBell(nint term, nint userData) => From(userData)?.Bell?.Invoke();

    [UnmanagedCallersOnly]
    static void OnTitle(nint term, nint userData) => From(userData)?.TitleChanged?.Invoke();

    [UnmanagedCallersOnly]
    static void OnPwd(nint term, nint userData) => From(userData)?.PwdChanged?.Invoke();

    [UnmanagedCallersOnly]
    static void OnNotification(nint term, nint userData, GhosttyDesktopNotification* note)
    {
        if (note is null) return;
        From(userData)?.DesktopNotification?.Invoke(note->Title.Text(), note->Body.Text());
    }

    [UnmanagedCallersOnly]
    static void OnProgress(nint term, nint userData, GhosttyProgressReport* report)
    {
        if (report is null) return;
        From(userData)?.ProgressReport?.Invoke(report->State, report->Progress);
    }

    [UnmanagedCallersOnly]
    static void OnSemanticPrompt(nint term, nint userData, GhosttySemanticPrompt* e)
    {
        if (e is null) return;
        From(userData)?.SemanticPrompt?.Invoke(e->Kind, e->HasExitCode ? e->ExitCode : null, (int)e->Command.Len);
    }

    [UnmanagedCallersOnly]
    static void OnProgramStatus(nint term, nint userData, GhosttyProgramStatus* s)
    {
        if (s is null) return;
        From(userData)?.ProgramStatus?.Invoke(s->State, s->App.Text(), (int)s->Message.Len);
    }

    [UnmanagedCallersOnly]
    static void OnUnknown(nint term, nint userData, GhosttyUnknownSequence* sequence)
    {
        if (sequence is null || sequence->Tag != GhosttyUnknownSequence.TagOsc) return;
        var head = sequence->Content.Text();
        From(userData)?.UnknownOsc?.Invoke(OscSniffer.Classify(head), sequence->Truncated);
    }

    public void Dispose()
    {
        if (terminal == 0) return;
        DetachRender();
        GhosttyVt.TerminalFree(terminal);
        terminal = 0;
        if (self.IsAllocated) self.Free();
    }
}
