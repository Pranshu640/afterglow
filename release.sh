#!/bin/bash
# Build, sign and package build/Afterglow.dmg.
#   SIGN_IDENTITY   Developer ID Application identity (required)
#   NOTARY_PROFILE  notarytool keychain profile. When set, the disk image is notarized and stapled.
set -euo pipefail
cd "$(dirname "$0")"
: "${SIGN_IDENTITY:?Set SIGN_IDENTITY to a Developer ID Application identity}"
DMG=build/Afterglow.dmg
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
./build.sh "$STAGE/Afterglow.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -quiet -ov -volname Afterglow -srcfolder "$STAGE" -format ULFO "$DMG"
codesign --force --sign "$SIGN_IDENTITY" --timestamp "$DMG"
if [ -n "${NOTARY_PROFILE:-}" ]; then
  xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$DMG"
fi
codesign --verify --strict "$DMG"
shasum -a 256 "$DMG"
