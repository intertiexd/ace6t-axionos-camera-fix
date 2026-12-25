# OnePlus Ace 6T (`PLR110` / `macanc`) — Full Camera Fix for AxionOS (`macan`)

A systemless **ReSukiSU / KernelSU / Magisk / APatch** module that fixes **0.6x, 1x, 2x, and 16MP front camera** issues on the **OnePlus Ace 6T (`PLR110`, `macanc`)** running **AxionOS (`macan`)** or other custom ROMs built for the global **OnePlus 15R (`CPH2767`)**.

**Tested on:** AxionOS 2.9 (Android 16) · OnePlus Ace 6T (`PLR110`) · ReSukiSU `v4.2.0-rc3`

---

## Why This Happens

Although the **OnePlus Ace 6T (`PLR110`, `prjname=24855`)** and global **OnePlus 15R (`CPH2767`, `prjname=24877`)** share the Snapdragon 8 Gen 5 (`SM8845`) platform, their camera hardware and `/odm` binaries differ:

* AxionOS (`macan`) ships `/odm` from the global **OnePlus 15R (`macanEx*`)** with **zero `PLR110` (`macan*`)** camera drivers, tuning bins, AWB tables, or DNG matrices.
* The 15R uses a **32MP autofocus** front sensor (`0x32e2`), while the Ace 6T uses a **16MP fixed-focus Sony IMX471** (`0x471`).

---

## What It Fixes

This module packages **only the 57 camera files** (~27 MB zip) from stock **`PLR110_16.0.10.500 (CN01)`** `odm.img` and mounts them systemlessly at early boot (`post-fs-data.sh`):

| Lens / Sensor | Stock AxionOS (`macan`) Symptom | With This Module |
| :--- | :--- | :--- |
| **1x Main** (`IMX906`, `0x906`) | Shutter freezes, never saves (`ValidateTransformMatrix: actualVal 0.0`) | Captures and saves cleanly |
| **2x Zoom** (`SHDRINSENSORZOOM`) | Instant camera crash (`SIGABRT` in camera HAL) | Switches and shoots cleanly |
| **0.6x Ultrawide** (`OV08D10`, `0x5608`) | Severely warped/stretched edges (`MVG: inv() sum is zero!`) | Native undistorted ultrawide |
| **Front Selfie** (`IMX471`, `0x471`) | Fails to open (`macanExFront read id: 0x0 expected id 0x32e2`) | Full 16MP front camera works |

---

## How It Works (Why Not Flash `odm.img`?)

Flashing the full ColorOS `PLR110` `odm.img` over AxionOS risks a **bootloop** (mismatched `odm_sepolicy.cil`, VINTF manifests, NFC/KeyMint/audio HALs) and gets wiped on every ROM OTA.

Instead, this module:
* **Systemless Magic Mount (`tmpfs` + `mount --bind`):** Hides 15R `macanEx*` files while keeping stock `/odm` AI models and `components/` intact; copies small app-readable configs into read-only `tmpfs` so ReSukiSU / KernelSU `try_umount` never strips them.
* **Dual safety guards:** Checks `ro.boot.prjname == 24855` **and** `macanEx*` ROM presence so it cannot activate on a real OnePlus 15R (`24877`) or stock ColorOS `PLR110`.
* **Manifest-verified atomic rollback (`v2.2.0`):** Verifies 50 required core camera files against SHA-256 manifests (`core.sha256`) before mounting, tracks kernel mount IDs via `/proc/self/mountinfo`, enforces verified `remount,bind,ro` and SELinux labels on every child bind, and unwinds mounts in strict reverse order on any required failure (recording a `.dirty` sentinel if cleanup fails so retries never stack mounts). Optional post-processing models (`face.sha256` = 5 files, `owl.sha256` = 2 files) roll back independently by group while leaving the 50-file core active.

---

## Installation

1. Download **`Ace6T-Camera-Fix-v2.x.zip`** from **[Releases](https://github.com/intertiexd/ace6t-axionos-camera-fix/releases)** *(do not use GitHub's "Source code" zip — only the release archive contains the `PLR110` camera payload)*.
2. Flash in **ReSukiSU / KernelSU / Magisk / APatch** and reboot.
3. To revert, disable or uninstall the module in your root manager and reboot.

> **Upgrading from v1.x?** Legacy `ace6t_uw_fix` is removed automatically on install.

### Troubleshooting

Check the boot mount log if anything looks off:
```sh
adb shell su -c 'cat /dev/.ace6t_camera_fix.log'
```

---

## Companion Modules

* **[Ace 6T / 15R Auto-Brightness Fix](https://github.com/intertiexd/ace6t-axionos-brightness-fix)** — True 1,772-nit Apollo calibration, HBM, LTM, dual-sensor ALS fusion, and a `<= 70 nit` `120 Hz` low-brightness lock.
* **[AxionOS Bubble IME Fix](https://github.com/intertiexd/axionos-bubble-ime-fix)** — Xposed module fixing floating Gboard spawning behind Android Chat Bubbles.

---

## Credits

* **intertiexd** — module author, device testing, and release engineering.
* **Gemini Neon** — live HAL/logcat diagnosis, payload diffing, boot-script engineering, and live device verification.
* **Claude Opus and ChatGPT Astra** — code & architecture reviews, cross-directory rollback & manifest-verification hardening (`v2.1.0` / `v2.2.0`), and offline failure-path verification.

---

## License

The **MIT license** in [`LICENSE`](LICENSE) covers this repository's **scripts and documentation only**. Proprietary **OPPO / OnePlus ODM camera binaries** distributed in release archives remain the property of their respective copyright holders.
