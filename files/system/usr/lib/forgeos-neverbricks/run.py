"""Boot-time entry point: run the real checks, record the result, exit 0 (good) or 1 (rollback).

Greenboot runs this script after every restart (see 50-forgeos-neverbricks.sh). Exit 1 tells
greenboot the new version is bad, so it rolls back. Exit 0 marks the version as trusted.
"""
import subprocess
import sys

import neverbricks as nb

SYSTEMD_OK = ("running", "degraded")  # "degraded" = one unit failed; the desktop still came up


def _cmd_ok(args):
    """True if the command exits 0 with a short timeout. Missing commands count as broken."""
    try:
        return subprocess.run(args, capture_output=True, timeout=nb.CHECK_TIMEOUT, check=False).returncode == 0
    except (OSError, subprocess.SubprocessError):
        return False


def _cmd_out(args):
    try:
        out = subprocess.run(args, capture_output=True, text=True, timeout=nb.CHECK_TIMEOUT, check=False)
        return out.stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return ""


def real_checks():
    return {
        "screen": lambda: _cmd_ok(["systemctl", "--quiet", "is-active", "display-manager.service"]),
        "network": lambda: _cmd_ok(["systemctl", "--quiet", "is-active", "NetworkManager.service"]),
        "services": lambda: _cmd_out(["systemctl", "is-system-running"]) in SYSTEMD_OK,
    }


def main():
    st = nb.load_state()
    results = nb.run_checks(real_checks())
    action, strikes = nb.decide(st.get("strikes", 0), results)
    st.update(strikes=strikes, last_action=action, failed=nb.failed_names(results),
              card=nb.card_text(action))
    nb.save_state(st)
    if action == "trusted":
        return 0
    print("ForgeOS Never Bricks: %s (%s)" % (action, ", ".join(st["failed"])), file=sys.stderr)
    return 1


if __name__ == "__main__":
    sys.exit(main())
