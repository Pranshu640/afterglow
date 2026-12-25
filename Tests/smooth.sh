#!/bin/bash
# Measures word motion at full speed. Usage: smooth.sh [style ...]
QA_NAME=Smooth
source "$(dirname "$0")/common.sh"
qa_app Tests/Smooth.swift -O
for mode in "${@:-Rush}"; do
  MODE="$mode" "$A/Contents/MacOS/Afterglow" -NSAppSleepDisabled YES -ApplePersistenceIgnoreState YES --qa
done
