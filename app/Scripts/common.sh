# Shared settings of the build scripts. Sourced, not run.
#
# Everything the build produces stays in app/build/ (ignored by Git): derived
# data, the cloned packages and the logs. The user's own Xcode DerivedData is
# not used, so a build from a script does not depend on what Xcode cached.
app_dir=${0:A:h:h}
build_dir="$app_dir/build"
derived_data="$build_dir/DerivedData"
project="$app_dir/AIDesk.xcodeproj"
scheme=AIDesk
destination='platform=macOS,arch=arm64'
# SwiftTerm 1.99.0 runs a build-tool plugin (it writes SwiftTermBuildInfo.swift
# from the checkout's Git tag and commit, in the SwiftPM sandbox). xcodebuild
# refuses unapproved plugins; the flag approves it for this build only,
# without changing the global Xcode settings. See docs/BUILD.md.
xcode_flags=(-project "$project" -scheme "$scheme" -destination "$destination"
  -derivedDataPath "$derived_data" -skipPackagePluginValidation)
mkdir -p "$build_dir/logs"

# Runs xcodebuild with the log in build/logs/<name>.log; prints the summary
# and any diagnostics, and fails when xcodebuild fails.
run_xcodebuild() {
  local name=$1; shift
  local log="$build_dir/logs/$name.log"
  echo "xcodebuild $name (log: ${log#$app_dir/})"
  if xcodebuild "$@" > "$log" 2>&1; then
    grep -E '^/.*: (error|warning):' "$log" | sort -u || true
    grep -E '^\*\* .* \*\*$' "$log" | tail -1 || true
  else
    grep -E '^/.*: (error|warning):|^xcodebuild: error|Testing failed|encountered an error' "$log" | sort -u || true
    grep -E '^\*\* .* \*\*$' "$log" | tail -1 || true
    return 1
  fi
}
