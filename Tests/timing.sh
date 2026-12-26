#!/bin/bash
# Scores word timing against hand-timed songs from the open AMLL database.
# Usage: Tests/timing.sh songs.json   (made by Tests/reference.py)
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/qa
swiftc -O -parse-as-library -swift-version 5 Sources/{Track,Cues,WordTimes,Align}.swift Tests/Timing.swift -o build/qa/timing
build/qa/timing "$1"
