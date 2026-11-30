using System.Text;
using AIDesk.Spike.Core.Input;
using Xunit;

namespace AIDesk.Spike.Core.Tests;

public class Win32InputEncoderTests
{
    [Fact]
    public void ShiftEnterIsWrittenWithAllSixParameters()
    {
        var key = new Win32KeyEvent(0x0D, 0x1C, '\r', true, ControlKeyState.Shift);
        Assert.Equal("\x1b[13;28;13;1;16;1_", Win32InputEncoder.Encode(key));
    }

    [Theory]
    [InlineData((ushort)0x1B, (ushort)0x01, '\x1b', true, ControlKeyState.None)]
    [InlineData((ushort)0x0D, (ushort)0x1C, '\r', false, ControlKeyState.LeftCtrl | ControlKeyState.NumLock)]
    [InlineData((ushort)0x41, (ushort)0x1E, 'ф', true, ControlKeyState.RightAlt | ControlKeyState.LeftCtrl)]
    [InlineData((ushort)0x25, (ushort)0x4B, '\0', true, ControlKeyState.Enhanced | ControlKeyState.Shift)]
    public void EncodeThenDecodeGivesTheSameKey(ushort vk, ushort scan, char character, bool down, ControlKeyState state)
    {
        var key = new Win32KeyEvent(vk, scan, character, down, state, 3);
        Assert.True(Win32InputEncoder.TryDecode(Win32InputEncoder.Encode(key), out var decoded));
        Assert.Equal(key, decoded);
    }

    [Fact]
    public void ACharacterIsAPressAndARelease()
    {
        var text = Win32InputEncoder.EncodeCharacter('é');
        var parts = text.Split('_', StringSplitOptions.RemoveEmptyEntries);
        Assert.Equal(2, parts.Length);
        Assert.True(Win32InputEncoder.TryDecode(parts[0] + "_", out var down));
        Assert.True(Win32InputEncoder.TryDecode(parts[1] + "_", out var up));
        Assert.True(down.KeyDown);
        Assert.False(up.KeyDown);
        Assert.Equal('é', down.Character);
    }

    [Theory]
    [InlineData("")]
    [InlineData("\x1b[A")]
    [InlineData("\x1b[1;2;3;4;5;6;7_")]
    [InlineData("\x1b[1;x;3;1;0;1_")]
    public void OtherTextIsNotAKey(string text) => Assert.False(Win32InputEncoder.TryDecode(text, out _));

    [Fact]
    public void MissingParametersTakeTheSpecDefaults()
    {
        Assert.True(Win32InputEncoder.TryDecode("\x1b[65;;97;1_", out var key));
        Assert.Equal(65, key.VirtualKey);
        Assert.Equal('a', key.Character);
        Assert.Equal(1, key.RepeatCount);
    }
}

public class PrivateModeSnifferTests
{
    static void FeedByteByByte(PrivateModeSniffer sniffer, string text)
    {
        foreach (var b in Encoding.ASCII.GetBytes(text)) sniffer.Feed([b]);
    }

    [Fact]
    public void Win32InputModeIsSeenEvenWhenSplitAcrossReads()
    {
        var sniffer = new PrivateModeSniffer();
        FeedByteByByte(sniffer, "hello \x1b[?9001h world");
        Assert.True(sniffer.Win32InputMode);
        sniffer.Feed(Encoding.ASCII.GetBytes("\x1b[?9001l"));
        Assert.False(sniffer.Win32InputMode);
        Assert.Equal(new[] { "?9001h", "?9001l" }, sniffer.Log);
    }

    [Fact]
    public void SeveralModesInOneSequence()
    {
        var sniffer = new PrivateModeSniffer();
        sniffer.Feed(Encoding.ASCII.GetBytes("\x1b[?1;2004h\x1b[?25l"));
        Assert.True(sniffer.Modes[1]);
        Assert.True(sniffer.Modes[2004]);
        Assert.False(sniffer.Modes[25]);
    }

    [Fact]
    public void KittyPushesAreCounted()
    {
        var sniffer = new PrivateModeSniffer();
        FeedByteByByte(sniffer, "\x1b[>1u\x1b[>31u\x1b[<u");
        Assert.Equal(2, sniffer.KittyKeyboardPushes);
    }

    [Fact]
    public void OrdinarySequencesAreIgnored()
    {
        var sniffer = new PrivateModeSniffer();
        sniffer.Feed(Encoding.ASCII.GetBytes("\x1b[2J\x1b[31m\x1b]0;title\x07\x1b\x1b[?7h"));
        Assert.Single(sniffer.Modes);
        Assert.True(sniffer.Modes[7]);
    }
}
