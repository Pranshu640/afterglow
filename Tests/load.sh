#!/bin/bash
# What each part of the player costs the Mac, one short run at a time.
# Usage: load.sh "MODE=Rush WAVES=0" ...
QA_NAME=Load
source "$(dirname "$0")/common.sh"
[ -n "${SKIP_BUILD:-}" ] || qa_app Tests/Load.swift -O
cpu() { ps -o cputime= -p "$1" | awk -F: '{t=0;for(i=1;i<=NF;i++)t=t*60+$i;print t}'; }
WS=$(pgrep -x WindowServer)
a=$(cpu "$WS");sleep 5;b=$(cpu "$WS");echo "closed: screen $(echo "($b-$a)*20" | bc)%"
for setup in "$@"; do
  env $setup "$A/Contents/MacOS/Afterglow" -NSAppSleepDisabled YES -ApplePersistenceIgnoreState YES --qa 2>/dev/null &
  P=$!;sleep 3.5;a=$(cpu "$WS");x=$(cpu $P);sleep 5;b=$(cpu "$WS");y=$(cpu $P)
  echo "$setup: screen $(echo "($b-$a)*20" | bc)% app $(echo "($y-$x)*20" | bc)% memory $(footprint -p $P 2>/dev/null | awk '/phys_footprint:/{print $2,$3;exit}')"
  wait $P 2>/dev/null || true
done
