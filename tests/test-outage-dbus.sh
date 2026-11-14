#!/usr/bin/env bash
# Tests for Power Outage Saver (Job 25), case G: the real D-Bus link KWin answers on (a private session bus on
# this runner): our KWin script is loaded, started and unloaded, KWin's answer becomes the work list; no answer,
# a script KWin refuses, or a second tick at the same time = nothing written. KWin is a pretend busctl.
# Needs dbus-run-session, python3-dbus, python3-gi.
# shellcheck disable=SC2016,SC2034  # the checks are single-quoted on purpose: check() runs them with eval
# Usage: bash tests/test-outage-dbus.sh <repo-root>
set -u
if [ -z "${OUTAGE_ON_BUS:-}" ]; then
  command -v dbus-run-session >/dev/null 2>&1 || { echo "FAIL G0 dbus-run-session is needed"; exit 1; }
  OUTAGE_ON_BUS=1 exec dbus-run-session -- bash "$0" "$@"
fi
ROOT="$(cd "${1:-.}" && pwd)"
WORK="$(mktemp -d)"
trap 'kill $(jobs -p) 2>/dev/null; rm -rf "$WORK"' EXIT
failures=0
pass() { echo "PASS $1"; }
fail() { echo "FAIL $1"; failures=$((failures + 1)); }
check() { if eval "$2"; then pass "$1"; else fail "$1"; fi; }
# shellcheck source=tests/outage-fakes.sh
. "$ROOT/tests/outage-fakes.sh"
python3 -c "import dbus, gi" 2>/dev/null || { echo "FAIL G0 python3-dbus and python3-gi are needed"; exit 1; }
unset FORGEOS_OUTAGE_WINDOWS
# KWin: "start" runs our script, which sends $WORK/kwin.json to org.forgeos.Outage like KWin's callDBus (no
# introspection), unless $WORK/kwin-quiet
fake busctl 'case "$*" in
  *org.freedesktop.PowerManagement*) echo "b false" ;;
  *loadScript*) [ -e "$WORK/kwin-refuse" ] && exit 1; echo "i 7" ;;
  *" start") { [ -e "$WORK/kwin-quiet" ] || python3 -c "import dbus, sys; dbus.SessionBus().call_blocking(\"org.forgeos.Outage\", \"/org/forgeos/Outage\", \"org.forgeos.Outage\", \"Windows\", \"s\", (open(sys.argv[1]).read(),))" "$WORK/kwin.json"; } >/dev/null 2>&1 & ;;
esac; exit 0'
K="busctl --user call org.kde.KWin /Scripting org.kde.kwin.Scripting"

# G1: KWin answers: the windows become the work list; our one script is loaded, started and unloaded again
fresh; echo hi > "$DOCS/notes.txt"; recent "$DOCS/notes.txt"
printf '[{"caption": "notes.txt - Kate", "app": "org.kde.kate", "cls": "kate"}, {"caption": "x", "app": "org.kde.plasmashell", "cls": "p"}]\n' > "$WORK/kwin.json"
OUT="$(OU note)"; RC=$?
check G1 '[ "$RC" = 0 ] && [ "$OUT" = "Your work list is written down (1 item)." ] && grep -q "\"file\": \"$DOCS/notes.txt\"" "$LISTS/boot-two.json"'
check G2 '[ "$(grep "^busctl --user call org.kde.KWin" "$WORK/calls.log" | tr "\n" "|")" = "$K unloadScript s forgeos-outage-windows|$K loadScript ss $FORGEOS_OUTAGE_SHARE/windows.js forgeos-outage-windows|$K start|$K unloadScript s forgeos-outage-windows|" ]'
# G3: KWin does not answer (gives up after 3 seconds) / refuses the script: nothing written, the old list kept
cp "$LISTS/boot-two.json" "$WORK/keep.json"; touch "$WORK/kwin-quiet"; S=$(date +%s); OU note >/dev/null; RC=$?; E=$(($(date +%s) - S)); rm -f "$WORK/kwin-quiet"
touch "$WORK/kwin-refuse"; rm -f "$WORK/calls.log"; OU note >/dev/null; RC2=$?; rm -f "$WORK/kwin-refuse"
check G3 '[ "$RC" = 1 ] && [ "$E" -le 6 ] && [ "$RC2" = 1 ] && ! grep -q " start$" "$WORK/calls.log" && cmp -s "$WORK/keep.json" "$LISTS/boot-two.json"'
# G4: a second tick at the same moment (the D-Bus name is taken) does nothing
python3 -c "
import dbus, dbus.service, time
n = dbus.service.BusName('org.forgeos.Outage', dbus.SessionBus())
open('$WORK/held', 'w').close()
time.sleep(30)" &
for _ in $(seq 50); do [ -e "$WORK/held" ] && break; sleep 0.1; done
rm -f "$WORK/calls.log"; OU note >/dev/null; RC=$?; kill %1 2>/dev/null
check G4 '[ "$RC" = 1 ] && ! grep -qs "loadScript" "$WORK/calls.log"'
# G5: the tick through the real link: the list, and a nudge from the window title KWin sent
fresh; printf '[{"caption": "notes.txt * - Kate", "app": "org.kde.kate", "cls": "kate"}]\n' > "$WORK/kwin.json"
N=$(date +%s); FORGEOS_OUTAGE_NOW=$N OU tick; FORGEOS_OUTAGE_NOW=$((N + 1300)) OU tick
check G5 '[ -e "$LISTS/boot-two.json" ] && grep -q "Kate has unsaved changes (21 minutes)" "$WORK/calls.log"'
# G6: the KWin script itself: every normal window (not the taskbar ones), title + app id only, sent to us
JS="$FORGEOS_OUTAGE_SHARE/windows.js"
check G6 'grep -q "workspace.windowList ? workspace.windowList() : workspace.clientList()" "$JS" && grep -q "if (!w.normalWindow || w.skipTaskbar)" "$JS" && grep -q "^callDBus(\"org.forgeos.Outage\", \"/org/forgeos/Outage\", \"org.forgeos.Outage\", \"Windows\", JSON.stringify(out));$" "$JS"'

echo
if [ "$failures" -eq 0 ]; then echo "All Power Outage Saver tests G passed."; else echo "$failures Power Outage Saver test(s) failed."; fi
exit "$((failures > 0))"
