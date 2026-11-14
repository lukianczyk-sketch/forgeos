#!/usr/bin/env bash
# Tests for Power Outage Saver (Job 25), case J: harder cases from the independent reviews.
# shellcheck disable=SC2016,SC2034  # the checks are single-quoted on purpose: check() runs them with eval
# Usage: bash tests/test-outage-more.sh <repo-root>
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
B() { python3 -B -c 'import sys; sys.path.insert(0, sys.argv[1]); from outlib import damage; print(" ".join(damage.broken(f) or "ok" for f in sys.argv[2:]))' "$FORGEOS_OUTAGE_LIB" "$@"; }
first() { python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["items"][0]["file"])' "$1"; }

# J1: bad data inside a zip = broken; a password-protected Office file and a motion photo are fine
fresh; python3 -c 'import sys, zipfile; z = zipfile.ZipFile(sys.argv[1], "w", zipfile.ZIP_DEFLATED); z.writestr("word/document.xml", "hello " * 4000); z.close()' "$DOCS/c.docx"
python3 -c 'import sys; b = bytearray(open(sys.argv[1], "rb").read()); b[60:400] = bytes(340); open(sys.argv[1], "wb").write(b)' "$DOCS/c.docx"
printf '\xd0\xcf\x11\xe0\xa1\xb1\x1a\xe1....' > "$DOCS/locked.xlsx"; { printf '\xff\xd8\xff\xe1..\xff\xd9\x00\x00\x00\x18ftypmp42'; head -c 9000 /dev/zero; } > "$DOCS/m.jpg"
{ printf '\xff\xd8\xff\xe1..\xff\xd9'; head -c 9000 /dev/zero; printf SEFT; } > "$DOCS/s.jpg"; { printf '\xff\xd8\xff\xe1..'; head -c 9000 /dev/zero; } > "$DOCS/cut.jpg"
check J1 '[ "$(B "$DOCS/c.docx" "$DOCS/locked.xlsx" "$DOCS/m.jpg" "$DOCS/s.jpg" "$DOCS/cut.jpg")" = "broken ok ok ok broken" ]'
# J2: "data.txt" is not "a.txt" (the name must stand on its own; the longest name wins)
fresh; echo d > "$DOCS/data.txt"; echo a > "$DOCS/a.txt"; recent "$DOCS/data.txt" "$DOCS/a.txt"; wins "data.txt — Kate|org.kde.kate|k"; OU note >/dev/null
check J2 '[ "$(first "$LISTS/boot-two.json")" = "$DOCS/data.txt" ]'
# J3: windows with no app id (XWayland): found by the menu entry's name or its StartupWMClass
fresh; printf 'StartupWMClass=DesktopEditors\n' >> "$WORK/apps/org.onlyoffice.desktopeditors.desktop"
wins "notes - Kate||kate" "Budget - ONLYOFFICE||DesktopEditors" "Thing||nothing-like-it"; OU note >/dev/null
OUT="$(OU show boot-two | cut -f 3 | tr "\n" " ")"
check J3 '[ "$OUT" = "org.kde.kate org.onlyoffice.desktopeditors " ]'
# J4: a clock that went back after a power cut: the new start-up's list is still written and never tidied away
fresh; for n in 1 2 3 4 5 6 7; do boot "b$n"; wins "x - Kate|org.kde.kate|k"; FORGEOS_OUTAGE_NOW=$((NOW + n)) OU note >/dev/null; done
boot boot-new; wins "y - Kate|org.kde.kate|k"; TK -900000
check J4 '[ -e "$LISTS/boot-new.json" ] && [ "$(ls "$LISTS" | wc -l)" = 7 ] && [ ! -e "$LISTS/b1.json" ]'
# J5: the battery backup: "on mains but low" is on mains; a failed reading keeps the last state (no second alarm)
fresh; touch "$WORK/var/ups-ready"; echo "OB DISCHRG" > "$WORK/upsc"; TK 0; rm -f "$WORK/upsc"; TK 60; echo "OB DISCHRG" > "$WORK/upsc"; TK 120
echo "OL CHRG LB" > "$WORK/upsc"; TK 180; S="$(OU ups)"
check J5 '[ "$(grep -c "The power is out" "$WORK/calls.log")" = 1 ] && [ "$(grep -c "The power is back" "$WORK/calls.log")" = 1 ] && [ "$S" = "UPS${T}ready${T}-${T}OL" ]'
# J6: GIMP's title changes (layers, size) and one tick KWin missed do not restart the 20 minutes
fresh; wins "*[pic]-1.0 (RGB color 8-bit, 1 layer) 640x480 – GIMP|org.gimp.GIMP|gimp"; TK 0
wins "*[pic]-1.0 (RGB color 8-bit, 3 layers) 800x600 – GIMP|org.gimp.GIMP|gimp"; TK 600; rm -f "$WORK/windows.json"; TK 900
wins "*[pic]-1.0 (RGB color 8-bit, 4 layers) 800x600 – GIMP|org.gimp.GIMP|gimp"; TK 1260
check J6 'grep -q "GIMP has unsaved changes (21 minutes)" "$WORK/calls.log"'
# J7: a backup that never answers is not "set up"; a NUT file made by hand is kept first
fresh; export FORGEOS_OUTAGE_UPS_DIR="$WORK/etc-ups" FORGEOS_OUTAGE_UPS_WAIT=1; mkdir -p "$FORGEOS_OUTAGE_UPS_DIR"
echo "[myups] driver = snmp-ups" > "$FORGEOS_OUTAGE_UPS_DIR/ups.conf"; fake upsmon 'exit 0'; fake systemctl 'exit 0'
OUT="$(bash "$LX/forgeos-outage-root" ups-setup)"; RC=$?; echo OL > "$WORK/upsc"; bash "$LX/forgeos-outage-root" ups-setup >/dev/null; RC2=$?
check J7 '[ "$RC" = 1 ] && grep -q "^The battery backup did not answer, so nothing was set up." <<< "$OUT" && grep -q "systemctl disable --now nut-monitor" "$WORK/calls.log" && [ "$RC2" = 0 ] && [ -e "$WORK/var/ups-ready" ] && [ "$(cat "$FORGEOS_OUTAGE_UPS_DIR/ups.conf.forgeos-before")" = "[myups] driver = snmp-ups" ] && [ ! -e "$FORGEOS_OUTAGE_UPS_DIR/nut.conf.forgeos-before" ]'
# J8: after a crash, the program's name ("gimp") finds KWin's app id (org.gimp.GIMP) and its files
fresh; printf 'gimp xcf v011' > "$DOCS/card.xcf"; recent "$DOCS/card.xcf"; wins "[card]-1.0 – GIMP|org.gimp.GIMP|gimp"; OU note >/dev/null
rm -f "$WORK/calls.log"; OU reopen-app gimp
check J8 'grep -qx "gio launch $WORK/apps/org.gimp.GIMP.desktop $DOCS/card.xcf" "$WORK/calls.log"'
# J9: the other ONLYOFFICE and Kdenlive folders; no card without the start-up note
fresh; boot boot-one; echo hi > "$DOCS/n.txt"; recent "$DOCS/n.txt"; wins "n.txt - Kate|org.kde.kate|k"; OU note >/dev/null; boot boot-two
mkdir -p "$XDG_DATA_HOME/onlyoffice/desktopeditors/data/recover/d1" "$XDG_DATA_HOME/stalefiles/kdenlive"; touch "$XDG_DATA_HOME/stalefiles/kdenlive/p"
OU welcome >/dev/null; RC=$?; lastboot unexpected; OUT="$(OU recovered)"
check J9 '[ "$RC" = 1 ] && grep -q "^RECOVERED${T}org.onlyoffice.desktopeditors${T}-${T}ONLYOFFICE kept 1 unsaved document." <<< "$OUT" && grep -q "^RECOVERED${T}org.kde.kdenlive" <<< "$OUT"'

echo
if [ "$failures" -eq 0 ]; then echo "All Power Outage Saver tests J passed."; else echo "$failures Power Outage Saver test(s) failed."; fi
exit "$((failures > 0))"
