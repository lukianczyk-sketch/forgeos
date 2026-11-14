"""ForgeOS Power Outage Saver (Job 25): shared paths, settings and small helpers.

Runs as the person at the PC (no password). It writes down which apps and files are open (names and paths
only, never what is inside), finds recovered copies and damaged files after a power cut or crash, and reopens
your work when you say so. Nothing is sent anywhere. Root parts: forgeos-outage-mark, -snap and -root.
"""
import json
import os
import re
import subprocess
import time

ENV = os.environ.get
HOME = os.path.expanduser("~")
STATE = os.path.join(ENV("XDG_STATE_HOME") or os.path.join(HOME, ".local", "state"), "forgeos", "outage")
LISTS = os.path.join(STATE, "lists")
SETTINGS = os.path.join(STATE, "settings.json")
SEEN = os.path.join(STATE, "seen.json")
SHOWN = os.path.join(STATE, "welcome-shown")
RUN = ENV("FORGEOS_OUTAGE_RUN") or "/run/forgeos-outage"
VAR = ENV("FORGEOS_OUTAGE_VAR") or "/var/lib/forgeos/outage"
SYS = ENV("FORGEOS_OUTAGE_SYS") or "/sys"
SHARE = ENV("FORGEOS_OUTAGE_SHARE") or "/usr/share/forgeos/outage"
BOOT_ID = ENV("FORGEOS_OUTAGE_BOOT_ID") or "/proc/sys/kernel/random/boot_id"
DATA = ENV("XDG_DATA_HOME") or os.path.join(HOME, ".local", "share")
APPDIRS = (ENV("FORGEOS_OUTAGE_APPDIRS") or os.path.join(DATA, "flatpak/exports/share/applications") + ":"
           + os.path.join(DATA, "applications") + ":/var/lib/flatpak/exports/share/applications:"
           "/usr/local/share/applications:/usr/share/applications").split(":")
KEEP_LISTS = 7      # work lists kept (one per start-up of the PC)
LIST_EVERY = 110    # seconds between work list writes (the timer ticks every minute)
NAME = "Power Outage Saver"


def now():
    """The clock (FORGEOS_OUTAGE_NOW moves it for the tests)."""
    return float(ENV("FORGEOS_OUTAGE_NOW") or time.time())


def run(cmd, timeout=30):
    """Run a program; return (exit code, output). Missing program or a hang = (127, "")."""
    try:
        p = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL,
                           timeout=timeout, env=dict(os.environ, LC_ALL="C"))
        return p.returncode, p.stdout.decode("utf-8", "replace")
    except (OSError, subprocess.SubprocessError):
        return 127, ""


def start(cmd):
    """Start a program and do not wait for it."""
    try:
        subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL, start_new_session=True)
        return True
    except OSError:
        return False


def read(path, default=""):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read()
    except OSError:
        return default


def clean(text, most=80):
    """One line, no < > tabs or control characters, at most `most` characters."""
    text = re.sub(r"[<>\x00-\x1f\x7f]", " ", str(text))
    return re.sub(r"\s+", " ", text).strip()[:most]


def load_json(path):
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
        return data if isinstance(data, dict) else {}
    except (OSError, ValueError):
        return {}


def save_json(path, data):
    """Write a new file, then swap it in, so a power cut never leaves half a file."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path + ".new", "w", encoding="utf-8") as f:
        json.dump(data, f, indent=1, sort_keys=True)
        f.flush()
        os.fsync(f.fileno())
    os.replace(path + ".new", path)


def setting(name):
    """'on' or 'off' for saver and nudge (both on unless switched off)."""
    return "off" if load_json(SETTINGS).get(name) == "off" else "on"


def boot_id():
    return clean(read(BOOT_ID), 40) or "unknown"


def when(t):
    """A time as people say it: 'at 3:12 PM' today, 'yesterday at 9:05 AM', or 'on Nov 13 at 8:00 PM'."""
    lt, today = time.localtime(t), time.localtime(now())
    clock = time.strftime("%I:%M %p", lt).lstrip("0")
    if lt.tm_yday == today.tm_yday and lt.tm_year == today.tm_year:
        return "at " + clock
    if time.localtime(t + 86400)[:3] == today[:3]:
        return "yesterday at " + clock
    return "on %s at %s" % (time.strftime("%b %d", lt).replace(" 0", " "), clock)


def notify(text, urgent=False):
    """A desktop note (never during a game unless it is urgent)."""
    if not urgent and game_on():
        return False
    cmd = ["notify-send", "-a", NAME, "-i", "document-save"] + (["-u", "critical"] if urgent else []) + [NAME, text]
    return run(cmd, 15)[0] == 0


def game_on():
    """True while a game or a full-screen video is playing (same check as Why Is It Slow?)."""
    code, out = run(["busctl", "--user", "call", "org.freedesktop.PowerManagement.Inhibit",
                     "/org/freedesktop/PowerManagement/Inhibit", "org.freedesktop.PowerManagement.Inhibit",
                     "HasInhibit"], 10)
    if code == 0 and out.strip() == "b true":
        return True
    code, out = run(["gamemoded", "-s"], 10)
    if code == 0 and "is active" in out:
        return True
    return run(["pgrep", "-x", "gamescope"], 10)[0] == 0
