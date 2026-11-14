"""Tests for pause.py with fakes (no systemctl is run)."""
import os
import sys
import tempfile

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "files", "system",
                                "usr", "lib", "forgeos-neverbricks"))
import neverbricks as nb  # noqa: E402
import pause  # noqa: E402

FAILS = []


def check(name, cond):
    print(("PASS " if cond else "FAIL ") + name)
    if not cond:
        FAILS.append(name)


calls = []


def ok(action):
    calls.append(action)
    return True


def broken(action):
    calls.append(action)
    return False


with tempfile.TemporaryDirectory() as d:
    p = os.path.join(d, "nb.json")
    check("P1 nothing paused by default", pause.banner(p) == "")
    check("P2 pause stops updater and saves reminder", pause.pause(p, clock=lambda: 100, run=ok)
          and calls[-1] == "disable")
    check("P3 banner shows while paused", "PAUSED" in pause.banner(p))
    check("P4 paused_on time saved", nb.load_state(p).get("paused_on") == 100)
    check("P5 resume starts updater and clears banner", pause.resume(p, run=ok) and calls[-1] == "enable"
          and pause.banner(p) == "")
    check("P6 failed systemctl keeps state unchanged", not pause.pause(p, run=broken)
          and nb.load_state(p).get("paused") is False)
    check("P7 failed resume keeps pause on", pause.pause(p, run=ok) and not pause.resume(p, run=broken)
          and pause.banner(p) != "")
    # paused state must not change the health-check decision
    nb.save_state({"paused": True, "reminder": "x", "strikes": 0}, p)
    check("P8 pause does not hide bad boots", nb.decide(0, {"screen": False}) == ("rollback", 1))

print("FAILED: %d" % len(FAILS) if FAILS else "ALL PASS")
sys.exit(1 if FAILS else 0)
