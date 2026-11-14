#!/usr/bin/env bash
# Tests for Power Outage Saver (Job 25), case F: the window (a pretend kdialog answers from a list) - the
# Welcome-back card (Reopen everything / Let me choose / Not now, copies apps kept, damaged files), Reopen my
# work, Settings (turning off asks first) and the one-time battery backup question.
# shellcheck disable=SC2016,SC2034  # the checks are single-quoted on purpose: check() runs them with eval
# Usage: bash tests/test-outage-gui.sh <repo-root>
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
export FORGEOS_OUTAGE_DELAY=0
# kdialog answers "CODE|OUTPUT" lines from $WORK/answers, one per question (pop-up notes take none)
fake kdialog 'case "$*" in *--passivepopup*) exit 0 ;; esac
n=$(($(cat "$WORK/kd-n" 2>/dev/null || echo 0) + 1)); echo "$n" > "$WORK/kd-n"
a="$(sed -n "${n}p" "$WORK/answers")"; [ -n "$a" ] || a="1|"
[ -n "${a#*|}" ] && printf "%s\n" "${a#*|}"; exit "${a%%|*}"'
answers() { rm -f "$WORK/kd-n" "$WORK/calls.log"; printf '%s\n' "$@" > "$WORK/answers"; }
G() { bash "$GUI" "$@" </dev/null; }
asked() { grep "^kdialog" "$WORK/calls.log" | grep -vc -- "--passivepopup"; }
before() {
  fresh; boot boot-one; mkzip "$DOCS/Budget.xlsx"; echo hi > "$DOCS/notes.txt"; recent "$DOCS/notes.txt" "$DOCS/Budget.xlsx"
  wins "Budget.xlsx - ONLYOFFICE|org.onlyoffice.desktopeditors|x" "notes.txt * — Kate|org.kde.kate|kate"
  OU note >/dev/null; boot boot-two; lastboot unexpected
}

# F1: Welcome back -> Reopen everything; then a copy ONLYOFFICE kept (open it); then a damaged file (get the copy)
before; mkdir -p "$XDG_DATA_HOME/onlyoffice/desktopeditors/recover/doc1"
snap 3 "2026-11-13 13:00:00" Documents/Budget.xlsx x; mkzip "$WORK/.snapshots/3/snapshot/home/Documents/Budget.xlsx"; echo "PK cut" > "$DOCS/Budget.xlsx"
answers "0|" "0|1" "0|" "0|" "0|"
G --welcome; RC=$?
check F1 '[ "$RC" = 0 ] && grep -q "^kdialog --title Power Outage Saver --yesnocancel <b>Welcome back.</b><br>The PC went off without shutting down properly" "$WORK/calls.log" && grep -q "<b>Reopen your work?</b><br><br>- ONLYOFFICE (Budget.xlsx)<br>- Kate (notes.txt) <i>- had unsaved changes</i> --yes-label Reopen everything --no-label Let me choose --cancel-label Not now$" "$WORK/calls.log"'
check F2 'grep -qx "gio launch $WORK/apps/org.kde.kate.desktop $DOCS/notes.txt" "$WORK/calls.log" && grep -qx "gio launch $WORK/apps/org.onlyoffice.desktopeditors.desktop" "$WORK/calls.log" && grep -q "^kdialog --title Power Outage Saver --menu Your apps kept copies of unsaved work. Pick one to open it: 1 ONLYOFFICE kept 1 unsaved document." "$WORK/calls.log"'
check F3 'grep -q "Get the copy from 2026-11-13 13:00? The damaged file is kept as \"(damaged)\", never deleted. --yes-label Get the copy --no-label Leave it$" "$WORK/calls.log" && [ -e "$DOCS/Budget (damaged).xlsx" ] && grep -q "msgbox Budget.xlsx is back as it was at 2026-11-13 13:00." "$WORK/calls.log" && [ "$(asked)" = 5 ]'
# F4: shown once: the next sign-in shows nothing
answers; G --welcome
check F4 '[ ! -e "$WORK/calls.log" ] || [ "$(asked)" = 0 ]'
# F5: Let me choose -> tick only Kate; Not now -> nothing opens
before; answers "1|" "0|2"
G --welcome
check F5 'grep -q "^kdialog --title Power Outage Saver --separate-output --checklist Tick what to reopen: 1 ONLYOFFICE - Budget.xlsx on 2 Kate - notes.txt on$" "$WORK/calls.log" && [ "$(grep -c "^gio launch" "$WORK/calls.log")" = 1 ] && grep -q "^gio launch $WORK/apps/org.kde.kate.desktop" "$WORK/calls.log"'
before; answers "2|"; G --welcome
check F6 '! grep -q "^gio" "$WORK/calls.log" && [ "$(asked)" = 1 ]'
# F7: the menu: Reopen my work -> pick a list -> tick -> opens; Cancel closes the window
before; answers "0|reopen" "0|boot-one" "0|1" "1|"
G
check F7 'grep -q "^kdialog --title Power Outage Saver --menu Which work do you want back? (newest first) boot-one Written down at [0-9:]* [AP]M - 2 items: ONLYOFFICE, Kate$" "$WORK/calls.log" && [ "$(grep -c "^gio launch" "$WORK/calls.log")" = 1 ]'
# F8: Settings: turning Power Outage Saver off asks first; No keeps it on; Yes turns it off; on again needs no question
before; answers "0|settings" "0|saver" "1|" "0|saver" "0|" "0|saver" "1|" "1|"
G; STATUS="$(OU status)"
check F8 'grep -q "^kdialog --title Power Outage Saver --menu Settings (pick one to switch it): saver Power Outage Saver: ON nudge \"You haven.t saved\" reminder: ON snaps Quick snapshots every 15 minutes: ON$" "$WORK/calls.log" && grep -q "saver Power Outage Saver: OFF" "$WORK/calls.log" && grep -qx "SAVER${T}on" <<< "$STATUS" && [ "$(grep -c "Turn off Power Outage Saver" "$WORK/calls.log")" = 2 ]'
# F9: a battery backup was found: asked once, Yes sets it up through the root helper
fresh; mkdir -p "$WORK/sys/bus/usb/devices/3-1"; echo 0764 > "$WORK/sys/bus/usb/devices/3-1/idVendor"
fake pkexec 'echo "Your battery backup is set up."'
answers "0|" "0|"; G --ups
check F9 'grep -q "^kdialog --title Power Outage Saver --yesno <b>A battery backup (CyberPower) was found.</b>" "$WORK/calls.log" && grep -qx "pkexec /usr/libexec/forgeos-outage-root ups-setup" "$WORK/calls.log" && grep -q "msgbox Your battery backup is set up." "$WORK/calls.log"'
fresh; answers; G --ups
check F10 '[ ! -e "$WORK/calls.log" ] || [ "$(asked)" = 0 ]'
# F11: wrong use; no kdialog
G --bogus 2>/dev/null; RC=$?
mkdir -p "$WORK/nokd"; for t in bash mktemp rm sed awk grep; do ln -sf "$(command -v "$t")" "$WORK/nokd/$t"; done
PATH="$WORK/nokd" "$WORK/nokd/bash" "$GUI" 2>/dev/null; RC2=$?
check F11 '[ "$RC" = 3 ] && [ "$RC2" = 3 ]'

echo
if [ "$failures" -eq 0 ]; then echo "All Power Outage Saver tests F passed."; else echo "$failures Power Outage Saver test(s) failed."; fi
exit "$((failures > 0))"
