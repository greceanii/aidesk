#!/usr/bin/env python3
"""00.5 / 00.6 checks against a running spike (scripts/launch-clean.sh).

Writes JSON results to the path in argv[1] (default: stdout); argv[2:] selects
checks. Exits with status 1 when any check fails.
"""
import json, os, re, signal, subprocess, sys, time, traceback
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "scripts"))
from spikectl import Spike, SpikeError

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
FX = os.path.join(ROOT, "fixtures")
CWD = "/private/tmp/aidesk-fixtures/phase-00/proj-a"
PY = "/usr/bin/python3"
s = Spike()
results = []


def check(test_id, fn):
    started = time.time()
    try:
        detail = fn()
        results.append({"id": test_id, "status": "PASS", "detail": detail, "sec": round(time.time() - started, 2)})
    except Exception as error:  # record and continue with the next check
        results.append({"id": test_id, "status": "FAIL", "detail": f"{error}",
                        "trace": traceback.format_exc()[-800:], "sec": round(time.time() - started, 2)})


def cleanup(keep):
    """Ends and removes the sessions a check started, also after a failure."""
    for sess in s.call("list")["sessions"]:
        if sess["name"] in keep:
            continue
        if sess["running"]:
            s.call("terminate", name=sess["name"])
            try:
                s.wait_exit(sess["name"], timeout=3)
            except SpikeError:  # an interactive zsh ignores SIGTERM
                os.kill(sess["pid"], signal.SIGKILL)
                s.wait_exit(sess["name"])
        s.call("remove", name=sess["name"])


def is_alive(pid):
    return subprocess.run(["kill", "-0", str(pid)], capture_output=True).returncode == 0


def process_group(pid):
    out = subprocess.run(["ps", "-o", "pgid=", "-p", str(pid)], capture_output=True, text=True).stdout
    return int(out) if out.strip() else None


def signals(name, kind=None):
    items = s.call("signals", name=name)["signals"]
    return [x for x in items if kind is None or x["kind"] == kind]


def attach_detach_50():
    s.call("start", name="tick", argv=[PY, f"{FX}/ticker.py"], cwd=CWD, pane=0)
    s.call("start", name="other", argv=["/bin/zsh", "-f"], cwd=CWD)
    pid = next(x for x in s.call("list")["sessions"] if x["name"] == "tick")["pid"]
    time.sleep(0.5)
    for i in range(50):
        target = 0 if i % 2 == 0 else 1
        s.call("show", name="other", pane=target)
        s.call("hide", name="tick") if i % 3 == 0 else None
        time.sleep(0.05)
        s.call("show", name="tick", pane=1 - target)
        info = next(x for x in s.call("list")["sessions"] if x["name"] == "tick")
        assert info["pid"] == pid and info["running"], f"iteration {i}: {info}"
        assert info["inWindow"], f"iteration {i}: tick not in window"
    time.sleep(0.5)
    text = s.call("buffer", name="tick", lastLines=100000)["text"]
    ticks = [int(n) for n in re.findall(r"tick (\d+)", text)]
    gaps = [b for a, b in zip(ticks, ticks[1:]) if b != a + 1]
    assert ticks and not gaps, f"ticks {ticks[:3]}..{ticks[-3:]}, gaps {gaps[:5]}"
    runid = next(x for x in s.call("list")["sessions"] if x["name"] == "tick")["runID"]
    return {"pid": pid, "runID": runid, "switches": 50, "ticks": [ticks[0], ticks[-1]], "gaps": 0}


def burst_hidden():
    n = 200000
    s.call("start", name="burst", argv=[PY, f"{FX}/burst.py", str(n)], cwd=CWD)  # never shown
    started = time.time()
    while True:
        text = s.call("buffer", name="burst", lastLines=3)["text"]
        if f"BURST-DONE {n}" in text:
            break
        assert time.time() - started < 120, "burst did not finish while hidden"
        time.sleep(0.2)
    elapsed = time.time() - started
    s.call("show", name="burst", pane=0)
    time.sleep(0.3)
    screen = s.screen_text("burst")
    assert f"BURST-DONE {n}" in screen and f"burst line {n:08d}" in screen, screen[-300:]
    s.call("key", name="burst", key="return")
    s.wait_exit("burst")
    mb = n * 82 / 1e6
    return {"lines": n, "MB": round(mb, 1), "sec_hidden": round(elapsed, 2), "MBps": round(mb / elapsed, 1)}


def unicode_cat():
    s.call("start", name="uni", argv=["/bin/cat", f"{FX}/unicode.txt"], cwd=CWD, pane=0)
    s.wait_exit("uni")
    screen = s.screen_text("uni")
    expected = ["съешь же ещё", "漢字かなカナ", "😀", "👩‍💻", "שלום", "┌─┬─┐"]
    missing = [e for e in expected if e not in screen]
    assert not missing, f"missing {missing}; screen:\n{screen}"
    return {"rows": screen.splitlines()[:8]}


def multiline_paste():
    s.call("start", name="paste", argv=[PY, f"{FX}/keybytes.py", "--bracketed"], cwd=CWD, pane=0)
    s.wait_screen("paste", "KEYBYTES-READY")
    s.call("paste", name="paste", text="line one\nline two\n")
    time.sleep(0.4)
    text = s.call("buffer", name="paste", lastLines=50)["text"]
    joined = text.replace("\n", "")  # RX lines wrap at the pane width
    rx = " ".join(re.findall(r"RX ((?:[0-9a-f]{2} ?)+)", joined))
    assert rx.startswith("1b 5b 32 30 30 7e") and "1b 5b 32 30 31 7e" in rx, rx
    s.call("type", name="paste", text="QUIT")
    s.wait_exit("paste")
    return {"rx": rx, "note": "bracketed paste start/end markers present; newline sent as 0a (LF) inside the markers"}


def alt_screen():
    s.call("start", name="alt", argv=["/bin/zsh", "-f"], cwd=CWD, pane=0)
    s.wait_screen("alt", r"%")
    s.call("type", name="alt", text=f"echo BEFORE-ALT; {PY} {FX}/altscreen.py\r")
    s.wait_screen("alt", "ALT-SCREEN")
    s.call("hide", name="alt")
    time.sleep(0.3)
    s.call("show", name="alt", pane=0)
    screen_alt = s.screen_text("alt")
    assert "ALT-SCREEN" in screen_alt and "BEFORE-ALT" not in screen_alt
    s.call("key", name="alt", key="x")
    screen = s.wait_screen("alt", "ALT-EXIT")
    assert "BEFORE-ALT" in screen and "ALT-SCREEN" not in screen, screen
    s.call("type", name="alt", text="exit\r")
    s.wait_exit("alt")
    return {"alt_seen_after_reattach": True, "normal_restored": True}


def resize():
    s.call("start", name="winch", argv=["/bin/zsh", f"{FX}/winch.sh"], cwd=CWD, pane=0)
    first = s.wait_screen("winch", r"SIZE \d+ \d+")
    s.call("windowSize", width=1400, height=800)
    time.sleep(0.6)
    s.call("termResize", name="winch", cols=100, rows=30)
    time.sleep(0.6)
    sizes = re.findall(r"SIZE (\d+) (\d+)", s.screen_text("winch"))
    s.call("windowSize", width=1100, height=700)
    s.call("terminate", name="winch")
    s.wait_exit("winch")
    assert len(sizes) >= 3 and sizes[-1] == ("30", "100"), sizes
    return {"sizes": sizes, "sizeSignals": [x["detail"] for x in signals("winch", "size")][-4:]}


def ctrl_c():
    s.call("start", name="cc", argv=["/bin/zsh", "-f"], cwd=CWD, pane=0)
    s.wait_screen("cc", r"%")
    s.call("type", name="cc", text="sleep 100; echo AFTER-SLEEP\r")
    time.sleep(0.5)
    s.call("key", name="cc", key="c", mods=["control"])
    time.sleep(0.5)
    s.call("type", name="cc", text="echo SHELL-ALIVE\r")
    screen = s.wait_screen("cc", r"(?m)^SHELL-ALIVE *$")
    info = next(x for x in s.call("list")["sessions"] if x["name"] == "cc")
    assert info["running"] and "AFTER-SLEEP" not in screen.replace("echo AFTER-SLEEP", ""), screen
    s.call("type", name="cc", text="exit 3\r")
    exit_info = s.wait_exit("cc")
    assert exit_info["exitCode"] == 3, exit_info
    return {"interrupted_foreground": True, "shell_survived": True, "exitCode": 3}


def copy_selection():
    # Selection is driven by the mouse; here we check select-all + copy through the menu path.
    s.call("start", name="copy", argv=["/bin/zsh", "-f"], cwd=CWD, pane=0)
    s.wait_screen("copy", r"%")
    s.call("type", name="copy", text="echo COPY-MARKER-42\r")
    # The echoed command line contains the marker too; the output is a line of its own.
    output_line = r"(?m)^COPY-MARKER-42 *$"
    s.wait_screen("copy", output_line)
    try:
        s.call("clipboardSetText", text="placeholder")
        state = s.call("activate")
        time.sleep(0.3)
        s.call("key", name="copy", key="a", mods=["command"])
        s.call("key", name="copy", key="c", mods=["command"])
        via_menu = s.call("clipboardGetText")["text"] or ""
        s.call("copyAll", name="copy")
        copied = s.call("clipboardGetText")["text"] or ""
    finally:
        s.call("clipboardRestore")
    s.call("type", name="copy", text="exit\r")
    s.wait_exit("copy")
    assert re.search(output_line, copied), repr(copied[:200])
    return {"copied_contains_output_line": True, "chars": len(copied), "appActive": state["active"],
            "menuShortcutCopied": bool(re.search(output_line, via_menu))}


def osc_signals():
    try:
        # A known clipboard value shows whether OSC 52 from the fixture replaced it.
        s.call("clipboardSetText", text="R09-placeholder")
        s.call("start", name="osc", argv=["/bin/zsh", f"{FX}/osc-emitter.sh"], cwd=CWD, pane=0)
        s.wait_exit("osc")
        time.sleep(0.3)
        clipboard = s.call("clipboardGetText")["text"]
    finally:
        s.call("clipboardRestore")
    recs = signals("osc")
    got = {}
    for r in recs:
        code = r["detail"].split(";", 1)[0] if r["kind"] == "osc" else r["kind"]
        got.setdefault(code, []).append(r["detail"][:80])
    titles = [x["detail"] for x in signals("osc", "title")]
    bells = len(signals("osc", "bell"))
    cwd = [x["detail"] for x in signals("osc", "cwd")]
    clipboard_signals = [x["detail"] for x in signals("osc", "clipboard")]
    osc = " | ".join(x["detail"] for x in signals("osc", "osc"))

    missing = [code for code in ["0", "2", "7", "9", "52", "99", "133", "777"] if code not in got]
    assert not missing, f"OSC codes not received: {missing}; got {sorted(got)}"
    for marker in ["133;A", "133;B", "133;C", "133;D;0", "9;fixture osc9 message", "9;notify from cat",
                   "99;i=1:d=0;fixture osc99 title", "777;notify;fixture 777 title"]:
        assert marker in osc, f"{marker!r} not in OSC records"
    for title in ["fixture title zero", "fixture title two", "title from cat"]:
        assert title in titles, f"title {title!r} not in {titles}"
    assert bells >= 1, "no BEL recorded"
    assert any(CWD in c for c in cwd), f"cwd {CWD} not in {cwd}"
    # OSC 52 is denied both ways, and its payload is not recorded.
    assert sorted(clipboard_signals) == ["read denied", "write denied, 11 bytes"], clipboard_signals
    assert clipboard == "R09-placeholder", "OSC 52 replaced the clipboard"
    assert "T1NDNTItV1JJVEU" not in osc, "OSC 52 payload was recorded"
    return {"osc": got, "titles": titles, "bells": bells, "cwd": cwd, "clipboard": clipboard_signals}


def process_tree_cleanup():
    s.call("start", name="tree", argv=["/bin/zsh", f"{FX}/spawn-tree.sh"], cwd=CWD, pane=0)
    s.wait_screen("tree", "TREE-READY")
    time.sleep(0.3)
    screen = s.screen_text("tree")
    # Line starts matter: "CHILD 123" is also a substring of "GRANDCHILD 123".
    child = int(re.search(r"(?m)^CHILD (\d+)", screen).group(1))
    grand = int(re.search(r"(?m)^GRANDCHILD (\d+)", screen).group(1))
    own_group = int(re.search(r"(?m)^OWN-GROUP (\d+)", screen).group(1))
    leader = next(x for x in s.call("list")["sessions"] if x["name"] == "tree")["pid"]
    try:
        deadline = time.time() + 5
        while process_group(own_group) != own_group:
            assert time.time() < deadline, "the own-group process did not create its group"
            time.sleep(0.1)
        s.call("terminate", name="tree")
        s.wait_exit("tree")
        time.sleep(1.0)
        same_group_alive = [p for p in (leader, child, grand) if is_alive(p)]
        own_group_survived = is_alive(own_group)
    finally:
        if is_alive(own_group):
            os.kill(own_group, signal.SIGKILL)
    assert not same_group_alive, f"alive after terminate: {same_group_alive}"
    # The case ADR-002 is about: SIGHUP from the closed PTY reaches only the
    # foreground group, so the runtime has to end other groups itself.
    assert own_group_survived, "a process in its own group was expected to survive terminate"
    return {"leader": leader, "child": child, "grandchild": grand, "same_group_alive": same_group_alive,
            "own_group": own_group, "own_group_survived_terminate": own_group_survived,
            "note": "terminate = SIGTERM to the session leader; its group ends by SIGHUP when the PTY "
                    "closes; a process in its own group survives (killed by the test)"}


def signal_paging():
    # Two records per title (osc + title): far more than the 2000 records a session keeps.
    script = "for i in {1..2600}; do printf '\\e]2;title %d\\a' $i; done"
    s.call("start", name="many", argv=["/bin/zsh", "-f", "-c", script], cwd=CWD)
    s.wait_exit("many")
    # OSC records reach the log through a main-actor hop, after the exit record.
    deadline, after_full = time.time() + 10, -1
    while True:
        time.sleep(0.3)
        current = s.call("signals", name="many", since=0)["next"]
        if current == after_full and current >= 2 * 2600 + 2:
            break
        assert time.time() < deadline, f"signal log still growing: {current}"
        after_full = current
    page = s.call("signals", name="many", since=0)
    assert page["next"] == after_full and page["dropped"] > 0, {k: page[k] for k in ("next", "dropped")}
    assert after_full == page["dropped"] + len(page["signals"]), {k: page[k] for k in ("next", "dropped")}
    kept = [(x["kind"], x["detail"]) for x in page["signals"]]
    for record in [("title", "title 2600"), ("osc", "2;title 2600"), ("exit", "0")]:
        assert record in kept, f"{record} not kept"
    # Before the fix `next` stopped at 2000 and every later page was empty.
    newest = s.call("signals", name="many", since=after_full - 1)
    assert len(newest["signals"]) == 1 and newest["dropped"] == 0, newest
    try:
        s.call("signals", name="many", since=-1)
        raise AssertionError("negative since was accepted")
    except SpikeError as error:
        assert "since must be an integer" in str(error), error
    try:
        s.call("buffer", name="many", lastLines=-1)
        raise AssertionError("negative lastLines was accepted")
    except SpikeError as error:
        assert "lastLines must be an integer" in str(error), error
    s.call("ping")
    return {"next": after_full, "dropped": page["dropped"], "kept": len(page["signals"]),
            "negative_args": "rejected"}


def drop_control_chars():
    # Without bracketed paste a raw LF would be sent as CR, that is Enter.
    s.call("start", name="dropnl", argv=[PY, f"{FX}/keybytes.py"], cwd=CWD, pane=0)
    s.wait_screen("dropnl", "KEYBYTES-READY")
    s.call("drop", name="dropnl", paths=["/private/tmp/aidesk-fixtures/phase-00/a\nrm -rf x\n.png"])
    time.sleep(0.4)
    text = s.call("buffer", name="dropnl", lastLines=50)["text"].replace("\n", "")
    rx = " ".join(re.findall(r"RX ((?:[0-9a-f]{2} ?)+)", text)).split()
    s.call("type", name="dropnl", text="QUIT")
    s.wait_exit("dropnl")
    received = bytes(int(b, 16) for b in rx).decode()
    assert "\r" not in received and "\n" not in received, repr(received)
    assert received == "$'/private/tmp/aidesk-fixtures/phase-00/a\\nrm -rf x\\n.png' ", repr(received)
    return {"received": received}


tests = {
    "R01-attach-detach-50": attach_detach_50,
    "R02-burst-hidden": burst_hidden,
    "R03-unicode": unicode_cat,
    "R04-multiline-paste": multiline_paste,
    "R05-alt-screen-reattach": alt_screen,
    "R06-resize": resize,
    "R07-ctrl-c": ctrl_c,
    "R08-copy-select-all": copy_selection,
    "R09-osc-signals": osc_signals,
    "R10-process-tree": process_tree_cleanup,
    "R11-signal-paging": signal_paging,
    "R12-drop-control-chars": drop_control_chars,
}
only = sys.argv[2:] if len(sys.argv) > 2 else list(tests)
existing = {sess["name"] for sess in s.call("list")["sessions"]}
for test_id in only:
    check(test_id, tests[test_id])
    cleanup(keep=existing)
out = json.dumps(results, ensure_ascii=False, indent=1)
if len(sys.argv) > 1 and sys.argv[1] != "-":
    open(sys.argv[1], "w").write(out)
print(out)
sys.exit(1 if any(r["status"] != "PASS" for r in results) else 0)
