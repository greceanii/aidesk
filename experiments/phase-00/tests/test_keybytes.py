#!/usr/bin/env python3
"""00.7 part 1: bytes the terminal sends for keys, legacy and kitty keyboard modes."""
import json, os, re, sys, time
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "scripts"))
from spikectl import Spike

FX = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "fixtures"))
s = Spike()
KEYS = [
    ("return", []), ("return", ["shift"]), ("return", ["option"]), ("return", ["control"]),
    ("j", ["control"]), ("tab", []), ("tab", ["shift"]), ("escape", []), ("backspace", []),
    ("b", ["option"]), ("f", ["option"]), ("c", ["control"]), ("v", ["control"]), ("up", []),
    ("left", ["option"]),
]
results = {}
for mode, extra in [("legacy", []), ("kitty1", ["--kitty", "1"]), ("kitty31", ["--kitty", "31"])]:
    name = f"kb-{mode}"
    s.call("start", name=name, argv=["/usr/bin/python3", f"{FX}/keybytes.py"] + extra,
           cwd="/private/tmp", pane=0)
    s.wait_screen(name, "KEYBYTES-READY")
    flags = s.call("screen", name=name)["kittyFlags"]
    rows = {}
    for key, mods in KEYS:
        before = s.call("buffer", name=name, lastLines=1000)["text"].replace("\n", "")
        s.call("key", name=name, key=key, mods=mods)
        time.sleep(0.15)
        after = s.call("buffer", name=name, lastLines=1000)["text"].replace("\n", "")
        new = after[len(before):] if after.startswith(before) else after[-200:]
        rows["+".join(mods + [key])] = " | ".join(re.findall(r"RX ((?:[0-9a-f]{2} ?)+)", new)).strip()
    s.call("type", name=name, text="QUIT")
    s.wait_exit(name)
    s.call("remove", name=name)
    results[mode] = {"kittyFlagsSeenByView": flags, "bytes": rows}
out = json.dumps(results, indent=1)
if len(sys.argv) > 1:
    open(sys.argv[1], "w").write(out)
print(out)
