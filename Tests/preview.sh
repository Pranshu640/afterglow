#!/bin/bash
QA_NAME=Preview
source "$(dirname "$0")/common.sh"
cat Tests/Preview.swift Tests/Clip.swift > "$W/$QA_NAME.swift"; qa_app "$W/$QA_NAME.swift"
"$A/Contents/MacOS/Afterglow" -ApplePersistenceIgnoreState YES --qa "$W"
