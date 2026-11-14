#!/usr/bin/env bash
# Tests for Power Outage Saver (Job 25), case H: the files - setup lines, run bits, Python 3.10, clean files,
# the menu entry and sign-in card, the systemd units, the laptop battery settings (UPower + KDE), Brave's
# "continue where you left off", the polkit rule, the NUT packages, the help card and the CI.
# shellcheck disable=SC2016,SC2034  # the checks are single-quoted on purpose: check() runs them with eval
# Usage: bash tests/test-outage-files.sh <repo-root>
set -u
ROOT="$(cd "${1:-.}" && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
failures=0
pass() { echo "PASS $1"; }
fail() { echo "FAIL $1"; failures=$((failures + 1)); }
check() { if eval "$2"; then pass "$1"; else fail "$1"; fi; }
SYS="$ROOT/files/system"; LIB="$SYS/usr/lib/forgeos-outage/outlib"; LX="$SYS/usr/libexec"; U="$SYS/usr/lib/systemd"
SETUP="$ROOT/files/scripts/forgeos-setup.sh"; CI="$ROOT/.github/workflows/tests.yml"
A="$SYS/usr/share/applications/forgeos-outage.desktop"; W="$SYS/etc/xdg/autostart/forgeos-outage-welcome.desktop"
HELP="$SYS/usr/share/forgeos/helper/help/power-outage-saver.md"; POL="$SYS/usr/share/polkit-1/actions/org.forgeos.outage.policy"
EXE=("$SYS/usr/bin/forgeos-outage" "$SYS/usr/bin/forgeos-outage-gui" "$LX/forgeos-outage-mark" "$LX/forgeos-outage-snap"
     "$LX/forgeos-outage-root" "$LX/forgeos-outage-upssched")
UNITS=("$U/system/forgeos-outage-mark.service" "$U/system/forgeos-outage-snap.service" "$U/system/forgeos-outage-snap.timer"
       "$U/user/forgeos-outage-tick.service" "$U/user/forgeos-outage-tick.timer")
CONF=("$SYS/etc/UPower/UPower.conf.d/60-forgeos-outage.conf" "$SYS/etc/xdg/powerdevilrc" "$SYS/etc/brave/policies/recommended/forgeos-outage.json")

check H1 'grep -qx "chmod 0755 /usr/bin/forgeos-outage /usr/bin/forgeos-outage-gui /usr/libexec/forgeos-outage-mark /usr/libexec/forgeos-outage-snap /usr/libexec/forgeos-outage-root /usr/libexec/forgeos-outage-upssched" "$SETUP" && grep -qx "systemctl enable forgeos-outage-mark.service forgeos-outage-snap.timer" "$SETUP" && grep -qx "systemctl --global enable forgeos-outage-tick.timer" "$SETUP" && (for f in "${EXE[@]}"; do [ -x "$f" ] || exit 1; done)'
check H2 'python3 -c "import ast, sys; [ast.parse(open(f).read(), f, feature_version=(3, 10)) for f in sys.argv[1:]]" "$LIB"/*.py "${EXE[0]}" "$SYS/usr/lib/forgeos-helper/helperlib/outage.py" && [ "$(ls "$LIB" | tr "\n" " ")" = "__init__.py cli.py damage.py power.py recent.py recover.py reopen.py report.py tick.py welcome.py windows.py worklist.py " ]'
check H3 '(for f in "${EXE[@]}" "$LX/forgeos-outage-screens" "$LIB"/*.py "${UNITS[@]}" "${CONF[@]}" "$A" "$W" "$HELP" "$POL" "$SYS/usr/share/forgeos/outage/windows.js" "$SYS/usr/lib/forgeos-helper/helperlib/outage.py" "$ROOT"/tests/*outage*; do [ "$(wc -c < "$f")" -lt 6000 ] && ! grep -q $'"'"'\r'"'"' "$f" && ! grep -q $'"'"'\t'"'"' "$f" && [ -z "$(tail -c 1 "$f")" ] || { echo "  not clean: $f"; exit 1; }; done)'
check H4 'grep -qx "Exec=/usr/bin/forgeos-outage-gui" "$A" && grep -qx "Name=Power Outage Saver" "$A" && grep -qx "Exec=/usr/bin/forgeos-outage-gui --welcome" "$W" && grep -qx "NoDisplay=true" "$W" && { ! command -v desktop-file-validate >/dev/null || { desktop-file-validate "$A" && desktop-file-validate "$W"; }; }'
check H5 'grep -qx "ExecStart=/usr/libexec/forgeos-outage-mark boot" "${UNITS[0]}" && grep -qx "ExecStop=/usr/libexec/forgeos-outage-mark shutdown" "${UNITS[0]}" && grep -qx "RemainAfterExit=yes" "${UNITS[0]}" && grep -qx "WantedBy=multi-user.target" "${UNITS[0]}" && grep -qx "ExecStart=/usr/libexec/forgeos-outage-snap" "${UNITS[1]}" && grep -qx "IOSchedulingClass=idle" "${UNITS[1]}" && grep -qx "OnUnitActiveSec=15min" "${UNITS[2]}" && grep -qx "ExecStart=/usr/bin/forgeos-outage tick" "${UNITS[3]}" && grep -qx "OnUnitActiveSec=1min" "${UNITS[4]}" && grep -qx "WantedBy=timers.target" "${UNITS[4]}"'
# H6: the laptop battery: KDE shuts down at 3% (8 = Shut down), UPower powers off at 2% (never HybridSleep)
check H6 'grep -qx "CriticalPowerAction=PowerOff" "${CONF[0]}" && grep -qx "PercentageAction=2" "${CONF[0]}" && grep -qx "UsePercentageForPolicy=true" "${CONF[0]}" && grep -qx "\[BatteryManagement\]" "${CONF[1]}" && grep -qx "BatteryCriticalAction=8" "${CONF[1]}" && grep -qx "BatteryCriticalLevel=3" "${CONF[1]}" && grep -qx "BatteryLowLevel=10" "${CONF[1]}"'
check H7 '[ "$(python3 -c "import json, sys; print(json.load(open(sys.argv[1])))" "${CONF[2]}")" = "{'"'"'RestoreOnStartup'"'"': 1}" ] && { ! command -v xmllint >/dev/null || xmllint --noout "$POL"; } && grep -q "<allow_active>yes</allow_active>" "$POL" && grep -q "<annotate key=\"org.freedesktop.policykit.exec.path\">/usr/libexec/forgeos-outage-root</annotate>" "$POL"'
check H8 'grep -q "^        - nut  " "$ROOT/recipes/common-modules.yml" && grep -q "^        - nut-client  " "$ROOT/recipes/common-modules.yml" && grep -qx "CMDSCRIPT /usr/libexec/forgeos-outage-upssched" <<< "$(bash -c "sed -n \"/upssched.conf/,/^EOF/p\" \"$LX/forgeos-outage-root\"")" && grep -qx "    exec /usr/bin/upsmon -c fsd" "$LX/forgeos-outage-upssched"'
check H9 'head -n 1 "$HELP" | grep -qx "# Power Outage Saver: your work survives a crash or power cut" && grep -q "^words: power cut outage blackout" "$HELP"'
check H10 '(for t in test-outage test-outage-welcome test-outage-damage test-outage-tick test-outage-root test-outage-gui test-outage-dbus test-outage-files test-outage-hooks test-outage-more; do grep -q "bash tests/$t.sh .$" "$CI" || exit 1; done)'

echo
if [ "$failures" -eq 0 ]; then echo "All Power Outage Saver tests H passed."; else echo "$failures Power Outage Saver test(s) failed."; fi
exit "$((failures > 0))"
