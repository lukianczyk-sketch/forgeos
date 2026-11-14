"""Damaged-file check: a power cut in the middle of a save can leave a file empty or broken.

Tested: empty files, Word/Excel/PowerPoint and OpenDocument files (they are zip files), PNG, JPEG, PDF, GIMP
and Kdenlive files. A damaged file is never deleted: it is renamed "NAME (damaged).ext" and the last good copy
comes back from the Undo Button snapshots (forgeos-undo restore, which never overwrites anything).
"""
import mmap
import os
import zipfile
import xml.etree.ElementTree as ET

from . import ENV, run

ZIPS = (".docx", ".xlsx", ".pptx", ".odt", ".ods", ".odp", ".odg", ".docm", ".xlsm")
UNDO_HOME = ENV("FORGEOS_UNDO_HOME") or "/var/home"


def head_tail(path, n=2048):
    with open(path, "rb") as f:
        first = f.read(16)
        f.seek(max(0, os.path.getsize(path) - n))
        return first, f.read(n)


def broken(path):
    """Why the file looks damaged ("empty" / "broken"), or "" when it looks fine (or cannot be tested)."""
    try:
        if os.path.getsize(path) == 0:
            return "empty"
        first, last = head_tail(path)
    except OSError:
        return ""  # cannot be read: not tested
    ext = os.path.splitext(path)[1].lower()
    try:
        if first.startswith(b"\xd0\xcf\x11\xe0"):
            return ""  # a password-protected Office file is not a zip file: not tested
        if ext in ZIPS:
            with zipfile.ZipFile(path) as z:
                return "broken" if z.testzip() is not None else ""
        if ext == ".png":
            return "" if first.startswith(b"\x89PNG") and b"IEND" in last else "broken"
        if ext in (".jpg", ".jpeg"):
            return "" if first.startswith(b"\xff\xd8") and (b"\xff\xd9" in last or motion(path)) else "broken"
        if ext == ".pdf":
            return "" if first.startswith(b"%PDF") and b"%%EOF" in last else "broken"
        if ext == ".xcf":
            return "" if first.startswith(b"gimp xcf") else "broken"
        if ext == ".kdenlive":
            ET.parse(path)
        return ""
    except Exception:  # noqa: BLE001 - zlib errors, encrypted or unknown zip entries, odd seeks: all "broken"
        return "broken"


def motion(path):
    """A motion photo: the picture ends (FF D9) and a video (ftyp) follows it, or Samsung's SEFT trailer ends it."""
    with open(path, "rb") as f, mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ) as m:
        end = m.find(b"\xff\xd9\x00\x00\x00")
        return m[-4:] == b"SEFT" or (end > 0 and m.find(b"ftyp", end, end + 64) > 0)


def check(items, since):
    """[(path, why)] for the list's files changed since `since` that look damaged (empty = only if a copy had more)."""
    out, done = [], set()
    for i in items:
        f = i.get("file") or ""
        if not f or f in done:
            continue
        done.add(f)
        try:
            changed = os.path.getmtime(f) >= since
        except OSError:
            continue
        why = broken(f) if changed else ""
        if why == "empty" and not good_copy(f):
            why = ""  # an empty file with no fuller copy was probably meant to be empty
        if why:
            out.append((f, why))
    return out


def good_copy(path):
    """(snapshot number, date) of the newest Undo Button copy of `path` that is not damaged, or None."""
    code, out = run(["forgeos-undo", "versions", path], 60)
    rel = os.path.relpath(os.path.realpath(path), os.path.realpath(UNDO_HOME))
    for line in out.splitlines() if code == 0 and not rel.startswith("..") else []:
        p = line.split("\t")
        if len(p) < 4 or not p[0].isdigit() or p[3] != "file":
            continue
        copy = os.path.join(UNDO_HOME, ".snapshots", p[0], "snapshot", rel)
        if os.path.isfile(copy) and not broken(copy):
            return p[0], p[1]
    return None


def damaged_name(path):
    stem, ext = os.path.splitext(path)
    new, n = "%s (damaged)%s" % (stem, ext), 2
    while os.path.lexists(new):
        new, n = "%s (damaged %d)%s" % (stem, n, ext), n + 1
    return new


def fix(path):
    """Put the last good copy back. (exit code, words): 0 done, 1 no good copy, 3 it did not work."""
    if not os.path.isfile(path) or not broken(path):
        return 1, "%s does not look damaged." % os.path.basename(path)
    got = good_copy(path)
    if not got:
        return 1, ("No good copy of %s was found in the Undo Button. The damaged file is still there." %
                   os.path.basename(path))
    keep = damaged_name(path)
    os.rename(path, keep)
    code, out = run(["forgeos-undo", "restore", got[0], path], 300)
    if code != 0 or not os.path.isfile(path):
        if not os.path.lexists(path):
            os.rename(keep, path)
            return 3, "The copy could not be put back. Nothing was changed."
        return 3, "The copy could not be put back completely. Your damaged file is kept as %s." % os.path.basename(keep)
    return 0, "%s is back as it was at %s. The damaged one is kept as %s." % (
        os.path.basename(path), got[1], os.path.basename(keep))
