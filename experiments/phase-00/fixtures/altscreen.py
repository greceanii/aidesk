#!/usr/bin/env python3
"""Enters the alternate screen, draws, waits for 'x', returns to the normal screen."""
import os, sys, termios, tty
fd = sys.stdin.fileno()
saved = termios.tcgetattr(fd)
tty.setraw(fd)
w = sys.stdout.write
w("\x1b[?1049h\x1b[2J\x1b[H")
w("\x1b[5;10HALT-SCREEN box ┌──┐\r\n")
w("\x1b[6;10Hpress x to exit\r\n")
sys.stdout.flush()
try:
    while os.read(fd, 1) != b"x":
        pass
finally:
    w("\x1b[?1049l")
    termios.tcsetattr(fd, termios.TCSADRAIN, saved)
    w("ALT-EXIT\n")
    sys.stdout.flush()
