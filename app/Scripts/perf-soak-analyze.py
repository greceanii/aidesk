"""Analyses a phase 09 soak (Scripts/perf-soak.sh): drift of memory, descriptors,
threads, processes, disk and the database after the warm-up, CPU and wakeups,
the recordings' rotation, the main thread, and the outside samples.

Usage: python3 -I Scripts/perf-soak-analyze.py <soak folder>
Prints a plain-text summary; nothing is written.
"""
import json
import pathlib
import re
import statistics
import sys

folder = pathlib.Path(sys.argv[1])


def lines(name):
    path = folder / name
    if not path.exists():
        return []
    return [json.loads(row) for row in path.read_text().splitlines() if row.strip()]


def slope_per_hour(rows, key):
    """Least-squares slope of key over t (seconds), per hour."""
    points = [(r["t"], r[key]) for r in rows if isinstance(r.get(key), (int, float))]
    if len(points) < 3:
        return None
    n = len(points)
    mean_t = sum(t for t, _ in points) / n
    mean_v = sum(v for _, v in points) / n
    var = sum((t - mean_t) ** 2 for t, _ in points)
    if var == 0:
        return None
    return sum((t - mean_t) * (v - mean_v) for t, v in points) / var * 3600


def quantile(values, q):
    values = sorted(values)
    if not values:
        return None
    return values[min(len(values) - 1, int(q * len(values)))]


def describe(rows, key):
    values = [r[key] for r in rows if isinstance(r.get(key), (int, float))]
    if not values:
        return f"{key}: no data"
    return (f"{key}: first {values[0]}, last {values[-1]}, min {min(values)}, max {max(values)}, "
            f"mean {statistics.fmean(values):.2f}")


samples = lines("samples.jsonl")
external = lines("external.jsonl")
result = json.loads((folder / "result.json").read_text()) if (folder / "result.json").exists() else {}
if not samples:
    sys.exit(f"no samples in {folder}")
span = samples[-1]["t"]
# Warm-up: the first 15 minutes of a long run, the first 3 of a short one.
warmup = 900 if span >= 3600 else 180
steady = [r for r in samples if r["t"] >= warmup]
gaps = [b["t"] - a["t"] for a, b in zip(samples, samples[1:])]
interval = statistics.median(gaps) if gaps else 0
print(f"soak {folder.name}: {span / 3600:.2f} h, {len(samples)} samples every {interval} s "
      f"(longest gap {max(gaps) if gaps else 0} s), warm-up {warmup // 60} min excluded from the drift")
if "error" in result:
    print(f"ERROR in the run: {result['error']}")
env = result.get("environment", {})
print(f"setup: {env.get('screen')} {env.get('screenFPS')} Hz x{env.get('backingScale')}, recordings limit "
      f"{env.get('recordingLimitMB')} MB, files {env.get('fileLimitSoft')}, {env.get('app')}")
print(f"actions: {result.get('actions')}; samples written {result.get('samples')}")
print()
print("Drift after the warm-up (least squares, per hour):")
for key, unit in [("physFootprintMB", "MB"), ("residentMB", "MB"), ("descriptors", ""), ("threads", ""),
                  ("descendants", ""), ("descendantsResidentMB", "MB"), ("sessions", ""),
                  ("recordingsMB", "MB"), ("databaseMB", "MB")]:
    slope = slope_per_hour(steady, key)
    text = "n/a" if slope is None else f"{slope:+.2f} {unit}/h"
    print(f"  {key:24s} {text:>14s}   {describe(steady, key)}")
print()
foot = [r["physFootprintMB"] for r in steady if "physFootprintMB" in r]
if len(foot) >= 4:
    quarter = max(1, len(foot) // 4)
    print(f"footprint: median of the first quarter {statistics.median(foot[:quarter]):.1f} MB, "
          f"of the last quarter {statistics.median(foot[-quarter:]):.1f} MB, max {max(foot):.1f} MB")
cpu = [r["appCPUPercentOfCore"] for r in steady if "appCPUPercentOfCore" in r]
desc = [r["descendantsCPUPercentOfCore"] for r in steady if "descendantsCPUPercentOfCore" in r]
wake = [r["wakeupsPerSecond"] for r in steady if "wakeupsPerSecond" in r]
disk = [r["diskWrittenKBPerSecond"] for r in steady if "diskWrittenKBPerSecond" in r]
print(f"app CPU: mean {statistics.fmean(cpu):.2f}% of a core, p95 {quantile(cpu, 0.95)}%, max {max(cpu)}%")
print(f"descendants CPU: mean {statistics.fmean(desc):.2f}%, p95 {quantile(desc, 0.95)}%")
if wake:
    print(f"app wakeups: mean {statistics.fmean(wake):.1f}/s, p95 {quantile(wake, 0.95)}/s")
if disk:
    print(f"app disk writes: mean {statistics.fmean(disk):.1f} KB/s, total about "
          f"{sum(disk) * interval / 1024:.0f} MB")
worst = [r["mainThread"].get("worstMs", 0) for r in samples if r.get("mainThread", {}).get("ticks")]
over = sum(r["mainThread"].get("over100Ms", 0) for r in samples if r.get("mainThread"))
if worst:
    print(f"main thread: worst lateness {max(worst)} ms; median of the per-sample worst {statistics.median(worst)} ms; "
          f"ticks later than 100 ms: {over}")
print(f"recordings: max {max(r.get('recordingsMB', 0) for r in samples)} MB (limit {env.get('recordingLimitMB')} MB), "
      f"removed for the limit: {result.get('removedRecordings', samples[-1].get('removedRecordings'))}")
print(f"database: {samples[0].get('databaseMB')} → {samples[-1].get('databaseMB')} MB")
print(f"zombies: max {max(r.get('zombies', 0) for r in samples)}; hook refusals: {samples[-1].get('hubRefused')}; "
      f"hook messages: {samples[-1].get('hubAccepted')}")
print(f"live runs: {describe(samples, 'liveRuns')}")
editor = result.get("editorMemory", [])
if editor:
    print("1 MB PHP file (Q36): " + "; ".join(
        f"min {e['minute']}: {e['beforeMB']} → shown {e['shownMB']} → after {e['afterMB']} MB" for e in editor[:6])
        + (" …" if len(editor) > 6 else ""))
print(f"end: {result.get('liveRunsAfterStop')} live, {result.get('zombiesAfterStop')} zombies, "
      f"{result.get('descriptorsAfterStop')} fds after the stop")
if external:
    ext_steady = [r for r in external if r["t"] >= warmup]
    print()
    print(f"outside ({len(external)} samples):")
    for key in ["appRSSMB", "children", "childrenRSSMB", "lsofRows", "dataMB"]:
        slope = slope_per_hour(ext_steady, key)
        print(f"  {key:16s} {'n/a' if slope is None else f'{slope:+.2f}/h':>12s}   {describe(ext_steady, key)}")
    cpu_s = [(r["t"], r["appCPUSeconds"]) for r in external]
    if len(cpu_s) >= 2 and cpu_s[-1][0] > cpu_s[0][0]:
        print(f"  app CPU by ps: {(cpu_s[-1][1] - cpu_s[0][1]) / (cpu_s[-1][0] - cpu_s[0][0]) * 100:.2f}% of a core")
    idle = [float(r["topIdleWakeups"]) for r in external if str(r.get("topIdleWakeups", "")).replace(".", "").isdigit()]
    if idle:
        print(f"  top idle wakeups (per 2 s sample): mean {statistics.fmean(idle):.0f}, max {max(idle):.0f}")
    print(f"  zombies max {max(r.get('zombies', 0) for r in external)}")


def heap_classes(path):
    """Classes of a `heap -s` snapshot: name → (count, bytes), and the total."""
    classes, total = {}, None
    for row in path.read_text(errors="replace").splitlines():
        if row.startswith("All zones:") and "bytes)" in row:
            total = int(row.split("(")[1].split()[0])
        parts = row.split()
        if len(parts) >= 4 and parts[0].isdigit() and parts[1].isdigit():
            # COUNT BYTES AVG CLASS_NAME  TYPE  BINARY: columns apart by two spaces or more.
            name = re.split(r"\s{2,}", row.split(None, 3)[3].strip())[0]
            count, size = classes.get(name, (0, 0))
            classes[name] = (count + int(parts[0]), size + int(parts[1]))
    return classes, total


def footprint_categories(path):
    """Dirty bytes by category of a `footprint` snapshot."""
    units = {"B": 1, "KB": 1 << 10, "MB": 1 << 20, "GB": 1 << 30}
    categories = {}
    for row in path.read_text(errors="replace").splitlines():
        parts = row.split()
        if len(parts) >= 8 and parts[1] in units and parts[0].replace(".", "").isdigit():
            categories[" ".join(parts[7:])] = float(parts[0]) * units[parts[1]]
    return categories


heaps = sorted((folder / "heap").glob("heap-*.txt"))
if len(heaps) >= 2:
    first, last = heap_classes(heaps[0]), heap_classes(heaps[-1])
    t0, t1 = int(heaps[0].stem.split("-")[1]), int(heaps[-1].stem.split("-")[1])
    print()
    print(f"heap ({len(heaps)} snapshots), min {t0 // 60} → min {t1 // 60}: "
          f"malloced {first[1] / 1048576:.1f} → {last[1] / 1048576:.1f} MB" if first[1] and last[1] else "heap: no totals")
    growth = sorted(((last[0].get(n, (0, 0))[1] - first[0].get(n, (0, 0))[1], n)
                     for n in set(first[0]) | set(last[0])), reverse=True)
    for size, name in growth[:15]:
        c0, b0 = first[0].get(name, (0, 0))
        c1, b1 = last[0].get(name, (0, 0))
        print(f"  {size / 1048576:+8.2f} MB  {c0:>8d} → {c1:<8d} objects  {name}")
    feet = sorted((folder / "heap").glob("footprint-*.txt"))
    if len(feet) >= 2:
        f0, f1 = footprint_categories(feet[0]), footprint_categories(feet[-1])
        print("footprint by category (dirty), first → last:")
        for name in sorted(set(f0) | set(f1), key=lambda n: f1.get(n, 0) - f0.get(n, 0), reverse=True)[:8]:
            print(f"  {(f1.get(name, 0) - f0.get(name, 0)) / 1048576:+8.2f} MB  "
                  f"{f0.get(name, 0) / 1048576:7.1f} → {f1.get(name, 0) / 1048576:7.1f} MB  {name}")
