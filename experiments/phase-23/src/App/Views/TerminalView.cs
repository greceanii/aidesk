using System.Diagnostics;
using System.Text;
using AIDesk.Spike.App.Interop;
using AIDesk.Spike.App.Sessions;
using AIDesk.Spike.Core.Input;
using AIDesk.Spike.Core.Vt;
using Microsoft.Graphics.Canvas;
using Microsoft.Graphics.Canvas.Text;
using Microsoft.Graphics.Canvas.UI.Xaml;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Input;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using Windows.ApplicationModel.DataTransfer;
using Windows.System;
using Windows.UI;
using DispatcherQueue = Microsoft.UI.Dispatching.DispatcherQueue;
using DispatcherQueueTimer = Microsoft.UI.Dispatching.DispatcherQueueTimer;
using DispatcherQueuePriority = Microsoft.UI.Dispatching.DispatcherQueuePriority;

namespace AIDesk.Spike.App.Views;

/// <summary>
/// The minimal renderer of step 23.8: Win2D on a swap chain panel. It draws
/// from the session's libghostty-vt state only while attached; detached, the
/// session keeps its state and no renderer exists for it. Input goes to the
/// session as win32-input-mode key events once ConPTY asked for that mode,
/// otherwise as plain VT bytes.
/// </summary>
internal sealed partial class TerminalView : UserControl
{
    readonly CanvasSwapChainPanel panel = new();
    readonly DispatcherQueue dispatcher;
    readonly DispatcherQueueTimer frameTimer;
    CanvasSwapChain? swapChain;
    readonly CanvasTextFormat format, bold, italic, boldItalic;
    float cellWidth, cellHeight, baseline;
    float dpiScale = 1;

    ConPtySession? session;
    VtCell[] grid = [];
    bool[] dirtyRows = [];
    int scheduled;
    long lastFrameTicks;
    char pendingHighSurrogate;
    char lastKeyCharacter;

    // Selection, in cells, linear from start to end.
    (int X, int Y)? selectionStart, selectionEnd;
    bool selecting;

    uint themeForeground, themeBackground, themeCursor, themeSelection;

    /// <summary>
    /// How rows reach the swap chain (step 23.8, the way to the stream CPU budget):
    /// Direct lays out and draws every row's text in every frame; Rows records a
    /// row once into a command list and replays it while its cells are the same,
    /// wherever the row moved (a scrolling stream draws only the new line);
    /// RowBitmaps does the same with a bitmap per row (no text work at replay).
    /// </summary>
    public enum RenderMode { Direct, Rows, RowBitmaps }

    // Direct by default: with the right font (build 7) the row cache saved nothing
    // at the Mac's load and cost more at 200 KB/s (44% against 24%).
    public static RenderMode Mode = RenderMode.Direct;
    public static int FrameIntervalMs = 16;

    sealed class RowEntry
    {
        public required VtCell[] Cells;
        public required int SelectionFrom, SelectionTo;
        public required ICanvasImage Image;
        public int LastFrame;

        public bool Matches(VtCell[] grid, int offset, int cols, int from, int to)
        {
            if (Cells.Length != cols || SelectionFrom != from || SelectionTo != to) return false;
            for (var i = 0; i < cols; i++)
            {
                ref var a = ref grid[offset + i];
                ref var b = ref Cells[i];
                if (a.Foreground != b.Foreground || a.Background != b.Background || a.Flags != b.Flags
                    || a.HasBackground != b.HasBackground || !string.Equals(a.Text, b.Text, StringComparison.Ordinal)) return false;
            }
            return true;
        }
    }

    readonly Dictionary<ulong, RowEntry> rowCache = [];
    readonly List<ICanvasImage> retired = [];
    public long RowsDrawn { get; private set; }
    public long RowsReused { get; private set; }
    /// <summary>UI-thread time spent in frames: snapshot, drawing and Present.</summary>
    public double RenderMilliseconds { get; private set; }

    /// <summary>Raised after a frame has been presented: attach → first frame is measured on it.</summary>
    public event Action<TerminalView>? FramePresented;

    public ConPtySession? Session => session;
    public int Frames { get; private set; }
    public string TerminalFont { get; }

    public TerminalView(string fontFamily, double fontSize)
    {
        TerminalFont = fontFamily;
        dispatcher = DispatcherQueue.GetForCurrentThread();
        frameTimer = dispatcher.CreateTimer();
        frameTimer.IsRepeating = false;
        frameTimer.Tick += (_, _) => RenderFrame();
        CanvasTextFormat Format(bool isBold, bool isItalic) => new()
        {
            FontFamily = fontFamily,
            FontSize = (float)fontSize,
            WordWrapping = CanvasWordWrapping.NoWrap,
            Options = CanvasDrawTextOptions.EnableColorFont,
            FontWeight = isBold ? Microsoft.UI.Text.FontWeights.Bold : Microsoft.UI.Text.FontWeights.Normal,
            FontStyle = isItalic ? Windows.UI.Text.FontStyle.Italic : Windows.UI.Text.FontStyle.Normal,
        };
        format = Format(false, false);
        bold = Format(true, false);
        italic = Format(false, true);
        boldItalic = Format(true, true);
        MeasureCell();
        Content = panel;
        IsTabStop = true;
        AllowDrop = true;
        UseSystemFocusVisuals = false;
        SizeChanged += (_, _) => OnResize();
        Loaded += (_, _) => { dpiScale = (float)(XamlRoot?.RasterizationScale ?? 1.0); OnResize(); };
        PreviewKeyDown += OnPreviewKeyDown;
        PreviewKeyUp += OnPreviewKeyUp;
        CharacterReceived += OnCharacterReceived;
        PointerPressed += OnPointerPressed;
        // The cursor is drawn only while focused: a focus change needs a frame
        // (before, a click showed the cursor only with the next output; 23.8).
        GotFocus += (_, _) => { FocusNote?.Invoke("focus: terminal"); RequestFrame(); };
        LostFocus += (_, _) =>
        {
            // Who took it: shown in the status line while 23.8's focus check runs.
            var to = XamlRoot is null ? null : FocusManager.GetFocusedElement(XamlRoot);
            // A focus change inside the terminal (the state going from pointer to
            // programmatic) is no loss: build 9 showed "focus lost to TerminalView".
            if (!ReferenceEquals(to, this)) FocusNote?.Invoke($"focus lost to {to?.GetType().Name ?? "nothing"}");
            RequestFrame();
        };
        PointerMoved += OnPointerMoved;
        PointerReleased += OnPointerReleased;
        DragOver += (_, e) => e.AcceptedOperation = DataPackageOperation.Copy;
        Drop += OnDrop;
    }

    public void SetTheme(uint foreground, uint background, uint cursor, uint selection)
    {
        (themeForeground, themeBackground, themeCursor, themeSelection) = (foreground, background, cursor, selection);
        ClearRowCache();
        if (session is not null)
        {
            lock (session.Terminal.Gate) session.Terminal.SetColors(foreground, background, cursor);
            RequestFrame();
        }
    }

    void MeasureCell()
    {
        using var layout = new CanvasTextLayout(CanvasDevice.GetSharedDevice(), "MMMMMMMMMM", format, 0, 0);
        cellWidth = (float)(layout.LayoutBounds.Width / 10.0);
        cellHeight = (float)Math.Ceiling(layout.LayoutBounds.Height);
        // Not LineMetrics: under Native AOT CsWinRT cannot marshal an array of
        // CanvasLineMetrics (NotSupportedException, step 23.5). The ink of "M"
        // ends on the baseline, and DrawBounds is a plain Rect.
        var ink = layout.DrawBounds;
        baseline = ink.Height > 0 ? (float)ink.Bottom : cellHeight * 0.8f;
    }

    /// <summary>Shows a session. Its process and state are untouched; only a render state is made.</summary>
    public void Attach(ConPtySession next)
    {
        if (session == next) return;
        Detach();
        session = next;
        lock (next.Terminal.Gate)
        {
            next.Terminal.AttachRender();
            next.Terminal.SetColors(themeForeground, themeBackground, themeCursor);
        }
        next.Output += OnSessionOutput;
        selectionStart = selectionEnd = null;
        OnResize();
        RequestFrame();
    }

    /// <summary>Hides the session: the renderer lets go, the session keeps running.</summary>
    public void Detach()
    {
        if (session is null) return;
        session.Output -= OnSessionOutput;
        lock (session.Terminal.Gate) session.Terminal.DetachRender();
        session = null;
        grid = [];
        dirtyRows = [];
        ClearRowCache();
    }

    void ClearRowCache()
    {
        foreach (var entry in rowCache.Values) entry.Image.Dispose();
        rowCache.Clear();
    }

    void OnSessionOutput(ConPtySession _) => RequestFrame();

    /// <summary>At most one frame per 16 ms; called from any thread.</summary>
    public void RequestFrame()
    {
        if (Interlocked.Exchange(ref scheduled, 1) == 1) return;
        dispatcher.TryEnqueue(DispatcherQueuePriority.Normal, () =>
        {
            var wait = TimeSpan.FromMilliseconds(FrameIntervalMs) - Stopwatch.GetElapsedTime(lastFrameTicks);
            if (wait > TimeSpan.Zero)
            {
                frameTimer.Interval = wait;
                frameTimer.Start();
            }
            else
            {
                RenderFrame();
            }
        });
    }

    void OnResize()
    {
        var width = (float)ActualWidth;
        var height = (float)ActualHeight;
        if (width < 8 || height < 8) return;
        var dpi = 96f * dpiScale;
        ClearRowCache();
        if (swapChain is null)
        {
            swapChain = new CanvasSwapChain(CanvasDevice.GetSharedDevice(), width, height, dpi);
            panel.SwapChain = swapChain;
        }
        else
        {
            swapChain.ResizeBuffers(width, height, dpi);
        }
        if (session is null) { RequestFrame(); return; }
        var cols = (ushort)Math.Clamp((int)((width - 8) / cellWidth), 10, 500);
        var rows = (ushort)Math.Clamp((int)((height - 4) / cellHeight), 3, 300);
        session.Resize(cols, rows, (uint)(cellWidth * dpiScale), (uint)(cellHeight * dpiScale));
        RequestFrame();
    }

    void RenderFrame()
    {
        Interlocked.Exchange(ref scheduled, 0);
        lastFrameTicks = Stopwatch.GetTimestamp();
        try { DrawFrame(); }
        finally { RenderMilliseconds += Stopwatch.GetElapsedTime(lastFrameTicks).TotalMilliseconds; }
    }

    void DrawFrame()
    {
        if (swapChain is null) return;
        var background = ToColor(themeBackground);
        GhosttyRenderCursor cursor = default;
        int cols = 0, rows = 0;
        if (session is { } current)
        {
            lock (current.Terminal.Gate)
            {
                if (!current.Terminal.HasRenderState) return;
                cols = current.Terminal.Cols;
                rows = current.Terminal.Rows;
                // Both sides, not the product: 80×24 → 40×48 kept the grid's
                // length and left dirtyRows 24 long for 48 rows.
                if (grid.Length != cols * rows || dirtyRows.Length != rows)
                {
                    grid = new VtCell[cols * rows];
                    dirtyRows = new bool[rows];
                    // A new grid needs every row: start the render state again.
                    current.Terminal.DetachRender();
                    current.Terminal.AttachRender();
                }
                current.Terminal.Snapshot(grid, dirtyRows, out cursor, out var colors);
                background = ToColor(colors.Background.Argb);
            }
            current.Dirty = false;
        }

        using (var ds = swapChain.CreateDrawingSession(background))
        {
            ds.TextAntialiasing = CanvasTextAntialiasing.Grayscale;
            const float left = 4, top = 2;
            for (var y = 0; y < rows; y++)
            {
                var rowTop = top + y * cellHeight;
                if (Mode == RenderMode.Direct)
                {
                    DrawRow(ds, y, cols, left, rowTop);
                    RowsDrawn++;
                    continue;
                }
                var (from, to) = SelectionSpan(y, cols);
                var key = RowKey(y, cols, from, to);
                if (!rowCache.TryGetValue(key, out var entry) || !entry.Matches(grid, y * cols, cols, from, to))
                {
                    // Not disposed yet: this frame may already have drawn it (the
                    // session replays at EndDraw), so it goes after Present.
                    if (entry is not null) retired.Add(entry.Image);
                    entry = new RowEntry
                    {
                        Cells = grid.AsSpan(y * cols, cols).ToArray(),
                        SelectionFrom = from,
                        SelectionTo = to,
                        Image = RecordRow(y, cols, left),
                    };
                    rowCache[key] = entry;
                    RowsDrawn++;
                }
                else
                {
                    RowsReused++;
                }
                entry.LastFrame = Frames;
                ds.DrawImage(entry.Image, 0, rowTop);
            }
            if (session is not null && cursor.Visible && cursor.ViewportHasValue && FocusState != FocusState.Unfocused)
            {
                var cx = left + cursor.X * cellWidth;
                var cy = top + cursor.Y * cellHeight;
                ds.FillRectangle(cx, cy, Math.Max(2, cellWidth * (cursor.VisualStyle == 0 ? 0.15f : 1f)), cellHeight,
                    ToColor((themeCursor & 0x00FFFFFF) | 0xA0000000));
            }
        }
        swapChain.Present(0);
        foreach (var image in retired) image.Dispose();
        retired.Clear();
        if (rowCache.Count > Math.Max(rows, 1) * 3)
        {
            // Keep what this frame or the one before used; a scrolled-off row is gone.
            foreach (var (k, entry) in rowCache.Where(p => p.Value.LastFrame < Frames - 1).ToList())
            {
                entry.Image.Dispose();
                rowCache.Remove(k);
            }
        }
        Frames++;
        FramePresented?.Invoke(this);
    }

    /// <summary>
    /// One grid row at <paramref name="rowTop"/>: every background first, then
    /// the text runs. A wide glyph (an emoji) spills into its spacer cell; when
    /// that cell's background came after the glyph it cut the emoji in half
    /// (build 14, the highlighted prompt row of Claude Code).
    /// </summary>
    void DrawRow(CanvasDrawingSession ds, int y, int cols, float left, float rowTop)
    {
        // Backgrounds: a run of cells with the same colour is one rectangle.
        var x = 0;
        while (x < cols)
        {
            var color = CellBackground(x, y, cols);
            if (color is null) { x++; continue; }
            var start = x;
            while (x < cols && CellBackground(x, y, cols) == color) x++;
            ds.FillRectangle(left + start * cellWidth, rowTop, (x - start) * cellWidth + 0.5f, cellHeight, ToColor(color.Value));
        }

        var line = new StringBuilder(cols);
        x = 0;
        while (x < cols)
        {
            ref var cell = ref grid[y * cols + x];
            var inverse = (cell.Flags & GhosttyStyle.Inverse) != 0;
            var fg = inverse ? cell.Background : cell.Foreground;
            var text = cell.Text ?? "";
            if (text.Length == 1 && text[0] < 0x80)
            {
                // A run of ASCII cells with the same colour and style is one draw call.
                line.Clear();
                var start = x;
                var flags = cell.Flags;
                while (x < cols)
                {
                    ref var next = ref grid[y * cols + x];
                    var t = next.Text ?? "";
                    if (t.Length != 1 || t[0] >= 0x80 || next.Flags != flags || next.Foreground != cell.Foreground || next.Background != cell.Background) break;
                    line.Append(t[0]);
                    x++;
                }
                DrawText(ds, line.ToString(), left + start * cellWidth, rowTop, fg, flags);
                continue;
            }
            if (text.Length > 0) DrawText(ds, text, left + x * cellWidth, rowTop, fg, cell.Flags);
            x++;
        }
    }

    /// <summary>The colour a cell's background is filled with, or null for the view's own background.</summary>
    uint? CellBackground(int x, int y, int cols)
    {
        ref var cell = ref grid[y * cols + x];
        if (IsSelected(x, y)) return themeSelection;
        if ((cell.Flags & GhosttyStyle.Inverse) != 0) return cell.Foreground;
        return cell.HasBackground ? cell.Background : null;
    }

    /// <summary>Draws a row once, at y = 0, into a command list or a bitmap.</summary>
    ICanvasImage RecordRow(int y, int cols, float left)
    {
        var device = swapChain!.Device;
        if (Mode == RenderMode.RowBitmaps)
        {
            var bitmap = new CanvasRenderTarget(device, Math.Max(1, (float)ActualWidth), cellHeight, 96f * dpiScale);
            using var bds = bitmap.CreateDrawingSession();
            bds.Clear(Color.FromArgb(0, 0, 0, 0));
            bds.TextAntialiasing = CanvasTextAntialiasing.Grayscale;
            DrawRow(bds, y, cols, left, 0);
            return bitmap;
        }
        var list = new CanvasCommandList(device);
        using (var lds = list.CreateDrawingSession())
        {
            lds.TextAntialiasing = CanvasTextAntialiasing.Grayscale;
            DrawRow(lds, y, cols, left, 0);
        }
        return list;
    }

    /// <summary>A row's content key: its cells and the selected columns. Entries are checked cell by cell on a hit.</summary>
    ulong RowKey(int y, int cols, int from, int to)
    {
        var hash = 14695981039346656037UL;
        void Mix(ulong value) { hash ^= value; hash *= 1099511628211UL; }
        Mix((ulong)(uint)from << 32 | (uint)to);
        for (var i = 0; i < cols; i++)
        {
            ref var cell = ref grid[y * cols + i];
            Mix((ulong)(uint)(cell.Text?.GetHashCode() ?? 0) << 32 | cell.Flags | (cell.HasBackground ? 1UL << 16 : 0));
            Mix((ulong)cell.Foreground << 32 | cell.Background);
        }
        return hash;
    }

    (int From, int To) SelectionSpan(int y, int cols)
    {
        if (selectionStart is not { } a || selectionEnd is not { } b) return (-1, -1);
        if ((a.Y, a.X).CompareTo((b.Y, b.X)) > 0) (a, b) = (b, a);
        if (y < a.Y || y > b.Y) return (-1, -1);
        return (y == a.Y ? a.X : 0, y == b.Y ? b.X : cols - 1);
    }

    void DrawText(CanvasDrawingSession ds, string text, float x, float y, uint argb, ushort flags)
    {
        if ((flags & GhosttyStyle.Invisible) != 0) return;
        var color = ToColor(argb);
        if ((flags & GhosttyStyle.Faint) != 0) color.A = 0x99;
        var isBold = (flags & GhosttyStyle.Bold) != 0;
        var isItalic = (flags & GhosttyStyle.Italic) != 0;
        ds.DrawText(text, x, y, color, isBold ? (isItalic ? boldItalic : bold) : isItalic ? italic : format);
        if ((flags >> 8 & 0x7) != 0) ds.DrawLine(x, y + baseline + 1.5f, x + text.Length * cellWidth, y + baseline + 1.5f, color, 1);
        if ((flags & GhosttyStyle.Strikethrough) != 0) ds.DrawLine(x, y + cellHeight / 2, x + text.Length * cellWidth, y + cellHeight / 2, color, 1);
    }

    static Color ToColor(uint argb) => Color.FromArgb((byte)(argb >> 24), (byte)(argb >> 16), (byte)(argb >> 8), (byte)argb);

    // ---------------- input ----------------

    bool Win32Mode => session?.Modes.Win32InputMode == true;

    void OnPreviewKeyDown(object sender, KeyRoutedEventArgs e)
    {
        if (session is null) return;
        var ctrl = IsDown(VirtualKey.Control);
        var shift = IsDown(VirtualKey.Shift);
        // The app's own shortcuts: copy and paste of text.
        if (ctrl && shift && e.Key == VirtualKey.C) { CopySelection(); e.Handled = true; return; }
        if (ctrl && shift && e.Key == VirtualKey.V) { _ = PasteText(); e.Handled = true; return; }

        if (Win32Mode)
        {
            // An IME composes the text (VK_PROCESSKEY 0xE5), the emoji panel and
            // SendInput type it (VK_PACKET 0xE7): it arrives through CharacterReceived.
            // Sending the VK_PACKET events as keys too left Git Bash on the built-in
            // ConPTY with half an emoji (23.10); the text alone passes on both (23.11).
            if ((int)e.Key is 0xE5 or 0xE7)
            {
                // The character that follows has no key event of its own: a
                // character left from a key whose CharacterReceived never came
                // (Alt+F) must not swallow it.
                lastKeyCharacter = '\0';
                return;
            }
            var key = KeyEvent(e, keyDown: true);
            lastKeyCharacter = key.Character;
            session.Write(Win32InputEncoder.Encode(key));
            e.Handled = true;
            return;
        }
        var sequence = VtKey(e.Key, ctrl, shift, IsDown(VirtualKey.Menu));
        if (sequence is not null)
        {
            session.Write(sequence);
            e.Handled = true;
        }
    }

    void OnPreviewKeyUp(object sender, KeyRoutedEventArgs e)
    {
        if (session is null || !Win32Mode || (int)e.Key is 0xE5 or 0xE7) return;
        session.Write(Win32InputEncoder.Encode(KeyEvent(e, keyDown: false)));
        e.Handled = true;
    }

    void OnCharacterReceived(UIElement sender, CharacterReceivedRoutedEventArgs e)
    {
        if (session is null) return;
        var ch = e.Character;
        if (char.IsHighSurrogate(ch)) { pendingHighSurrogate = ch; return; }
        var text = pendingHighSurrogate != 0 && char.IsLowSurrogate(ch) ? new string([pendingHighSurrogate, ch]) : ch.ToString();
        pendingHighSurrogate = '\0';
        if (Win32Mode)
        {
            // Only what the key events did not carry: IME text, Win+. emoji.
            if (text.Length == 1 && ch == lastKeyCharacter) { lastKeyCharacter = '\0'; return; }
            foreach (var unit in text) session.Write(Win32InputEncoder.EncodeCharacter(unit));
            e.Handled = true;
            return;
        }
        // Enter, Tab, Backspace and Esc went through PreviewKeyDown.
        if (text.Length == 1 && (ch is '\r' or '\t' or '\b' or '\x1b')) return;
        session.Write(text);
        e.Handled = true;
    }

    static unsafe Win32KeyEvent KeyEvent(KeyRoutedEventArgs e, bool keyDown)
    {
        var vk = (uint)e.Key;
        var scan = e.KeyStatus.ScanCode;
        var state = ControlKeyState.None;
        if (Down(0xA0) || Down(0xA1)) state |= ControlKeyState.Shift;
        if (Down(0xA2)) state |= ControlKeyState.LeftCtrl;
        if (Down(0xA3)) state |= ControlKeyState.RightCtrl;
        if (Down(0xA4)) state |= ControlKeyState.LeftAlt;
        if (Down(0xA5)) state |= ControlKeyState.RightAlt;
        if ((Win32.GetKeyState(0x14) & 1) != 0) state |= ControlKeyState.CapsLock;
        if ((Win32.GetKeyState(0x90) & 1) != 0) state |= ControlKeyState.NumLock;
        if ((Win32.GetKeyState(0x91) & 1) != 0) state |= ControlKeyState.ScrollLock;
        if (e.KeyStatus.IsExtendedKey) state |= ControlKeyState.Enhanced;

        // The character the layout gives this key now (Cyrillic, AltGr ...),
        // without touching the dead-key state Windows keeps (flag 4).
        char unicode = '\0';
        var keys = stackalloc byte[256];
        var buffer = stackalloc char[8];
        if (Win32.GetKeyboardState(keys))
        {
            var count = Win32.ToUnicodeEx(vk, scan, keys, buffer, 8, 4, Win32.GetKeyboardLayout(0));
            if (count == 1) unicode = buffer[0];
        }
        var repeat = (ushort)Math.Max(1u, e.KeyStatus.RepeatCount);
        return new Win32KeyEvent((ushort)vk, (ushort)scan, unicode, keyDown, state, repeat);

        static bool Down(int key) => (Win32.GetKeyState(key) & 0x8000) != 0;
    }

    static bool IsDown(VirtualKey key) =>
        InputKeyboardSource.GetKeyStateForCurrentThread(key).HasFlag(Windows.UI.Core.CoreVirtualKeyStates.Down);

    /// <summary>The xterm sequences for the keys CharacterReceived does not give, outside win32-input-mode.</summary>
    internal static string? VtKey(VirtualKey key, bool ctrl, bool shift, bool alt)
    {
        var modifier = 1 + (shift ? 1 : 0) + (alt ? 2 : 0) + (ctrl ? 4 : 0);
        string Csi(char final) => modifier == 1 ? $"\x1b[{final}" : $"\x1b[1;{modifier}{final}";
        string Tilde(int code) => modifier == 1 ? $"\x1b[{code}~" : $"\x1b[{code};{modifier}~";
        return key switch
        {
            VirtualKey.Enter => alt ? "\x1b\r" : "\r",
            VirtualKey.Tab => shift ? "\x1b[Z" : "\t",
            VirtualKey.Back => ctrl ? "\x08" : alt ? "\x1b\x7f" : "\x7f",
            VirtualKey.Escape => "\x1b",
            VirtualKey.Up => Csi('A'),
            VirtualKey.Down => Csi('B'),
            VirtualKey.Right => Csi('C'),
            VirtualKey.Left => Csi('D'),
            VirtualKey.Home => Csi('H'),
            VirtualKey.End => Csi('F'),
            VirtualKey.Insert => Tilde(2),
            VirtualKey.Delete => Tilde(3),
            VirtualKey.PageUp => Tilde(5),
            VirtualKey.PageDown => Tilde(6),
            // SS3 unmodified (CSI P is "delete character"), CSI 1;m P with modifiers.
            VirtualKey.F1 => modifier == 1 ? "\x1bOP" : Csi('P'),
            VirtualKey.F2 => modifier == 1 ? "\x1bOQ" : Csi('Q'),
            VirtualKey.F3 => modifier == 1 ? "\x1bOR" : Csi('R'),
            VirtualKey.F4 => modifier == 1 ? "\x1bOS" : Csi('S'),
            VirtualKey.F5 => Tilde(15),
            _ => null,
        };
    }

    // ---------------- paste, drop, selection ----------------

    async Task PasteText()
    {
        // The session the paste was asked in: a view switched while the
        // clipboard is read must not send the text to the next one.
        if (session is not { } target) return;
        try
        {
            var content = Clipboard.GetContent();
            if (!content.Contains(StandardDataFormats.Text)) return;
            var text = await content.GetTextAsync();
            SendPaste(target, text);
        }
        catch (Exception exception)
        {
            // The clipboard held by another app: nothing pasted.
            FocusNote?.Invoke("paste failed: " + exception.GetType().Name);
        }
    }

    void SendPaste(ConPtySession target, string text)
    {
        if (session != target || text.Length == 0) return;
        target.Write(PasteSequence(target, text));
    }

    /// <summary>
    /// What a paste sends: new lines as CR, as a typed Enter; inside bracketed
    /// paste marks (mode 2004) when the program asked for them, with any ESC
    /// taken out so the text cannot end the paste early. Also used by 23.9's
    /// shell check.
    /// </summary>
    internal static string PasteSequence(ConPtySession target, string text)
    {
        text = text.Replace("\r\n", "\r").Replace('\n', '\r');
        var bracketed = target.Modes.Modes.TryGetValue(2004, out var on) && on;
        return bracketed ? "\x1b[200~" + text.Replace("\x1b", "") + "\x1b[201~" : text;
    }

    async void OnDrop(object sender, DragEventArgs e)
    {
        if (session is not { } target || !e.DataView.Contains(StandardDataFormats.StorageItems)) return;
        // async void: an exception after the await would end the app.
        try
        {
            var items = await e.DataView.GetStorageItemsAsync();
            var paths = items.Select(item => item.Path.Contains(' ') ? $"\"{item.Path}\"" : item.Path);
            SendPaste(target, string.Join(' ', paths));
        }
        catch (Exception exception)
        {
            FocusNote?.Invoke("drop failed: " + exception.GetType().Name);
        }
    }

    (int X, int Y) CellAt(PointerRoutedEventArgs e)
    {
        var point = e.GetCurrentPoint(this).Position;
        var cols = session?.Terminal.Cols ?? 1;
        var rows = session?.Terminal.Rows ?? 1;
        return (Math.Clamp((int)((point.X - 4) / cellWidth), 0, cols - 1), Math.Clamp((int)((point.Y - 2) / cellHeight), 0, rows - 1));
    }

    /// <summary>
    /// Focus after the current input has finished: a menu item's click or a
    /// list row's click is followed by the menu or the button taking focus
    /// back, which undid a focus set inside the handler.
    /// </summary>
    public void FocusSoon() => dispatcher.TryEnqueue(DispatcherQueuePriority.Low, () => Focus(FocusState.Programmatic));

    /// <summary>Focus changes and their results, for the status line (23.8).</summary>
    public event Action<string>? FocusNote;

    void OnPointerPressed(object sender, PointerRoutedEventArgs e)
    {
        // Handled, so the press does not bubble to a parent that would move
        // focus again; and once more after the input, as for the menu (a click
        // into the terminal gave no cursor in build 8).
        e.Handled = true;
        var focused = Focus(FocusState.Pointer);
        FocusNote?.Invoke($"click: focus {(focused ? "taken" : "refused")}");
        FocusSoon();
        if (session is null || !e.GetCurrentPoint(this).Properties.IsLeftButtonPressed)
        {
            if (e.GetCurrentPoint(this).Properties.IsRightButtonPressed) _ = PasteText();
            return;
        }
        selectionStart = selectionEnd = CellAt(e);
        selecting = true;
        CapturePointer(e.Pointer);
        RequestFrame();
    }

    void OnPointerMoved(object sender, PointerRoutedEventArgs e)
    {
        if (!selecting) return;
        selectionEnd = CellAt(e);
        RequestFrame();
    }

    void OnPointerReleased(object sender, PointerRoutedEventArgs e)
    {
        e.Handled = true;
        selecting = false;
        ReleasePointerCapture(e.Pointer);
        if (selectionStart == selectionEnd) selectionStart = selectionEnd = null;
        RequestFrame();
    }

    bool IsSelected(int x, int y)
    {
        if (selectionStart is not { } a || selectionEnd is not { } b) return false;
        if ((a.Y, a.X).CompareTo((b.Y, b.X)) > 0) (a, b) = (b, a);
        var index = (y, x);
        return index.CompareTo((a.Y, a.X)) >= 0 && index.CompareTo((b.Y, b.X)) <= 0;
    }

    void CopySelection()
    {
        if (session is null || selectionStart is not { } start || selectionEnd is not { } end || grid.Length == 0) return;
        // The grid's own width, as the last frame laid it out (the terminal's may have changed since).
        var cols = grid.Length / Math.Max(dirtyRows.Length, 1);
        var package = new DataPackage();
        package.SetText(SelectionText.Build(grid, cols, start, end));
        Clipboard.SetContent(package);
    }
}
