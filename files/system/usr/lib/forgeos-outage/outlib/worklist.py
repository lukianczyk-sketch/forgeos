"""The "Reopen my work" lists: which apps and files are open, written down every 2 minutes.

One list per start-up of the PC (LISTS/<boot id>.json, the newest 7 kept). Each list: when it was written,
the battery and battery backup, and the items {app, name, file, unsaved}. Names and paths only.
"""
import glob
import os

from . import KEEP_LISTS, LISTS, boot_id, load_json, now, save_json
from . import power, recent, windows

MOST_ITEMS = 30


def items(found=None):
    """What is open now: one item per window (the same app with no file only once). None = KWin did not answer."""
    found = windows.windows() if found is None else found
    if found is None:
        return None
    rec = recent.files() if found else []
    out, apps_alone = [], set()
    for w in found:
        path = recent.match(w["caption"], rec)
        if not path and w["app"] in apps_alone:
            continue
        if not path:
            apps_alone.add(w["app"])
        out.append({"app": w["app"], "name": windows.app_name(w["app"]), "file": path,
                    "unsaved": windows.unsaved(w["caption"])})
    return out[:MOST_ITEMS]


def write(found=None):
    """Write this start-up's list now. Returns it (None when KWin did not answer: the last list is kept)."""
    got = items(found)
    if got is None:
        return None
    pct, on_batt = power.battery()
    data = {"boot": boot_id(), "time": now(), "battery": pct, "on_battery": on_batt, "ups": power.ups(), "items": got}
    path = os.path.join(LISTS, data["boot"] + ".json")
    data["seen"] = seen(load_json(path).get("seen"), got)
    save_json(path, data)
    tidy()
    return data


def seen(old, got):
    """Each app's files in the last hour of this start-up, so an app that just crashed can come back with them."""
    out = {a: v for a, v in (old if isinstance(old, dict) else {}).items()
           if isinstance(v, dict) and isinstance(v.get("time"), (int, float)) and now() - v["time"] < 3600}
    for i in got:
        files = [i["file"]] if i["file"] else []
        files += [f for f in out.get(i["app"], {}).get("files", []) if f not in files]
        out[i["app"]] = {"time": now(), "files": files[:5]}
    return out


def saved():
    """Every kept list, newest first: [(id, list)]."""
    out = []
    for path in glob.glob(os.path.join(LISTS, "*.json")):
        data = load_json(path)
        if isinstance(data.get("items"), list) and isinstance(data.get("time"), (int, float)):
            out.append((os.path.basename(path)[:-5], data))
    return sorted(out, key=lambda x: -x[1]["time"])


def tidy():
    """Keep the newest 7 lists, and always this start-up's (a wrong clock must not delete it)."""
    me = boot_id()
    for list_id, _data in [x for x in saved() if x[1].get("boot") != me][KEEP_LISTS - 1:]:
        try:
            os.remove(os.path.join(LISTS, list_id + ".json"))
        except OSError:
            pass


def previous():
    """(id, list) from the last time the PC was on (not this start-up), or (None, {})."""
    me = boot_id()
    return next(((i, d) for i, d in saved() if d.get("boot") != me), (None, {}))


def mine():
    """This start-up's list, or {}."""
    return load_json(os.path.join(LISTS, boot_id() + ".json"))


def get(list_id):
    """One list by id ("last" = the previous start-up's list)."""
    if list_id == "last":
        return previous()[1]
    return dict(saved()).get(list_id, {})
