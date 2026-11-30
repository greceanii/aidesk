using System.Runtime.CompilerServices;
using System.Text;
using AIDesk.Spike.Core.Vt;
using Xunit;

namespace AIDesk.Spike.Core.Tests;

public class SignalTests
{
    static OscSniffer Fed(params string[] chunks)
    {
        var sniffer = new OscSniffer();
        foreach (var chunk in chunks) sniffer.Feed(Encoding.UTF8.GetBytes(chunk));
        return sniffer;
    }

    [Fact]
    public void KeysNameTheCommandNotTheContent()
    {
        var s = Fed("\u001b]0;my secret title\u0007", "\u001b]2;t\u001b\\", "\u001b]9;4;1;42\u0007", "\u001b]9;9;\"C:\\Users\\x\"\u0007",
            "\u001b]9;Build done\u0007", "\u001b]777;notify;T;B\u0007", "\u001b]133;A\u0007", "\u001b]133;D;1\u0007", "\u001b]99;i=1:d=0;hi\u001b\\",
            "\u001b]7;file://h/C:/x\u0007");
        var seen = s.Seen;
        // Ordinal: the culture's order put "9;4" before "99", and that depends on the machine.
        Assert.Equal(["0", "133;A", "133;D", "2", "7", "777;notify", "99", "9;4", "9;9", "9;text"], seen.Keys.Order(StringComparer.Ordinal).ToArray());
        Assert.Equal("BEL", seen["0"].Terminator);
        Assert.Equal("ST", seen["2"].Terminator);
        Assert.Equal("0;my secret title".Length, seen["0"].LastLength);
        Assert.DoesNotContain(seen.Keys, k => k.Contains("secret"));
        Assert.Equal(0, s.Bells);
    }

    [Fact]
    public void ANotificationOfDigitsIsTextNotACommand()
    {
        var s = Fed("\u001b]9;20261130\u0007", "\u001b]9;12\u0007");
        Assert.Equal(["9;12", "9;text"], s.Seen.Keys.Order(StringComparer.Ordinal).ToArray());
        Assert.DoesNotContain(s.Seen.Keys, k => k.Contains("2026"));
    }

    [Fact]
    public void ASequenceSplitAcrossReadsAndLoneBells()
    {
        var s = Fed("a\u0007b\u001b", "]13", "3;C\u001b", "\\\u0007");
        Assert.Equal(1, s.Seen["133;C"].Count);
        Assert.Equal(2, s.Bells);
    }

    [Fact]
    public void CancelledOrCutShortIsNotCounted()
    {
        var s = Fed("\u001b]0;x\u0018", "\u001b]2;y\u001b[0m", "\u001b]0;z\u0007");
        Assert.Equal(["0"], s.Seen.Keys.ToArray());
        Assert.Equal(1, s.Seen["0"].Count);
    }

    [Fact]
    public void CallbackStructsHaveTheHeaderSizes()
    {
        Assert.Equal(8, Unsafe.SizeOf<GhosttyProgressReport>());
        Assert.Equal(48, Unsafe.SizeOf<GhosttySemanticPrompt>());
        Assert.Equal(80, Unsafe.SizeOf<GhosttyProgramStatus>());
        Assert.Equal(136, Unsafe.SizeOf<GhosttyUnknownSequence>());
    }
}
