"""The laptop battery and the battery backup (UPS): how full, and whether the PC is running on them.

Battery: /sys/class/power_supply (the PC's own battery, not a mouse or phone). Battery backup: NUT's upsc,
once ForgeOS has set it up (forgeos-outage-root ups-setup leaves VAR/ups-ready). A backup that is plugged in
but not set up yet is spotted by its USB maker id.
"""
import glob
import os

from . import SYS, VAR, read, run

# USB maker ids of battery backups that NUT's usbhid-ups driver runs: APC, CyberPower, Eaton/MGE, Tripp Lite,
# Powercom, Liebert/Vertiv, Phoenixtec. These makers' USB devices are all battery backups.
UPS_MAKERS = {"051d": "APC", "0764": "CyberPower", "0463": "Eaton", "09ae": "Tripp Lite", "0d9f": "Powercom",
              "10af": "Liebert", "06da": "Phoenixtec"}


def battery():
    """(percent, running on it) for the PC's own battery; (None, False) when there is none."""
    for d in sorted(glob.glob(os.path.join(SYS, "class/power_supply/*"))):
        if read(os.path.join(d, "type")).strip() != "Battery" or read(os.path.join(d, "scope")).strip() == "Device":
            continue
        cap = read(os.path.join(d, "capacity")).strip()
        if cap.isdigit():
            return min(int(cap), 100), read(os.path.join(d, "status")).strip() == "Discharging"
    return None, False


def ups_ready():
    return os.path.isfile(os.path.join(VAR, "ups-ready"))


def ups():
    """'OB' on the battery backup, 'LB' on it and nearly empty, 'OL' on mains power; None if not set up."""
    if not ups_ready():
        return None
    code, out = run(["upsc", "forgeos@localhost", "ups.status"], 10)
    words = out.split() if code == 0 else []
    if "OB" in words:
        return "LB" if "LB" in words else "OB"
    return "OL" if "OL" in words else None


def ups_found():
    """The maker of a battery backup plugged in by USB, or ""."""
    for d in sorted(glob.glob(os.path.join(SYS, "bus/usb/devices/*"))):
        maker = read(os.path.join(d, "idVendor")).strip().lower()
        if maker in UPS_MAKERS:
            return UPS_MAKERS[maker]
    return ""
