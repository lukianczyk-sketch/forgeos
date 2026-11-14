"""Power Outage Saver (Job 25) in Forge Helper: the quick rule and the look.

Kept here because rules.py and tools.py are full. The look only reads (forgeos-outage report); reopening and
putting back a damaged file are done in the Power Outage Saver window, which asks first.
"""
from . import run
from .tools import plain, win

# The quick rule: right after Ransomware Tripwire, before Clean Sweep, Undo and Find ("I lost my work in the
# power cut" is about the power cut, not a lost file). Scam texts "from UPS" never match (only a battery UPS), and
# anything about a deleted file stays with the Undo Button.
OUT = ("lost_work", r"^(?!.*\b(deleted?|trash|recycle|removed?)\b).*(power (cut|outage|failure|loss|went (out|off)|blinked|flickered)|lost power|\bblack ?out\b|"
                    r"\bbrown ?out\b|battery backup|power outage saver|\bups\b.{0,20}\b(battery|backup|power supply|set ?up)\b|"
                    r"\b(set ?up|plug(ged)? in) (my |a |the )?ups\b|did i lose (anything|my (work|files?|documents?|changes))|"
                    r"\breopen (my work|all my|everything|my apps|my programs|what i had)|"
                    r"\b(lost|lose) (all )?(of )?my (unsaved )?(work|changes)\b|\bunsaved (work|changes)\b|"
                    r"\b(crash|crashed|froze|shut off|turned off)\b.{0,40}\b(lost|get back|bring back)\b.{0,20}\b(work|document|file))")


def lost_work(_arg):
    """Power Outage Saver (Job 25): did I lose anything after a crash or power cut, and what can come back."""
    code, out = run(["forgeos-outage", "report"], 120)
    text = plain(out) if code in (0, 1) else "Power Outage Saver could not look right now."
    return text, win("outage", "Open Power Outage Saver"), -1
