using AIDesk.Spike.Core.Vt;
using Xunit;

namespace AIDesk.Spike.Core.Tests;

public class SelectionTextTests
{
    /// <summary>A grid of <paramref name="cols"/> columns; "" is an empty cell, as the snapshot gives it.</summary>
    static VtCell[] Grid(int cols, params string[][] rows)
    {
        var grid = new VtCell[cols * rows.Length];
        for (var y = 0; y < rows.Length; y++)
        {
            for (var x = 0; x < cols; x++) grid[y * cols + x].Text = x < rows[y].Length ? rows[y][x] : "";
        }
        return grid;
    }

    [Fact]
    public void AWideCharactersSpacerIsNotASpace()
    {
        // "😀" and "日" take two cells, the second empty; "a b" has a real space.
        var grid = Grid(8, ["😀", "", "日", "", "a", " ", "b"]);
        Assert.Equal("😀日a b", SelectionText.Build(grid, 8, (0, 0), (7, 0)));
    }

    [Fact]
    public void EmptyCellsInsideALineAreSpacesAndTrailingOnesGo()
    {
        var grid = Grid(6, ["a", "", "", "b"], ["c"]);
        Assert.Equal("a  b\r\nc", SelectionText.Build(grid, 6, (0, 0), (5, 1)));
    }

    [Fact]
    public void ALinearSelectionInEitherOrder()
    {
        var grid = Grid(4, ["a", "b", "c", "d"], ["e", "f", "g", "h"], ["i", "j", "k", "l"]);
        Assert.Equal("cd\r\nefgh\r\nij", SelectionText.Build(grid, 4, (2, 0), (1, 2)));
        Assert.Equal("cd\r\nefgh\r\nij", SelectionText.Build(grid, 4, (1, 2), (2, 0)));
    }

    [Fact]
    public void ASelectionPastTheGridIsClamped()
    {
        var grid = Grid(3, ["x", "y", "z"]);
        Assert.Equal("xyz", SelectionText.Build(grid, 3, (0, 0), (40, 9)));
    }

    [Theory]
    [InlineData("😀", true)]
    [InlineData("日", true)]
    [InlineData("한", true)]
    [InlineData("Ａ", true)]
    [InlineData("❤️", true)]
    [InlineData("a", false)]
    [InlineData("ж", false)]
    [InlineData("─", false)]
    [InlineData("", false)]
    public void Width(string grapheme, bool wide) => Assert.Equal(wide, SelectionText.IsWide(grapheme));
}
