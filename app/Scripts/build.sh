#!/bin/zsh
# Builds AIDesk.app. Warnings are errors in the app targets.
# Usage: Scripts/build.sh [Debug|Release]   (default Debug)
# The app: build/DerivedData/Build/Products/<configuration>/AIDesk.app
set -euo pipefail
source "${0:A:h}/common.sh"
configuration=${1:-Debug}
run_xcodebuild "build-$configuration" build "${xcode_flags[@]}" -configuration "$configuration"
echo "$derived_data/Build/Products/$configuration/AIDesk.app"
