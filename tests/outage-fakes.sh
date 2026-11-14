# shellcheck shell=bash
# Fake PC for the Power Outage Saver tests (Job 25). Sourced by tests/test-outage*.sh.
# Pretend open windows (a JSON file stands in for KWin), recent-files lists, menu entries, a battery in a pretend
# /sys, the start-up marker, Undo Button snapshots (the real forgeos-undo reads them) and fake gio, notify-send,
# upsc, kdialog-free tools. Fakes log to $WORK/calls.log.
# shellcheck disable=SC2016,SC2034,SC2120  # fakes single-quoted on purpose; the tests use the variables and arguments
mkdir -p "$WORK/bin" "$WORK/home/Documents" "$WORK/apps" "$WORK/sys/class/power_supply" "$WORK/run" "$WORK/var"
fake() { printf '#!/usr/bin/env bash\necho "%s $*" >> "$WORK/calls.log"\n%s\n' "$1" "$2" > "$WORK/bin/$1"; chmod +x "$WORK/bin/$1"; }
export WORK HOME="$WORK/home" XDG_STATE_HOME="$WORK/state" XDG_DATA_HOME="$WORK/home/.local/share" PATH="$WORK/bin:$PATH"
export TZ=UTC PYTHONDONTWRITEBYTECODE=1 FORGEOS_OUTAGE_LIB="$ROOT/files/system/usr/lib/forgeos-outage"
export FORGEOS_OUTAGE_RUN="$WORK/run" FORGEOS_OUTAGE_VAR="$WORK/var" FORGEOS_OUTAGE_SYS="$WORK/sys"
export FORGEOS_OUTAGE_SHARE="$ROOT/files/system/usr/share/forgeos/outage" FORGEOS_OUTAGE_BOOT_ID="$WORK/boot_id"
export FORGEOS_OUTAGE_APPDIRS="$WORK/apps" FORGEOS_OUTAGE_WINDOWS="$WORK/windows.json" FORGEOS_UNDO_HOME="$WORK"
ENGINE="$ROOT/files/system/usr/bin/forgeos-outage"
GUI="$ROOT/files/system/usr/bin/forgeos-outage-gui"
LX="$ROOT/files/system/usr/libexec"
OU() { python3 -B "$ENGINE" "$@"; }
T=$'\t'
DOCS="$WORK/home/Documents"
LISTS="$WORK/state/forgeos/outage/lists"
# git keeps the scripts without the "run" bit, so they are started through small wrappers.
printf '#!/usr/bin/env bash\nexec python3 -B "%s" "$@"\n' "$ENGINE" > "$WORK/bin/forgeos-outage"
printf '#!/usr/bin/env bash\nexec bash "%s" "$@"\n' "$ROOT/files/system/usr/bin/forgeos-undo" > "$WORK/bin/forgeos-undo"
chmod +x "$WORK/bin/forgeos-outage" "$WORK/bin/forgeos-undo"
export FORGEOS_OUTAGE_ENGINE="$WORK/bin/forgeos-outage" FORGEOS_OUTAGE_SCREENS="$LX/forgeos-outage-screens"
fake gio 'exit 0'
fake notify-send 'exit 0'
fake busctl 'echo "b false"'
fake gamemoded 'exit 1'
fake pgrep 'exit 1'
fake clamscan 'exit 0'
fake upsc '[ -e "$WORK/upsc" ] && cat "$WORK/upsc"'
fake forgeos-outage-gui 'exit 0'
fake systemd-run 'exit 0'
# app ID NAME: a menu entry
app() { printf '[Desktop Entry]\nType=Application\nName=%s\nExec=%s %%F\n' "$2" "$1" > "$WORK/apps/$1.desktop"; }
app org.onlyoffice.desktopeditors ONLYOFFICE; app org.kde.kate Kate; app org.gimp.GIMP GIMP; app com.brave.Browser Brave
app org.kde.kdenlive Kdenlive
# wins "CAPTION|APP|CLASS" ...: the open windows KWin would report
wins() {
  python3 -c 'import json, sys; json.dump([dict(zip(("caption", "app", "cls"), a.split("|"))) for a in sys.argv[2:]], open(sys.argv[1], "w"))' "$WORK/windows.json" "$@"
}
# recent FILE...: the desktop's recent-files list (newest last)
recent() {
  local f i=0
  mkdir -p "$XDG_DATA_HOME"
  { echo '<?xml version="1.0" encoding="UTF-8"?>'; echo '<xbel version="1.0">'
    for f in "$@"; do i=$((i + 1)); printf '<bookmark href="file://%s" added="2026-11-13T10:%02d:00Z" modified="2026-11-13T10:%02d:00Z" visited="2026-11-13T10:%02d:00Z"/>\n' "$f" "$i" "$i" "$i"; done
    echo '</xbel>'; } > "$XDG_DATA_HOME/recently-used.xbel"
}
# battery PERCENT Charging|Discharging (or "none")
battery() {
  rm -rf "$WORK/sys/class/power_supply"/*
  [ "$1" = none ] && return 0
  mkdir -p "$WORK/sys/class/power_supply/BAT0" "$WORK/sys/class/power_supply/hidpp_battery_0"
  echo Battery > "$WORK/sys/class/power_supply/BAT0/type"; echo "$1" > "$WORK/sys/class/power_supply/BAT0/capacity"
  echo "$2" > "$WORK/sys/class/power_supply/BAT0/status"; echo System > "$WORK/sys/class/power_supply/BAT0/scope"
  echo Battery > "$WORK/sys/class/power_supply/hidpp_battery_0/type"; echo Device > "$WORK/sys/class/power_supply/hidpp_battery_0/scope"
  echo 50 > "$WORK/sys/class/power_supply/hidpp_battery_0/capacity"
}
boot() { echo "$1" > "$WORK/boot_id"; }
lastboot() { echo "$1 ${2:-boot-one}" > "$WORK/run/last-boot"; }  # how the PC went off last time, and that start-up
# snap N "YYYY-MM-DD HH:MM:SS" FILE-IN-HOME CONTENT: an Undo Button snapshot holding a copy of the file
snap() {
  mkdir -p "$WORK/.snapshots/$1/snapshot/home/$(dirname "$3")"
  printf '<?xml version="1.0"?>\n<snapshot>\n  <num>%s</num>\n  <date>%s</date>\n  <description>timeline</description>\n  <cleanup>timeline</cleanup>\n</snapshot>\n' "$1" "$2" > "$WORK/.snapshots/$1/info.xml"
  printf '%s' "$4" > "$WORK/.snapshots/$1/snapshot/home/$3"
}
mkzip() { python3 -c 'import sys, zipfile; z = zipfile.ZipFile(sys.argv[1], "w"); z.writestr("word/document.xml", "<w>hello</w>"); z.close()' "$1"; }
fresh() {
  rm -rf "$WORK/state" "$WORK/calls.log" "${WORK:?}/run"/* "${WORK:?}/var"/* "$WORK/.snapshots" "$WORK/sys/bus" "$XDG_DATA_HOME" "$WORK/upsc" "${DOCS:?}"/*
  boot boot-two; wins; recent; battery none
}
