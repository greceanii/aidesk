#!/bin/zsh
# Clean check of the dependency pins: resolves the packages into an empty
# directory using only Package.resolved, then checks that every pinned
# package is the pinned commit and that Package.resolved did not change.
# Needs network access to GitHub.
# Usage: Scripts/verify-dependencies.sh
set -euo pipefail
source "${0:A:h}/common.sh"
# Terminal engine (ADR-003), required by the Xcode project.
swiftterm_version=1.99.0
swiftterm_commit=2dad6a1e516f755bed77cf9bbd09455062f54758
resolved="$project/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
package="$app_dir/Packages/AIDeskCore"

# The exact requirements of Packages/AIDeskCore/Package.swift: identity,
# URL, version and commit. GRDB is the store (ADR-004, phase 05); the rest is
# the syntax highlighter (ADR-011, phase 06): tree-sitter, its Swift wrapper
# and one grammar per language. The version "-" is a requirement by commit:
# upstream removed SwiftTreeSitter's tag 0.25.0, so xcodebuild cannot resolve it.
pins=(
  "grdb.swift https://github.com/groue/GRDB.swift.git 7.11.1 b83108d10f42680d78f23fe4d4d80fc88dab3212"
  "swifttreesitter https://github.com/ChimeHQ/SwiftTreeSitter - 08ef81eb8620617b55b08868126707ad72bf754f"
  "tree-sitter https://github.com/tree-sitter/tree-sitter 0.25.10 da6fe9beb4f7f67beb75914ca8e0d48ae48d6406"
  "tree-sitter-php https://github.com/tree-sitter/tree-sitter-php 0.24.2 5b5627faaa290d89eb3d01b9bf47c3bb9e797dea"
  "tree-sitter-javascript https://github.com/tree-sitter/tree-sitter-javascript 0.23.1 3a837b6f3658ca3618f2022f8707e29739c91364"
  "tree-sitter-typescript https://github.com/tree-sitter/tree-sitter-typescript 0.23.2 f975a621f4e7f532fe322e13c4f79495e0a7b2e7"
  "tree-sitter-json https://github.com/tree-sitter/tree-sitter-json 0.24.8 ee35a6ebefcef0c5c416c0d1ccec7370cfca5a24"
  "tree-sitter-yaml https://github.com/tree-sitter-grammars/tree-sitter-yaml 0.7.0 b733d3f5f5005890f324333dd57e1f0badec5c87"
  "tree-sitter-markdown https://github.com/tree-sitter-grammars/tree-sitter-markdown 0.5.3 f969cd3ae3f9fbd4e43205431d0ae286014c05b5"
  "tree-sitter-bash https://github.com/tree-sitter/tree-sitter-bash 0.25.0 56b54c61fb48bce0c63e3dfa2240b5d274384763"
  "tree-sitter-swift https://github.com/alex-pinkus/tree-sitter-swift 0.7.3-with-generated-files 31d17fe7e818a2048c808b5c6fdc2dc792f4f5b5"
  "tree-sitter-css https://github.com/tree-sitter/tree-sitter-css 0.23.2 c0d581e32d183a536731ed6c3a72758b27e20411"
  "tree-sitter-html https://github.com/tree-sitter/tree-sitter-html 0.23.2 5a5ca8551a179998360b4a4ca2c0f366a35acc03"
)

grep -q "kind = exactVersion;" "$project/project.pbxproj"
grep -q "version = $swiftterm_version;" "$project/project.pbxproj"
echo "project: SwiftTerm requirement is exactly $swiftterm_version"

# The version and commit a lock file pins for a package identity.
pin() {
  /usr/bin/python3 -I -c 'import json,sys
pins = {p["identity"]: p["state"] for p in json.load(open(sys.argv[1]))["pins"]}
state = pins.get(sys.argv[2], {})
print(state.get("version", "-"), state.get("revision", "-"))' "$1" "$2"
}

for entry in $pins; do
  parts=(${=entry})
  identity=$parts[1]; url=$parts[2]; version=$parts[3]; commit=$parts[4]
  # tree-sitter is listed directly too, so its version is exact rather than
  # the range SwiftTreeSitter allows.
  requirement="exact: \"$version\""
  if [[ $version == - ]]; then
    requirement="revision: \"$commit\""
  fi
  # Without ".package(": the formatter puts it on its own line when the line is long.
  if ! grep -qF "url: \"$url\", $requirement)" "$package/Package.swift"; then
    echo "error: Package.swift does not require $url with $requirement" >&2
    exit 1
  fi
  # The package's own lock file (swift test) and the app's pin the same commit.
  for lock in "$resolved" "$package/Package.resolved"; do
    if [[ "$(pin "$lock" "$identity")" != "$version $commit" ]]; then
      echo "error: ${lock#$app_dir/} does not pin $identity $version at $commit" >&2
      exit 1
    fi
  done
done
echo "AIDeskCore package: ${#pins} exact requirements, the same version and commit in both lock files"

clones=$(mktemp -d "${TMPDIR:-/tmp}/aidesk-packages.XXXXXX")
trap 'rm -rf "$clones"' EXIT
before=$(shasum -a 256 "$resolved")
run_xcodebuild resolve-dependencies -resolvePackageDependencies -project "$project" -scheme "$scheme" \
  -clonedSourcePackagesDirPath "$clones" -disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile \
  -disablePackageRepositoryCache
checks=("SwiftTerm $swiftterm_version $swiftterm_commit")
for entry in $pins; do
  parts=(${=entry})
  # The checkout folder is the repository's name.
  checks+=("${${parts[2]:t}%.git} $parts[3] $parts[4]")
done
for check in $checks; do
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
