#!/bin/zsh
# Clean check of the dependency pins: resolves the packages into an empty
# directory using only Package.resolved, then checks that SwiftTerm and GRDB
# are the pinned commits and that Package.resolved did not change. Needs
# network access to GitHub.
# Usage: Scripts/verify-dependencies.sh
set -euo pipefail
source "${0:A:h}/common.sh"
# Terminal engine (ADR-003), required by the Xcode project.
swiftterm_version=1.99.0
swiftterm_commit=2dad6a1e516f755bed77cf9bbd09455062f54758
# SQLite wrapper (ADR-004, phase 05), required by Packages/AIDeskCore.
grdb_version=7.11.1
grdb_commit=b83108d10f42680d78f23fe4d4d80fc88dab3212
resolved="$project/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
package="$app_dir/Packages/AIDeskCore"

grep -q "kind = exactVersion;" "$project/project.pbxproj"
grep -q "version = $swiftterm_version;" "$project/project.pbxproj"
echo "project: SwiftTerm requirement is exactly $swiftterm_version"
grep -qF ".package(url: \"https://github.com/groue/GRDB.swift.git\", exact: \"$grdb_version\")" "$package/Package.swift"
echo "AIDeskCore package: GRDB requirement is exactly $grdb_version"

# The package's own lock file (swift test) pins the same GRDB commit as the app's.
pin() {
  /usr/bin/python3 -I -c 'import json,sys
pins = {p["identity"]: p["state"] for p in json.load(open(sys.argv[1]))["pins"]}
state = pins.get(sys.argv[2], {})
print(state.get("version", "-"), state.get("revision", "-"))' "$1" "$2"
}
for lock in "$resolved" "$package/Package.resolved"; do
  if [[ "$(pin "$lock" grdb.swift)" != "$grdb_version $grdb_commit" ]]; then
    echo "error: ${lock#$app_dir/} does not pin GRDB $grdb_version at $grdb_commit" >&2
    exit 1
  fi
done
echo "lock files: GRDB $grdb_version at $grdb_commit in both"

clones=$(mktemp -d "${TMPDIR:-/tmp}/aidesk-packages.XXXXXX")
trap 'rm -rf "$clones"' EXIT
before=$(shasum -a 256 "$resolved")
run_xcodebuild resolve-dependencies -resolvePackageDependencies -project "$project" -scheme "$scheme" \
  -clonedSourcePackagesDirPath "$clones" -disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile \
  -disablePackageRepositoryCache
for check in "SwiftTerm $swiftterm_version $swiftterm_commit" "GRDB.swift $grdb_version $grdb_commit"; do
  name=${check%% *}; rest=${check#* }; version=${rest%% *}; commit=${rest#* }
  actual=$(git -C "$clones/checkouts/$name" rev-parse HEAD)
  if [[ "$actual" != "$commit" ]]; then
    echo "error: $name resolved to $actual, expected $commit" >&2
    exit 1
  fi
  echo "clean resolve: $name $version at $actual"
done
if [[ "$(shasum -a 256 "$resolved")" != "$before" ]]; then
  echo "error: Package.resolved changed during the resolve" >&2
  exit 1
fi
echo "Package.resolved unchanged"
