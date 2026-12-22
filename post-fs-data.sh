#!/system/bin/sh
#
# OnePlus Ace 6T (PLR110) Full Camera Fix - post-fs-data.sh (v2.1.0)
#
# Strictly Android /system/bin/sh (mksh) + toybox compatible:
#   - no bashisms
#   - no GNU-only flags (no `cp --preserve=context`, no `stat -c`)
#
MODDIR="${0%/*}"

LOG="/dev/.ace6t_camera_fix.log"
log() { echo "[ace6t_camera_fix] $*" >> "$LOG"; }

# ---------------------------------------------------------------------------
# Idempotency guard: nothing to do if this boot is already set up
# (checked before truncating LOG so a second run preserves the boot log)
# ---------------------------------------------------------------------------
if grep -Fq " /odm/lib64/camera tmpfs " /proc/mounts; then
  log "/odm/lib64/camera already tmpfs-mounted; skipping"
  exit 0
fi

: > "$LOG"
log "post-fs-data start (MODDIR=$MODDIR)"

# ---------------------------------------------------------------------------
# Safety guard 1: only OnePlus Ace 6T (PLR110, ro.boot.prjname 24855)
# ---------------------------------------------------------------------------
PRJ="$(getprop ro.boot.prjname)"
if [ "$PRJ" != "24855" ]; then
  log "ro.boot.prjname=$PRJ != 24855; skipping."
  exit 0
fi

# ---------------------------------------------------------------------------
# Safety guard 2 (ROM guard): this module only makes sense on ROMs whose /odm
# comes from the OnePlus 15R (macan), i.e. it ships *macanEx* camera files.
# Stock ColorOS PLR110 has *macan* files instead -> skip.
# ---------------------------------------------------------------------------
has_macanex=0
for f in /odm/lib64/camera/*macanEx*; do
  [ -e "$f" ] && has_macanex=1 && break
done
if [ "$has_macanex" -ne 1 ]; then
  log "No macanEx* files in /odm/lib64/camera (likely stock ColorOS); skipping."
  exit 0
fi

# ---------------------------------------------------------------------------
# Recovery helper: undo a partially created tmpfs overlay so the stock
# directory stays intact and readable (stock camera behaviour instead of a
# half-mounted, empty directory).
#   $1 = DST, $2 = KEEP, $3 = CTXMAP, $4 = message
# ---------------------------------------------------------------------------
mm_rollback() {
  log "ERROR: $4"
  umount "$1" 2>/dev/null || umount -l "$1" 2>/dev/null
  rm -rf "$2" "$3" 2>/dev/null
  return 1
}

# ---------------------------------------------------------------------------
# Simple, propagation-free Magic Mount for small directories:
#   1. Copy unchanged stock entries (excluding *macanEx*, libafCustomParam_Cam1.bin
#      and files overridden by SRC) into a temporary directory under /dev and
#      record their original per-entry SELinux labels.
#   2. Mount a fresh tmpfs (dynamically sized) directly on DST.
#   3. Move the preserved stock entries back into DST.
#   4. Populate PLR110 files from SRC:
#        - MODE="copy": copy into the tmpfs (app-readable configs, so KernelSU /
#          ReSukiSU / Zygisk try_umount of /data/adb/modules can never leave
#          0-byte stubs in com.oplus.camera's mount namespace).
#        - MODE="bind": bind-mount directly from MODDIR (zero RAM for big HAL blobs).
#   5. Apply baseline permissions/contexts, replay the saved per-entry contexts,
#      then remount DST read-only.
#   $1 = SRC, $2 = DST, $3 = CTX, $4 = TAG, $5 = MODE, $6 = MIN_MB
# ---------------------------------------------------------------------------
magic_mount_dir() {
  SRC="$1"
  DST="$2"
  CTX="$3"
  TAG="$4"
  MODE="$5"
  MIN_MB="$6"
  KEEP="/dev/.ace6t_keep_$TAG"
  CTXMAP="/dev/.ace6t_ctx_$TAG"

  if [ ! -d "$SRC" ] || [ ! -d "$DST" ]; then
    return 0
  fi

  # Per-target idempotency guard
  if grep -Fq " $DST tmpfs " /proc/mounts; then
    log "$DST already tmpfs-mounted; skipping"
    return 0
  fi

  # -------------------------------------------------------------------------
  # Step 1: preserve unchanged stock entries + their SELinux labels
  # -------------------------------------------------------------------------
  rm -rf "$KEEP" "$CTXMAP" 2>/dev/null
  mkdir -p "$KEEP"
  : > "$CTXMAP"

  for entry in "$DST"/*; do
    [ -e "$entry" ] || continue
    name="${entry##*/}"

    case "$name" in
      *macanEx*|libafCustomParam_Cam1.bin) continue ;;
    esac

    # Skip a stock entry only when it is a regular file we override with SRC.
    # Directories are never silently dropped (build.prop / globals / components).
    [ -f "$SRC/$name" ] && continue

    # Record original SELinux labels for every path under this entry
    find "$entry" 2>/dev/null | while IFS= read -r p; do
      [ -n "$p" ] || continue
      p_ctx="$(ls -Zd "$p" 2>/dev/null)"
      p_ctx="${p_ctx%% *}"
      if [ -n "$p_ctx" ] && [ "$p_ctx" != "?" ] && [ "$p_ctx" != "$CTX" ]; then
        rel="${p#$DST/}"
        printf '%s %s\n' "$p_ctx" "$rel" >> "$CTXMAP"
      fi
    done

    if ! cp -a "$entry" "$KEEP/$name"; then
      log "ERROR: failed to preserve stock $name from $DST; leaving stock intact"
      rm -rf "$KEEP" "$CTXMAP" 2>/dev/null
      return 1
    fi
  done

  # -------------------------------------------------------------------------
  # Step 2: size and mount the tmpfs
  # -------------------------------------------------------------------------
  keep_kb="$(du -sk "$KEEP" 2>/dev/null | { read -r kb _rest; echo "$kb"; })"
  case "$keep_kb" in ''|*[!0-9]*) keep_kb=0 ;; esac

  total_kb="$keep_kb"
  if [ "$MODE" = "copy" ]; then
    src_kb="$(du -sk "$SRC" 2>/dev/null | { read -r kb _rest; echo "$kb"; })"
    case "$src_kb" in ''|*[!0-9]*) src_kb=0 ;; esac
    total_kb=$(( keep_kb + src_kb ))
  fi

  need_mb=$(( (total_kb + 1023) / 1024 + 8 ))
  [ "$need_mb" -lt "$MIN_MB" ] && need_mb="$MIN_MB"

  if ! mount -t tmpfs -o "mode=0755,size=${need_mb}M" tmpfs "$DST"; then
    log "ERROR: failed to mount tmpfs (${need_mb}M) on $DST"
    rm -rf "$KEEP" "$CTXMAP" 2>/dev/null
    return 1
  fi

  # -------------------------------------------------------------------------
  # Step 3: move preserved stock entries into the fresh tmpfs
  # -------------------------------------------------------------------------
  for entry in "$KEEP"/*; do
    [ -e "$entry" ] || continue
    if ! mv "$entry" "$DST/"; then
      mm_rollback "$DST" "$KEEP" "$CTXMAP" "failed to move preserved stock entry ${entry##*/} into $DST"
      return 1
    fi
  done
  rm -rf "$KEEP" 2>/dev/null

  # -------------------------------------------------------------------------
  # Step 4: populate PLR110 files from SRC
  # -------------------------------------------------------------------------
  for entry in "$SRC"/*; do
    [ -e "$entry" ] || continue
    name="${entry##*/}"
    if [ -f "$entry" ]; then
      if [ "$MODE" = "copy" ]; then
        if ! cp -f "$entry" "$DST/$name"; then
          mm_rollback "$DST" "$KEEP" "$CTXMAP" "failed to copy $name into $DST"
          return 1
        fi
        chmod 0644 "$DST/$name"
      else
        : > "$DST/$name"
        chmod 0644 "$DST/$name"
        chcon "$CTX" "$entry" 2>/dev/null
        chcon "$CTX" "$DST/$name" 2>/dev/null
        if ! mount --bind "$entry" "$DST/$name"; then
          mm_rollback "$DST" "$KEEP" "$CTXMAP" "failed to bind-mount $name onto $DST/$name"
          return 1
        fi
      fi
    fi
  done

  # -------------------------------------------------------------------------
  # Step 5: permissions, SELinux contexts, replay saved contexts, read-only
  # -------------------------------------------------------------------------
  find "$DST" -type d -exec chmod 0755 {} + 2>/dev/null
  find "$DST" -type f -exec chmod 0644 {} + 2>/dev/null
  chcon -R "$CTX" "$DST" 2>/dev/null
  while read -r saved_ctx rel; do
    if [ -n "$rel" ] && { [ -e "$DST/$rel" ] || [ -L "$DST/$rel" ]; }; then
      chcon -h "$saved_ctx" "$DST/$rel" 2>/dev/null
    fi
  done < "$CTXMAP"
  rm -f "$CTXMAP" 2>/dev/null
  mount -o remount,ro "$DST" 2>/dev/null

  log "mounted $DST (${need_mb}M tmpfs, mode=$MODE)"
}

# 1. /odm/lib64/camera (keeps stock components/ + default canoe in tmpfs; bind-mounts HAL blobs)
magic_mount_dir "$MODDIR/odm/lib64/camera" "/odm/lib64/camera" "u:object_r:vendor_file:s0" "lib" "bind" "16"

# 2. /odm/etc/camera/config (app+HAL configs -> copied into tmpfs so OplusCamera always reads them)
magic_mount_dir "$MODDIR/odm/etc/camera/config" "/odm/etc/camera/config" "u:object_r:vendor_configs_file:s0" "cfg" "copy" "4"

# 3. /odm/etc/camera/dng (DNG matrices -> copied into tmpfs, preserving any new OTA stock DNG files)
magic_mount_dir "$MODDIR/odm/etc/camera/dng" "/odm/etc/camera/dng" "u:object_r:vendor_configs_file:s0" "dng" "copy" "4"

# 4. Small app+HAL config files in /odm/etc/camera (~2.7 MB -> staged in tmpfs so try_umount never strips them)
SMALL_ETC_FILES="
CameraHWConfiguration.config
camera_engmode.xml
eis_camera.vcfg
fwk_config.json
oplus_eis_camera.vcfg
settings_fdc.txt
settings_fdc_lite.txt
vainr_cfg.json
"
ETC_TMP="/dev/.ace6t_cam_etc"

if grep -Fq " $ETC_TMP tmpfs " /proc/mounts; then
  log "$ETC_TMP already tmpfs-mounted; skipping small config staging"
else
  small_kb=0
  for rel in $SMALL_ETC_FILES; do
    SRC="$MODDIR/odm/etc/camera/$rel"
    [ -f "$SRC" ] || continue
    kb="$(du -sk "$SRC" 2>/dev/null | { read -r n _rest; echo "$n"; })"
    case "$kb" in ''|*[!0-9]*) kb=0 ;; esac
    small_kb=$(( small_kb + kb ))
  done
  etc_mb=$(( (small_kb + 1023) / 1024 + 4 ))
  [ "$etc_mb" -lt 8 ] && etc_mb=8

  rm -rf "$ETC_TMP" 2>/dev/null
  mkdir -p "$ETC_TMP"
  if mount -t tmpfs -o "mode=0755,size=${etc_mb}M" tmpfs "$ETC_TMP"; then
    chcon u:object_r:vendor_configs_file:s0 "$ETC_TMP" 2>/dev/null
    for rel in $SMALL_ETC_FILES; do
      SRC="$MODDIR/odm/etc/camera/$rel"
      DST="/odm/etc/camera/$rel"
      if [ -f "$SRC" ] && [ -f "$DST" ]; then
        if ! cp -f "$SRC" "$ETC_TMP/$rel"; then
          log "ERROR: failed to stage $rel into $ETC_TMP; skipping"
          continue
        fi
        chmod 0644 "$ETC_TMP/$rel"
        chcon u:object_r:vendor_configs_file:s0 "$ETC_TMP/$rel" 2>/dev/null
        if ! mount --bind "$ETC_TMP/$rel" "$DST"; then
          log "ERROR: failed to bind-mount $ETC_TMP/$rel onto $DST"
        fi
      fi
    done
    mount -o remount,ro "$ETC_TMP" 2>/dev/null
    log "staged small /odm/etc/camera configs in $ETC_TMP (${etc_mb}M)"
  else
    log "ERROR: failed to mount tmpfs on $ETC_TMP"
  fi
fi

# 5. Large HAL-only model files (~35 MB -> direct bind-mount from MODDIR, 0 RAM)
LARGE_ETC_FILES="
Owl_Algo_model/Owl_Algo_F_FHD.bin
Owl_Algo_model/Owl_Algo_F_UHD.bin
facerestore/InitParams.json
facerestore/fr_models/F_SE_A.bin
facerestore/fr_models/F_SE_B.bin
facerestore/fr_models/F_SL_A.bin
facerestore/fr_models/F_SL_B.bin
"
for rel in $LARGE_ETC_FILES; do
  SRC="$MODDIR/odm/etc/camera/$rel"
  DST="/odm/etc/camera/$rel"
  if [ -f "$SRC" ] && [ -f "$DST" ]; then
    if grep -Fq " $DST " /proc/mounts; then
      log "$DST already bind-mounted; skipping"
      continue
    fi
    chcon u:object_r:vendor_configs_file:s0 "$SRC" 2>/dev/null
    if ! mount --bind "$SRC" "$DST"; then
      log "ERROR: failed to bind-mount $SRC onto $DST"
    fi
  fi
done

log "post-fs-data done"
