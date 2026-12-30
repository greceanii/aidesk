#!/bin/zsh
# Sends a packed disk image to Apple's notary service and staples the ticket
# (phase 12). This uploads the build to Apple, so it runs only by hand, after
# the decision to notarize. The credentials stay in the Keychain:
#   xcrun notarytool store-credentials <profile>
#
# Usage: Scripts/notarize.sh <image.dmg> <keychain profile>
set -euo pipefail
image=${1:?the disk image}
profile=${2:?the notarytool keychain profile}
xcrun notarytool submit "$image" --keychain-profile "$profile" --wait
xcrun stapler staple "$image"
xcrun stapler validate "$image"
spctl --assess --type open --context context:primary-signature --verbose "$image"
# The stapled ticket changed the file, so the checksum of package.sh is stale.
(cd "${image:h}" && shasum -a 256 "${image:t}" | tee "${image:t}.sha256")
