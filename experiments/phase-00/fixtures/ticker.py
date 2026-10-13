#!/usr/bin/env python3
"""Prints a numbered tick every 100 ms until killed."""
import time, sys
i = 0
while True:
    i += 1
    sys.stdout.write(f"tick {i}\n")
    sys.stdout.flush()
    time.sleep(0.1)
