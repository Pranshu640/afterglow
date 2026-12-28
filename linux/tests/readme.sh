#!/bin/bash
# Follow the build steps in linux/README.md word for word on a bare Ubuntu,
# then start what they made. Run as root in a container by the workflow.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq sudo >/dev/null
sed -n '/^## Build it/,/^```$/p' linux/README.md | sed '1,/^```bash$/d;/^```$/d;/^build\/linux\/afterglow$/d;s/apt install/apt-get install -y -qq/' > /tmp/steps.sh
cat /tmp/steps.sh
bash -e /tmp/steps.sh
ctest --test-dir build/linux --output-on-failure
AFTERGLOW=build/linux/afterglow bash linux/tests/starts.sh apt
