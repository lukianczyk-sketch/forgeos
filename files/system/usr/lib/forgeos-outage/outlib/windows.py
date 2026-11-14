"""The open windows, from KWin: our small KWin script (windows.js) sends the list to us over D-Bus.

Each window: {"caption": title, "app": menu entry id, "cls": window class}. FORGEOS_OUTAGE_WINDOWS (a JSON
file) stands in for KWin in the tests. Only titles and app ids are read, never what is in a window.
"""
import json
import os
import re

from . import APPDIRS, ENV, SHARE, clean, read, run

BUS = "org.forgeos.Outage"
PATH = "/org/forgeos/Outage"
SCRIPT = "forgeos-outage-windows"
KWIN = ["busctl", "--user", "call", "org.kde.KWin", "/Scripting", "org.kde.kwin.Scripting"]
SKIP = re.compile(r"^(forgeos-|steam_app_|org\.kde\.(plasmashell|krunner|polkit|kwin|ksmserver|kded|drkonqi))|"
                  r"^(steam|com\.valvesoftware\.Steam)$")


def from_kwin(wait=3.0):
    """Ask KWin for the window list. None when KWin, D-Bus or python3-dbus did not answer."""
    try:
        import dbus
        import dbus.mainloop.glib
        import dbus.service
        from gi.repository import GLib
    except ImportError:
        return None
    got = []
    loop = GLib.MainLoop()

    class Listener(dbus.service.Object):
        @dbus.service.method(BUS, in_signature="s")
        def Windows(self, data):  # noqa: N802 - the D-Bus method name
            got.append(str(data))
            GLib.timeout_add(50, loop.quit)  # quit just after the reply has gone back

    try:
        dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
        bus = dbus.SessionBus()
        name = dbus.service.BusName(BUS, bus, do_not_queue=True)  # one at a time
        obj = Listener(bus, PATH)
    except dbus.exceptions.DBusException:
        return None
    run(KWIN + ["unloadScript", "s", SCRIPT], 10)
    if run(KWIN + ["loadScript", "ss", os.path.join(SHARE, "windows.js"), SCRIPT], 10)[0] == 0 \
            and run(KWIN + ["start"], 10)[0] == 0:
        GLib.timeout_add(int(wait * 1000), loop.quit)
        loop.run()
    run(KWIN + ["unloadScript", "s", SCRIPT], 10)
    bus.flush()
    obj.remove_from_connection()
    del name
    return parse(got[0]) if got else None


def parse(text):
    try:
        data = json.loads(text)
    except ValueError:
        return []
    out = []
    for w in data if isinstance(data, list) else []:
        if isinstance(w, dict) and isinstance(w.get("caption"), str):
            out.append({"caption": clean(w["caption"], 200), "app": clean(w.get("app") or "", 120),
                        "cls": clean(w.get("cls") or "", 120)})
    return out[:60]


def windows():
    """The open windows people work in (not the desktop, ForgeOS's own windows or Steam games); None = no answer."""
    fake = ENV("FORGEOS_OUTAGE_WINDOWS")
    found = (parse(read(fake)) if os.path.isfile(fake) else None) if fake else from_kwin()
    if found is None:
        return None
    for w in found:
        if not w["app"] and w["cls"]:
            w["app"] = by_class(w["cls"])  # XWayland apps (Electron, Wine...) often send no app id
    return [w for w in found if w["app"] and not SKIP.search(w["app"]) and not w["cls"].startswith("steam_app_")]


def by_class(cls):
    """The menu entry id for a window class: StartupWMClass=cls, or a menu entry named cls, or ""."""
    low = cls.lower()
    for d in APPDIRS:
        try:
            names = sorted(os.listdir(d))
        except OSError:
            continue
        for n in names:
            if n.endswith(".desktop") and (n[:-8].lower() == low or n[:-8].lower().endswith("." + low)):
                return n[:-8]
        for n in names:
            if n.endswith(".desktop") and re.search(r"^StartupWMClass=%s\s*$" % re.escape(cls), read(os.path.join(d, n)), re.M | re.I):
                return n[:-8]
    return ""


def unsaved(caption):
    """True when the title shows unsaved changes: KDE apps and GIMP put a * in it."""
    c = caption.strip()
    return c.startswith("*") or " * " in c or c.endswith(" *") or bool(re.search(r"[\[(]modified[\])]", c, re.I))


def desktop_file(app):
    """The menu entry file for an app id, or ""."""
    if not re.fullmatch(r"[A-Za-z0-9._-]{1,120}", app or ""):
        return ""
    for d in APPDIRS:
        path = os.path.join(d, app + ".desktop")
        if os.path.isfile(path):
            return path
    return ""


def app_name(app):
    """The app's menu name (Name= in its menu entry), or its id."""
    m = re.search(r"^Name=(.+)$", read(desktop_file(app)), re.M)
    return clean(m.group(1), 60) if m else clean(app.rsplit(".", 1)[-1] or app, 60)
