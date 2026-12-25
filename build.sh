#!/bin/bash
# Build a universal Afterglow.app. Usage: ./build.sh [output.app]
#   SIGN_IDENTITY  Developer ID name or hash. Defaults to an ad hoc signature.
#   ARCHS          Defaults to "arm64 x86_64". Use ARCHS=arm64 for a quick build.
set -euo pipefail
cd "$(dirname "$0")"
APP="${1:-build/Afterglow.app}"
IDENTITY="${SIGN_IDENTITY:--}"
ARCHS="${ARCHS:-arm64 x86_64}"
MIN=15.0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

CONTENTS="$APP/Contents"
FW="$CONTENTS/Frameworks/MediaRemoteAdapter.framework"
VER="$FW/Versions/A"
mkdir -p "$CONTENTS/Resources" "$CONTENTS/MacOS" "$VER/Resources"
cp Info.plist "$CONTENTS/"
cp Assets/* Vendor/bin/mediaremote-adapter.pl "$CONTENTS/Resources/"
cp Vendor/LICENSE "$CONTENTS/Resources/MediaRemoteAdapter-LICENSE"
cp LICENSE "$CONTENTS/Resources/LICENSE"
cat > "$VER/Resources/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>MediaRemoteAdapter</string>
<key>CFBundleIdentifier</key><string>com.vandenbe.MediaRemoteAdapter</string>
<key>CFBundlePackageType</key><string>FMWK</string>
<key>CFBundleVersion</key><string>1</string>
</dict></plist>
PLIST
ln -sfn A "$FW/Versions/Current"
ln -sfn Versions/Current/Resources "$FW/Resources"
ln -sfn Versions/Current/MediaRemoteAdapter "$FW/MediaRemoteAdapter"

pids=()
for arch in $ARCHS; do
  swiftc -target "$arch-apple-macos$MIN" -swift-version 5 -O -whole-module-optimization \
    Sources/*.swift -o "$TMP/app-$arch" &
  pids+=($!)
  clang -target "$arch-apple-macos$MIN" -O2 -fobjc-arc -dynamiclib \
    -install_name @rpath/MediaRemoteAdapter.framework/Versions/A/MediaRemoteAdapter \
    -IVendor/include -IVendor/src Vendor/src/{adapter,private,utility}/*.m Sources/Queue.m \
    -framework Foundation -framework AppKit -framework UniformTypeIdentifiers -o "$TMP/bridge-$arch" &
  pids+=($!)
done
for pid in "${pids[@]}"; do wait "$pid"; done
lipo -create "$TMP"/app-* -output "$CONTENTS/MacOS/Afterglow"
lipo -create "$TMP"/bridge-* -output "$VER/MediaRemoteAdapter"
strip -x "$CONTENTS/MacOS/Afterglow" "$VER/MediaRemoteAdapter"

FLAGS=(--force --sign "$IDENTITY")
if [ "$IDENTITY" != "-" ]; then FLAGS+=(--options runtime --timestamp); fi
codesign "${FLAGS[@]}" "$FW"
codesign "${FLAGS[@]}" "$APP"
codesign --verify --strict --deep "$APP"
echo "Built $APP ($ARCHS)"
