#!/bin/bash
# Repeated words and backing singers. Usage: Tests/echoes.sh songs.json   (made by Tests/echoes.py)
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/qa
swiftc -O -DQA -parse-as-library -swift-version 5 Sources/{Track,Cues,WordTimes,Align,Listener,Follower}.swift Tests/Echoes.swift -o build/qa/echoes
build/qa/echoes "$@"
