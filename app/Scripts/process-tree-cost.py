"""Read-only cost of an app's process tree (phase 09.11: AIDesk against PhpStorm).

Usage: python3 -I Scripts/process-tree-cost.py <app name or pid> [seconds] [--json file]

Finds the app's main process (by PID, or the oldest process whose command
path contains the name, e.g. "PhpStorm.app" or "AIDesk.app"), follows its
descendants by parent PID, and samples them with `ps` at the start and after
`seconds` (default 60): resident memory (RSS) at the end, CPU time used in
between (% of one core). The processes are grouped into the app itself
(the main process and the helpers of its bundle: JCEF, fsnotifier, the hook
command) and the command-line side (Claude Code, Codex, node, MCP servers,
shells, other). It never signals, attaches to or changes a process; it only
reads the process table, like `ps` itself.
"""
import json
import subprocess
import sys
import time


def table():
    rows = subprocess.run(["/bin/ps", "-A", "-o", "pid=,ppid=,rss=,time=,lstart=,command="],
                          capture_output=True, text=True).stdout.splitlines()
    procs = {}
    for row in rows:
        parts = row.split(None, 4)
        if len(parts) < 5:
            continue
        pid, ppid, rss, cpu, rest = parts
        # lstart is five words ("Tue Oct 20 19:00:00 2026"), then the command.
        words = rest.split(None, 5)
        start, command = " ".join(words[:5]), words[5] if len(words) > 5 else ""
        procs[int(pid)] = {"ppid": int(ppid), "rss": int(rss), "cpu": seconds(cpu), "start": start, "command": command}
    return procs


def seconds(text):
    total = 0.0
    for part in text.replace("-", ":").split(":"):
        total = total * 60 + float(part)
    return total


def find_root(procs, key):
    if key.isdigit():
        return int(key)
    candidates = [p for p, info in procs.items() if key in info["command"].split(" -")[0]]
    if not candidates:
        sys.exit(f"no process whose command contains {key!r}")
    # The main process: the one whose parent is not itself a candidate.
    roots = [p for p in candidates if procs[p]["ppid"] not in candidates]
    return min(roots or candidates)


def tree(procs, root):
    members, frontier = {root}, [root]
    while frontier:
        parent = frontier.pop()
        for pid, info in procs.items():
            if info["ppid"] == parent and pid not in members:
                members.add(pid)
                frontier.append(pid)
    return members


def group(command, root_command):
    exe = command.split(" ")[0]
    name = exe.rsplit("/", 1)[-1].lower()
    bundle = root_command.split(".app/")[0] + ".app/" if ".app/" in root_command else None
    if bundle and exe.startswith(bundle):
        return "app"
    low = command.lower()
    if "claude" in name or "/claude" in low.split(" ")[0] or "@anthropic-ai/claude-code" in low:
        return "claude"
    if "codex" in name or "@openai/codex" in low:
        return "codex"
    if "mcp" in low:
        return "mcp"
    if name in ("node", "bun", "deno"):
        return "node"
    if name in ("zsh", "bash", "sh", "fish", "-zsh", "login"):
        return "shell"
    return "other"


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    out = sys.argv[sys.argv.index("--json") + 1] if "--json" in sys.argv else None
    if out in args:
        args.remove(out)
    key = args[0]
    duration = float(args[1]) if len(args) > 1 else 60
    first = table()
    root = find_root(first, key)
    begin = time.time()
    time.sleep(duration)
    second = table()
    elapsed = time.time() - begin
    members = tree(second, root)
    root_command = second[root]["command"]
    groups = {}
    for pid in sorted(members):
        info = second[pid]
        before = first.get(pid)
        # A process started in between (another start time) counts from zero.
        used = info["cpu"] - (before["cpu"] if before and before["start"] == info["start"] else 0)
        g = groups.setdefault(group(info["command"], root_command), {"processes": 0, "rssMB": 0.0, "cpuPercent": 0.0})
        g["processes"] += 1
        g["rssMB"] += info["rss"] / 1024
        g["cpuPercent"] += used / elapsed * 100
    for g in groups.values():
        g["rssMB"] = round(g["rssMB"], 1)
        g["cpuPercent"] = round(g["cpuPercent"], 2)
    cli = {k: v for k, v in groups.items() if k != "app"}
    result = {
        "root": root, "rootCommand": root_command.split(" -")[0], "seconds": round(elapsed, 1), "groups": groups,
        "app": groups.get("app", {}),
        "cli": {"processes": sum(v["processes"] for v in cli.values()),
                "rssMB": round(sum(v["rssMB"] for v in cli.values()), 1),
                "cpuPercent": round(sum(v["cpuPercent"] for v in cli.values()), 2)},
        "load": round(float(subprocess.run(["/usr/sbin/sysctl", "-n", "vm.loadavg"], capture_output=True,
                                           text=True).stdout.split()[1].replace(",", ".")), 2),
    }
    print(f"{result['rootCommand']} (pid {root}), {result['seconds']} s, load {result['load']}")
    for name, g in sorted(groups.items()):
        print(f"  {name:7s} {g['processes']:3d} processes  RSS {g['rssMB']:8.1f} MB  CPU {g['cpuPercent']:6.2f}% of a core")
    print(f"  app side: RSS {result['app'].get('rssMB', 0)} MB, CPU {result['app'].get('cpuPercent', 0)}%; "
          f"command-line side: RSS {result['cli']['rssMB']} MB, CPU {result['cli']['cpuPercent']}%")
    if out:
        with open(out, "w") as handle:
            json.dump(result, handle, indent=2)


main()
