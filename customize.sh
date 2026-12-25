#!/system/bin/sh
# OnePlus Ace 6T (PLR110) Full Camera Fix - customize.sh (Magisk installer)
# Pure POSIX shell / Android mksh compatible.

ui_print "**************************************************"
ui_print " OnePlus Ace 6T (PLR110) Full Camera Fix (v2.2.0) "
ui_print "**************************************************"

# Safety guard 1: only OnePlus Ace 6T (PLR110, ro.boot.prjname 24855)
PRJ="$(getprop ro.boot.prjname)"
if [ "$PRJ" != "24855" ]; then
  abort "! Unsupported device (ro.boot.prjname=$PRJ). This module is strictly for OnePlus Ace 6T (PLR110 / 24855), NOT OnePlus 15R (24877)."
fi

# Safety guard 2 (ROM guard): refuse stock ColorOS PLR110 and any ROM that is not
# built on the OnePlus 15R (macan) ODM (no macanEx* camera files at all).
# In-place upgrades from v2.0.x stay allowed because the module dir already exists
# and/or its tmpfs is already mounted.
ROM_OK=0
for f in /odm/lib64/camera/*macanEx*; do
  if [ -e "$f" ]; then
    ROM_OK=1
    break
  fi
done
if [ "$ROM_OK" -ne 1 ] && [ -d "/data/adb/modules/ace6t_camera_fix" ]; then
  ROM_OK=1
fi
if [ "$ROM_OK" -ne 1 ] && grep -Fq " /odm/lib64/camera tmpfs " /proc/mounts; then
  ROM_OK=1
fi
if [ "$ROM_OK" -ne 1 ]; then
  abort "! Stock ColorOS or non-macanEx ROM detected (no macanEx* camera files in /odm/lib64/camera). This module is only for OnePlus 15R (macan) custom ROMs like AxionOS."
fi

# Payload presence check
if [ ! -d "$MODPATH/odm/lib64/camera" ] || [ ! -d "$MODPATH/odm/etc/camera" ]; then
  abort "! Missing PLR110 camera payload (odm/). Please flash the full release zip from GitHub Releases."
fi

. "$MODPATH/payload.sh" || abort "! Missing payload verifier"
verify_payload "$MODPATH" core 50 || abort "! Required camera payload is incomplete or corrupt"

# Clean up legacy v1.x ultrawide-only module to avoid mount conflicts
if [ -d "/data/adb/modules/ace6t_uw_fix" ]; then
  ui_print "- Upgrading from legacy ace6t_uw_fix (v1.x): scheduling removal..."
  touch "/data/adb/modules/ace6t_uw_fix/remove"
fi

ui_print "- Setting permissions on PLR110 camera payload..."
if command -v set_perm_recursive >/dev/null 2>&1; then
  set_perm_recursive "$MODPATH/odm" 0 0 0755 0644
else
  find "$MODPATH/odm" -type d -exec chmod 0755 {} +
  find "$MODPATH/odm" -type f -exec chmod 0644 {} +
fi
if command -v set_perm >/dev/null 2>&1; then
  set_perm "$MODPATH/post-fs-data.sh" 0 0 0755
else
  chmod 0755 "$MODPATH/post-fs-data.sh"
fi

# Seed baseline SELinux labels on the payload so bind-mounts from MODPATH already
# carry the right context at boot (post-fs-data.sh still re-applies them).
ui_print "- Applying baseline SELinux contexts to payload..."
chcon -R u:object_r:vendor_file:s0 "$MODPATH/odm/lib64/camera" 2>/dev/null
chcon -R u:object_r:vendor_configs_file:s0 "$MODPATH/odm/etc/camera" 2>/dev/null

ui_print "- Installed! Fixes 1x shutter, 2x zoom, 0.6x ultrawide, and 16MP front cam."
ui_print "- Reboot to apply."
