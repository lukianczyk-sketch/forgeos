"""Status (for the window, PC Report Card) and the plain-words report (for Forge Helper)."""
import os
import re

from . import RUN, VAR, now, read, setting, when
from . import power, welcome, worklist


def unexpected_30():
    times = [float(x) for x in read(os.path.join(VAR, "unexpected.log")).split() if re.fullmatch(r"\d+(\.\d+)?", x)]
    return sum(1 for t in times if now() - t < 30 * 86400)


def status():
    last = (read(os.path.join(RUN, "last-boot")).split() or ["-"])[0]
    saved = worklist.saved()
    ups = "ready" if power.ups_ready() else ("found" if power.ups_found() else "none")
    print("SAVER\t%s\nNUDGE\t%s\nSNAPS\t%s\nUPS\t%s\t%s\nLAST\t%s\nCOUNT30\t%d\nLIST\t%s" % (
        setting("saver"), setting("nudge"), "off" if os.path.exists(os.path.join(VAR, "snaps-off")) else "on",
        ups, power.ups_found() or "-", last, unexpected_30(), when(saved[0][1]["time"]) if saved else "-"))
    return 0


def report():
    """Plain words for Forge Helper: did I lose anything?"""
    c = welcome.card(force=True)
    if setting("saver") == "off":
        print("Power Outage Saver is off, so ForgeOS is not writing down your open work. Turn it on in Power Outage Saver.")
    if not c:
        n = unexpected_30()
        print("Nothing was lost: the PC was shut down properly last time." + (
            " (It went off the wrong way %d time%s in the last 30 days.)" % (n, "" if n == 1 else "s") if n else ""))
        return 1
    print(c["say"])
    if c["items"]:
        print("Open then: " + ", ".join(i.get("name", "?") + (" (%s)" % os.path.basename(i["file"]) if i.get("file") else "")
                                         for i in c["items"][:8]) + ". Open Power Outage Saver to reopen them.")
    for _app, _f, text in c["recovered"]:
        print(text)
    for p, _w, copy in c["damaged"]:
        print("%s was damaged by the power cut. %s" % (os.path.basename(p), "A good copy from %s can be put back." % copy
                                                       if copy != "-" else "No good copy was found."))
    return 0
