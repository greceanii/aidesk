#!/usr/bin/env python3
"""Writes N numbered lines as fast as possible, then waits for Enter."""
import sys
n = int(sys.argv[1]) if len(sys.argv) > 1 else 100000
w = sys.stdout.write
for i in range(1, n + 1):
    w(f"burst line {i:08d} " + "x" * 60 + "\n")
w(f"BURST-DONE {n}\n")
sys.stdout.flush()
sys.stdin.readline()
