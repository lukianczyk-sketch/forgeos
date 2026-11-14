"""Never Bricks: after every restart, check that ForgeOS started properly.

Each check is a small function that returns True (works) or False (broken). A check that takes
longer than CHECK_TIMEOUT seconds counts as broken, so one slow check cannot hang the boot.

If the checks fail, greenboot rolls the system back to the version that worked (Undo Button's
rpm-ostree rollback; your files are not touched). Updates keep coming, so security fixes still arrive.
"""
import json
import os
import time

CHECK_TIMEOUT = 20
STATE_FILE = "/var/lib/forgeos/neverbricks.json"


def run_checks(checks, timeout=CHECK_TIMEOUT, clock=time.monotonic):
    """checks: {name: callable}. Returns {name: True/False}. Exceptions and slow checks count as False."""
    results = {}
    for name, fn in checks.items():
        start = clock()
        try:
            ok = bool(fn()) and (clock() - start) <= timeout
        except Exception:
            ok = False
        results[name] = ok
    return results


def decide(strikes, results):
    """Return (action, strikes). action is 'trusted' or 'rollback'. No automatic hold: updates keep
    coming (security fixes), and every bad version is rolled back the same way."""
    if all(results.values()):
        return "trusted", 0
    return "rollback", strikes + 1


def failed_names(results):
    return sorted(name for name, ok in results.items() if not ok)


def load_state(path=STATE_FILE):
    try:
        with open(path, encoding="utf-8") as f:
            st = json.load(f)
        return st if isinstance(st, dict) else {}
    except (OSError, ValueError):
        return {}


def save_state(st, path=STATE_FILE):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(st, f)
    os.replace(tmp, path)


def card_text(action):
    """Plain-English card text for each outcome."""
    if action == "rollback":
        return ("A ForgeOS update did not start properly, so ForgeOS went back to the last version "
                "that worked. Nothing of yours was touched.")
    return ""
