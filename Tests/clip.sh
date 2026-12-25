#!/bin/bash
# Tests/clip.sh spec.json [more.json ...]  Records each spec with the real interface.
SPECS=("$@")
QA_NAME="${QA_NAME:-Clip}"
source "$(dirname "$0")/common.sh"
if [ -z "${REUSE:-}" ]; then
  harness="$W/Harness.swift"; cat Tests/Preview.swift Tests/Clip.swift > "$harness"
  qa_app "$harness" -O
fi
pids=()
for spec in "${SPECS[@]}"; do "$A/Contents/MacOS/Afterglow" -NSAppSleepDisabled YES -ApplePersistenceIgnoreState YES --clip "$spec" & pids+=($!); done
for pid in "${pids[@]}"; do wait "$pid"; done
