#!/usr/bin/env bash
# Tests for Power Outage Saver (Job 25), case C: the damaged-file check (empty, Office/OpenDocument zip files,
# PNG, JPEG, PDF, GIMP, Kdenlive) and putting back the last good copy from the Undo Button (the real
# forgeos-undo): the damaged file is kept as "(damaged)", never deleted; nothing changes when it fails.
# shellcheck disable=SC2016,SC2034  # the checks are single-quoted on purpose: check() runs them with eval
# Usage: bash tests/test-outage-damage.sh <repo-root>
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
B() { python3 -B -c 'import sys; sys.path.insert(0, sys.argv[1]); from outlib import damage; print(" ".join(damage.broken(f) or "ok" for f in sys.argv[2:]))' "$FORGEOS_OUTAGE_LIB" "$@"; }

# C1: each kind of file, good and damaged
fresh; D="$DOCS"
mkzip "$D/good.docx"; head -c 40 "$D/good.docx" > "$D/cut.docx"; : > "$D/empty.txt"; echo text > "$D/fine.txt"
printf '\x89PNG\r\n\x1a\n....IEND\xaeB`\x82' > "$D/good.png"; printf '\x89PNG\r\n\x1a\n....' > "$D/cut.png"
printf '\xff\xd8\xff\xe0....\xff\xd9\x00\x00' > "$D/good.jpg"; printf '\xff\xd8\xff\xe0....' > "$D/cut.jpg"
printf '%%PDF-1.7\n...\n%%%%EOF\n' > "$D/good.pdf"; printf '%%PDF-1.7\n...' > "$D/cut.pdf"
printf 'gimp xcf v011....' > "$D/good.xcf"; printf '\x00\x00\x00' > "$D/cut.xcf"
echo '<mlt><playlist/></mlt>' > "$D/good.kdenlive"; echo '<mlt><playlist>' > "$D/cut.kdenlive"; echo junk > "$D/notzip.ods"
OUT="$(B "$D"/good.docx "$D"/cut.docx "$D"/empty.txt "$D"/fine.txt "$D"/good.png "$D"/cut.png "$D"/good.jpg "$D"/cut.jpg "$D"/good.pdf "$D"/cut.pdf "$D"/good.xcf "$D"/cut.xcf "$D"/good.kdenlive "$D"/cut.kdenlive "$D"/notzip.ods "$D"/missing.docx)"
check C1 '[ "$OUT" = "ok broken empty ok ok broken ok broken ok broken ok broken ok broken broken ok" ]'
# C2: put back the last good copy (the newest copy that is not damaged itself); the damaged one is kept
fresh; snap 3 "2026-11-13 13:00:00" Documents/Budget.xlsx x; mkzip "$WORK/.snapshots/3/snapshot/home/Documents/Budget.xlsx"
snap 4 "2026-11-13 14:00:00" Documents/Budget.xlsx x; mkzip "$WORK/.snapshots/4/snapshot/home/Documents/Budget.xlsx"
python3 -c 'import sys, zipfile; z = zipfile.ZipFile(sys.argv[1], "a"); z.writestr("newer.xml", "<n/>"); z.close()' "$WORK/.snapshots/4/snapshot/home/Documents/Budget.xlsx"
snap 5 "2026-11-13 15:00:00" Documents/Budget.xlsx "PK half"
echo "PK half written" > "$DOCS/Budget.xlsx"
OUT="$(OU fix-damaged "$DOCS/Budget.xlsx")"; RC=$?
check C2 '[ "$RC" = 0 ] && [ "$OUT" = "Budget.xlsx is back as it was at 2026-11-13 14:00. The damaged one is kept as Budget (damaged).xlsx." ] && cmp -s "$DOCS/Budget.xlsx" "$WORK/.snapshots/4/snapshot/home/Documents/Budget.xlsx" && [ "$(cat "$DOCS/Budget (damaged).xlsx")" = "PK half written" ]'
echo "PK again" > "$DOCS/Budget.xlsx"; OU fix-damaged "$DOCS/Budget.xlsx" >/dev/null; RC=$?
check C3 '[ "$RC" = 0 ] && [ "$(cat "$DOCS/Budget (damaged 2).xlsx")" = "PK again" ] && [ -e "$DOCS/Budget (damaged).xlsx" ]'
# C4: no good copy = nothing changes; a file that is fine is left alone; a file outside the home folder too
fresh; : > "$DOCS/Letter.docx"
OUT="$(OU fix-damaged "$DOCS/Letter.docx")"; RC=$?
check C4 '[ "$RC" = 1 ] && [ "$OUT" = "No good copy of Letter.docx was found in the Undo Button. The damaged file is still there." ] && [ -e "$DOCS/Letter.docx" ] && [ "$(ls "$DOCS")" = Letter.docx ]'
mkzip "$DOCS/Fine.docx"; OUT="$(OU fix-damaged "$DOCS/Fine.docx")"; RC=$?
: > "$WORK/outside.docx"; OU fix-damaged "$WORK/outside.docx" >/dev/null; RC2=$?
check C5 '[ "$RC" = 1 ] && [ "$OUT" = "Fine.docx does not look damaged." ] && [ "$RC2" = 1 ] && [ -e "$WORK/outside.docx" ]'
# C6: the copy could not be put back = the damaged file goes back to its own name (nothing lost)
fresh; snap 3 "2026-11-13 13:00:00" Documents/Pic.png x; printf '\x89PNG....IEND....' > "$WORK/.snapshots/3/snapshot/home/Documents/Pic.png"
printf '\x89PNG..' > "$DOCS/Pic.png"
printf '#!/usr/bin/env bash\n[ "$1" = restore ] && exit 3\nexec bash "%s" "$@"\n' "$ROOT/files/system/usr/bin/forgeos-undo" > "$WORK/bin/forgeos-undo"
OUT="$(OU fix-damaged "$DOCS/Pic.png")"; RC=$?
printf '#!/usr/bin/env bash\nexec bash "%s" "$@"\n' "$ROOT/files/system/usr/bin/forgeos-undo" > "$WORK/bin/forgeos-undo"
check C6 '[ "$RC" = 3 ] && [ "$OUT" = "The copy could not be put back. Nothing was changed." ] && [ "$(ls "$DOCS")" = Pic.png ] && [ "$(cat "$DOCS/Pic.png")" = "$(printf "\x89PNG..")" ]'
# C7: only files changed since shortly before the power cut are checked; empty only counts when a copy had more
fresh; : > "$DOCS/old.txt"; touch -d "3 days ago" "$DOCS/old.txt"; : > "$DOCS/new.txt"; : > "$DOCS/blank.txt"
snap 2 "2026-11-13 12:00:00" Documents/new.txt "words"; snap 2 "2026-11-13 12:00:00" Documents/blank.txt ""
OUT="$(python3 -B -c 'import sys, time; sys.path.insert(0, sys.argv[1]); from outlib import damage; print(damage.check([{"file": sys.argv[2]}, {"file": sys.argv[3]}, {"file": sys.argv[3]}, {"file": sys.argv[4]}, {"file": ""}], time.time() - 3600))' "$FORGEOS_OUTAGE_LIB" "$DOCS/old.txt" "$DOCS/new.txt" "$DOCS/blank.txt")"
check C7 '[ "$OUT" = "[('"'"'$DOCS/new.txt'"'"', '"'"'empty'"'"')]" ]'

echo
if [ "$failures" -eq 0 ]; then echo "All Power Outage Saver tests C passed."; else echo "$failures Power Outage Saver test(s) failed."; fi
exit "$((failures > 0))"
