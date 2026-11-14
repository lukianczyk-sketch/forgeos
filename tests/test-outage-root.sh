#!/usr/bin/env bash
# Tests for Power Outage Saver (Job 25), case E: the root parts - the start-up marker, quick snapshots (only when
# files changed, our newest 8 kept), switching them off, and a USB battery backup with NUT (pretend tools).
# shellcheck disable=SC2016,SC2034  # the checks are single-quoted on purpose: check() runs them with eval
# Usage: bash tests/test-outage-root.sh <repo-root>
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
MARK() { bash "$LX/forgeos-outage-mark" "$@"; }
SNAP() { bash "$LX/forgeos-outage-snap"; }
RH() { bash "$LX/forgeos-outage-root" "$@"; }
export FORGEOS_OUTAGE_UPS_DIR="$WORK/etc-ups" FORGEOS_OUTAGE_UPS_WAIT=2
# snapper: our snapshots are listed from $WORK/snaps.csv ("number,userdata" lines)
fake snapper 'case "$*" in *get-config*) [ -e "$WORK/no-undo" ] && exit 1; exit 0 ;; *--csvout*) echo "number,userdata"; cat "$WORK/snaps.csv" 2>/dev/null ;; esac; exit 0'
fake systemctl 'exit 0'
fake logger 'exit 0'

# E1: first start-up ever, a proper shutdown, then a power cut (no shutdown) - counted, and kept to 100 lines
fresh; echo 0a1b-c2 > "$WORK/boot_id"; OUT="$(MARK boot)"; A="$(cat "$WORK/run/last-boot")"
MARK shutdown; echo 3d4e-f5 > "$WORK/boot_id"; MARK boot >/dev/null; B="$(cat "$WORK/run/last-boot")"
echo "66;x" > "$WORK/boot_id"; MARK boot >/dev/null; C="$(cat "$WORK/run/last-boot")"
check E1 '[ "$OUT" = "Power Outage Saver: last time the PC went off: first" ] && [ "$A" = "first -" ] && [ "$B" = "clean 0a1b-c2" ] && [ "$C" = "unexpected 3d4e-f5" ] && [ "$(cat "$WORK/var/boot-id")" = 66 ] && [ "$(wc -l < "$WORK/var/unexpected.log")" = 1 ] && [ ! -e "$WORK/var/clean" ] && [ "$(stat -c %a "$WORK/run/last-boot")" = 644 ]'
seq 1000 1150 > "$WORK/var/unexpected.log"; MARK boot >/dev/null; MARK bogus 2>/dev/null; RC=$?
check E2 '[ "$(wc -l < "$WORK/var/unexpected.log")" = 100 ] && [ "$(head -n 1 "$WORK/var/unexpected.log")" = 1052 ] && [ "$RC" = 3 ] && grep -qx "COUNT30${T}1" <<< "$(OU status)"'
# E3: quick snapshots: the first one, none while nothing changed, one after a file in Documents changed
fresh; mkdir -p "$WORK/robert/Documents"; echo a > "$WORK/robert/Documents/a.txt"
OUT1="$(SNAP)"; OUT2="$(SNAP)"; sleep 1; echo b > "$WORK/robert/Documents/a.txt"; OUT3="$(SNAP)"
check E3 '[ "$OUT1" = "Quick snapshot taken." ] && [ "$OUT2" = "Nothing changed since the last quick snapshot." ] && [ "$OUT3" = "Quick snapshot taken." ] && [ "$(grep -c "^snapper -c root create -d Power Outage Saver copy -u forgeos=outage$" "$WORK/calls.log")" = 2 ]'
# E4: our newest 8 are kept; the Undo Button's own snapshots are never deleted
printf '%s\n' "3," "4,forgeos=outage" "5,important=yes" "6,forgeos=outage" "7,forgeos=outage" "8,forgeos=outage" "9,forgeos=outage" \
  "10,forgeos=outage" "11,forgeos=outage" "12,forgeos=outage" "13,forgeos=outage" "14,other=forgeos=outagex" "15,forgeos=outage" > "$WORK/snaps.csv"
rm -f "$WORK/var/snap-stamp"; rm -f "$WORK/calls.log"; SNAP >/dev/null
check E4 'grep -qx "snapper -c root delete 4 6" "$WORK/calls.log"'
# E5: switched off / the Undo Button is off = no snapshots
rm -f "$WORK/calls.log" "$WORK/var/snap-stamp"; OUT="$(RH snaps off)"; OUT2="$(SNAP)"; S1="$(OU status | grep "^SNAPS")"
RH snaps on >/dev/null; touch "$WORK/no-undo"; OUT3="$(SNAP)"; rm -f "$WORK/no-undo"; S2="$(OU status | grep "^SNAPS")"
check E5 '[ "$OUT" = "Quick snapshots are off." ] && [ "$OUT2" = "Quick snapshots are off." ] && [ "$OUT3" = "The Undo Button is off: no quick snapshots." ] && ! grep -q create "$WORK/calls.log" && [ "$S1" = "SNAPS${T}off" ] && [ "$S2" = "SNAPS${T}on" ]'
# E6: set up a battery backup: NUT files (not world-readable, a fresh password), its services, then "ready"
fresh; RH ups-setup >/dev/null 2>&1; RC=$?
fake upsmon 'exit 0'; echo "OL CHRG" > "$WORK/upsc"; OUT="$(RH ups-setup)"; RC2=$?
PW="$(sed -n "s/^  password = //p" "$FORGEOS_OUTAGE_UPS_DIR/upsd.users")"
check E6 '[ "$RC" = 1 ] && [ "$RC2" = 0 ] && grep -q "^Your battery backup is set up." <<< "$OUT" && [ -e "$WORK/var/ups-ready" ] && [ "${#PW}" -ge 12 ] && grep -qx "MONITOR forgeos@localhost 1 forgeos-mon $PW primary" "$FORGEOS_OUTAGE_UPS_DIR/upsmon.conf" && [ "$(stat -c %a "$FORGEOS_OUTAGE_UPS_DIR/upsd.users")" = 640 ]'
check E7 'grep -qx "  driver = usbhid-ups" "$FORGEOS_OUTAGE_UPS_DIR/ups.conf" && grep -qx "MODE=standalone" "$FORGEOS_OUTAGE_UPS_DIR/nut.conf" && grep -qx "LISTEN 127.0.0.1 3493" "$FORGEOS_OUTAGE_UPS_DIR/upsd.conf" && grep -qx "AT ONBATT \* START-TIMER forgeos-save 300" "$FORGEOS_OUTAGE_UPS_DIR/upssched.conf" && grep -qx "AT ONLINE \* CANCEL-TIMER forgeos-save" "$FORGEOS_OUTAGE_UPS_DIR/upssched.conf" && grep -qx "SHUTDOWNCMD \"/usr/bin/systemctl poweroff\"" "$FORGEOS_OUTAGE_UPS_DIR/upsmon.conf" && grep -q "^systemctl enable --now nut-driver-enumerator.service nut-server.service nut-monitor.service nut.target$" "$WORK/calls.log"'
RH ups-setup >/dev/null; PW2="$(sed -n "s/^  password = //p" "$FORGEOS_OUTAGE_UPS_DIR/upsd.users")"; RH ups-setup now 2>/dev/null; RC=$?
check E8 '[ "$PW2" != "$PW" ] && [ "$RC" = 3 ] && ! ls "$FORGEOS_OUTAGE_UPS_DIR" | grep -q "\.new$" && grep -qx "UPS${T}ready${T}-${T}OL" <<< "$(OU ups)"'
# E9: the window asks through pkexec with exactly these words (nothing else reaches root)
fake pkexec 'exit 0'; OU ups-setup; OU snaps off; OU snaps maybe 2>/dev/null; RC=$?
check E9 'grep -qx "pkexec /usr/libexec/forgeos-outage-root ups-setup" "$WORK/calls.log" && grep -qx "pkexec /usr/libexec/forgeos-outage-root snaps off" "$WORK/calls.log" && [ "$RC" = 3 ] && [ "$(grep -c "^pkexec" "$WORK/calls.log")" = 2 ]'

echo
if [ "$failures" -eq 0 ]; then echo "All Power Outage Saver tests E passed."; else echo "$failures Power Outage Saver test(s) failed."; fi
exit "$((failures > 0))"
