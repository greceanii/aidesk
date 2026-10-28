"""Summary of the beta's activity log (phase 11, `ActivityLog`).

Usage: python3 -I Scripts/activity-summary.py <activity-YYYY-MM-DD.jsonl> [more files]

Reads the JSON lines AIDesk wrote (~/Library/Logs/dev.aidesk.AIDesk/) and
prints the machine, the launches, sleeps and quits, then one row per hour:
AIDesk's memory and CPU, the terminals' programs, the live sessions and the
agents waiting, the main thread's worst lateness while the app was active,
and the Mac's free memory, load and heat. Reads the files only.
"""
import json
import statistics
import sys


def load(paths):
    lines = []
    for path in paths:
        with open(path, encoding="utf-8") as handle:
            for row in handle:
                row = row.strip()
                if row:
                    try:
                        lines.append(json.loads(row))
                    except json.JSONDecodeError:
                        print(f"skipped a line that is not JSON in {path}", file=sys.stderr)
    return sorted(lines, key=lambda line: line.get("wall", ""))


def get(line, *keys, default=None):
    for key in keys:
        if not isinstance(line, dict) or key not in line:
            return default
        line = line[key]
    return line


THERMAL = ["nominal", "fair", "serious", "critical"]


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    lines = load(sys.argv[1:])
    if not lines:
        sys.exit("no lines")
    for line in lines:
        if line.get("event") == "launch":
            versions = line.get("versions", {})
            print(f"{line['wall']}  launch  AIDesk {versions.get('aidesk')}, {versions.get('machine')} "
                  f"({versions.get('cpu')}, {versions.get('cores')} cores, {versions.get('memoryGB')} GB), "
                  f"macOS {versions.get('macOS')}")
        elif line.get("event") in ("sleep", "wake", "quit"):
            print(f"{line['wall']}  {line['event']}")
    samples = [line for line in lines if line.get("event") == "sample"]
    print(f"\n{len(samples)} samples from {samples[0]['wall'] if samples else '-'} "
          f"to {samples[-1]['wall'] if samples else '-'}\n")
    header = ("hour", "app MB med/max", "app CPU% avg/max", "progs MB max", "progs CPU% avg",
              "live max", "waiting max", "hang worst ms", ">100ms", "free mem% min", "load max", "heat")
    print(" | ".join(header))
    hours = {}
    for sample in samples:
        hours.setdefault(sample["wall"][:13], []).append(sample)
    for hour, rows in hours.items():
        footprint = [get(r, "app", "footprintMB", default=0) for r in rows]
        cpu = [get(r, "app", "cpuPercentOfCore") for r in rows if get(r, "app", "cpuPercentOfCore") is not None]
        programs = [get(r, "programs", "residentMB", default=0) for r in rows]
        programs_cpu = [get(r, "programs", "cpuPercentOfCore") for r in rows
                        if get(r, "programs", "cpuPercentOfCore") is not None]
        worst = max((get(r, "mainThread", "worstMs", default=0) for r in rows), default=0)
        over = sum(get(r, "mainThread", "over100Ms", default=0) for r in rows)
        free = [get(r, "system", "memoryAvailablePercent", default=-1) for r in rows]
        loads = [(get(r, "system", "loadAverage", default=[0]) or [0])[0] for r in rows]
        heat = max((THERMAL.index(t) for t in (get(r, "system", "thermalState") for r in rows) if t in THERMAL),
                   default=0)
        print(" | ".join(str(value) for value in (
            hour.replace("T", " ") + "h",
            f"{statistics.median(footprint):.0f}/{max(footprint):.0f}",
            f"{statistics.mean(cpu):.1f}/{max(cpu):.1f}" if cpu else "-",
            f"{max(programs):.0f}",
            f"{statistics.mean(programs_cpu):.1f}" if programs_cpu else "-",
            max(get(r, "counts", "liveSessions", default=0) for r in rows),
            max(get(r, "counts", "waitingForYou", default=0) for r in rows),
            f"{worst:.0f}", over, min(free), f"{max(loads):.1f}", THERMAL[heat],
        )))


if __name__ == "__main__":
    main()
