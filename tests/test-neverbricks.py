"""Never Bricks tests (fakes only, no real system calls). Run with: python3 -I tests/test-neverbricks.py"""
import os
import sys
import tempfile

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "files", "system",
                                "usr", "lib", "forgeos-neverbricks"))
import neverbricks as nb  # noqa: E402

FAILS = []


def check(name, cond):
    print(("PASS " if cond else "FAIL ") + name)
    if not cond:
        FAILS.append(name)


ok_checks = {"screen": lambda: True, "network": lambda: True, "services": lambda: True}
bad_checks = {"screen": lambda: True, "network": lambda: False, "services": lambda: True}

# A. all checks pass -> trusted, strikes reset
r = nb.run_checks(ok_checks)
check("A all pass", r == {"screen": True, "network": True, "services": True})
check("A trusted and strikes 0", nb.decide(1, r) == ("trusted", 0))

# B. one failure -> rollback, strikes 1
r = nb.run_checks(bad_checks)
check("B one failure", nb.failed_names(r) == ["network"])
check("B rollback first time", nb.decide(0, r) == ("rollback", 1))

# C. second failure in a row -> still rollback (no automatic hold)
check("C rollback on second failure", nb.decide(1, r) == ("rollback", 2))

# D. a check that raises counts as broken, and never stops the others
boom = dict(ok_checks)
boom["network"] = lambda: 1 / 0
r = nb.run_checks(boom)
check("D exception counts as broken", r["network"] is False and r["screen"] is True)

# E. slow check counts as broken (fake clock jumps 25 s)
ticks = iter([0, 25, 0, 0, 0, 0])
slow = {"screen": lambda: True}
r = nb.run_checks(slow, timeout=20, clock=lambda: next(ticks))
check("E slow check counts as broken", r == {"screen": False})

# F. state round trip + missing/corrupt file gives empty state
with tempfile.TemporaryDirectory() as d:
    p = os.path.join(d, "sub", "nb.json")
    check("F missing file is empty", nb.load_state(p) == {})
    nb.save_state({"strikes": 1}, p)
    check("F round trip", nb.load_state(p) == {"strikes": 1})
    with open(p, "w") as f:
        f.write("not json")
    check("F corrupt file is empty", nb.load_state(p) == {})

# G. plain-English card text
check("G rollback card", "went back to the last version" in nb.card_text("rollback"))
check("G hold card removed", nb.card_text("hold") == "")
check("G trusted has no card", nb.card_text("trusted") == "")

print("FAILED: %d" % len(FAILS) if FAILS else "ALL PASS")
sys.exit(1 if FAILS else 0)
