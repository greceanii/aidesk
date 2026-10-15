"""Subscribes to colour-scheme updates (CSI ? 2031 h), asks for the scheme
(CSI ? 996 n) and the colours (OSC 10 foreground, OSC 11 background, OSC 4
for ANSI 0-15), and prints every answer of the terminal escaped on its own
line: REPLY \x1b[?997;1n, REPLY \x1b]4;1;rgb:c9c9/3636/4545. After each
scheme notice it asks for the colours again, as a program that follows the
theme would. Prints SCHEME-READY after the first questions; exits on q."""

import os
import sys
import termios
import tty

QUESTIONS = "\x1b]10;?\x07\x1b]11;?\x07\x1b]4;" + ";".join(f"{index};?" for index in range(16)) + "\x07"

fd = sys.stdin.fileno()
saved = termios.tcgetattr(fd)
tty.setraw(fd)


def out(text):
    os.write(1, text.encode())


try:
    out("\x1b[?2031h\x1b[?996n" + QUESTIONS)
    out("SCHEME-READY\r\n")
    while True:
        data = os.read(fd, 4096)
        if not data or b"q" in data:
            break
        # One answer per line: a sequence starts at each ESC; the ESC of a
        # string terminator (ESC \) leaves a lone backslash.
        for part in data.split(b"\x1b"):
            if part and part != b"\\":
                out("REPLY \\x1b" + part.decode("latin-1").encode("unicode_escape").decode() + "\r\n")
        if b"[?997;" in data:
            out(QUESTIONS)
finally:
    termios.tcsetattr(fd, termios.TCSADRAIN, saved)
