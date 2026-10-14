#!/bin/zsh
# Everything a phase runs before it is finished, except the UI tests (they
# need the user's approval of Automation Mode) and the network check of the
# pins (Scripts/verify-dependencies.sh).
# Usage: Scripts/check.sh
set -euo pipefail
scripts=${0:A:h}
"$scripts/lint.sh"
"$scripts/test.sh" core unit
"$scripts/build.sh" Debug
"$scripts/build.sh" Release
