using System.Text;

namespace AIDesk.Spike.Core.Vt;

/// <summary>The clipboard text of a linear selection over a snapshot grid.</summary>
public static class SelectionText
{
    /// <summary>
    /// The selected cells from <paramref name="from"/> to <paramref name="to"/>
    /// (either order, clamped to the grid), one line per row joined with CRLF,
    /// each without its trailing blanks. An empty cell is a space, except the
    /// spacer right after a wide character: copied as a space, it put a blank
    /// after every emoji and CJK character.
    /// </summary>
    public static string Build(VtCell[] grid, int cols, (int X, int Y) from, (int X, int Y) to)
    {
        if (cols <= 0 || grid.Length < cols) return "";
        var rows = grid.Length / cols;
        if ((from.Y, from.X).CompareTo((to.Y, to.X)) > 0) (from, to) = (to, from);
        var firstRow = Math.Clamp(from.Y, 0, rows - 1);
        var lastRow = Math.Clamp(to.Y, 0, rows - 1);
        var builder = new StringBuilder();
        var line = new StringBuilder();
        for (var y = firstRow; y <= lastRow; y++)
        {
            var start = y == from.Y ? Math.Clamp(from.X, 0, cols - 1) : 0;
            var end = y == to.Y ? Math.Clamp(to.X, 0, cols - 1) : cols - 1;
            line.Clear();
            for (var x = start; x <= end; x++)
            {
                var text = grid[y * cols + x].Text;
                if (!string.IsNullOrEmpty(text)) line.Append(text);
                else if (x == 0 || !IsWide(grid[y * cols + x - 1].Text)) line.Append(' ');
            }
            if (y > firstRow) builder.Append("\r\n");
            builder.Append(line.ToString().TrimEnd());
        }
        return builder.ToString().TrimEnd('\r', '\n');
    }

    /// <summary>
    /// Whether a grapheme takes two cells. The snapshot does not carry the
    /// engine's width, so this goes by the first code point: the East Asian
    /// wide and fullwidth blocks, the emoji blocks, and emoji presentation
    /// (U+FE0F). The product reads the width from libghostty-vt instead.
    /// </summary>
    public static bool IsWide(string? grapheme)
    {
        if (string.IsNullOrEmpty(grapheme)) return false;
        if (grapheme.Contains('️')) return true;
        if (Rune.DecodeFromUtf16(grapheme, out var rune, out _) != System.Buffers.OperationStatus.Done) return false;
        return rune.Value switch
        {
            >= 0x1100 and <= 0x115F => true,   // Hangul Jamo
            >= 0x2E80 and <= 0x303E => true,   // CJK radicals, punctuation
            >= 0x3041 and <= 0x33FF => true,   // kana, CJK compatibility
            >= 0x3400 and <= 0x4DBF => true,   // CJK extension A
            >= 0x4E00 and <= 0x9FFF => true,   // CJK unified ideographs
            >= 0xA000 and <= 0xA4CF => true,   // Yi
            >= 0xAC00 and <= 0xD7A3 => true,   // Hangul syllables
            >= 0xF900 and <= 0xFAFF => true,   // CJK compatibility ideographs
            >= 0xFE30 and <= 0xFE4F => true,   // CJK compatibility forms
            >= 0xFF00 and <= 0xFF60 => true,   // fullwidth forms
            >= 0xFFE0 and <= 0xFFE6 => true,
            >= 0x1F1E6 and <= 0x1F1FF => true, // regional indicators (flags)
            >= 0x1F300 and <= 0x1F64F => true, // pictographs, emoticons
            >= 0x1F680 and <= 0x1F6FF => true, // transport and map
            >= 0x1F900 and <= 0x1F9FF => true, // supplemental pictographs
            >= 0x1FA70 and <= 0x1FAFF => true, // pictographs extended-A
            >= 0x20000 and <= 0x3FFFD => true, // CJK extensions B and later
            _ => false,
        };
    }
}
