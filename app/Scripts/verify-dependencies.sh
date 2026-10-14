#!/bin/zsh
# Clean check of the dependency pins: resolves the packages into an empty
# directory using only Package.resolved, then checks that SwiftTerm is the
# pinned commit and that Package.resolved did not change. Needs network
# access to GitHub.
# Usage: Scripts/verify-dependencies.sh
set -euo pipefail
source "${0:A:h}/common.sh"
expected_version=1.99.0
expected_commit=2dad6a1e516f755bed77cf9bbd09455062f54758
resolved="$project/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"

grep -q "kind = exactVersion;" "$project/project.pbxproj"
grep -q "version = $expected_version;" "$project/project.pbxproj"
echo "project: SwiftTerm requirement is exactly $expected_version"

clones=$(mktemp -d "${TMPDIR:-/tmp}/aidesk-packages.XXXXXX")
trap 'rm -rf "$clones"' EXIT
before=$(shasum -a 256 "$resolved")
run_xcodebuild resolve-dependencies -resolvePackageDependencies -project "$project" -scheme "$scheme" \
  -clonedSourcePackagesDirPath "$clones" -disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile \
  -disablePackageRepositoryCache
actual_commit=$(git -C "$clones/checkouts/SwiftTerm" rev-parse HEAD)
if [[ "$actual_commit" != "$expected_commit" ]]; then
  echo "error: SwiftTerm resolved to $actual_commit, expected $expected_commit" >&2
  exit 1
fi
echo "clean resolve: SwiftTerm $expected_version at $actual_commit"
if [[ "$(shasum -a 256 "$resolved")" != "$before" ]]; then
  echo "error: Package.resolved changed during the resolve" >&2
  exit 1
fi
echo "Package.resolved unchanged"
