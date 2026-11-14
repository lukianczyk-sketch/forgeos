"""Recovered copies: unsaved work the apps kept by themselves (found after a power cut or crash).

- OnlyOffice keeps a recovery copy a few seconds after you stop typing (its "recover" folder).
- Kdenlive autosaves the project every minute (its "stalefiles" folder).
- Kate keeps a swap file with unsaved text (.NAME.kate-swp next to the file, or its swap folder).
Each found: (app id, file or "", what to do). Only names and dates are looked at.
"""
import glob
import os

from . import DATA, HOME

OO = "org.onlyoffice.desktopeditors"
KDEN = "org.kde.kdenlive"
KATE = "org.kde.kate"
OO_DIRS = [os.path.join(d, s) for d in (DATA, os.path.join(HOME, ".var/app", OO, "data"))
           for s in ("onlyoffice/desktopeditors/recover", "onlyoffice/desktopeditors/data/recover")]
KDEN_DIRS = [os.path.join(d, "stalefiles/kdenlive") for d in (os.path.join(HOME, ".cache"), DATA, os.path.join(
    HOME, ".var/app", KDEN, "cache"), os.path.join(HOME, ".var/app", KDEN, "data"))]
KATE_DIRS = [os.path.join(DATA, "kate/swap"), os.path.join(HOME, ".var/app", KATE, "data/kate/swap")]


def newer(path, since):
    try:
        return os.path.getmtime(path) >= since
    except OSError:
        return False


def entries(dirs, since):
    return [p for d in dirs for p in sorted(glob.glob(os.path.join(d, "*"))) if newer(p, since)]


def found(since, work_items=()):
    """Recovered copies changed since `since` (seconds). work_items = the list's items (Kate's swap files)."""
    out = []
    oo = entries(OO_DIRS, since)
    if oo:
        out.append((OO, "", "ONLYOFFICE kept %d unsaved document%s. Open ONLYOFFICE and click \"Recover files\" on"
                    " the left, then save %s." % (len(oo), "" if len(oo) == 1 else "s", "it" if len(oo) == 1 else "them")))
    if entries(KDEN_DIRS, since):
        project = next((i["file"] for i in work_items if i.get("app") == KDEN and i.get("file")), "")
        out.append((KDEN, project, "Kdenlive kept an autosave of your video project. Open the project again and"
                    " say Yes when Kdenlive offers the newer copy."))
    kate_files = []
    for i in work_items:
        f = i.get("file") or ""
        swap = os.path.join(os.path.dirname(f), "." + os.path.basename(f) + ".kate-swp")
        if f and newer(swap, since) and f not in [k[1] for k in kate_files]:
            kate_files.append((i["app"] if i.get("app") in (KATE, "org.kde.kwrite") else KATE, f))
    for app, f in kate_files:
        out.append((app, f, "Kate kept unsaved text for %s. Open it in Kate and click \"Recover Data\"."
                    % os.path.basename(f)))
    if not kate_files and entries(KATE_DIRS, since):
        out.append((KATE, "", "Kate kept unsaved text. Open the file again in Kate and click \"Recover Data\"."))
    return out
