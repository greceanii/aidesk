#!/bin/zsh
# The launch measurement of phase 05 (PERFORMANCE.md P-A at the phase's scale):
# the Release app, started like Finder, restores a database of 50 projects and
# 1000 sessions (written once with --seed-store) and reports the time from its
# process start to the restored state and the drawn window, and its memory.
# Three launches with the database, three with an empty one for comparison.
# Nothing is started in a session; the data is in a temporary directory.
# Usage: Scripts/perf-store.sh
set -euo pipefail
source "${0:A:h}/common.sh"
app=$("${0:A:h}/build.sh" Release | tail -1)
out_dir="$build_dir/perf-store/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$out_dir"
seeded=$(mktemp -d "${TMPDIR:-/tmp}/aidesk-perf-store.XXXXXX")
empty=$(mktemp -d "${TMPDIR:-/tmp}/aidesk-perf-empty.XXXXXX")
trap 'rm -rf "$seeded" "$empty"' EXIT

launch() {  # data root, result file, extra arguments
  local root=$1 result=$2; shift 2
  env -i HOME="$HOME" USER="$USER" LOGNAME="${LOGNAME:-$USER}" SHELL="${SHELL:-/bin/zsh}" TMPDIR="$TMPDIR" \
    PATH=/usr/bin:/bin:/usr/sbin:/sbin \
    /usr/bin/open -n -W "$app" --args --data-root "$root" --notifications record --perf-launch "$result" "$@"
}

echo "perf-store: seeding 50 projects x 20 sessions"
launch "$seeded" "$out_dir/seed.json" --seed-store 50x20
for n in 1 2 3; do
  launch "$seeded" "$out_dir/seeded-$n.json"
  launch "$empty" "$out_dir/empty-$n.json"
done
/usr/bin/python3 -I - "$out_dir" <<'PY'
import json, sys, pathlib
d = pathlib.Path(sys.argv[1])
for kind in ("seeded", "empty"):
    runs = [json.load(open(p)) for p in sorted(d.glob(f"{kind}-*.json"))]
    for r in runs:
        print(f"{kind}: {r['projects']} projects, {r['sessions']} sessions ({r['tabs']} tabs), "
              f"restore {r['restoreMilliseconds']} ms, start→restored {r['processStartToRestoredMilliseconds']} ms, "
              f"start→window {r['processStartToWindowDrawnMilliseconds']} ms, RSS {r['residentMB']:.1f} MB, "
              f"footprint {r['footprintMB']:.1f} MB, runs started {r['runsStarted']}, renderers {r['renderers']}"
              + (f", problem: {r['problem']}" if r['problem'] else ""))
PY
echo "results: ${out_dir#$app_dir/}"
