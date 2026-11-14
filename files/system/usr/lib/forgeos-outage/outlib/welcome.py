"""The Welcome-back card: shown once after the PC went off the wrong way (power cut or crash), or after
ForgeOS shut it down safely because the battery or the battery backup ran out.

How it knows: forgeos-outage-mark (root) writes a marker at every normal shutdown and says at start-up
whether it was there, and which start-up came before (RUN/last-boot = "clean|unexpected|first BOOT-ID"). The
work list from that start-up says whether the PC was running on an almost empty battery or the battery backup.
"""
import os

from . import RUN, SHOWN, boot_id, now, read, when
from . import damage, recover, worklist

OLDEST = 7 * 86400   # a list older than a week is not offered on the card


def why(prev):
    """'unexpected', 'battery', 'ups' or '' (a normal shutdown, or nothing to say)."""
    last = read(os.path.join(RUN, "last-boot")).split()
    if not last or not prev or now() - prev.get("time", 0) > OLDEST or (len(last) > 1 and last[1] not in ("-", prev.get("boot"))):
        return ""  # an old list, or not the list from the start-up just before this one
    if last[:1] == ["unexpected"]:
        return "unexpected"
    if prev.get("on_battery") and isinstance(prev.get("battery"), int) and prev["battery"] <= 5:
        return "battery"
    if prev.get("ups") in ("OB", "LB"):
        return "ups"
    return ""


def sentence(kind, prev):
    t = "Your work was last written down %s." % when(prev["time"])
    if kind == "battery":
        return "The battery ran low, so the PC shut down safely. " + t
    if kind == "ups":
        return "The power went out, so ForgeOS shut the PC down safely on the battery backup. " + t
    return "The PC went off without shutting down properly (a power cut or a crash). " + t


def card(force=False):
    """The card's facts, or None when there is nothing to show (or it was shown already since start-up)."""
    list_id, prev = worklist.previous()
    kind = why(prev)
    if not kind or (not force and read(SHOWN).strip() == boot_id()):
        return None
    items = [i for i in prev["items"] if isinstance(i, dict) and i.get("app")]
    since = prev["time"] - 86400
    found = recover.found(since, items)
    bad = [(p, w, (damage.good_copy(p) or ("", "-"))[1]) for p, w in damage.check(items, prev["time"] - 3600)]
    if not items and not found and not bad:
        return None
    return {"id": list_id, "kind": kind, "say": sentence(kind, prev), "items": items, "recovered": found, "damaged": bad}


def shown():
    os.makedirs(os.path.dirname(SHOWN), exist_ok=True)
    with open(SHOWN, "w", encoding="utf-8") as f:
        f.write(boot_id() + "\n")


def lines(c):
    """The card as TAB lines for the window (and plain words for Forge Helper, see cli.report)."""
    out = ["WHY\t%s\t%s\t%s" % (c["kind"], c["id"], c["say"])]
    for n, i in enumerate(c["items"], 1):
        out.append("ITEM\t%d\t%s\t%s\t%s\t%d" % (n, i["app"], i.get("name", i["app"]), i.get("file") or "-",
                                                  1 if i.get("unsaved") else 0))
    for app, f, text in c["recovered"]:
        out.append("RECOVERED\t%s\t%s\t%s" % (app, f or "-", text))
    for p, w, copy in c["damaged"]:
        out.append("DAMAGED\t%s\t%s\t%s" % (p, w, copy))
    return out
