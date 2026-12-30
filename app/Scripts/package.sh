#!/bin/zsh
# Packs a release for other people's Macs: the Release app signed with a
# Developer ID and Hardened Runtime, in a signed disk image (phase 12). The
# daily builds stay ad-hoc: only this script uses the certificate. It sends the
# build nowhere; the secure timestamp asks Apple's time server about a hash.
# Notarization is Scripts/notarize.sh, a separate decision.
#
# Usage: Scripts/package.sh [--allow-dirty]
#   AIDESK_SIGN_IDENTITY  the certificate (default: the one the user chose, ADR-006)
# Output: build/dist/AIDesk-<version>-<build>.dmg and its .sha256.
set -euo pipefail
source "${0:A:h}/common.sh"
identity=${AIDESK_SIGN_IDENTITY:-"Developer ID Application: BR TEAM PRO SRL (EW34XYNN4J)"}
if [[ ${1:-} != --allow-dirty && -n "$(git -C "$app_dir" status --porcelain -- .)" ]]; then
  echo "refused: app/ has uncommitted changes; a release is one commit (--allow-dirty for a trial)" >&2
  exit 2
fi

built=$("${0:A:h}/build.sh" Release | tail -1)
version=$(plutil -extract CFBundleShortVersionString raw "$built/Contents/Info.plist")
build=$(plutil -extract CFBundleVersion raw "$built/Contents/Info.plist")
name="AIDesk-$version-$build"
dist="$build_dir/dist"
stage=$(mktemp -d "$build_dir/package.XXXXXX")
trap 'rm -rf -- "$stage"' EXIT
mkdir -p "$dist" "$stage/image"
app="$stage/image/AIDesk.app"
ditto --norsrc --noextattr "$built" "$app"

"${0:A:h}/third-party-notices.py" \
  "$project/project.xcworkspace/xcshareddata/swiftpm/Package.resolved" \
  "$derived_data/SourcePackages/checkouts" >"$app/Contents/Resources/THIRD-PARTY-NOTICES.txt"
plutil -insert NSAppleEventsUsageDescription -string \
  "A program you run in an AIDesk terminal wants to control another app." "$app/Contents/Info.plist"

# From the inside out; `--deep` would give everything the app's options.
sign() { codesign --force --timestamp --sign "$identity" "$@"; }
sign --options runtime --identifier dev.aidesk.AIDesk.hook "$app/Contents/MacOS/aidesk-hook"
for bundle in "$app"/Contents/Resources/*.bundle; do sign "$bundle"; done
sign --options runtime --entitlements "$app_dir/Packaging/AIDesk.entitlements" "$app"
codesign --verify --deep --strict "$app"

cp "$app_dir/docs/INSTALL.md" "$stage/image/Install AIDesk.md"
ln -s /Applications "$stage/image/Applications"
rm -f "$dist/$name.dmg"
hdiutil create -quiet -volname "AIDesk $version" -srcfolder "$stage/image" -format UDZO -fs APFS "$dist/$name.dmg"
sign "$dist/$name.dmg"
(cd "$dist" && shasum -a 256 "$name.dmg" | tee "$name.dmg.sha256")
echo "$dist/$name.dmg"
