# OnePlus Ace 6T (`PLR110`) — Camera Fix for AxionOS

Systemless **ReSukiSU / KernelSU / Magisk / APatch** module that fixes the **0.6x, 1x, 2x, and 16MP front camera** on the **OnePlus Ace 6T (`PLR110`)** running **AxionOS (`macan`)** (built for the global OnePlus 15R `CPH2767`).

**Tested on:** AxionOS 2.9 (Android 16) · OnePlus Ace 6T (`PLR110`)

## What It Fixes

AxionOS (`macan`) only includes OnePlus 15R (`macanEx*`) camera files, which break all four cameras on the Ace 6T. This module systemlessly mounts the 57 stock `PLR110` camera files at boot without modifying `/odm`:

* **1x main:** fixes shutter freeze / not saving
* **2x zoom:** fixes camera crash
* **0.6x ultrawide:** fixes edge distortion
* **16MP front:** restores the IMX471 selfie camera

Won't activate on a real OnePlus 15R or stock ColorOS, and rolls back automatically if mounting fails.

## Installation

1. Download **`Ace6T-Camera-Fix-v2.x.zip`** from **[Releases](https://github.com/intertiexd/ace6t-axionos-camera-fix/releases)** *(not GitHub's "Source code" zip)*.
2. Flash in **ReSukiSU / KernelSU / Magisk / APatch** and reboot.
3. To revert, disable or uninstall the module and reboot.

*(Upgrading from `v1.x` removes legacy `ace6t_uw_fix` automatically. Boot log: `/dev/.ace6t_camera_fix.log`.)*

## Companion Modules

* **[Ace 6T Auto-Brightness Fix](https://github.com/intertiexd/ace6t-axionos-brightness-fix)** — ColorOS brightness curve, 1,772-nit HBM, rear ALS fusion, and low-brightness flicker fix.
* **[AxionOS Bubble IME Fix](https://github.com/intertiexd/axionos-bubble-ime-fix)** — Xposed module fixing Gboard floating keyboard spawning behind Chat Bubbles.

## Credits & License

* **intertiexd** — author, device testing, and releases.
* **Gemini Neon** — diagnosis, boot-script engineering, and live verification.
* **Claude Opus and ChatGPT Astra** — code reviews and hardening (`v2.1.0` / `v2.2.0`).

Scripts and docs are **MIT** ([`LICENSE`](LICENSE)). Proprietary **OPPO / OnePlus** camera files in release zips remain the property of their respective copyright holders.
