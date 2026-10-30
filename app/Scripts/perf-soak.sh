#!/bin/zsh
# The soak of phase 09 (PERFORMANCE.md P-F): builds Release, starts it like
# Finder on the workday profile (PerfWorkday: fixture agents with hooks and
# bounded output, a server log, waiting sessions, the popup, the timeline, a
# 1 MB highlighted file, the Changes tab, sessions created and deleted) on a
# data directory of its own, and lets it run for the given time. The app
# samples itself every interval (samples.jsonl); this script samples it from
# outside too (external.jsonl: ps, top, lsof, du), keeps the Mac awake with
# caffeinate bound to the app's process (no pmset change; the display stays
# on so drawing is part of the measurement), stops the app if it is still
# there 20 minutes after the end, and runs the analysis.
#
# Usage: Scripts/perf-soak.sh [--duration 8h|15m|<seconds>] [--interval s]
#                            [--recording-limit-mb n] [--heap-every s] [--out dir]
#   defaults: 8h, 60 s, 8 MB, no heap snapshots, validation/09-performance/raw/soak-<time>/
# --heap-every takes a snapshot of the app's heap (`heap -s` on a corpse fork,
# classes and sizes only) and its footprint by category (`footprint`) into
# heap/ every s seconds, from the first sample on; the analysis compares the
# first and the last.
# The recordings' limit is lowered from the 2 GB default so that their
# rotation happens within the night (the workday records ~3–4 MB an hour).
# Everything stays in the output folder (not in Git): result.json,
# samples.jsonl, external.jsonl, analysis.txt and the data directory.
# Watch it: tail -f <out>/external.jsonl (one line a minute).
set -euo pipefail
source "${0:A:h}/common.sh"
repo=${app_dir:h}
duration=8h; interval=60; limit=8; heap_every=0; out=""
while (( $# )); do
  case $1 in
    --duration) duration=$2; shift 2 ;;
    --interval) interval=$2; shift 2 ;;
    --recording-limit-mb) limit=$2; shift 2 ;;
    --heap-every) heap_every=$2; shift 2 ;;
    --out) out=$2; shift 2 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done
case $duration in
  *h) seconds=$(( ${duration%h} * 3600 )) ;;
  *m) seconds=$(( ${duration%m} * 60 )) ;;
  *) seconds=$duration ;;
esac
[[ -n $out ]] || out="$repo/validation/09-performance/raw/soak-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$out/data/fixtures/infra"
out=${out:A}

# The Git project of the day: a fixture repository with a Git home of its own.
git_env=(env -i HOME="$out/data/git-home" PATH=/usr/bin:/bin GIT_CONFIG_NOSYSTEM=1
  GIT_AUTHOR_NAME=fixture GIT_AUTHOR_EMAIL=fixture@example.invalid
  GIT_COMMITTER_NAME=fixture GIT_COMMITTER_EMAIL=fixture@example.invalid)
mkdir -p "$out/data/git-home"
if [[ ! -d "$out/data/fixtures/infra/.git" ]]; then
  print -r -- "# infra" > "$out/data/fixtures/infra/README.md"
  $git_env /usr/bin/git -C "$out/data/fixtures/infra" init -q
  $git_env /usr/bin/git -C "$out/data/fixtures/infra" add README.md
  $git_env /usr/bin/git -C "$out/data/fixtures/infra" commit -qm "fixture"
fi

app=$("${0:A:h}/build.sh" Release | tail -1)
echo "perf-soak: $duration ($seconds s), samples every $interval s, recordings limit $limit MB, heap every ${heap_every} s (0: none)"
echo "output: $out"
env -i HOME="$HOME" USER="$USER" LOGNAME="${LOGNAME:-$USER}" SHELL="${SHELL:-/bin/zsh}" TMPDIR="$TMPDIR" \
  PATH=/usr/bin:/bin:/usr/sbin:/sbin \
  /usr/bin/open -n -W "$app" --args --data-root "$out/data" --notifications record --seed-store 50x20 \
  --perf-scale "$out/result.json" --scale-profile workday --fixtures "$app_dir/Fixtures" \
  --duration "$seconds" --interval "$interval" --samples "$out/samples.jsonl" --recording-limit-mb "$limit" &
opener=$!

pid=""
for _ in {1..60}; do
  pid=$(/usr/bin/pgrep -f "AIDesk.app/Contents/MacOS/AIDesk .*--perf-scale $out/result.json" | head -1 || true)
  [[ -n $pid ]] && break
  /bin/sleep 1
done
if [[ -z $pid ]]; then
  echo "error: the app did not start" >&2
  exit 1
fi
echo "app pid $pid; started $(date '+%Y-%m-%d %H:%M:%S'), ends about $(date -v+${seconds}S '+%H:%M')"
# Awake while the app runs: idle sleep, system sleep on power, disk idle and display sleep.
/usr/bin/caffeinate -dims -w "$pid" &

# Outside samples, one line every interval, until the app is gone.
/usr/bin/python3 -I - "$pid" "$interval" "$out" "$heap_every" > "$out/external.jsonl" <<'PY' &
import json, subprocess, sys, time, os
pid, interval, out, heap_every = int(sys.argv[1]), int(sys.argv[2]), sys.argv[3], int(sys.argv[4])
start = time.time()
last_heap = None
def tree():
    rows = subprocess.run(["/bin/ps", "-A", "-o", "pid=,ppid=,rss=,time=,state=,comm="],
                          capture_output=True, text=True).stdout.splitlines()
    procs = {}
    for row in rows:
        parts = row.split(None, 5)
        if len(parts) == 6:
            procs[int(parts[0])] = (int(parts[1]), int(parts[2]), parts[3], parts[4], parts[5])
    members, frontier = {pid}, [pid]
    while frontier:
        parent = frontier.pop()
        for child, (ppid, *_rest) in procs.items():
            if ppid == parent and child not in members:
                members.add(child); frontier.append(child)
    return procs, members
def seconds(t):
    parts = t.replace("-", ":").split(":")
    total = 0.0
    for p in parts:
        total = total * 60 + float(p)
    return total
while True:
    try:
        os.kill(pid, 0)
    except OSError:
        break
    procs, members = tree()
    if pid not in procs:
        break
    line = {"t": round(time.time() - start), "wall": time.strftime("%Y-%m-%dT%H:%M:%S%z")}
    line["appRSSMB"] = round(procs[pid][1] / 1024, 1)
    line["appCPUSeconds"] = seconds(procs[pid][2])
    children = [m for m in members if m != pid]
    line["children"] = len(children)
    line["childrenRSSMB"] = round(sum(procs[m][1] for m in children) / 1024, 1)
    line["zombies"] = sum(1 for m in children if procs[m][3].startswith("Z"))
    top = subprocess.run(["/usr/bin/top", "-l", "2", "-s", "2", "-pid", str(pid), "-stats", "pid,cpu,idlew,power,th"],
                         capture_output=True, text=True).stdout.strip().splitlines()
    if top:
        fields = top[-1].split()
        if len(fields) >= 5:
            line["topCPU"], line["topIdleWakeups"], line["topPower"], line["topThreads"] = fields[1:5]
    lsof = subprocess.run(["/usr/sbin/lsof", "-n", "-P", "-p", str(pid)], capture_output=True, text=True).stdout
    line["lsofRows"] = max(0, len(lsof.splitlines()) - 1)
    du = subprocess.run(["/usr/bin/du", "-sk", os.path.join(out, "data")], capture_output=True, text=True).stdout
    line["dataMB"] = round(int(du.split()[0]) / 1024, 1) if du else -1
    if heap_every and (last_heap is None or line["t"] - last_heap >= heap_every):
        last_heap = line["t"]
        os.makedirs(os.path.join(out, "heap"), exist_ok=True)
        for tool, args in [("heap", ["/usr/bin/heap", "-s", "-q", "--forkCorpse", str(pid)]),
                           ("footprint", ["/usr/bin/footprint", str(pid)])]:
            with open(os.path.join(out, "heap", f"{tool}-{line['t']:06d}.txt"), "w") as handle:
                subprocess.run(args, stdout=handle, stderr=subprocess.STDOUT)
    print(json.dumps(line), flush=True)
    time.sleep(max(1, interval - 4))
PY
sampler=$!

# The watchdog: the app ends by itself at the duration; if it hangs, it is
# stopped 20 minutes later (its runs get SIGHUP when their terminals close).
( /bin/sleep $(( seconds + 1200 )); kill -0 "$pid" 2>/dev/null && { echo "watchdog: stopping $pid" >&2; kill -TERM "$pid"; } ) &
watchdog=$!
# An interrupted script (Ctrl-C, a closed Terminal) takes its watchdog along:
# it would otherwise sleep for the whole duration and then signal a stale pid.
trap '/usr/bin/pkill -P $watchdog 2>/dev/null; kill $watchdog 2>/dev/null' EXIT
trap 'exit 130' INT TERM HUP

wait $opener || true
kill $watchdog 2>/dev/null || true
wait $sampler 2>/dev/null || true
echo "perf-soak: the app ended $(date '+%Y-%m-%d %H:%M:%S')"
/usr/bin/python3 -I "${0:A:h}/perf-soak-analyze.py" "$out" | tee "$out/analysis.txt"
