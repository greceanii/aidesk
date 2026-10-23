#!/bin/zsh
# The typing measurement of phase 10: the Release app, started like Finder on
# a data directory of its own, types into a PHP file of a small Git
# repository with the Changes tab shown and the tree listed, saved as you
# type: 60 s idle, 60 s of continuous typing (8 characters a second, no
# pause), 60 s of 3 s bursts with 2 s pauses (`AIDesk/Diagnostics/PerfTyping.swift`):
# the app's CPU, disk bytes written a minute, the file's saves and drafts, Git
# commands, tree listings and watcher reports. Keep the window on screen and do
# not use the Mac meanwhile (about three and a half minutes after the build).
# The repository has a Git home of its own; both are removed at the end.
# Usage: Scripts/perf-typing.sh [--control]   (--control: the same typing with save as you type off and no drafts)
set -euo pipefail
source "${0:A:h}/common.sh"
app=$("${0:A:h}/build.sh" Release | tail -1)
out_dir="$build_dir/perf-typing/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$out_dir"
work=$(mktemp -d "${TMPDIR:-/tmp}/aidesk-perf-typing.XXXXXX")
trap 'rm -rf "$work"' EXIT
project="$work/lumen-shop"
mkdir -p "$work/data" "$work/home" "$project/src/Billing"
for i in {1..40}; do print -- "<?php\n\nfinal class Model$i {}" > "$project/src/Billing/Model$i.php"; done
print -r -- $'<?php\n\nnamespace Shop\\Billing;\n\nfinal class Invoice\n{\n}\n' > "$project/src/Billing/Invoice.php"
git_env=(env -i HOME="$work/home" PATH=/usr/bin:/bin GIT_CONFIG_NOSYSTEM=1)
"${git_env[@]}" /usr/bin/git -C "$project" init -q
"${git_env[@]}" /usr/bin/git -C "$project" add -A
"${git_env[@]}" /usr/bin/git -C "$project" -c user.name=perf -c user.email=perf@example.invalid commit -q -m fixture
env -i HOME="$HOME" USER="$USER" LOGNAME="${LOGNAME:-$USER}" SHELL="${SHELL:-/bin/zsh}" TMPDIR="$TMPDIR" \
  PATH=/usr/bin:/bin:/usr/sbin:/sbin \
  /usr/bin/open -n -W "$app" --args --data-root "$work/data" --notifications record \
  --perf-typing "$out_dir/result.json" --perf-project "$project" ${1:+--perf-typing-control}
/usr/bin/python3 -I - "$out_dir/result.json" <<'PY'
import json, sys
r = json.load(open(sys.argv[1]))
for key in sorted(r):
    value = r[key]
    if isinstance(value, dict):
        print(f"{key}: " + ", ".join(f"{k} {round(v, 2) if isinstance(v, float) else v}" for k, v in sorted(value.items())))
    else:
        print(f"{key}: {value}")
PY
echo "results: ${out_dir#$app_dir/}"
