#!/bin/zsh
# Runs the tests.
# Usage: Scripts/test.sh [core] [unit] [ui]   (default: core unit)
#   core  AIDeskCore and AIDeskTestSupport with SwiftPM, warnings as errors
#   unit  the app's unit tests (AIDeskTests) through the AIDesk scheme
#   ui    the UI smoke tests (AIDeskUITests). macOS asks for the user's
#         password or Touch ID to enable Automation Mode for UI testing;
#         without it the runner fails with "Timed out while enabling automation mode".
set -euo pipefail
source "${0:A:h}/common.sh"
if (( $# )); then
  suites=("$@")
else
  suites=(core unit)
fi
for suite in $suites; do
  case $suite in
    core)
      echo "swift test (Packages/AIDeskCore)"
      (cd "$app_dir/Packages/AIDeskCore" && swift test -Xswiftc -warnings-as-errors 2>&1 \
        | tee "$build_dir/logs/test-core.log" | grep -E '✘|recorded an issue|error:|Test run with')
      ;;
    unit)
      run_xcodebuild test-unit test "${xcode_flags[@]}" -only-testing:AIDeskTests
      grep -E 'Test run with' "$build_dir/logs/test-unit.log" | sed 's/\x1b\[[0-9;]*m//g'
      ;;
    ui)
      run_xcodebuild test-ui test "${xcode_flags[@]}" -only-testing:AIDeskUITests
      grep -E 'Executed .* tests' "$build_dir/logs/test-ui.log" | tail -1
      ;;
    *)
      echo "unknown suite: $suite (core, unit, ui)" >&2
      exit 2
      ;;
  esac
done
