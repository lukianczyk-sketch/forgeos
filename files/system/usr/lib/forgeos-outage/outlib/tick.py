"""The every-minute tick (forgeos-outage-tick.timer): write the work list every 2 minutes, warn when the
battery or the battery backup is running out, and the gentle "you haven't saved" nudge.

It never presses Save, never closes anything, and stays quiet during games and full-screen videos (except the
"save now, the PC is about to shut down" warnings).
"""
import re

from . import LIST_EVERY, SEEN, boot_id, game_on, load_json, notify, now, save_json, setting, start
from . import power, windows, worklist

DIRTY_FOR = 20 * 60    # unsaved this long = one nudge
NUDGE_GAP = 30 * 60    # at most one nudge per app per 30 minutes
GRACE = 10 * 60        # a window out of sight keeps its unsaved time this long


def key_words(caption):
    """The title without the *, sizes and (details) that change while you work (GIMP's layers, size)."""
    text = re.sub(r"\([^)]*\)|\d+\s*[x×]\s*\d+|\*", " ", caption)
    return " ".join(text.split())[:60]


def unsaved_names(found):
    names = []
    for w in found or []:
        n = windows.app_name(w["app"])
        if windows.unsaved(w["caption"]) and n not in names:
            names.append(n)
    return names


def battery_notes(seen, found):
    """Laptop: a note at 10%, "save now" at 5% (the PC shuts down by itself at 3%). Returns True = write list now."""
    pct, on_batt = power.battery()
    if pct is None or not on_batt:
        seen["b10"] = seen["b5"] = False
        return False
    if pct <= 5 and not seen.get("b5"):
        seen["b5"] = seen["b10"] = True
        left = unsaved_names(found)
        notify("Save your files now. The battery is at %d%% and the PC will shut down safely at 3%%.%s" % (
            pct, (" Not saved yet: " + ", ".join(left[:4]) + ".") if left else ""), True)
        return True
    if pct <= 10 and not seen.get("b10"):
        seen["b10"] = True
        notify("Battery low (%d%%). Plug in soon. Your work list is saved." % pct)
        return True
    return pct <= 10


def ups_notes(seen):
    """Battery backup: tell when the power goes out and when it comes back. Returns True = write list now."""
    was, got = seen.get("ups"), power.ups()
    seen["upsmiss"] = 0 if got else seen.get("upsmiss", 0) + 1
    state = got or (was if power.ups_ready() and seen["upsmiss"] <= 3 else None)  # up to 3 failed readings keep it
    seen["ups"] = state
    if state in ("OB", "LB") and was not in ("OB", "LB"):
        notify("The power is out. The PC is running on the battery backup. Save your work now: after 5 minutes"
               " (or sooner if the backup runs low) ForgeOS saves your work list and shuts down safely.", True)
    elif state == "OL" and was in ("OB", "LB"):
        notify("The power is back. Your PC stays on.")
    return state in ("OB", "LB")


def nudge(seen, found):
    """One quiet note when an app has had unsaved changes for 20 minutes. A window out of sight for a while (another
    tab) keeps its time for 10 minutes; a tick where KWin did not answer changes nothing."""
    if found is None:
        return
    dirty, nudged, t = seen.get("dirty", {}), seen.get("nudged", {}), now()
    old = {k: v for k, v in dirty.items() if isinstance(v, list) and len(v) == 2}
    still, shown = {}, set()
    for w in found:
        key = w["app"] + "|" + key_words(w["caption"])
        shown.add(key)  # on screen: saved (no *) ends its time at once; only windows out of sight keep it
        if windows.unsaved(w["caption"]):
            still[key] = [old.get(key, [t])[0], t]
    still.update({k: v for k, v in old.items() if k not in shown and t - v[1] < GRACE})
    seen["dirty"] = still
    if setting("nudge") == "off":
        return
    for key, (since, last) in sorted(still.items(), key=lambda x: x[1][0]):
        if last != t:
            continue
        app = key.split("|")[0]
        if t - since >= DIRTY_FOR and t - nudged.get(app, 0) >= NUDGE_GAP and not game_on():
            name = windows.app_name(app)
            notify("%s has unsaved changes (%d minutes). Save now so a power cut can't take them." % (
                name, (t - since) // 60))
            nudged[app] = t
            break
    seen["nudged"] = {a: v for a, v in nudged.items() if t - v < 86400}


def tick():
    """One tick. Returns 0."""
    if setting("saver") == "off":
        return 0
    seen = load_json(SEEN)
    found = windows.windows()
    hurry = battery_notes(seen, found)
    hurry = ups_notes(seen) or hurry
    gap = now() - seen.get("written", 0)
    if found is not None and (hurry or gap >= LIST_EVERY or gap < 0 or seen.get("boot") != boot_id()):
        if worklist.write(found) is not None:
            seen["written"], seen["boot"] = now(), boot_id()
    nudge(seen, found)
    maker = power.ups_found()
    if maker and not power.ups_ready() and seen.get("ups_asked") != maker and not game_on():
        # asked once: "A battery backup was found. Use it to protect your work?" (in its own unit: this tick's
        # service ends in a moment and would take the window with it)
        if start(["systemd-run", "--user", "--collect", "--quiet", "forgeos-outage-gui", "--ups"]):
            seen["ups_asked"] = maker
    save_json(SEEN, seen)
    return 0
