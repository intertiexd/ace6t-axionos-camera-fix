#!/system/bin/sh
#
# OnePlus Ace 6T (PLR110) Full Camera Fix - post-fs-data.sh (v2.2.0)
#
# Strictly Android /system/bin/sh (mksh) + toybox compatible:
#   - no bashisms
#   - no GNU-only flags (no `cp --preserve=context`, no `stat -c`)
#
MODDIR="${0%/*}"

LOG="/dev/.ace6t_camera_fix.log"
log() { echo "[ace6t_camera_fix] $*" >> "$LOG"; }

WORK=/dev/.ace6t_camera_fix
INFO=/proc/self/mountinfo
. "$MODDIR/payload.sh" || exit 1

# Each entry records the kernel mount ID, not just a pathname. Refuse stacks.
mount_id() {
  awk -v p="$1" '$5==p {id=$1; n++} END {if(n>1) exit 1; print id}' "$INFO"
}
readonly_mount() {
  awk -v p="$1" '$5==p && $6 ~ /^ro(,|$)/ {ok=1} END {exit !ok}' "$INFO"
}
verify_set() {
  [ -n "$1" ] || return 1
  awk -v journal="$1" '
    BEGIN {
      n=split(journal, entries, " ")
      for (i=1; i<=n; i++) {
        split(entries[i], pair, ":")
        expected[pair[2]]=pair[1]
      }
    }
    $5 in expected {
      if (++seen[$5]!=1 || $1!=expected[$5] || $6 !~ /^ro(,|$)/) bad=1
      found++
    }
    END {exit (bad || found!=n)}' "$INFO"
}
[ "$(getprop ro.boot.prjname)" = 24855 ] || exit 0
if [ -d "$WORK" ]; then
  if [ ! -e "$WORK/dirty" ] && [ -s "$WORK/complete" ] && verify_set "$(cat "$WORK/complete")"; then
    log "verified existing camera mounts"
    exit 0
  fi
  log "Incomplete or changed mount state. Refusing to stack mounts."
  exit 1
fi
has_macanex=0
for f in /odm/lib64/camera/*macanEx*; do
  [ -e "$f" ] && has_macanex=1 && break
done
if [ "$has_macanex" -ne 1 ]; then
  log "No macanEx* files in /odm/lib64/camera (likely stock ColorOS); skipping."
  exit 0
fi


umask 077
mkdir "$WORK" || exit 1
: > "$LOG"
JOURNAL=
dirty() {
  log "CRITICAL: incomplete rollback or ambiguous ownership at $1"
  touch "$WORK/dirty"
  exit 1
}
attach() {
  target=$1
  shift
  prev=$(mount_id "$target") && [ -z "$prev" ] || return 1
  mount "$@" "$target" || return 1
  id=$(mount_id "$target") && [ -n "$id" ] || dirty "$target"
  JOURNAL="$id:$target $JOURNAL"
}
seal() {
  mount -o remount,ro "$1" && readonly_mount "$1"
}
check_label() {
  actual=$(ls -Zd "$1") || return 1
  [ "${actual%% *}" = "$2" ]
}
bind_file() {
  [ -f "$2" ] && [ ! -L "$2" ] || return 1
  attach "$2" --bind "$1" || return 1
  mount -o remount,bind,ro "$2" && readonly_mount "$2" && check_label "$2" "$3"
}
rollback_to() {
  while [ "$JOURNAL" != "$1" ]; do
    item=${JOURNAL%% *}
    dest=${item#*:}
    current=$(mount_id "$dest") || dirty "$dest"
    if [ -n "$current" ]; then
      [ "$current" = "${item%%:*}" ] || dirty "$dest"
      umount "$dest" || umount -l "$dest" || dirty "$dest"
      current=$(mount_id "$dest") && [ -z "$current" ] || dirty "$dest"
    fi
    JOURNAL=${JOURNAL#* }
  done
}
abort_core() {
  log "ERROR: $1. Rolling back camera mounts"
  rollback_to ""
  # Never recurse through a leftover mount on cleanup.
  awk -v p="$WORK/" 'index($5,p)==1 {exit 1}' "$INFO" || dirty "$WORK"
  rm -rf "$WORK"
  exit 1
}
# Do not cover a foreign child mount when creating a parent tmpfs.
awk -v lib="/odm/lib64/camera" -v etc="/odm/etc/camera" '
  $5==lib || $5==etc || index($5,lib "/")==1 || index($5,etc "/")==1 {exit 1}'  "$INFO" || abort_core "existing camera mount"
verify_payload "$MODDIR" core 50 || abort_core "bad core manifest or payload"
while read -r digest bytes path; do
  echo "$MODDIR/$path" >> "$WORK/paths" || abort_core "cannot index manifest"
done < "$MODDIR/core.sha256"
magic_mount_dir() {
  SRC="$1"
  DST="$2"
  CTX="$3"
  TAG="$4"
  MODE="$5"
  MIN_MB="$6"
  KEEP="$WORK/keep_$TAG"
  CTXMAP="$WORK/ctx_$TAG"

  [ -d "$SRC" ] && [ -d "$DST" ] || return 1
  mkdir -p "$KEEP" || return 1
  : > "$CTXMAP" || return 1

  for entry in "$DST"/* "$DST"/.[!.]* "$DST"/..?*; do
    [ -e "$entry" ] || [ -L "$entry" ] || continue
    name="${entry##*/}"

    case "$name" in
      *macanEx*|libafCustomParam_Cam1.bin) continue ;;
    esac

    # Skip a stock entry only when it is a regular file we override with SRC.
    # Directories are never silently dropped (build.prop / globals / components).
    if grep -Fqx "$SRC/$name" "$WORK/paths"; then
      [ -f "$entry" ] && [ ! -L "$entry" ] || return 1
      continue
    fi

    # Record original SELinux labels for every path under this entry
    find "$entry" > "$WORK/tree" || return 1
    while IFS= read -r p; do
      [ -n "$p" ] || continue
      p_ctx="$(ls -Zd "$p" 2>/dev/null)" || return 1
      p_ctx="${p_ctx%% *}"
      if [ -n "$p_ctx" ] && [ "$p_ctx" != "?" ] && [ "$p_ctx" != "$CTX" ]; then
        rel="${p#$DST/}"
        printf '%s %s\n' "$p_ctx" "$rel" >> "$CTXMAP" || return 1
      fi
    done < "$WORK/tree"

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

  attach "$DST" -t tmpfs -o "mode=0755,size=${need_mb}M" tmpfs || return 1
  for entry in "$KEEP"/* "$KEEP"/.[!.]* "$KEEP"/..?*; do
    [ -e "$entry" ] || [ -L "$entry" ] || continue
    mv "$entry" "$DST/" || return 1
  done
  # Only ship files listed in the verified core. Ignore extra source entries.
  while read -r digest bytes path; do
    entry="$MODDIR/$path"
    [ "${entry%/*}" = "$SRC" ] || continue
    name=${entry##*/}
    if [ "$MODE" = copy ]; then
      cp -f "$entry" "$DST/$name" || return 1
    else
      : > "$DST/$name" || return 1
      chmod 0644 "$entry" && chcon "$CTX" "$entry" || return 1
    fi
  done < "$MODDIR/core.sha256"

  find "$DST" -type d -exec chmod 0755 {} + || return 1
  find "$DST" -type f -exec chmod 0644 {} + || return 1
  chcon -R "$CTX" "$DST" && check_label "$DST" "$CTX" || return 1
  while read -r saved_ctx rel; do
    chcon -h "$saved_ctx" "$DST/$rel" || return 1
  done < "$CTXMAP"
  if [ "$MODE" = bind ]; then
    while read -r digest bytes path; do
      entry="$MODDIR/$path"
      [ "${entry%/*}" = "$SRC" ] || continue
      bind_file "$entry" "$DST/${entry##*/}" "$CTX" || return 1
    done < "$MODDIR/core.sha256"
  fi
  seal "$DST"
}


LIB=/odm/lib64/camera
ETC=/odm/etc/camera
CFG=u:object_r:vendor_configs_file:s0
HAL=u:object_r:vendor_file:s0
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
for dir in "$LIB" "$ETC/config" "$ETC/dng"; do
  [ -d "$dir" ] || abort_core "missing $dir"
done
for rel in $SMALL_ETC_FILES; do
  [ -f "$ETC/$rel" ] || abort_core "missing $rel"
done
magic_mount_dir "$MODDIR/odm/lib64/camera" "$LIB" "$HAL" lib bind 16 || abort_core libraries
magic_mount_dir "$MODDIR/odm/etc/camera/config" "$ETC/config" "$CFG" cfg copy 4 || abort_core config
magic_mount_dir "$MODDIR/odm/etc/camera/dng" "$ETC/dng" "$CFG" dng copy 4 || abort_core dng
ETC_TMP="$WORK/etc"
mkdir "$ETC_TMP" && attach "$ETC_TMP" -t tmpfs -o mode=0755,size=8M tmpfs || abort_core staging
chcon "$CFG" "$ETC_TMP" || abort_core staging
for rel in $SMALL_ETC_FILES; do
  cp -f "$MODDIR/odm/etc/camera/$rel" "$ETC_TMP/$rel" &&
    chmod 0644 "$ETC_TMP/$rel" && chcon "$CFG" "$ETC_TMP/$rel" &&
    bind_file "$ETC_TMP/$rel" "$ETC/$rel" "$CFG" || abort_core "$rel"
done
seal "$ETC_TMP" || abort_core staging
while read -r digest bytes path; do
  case "$path" in odm/lib64/*) label=$HAL;; *) label=$CFG;; esac
  check_label "/$path" "$label" || abort_core "$path label"
done < "$MODDIR/core.sha256"

optional_group() {
  verify_payload "$MODDIR" "$1" "$2" || return 1
  while read -r digest bytes path; do
    chcon "$CFG" "$MODDIR/$path" && bind_file "$MODDIR/$path" "/$path" "$CFG" || return 1
  done < "$MODDIR/$1.sha256"
}
for group in face owl; do
  checkpoint=$JOURNAL
  count=5
  [ "$group" = owl ] && count=2
  if ! optional_group "$group" "$count"; then
    rollback_to "$checkpoint"
    log "DEGRADED: $group group left stock"
  fi
done
verify_set "$JOURNAL" || abort_core verification
echo "$JOURNAL" > "$WORK/pending" && mv "$WORK/pending" "$WORK/complete" || abort_core completion
rm -rf "$WORK/keep_lib" "$WORK/keep_cfg" "$WORK/keep_dng" "$WORK/ctx_lib" "$WORK/ctx_cfg" "$WORK/ctx_dng" "$WORK/paths" "$WORK/tree" 2>/dev/null
log "Camera core verified"
