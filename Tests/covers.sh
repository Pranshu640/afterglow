#!/bin/bash
# Look up a high-resolution cover the way the player does. Uses the network.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/qa
echo 'import AppKit
let dusk = NSImage()' > build/qa/Dusk.swift
[ build/qa/covers -nt Sources/Artwork.swift ] || swiftc -swift-version 5 -parse-as-library Sources/{Artwork,Track,Cues,LyricTiming,Tempo}.swift build/qa/Dusk.swift Tests/Covers.swift -o build/qa/covers
build/qa/covers "$@"
