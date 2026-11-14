"""Which file each window has open: the window title matched to the desktop's recent-files lists.

KDE and GTK apps (and Flatpak apps, inside ~/.var/app/<app>/data) write the files they open to
recently-used.xbel. Only the file names and paths are read, never what is in the files.
"""
import calendar
import glob
import os
import re
import time
import xml.etree.ElementTree as ET
from urllib.parse import unquote, urlparse

from . import DATA, HOME

MOST = 3000


def stamp(text):
    try:
        return float(calendar.timegm(time.strptime(text[:19], "%Y-%m-%dT%H:%M:%S")))  # the lists use UTC
    except (ValueError, TypeError):
        return 0.0


def lists():
    return [os.path.join(DATA, "recently-used.xbel")] + sorted(glob.glob(os.path.join(HOME, ".var/app/*/data/recently-used.xbel")))


def files():
    """[(path, when)] newest first: the files in every recent-files list that are still on the PC."""
    seen = {}
    for xbel in lists():
        try:
            root = ET.parse(xbel).getroot()
        except (OSError, ET.ParseError):
            continue
        for b in root.iter("bookmark"):
            url = urlparse(b.get("href", ""))
            if url.scheme != "file":
                continue
            path = unquote(url.path)
            if not os.path.isabs(path) or path.startswith("/run/user/") or "\t" in path or "\n" in path or not os.path.isfile(path):
                continue  # Flatpak's private copies, names that would break the window's lists, files that are gone
            t = max(stamp(b.get("modified", "")), stamp(b.get("visited", "")), stamp(b.get("added", "")))
            if t > seen.get(path, -1):
                seen[path] = t
            if len(seen) >= MOST:
                break
    return sorted(seen.items(), key=lambda x: -x[1])


def match(caption, recent):
    """The file a window has open, from its title ("Budget.xlsx - ONLYOFFICE", "*[photo]-1.0 ... GIMP"), or "".

    The name must stand on its own in the title (so "data.txt" is not "a.txt"); the longest name wins, then the newest."""
    best = ("", 0)
    for path, _t in recent:
        name = os.path.basename(path)
        stem = os.path.splitext(name)[0]
        hit = len(name) >= 3 and re.search(r"(^|[\s\[*(/])" + re.escape(name) + r"($|[\s\])*:,])", caption)
        if hit or (stem and "[%s]" % stem in caption):
            if len(name) > best[1]:
                best = (path, len(name))
    return best[0]
