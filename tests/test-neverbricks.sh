#!/bin/bash
# Never Bricks (Job 26): runs the three Python test files with fakes only. Usage: bash tests/test-neverbricks.sh .
set -e
cd "$(dirname "$0")/.."
python3 -I tests/test-neverbricks.py
python3 -I tests/test-neverbricks-run.py
python3 -I tests/test-neverbricks-pause.py
bash tests/test-neverbricks-cli.sh .
echo "test-neverbricks: ALL PASS"
