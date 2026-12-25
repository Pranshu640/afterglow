# Shared by the QA scripts. Builds a separate app so the real one is untouched.
set -euo pipefail
cd "$(dirname "$0")/.."
W="$PWD/build/qa"
A="$W/${QA_NAME:-Test}.app"
mkdir -p "$W"
[ -d build/Afterglow.app ] || ARCHS="$(uname -m)" ./build.sh
qa_app() { # qa_app <harness.swift> [extra swiftc flags]
  local harness="$1"; shift
  ditto build/Afterglow.app "$A"
  plutil -replace CFBundleIdentifier -string local.afterglow.qa "$A/Contents/Info.plist"
  swiftc -swift-version 5 -DQA "$@" -whole-module-optimization Sources/*.swift "$harness" -o "$A/Contents/MacOS/Afterglow"
  codesign -fs - "$A"
}
