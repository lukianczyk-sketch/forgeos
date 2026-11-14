#!/usr/bin/env bash
# Tests for Power Outage Saver (Job 25), case D: the every-minute tick - the work list every 2 minutes, laptop
# battery warnings at 10% and 5%, the battery backup (power out / back), the "you haven't saved" nudge (never in
# a game), the one-time battery backup question, and the off switch.
# shellcheck disable=SC2016,SC2034  # the checks are single-quoted on purpose: check() runs them with eval
# Usage: bash tests/test-outage-tick.sh <repo-root>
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
NOW=$(date +%s)
TK() { FORGEOS_OUTAGE_NOW=$((NOW + $1)) OU tick; }
notes() { cat "$WORK/calls.log" 2>/dev/null | grep -c "^notify-send"; }
listtime() { python3 -c 'import json, sys; print(int(json.load(open(sys.argv[1]))["time"]))' "$LISTS/boot-two.json"; }
N="notify-send -a Power Outage Saver -i document-save"

# D1: the work list on the first tick, not again within 2 minutes, again after
fresh; echo hi > "$DOCS/notes.txt"; recent "$DOCS/notes.txt"; wins "notes.txt - Kate|org.kde.kate|k"
TK 0; A="$(listtime)"; TK 60; B="$(listtime)"; TK 120; C="$(listtime)"
check D1 '[ "$A" = "$NOW" ] && [ "$B" = "$NOW" ] && [ "$C" = "$((NOW + 120))" ] && [ "$(notes)" = 0 ]'
# D2: laptop battery: nothing at 50%, a note at 10% (once), "save now" at 5% naming what is unsaved, reset on charge
fresh; wins "notes.txt * - Kate|org.kde.kate|k" "*[pic]-1.0 – GIMP|org.gimp.GIMP|gimp"; battery 50 Discharging; TK 0
battery 10 Discharging; TK 60; TK 70; battery 9 Discharging; TK 80; A="$(listtime)"
check D2 '[ "$(notes)" = 1 ] && grep -qx "$N Power Outage Saver Battery low (10%). Plug in soon. Your work list is saved." "$WORK/calls.log" && [ "$A" = "$((NOW + 80))" ]'
battery 5 Discharging; TK 90; TK 100
check D3 '[ "$(notes)" = 2 ] && grep -qx "$N -u critical Power Outage Saver Save your files now. The battery is at 5% and the PC will shut down safely at 3%. Not saved yet: Kate, GIMP." "$WORK/calls.log"'
battery 40 Charging; TK 200; battery 10 Discharging; TK 300
check D4 '[ "$(notes)" = 3 ] && [ "$(grep -c "Battery low (10%)" "$WORK/calls.log")" = 2 ]'
# D5: the battery backup: power out (urgent, once), power back; the list is written at once while on it
fresh; touch "$WORK/var/ups-ready"; echo "OL" > "$WORK/upsc"; TK 0; echo "OB DISCHRG" > "$WORK/upsc"; TK 30; TK 40
A="$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["ups"])' "$LISTS/boot-two.json")"
echo "OL CHRG" > "$WORK/upsc"; TK 100
check D5 '[ "$(notes)" = 2 ] && grep -q "^$N -u critical Power Outage Saver The power is out. The PC is running on the battery backup. Save your work now: after 5 minutes" "$WORK/calls.log" && grep -qx "$N Power Outage Saver The power is back. Your PC stays on." "$WORK/calls.log" && [ "$A" = OB ]'
# D6: the nudge: one quiet note after 20 minutes unsaved, not again for 30 minutes, never in a game, can be off
fresh; wins "notes.txt * — Kate|org.kde.kate|k" "Budget.xlsx - ONLYOFFICE|org.onlyoffice.desktopeditors|o"
TK 0; TK 600; TK 1260; TK 1320; TK 2000
check D6 '[ "$(notes)" = 1 ] && grep -qx "$N Power Outage Saver Kate has unsaved changes (21 minutes). Save now so a power cut can.t take them." "$WORK/calls.log"'
TK 3200
check D7 '[ "$(notes)" = 2 ] && grep -q "Kate has unsaved changes (53 minutes)" "$WORK/calls.log"'
fresh; wins "*[pic]-1.0 – GIMP|org.gimp.GIMP|gimp"; fake busctl 'echo "b true"'; TK 0; TK 1300; fake busctl 'echo "b false"'
check D8 '[ "$(notes)" = 0 ]'
TK 1400; OU set nudge off >/dev/null; wins "notes.txt * - Kate|org.kde.kate|k"; TK 1500; TK 3000
check D9 '[ "$(notes)" = 1 ] && grep -q "GIMP has unsaved changes (23 minutes)" "$WORK/calls.log" && ! grep -q "Kate has" "$WORK/calls.log"'
# D13: saving ends the unsaved time at once (typing again starts a new 20 minutes); a backup that stops answering
fresh; K="notes.txt - Kate|org.kde.kate|k"; wins "notes.txt * - Kate|org.kde.kate|k"; TK 0; TK 1140; wins "$K"; TK 1200
wins "notes.txt * - Kate|org.kde.kate|k"; TK 1260; TK 1320
touch "$WORK/var/ups-ready"; echo OB > "$WORK/upsc"; TK 1400; rm "$WORK/upsc"; for s in 1 2 3; do TK $((1400 + s * 60)); done
A="$(grep -c '"ups": "OB"' "$WORK/state/forgeos/outage/seen.json")"; TK 1700
check D13 '! grep -q "unsaved changes" "$WORK/calls.log" && [ "$A" = 1 ] && grep -q "\"ups\": null" "$WORK/state/forgeos/outage/seen.json"'
# D10: a battery backup plugged in by USB: asked once (the window), not again; not while a game runs
fresh; mkdir -p "$WORK/sys/bus/usb/devices/1-2"; echo 051d > "$WORK/sys/bus/usb/devices/1-2/idVendor"
fake busctl 'echo "b true"'; TK 0; fake busctl 'echo "b false"'; TK 60; TK 120
OUT="$(OU ups)"; STATUS="$(OU status)"
check D10 '[ "$(grep -c "^systemd-run --user --collect --quiet forgeos-outage-gui --ups$" "$WORK/calls.log")" = 1 ] && [ "$OUT" = "UPS${T}found${T}APC${T}-" ] && grep -qx "UPS${T}found${T}APC" <<< "$STATUS"'
# D11: switched off: nothing is written down, no notes
fresh; OU set saver off >/dev/null; battery 4 Discharging; wins "notes.txt * - Kate|org.kde.kate|k"; TK 0
STATUS="$(OU status)"
check D11 '[ ! -e "$LISTS" ] && [ "$(notes)" = 0 ] && grep -qx "SAVER${T}off" <<< "$STATUS" && grep -qx "NUDGE${T}on" <<< "$STATUS"'
# D12: KWin did not answer: battery notes still work, the last list is kept
fresh; rm -f "$WORK/windows.json"; battery 5 Discharging; TK 0
check D12 '[ ! -e "$LISTS/boot-two.json" ] && grep -q "Save your files now. The battery is at 5%" "$WORK/calls.log" && ! grep -q "Not saved yet" "$WORK/calls.log"'

echo
if [ "$failures" -eq 0 ]; then echo "All Power Outage Saver tests D passed."; else echo "$failures Power Outage Saver test(s) failed."; fi
exit "$((failures > 0))"
