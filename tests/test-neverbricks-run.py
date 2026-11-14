"""Tests for run.py with fakes: real checks are built from injected command results."""
import os
import sys
import tempfile

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "files", "system",
                                "usr", "lib", "forgeos-neverbricks"))
import neverbricks as nb  # noqa: E402
import run  # noqa: E402

FAILS = []


def check(name, cond):
    print(("PASS " if cond else "FAIL ") + name)
    if not cond:
        FAILS.append(name)


fake = {"out": "running", "rc": 0}


class R:
    def __init__(self, rc, out):
        self.returncode, self.stdout = rc, out


def fake_run(args, **kw):
    if "is-system-running" in args:
        return R(0, fake["out"] + "\n")
    return R(fake["rc"], "")


def missing(args, **kw):
    raise FileNotFoundError(args[0])


run.subprocess.run = fake_run
fake.update(out="running", rc=0)
r = nb.run_checks(run.real_checks())
check("R1 all good", all(r.values()) and set(r) == {"screen", "network", "services"})
fake.update(out="degraded", rc=0)
check("R2 degraded still counts as booted", nb.run_checks(run.real_checks())["services"])
fake.update(out="maintenance", rc=0)
check("R3 maintenance is broken", not nb.run_checks(run.real_checks())["services"])
fake.update(out="running", rc=3)
r = nb.run_checks(run.real_checks())
check("R4 failing unit is broken", r["screen"] is False and r["network"] is False)
run.subprocess.run = missing
check("R5 missing systemctl is broken",
      nb.run_checks(run.real_checks()) == {"screen": False, "network": False, "services": False})

with tempfile.TemporaryDirectory() as d:
    p = os.path.join(d, "nb.json")
    orig_load, orig_save = nb.load_state, nb.save_state
    nb.load_state = lambda path=p: orig_load(p)
    nb.save_state = lambda st, path=p: orig_save(st, p)
    run.subprocess.run = fake_run
    fake.update(out="running", rc=0)
    check("R6 good boot exits 0", run.main() == 0)
    fake.update(rc=3)
    check("R7 first bad boot exits 1 (rollback)", run.main() == 1)
    check("R8 strikes recorded", orig_load(p).get("last_action") == "rollback")
    check("R9 second bad boot rolls back again", run.main() == 1 and orig_load(p).get("last_action") == "rollback")
    fake.update(rc=0)
    check("R10 good boot clears strikes", run.main() == 0 and orig_load(p).get("strikes") == 0)
    nb.load_state, nb.save_state = orig_load, orig_save


# R11: the card text is stored for the ForgeOS notice to show (empty when trusted)
with tempfile.TemporaryDirectory() as d:
    p = os.path.join(d, "nb.json")
    orig_load, orig_save = nb.load_state, nb.save_state
    nb.load_state = lambda path=p: orig_load(p)
    nb.save_state = lambda st, path=p: orig_save(st, p)
    run.subprocess.run = fake_run
    fake.update(rc=3)
    run.main()
    check("R11 rollback card stored", "went back to the last version" in orig_load(p).get("card", ""))
    fake.update(rc=0)
    run.main()
    check("R12 trusted clears card", orig_load(p).get("card") == "")
    nb.load_state, nb.save_state = orig_load, orig_save
print("FAILED: %d" % len(FAILS) if FAILS else "ALL PASS")
sys.exit(1 if FAILS else 0)
