"""forgeos-outage commands. Exit: 0 done / something to show, 1 nothing found, 3 wrong use."""
import os
import sys

from . import SETTINGS, load_json, now, save_json, when
from . import damage, power, recover, reopen, report, tick, welcome, worklist

ROOT_HELPER = os.environ.get("FORGEOS_OUTAGE_ROOT") or "/usr/libexec/forgeos-outage-root"


def usage():
    print("usage: forgeos-outage status | report | lists | show ID | reopen ID all|N[,N...]\n"
          "       forgeos-outage reopen-app APP | open APP [FILE]\n"
          "       forgeos-outage welcome [--force] | welcome-done | recovered | damaged | fix-damaged FILE\n"
          "       forgeos-outage set saver|nudge on|off | snaps on|off | ups | ups-setup | note | tick", file=sys.stderr)
    return 3


def picks(text, most):
    if text == "all":
        return None
    nums = text.split(",")
    if all(n.isdigit() and 1 <= int(n) <= most for n in nums):
        return {int(n) for n in nums}
    return False


def main(args):
    cmd, rest = (args[0], args[1:]) if args else ("", [])
    if cmd == "tick" and not rest:
        return tick.tick()
    if cmd == "note" and not rest:
        data = worklist.write()
        print("Your work list is written down (%d item%s)." % (len(data["items"]), "" if len(data["items"]) == 1 else "s")
              if data else "The list of open windows could not be read right now.")
        return 0 if data else 1
    if cmd == "status" and not rest:
        return report.status()
    if cmd == "report" and not rest:
        return report.report()
    if cmd == "welcome" and rest in ([], ["--force"]):
        c = welcome.card(force=bool(rest))
        print("\n".join(welcome.lines(c)) if c else "Nothing to bring back.")
        return 0 if c else 1
    if cmd == "welcome-done" and not rest:
        welcome.shown()
        return 0
    if cmd == "lists" and not rest:
        for list_id, d in worklist.saved():
            names = ", ".join(dict.fromkeys(i.get("name", "?") for i in d["items"] if isinstance(i, dict)))
            print("LIST\t%s\t%s\t%d\t%s" % (list_id, when(d["time"]), len(d["items"]), names[:120] or "nothing open"))
        return 0
    if cmd == "show" and len(rest) == 1:
        d = worklist.get(rest[0])
        print("\n".join(welcome.lines({"kind": "-", "id": rest[0], "say": "-", "items": d.get("items", []),
                                       "recovered": [], "damaged": []})[1:]))
        return 0 if d.get("items") else 1
    if cmd == "reopen" and len(rest) == 2:
        items = [i for i in worklist.get(rest[0]).get("items", []) if isinstance(i, dict)]
        pick = picks(rest[1], len(items))
        if not items or pick is False:
            return usage() if pick is False else 1
        opened, missed = reopen.reopen(items, pick)
        print(("Opening: " + ", ".join(opened) + ".") if opened else "Nothing could be opened.")
        if missed:
            print("Could not open (the app is not installed any more): " + ", ".join(missed) + ".")
        return 0 if opened else 1
    if cmd == "reopen-app" and len(rest) == 1:
        return reopen.reopen_app(rest[0])
    if cmd == "open" and len(rest) in (1, 2):
        return 0 if reopen.launch({"app": rest[0], "file": rest[1] if len(rest) == 2 else ""}) else 1
    if cmd in ("recovered", "damaged") and not rest:
        _i, prev = worklist.previous()
        items = [i for i in prev.get("items", []) if isinstance(i, dict)]
        if cmd == "recovered":
            rows = ["RECOVERED\t%s\t%s\t%s" % (a, f or "-", t) for a, f, t in recover.found(prev.get("time", now()) - 86400, items)]
        else:
            rows = ["DAMAGED\t%s\t%s\t%s" % (p, w, (damage.good_copy(p) or ("", "-"))[1])
                    for p, w in damage.check(items, prev.get("time", now()) - 3600)]
        print("\n".join(rows) if rows else "Nothing found.")
        return 0 if rows else 1
    if cmd == "fix-damaged" and len(rest) == 1:
        code, text = damage.fix(os.path.abspath(rest[0]))
        print(text)
        return code
    if cmd == "set" and len(rest) == 2 and rest[0] in ("saver", "nudge") and rest[1] in ("on", "off"):
        s = load_json(SETTINGS)
        s[rest[0]] = rest[1]
        save_json(SETTINGS, s)
        print("%s is %s." % ("Power Outage Saver" if rest[0] == "saver" else "The unsaved-work reminder", rest[1]))
        return 0
    if cmd == "ups" and not rest:
        state, maker = power.ups(), power.ups_found()
        print("UPS\t%s\t%s\t%s" % ("ready" if power.ups_ready() else ("found" if maker else "none"), maker or "-", state or "-"))
        return 0
    if (cmd == "ups-setup" and not rest) or (cmd == "snaps" and rest in (["on"], ["off"])):
        os.execvp("pkexec", ["pkexec", ROOT_HELPER, cmd] + rest)
    return usage()
