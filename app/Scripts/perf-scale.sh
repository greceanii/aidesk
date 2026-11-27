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
#   batch3  phase 22: 11 tab groups and 44 tabs (idle, switches), Tab Overview
#      opened and closed and left open, a 20 000 x 12 000 PNG opened in the
#      editor (about 4 min)
# Keep the window on screen and do not use the Mac meanwhile.
set -euo pipefail
source "${0:A:h}/common.sh"
profile=${1:-}
[[ $profile == (a|b|d|e|agents|batch3) ]] || { echo "usage: $0 a|b|d|e|agents|batch3 [--warmup s] [--sample s] [--cycles n] [--keep-data]" >&2; exit 2; }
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
if [[ $profile == batch3 ]]; then
  # A PNG of 20 000 x 12 000 (720 MB decoded), written row by row.
  mkdir -p "$data/fixtures/batch3"
  /usr/bin/python3 -I - "$data/fixtures/batch3/site-map-full.png" <<'PNG'
import struct, sys, zlib
width, height = 20000, 12000
def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)
with open(sys.argv[1], "wb") as out:
    out.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)))
    packer = zlib.compressobj(1)
    rows = [bytes([0]) + bytes((x * 7 + y * 3) % 256 for x in range(width) for _ in range(3)) for y in range(16)]
    data = b""
    for y in range(height):
        data += packer.compress(rows[y % 16])
        if len(data) > 1 << 20:
            out.write(chunk(b"IDAT", data))
            data = b""
    data += packer.flush()
    out.write(chunk(b"IDAT", data) + chunk(b"IEND", b""))
PNG
fi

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
