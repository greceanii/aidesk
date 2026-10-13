#!/usr/bin/env python3
"""Builds per-run Codex `-c` overrides that define AIDesk hooks and trust them
for this run only, without writing ~/.codex/config.toml and without
--dangerously-bypass-hook-trust.

Codex reads hook trust (`hooks.state.<key>.trusted_hash`) from the user config
and from the session-flags layer (`-c`). The hash is computed by Codex itself:
we start `codex app-server` (stdio) with the same hook overrides and ask
`hooks/list` for each hook's key and current hash.

Usage: codex_hooks.py <codex-binary> <cwd>   -> prints JSON list of argv items
"""
import json, subprocess, sys, threading

EVENTS = ["SessionStart", "UserPromptSubmit", "PermissionRequest", "Stop", "SessionEnd", "Interrupt"]
TIMEOUT_SEC = 20


def hook_overrides():
    args = []
    for event in EVENTS:
        command = f'"$AIDESK_HOOK" codex {event}'
        value = '[{hooks=[{type="command",command=' + json.dumps(command) + ',timeout=3}]}]'
        args += ["-c", f"hooks.{event}={value}"]
    return args


def rpc(proc, message):
    proc.stdin.write(json.dumps(message) + "\n")
    proc.stdin.flush()


def read_response(proc, request_id):
    while True:
        line = proc.stdout.readline()
        if not line:
            raise RuntimeError("app-server closed stdout")
        message = json.loads(line)
        if message.get("id") == request_id:
            if "error" in message:
                raise RuntimeError(message["error"])
            return message["result"]


def trusted_overrides(codex, cwd):
    overrides = hook_overrides()
    proc = subprocess.Popen([codex, "app-server"] + overrides, cwd=cwd, text=True,
                            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    # readline() has no timeout: killing a silent app-server ends it with EOF.
    watchdog = threading.Timer(TIMEOUT_SEC, proc.kill)
    watchdog.start()
    try:
        rpc(proc, {"id": 1, "method": "initialize",
                   "params": {"clientInfo": {"name": "aidesk-spike", "version": "0.0.1"}}})
        read_response(proc, 1)
        rpc(proc, {"method": "initialized"})
        rpc(proc, {"id": 2, "method": "hooks/list", "params": {"cwds": [cwd]}})
        result = read_response(proc, 2)
    except RuntimeError:
        if not watchdog.is_alive():
            raise RuntimeError(f"app-server did not answer within {TIMEOUT_SEC} s")
        raise
    finally:
        watchdog.cancel()
        proc.stdin.close()
        proc.terminate()
        proc.wait(timeout=5)
    entries = [entry for group in result.get("data", []) for entry in group.get("hooks", [])]
    # One inline TOML table: hook keys contain dots ("config.toml"), which a
    # dotted `-c` path would split.
    states = [
        json.dumps(entry["key"]) + "={trusted_hash=" + json.dumps(entry["currentHash"]) + "}"
        for entry in entries
        if entry.get("source") == "sessionFlags" and "AIDESK_HOOK" in entry.get("command", "")
    ]
    trust = ["-c", "hooks.state={" + ",".join(states) + "}"] if states else []
    return overrides + trust, result


if __name__ == "__main__":
    args, raw = trusted_overrides(sys.argv[1], sys.argv[2])
    if "--raw" in sys.argv:
        print(json.dumps(raw, indent=1)[:6000])
    print(json.dumps(args))
