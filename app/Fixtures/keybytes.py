#!/usr/bin/python3 -I
"""Prints the bytes received from the terminal as hex, up to 16 per line.

--kitty N   push kitty keyboard flags N (CSI > N u) and pop them on exit
--bracketed enable bracketed paste (CSI ? 2004 h)
--app-cursor enable application cursor keys (CSI ? 1 h): Up arrives as ESC O A
Exits after reading the text QUIT.
"""
import os, sys, termios, tty

kitty = None
if "--kitty" in sys.argv:
    kitty = int(sys.argv[sys.argv.index("--kitty") + 1])
bracketed = "--bracketed" in sys.argv
app_cursor = "--app-cursor" in sys.argv
fd = sys.stdin.fileno()
saved = termios.tcgetattr(fd)
tty.setraw(fd)
out = sys.stdout
try:
    if kitty is not None:
        out.write(f"\x1b[>{kitty}u")
    if bracketed:
        out.write("\x1b[?2004h")
    if app_cursor:
        out.write("\x1b[?1h")
    out.write("KEYBYTES-READY\r\n")
    out.flush()
    seen = b""
    while True:
        data = os.read(fd, 4096)
        if not data:
            break
        # At most 16 bytes per line, so a line never wraps in an 80-column terminal.
        for start in range(0, len(data), 16):
            out.write("RX " + data[start:start + 16].hex(" ") + "\r\n")
        out.flush()
        seen = (seen + data)[-16:]
        if b"QUIT" in seen:
            break
finally:
    if bracketed:
        out.write("\x1b[?2004l")
    if kitty is not None:
        out.write("\x1b[<u")
    out.flush()
    termios.tcsetattr(fd, termios.TCSADRAIN, saved)
