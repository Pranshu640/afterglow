#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/qa
swiftc Sources/{Track,Cues,LyricTiming,Tempo,SweepText}.swift Tests/Checks.swift -o build/qa/checks
build/qa/checks
