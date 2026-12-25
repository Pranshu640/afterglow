#!/bin/bash
QA_NAME=Gallery
source "$(dirname "$0")/common.sh"
cat Tests/Preview.swift Tests/Clip.swift > "$W/$QA_NAME.swift"; qa_app "$W/$QA_NAME.swift"
"$A/Contents/MacOS/Afterglow" -ApplePersistenceIgnoreState YES --gallery "$W"
