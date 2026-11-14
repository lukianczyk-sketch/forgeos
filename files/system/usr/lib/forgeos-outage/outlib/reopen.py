"""Reopen your work: start each app again with the file it had (gio launch reads the app's own menu entry,
so Flatpak apps get their file the right way). Never starts Steam games; never opens a file that is gone.
"""
import os

from . import start, worklist
from .windows import desktop_file


def launch(item):
    """Start one item. True when it started."""
    desk = desktop_file(item.get("app", ""))
    if not desk:
        return False
    f = item.get("file") or ""
    return start(["gio", "launch", desk] + ([f] if f and os.path.isabs(f) and os.path.isfile(f) else []))


def reopen(items, pick=None):
    """Reopen the items (pick = 1-based numbers, None = all). Returns ([names opened], [names not opened])."""
    chosen = [i for n, i in enumerate(items, 1) if pick is None or n in pick]
    with_file = {i.get("app") for i in chosen if i.get("file") and os.path.isfile(i["file"])}
    opened, missed, alone = [], [], set()
    for i in chosen:
        has_file = bool(i.get("file")) and os.path.isfile(i["file"])
        if not has_file and (i.get("app") in with_file or i.get("app") in alone):
            continue  # the app is opening anyway
        if not has_file:
            alone.add(i.get("app"))
        what = i.get("name", "?") + (" (%s)" % os.path.basename(i["file"]) if has_file else "")
        (opened if launch(i) else missed).append(what)
    return opened, missed


def reopen_app(app):
    """Reopen one app with the files it had in the last hour (after it crashed). 0 done, 1 it could not start."""
    seen = worklist.mine().get("seen")
    seen = seen if isinstance(seen, dict) else {}
    low = app.lower()  # a crash names the program ("gimp"); the list keeps KWin's app id ("org.gimp.GIMP")
    app = next((k for k in seen if k.lower() == low), None) or next(
        (k for k in seen if low in k.lower().split(".")), app)
    entry = seen.get(app)
    files = entry.get("files") if isinstance(entry, dict) and isinstance(entry.get("files"), list) else []
    items = [{"app": app, "file": f, "name": app} for f in files if isinstance(f, str)] or [{"app": app, "name": app}]
    opened, _missed = reopen(items)
    return 0 if opened else 1
