# Changelog

## v2.2.0 (2026-12-25)
- **Manifest-verified payload (`57` files):** Split inventory into `core.sha256` (50 required), `face.sha256` (5 optional), and `owl.sha256` (2 optional) verified by `payload.sh` in `customize.sh` and `post-fs-data.sh`; added `package.py` for manifest-checked zip assembly and corrected README file count (`58 → 57`).
- **Atomic mount-ID rollback:** Tracks kernel mount IDs via `/proc/self/mountinfo`, verifies `remount,bind,ro` and SELinux labels on every child bind, unwinds required mounts in reverse order on failure, rolls back optional `face`/`owl` groups independently, and blocks stacked retries via a `.dirty` sentinel if cleanup fails.
- **Hardening:** Restricted `/dev/.ace6t_camera_fix` to `umask 077` (`0700`/`0600`) and cleaned up temporary staging files after `complete` is written.
- **Credits:** Hardening & offline verification by **ChatGPT Astra**, live device verification & final hardening by **Gemini Neon**, building on **Claude Opus**'s `v2.1.0` review.

## v2.1.0 (2026-12-22)
- **`post-fs-data.sh` boot-script hardening (strict Android `mksh` + toybox only):**
  - **Dynamic tmpfs sizing** — each overlay's `tmpfs` size is now computed from the measured size of the preserved stock entries (plus the PLR110 payload for `copy` mode) with an 8 MB headroom and a per-target floor, instead of fixed guesses.
  - **Failure rollback to stock** — every `cp`, `mv`, and `mount` return code is checked; on any post-mount failure the overlay is unmounted (`umount` / `umount -l`) and the staging directories are removed, so the stock `/odm` directory stays intact and readable instead of being left half-mounted and empty.
  - **Boot log** at `/dev/.ace6t_camera_fix.log` (truncated each boot) with a `log()` helper that records every skip, mount, and error path for troubleshooting.
  - **Per-file SELinux context preservation** — original labels of all preserved stock entries are captured with `ls -Zd` before the tmpfs mount and replayed afterwards, so files that are not `vendor_file`/`vendor_configs_file` keep their exact context.
  - **Idempotency guards** at script level and per mount target (`/proc/mounts` checks), so a second run in the same boot is a no-op.
  - **`macanEx*` ROM guard** — refuses to run when `/odm/lib64/camera` contains no `macanEx*` files (stock ColorOS PLR110), in addition to the existing `ro.boot.prjname == 24855` guard.
  - **`/odm/etc/camera/dng` stock-file preservation** — the DNG directory now goes through `magic_mount_dir` (`copy` mode) like `config/`, so any new OTA stock DNG files are kept instead of being dropped.
  - Stopped re-running `find "$SRC" -exec chmod` on every boot (permissions are set once at install time).
- **`customize.sh` improvements:**
  - New ROM guard that aborts on stock ColorOS PLR110 / non-`macanEx` ROMs while still allowing in-place upgrades from v2.0.x (existing module dir or active tmpfs).
  - Uses `set_perm_recursive` / `set_perm` (with `find` / `chmod` fallback) and seeds baseline `chcon` labels on the payload.
  - Removed stray double blank lines; installer banner now reports `v2.1.0`.
- **Packaging:** added `.gitignore`; `module.prop` and `update.json` now point at the `ace6t-axionos-camera-fix` repository; author/credits updated to `intertiexd & Antigravity (Gemini)`.
- **README:** added "Tested on" (AxionOS 2.9 / Android 16 on OnePlus Ace 6T `PLR110`), both companion modules (`ace6t-axionos-brightness-fix`, `axionos-bubble-ime-fix`), a License section (MIT covers scripts and docs only; ODM camera binaries remain the property of their copyright holders), and refreshed Credits.

## v2.0.1 (2026-12-08)
- **Hotfix for cold-boot `OplusCamera` crash on ReSukiSU / KernelSU / Zygisk:**
  - Fixed `post-fs-data.sh` where `toybox mount --rbind` did not recursively preserve child bind-mounts under `/odm/lib64/camera`.
  - Copies the ~5 MB of small app-readable camera configs (`/odm/etc/camera/config`, `dng`, and 8 top-level configs) directly into read-only `tmpfs` so KernelSU / ReSukiSU `try_umount` of `/data/adb/modules` never leaves 0-byte stubs inside `com.oplus.camera`'s mount namespace.
  - Large HAL-only blobs (~172 MB) remain zero-RAM bind mounts.
- Added `updateJson` in `module.prop` for native in-app updates in ReSukiSU / KernelSU / Magisk.

## v2.0.0 (2026-12-08)
- **Complete root-cause fix:** Systemlessly mounts the 58 differing stock `PLR110_16.0.10.500 (CN01)` `/odm` camera sensor drivers, tuning bins, AWB parameters, DNG matrices, and configs over `macan` (OnePlus 15R) AxionOS builds.
- Fixes `1x` shutter freeze, `2x` zoom instant crash, `0.6x` ultrawide distortion natively, and 16MP front selfie camera (`IMX471`, `0x471`).
- Added `ro.boot.prjname=24855` safety guard and automatic removal of legacy `ace6t_uw_fix`.

## v1.1.0 (2026-12-06)
- Initial dynamic patcher workaround for `0.6x` ultrawide MVG SAT warp distortion.
