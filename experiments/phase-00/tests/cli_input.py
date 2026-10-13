#!/usr/bin/env python3
"""00.7: input matrix inside a running Claude / Codex session (no prompt is submitted).

Usage: cli_input.py <session-name> <out.json>
Each step types into the CLI input box, captures the screen, then clears the input.
"""
import json, os, sys, time
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "scripts"))
from spikectl import Spike

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
name, out_path = sys.argv[1], sys.argv[2]
clear_keys = json.loads(sys.argv[3]) if len(sys.argv) > 3 else [["c", ["control"]]]
s = Spike()
results = {}


def screen():
    return s.screen_text(name)


def keys(*seq):
    for key, mods in seq:
        s.call("key", name=name, key=key, mods=mods)
        time.sleep(0.12)


def clear():
    for key, mods in clear_keys:
        s.call("key", name=name, key=key, mods=mods)
        time.sleep(0.3)


def step(label, action, settle=0.8):
    action()
    time.sleep(settle)
    text = screen()
    rows = [r for r in text.splitlines() if r.strip()]
    results[label] = {"screen": rows[-14:]}
    clear()
    time.sleep(0.5)


step("shift+enter", lambda: (s.call("type", name=name, text="alpha"), keys(("return", ["shift"])), s.call("type", name=name, text="beta")))
step("option+enter", lambda: (s.call("type", name=name, text="gamma"), keys(("return", ["option"])), s.call("type", name=name, text="delta")))
step("backslash+enter", lambda: (s.call("type", name=name, text="eps\\"), keys(("return", [])), s.call("type", name=name, text="zeta")))
step("ctrl+j", lambda: (s.call("type", name=name, text="eta"), keys(("j", ["control"])), s.call("type", name=name, text="theta")))
step("multiline-paste", lambda: s.call("paste", name=name, text="pasted one\npasted two\npasted three"))
step("unicode", lambda: s.call("type", name=name, text="Привет 😀 漢字 é"))
step("option+b-meta", lambda: (s.call("type", name=name, text="one two three"), keys(("b", ["option"])), s.call("type", name=name, text="X")))


def image_paste():
    s.call("clipboardSetImage", path=f"{ROOT}/fixtures/red-square.png")
    keys(("v", ["control"]))


def image_cmd_v():
    s.call("clipboardSetImage", path=f"{ROOT}/fixtures/red-square.png")
    s.call("pasteClipboard", name=name)


try:
    step("image-ctrl+v", image_paste, settle=2.0)
    step("image-cmd+v", image_cmd_v, settle=2.0)
finally:
    s.call("clipboardRestore")  # the user's clipboard, also when a step fails
step("drop-png-path", lambda: s.call("drop", name=name, paths=["/private/tmp/aidesk-fixtures/phase-00/drop dir/кадр 1.png"]), settle=2.0)
step("drop-text-path", lambda: s.call("drop", name=name, paths=[f"{ROOT}/fixtures/unicode.txt"]), settle=1.0)
json.dump(results, open(out_path, "w"), ensure_ascii=False, indent=1)
for label, r in results.items():
    print("==", label)
    print("\n".join(r["screen"][-8:]))
