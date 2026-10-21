#!/bin/zsh
# perf-smoke: the P-S regression measurement of PERFORMANCE.md (phase 02.13).
#
# Builds Release, starts the app the way Finder does (launchd's variables
# only; `open` from a terminal would pass this terminal's environment) with
# --perf-smoke, waits until it quits and prints one row for
# validation/perf-smoke.md. The app runs 30 fixture PTYs in its window
# (5 print a line every 100 ms, 25 wait, 1 visible), warms up 60 s, measures
# 60 s with no input, then 20 switches of the visible session, then 10 theme
# switches with the app's CPU 20 s before and after them (phase 14), then 5
# busy agents (title spinners, hook events) in hidden tabs with the app's CPU
# 30 s before, during and after (phase 04), then a large output in a hidden
# run without and with its recording (phase 05; every run is recorded, in a
# temporary data directory), stops every run and quits. About 7 minutes after
# the build. The app puts its
# window on the primary screen at a fixed size; do not cover it or use the
# Mac meanwhile.
#
# Since phase 09 (profile v2) 1000 saved sessions in 50 projects of their
# own sit beside the fixtures, so a cost that grows with the archive shows;
# --profile v1 runs the phase 02–08 profile without them, for a comparison
# with the earlier rows.
#
# Usage: Scripts/perf-smoke.sh [--phase NN] [--note text] [--profile v1|v2] [--record]
#   --record  appends the row to validation/perf-smoke.md
# The result JSON stays in build/perf-smoke/.
set -euo pipefail
source "${0:A:h}/common.sh"
phase="--"; note=""; record=false; saved=1000
while (( $# )); do
  case $1 in
    --phase) phase=$2; shift 2 ;;
    --note) note=$2; shift 2 ;;
    --record) record=true; shift ;;
    --profile) [[ $2 == v1 ]] && saved=0 || saved=1000; shift 2 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done

app=$("${0:A:h}/build.sh" Release | tail -1)
repo=${app_dir:h}
commit=$(git -C "$repo" rev-parse --short HEAD)
if [[ -n "$(git -C "$repo" status --porcelain -- app)" ]]; then
  commit="$commit+changes"
fi
out_dir="$build_dir/perf-smoke"
mkdir -p "$out_dir"
result="$out_dir/$(date +%Y%m%d-%H%M%S).json"

echo "perf-smoke: running $app (about 7 min)"
env -i HOME="$HOME" USER="$USER" LOGNAME="${LOGNAME:-$USER}" SHELL="${SHELL:-/bin/zsh}" TMPDIR="$TMPDIR" \
  PATH=/usr/bin:/bin:/usr/sbin:/sbin \
  /usr/bin/open -n -W "$app" --args --perf-smoke "$result" --fixtures "$app_dir/Fixtures" --saved "$saved"
if [[ ! -s "$result" ]]; then
  echo "error: the app wrote no result ($result)" >&2
  exit 1
fi
echo "result: ${result#$app_dir/}"

row=$(/usr/bin/python3 -I - "$result" "$phase" "$commit" "$note" <<'PY'
import json, sys, datetime
path, phase, commit, note = sys.argv[1:5]
r = json.load(open(path))
if "error" in r:
    sys.exit("error: perf-smoke failed: " + r["error"])
w = r.get("window", {})
profile = r.get("profile", {})
notes = [f"profile {profile.get('version', 'v1')}" + (f" ({profile['savedSessions']} saved sessions in 50 projects)" if profile.get('savedSessions') else ""),
         f"{w.get('screen', '?')} {w.get('screenFPS', '?')} Hz x{w.get('backingScale', '?'):g}, grid {w.get('terminalGrid', '?')}, "
         f"visible {w.get('visibleAtSampleStart')}/{w.get('visibleAtSampleEnd')}, load {w.get('loadAverage1m', '?')}",
         f"app footprint {r['appFootprintMB']} MB",
         f"descendants CPU {r['descendantsCPUPercentOfCore']}%",
         f"{r['descendantCount']} descendants",
         f"switch p50 {r['switchP50']:.1f} / max {r['switchMax']:.1f} ms",
         *([f"{r['profile']['themeSwitches']} theme switches: max {r['themeSwitchMax']:.1f} ms, app CPU "
            f"{r['appCPUBeforeThemeSwitches']}% before / {r['appCPUAfterThemeSwitches']}% after, "
            f"{r['liveRunsAfterThemeSwitches']} live, visible "
            f"{'/'.join(str(v) for v in r.get('themeWindowVisible', []))}"] if 'themeSwitchMax' in r else []),
         *([f"{r['profile']['agents']} busy agents (title spinner 10/s, a hook event every 0.5 s each): app CPU "
            f"{a['appCPUBefore']}% before / {a['appCPUDuring']}% during / {a['appCPUAfter']}% after, "
            f"{a['hookMessagesAccepted']} hook messages, {a['titleChangesApplied']} of {a['titleFramesSent']} "
            f"title frames applied, {a['noticesRecorded']} notices, hooks {a['hooks']}"] if (a := r.get('agentLoad')) else []),
         *([f"large output {lo['lines']} lines of 80 bytes in a hidden run: not recorded {nr['seconds']} s, app CPU "
            f"{nr['appCPUSeconds']} s, RSS {nr['residentBeforeMB']} / peak {nr['residentPeakMB']} / "
            f"{nr['residentAfterMB']} MB; recorded {rc['seconds']} s, app CPU {rc['appCPUSeconds']} s, RSS "
            f"{rc['residentBeforeMB']} / peak {rc['residentPeakMB']} / {rc['residentAfterMB']} MB, "
            f"{rc['recordedMB']} MB recorded, {rc['diskMB']} MB on disk, lost {rc['lostBytes']} bytes, {rc['state']}"]
           if (lo := r.get('largeOutput')) and (nr := lo.get('notRecorded')) and (rc := lo.get('recorded')) else []),
         f"after stop: {r['liveRunsAfterStop']} live, {r['zombiesAfterStop']} zombies"]
if note:
    notes.insert(0, note)
print(f"| {datetime.date.today().isoformat()} | {phase} | {commit} | {r['appResidentMB']} | "
      f"{r['descendantsResidentMB']} | {r['appCPUPercentOfCore']} | {r['switchP95']:.1f} | {r['renderers']} | "
      + "; ".join(notes) + " |")
PY
)
echo "$row"
if $record; then
  echo "$row" >> "$repo/validation/perf-smoke.md"
  echo "recorded in validation/perf-smoke.md"
fi
