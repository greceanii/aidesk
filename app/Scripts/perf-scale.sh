#!/bin/zsh
# The full-scale measurements of phase 09 (PERFORMANCE.md P-A…P-E): builds
# Release and starts it like Finder (launchd's variables only) with
# --perf-scale on a data directory of its own in the temporary directory
# (removed afterwards; the result JSON stays in build/perf-scale/). Only
# fixture programs run, in fixture folders under that data directory.
#
# Usage: Scripts/perf-scale.sh a|b|d|e|agents [--warmup s] [--sample s] [--cycles n] [--cycle-end delete|archive] [--keep-data]
#   a  P-A: 50 projects and 1000 saved sessions, no process: idle, the popup
#      search typed key by key, the store search, switches (about 3 min)
#   b  P-B then P-C: the same plus 30 fixture PTYs (5 printing), the memory
#      per hidden run, CPU, switches near and far, the popup; then the split
#      with two streaming terminals (about 8 min)
#   d  P-D: 60 fixture PTYs with a recorded stream, hooks, a burst (about 5 min)
#   e  P-E: 100 create / run / close cycles (about 4 min); --cycle-end archive
#      archives each finished session with a full scrollback instead of deleting it
#   agents  phase 11.8 (F4): agents shaped like Claude Code's working screen
#      (Fixtures/claude-busy.sh) with the window shown: quiet, one hidden, one
#      shown, three (about 6 min)
# Keep the window on screen and do not use the Mac meanwhile.
set -euo pipefail
source "${0:A:h}/common.sh"
profile=${1:-}
[[ $profile == (a|b|d|e|agents) ]] || { echo "usage: $0 a|b|d|e|agents [--warmup s] [--sample s] [--cycles n] [--keep-data]" >&2; exit 2; }
shift
extra=(); keep=false
while (( $# )); do
  case $1 in
    --warmup|--sample|--cycles|--cycle-end) extra+=("$1" "$2"); shift 2 ;;
    --keep-data) keep=true; shift ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done
app=$("${0:A:h}/build.sh" Release | tail -1)
out_dir="$build_dir/perf-scale"
mkdir -p "$out_dir"
stamp=$(date +%Y%m%d-%H%M%S)
result="$out_dir/$profile-$stamp.json"
data=$(mktemp -d "${TMPDIR:-/tmp}/aidesk-scale.XXXXXX")
$keep || trap 'rm -rf "$data"' EXIT
seed=()
[[ $profile == (a|b) ]] && seed=(--seed-store 50x20)

echo "perf-scale $profile: running $app (data: $data)"
env -i HOME="$HOME" USER="$USER" LOGNAME="${LOGNAME:-$USER}" SHELL="${SHELL:-/bin/zsh}" TMPDIR="$TMPDIR" \
  PATH=/usr/bin:/bin:/usr/sbin:/sbin \
  /usr/bin/open -n -W "$app" --args --data-root "$data" --notifications record "${seed[@]}" \
  --perf-scale "$result" --scale-profile "$profile" --fixtures "$app_dir/Fixtures" "${extra[@]}"
if [[ ! -s "$result" ]]; then
  echo "error: the app wrote no result ($result)" >&2
  exit 1
fi
/usr/bin/python3 -I "${0:A:h}/perf-report.py" "$result"
echo "result: ${result#$app_dir/}"
