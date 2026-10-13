#!/bin/zsh
# Launches the spike app with a minimal launchd-like environment (no shell
# PATH, no terminal or agent variables). `open` from a terminal otherwise
# passes the terminal's whole environment to the app.
# Usage: scripts/launch-clean.sh [extra app args...]
set -euo pipefail
root=${0:A:h:h}
exec env -i HOME="$HOME" USER="$USER" LOGNAME="$USER" SHELL=/bin/zsh TMPDIR="$TMPDIR" \
  PATH=/usr/bin:/bin:/usr/sbin:/sbin \
  /usr/bin/open -n "$root/build/AIDeskSpike.app" --args "$@"
