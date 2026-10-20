#!/bin/zsh
# The timeline measurements of phase 08: the Release app, started like Finder
# on a data directory of its own, logs a session of thousands of events and
# measures its Timeline tab (opening, scrolling, searching, events arriving),
# then the cost of the task time with five agents working
# (`AIDesk/Diagnostics/PerfTimeline.swift`). Keep the window on screen and do
# not use the Mac meanwhile (about three minutes after the build). The data is
# in a temporary directory, removed at the end.
# Usage: Scripts/perf-timeline.sh [events]   (default 5000)
set -euo pipefail
source "${0:A:h}/common.sh"
events=${1:-5000}
app=$("${0:A:h}/build.sh" Release | tail -1)
out_dir="$build_dir/perf-timeline/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$out_dir"
work=$(mktemp -d "${TMPDIR:-/tmp}/aidesk-perf-timeline.XXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/data"
env -i HOME="$(dscl . -read /Users/"$USER" NFSHomeDirectory | awk '{print $2}')" USER="$USER" \
  LOGNAME="${LOGNAME:-$USER}" SHELL="${SHELL:-/bin/zsh}" TMPDIR="$TMPDIR" PATH=/usr/bin:/bin:/usr/sbin:/sbin \
  /usr/bin/open -n -W "$app" --args --data-root "$work/data" --notifications record \
  --perf-timeline "$out_dir/result.json" --fixtures "$app_dir/Fixtures" --timeline-events "$events"
/usr/bin/python3 -I - "$out_dir/result.json" <<'PY'
import json, sys
r = json.load(open(sys.argv[1]))
for key in sorted(r):
    print(f"{key}: {r[key]}")
PY
echo "results: ${out_dir#$app_dir/}"
