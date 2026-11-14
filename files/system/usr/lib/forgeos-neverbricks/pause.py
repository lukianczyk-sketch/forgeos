"""'Pause system updates' - only when YOU turn it on. Nothing pauses by itself.

Pausing switches off Bazzite's nightly updater (uupd.timer). Security updates stop too until you
resume, so while paused ForgeOS keeps a reminder on screen.
"""
import subprocess
import time

import neverbricks as nb

UPDATER = "uupd.timer"
REMINDER = ("System updates are PAUSED. Security fixes are not arriving. Resume them as soon as you can.")


def _systemctl(action):
    try:
        return subprocess.run(["systemctl", action, "--now", UPDATER], capture_output=True,
                              timeout=120, check=False).returncode == 0
    except (OSError, subprocess.SubprocessError):
        return False


def pause(path=nb.STATE_FILE, clock=time.time, run=_systemctl):
    """Turn updates off. Returns True if the timer was stopped and the reminder was saved."""
    if not run("disable"):
        return False
    st = nb.load_state(path)
    st.update(paused=True, paused_on=int(clock()), reminder=REMINDER)
    nb.save_state(st, path)
    return True


def resume(path=nb.STATE_FILE, run=_systemctl):
    """Turn updates back on and clear the reminder. Returns True if the timer was started."""
    if not run("enable"):
        return False
    st = nb.load_state(path)
    st.update(paused=False, reminder="")
    nb.save_state(st, path)
    return True


def banner(path=nb.STATE_FILE):
    """The reminder to show while paused, or '' when updates are running."""
    st = nb.load_state(path)
    return st.get("reminder", "") if st.get("paused") else ""
