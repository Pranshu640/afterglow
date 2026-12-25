#!/bin/bash
QA_NAME=Benchmark
source "$(dirname "$0")/common.sh"
qa_app Tests/Benchmark.swift -O -DNEW
"$A/Contents/MacOS/Afterglow" -ApplePersistenceIgnoreState YES --qa
