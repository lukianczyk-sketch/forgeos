#!/bin/bash
# Never Bricks CLI and window (Job 26): fakes only. Usage: bash tests/test-neverbricks-cli.sh .
set -e
cd "$(dirname "$0")/.."
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
export HOME="$TMP"
# status on a fresh PC is "running" with no card
out="$(python3 -I -c "
import sys
sys.path.insert(0, 'files/system/usr/lib/forgeos-neverbricks')
ns = {'__name__': 'cli'}
exec(open('files/system/usr/bin/forgeos-neverbricks').read(), ns)
ns['main'](['x', 'status'])
" | head -1)"
[ "$out" = "running" ] && echo "T1 fresh status running: PASS" || { echo "T1 FAIL: $out"; exit 1; }
[ -x files/system/usr/bin/forgeos-neverbricks-gui ] && echo "T2 window is executable: PASS" || { echo "T2 FAIL"; exit 1; }
grep -q "pkexec" files/system/usr/bin/forgeos-neverbricks-gui && echo "T3 window asks for password: PASS" || { echo "T3 FAIL"; exit 1; }
python3 -I -c "import ast,sys; ast.parse(open('files/system/usr/bin/forgeos-neverbricks').read())" && echo "T4 CLI parses: PASS"
echo "test-neverbricks-cli: ALL PASS"
