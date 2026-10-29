"""Prints the summary of a phase 09 perf-scale result (Scripts/perf-scale.sh).

Usage: python3 -I Scripts/perf-report.py <result.json>
"""
import json
import sys


def snap(s):
    return (f"RSS {s['residentMB']} MB, footprint {s['footprintMB']} MB, {s['descriptors']} fds, "
            f"{s['threads']} threads, {s['liveRuns']} live, {s['descendants']} descendants "
            f"({s['descendantsResidentMB']} MB), {s['renderers']} renderers, {s['zombies']} zombies, "
            f"visible {s.get('windowVisible')}")


def stage(name, s):
    mt = s.get("mainThread", {})
    print(f"  {name}: app CPU {s['appCPUPercentOfCore']}%, descendants {s['descendantsCPUPercentOfCore']}%, "
          f"wakeups {s.get('wakeupsPerSecond', '?')}/s, disk {s.get('diskWrittenKBPerSecond', '?')} KB/s, "
          f"main thread worst {mt.get('worstMs')} / p99 {mt.get('p99Ms')} ms, >100 ms {mt.get('over100Ms')}, "
          f"visible {s.get('windowVisible')}")
    print(f"    {snap(s['snapshot'])}")


def times(name, t):
    print(f"  {name}: n={t['count']} p50 {t['p50']} / p95 {t['p95']} / max {t['max']} ms")
    if t.get("values"):
        print(f"    {t['values']}")


def profile(r):
    """The profile's own rows; a run that stopped early has only some of them."""
    p = r["profile"]
    if p == "a":
        print(f"  {r['projects']} projects, {r['sessions']} sessions, {r['tabs']} tabs, runs started {r['runsStarted']}, "
              f"renderers {r['renderers']}")
        stage("idle", r["idle"])
        print(f"  popup open: {r['popup'].get('openMs')} ms")
        times("popup key", r["popup"]["keys"])
        times("popup clear", r["popup"]["clear"])
        times("store search", r["storeSearch"]["times"])
        times("switch to a saved session", r["savedSwitch"])
    elif p == "b":
        for row in r["ramp"]:
            print(f"  ramp {row['runs']:2d} runs: {snap(row['snapshot'])}")
        stage("hidden output", r["hiddenOutput"])
        stage("visible output", r["visibleOutput"])
        times("near switch", r["nearSwitch"])
        times("far switch", r["farSwitch"])
        print(f"  popup open ({r['popup']['sessions']} sessions): {r['popup'].get('openMs')} ms")
        times(f"popup key ({r['popup']['sessions']} sessions)", r["popup"]["keys"])
        stage("split, two streaming", r["split"])
        times("split pane focus", r["split"]["paneFocus"])
        times("split tab switch", r["split"]["switch"])
    elif p == "d":
        print(f"  started {r['started']}, failed {len(r['failedStarts'])} {r['failedStarts'][:3]}")
        print(f"  before: {snap(r['before'])}")
        stage("60 runs", r["load"])
        print(f"    recordings {r['load']['recordingsKBPerSecond']} KB/s, hook messages {r['load']['hookMessages']}, "
              f"refusals {r['load']['hookRefusals']}")
        print(f"  drain: {json.dumps({k: (v['min'], v['max']) for k, v in r['drain'].items()})}")
        b = r["burst"]
        print(f"  burst 1M lines: {b['seconds']} s, main thread worst {b['mainThread'].get('worstMs')} ms, "
              f"footprint peak {b['footprintPeakMB']} MB, drain after "
              f"{json.dumps({k: (v['min'], v['max']) for k, v in b['drainAfter'].items()})}")
        print(f"  after: {snap(r['after'])}; recordings {r['recordingsMB']} MB")
    elif p == "agents":
        for name in ("quiet", "oneWorkingHidden", "oneWorkingShown", "threeWorking"):
            if name in r:
                stage(name, r[name])
                if "agents" in r[name]:
                    print(f"    agents {r[name]['agents']}")
    elif p == "e":
        for row in r["samples"]:
            print(f"  cycle {row['cycle']:3d}: items alive {row.get('itemsAlive', '-')}, terminals alive "
                  f"{row.get('terminalsAlive', '-')}, runtime runs {row['snapshot']['runtimeRuns']} / pids "
                  f"{row['snapshot']['runtimePIDs']}, sessions {row['snapshot']['sessions']}; {snap(row['snapshot'])}")
        s = r["settled"]
        print(f"  settled: items alive {s['itemsAlive']}, terminals alive {s['terminalsAlive']}, recording folders "
              f"{s['recordingFolders']}; {snap(s['snapshot'])}")


r = json.load(open(sys.argv[1]))
env = r.get("environment", {})
print(f"profile {r['profile']}: {env.get('screen')} {env.get('screenFPS')} Hz x{env.get('backingScale')}, "
      f"load {env.get('loadAverage1m', 0):.2f}, files {env.get('fileLimitSoft')}/{env.get('fileLimitHard')}, "
      f"{env.get('app')}, screen locked {env.get('screenLocked')}, app active {env.get('appActive')}, "
      f"window key {env.get('windowKey')}")
if "error" in r:
    print(f"  ERROR: {r['error']}")
try:
    profile(r)
except KeyError as missing:
    if "error" not in r:
        raise
    print(f"  (stopped early: no {missing} in the result)")
print(f"  after stop: {r.get('liveRunsAfterStop')} live, {r.get('zombiesAfterStop')} zombies, "
      f"{r.get('descriptorsAfterStop')} fds")
