# RABBIT BLUEPRINT — Job 25: Power Outage Saver

Owner: Robert (RL Forge Works). Senior engineer / reviewer: Claude. Coder: Rabbit Team (Cline).
Claude already wrote and tested a working prototype (tests A-J pass, plus every other ForgeOS test; two
independent review rounds found 18 + 5 issues, all fixed and tested). Each step prompt gives you the EXACT file
contents. Copy them exactly. Do not research, do not "improve", do not run commands.

## What it does
Your work survives a crash or a power cut. Nothing leaves the PC. Approved by Robert 2026-11-13.
1. **Work list** (forgeos-outage tick, every minute, user timer): a small KWin script (windows.js) sends the open
   windows over D-Bus; titles are matched to the recent-files lists; every 2 minutes the apps and files are written
   down (names only), one list per start-up, the newest 7 kept.
2. **Start-up marker** (root, forgeos-outage-mark.service): a marker at every normal shutdown; at start-up
   /run/forgeos-outage/last-boot = "clean|unexpected|first PREVIOUS-BOOT-ID".
3. **Welcome-back card** (forgeos-outage-gui --welcome at sign-in): after a power cut or crash (or a safe shutdown on
   an empty battery / battery backup): Reopen everything / Let me choose / Not now, copies apps kept (ONLYOFFICE,
   Kdenlive, Kate), damaged files put back from the Undo Button (the damaged one kept as "(damaged)").
4. **Battery**: notes at 10% and 5%; UPower + KDE set to shut down safely at 3% / 2%. **Battery backup (UPS)**:
   asked once; NUT set up through pkexec (forgeos-outage-root), safe shutdown after 5 minutes without power.
5. **Quick snapshots** (root timer, every 15 minutes, only if files changed, our newest 8 kept).
6. **Nudge**: one quiet note after 20 minutes unsaved (never in a game). It never presses Save.
7. **Ties**: Forge Helper (helperlib/outage.py: "did I lose anything?"), PC Report Card Safety, Plain-English
   Errors "Open it again" (forgeos-outage reopen-app).

## Files
- files/system/usr/bin/forgeos-outage, forgeos-outage-gui; usr/libexec/forgeos-outage-screens, -mark, -snap, -root,
  -upssched
- files/system/usr/lib/forgeos-outage/outlib/: __init__ cli damage power recent recover reopen report tick welcome
  windows worklist
- usr/share/forgeos/outage/windows.js, systemd units (system: mark.service, snap.service + .timer; user: tick.service
  + .timer), etc/xdg/autostart/forgeos-outage-welcome.desktop, applications/forgeos-outage.desktop,
  polkit org.forgeos.outage.policy, etc/UPower/UPower.conf.d/60-forgeos-outage.conf, etc/xdg/powerdevilrc,
  etc/brave/policies/recommended/forgeos-outage.json, help/power-outage-saver.md, helperlib/outage.py
- edits: forgeos-setup.sh, common-modules.yml (nut, nut-client), helperlib rules/tools/looks2/actions,
  forgeos-helper-krunner, helper tests more.jsonl, tests/test-helper-ai.sh (G3), reportcard safety.py +
  forgeos-reportcard-gui, errlib fixes.py, tests/errors-fakes.sh, tests/test-errors-fix.sh, tests.yml
- tests: outage-fakes.sh, test-outage.sh (A), -welcome (B), -damage (C), -tick (D), -root (E), -gui (F), -dbus (G),
  -files (H), -hooks (I), -more (J)

## Steps (one Cline task each, every prompt under ~7,300 characters)
1. the forgeos-outage command and library file __init__
2. library file windows
3. library files recent and power
4. library files worklist and reopen
5. library files recover and report
6. library file damage
7. library file tick
8. library file welcome
9. library file cli
10. the window
11. the window's other screens
12. the start-up marker, the quick snapshots and the battery backup timer script
13. the root helper and its polkit rule
14. the KWin script, the systemd units, the sign-in card and the menu entry
15. the battery settings, the Brave setting, the help card and Forge Helper's outage file
16. the pretend PC for the tests
17-25. tests A, B, C, D, E, F, G, J, H
26. edits in setup, the recipe, rules, tools, looks2, actions and more.jsonl
27. edits in KRunner, test-helper-ai.sh, the Report Card, Plain-English Errors and the CI step
28. tests I

## Rules
- Spaces only, no tabs. Every file ends with exactly one newline. Copy every backslash exactly once.
- Run bits (755): bin/forgeos-outage, bin/forgeos-outage-gui, libexec/forgeos-outage-mark, -snap, -root, -upssched
  (Claude sets them).
- Version when done: v0.30.0.
