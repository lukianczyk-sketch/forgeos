# Fix: clamav-freshclam fails on boot (greenboot red)

Found 2026-11-15 on the ForgeOS VM (Predator test). After rebase to ForgeOS 45.20261112, `systemctl --failed` lists:
1. clamav-freshclam.service - exits with status 2, "invalid argument"
2. greenboot-healthcheck.service - red because of (1) and the flatpak unit
3. Flatpak system setup unit - exact unit name still to confirm on the VM (`systemctl --failed` shows it)

## Root cause
The Fedora clamav-freshclam package ships `ExecStart=/usr/bin/freshclam -d --foreground=true`.
`--foreground` is a plain flag and takes no value, so `=true` is an invalid argument.

## Change (image, not the VM)
Add a systemd drop-in in files/system (copied into the image, same as the other system units):

File: files/system/usr/lib/systemd/system/clamav-freshclam.service.d/override.conf
Content:
[Service]
ExecStart=
ExecStart=/usr/bin/freshclam -d --foreground

Note: the empty `ExecStart=` line is required to clear the packaged value before setting the new one.

## Checks
- Build passes (bluebuild) and the image contains the drop-in.
- On a booted image: `systemctl status clamav-freshclam` is active (running).
- Flatpak unit: check its journal on the VM before changing anything; only fix it if it fails on its own.
- greenboot-healthcheck is green after a reboot.

## Not in scope
- No change to clamd, Always-On Guard or any other unit.
