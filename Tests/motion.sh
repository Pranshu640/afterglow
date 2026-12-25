#!/bin/bash
QA_NAME=MotionTest
source "$(dirname "$0")/common.sh"
cat Tests/Preview.swift Tests/Clip.swift > "$W/$QA_NAME.swift"; qa_app "$W/$QA_NAME.swift" -O
mkdir -p "$W/motion"
"$A/Contents/MacOS/Afterglow" -NSAppSleepDisabled YES -ApplePersistenceIgnoreState YES --motion "$W/motion"
ffmpeg -v error -framerate 30 -i "$W/motion/timed/img%d.jpg" -frames:v 462 -an -c:v libx264 -preset fast -crf 17 -pix_fmt yuv420p -movflags +faststart -y "$W/Afterglow.mp4"
