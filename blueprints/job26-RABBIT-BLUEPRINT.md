# Job 26 — Never Bricks (blueprint for Rabbit Team)

Version v0.31.0. Approved design: claude/job26-design.md (Robert approved, 2026-11-14).

## What it does
- After each restart, greenboot runs ForgeOS's check (50-forgeos-neverbricks.sh -> run.py).
- Checks: screen (display-manager), network (NetworkManager), services (systemd running or degraded).
- A failing check makes greenboot roll back to the last working version (rpm-ostree rollback). Files are not touched.
- The rollback card text is saved in /var/lib/forgeos/neverbricks.json for ForgeOS to show.
- Optional "Pause system updates": only when the user turns it on (forgeos-neverbricks-gui, asks for the PC password). It disables uupd.timer, shows a reminder while paused, resume turns it back on.
- No automatic hold: updates keep coming, so security fixes still arrive.

## Files (all new)
- files/system/usr/lib/forgeos-neverbricks/neverbricks.py, run.py, pause.py
- files/system/etc/greenboot/check/required.d/50-forgeos-neverbricks.sh
- files/system/usr/bin/forgeos-neverbricks, forgeos-neverbricks-gui
- files/system/usr/share/applications/forgeos-neverbricks.desktop
- tests/test-neverbricks.py, test-neverbricks-run.py, test-neverbricks-pause.py, test-neverbricks-cli.sh, test-neverbricks.sh
- .github/workflows/tests.yml: one new CI step "Run Never Bricks tests (fakes only)" after the Will It Run? block.

## Rules
- Do not change any other file. Do not add packages to the recipe (greenboot is already in Bazzite).
- Tests use fakes only. No real systemctl, no real reboot.
