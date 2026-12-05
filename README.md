# echo-show-panel

A dedicated touch desktop companion panel for a **1st Gen Amazon Echo Show 5 (2019, `checkers`, 960×480)** running **LineageOS 18.1 + Moonlight**, driven by an isolated **Hermes-KMS + Weston kiosk** session on Linux.

Touch input and rendering stay 100% isolated on a private Hermes-KMS DRM card and seat (`weston --shell=kiosk --renderer=pixman`) so tapping the Echo Show never steals mouse/keyboard focus or disrupts physical monitors on Hyprland, while clean host bridges launch apps on the main desktop, sync audio/MPRIS/Vibe/Matugen themes, and expose the Echo Show 5 speaker as a PipeWire output sink.

Companion project to [hypr-vibe](https://github.com/FeiAiJie/hypr-vibe) (works standalone on Hyprland, with automatic live Vibe/Matugen/EasyEffects integration when `hypr-vibe` is present).

---

## Screenshots (`960×480` Native)

<p align="center">
  <img src="assets/screenshots/showcase.webp" alt="Echo Show 5 Panel Walkthrough Carousel" width="100%" />
</p>

<details>
<summary>Browse all 8 individual screenshots</summary>

#### Apps Launcher
![Echo Panel Apps](assets/screenshots/apps.png)

#### Games Launcher
![Echo Panel Games](assets/screenshots/games.png)

#### Media Player (MPRIS + Cava)
![Echo Panel Media](assets/screenshots/media.png)

#### System — Usage, Thermals & Processes
![Echo Panel System Usage](assets/screenshots/system-usage.png)

#### System — Live Material / Vibe Themes
![Echo Panel System Themes](assets/screenshots/system-themes.png)

#### System — Audio, EQ & Echo Show Speaker
![Echo Panel System Audio](assets/screenshots/system-audio.png)

#### System — Power & Screensaver Controls
![Echo Panel System Power](assets/screenshots/system-power.png)

#### Star-Rain Clock Screensaver
![Echo Panel Star-Rain Screensaver](assets/screenshots/screensaver.png)

</details>

---

## Panel Walkthrough & Architecture

> For the full engineering journey — evaluated on-device Linux routes, Wi-Fi vs. USB RNDIS, Apollo vs. Hermes-KMS isolation, the 30× CPU optimization pass, and polkit lessons — see **[DESIGN.md](DESIGN.md)**.

### Top Bar & Core Tabs
The top pill switcher provides five touch-optimized tabs plus quick buttons on either side:

- **Left Quick Button (`󰖔`)**: Immediately starts the Star-Rain Clock Screensaver.
- **1. Apps (`PanelGrid.qml`)**: Scrollable touch grid of desktop applications discovered from `.desktop` entries (with CLI/daemon clutter filtered out). Tapping any tile launches the app directly onto your **host Hyprland session** via `echo-launch-on-host` without leaving the panel.
- **2. Games (`PanelGrid.qml`)**: Dedicated launcher grid for Steam and native Linux games with full cover/app icons.
- **3. Media (`PanelMedia.qml`)**: Synced live with host `playerctld` (MPRIS) — album art, active player badge, touch-seekable progress bar, transport controls, per-app PipeWire volume slider, and a 32-bar Cava spectrum visualizer (auto-paused when hidden or silent).
- **4. YouTube (`PanelYouTube.qml`)**: Native `QtWebEngineQuick` browser pinned to YouTube with compact 5.5" layout cleanup (strips homepage masthead/chips/promo clutter and watch-page sidebar), custom momentum finger-drag scrolling, true edge-to-edge fullscreen (`0 px` chrome), optional host browser cookie import (`qutebrowser`, Firefox/Zen, Chromium/Brave/Vivaldi via `browser_cookies.py`), and host-list ad blocking.
- **5. System (`PanelSystem.qml`)**: Left navigation rail hosting **7 dedicated sub-panels** with polling strictly gated to the active view (zero idle CPU overhead):
  1. **Usage (`SysUsage.qml`)**: Circular CPU (GHz), RAM, dGPU (W), and VRAM gauges, 6 thermal sensors, root + secondary storage bars, live network RX/TX throughput, and a sortable top-processes table (CPU / RAM / GPU).
  2. **Spaces (`SysWorkspaces.qml`)**: Per-monitor Hyprland workspace overview with window counts, app previews, and one-tap switching.
  3. **Themes (`SysThemes.qml`)**: Live Material 3 / Auto Vibe scheme selector, Dark/Light toggle, display target filter, and wallpaper gallery switcher.
  4. **Audio (`SysAudio.qml`)**: Host output/microphone mute toggles, touch volume sliders, EasyEffects EQ preset strip, and the automatic **Echo Show 5 Speaker** PipeWire tunnel sink.
  5. **Net & BT (`SysNetBt.qml`)**: NetworkManager Wi-Fi toggle/scan/connect and BlueZ Bluetooth discovery, pairing, and connect/disconnect controls.
  6. **Time (`SysTime.qml`)**: 12h/24h clock format (synced with Quickshell) and quick location presets for weather/theme coordinates.
  7. **Power (`SysPower.qml`)**: Two-tap confirmed Lock Screen, Suspend, Hibernate, Log Out, Reboot, and Shutdown (`systemctl <verb> || systemctl <verb> -i` with toast error reporting) plus configurable idle screensaver timeout (`Off`, `30s`, `1m`, `2m`, `5m`, `10m`, `Start`).
- **Right Quick Button (`󰋩`)**: Cycles panel background wallpapers from `~/Pictures/Wallpapers/EchoShow/` (cross-faded every 3 minutes automatically).

### Echo Show 5 as a PC PipeWire Speaker
On startup, `echo-panel.py` captures Hermes's isolated session Pulse/PipeWire socket and automatically registers a host PipeWire `module-tunnel-sink` named **`Echo Show 5 Speaker`** (cleanly unloaded on exit). Selecting it from either the Echo Panel's **Audio** tab or your desktop audio menu routes PC audio over the wired USB-RNDIS Moonlight Opus stream directly to the Echo Show 5's built-in speaker.

### Low-CPU Software Pipeline & Input Isolation
- **100% Isolated Input & Display**: Runs inside an isolated Hermes-KMS virtual DRM card and private seat (`weston --shell=kiosk --renderer=pixman`), so touching the Echo Show never steals mouse/keyboard focus from Hyprland and disconnecting never freezes the desktop.
- **Low-CPU Rendering**: Uses `QT_QUICK_BACKEND=software` dirty-rect painting, caps Chromium raster threads (`--num-raster-threads=2`), freezes `WebEngineView` (`LifecycleState.Frozen`) when YouTube is hidden & silent, and drives the Star-Rain Clock Screensaver at 20 FPS (~0% idle on normal tabs, ~1–2% in screensaver).
- **Hidden Touch Cursor**: Generates and applies a 16×16 transparent Xcursor theme (`echo-blank`), Qt `BlankCursor`, and injected `cursor: none !important` CSS for clean touch-only interaction.
- **Star-Rain Clock Screensaver (`PanelScreensaver.qml`)**: Tracks touches app-wide via a Qt `ActivityFilter`, automatically inhibits while YouTube is audible or fullscreen, and shows a burn-in-safe drifting clock, animated star particles, and Now Playing pill until tapped.
- **USB RNDIS Auto-Connect**: udev (`MODE="0666"`) + systemd automation with `adb` self-recovery so the Echo Show 5 comes up over low-latency (`<1 ms`) wired USB tethering automatically on boot or cable reconnect.

---

## Hardware & Downloads Checklist

Before starting, gather the hardware and bookmark the upstream projects below:

| Component | Requirement / Where to Get It |
|---|---|
| **Device** | **Amazon Echo Show 5 (1st Gen, 2019)** — codename `checkers`, model `H23K37` (960×480). Confirm Fire OS is **6575.1 (`NS65751/8851`) or older** — do **not** let it auto-update past exploitable firmware. |
| **Power & Cable** | Stock **AC power adapter** + a **verified data-capable Micro-USB cable** (test real data transfer on another device first — charge-only cables look identical and enumerate nothing in `lsusb`). |
| **Bootloader Unlock + TWRP** | **`amonet-checkers`** from Rortiz2's XDA thread: [[UNLOCK][ROOT][TWRP][UNBRICK] Amazon Echo Show 5 1st Gen - 2019 (checkers)](https://xdaforums.com/t/unlock-root-twrp-unbrick-amazon-echo-show-5-1st-gen-2019-checkers.4763467/) |
| **Custom ROM** | **LineageOS 18.1 (`checkers`)**: [XDA ROM Thread](https://xdaforums.com/t/rom-unofficial-11-checkers-lineageos-18-1-for-the-amazon-echo-show-5-2019.4763475/) and [amazon-oss/releases](https://github.com/amazon-oss/releases/releases) (verified on [`lineage-18.1-checkers-v0.9`](https://github.com/amazon-oss/releases/releases/tag/lineage-18.1-checkers-v0.9)) |
| **Streaming Client** | **Moonlight Android (non-root APK)**: [moonlight-stream/moonlight-android Releases](https://github.com/moonlight-stream/moonlight-android/releases/latest) |
| **Streaming Host + Virtual KMS** | **Hermes + `hermes-kms`**: [MrOz59/Hermes](https://github.com/MrOz59/Hermes) |

> **Warning**: Unlocking a MediaTek bootloader touches low-level boot partitions (`lk` / preloader). Read the XDA thread carefully before running `fastbrick.sh`, do not unplug power mid-flash, and always take a full partition backup in TWRP before flashing a ROM.

---

## Part 1 — Prepare the Echo Show 5

### 1. Unlock the Bootloader & Install TWRP (`amonet-checkers`)
1. Install `adb` and `fastboot` on your Linux PC:
   ```bash
   sudo pacman -S android-tools
   ```
2. Download the latest `amonet-checkers` archive (e.g. `amonet-checkers-v2.0.2.zip`) from the [XDA unlock thread](https://xdaforums.com/t/unlock-root-twrp-unbrick-amazon-echo-show-5-1st-gen-2019-checkers.4763467/) and extract it.
3. Power the Echo Show 5 using its **AC wall adapter** and connect your **data-capable** Micro-USB cable to the PC.
4. Power off the device, then hold **Volume Up + Volume Down + Mute** simultaneously until `=> FASTBOOT mode...` appears on screen.
5. Verify the PC sees it (`fastboot devices`), then run:
   ```bash
   ./fastbrick.sh
   ```
   Type `YES` when prompted. When complete, the device automatically reboots into **TWRP Recovery**.

> **Troubleshooting `fastboot devices` empty**: If neither `fastboot devices` nor `lsusb` shows the device at all, swap your Micro-USB cable first — power/charging cables without data lines are the #1 cause of false failures. (If you ever need a last-resort hardware unbrick, `Mute + Volume Down` at power-on enters MediaTek BROM/USBDL mode, `idVendor=0e8d`.)

### 2. Take a Full Partition Backup over ADB
While in TWRP, stream every critical partition straight to your PC (an on-device TWRP backup often fails due to limited internal storage):

```bash
mkdir -p ~/echo-show-backup && cd ~/echo-show-backup
for p in boot recovery persist MISC dkb expdb kb logo system userdata cache metadata lk_real tee1_real tee2_real; do
  adb exec-out "dd if=/dev/block/platform/bootdevice/by-name/$p" > "${p}.img"
done
```

Optionally verify each image size against `adb shell blockdev --getsize64 /dev/block/platform/bootdevice/by-name/<name>`.

### 3. Flash LineageOS 18.1
1. Download the latest `lineage-18.1-*-UNOFFICIAL-checkers.zip` from [amazon-oss/releases](https://github.com/amazon-oss/releases/releases) (e.g. [`lineage-18.1-checkers-v0.9`](https://github.com/amazon-oss/releases/releases/tag/lineage-18.1-checkers-v0.9)) and verify its SHA256 checksum.
2. Push the ROM zip while still in TWRP:
   ```bash
   adb push lineage-18.1-*-UNOFFICIAL-checkers.zip /sdcard/lineage-18.1.zip
   ```
3. In TWRP: tap **Install** → select `/sdcard/lineage-18.1.zip` → swipe to flash.
4. **After** flashing finishes (not before — formatting wipes `/sdcard`): go to **Wipe → Format Data** and type `yes`.
5. Tap **Reboot → System**.
6. On first boot, complete initial setup (no GApps needed), then:
   - **Settings → About phone** → tap **Build number** 7 times.
   - **Settings → System → Developer options** → enable **USB debugging**.
   - Reconnect to your PC, run `adb devices`, and check **Always allow from this computer** on the RSA prompt.

### 4. Sideload Moonlight
```bash
curl -L -o moonlight.apk \
  https://github.com/moonlight-stream/moonlight-android/releases/latest/download/app-nonRoot-release.apk
adb install moonlight.apk
```

### 5. Test Wired USB RNDIS Networking (Recommended over Wi-Fi)
The Echo Show 5's built-in Wi-Fi chip frequently suffers severe latency spikes and packet loss; USB RNDIS tethering runs over the same Micro-USB cable at `<1 ms` RTT and `0%` loss.

```bash
sudo modprobe usbnet cdc_ether rndis_host
adb shell svc usb setFunctions rndis
ip -br addr
```

Look for a new `enp*u*` / `enx*` interface with an IPv4 address assigned by Android's DHCP server — **note your PC's IP on that interface** (you will enter it in Moonlight later).

> If `modprobe` reports module not found right after a kernel upgrade, reboot into the installed kernel first so `/usr/lib/modules/$(uname -r)` matches.

---

## Part 2 — Linux Host Setup (Hermes-KMS + Isolated Weston)

### 1. Install Host Packages (Arch / CachyOS)
```bash
sudo pacman -S --needed \
  weston python python-pyqt6 python-pyqt6-webengine qt6-declarative \
  android-tools pipewire pipewire-pulse playerctl networkmanager bluez-utils gtk3 \
  ttf-jetbrains-mono-nerd ttf-material-symbols-variable
```

Optional packages for extra tabs/integrations:
- `cava` — 32-bar spectrum visualizer in the Media tab
- `easyeffects` — EQ preset switcher in the Audio tab
- `matugen` / [hypr-vibe](https://github.com/FeiAiJie/hypr-vibe) — live palette and wallpaper sync

### 2. Install Hermes & `hermes-kms`
Follow [MrOz59/Hermes](https://github.com/MrOz59/Hermes) or run its installer script:

```bash
curl -fsSL https://raw.githubusercontent.com/MrOz59/Hermes/main/scripts/install.sh -o /tmp/hermes-install.sh
```

> **If you use `dkms-git` instead of `dkms`**: patch the installer's prerequisite line before running so `pacman` doesn't abort on a conflict:
> ```bash
> sed -i 's/pkg_install base-devel dkms "\$headers"/pkg_install base-devel "$headers"/g' /tmp/hermes-install.sh
> ```

Run `bash /tmp/hermes-install.sh`, answer **Yes** to installing **Hermes-KMS**, and **reboot** so the `hermes_kms` DKMS kernel module loads (`lsmod | grep hermes_kms`).

### 3. Apply the Isolated Weston Patch (Required on Hyprland)
If your Hermes build still short-circuits isolated sessions to `HYPRLAND_HEADLESS` while running under Hyprland (which breaks isolated DRM card allocation and can hang Hyprland on teardown), clone [MrOz59/Hermes](https://github.com/MrOz59/Hermes) with submodules and apply the patch in this repo:

```bash
git clone --recurse-submodules https://github.com/MrOz59/Hermes.git
cd Hermes
git apply /path/to/echo-show-panel/patches/hermes-isolated-weston.patch
makepkg -si
```

*(When rebuilding later in-place, use `makepkg -sif --noprepare` — avoid `--cleanbuild`, which wipes `src/`.)*

### 4. Enable Same-User Isolated Sessions
Running the isolated Weston session as your own desktop UID (still on its own private Hermes-KMS DRM card and seat) gives full touch/focus isolation from Hyprland while letting the panel bridge host PipeWire, MPRIS, and app launches cleanly:

```bash
sudo systemctl disable --now hermes-session-broker.socket hermes-session-broker.service
```

Verify the following are in place (installed by `hermes-kms`):
- Your username is listed in `/etc/hermes/card-broker.allow`.
- `/usr/lib/udev/rules.d/72-hermes-kms-session-seats.rules` assigns private seats (`hermes-kms-1`..`8`) to the virtual KMS cards.
- `/etc/hermes-kms/session-user` contains your desktop UID (e.g. `1000`), and `hermes-kms-seatd@{1..4}.service` are restarted so `/run/hermes-kms-seatd/*/seatd.sock` is owned by `<your-user>:hermes-session`.

> **Important**: Do **not** add your desktop user to the `hermes-session` group to reach `seatd.sock` — Hermes ships `/usr/share/polkit-1/rules.d/10-hermes-session-deny.rules`, which hard-denies **all** polkit actions (including Shutdown, Reboot, Suspend, and mounting disks) for any member of `hermes-session`. Setting `/etc/hermes-kms/session-user` to your UID grants socket access cleanly without polkit side effects.

---

## Part 3 — Install `echo-show-panel`

### 1. User Setup
```bash
git clone https://github.com/FeiAiJie/echo-show-panel.git
cd echo-show-panel
./install.sh
```

This installs:
- `~/.config/echo-panel/` — PyQt6 backend and QML UI
- `~/.local/bin/echo-launch-on-host` — launches apps onto your live Hyprland session (supports both Lua-expression and vanilla `hyprctl dispatch`)
- `~/.local/share/icons/echo-blank/` & `~/.icons/echo-blank/` — generated 16×16 transparent Xcursor theme
- `~/.config/hermes/session-compositors/weston.conf` & `weston.ini.template`
- `~/.config/hermes/hermes.conf` & `apps.json` (only created if absent; existing configs are preserved)

Restart Hermes:
```bash
systemctl --user restart hermes.service
```

### 2. Automated USB RNDIS on Boot & Plug-In (Recommended)
Installs the udev rule (`MODE="0666"` for pre-login coldplug ADB access), systemd unit, and self-recovering `adb` RNDIS script for `idVendor=1949`:

```bash
sudo ./install.sh --system "$USER"
```

*(Pass `--seatd-override` too only if you keep multi-tenant `hermes-session-broker` enabled instead of same-user mode.)*

---

## Part 4 — Pair & Configure Moonlight on the Echo Show 5

1. Make sure ports `47984–48011` (TCP & UDP) are reachable on your host firewall (if enabled).
2. In **Moonlight** on the Echo Show 5, tap **+** and enter your PC's **USB RNDIS IP** manually (do not use Wi-Fi).
3. Tap the PC entry to generate a pairing PIN, then open Hermes's web UI at `https://localhost:47990` on your PC and enter the PIN.
4. Open Moonlight's **Settings** on the Echo Show 5 and set:
   - **Video resolution**: **Native** (`960×480` @ 60 FPS, ~5 Mbps) — eliminates 16:9 black bars
   - **Use touchscreen as a trackpad**: **OFF** — required for 1:1 direct touch
5. Open your paired PC in Moonlight and launch **`ECHOPNL`**.

---

## Customization & Environment Overrides

- **Wallpapers**: Drop `.jpg`/`.png`/`.webp` images into `~/Pictures/Wallpapers/EchoShow/` (falls back to `~/Pictures/Wallpapers/`). Override with `ECHO_WALLPAPER_DIR=/path/to/dir`.
- **Secondary Storage Gauge**: Automatically monitors `/` plus the first mounted drive under `/mnt/`, `/media/`, or `/run/media/$USER/`. Override with `ECHO_STORAGE_MOUNT=/path/to/mount`.
- **Theme Sync**: Automatically reads live palettes from `~/.cache/matugen_theme.json` and `~/.cache/vibe_state.json` when paired with `hypr-vibe`, falling back cleanly to built-in dark theme tokens when run standalone.
- **Optional Quickshell Screensaver**: `optional/quickshell/StarRainScreensaver.qml` is included for setups driving a Hyprland `HEADLESS-*` output via Quickshell instead of the Weston kiosk panel.

---

## Troubleshooting

- **Tapping moves a cursor instead of clicking tiles**: Disable **Use touchscreen as a trackpad** in Moonlight's settings (`checkbox_touchscreen_trackpad = false`).
- **Moonlight returns Error 503 when launching `ECHOPNL`**: Confirm `lsmod | grep hermes_kms` is loaded, `patches/hermes-isolated-weston.patch` was applied before building Hermes, `/etc/hermes/card-broker.allow` contains your username, and `72-hermes-kms-session-seats.rules` exists. Check `journalctl --user -u hermes -f`.
- **USB RNDIS link doesn't come up after reboot**: Inspect `/var/log/echoshow-rndis-autoconf.log`. Confirm the PC's ADB RSA key was accepted with **Always allow** on the Echo Show and that `/etc/udev/rules.d/99-echoshow-rndis.rules` includes `MODE="0666"`.
- **Shutdown / Reboot / Suspend buttons stop working after Hermes-KMS setup**: Check `id` and make sure your desktop user is **not** in the `hermes-session` group (Hermes's `10-hermes-session-deny.rules` blocks all polkit actions for `hermes-session`). Remove yourself with `sudo gpasswd -d "$USER" hermes-session`, write your UID to `/etc/hermes-kms/session-user`, and restart `hermes-kms-seatd@{1..4}.service`.
- **Steam Remote Play VAAPI falls back to software encoding after installing `hermes-kms`**: `hermes-kms` registers a virtual DRM render node that can appear at index `0` in `libdrm`'s `drmGetDevices2()` ahead of your discrete GPU. If you also stream *from* Steam's built-in Remote Play on the same PC, ensure Steam selects your real GPU's `/dev/dri/renderD*` node.

---

## Repository Layout

```text
echo-show-panel/
├── panel/                                # Unified PyQt6 + QML + QtWebEngineQuick app (~/.config/echo-panel/)
│   ├── echo-panel.py
│   ├── browser_cookies.py
│   └── *.qml                             # Panel, Grid, Media, YouTube, Screensaver, System sub-panels
├── hermes/                               # Hermes-KMS & isolated Weston kiosk templates (~/.config/hermes/)
│   ├── hermes.conf.example
│   ├── apps.json.example
│   └── session-compositors/
│       ├── weston.conf.in
│       └── weston.ini.template
├── patches/
│   └── hermes-isolated-weston.patch      # Patchset for MrOz59/Hermes isolated Weston sessions on Hyprland
├── scripts/
│   ├── echo-launch-on-host               # Launches desktop apps on host Hyprland (Lua + vanilla syntax)
│   ├── make-blank-cursor.py              # Generates the 16x16 transparent Xcursor theme (echo-blank)
│   └── echoshow-rndis-autoconf.in        # Hardened USB RNDIS auto-switch script
├── system/                               # Optional udev/systemd files installed via --system
│   ├── 99-echoshow-rndis.rules
│   ├── echoshow-rndis-autoconf.service
│   └── hermes-kms-seatd-override.conf
├── optional/quickshell/
│   └── StarRainScreensaver.qml           # Optional Quickshell screensaver for Hyprland HEADLESS outputs
└── install.sh                            # User and optional system installer
```

---

## Feedback & Contributions

Recommendations, ideas, and feedback are always welcome! If you set up `echo-show-panel` and run into a bug, hit a snag during installation, or want to suggest a feature, please don't hesitate to [open an issue](https://github.com/FeiAiJie/echo-show-panel/issues).

---

## Development Note

This project was developed with AI assistance for architecture, coding, troubleshooting, and documentation, with all features tested and verified live on hardware.

---

## License

Released under the [MIT License](LICENSE) — Copyright (c) 2026 FeiAiJie.
