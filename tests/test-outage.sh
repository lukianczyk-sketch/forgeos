#!/usr/bin/env bash
# Tests for Power Outage Saver (Job 25), case A: the "Reopen my work" lists - which apps and files are open
# (window titles matched to the recent-files lists), unsaved changes, 7 lists kept, reopening, an app that crashed.
# shellcheck disable=SC2016,SC2034  # the checks are single-quoted on purpose: check() runs them with eval
# Usage: bash tests/test-outage.sh <repo-root>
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
items() { python3 -c 'import json, sys; [print("%s|%s|%s|%s" % (i["app"], i["name"], i["file"].replace(sys.argv[2], "D"), i["unsaved"])) for i in json.load(open(sys.argv[1]))["items"]]' "$1" "$DOCS"; }

# A1: what is open: the file each window has, unsaved changes, Brave once, no desktop / ForgeOS / Steam game
fresh; mkzip "$DOCS/Budget.xlsx"; echo hi > "$DOCS/notes.txt"; printf '\x89PNG....IEND....' > "$DOCS/photo.png"
recent "$DOCS/notes.txt" "$DOCS/photo.png" "$DOCS/Budget.xlsx" /run/user/1000/doc/ab12/secret.txt
wins "Budget.xlsx - ONLYOFFICE|org.onlyoffice.desktopeditors|DesktopEditors" "notes.txt * — Kate|org.kde.kate|kate" \
  "*[photo] (imported)-1.0 (RGB color 8-bit) 640x480 – GIMP|org.gimp.GIMP|gimp" "News - Brave|com.brave.Browser|brave-browser" \
  "Mail - Brave|com.brave.Browser|brave-browser" "Desktop|org.kde.plasmashell|plasmashell" \
  "Why Is It Slow?|forgeos-slow|kdialog" "Portal 2|steam_app_620|steam_app_620" "Some Game||steam_app_70"
OUT="$(OU note)"; RC=$?
check A1 '[ "$RC" = 0 ] && [ "$OUT" = "Your work list is written down (4 items)." ] && [ "$(items "$LISTS/boot-two.json" | tr "\n" " ")" = "org.onlyoffice.desktopeditors|ONLYOFFICE|D/Budget.xlsx|False org.kde.kate|Kate|D/notes.txt|True org.gimp.GIMP|GIMP|D/photo.png|True com.brave.Browser|Brave||False " ]'
OUT="$(OU show boot-two)"
check A2 'grep -qx "ITEM${T}1${T}org.onlyoffice.desktopeditors${T}ONLYOFFICE${T}$DOCS/Budget.xlsx${T}0" <<< "$OUT" && grep -qx "ITEM${T}4${T}com.brave.Browser${T}Brave${T}-${T}0" <<< "$OUT"'
# A3: KWin did not answer: the last list is kept (never overwritten with nothing); wrong use = 3
cp "$LISTS/boot-two.json" "$WORK/before.json"; rm -f "$WORK/windows.json"
OUT="$(OU note)"; RC=$?; OU bogus 2>/dev/null; RC2=$?; OU reopen boot-two 9 2>/dev/null; RC3=$?
check A3 '[ "$RC" = 1 ] && cmp -s "$WORK/before.json" "$LISTS/boot-two.json" && [ "$RC2" = 3 ] && [ "$RC3" = 3 ] && grep -q "could not be read right now" <<< "$OUT"'
# A4: one list per start-up, the newest 7 kept, listed newest first
fresh; NOW=$(date +%s)
for n in 1 2 3 4 5 6 7 8 9; do boot "boot-$n"; wins "notes.txt - Kate|org.kde.kate|kate"; FORGEOS_OUTAGE_NOW=$((NOW - 1000 + n * 100)) OU note >/dev/null; done
OUT="$(OU lists)"
check A4 '[ "$(ls "$LISTS" | wc -l)" = 7 ] && [ ! -e "$LISTS/boot-1.json" ] && [ ! -e "$LISTS/boot-2.json" ] && [ -e "$LISTS/boot-3.json" ] && [ "$(head -n 1 <<< "$OUT" | cut -f 2,4,5)" = "boot-9${T}1${T}Kate" ] && head -n 1 <<< "$OUT" | cut -f 3 | grep -Eq "^(yesterday )?at [0-9]{1,2}:[0-9]{2} (AM|PM)$"'
# A5: reopen everything / only the ones ticked; a file that is gone = the app alone; Brave started once
fresh; mkzip "$DOCS/Budget.xlsx"; echo hi > "$DOCS/notes.txt"; recent "$DOCS/notes.txt" "$DOCS/Budget.xlsx"
wins "Budget.xlsx - ONLYOFFICE|org.onlyoffice.desktopeditors|x" "notes.txt - Kate|org.kde.kate|kate" "A - Brave|com.brave.Browser|b" "B - Brave|com.brave.Browser|b"
OU note >/dev/null; boot boot-three; rm "$DOCS/notes.txt"
OUT="$(OU reopen boot-two all)"; RC=$?
check A5 '[ "$RC" = 0 ] && [ "$OUT" = "Opening: ONLYOFFICE (Budget.xlsx), Kate, Brave." ] && grep -qx "gio launch $WORK/apps/org.onlyoffice.desktopeditors.desktop $DOCS/Budget.xlsx" "$WORK/calls.log" && grep -qx "gio launch $WORK/apps/org.kde.kate.desktop" "$WORK/calls.log" && [ "$(grep -c "^gio launch $WORK/apps/com.brave.Browser.desktop$" "$WORK/calls.log")" = 1 ]'
rm -f "$WORK/calls.log"; OUT="$(OU reopen last 1)"
check A6 '[ "$OUT" = "Opening: ONLYOFFICE (Budget.xlsx)." ] && [ "$(grep -c "^gio" "$WORK/calls.log")" = 1 ]'
rm "$WORK/apps/org.kde.kate.desktop"; OUT="$(OU reopen last 2)"; RC=$?; app org.kde.kate Kate
check A7 '[ "$RC" = 1 ] && grep -q "^Could not open (the app is not installed any more): Kate.$" <<< "$OUT"'
# A8: Flatpak apps' own recent-files lists count too
fresh; printf 'gimp xcf v011' > "$DOCS/card.xcf"; mkdir -p "$HOME/.var/app/org.gimp.GIMP/data"
printf '<xbel version="1.0"><bookmark href="file://%s" modified="2026-11-13T09:00:00Z"/></xbel>\n' "$DOCS/card.xcf" > "$HOME/.var/app/org.gimp.GIMP/data/recently-used.xbel"
wins "[card] (imported)-2.0 (RGB) – GIMP|org.gimp.GIMP|gimp"; OU note >/dev/null
check A8 '[ "$(items "$LISTS/boot-two.json")" = "org.gimp.GIMP|GIMP|D/card.xcf|False" ]'
# A9: an app that crashed comes back with the files it had in the last hour (it is gone from the newest list)
fresh; echo a > "$DOCS/a.txt"; echo b > "$DOCS/b.txt"; recent "$DOCS/a.txt" "$DOCS/b.txt"
wins "a.txt - Kate|org.kde.kate|kate"; OU note >/dev/null; wins "b.txt - Kate|org.kde.kate|kate"; OU note >/dev/null
wins "News - Brave|com.brave.Browser|b"; OU note >/dev/null; rm -f "$WORK/calls.log"
OU reopen-app org.kde.kate; RC=$?
OU reopen-app org.gimp.GIMP; RC2=$?
check A9 '[ "$RC" = 0 ] && [ "$RC2" = 0 ] && grep -qx "gio launch $WORK/apps/org.kde.kate.desktop $DOCS/b.txt" "$WORK/calls.log" && grep -qx "gio launch $WORK/apps/org.kde.kate.desktop $DOCS/a.txt" "$WORK/calls.log" && grep -qx "gio launch $WORK/apps/org.gimp.GIMP.desktop" "$WORK/calls.log"'
OU reopen-app "../../etc/passwd"; RC=$?
check A10 '[ "$RC" = 1 ] && [ "$(grep -c "^gio" "$WORK/calls.log")" = 3 ]'

echo
if [ "$failures" -eq 0 ]; then echo "All Power Outage Saver tests A passed."; else echo "$failures Power Outage Saver test(s) failed."; fi
exit "$((failures > 0))"
