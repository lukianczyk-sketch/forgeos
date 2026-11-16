# Fix 2: ForgeOS boot splash (Plymouth)

Goal: replace the Bazzite boot screen with the RL Forge Works logo centered on black.

Files (all in the image, under files/system):
- usr/share/plymouth/themes/forgeos/forgeos.plymouth - theme entry, script module
- usr/share/plymouth/themes/forgeos/forgeos.script - black background, logo centered
- usr/share/plymouth/themes/forgeos/splash-logo.png - the logo (1200x630, already in the repo)
- etc/plymouth/plymouthd.conf - makes forgeos the default theme

Checks before push:
- Logo is inside the theme folder, so Image("splash-logo.png") resolves.
- The initramfs carries the theme. Confirm the build regenerates the initramfs (or the image includes the plymouth theme in the initrd) before relying on it.
- Test: after rebuild and reboot, the boot screen shows the logo on black.

Not in scope: login screen, wallpaper, progress bar (v2).
