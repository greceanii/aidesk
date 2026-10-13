#!/usr/bin/env python3
"""00.12 Release baseline: empty window, 1 visible terminal, +10 hidden fixture PTYs.

Separates the app process from child processes. CPU = CPU-seconds delta over the
sample window / window length (100% = one core). RSS from ps; footprint from task_info.
Usage: baseline.py <out.json> [warmup_s] [sample_s]
"""
import json, os, statistics, subprocess, sys, time
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "scripts"))
from spikectl import Spike

FX = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "fixtures"))
out_path = sys.argv[1]
warmup = float(sys.argv[2]) if len(sys.argv) > 2 else 30
sample = float(sys.argv[3]) if len(sys.argv) > 3 else 60
s = Spike()


def cpu_seconds(pid):
    t = subprocess.run(["ps", "-o", "time=", "-p", str(pid)], capture_output=True, text=True).stdout.strip()
    if not t:
        return 0.0
    parts = t.split(":")
    seconds = float(parts[-1]) + 60 * float(parts[-2])
    if len(parts) == 3:
        seconds += 3600 * float(parts[0])
    return seconds


def rss_mb(pid):
    t = subprocess.run(["ps", "-o", "rss=", "-p", str(pid)], capture_output=True, text=True).stdout.strip()
    return int(t) / 1024 if t else 0.0


def descendants(root):
    rows = [l.split() for l in subprocess.run(["ps", "-axo", "pid=,ppid="], capture_output=True, text=True).stdout.splitlines()]
    result, frontier = [], [str(root)]
    while frontier:
        parent = frontier.pop()
        for pid, ppid in rows:
            if ppid == parent:
                result.append(int(pid))
                frontier.append(pid)
    return result


def measure(label):
    app = s.call("ping")["pid"]
    time.sleep(warmup)
    kids = descendants(app)
    a0, k0 = cpu_seconds(app), sum(cpu_seconds(k) for k in kids)
    t0 = time.time()
    time.sleep(sample)
    dt = time.time() - t0
    a1, k1 = cpu_seconds(app), sum(cpu_seconds(k) for k in kids)
    st = s.call("stats")
    row = {
        "stage": label,
        "app_rss_mb": round(rss_mb(app), 1),
        "app_footprint_mb": round(st["footprintMB"], 1),
        "app_cpu_pct": round(100 * (a1 - a0) / dt, 2),
        "children": len(kids),
        "children_rss_mb": round(sum(rss_mb(k) for k in kids), 1),
        "children_cpu_pct": round(100 * (k1 - k0) / dt, 2),
        "sessions": st["sessions"], "attached_views": st["attachedViews"],
        "warmup_s": warmup, "sample_s": round(dt, 1),
    }
    print(json.dumps(row), flush=True)
    return row


rows = [measure("empty window")]
s.call("start", name="vis", argv=["/bin/zsh", "-f"], cwd="/private/tmp", pane=0)
rows.append(measure("1 visible zsh"))
for i in range(10):
    s.call("start", name=f"hid{i}", argv=["/bin/zsh", f"{FX}/silent.sh"], cwd="/private/tmp")
rows.append(measure("1 visible + 10 hidden silent PTY"))

# Switch timing: control round trip for show(), 20 switches between two live sessions.
s.call("start", name="vis2", argv=["/bin/zsh", "-f"], cwd="/private/tmp")
time.sleep(1)
times = []
for i in range(20):
    target = "vis2" if i % 2 == 0 else "vis"
    t0 = time.perf_counter()
    s.call("show", name=target, pane=0)
    s.call("screen", name=target)
    times.append((time.perf_counter() - t0) * 1000)
times.sort()
switch = {"count": 20, "p50_ms": round(statistics.median(times), 2), "p95_ms": round(times[18], 2), "max_ms": round(times[-1], 2),
          "note": "attach view + read snapshot over the control socket; not a rendered-frame measurement"}
print(json.dumps(switch))

# Hidden burst throughput in this build.
n = 200000
s.call("start", name="burst", argv=["/usr/bin/python3", f"{FX}/burst.py", str(n)], cwd="/private/tmp")
t0 = time.time()
while f"BURST-DONE {n}" not in s.call("buffer", name="burst", lastLines=3)["text"]:
    time.sleep(0.1)
dt = time.time() - t0
burst = {"lines": n, "MB": round(n * 82 / 1e6, 1), "sec": round(dt, 2), "MBps": round(n * 82 / 1e6 / dt, 1),
         "app_rss_after_mb": round(rss_mb(s.call("ping")["pid"]), 1)}
print(json.dumps(burst))
s.call("type", name="burst", text="\r")  # let burst.py exit
json.dump({"rows": rows, "switch": switch, "burst": burst}, open(out_path, "w"), indent=1)
