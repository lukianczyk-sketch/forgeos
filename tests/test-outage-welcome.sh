#!/usr/bin/env bash
# Tests for Power Outage Saver (Job 25), case B: the Welcome-back card (power cut or crash, empty battery, battery
# backup), once per start-up, copies apps kept, damaged files, and the plain-words report for Forge Helper.
# shellcheck disable=SC2016,SC2034  # the checks are single-quoted on purpose: check() runs them with eval
# Usage: bash tests/test-outage-welcome.sh <repo-root>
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
# before: the list from the last start-up (boot-one), then a new start-up (boot-two)
before() {
  fresh; boot boot-one; mkzip "$DOCS/Budget.xlsx"; echo hi > "$DOCS/notes.txt"
  recent "$DOCS/notes.txt" "$DOCS/Budget.xlsx"
  wins "Budget.xlsx - ONLYOFFICE|org.onlyoffice.desktopeditors|x" "notes.txt * — Kate|org.kde.kate|kate"
  OU note >/dev/null; boot boot-two; lastboot "${1:-unexpected}"
}

# B1: a power cut or crash: why, when, what was open
before
OUT="$(OU welcome)"; RC=$?
check B1 '[ "$RC" = 0 ] && sed -n 1p <<< "$OUT" | grep -Eqx "WHY${T}unexpected${T}boot-one${T}The PC went off without shutting down properly \(a power cut or a crash\). Your work was last written down (yesterday )?at [0-9]{1,2}:[0-9]{2} (AM|PM)\." && grep -qx "ITEM${T}2${T}org.kde.kate${T}Kate${T}$DOCS/notes.txt${T}1" <<< "$OUT"'
# B2: shown once per start-up (--force shows it again: for Forge Helper)
OU welcome-done; OUT="$(OU welcome)"; RC=$?; OU welcome --force >/dev/null; RC2=$?
check B2 '[ "$RC" = 1 ] && [ "$OUT" = "Nothing to bring back." ] && [ "$RC2" = 0 ]'
# B3: no card after a normal shutdown or the first start-up
before clean; OU welcome >/dev/null; RC=$?; before first; OU welcome >/dev/null; RC2=$?
check B3 '[ "$RC" = 1 ] && [ "$RC2" = 1 ]'
# B4: the battery ran out / the battery backup ran the PC
fresh; boot boot-one; battery 4 Discharging; echo hi > "$DOCS/notes.txt"; recent "$DOCS/notes.txt"; wins "notes.txt - Kate|org.kde.kate|k"
OU note >/dev/null; boot boot-two; lastboot clean; battery 60 Charging
OUT="$(OU welcome)"
check B4 'sed -n 1p <<< "$OUT" | grep -q "^WHY${T}battery${T}boot-one${T}The battery ran low, so the PC shut down safely. Your work"'
fresh; boot boot-one; touch "$WORK/var/ups-ready"; echo "OB DISCHRG" > "$WORK/upsc"; echo hi > "$DOCS/notes.txt"; recent "$DOCS/notes.txt"
wins "notes.txt - Kate|org.kde.kate|k"; OU note >/dev/null; boot boot-two; lastboot clean; echo OL > "$WORK/upsc"
OUT="$(OU welcome)"
check B5 'sed -n 1p <<< "$OUT" | grep -q "^WHY${T}ups${T}boot-one${T}The power went out, so ForgeOS shut the PC down safely on the battery backup."'
# B6: no card for a list older than a week, one not from the start-up just before, or nothing open
before; OU welcome >/dev/null; RC=$?
FORGEOS_OUTAGE_NOW=$(($(date +%s) + 8 * 86400)) OU welcome >/dev/null; RC2=$?; lastboot unexpected boot-x; OU welcome >/dev/null; RC4=$?
fresh; boot boot-one; wins; OU note >/dev/null; boot boot-two; lastboot unexpected; OU welcome >/dev/null; RC3=$?
check B6 '[ "$RC" = 0 ] && [ "$RC2" = 1 ] && [ "$RC3" = 1 ] && [ "$RC4" = 1 ]'
# B7: copies the apps kept: ONLYOFFICE (2 documents), Kdenlive, Kate (swap file next to the file)
before; OO="$HOME/.var/app/org.onlyoffice.desktopeditors/data/onlyoffice/desktopeditors/recover"; mkdir -p "$OO/doc1" "$OO/doc2" "$OO/old"
touch -d "10 days ago" "$OO/old"; touch "$DOCS/.notes.txt.kate-swp"; mkdir -p "$HOME/.cache/stalefiles/kdenlive"; touch "$HOME/.cache/stalefiles/kdenlive/x.kdenlive"
OUT="$(OU welcome)"
check B7 'grep -qx "RECOVERED${T}org.onlyoffice.desktopeditors${T}-${T}ONLYOFFICE kept 2 unsaved documents. Open ONLYOFFICE and click \"Recover files\" on the left, then save them." <<< "$OUT" && grep -qx "RECOVERED${T}org.kde.kdenlive${T}-${T}Kdenlive kept an autosave of your video project. Open the project again and say Yes when Kdenlive offers the newer copy." <<< "$OUT" && grep -qx "RECOVERED${T}org.kde.kate${T}$DOCS/notes.txt${T}Kate kept unsaved text for notes.txt. Open it in Kate and click \"Recover Data\"." <<< "$OUT"'
OUT2="$(OU recovered)"; RC=$?
check B8 '[ "$RC" = 0 ] && [ "$(grep -c "^RECOVERED" <<< "$OUT2")" = 3 ]'
# B9: damaged files: a broken Excel file and an empty one, with good copies in the Undo Button
before; snap 7 "2026-11-13 14:00:00" Documents/Budget.xlsx "old"; mkzip "$WORK/.snapshots/7/snapshot/home/Documents/Budget.xlsx"
snap 8 "2026-11-13 15:00:00" Documents/Budget.xlsx "PK broken"
snap 9 "2026-11-13 15:30:00" Documents/notes.txt hi; head -c 30 "$WORK/.snapshots/7/snapshot/home/Documents/Budget.xlsx" > "$DOCS/Budget.xlsx"
: > "$DOCS/notes.txt"
OUT="$(OU welcome)"
check B9 'grep -qx "DAMAGED${T}$DOCS/Budget.xlsx${T}broken${T}2026-11-13 14:00" <<< "$OUT" && grep -qx "DAMAGED${T}$DOCS/notes.txt${T}empty${T}2026-11-13 15:30" <<< "$OUT" && [ "$(OU damaged | grep -c "^DAMAGED")" = 2 ]'
# B10: the plain-words report
OUT="$(OU report)"; RC=$?
check B10 '[ "$RC" = 0 ] && grep -q "^The PC went off without shutting down properly" <<< "$OUT" && grep -qx "Open then: ONLYOFFICE (Budget.xlsx), Kate (notes.txt). Open Power Outage Saver to reopen them." <<< "$OUT" && grep -qx "Budget.xlsx was damaged by the power cut. A good copy from 2026-11-13 14:00 can be put back." <<< "$OUT" && grep -qx "notes.txt was damaged by the power cut. A good copy from 2026-11-13 15:30 can be put back." <<< "$OUT"'
before clean; printf '%s\n' "$(date +%s)" "$(($(date +%s) - 40 * 86400))" > "$WORK/var/unexpected.log"
OUT="$(OU report)"; RC=$?
check B11 '[ "$RC" = 1 ] && [ "$OUT" = "Nothing was lost: the PC was shut down properly last time. (It went off the wrong way 1 time in the last 30 days.)" ]'

echo
if [ "$failures" -eq 0 ]; then echo "All Power Outage Saver tests B passed."; else echo "$failures Power Outage Saver test(s) failed."; fi
exit "$((failures > 0))"
