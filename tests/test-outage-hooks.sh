#!/usr/bin/env bash
# Tests for Power Outage Saver (Job 25), case I: the ties - Forge Helper (the quick rule, the tool, the look,
# the window, KRunner, test questions; scam texts "from UPS" and other questions still go where they did), PC
# Report Card (Safety), and Plain-English Errors' "Open it again" bringing back the files the app had.
# shellcheck disable=SC2016,SC2034  # the checks are single-quoted on purpose: check() runs them with eval
# Usage: bash tests/test-outage-hooks.sh <repo-root>
set -u
ROOT="$(cd "${1:-.}" && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
failures=0
pass() { echo "PASS $1"; }
fail() { echo "FAIL $1"; failures=$((failures + 1)); }
check() { if eval "$2"; then pass "$1"; else fail "$1"; fi; }
# shellcheck source=tests/outage-fakes.sh
. "$ROOT/tests/outage-fakes.sh"
SYS="$ROOT/files/system"; HL="$SYS/usr/lib/forgeos-helper"

# I1: the quick rule: power cuts, lost unsaved work, reopening, battery backups -> Power Outage Saver
ROUTES="$(python3 -B -c "
import sys; sys.path.insert(0, sys.argv[1])
from helperlib import rules
for q in ['the power went out, did I lose anything?', 'we had a blackout and my computer shut off', 'reopen my work',
          'I lost my unsaved work when the computer crashed', 'how do I set up my battery backup', 'my UPS battery is beeping',
          'did I lose my document', 'I got a text from UPS about my package', 'I keep getting pop ups', 'my computer froze',
          'where did I put my letter', 'get my file back', 'why is my computer so slow', 'my files are encrypted',
          'I deleted my document and lost my work']:
    hit = rules.match(q); print(hit[0] if hit else '-')" "$HL")"
check I1 '[ "$(tr "\n" " " <<< "$ROUTES")" = "lost_work lost_work lost_work lost_work lost_work lost_work lost_work - - pc_question find undo_open why_slow ransomware undo_open " ]'
# I2: the tool (right after net_access), the window, KRunner's words, three test questions
OUT="$(python3 -B -c "
import sys; sys.path.insert(0, sys.argv[1])
from helperlib import actions, tools
t = list(tools.TOOLS); print(t.index('lost_work') == t.index('net_access') + 1, actions.WINDOWS.get('outage'), actions.check_action('open', 'outage'))" "$HL")"
check I2 '[ "$OUT" = "True forgeos-outage-gui None" ] && grep -qF "\"lost_work\": \"bring back your work after a crash or power cut\"" "$SYS/usr/libexec/forgeos-helper-krunner" && [ "$(grep -c "\"tool\": \"lost_work\"" "$SYS/usr/share/forgeos/helper/tests/more.jsonl")" = 3 ]'
# I3: the look runs the real report: after a power cut it says what was open; the button opens the window
fresh; boot boot-one; echo hi > "$DOCS/notes.txt"; recent "$DOCS/notes.txt"; wins "notes.txt - Kate|org.kde.kate|k"; OU note >/dev/null
boot boot-two; lastboot unexpected
OUT="$(python3 -B -c "
import sys; sys.path.insert(0, sys.argv[1])
from helperlib import looks
text, acts, level = looks.LOOK['lost_work']('did I lose anything')
print(acts, level); print(text)" "$HL")"
check I3 'sed -n 1p <<< "$OUT" | grep -qxF "[('"'"'open'"'"', '"'"'outage'"'"', '"'"'Open Power Outage Saver'"'"')] -1" && grep -q "^The PC went off without shutting down properly" <<< "$OUT" && grep -qx "Open then: Kate (notes.txt). Open Power Outage Saver to reopen them." <<< "$OUT"'
lastboot clean; OUT="$(python3 -B -c "
import sys; sys.path.insert(0, sys.argv[1])
from helperlib import looks
print(looks.LOOK['lost_work']('')[0])" "$HL")"
check I4 '[ "$OUT" = "Nothing was lost: the PC was shut down properly last time." ]'
# I5: PC Report Card, Safety: off / a battery backup not set up / many power cuts this month
SAFE() { python3 -B -c "import sys; sys.path.insert(0, sys.argv[1]); from cardlib import safety; s = safety.safety(); print(s['why'], s['tool'])" "$SYS/usr/lib/forgeos-reportcard"; }
fresh; OU set saver off >/dev/null; S1="$(SAFE)"
OU set saver on >/dev/null; mkdir -p "$WORK/sys/bus/usb/devices/1-4"; echo 0463 > "$WORK/sys/bus/usb/devices/1-4/idVendor"; S2="$(SAFE)"
fresh; for i in 1 2 3 4 5; do date +%s >> "$WORK/var/unexpected.log"; done; S3="$(SAFE)"; fresh; S4="$(SAFE)"
check I5 '[ "$S1" = "Power Outage Saver is off (a power cut can lose your open work). outage" ] && [ "$S2" = "A battery backup is plugged in but not set up. outage" ] && [ "$S3" = "The PC went off without shutting down 5 times this month. outage" ] && grep -q "^All guards are on" <<< "$S4" && grep -q "outage|guard|tripwire|" "$SYS/usr/bin/forgeos-reportcard-gui"'
# I6: Plain-English Errors: "Open it again" after a crash runs Power Outage Saver's reopen-app (the files the app had)
check I6 'grep -qF "start([\"forgeos-outage\", \"reopen-app\", arg])" "$SYS/usr/lib/forgeos-errors/errlib/fixes.py" && grep -qF "\"forgeos-outage reopen-app brave-browser\"" "$ROOT/tests/test-errors-fix.sh"'

echo
if [ "$failures" -eq 0 ]; then echo "All Power Outage Saver tests I passed."; else echo "$failures Power Outage Saver test(s) failed."; fi
exit "$((failures > 0))"
