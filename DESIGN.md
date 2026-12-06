# echo-show-panel — Design & Engineering Architecture

This document covers the [`echo-show-panel`](README.md) structure: hardware constraints tested, approaches that failed, architectural pivots, and performance fixes turning a 2019 **1st Gen Amazon Echo Show 5 (`checkers`, 960×480)** into a zero-focus-stealing touch companion for a Linux/Hyprland desktop.

---

## 1. Core Goal & Requirements

The target was **not** a standalone smart-home dashboard pulling independent web feeds, nor a mirrored copy of an existing monitor. Four requirements shaped every decision:
1. **Extension of the host PC**: Launch desktop apps and Steam games onto main monitors, control host PipeWire/MPRIS/EasyEffects audio, inspect live CPU/GPU/VRAM/thermals/processes, and sync live Vibe/Matugen themes (see [Panel Walkthrough](README.md#panel-walkthrough--architecture)).
2. **100% input and focus isolation**: Tapping the Echo Show 5 must never steal mouse or keyboard focus from games or windows on physical monitors (see [Host Display & Input Isolation](#4-host-display--input-isolation-journey)).
3. **Zero compositor instability**: Connecting, disconnecting, or exiting the stream on the Echo Show must never hang or freeze Hyprland.
4. **Low latency and negligible host CPU overhead**: Smooth 60 FPS touch interaction over [wired USB RNDIS](#3-transport-evolution-wi-fi--self-healing-usb-rndis) without burning host CPU on [software 3D emulation](#cutting-host-cpu-usage-by-30-90--0-idle).

---

## 2. Why Not Native Linux on the Echo Show 5?

Before settling on [LineageOS 18.1](README.md#3-flash-lineageos-181) + [Moonlight](README.md#4-sideload-moonlight) streaming, on-device Linux options for `amazon-checkers` (MediaTek MT8163, Mali-T720) were evaluated and ruled out:

- **postmarketOS / Nura (`amazon-checkers`)**: Lives under `device/downstream/` on a vendor **4.9.77** kernel (`CONFIG_DRM_MEDIATEK` is not set). There is no DRM/KMS display driver — only legacy `/dev/fb0`. Although Mali-T720 is Panfrost-capable on mainline Linux (5.2+), Panfrost cannot run without a DRM/KMS driver to bind to, making Wayland compositors (`sway`) or Quickshell impossible on-device without mainline kernel display driver bring-up.
- **TarsOS**: Confirmed the kernel 4.9 `/dev/fb0` ceiling — bypasses Wayland/X11 entirely and draws directly to `/dev/fb0` via Python/Pillow without 3D GPU or Bluetooth support.
- **TECHO5**: Standalone Alpine/Go appliance focused on Home Assistant and Cast/AirPlay — ruled out by scope rather than feasibility, since the target required tight host-PC integration rather than an isolated appliance.

**Decision:** [Unlock the bootloader](README.md#1-unlock-the-bootloader--install-twrp-amonet-checkers) with `amonet-checkers`, stream a [full 15-partition backup over ADB](README.md#2-take-a-full-partition-backup-over-adb) (on-device TWRP backups exhaust internal storage), flash GApps-less [**LineageOS 18.1 (`checkers`)**](README.md#3-flash-lineageos-181), and sideload [**Moonlight Android (non-root)**](README.md#4-sideload-moonlight).

---

## 3. Transport Evolution: Wi-Fi → Self-Healing USB RNDIS

Early streaming tests over a healthy home LAN produced `Initial Ping Timeout` and `RTSP handshake failed` errors. Measuring the link isolated the Echo Show 5's 2019 Wi-Fi chip at **267–1620 ms RTT with ~25% packet loss** — tripping GameStream's tight UDP handshake timers regardless of host config.

**Decision:** Bypass Wi-Fi completely using [**USB RNDIS tethering**](README.md#5-test-wired-usb-rndis-networking-recommended-over-wi-fi) (`svc usb setFunctions rndis`) over the same Micro-USB data cable already connected for ADB, dropping RTT to **`<1 ms` with `0%` packet loss**.

Two recurring boot-time reliability bugs were caught and hardened in [`scripts/echoshow-rndis-autoconf.in`](scripts/echoshow-rndis-autoconf.in) and [`system/99-echoshow-rndis.rules`](system/99-echoshow-rndis.rules) (installed via [`install.sh --system`](README.md#2-automated-usb-rndis-on-boot--plug-in-recommended)):
1. **Wedged post-boot ADB daemon:** After reboots, `adb devices` occasionally reported `no permissions` even with valid ACLs until the PC-side ADB server was restarted. [`echoshow-rndis-autoconf.in`](scripts/echoshow-rndis-autoconf.in) runs `adb kill-server && adb start-server` upfront and performs a second restart retry if authorization takes longer than 15 seconds.
2. **Pre-login udev ACL race:** At system coldplug (before desktop login), `systemd-logind`'s `uaccess` rule has not yet attached a user POSIX ACL to `/dev/bus/usb/*`, leaving the USB node `0664 root:root` and causing [`echoshow-rndis-autoconf.service`](system/echoshow-rndis-autoconf.service) to fail before login. Adding `MODE="0666"` to [`99-echoshow-rndis.rules`](system/99-echoshow-rndis.rules) for `idVendor=1949` eliminated cold-boot RNDIS failures.

---

## 4. Host Display & Input Isolation Journey

Four host streaming architectures were tested before arriving at the final [Hermes-KMS isolated Weston](#attempt-4-final-architecture--hermes-kms-isolated-weston-kiosk) design:

### Attempt 1 — Second Apollo Instance + Hyprland Headless Output (Rejected)
- **Global `output_name` and shared state traps:** Running a second co-located Apollo instance required isolating `file_apps`, `file_state`, and `credentials_file` and avoiding custom port offsets (which leaked RTSP sub-channels back to default ports).
- **Hard blockers:** Apollo's virtual-display subsystem (`always_use_virtual_display`, `headless_mode`) is Windows-only, its `output_name` matcher ignored Hyprland `HEADLESS-*` outputs and fell back to the primary monitor, and `prep-cmd` triggered a protocol bug (`Missing mandatory field: gamesession`).

### Attempt 2 — `MrOz59/Hermes` + Hyprland Headless Output (Partially Worked, Structurally Flawed)
Hermes implemented native Hyprland headless-output creation (`HEADLESS-N`) and solved output targeting, but exposed two fundamental issues:
1. **Single-seat input stealing:** Hyprland has one input seat. Synthetic touch events injected by Hermes routed through that global seat regardless of which output was captured — tapping the Echo Show clicked active windows on the main desktop.
2. **Compositor teardown freezes:** Exiting a `virtual-display: true` session from Moonlight triggered `[VDISPLAY] Removing virtual display` and intermittently hung Hyprland's single-threaded compositor (exacerbated by Quickshell layer-shell bars mapping onto ephemeral `HEADLESS-*` outputs and Hermes pinning `position = "auto"` during output creation).

### Attempt 3 — `wayvnc` + AVNC (Interim Fallback)
Capturing a persistent headless output via `wayvnc` avoided virtual-display teardown hangs, proving the concept stable, but still shared Hyprland's single input seat — failing [Requirement #2](#1-core-goal--requirements) (focus isolation).

### Attempt 4 (Final Architecture) — Hermes-KMS Isolated Weston Kiosk
Running a dedicated **Weston kiosk (`weston --shell=kiosk`)** (configured via [`weston.conf.in`](hermes/session-compositors/weston.conf.in) and [`weston.ini.template`](hermes/session-compositors/weston.ini.template)) on a private **`hermes_kms` DRM card and seat (`hermes-kms-N`)** completely decouples Echo Show rendering and touch input from Hyprland.

Why Weston instead of `gamescope`? `gamescope` is wlroots-based, and wlroots hardcodes `seat0` rather than accepting a private `--seat` argument.

Getting Hermes-KMS isolated Weston running cleanly on Hyprland required three upstream patches maintained in the [FeiAiJie/Hermes](https://github.com/FeiAiJie/Hermes) fork (also mirrored in [`patches/hermes-isolated-weston.patch`](patches/hermes-isolated-weston.patch), see [Hermes Fork Setup](README.md#3-build-the-patched-hermes-fork-required-on-hyprland)):
1. **`src/platform/linux/virtual_display.cpp`**: `selected_backend()` previously short-circuited unconditionally to `HYPRLAND_HEADLESS` whenever Hyprland was running, ignoring `virtual_display_backend = hermes_kms` even for isolated sessions (causing Moonlight `Error 503` with an empty `drm_device_path`). Patched to honor `hermes_kms` when `isolated_session == true`.
2. **`tools/hermes-session-broker.cpp`**: Added `Requires=/After=user-runtime-dir@<uid>.service` and journald stdout/stderr logging to transient session units so Weston never races runtime-dir creation or exits silently.
3. **`src_assets/linux/misc/session-compositors/weston.conf`**: Switched `weston` to the explicit `/usr/bin/weston` path and dropped `--log={log}` so compositor output routes cleanly to journald under `systemd-run`.

#### Same-User Isolated Sessions & the `hermes-session` Polkit Trap
While multi-tenant broker accounts (`hermes-s01`, with [`hermes-kms-seatd-override.conf`](system/hermes-kms-seatd-override.conf)) worked after patching, disabling `hermes-session-broker` and running the isolated Weston session under the desktop user's own UID (still on a private DRM card and private `hermes-kms-N` seat) gave both 100% input isolation and clean host PipeWire/MPRIS/Hyprland bridging (see [Same-User Setup](README.md#4-enable-same-user-isolated-sessions)).

**Polkit discovery:** Hermes ships `/usr/share/polkit-1/rules.d/10-hermes-session-deny.rules`, which denies every polkit action (`power-off`, `reboot`, `suspend`, disk mounting) for any member of the `hermes-session` group. Adding the desktop user to `hermes-session` to reach `/run/hermes-kms-seatd/*/seatd.sock` silently breaks desktop Shutdown/Reboot/Suspend. Writing the desktop UID (e.g. `1000`) to `/etc/hermes-kms/session-user` lets `seatd` own the socket as `<desktop-user>:hermes-session` without placing the desktop user in `hermes-session` (see [Troubleshooting](README.md#polkit-session-trap)).

---

## 5. Panel Application Design & 30× CPU Reduction

### Pivot: Quickshell → Unified PyQt6 + QML + `QtWebEngineQuick`
An initial panel design targeted Quickshell, but Quickshell cannot embed `QtWebEngine` (`FATAL: Argument list is empty...`). Pivoting to a single unified **PyQt6 + QML + `QtWebEngineQuick`** kiosk application ([`panel/echo-panel.py`](panel/echo-panel.py) + 14 QML views under [`panel/`](panel/Panel.qml)) kept Qt Quick's declarative UI and glass aesthetics while enabling native embedded YouTube ([`PanelYouTube.qml`](panel/PanelYouTube.qml)), SQLite cookie snapshots ([`panel/browser_cookies.py`](panel/browser_cookies.py)), and direct Python bridges for PipeWire, MPRIS, NetworkManager, BlueZ, and Hyprland.

### Cutting Host CPU Usage by ~30× (`~90%` → `0%` Idle)
Because `hermes_kms` exposes a KMS-only virtual card with no 3D GPU render node, Weston's default GL renderer and Qt Quick's OpenGL scene graph both fell back to 16-thread CPU `llvmpipe`, burning ~90% combined CPU rendering a static touch screen. Five optimizations dropped usage by ~30×:
1. **Pixman compositor:** Switched Weston to `--renderer=pixman` in [`weston.conf.in`](hermes/session-compositors/weston.conf.in) and dropped unused `--xwayland`.
2. **Software dirty-rect Qt Quick:** Enabled `QT_QUICK_BACKEND=software` in [`echo-panel.py`](panel/echo-panel.py) so Qt only repaints changed regions.
3. **Bounded Chromium rasterization:** Capped `QtWebEngine` raster threads (`--num-raster-threads=2`) and froze the view (`LifecycleState.Frozen`) whenever [`PanelYouTube.qml`](panel/PanelYouTube.qml) is hidden and silent.
4. **View-gated polling:** System telemetry ([`SysUsage.qml`](panel/SysUsage.qml)), workspace ([`SysWorkspaces.qml`](panel/SysWorkspaces.qml)), audio ([`SysAudio.qml`](panel/SysAudio.qml)), and network ([`SysNetBt.qml`](panel/SysNetBt.qml)) pollers run only while their specific sub-panel is active; Cava in [`PanelMedia.qml`](panel/PanelMedia.qml) stops automatically when hidden or paused.
5. **Lightweight 20 FPS screensaver:** [`PanelScreensaver.qml`](panel/PanelScreensaver.qml) runs at 20 FPS with burn-in-safe clock drift (~1–2% CPU active, ~0% on static tabs) and automatically inhibits while YouTube is audible or fullscreen.

### Host Bridges & Touch Ergonomics
- **Host App Launches ([`scripts/echo-launch-on-host`](scripts/echo-launch-on-host))**: Discovers the live `HYPRLAND_INSTANCE_SIGNATURE` and launches selected `.desktop` entries via `gtk-launch` directly on the main desktop (supporting both Lua-expression and vanilla `hyprctl dispatch` syntax).
- <a id="echo-show-speaker-tunnel"></a>**Echo Show 5 Speaker PipeWire Tunnel**: [`echo-panel.py`](panel/echo-panel.py) captures Hermes's isolated session PulseAudio socket at startup and loads a host `module-tunnel-sink` (`Echo Show 5 Speaker`), cleanly unloading it on exit so any host audio stream can route out of the Echo Show over the USB Moonlight Opus link (see [PipeWire Speaker](README.md#echo-show-5-as-a-pc-pipewire-speaker)).
- <a id="hidden-touch-cursor"></a>**Hidden Touch Cursor**: [`scripts/make-blank-cursor.py`](scripts/make-blank-cursor.py) procedurally generates a 16×16 transparent Xcursor theme (`echo-blank`, avoiding committed binary cursor blobs), paired with Qt's `BlankCursor` and injected `cursor: none !important` CSS in [`PanelYouTube.qml`](panel/PanelYouTube.qml).
- <a id="direct-touch-settings"></a>**Direct 1:1 Touch**: Moonlight must be set to **Native** (`960×480`) resolution with **Use touchscreen as a trackpad: OFF** (`checkbox_touchscreen_trackpad = false`) (see [Moonlight Setup](README.md#part-4--pair--configure-moonlight-on-the-echo-show-5)).

---

## 6. Known Host Interaction: `hermes-kms` DRM Render-Node Ordering

Loading `hermes_kms` registers a virtual DRM render node that can appear at index `0` in `libdrm`'s `drmGetDevices2()` ahead of a discrete GPU. Applications that blindly pick `drmGetDevices2()[0]` (such as Steam's Linux VAAPI streaming encoder) fail to initialize hardware encoding on `hermes-kms` and fall back to software encoding (see [Troubleshooting](README.md#drm-render-node-ordering)). If an `LD_PRELOAD` `dlsym` shim is used to reorder `drmGetDevices2()` for Steam on the same host, it must tail-call chain `dlsym` to the next unversioned `dlsym` in `LD_PRELOAD` (rather than jumping directly to `dlvsym(RTLD_NEXT, "dlsym", "GLIBC_2.34")`), otherwise Steam's `gameoverlayrenderer.so` never initializes its internal `real_close` pointer and `close()` becomes a no-op in launched games.
