# echo-show-panel — Design & Engineering Journey

This document records the hardware research, dead ends, architectural pivots, and performance fixes behind `echo-show-panel` — turning a 2019 **1st Gen Amazon Echo Show 5 (`checkers`, 960×480)** into a zero-focus-stealing touch companion for a Linux/Hyprland desktop.

---

## 1. Core Goal & Hard Requirements

The goal was **not** a standalone smart-home dashboard pulling independent web feeds, nor a mirrored copy of an existing monitor. Four non-negotiable requirements shaped every engineering choice:
1. **Personal extension of the host PC**: Launch desktop apps and Steam games onto the main monitors, control host PipeWire/MPRIS/EasyEffects audio, inspect live CPU/GPU/VRAM/thermals/processes, and sync live Vibe/Matugen themes.
2. **100% input and focus isolation**: Tapping the Echo Show 5 must *never* steal mouse or keyboard focus from games or windows on the physical monitors.
3. **Zero compositor instability**: Connecting, disconnecting, or exiting the stream on the Echo Show must never hang or freeze Hyprland.
4. **Low latency and negligible host CPU overhead**: Smooth 60 FPS touch interaction without burning CPU on software 3D emulation.

---

## 2. Why Not Native Linux on the Echo Show 5?

Before settling on LineageOS + Moonlight streaming, every on-device Linux path for `amazon-checkers` (MediaTek MT8163, Mali-T720) was investigated and ruled out:

- **postmarketOS / Nura (`amazon-checkers`)**: Lives under `device/downstream/` on a vendor **4.9.77** kernel (`CONFIG_DRM_MEDIATEK` is not set). There is no DRM/KMS display driver — only legacy `/dev/fb0`. Although Mali-T720 is Panfrost-capable on mainline Linux (5.2+), Panfrost cannot run without a DRM/KMS driver to bind to, which makes running Wayland compositors (`sway`) or Quickshell on-device impossible without first doing mainline kernel display driver bring-up.
- **TarsOS**: Independently confirmed the kernel 4.9 `/dev/fb0` ceiling — it bypasses Wayland/X11 entirely and draws directly to `/dev/fb0` via Python/Pillow, without 3D GPU or Bluetooth support.
- **TECHO5**: A polished standalone Alpine/Go appliance focused on Home Assistant and Cast/AirPlay — ruled out by intent rather than feasibility, since the goal was tight host-PC integration rather than an isolated appliance.

**Decision:** Unlock the bootloader with `amonet-checkers`, stream a full 15-partition backup over ADB (on-device TWRP backups exhaust internal storage), flash GApps-less **LineageOS 18.1 (`checkers`)**, and sideload **Moonlight Android (non-root)**.

---

## 3. Transport Evolution: Wi-Fi → Self-Healing USB RNDIS

Early streaming tests over a healthy home LAN produced `Initial Ping Timeout` and `RTSP handshake failed` errors. Measuring the link directly isolated the Echo Show 5's 2019 Wi-Fi chip at **267–1620 ms RTT with ~25% packet loss** — blowing GameStream's tight UDP handshake timers regardless of host config.

**Decision:** Bypass Wi-Fi completely using **USB RNDIS tethering** (`svc usb setFunctions rndis`) over the same Micro-USB data cable already connected for ADB, dropping RTT to **`<1 ms` with `0%` packet loss**.

Two recurring boot-time reliability bugs were caught and hardened in `scripts/echoshow-rndis-autoconf.in` and `system/99-echoshow-rndis.rules`:
1. **Wedged post-boot ADB daemon:** After reboots, `adb devices` occasionally reported `no permissions` even with valid ACLs until the PC-side ADB server was restarted. `echoshow-rndis-autoconf` now runs `adb kill-server && adb start-server` upfront and performs a second restart retry if authorization takes longer than 15 seconds.
2. **Pre-login udev ACL race:** At system coldplug (before desktop login), `systemd-logind`'s `uaccess` rule has not yet attached a user POSIX ACL to `/dev/bus/usb/*`, leaving the USB node `0664 root:root` and causing the udev-triggered service to fail before login. Adding `MODE="0666"` to `99-echoshow-rndis.rules` for `idVendor=1949` eliminated cold-boot RNDIS failures completely.

---

## 4. Host Display & Input Isolation Journey

Four host streaming architectures were tested before arriving at the final Hermes-KMS isolated Weston design:

### Attempt 1 — Second Apollo Instance + Hyprland Headless Output (Rejected)
- **Global `output_name` and shared state traps:** Running a second co-located Apollo instance required explicitly isolating `file_apps`, `file_state`, and `credentials_file` and avoiding custom port offsets (which leaked RTSP sub-channels back to default ports).
- **Hard blockers:** Apollo's virtual-display subsystem (`always_use_virtual_display`, `headless_mode`) is Windows-only, its `output_name` matcher ignored Hyprland `HEADLESS-*` outputs and silently fell back to the primary monitor, and `prep-cmd` triggered a protocol bug (`Missing mandatory field: gamesession`).

### Attempt 2 — `MrOz59/Hermes` + Hyprland Headless Output (Partially Worked, Structurally Flawed)
Hermes genuinely implemented native Hyprland headless-output creation (`HEADLESS-N`) and solved output targeting immediately, but exposed two fundamental issues:
1. **Single-seat input stealing:** Hyprland has one input seat. Synthetic touch events injected by Hermes routed through that global seat regardless of which output was captured — tapping the Echo Show clicked active windows on the main desktop.
2. **Compositor teardown freezes:** Exiting a `virtual-display: true` session from Moonlight triggered `[VDISPLAY] Removing virtual display` and intermittently hung Hyprland's single-threaded compositor (exacerbated by Quickshell layer-shell bars mapping onto ephemeral `HEADLESS-*` outputs and Hermes pinning `position = "auto"` during output creation).

### Attempt 3 — `wayvnc` + AVNC (Interim Fallback)
Capturing a persistent headless output via `wayvnc` avoided virtual-display teardown hangs, proving the concept stable, but still shared Hyprland's single input seat — failing Requirement #2 (true focus isolation).

### Attempt 4 (Final Architecture) — Hermes-KMS Isolated Weston Kiosk
Running a dedicated **Weston kiosk (`weston --shell=kiosk`)** on a private **`hermes_kms` DRM card and seat (`hermes-kms-N`)** completely decouples Echo Show rendering and touch input from Hyprland.

Why Weston instead of `gamescope`? `gamescope` is wlroots-based, and wlroots hardcodes `seat0` rather than accepting a private `--seat` argument.

Getting Hermes-KMS isolated Weston running cleanly on Hyprland required three upstream patches (`patches/hermes-isolated-weston.patch`):
1. **`src/platform/linux/virtual_display.cpp`**: `selected_backend()` previously short-circuited unconditionally to `HYPRLAND_HEADLESS` whenever Hyprland was running, ignoring `virtual_display_backend = hermes_kms` even for isolated sessions (causing Moonlight `Error 503` with an empty `drm_device_path`). Patched to honor `hermes_kms` when `isolated_session == true`.
2. **`tools/hermes-session-broker.cpp`**: Added `Requires=/After=user-runtime-dir@<uid>.service` and journald stdout/stderr logging to transient session units so Weston never races runtime-dir creation or exits silently.
3. **`src/process.cpp`**: Staged separate-UID `weston.ini` assets under `/tmp/hermes-<uid>/sessions/` (`0755`) instead of `/run/user/<host_uid>` (`0700`) to avoid `EACCES`.

#### Same-User Isolated Sessions & the `hermes-session` Polkit Trap
While multi-tenant broker accounts (`hermes-s01`) worked after patching, disabling `hermes-session-broker` and running the isolated Weston session under the desktop user's own UID (still on a private DRM card and private `hermes-kms-N` seat!) gave both 100% input isolation and clean host PipeWire/MPRIS/Hyprland bridging.

**Critical security/polkit discovery:** Hermes ships `/usr/share/polkit-1/rules.d/10-hermes-session-deny.rules`, which denies *every* polkit action (`power-off`, `reboot`, `suspend`, disk mounting) for any user in the `hermes-session` group. Adding the desktop user to `hermes-session` to reach `/run/hermes-kms-seatd/*/seatd.sock` silently breaks desktop Shutdown/Reboot/Suspend. The proper mechanism is writing the desktop UID (e.g. `1000`) to `/etc/hermes-kms/session-user` so `seatd` owns the socket as `<desktop-user>:hermes-session` without placing the desktop user in `hermes-session`.

---

## 5. Panel Application Design & 30× CPU Reduction

### Pivot: Quickshell → Unified PyQt6 + QML + `QtWebEngineQuick`
An initial panel design targeted Quickshell, but Quickshell cannot embed `QtWebEngine` (`FATAL: Argument list is empty...`). Pivoting to a single unified **PyQt6 + QML + `QtWebEngineQuick`** kiosk application (`panel/echo-panel.py` + 14 QML views) kept Qt Quick's declarative UI and glass aesthetics while enabling native embedded YouTube, SQLite cookie snapshots, and direct Python bridges for PipeWire, MPRIS, NetworkManager, BlueZ, and Hyprland.

### Cutting Host CPU Usage by ~30× (`~90%` → `0%` Idle)
Because `hermes_kms` exposes a KMS-only virtual card with no 3D GPU render node, Weston's default GL renderer and Qt Quick's OpenGL scene graph both fell back to 16-thread CPU `llvmpipe`, burning ~90% combined CPU just rendering a static touch screen. Five targeted optimizations dropped usage by ~30×:
1. **Pixman compositor:** Switched Weston to `--renderer=pixman` and dropped unused `--xwayland`.
2. **Software dirty-rect Qt Quick:** Enabled `QT_QUICK_BACKEND=software` so Qt only repaints changed regions.
3. **Bounded Chromium rasterization:** Capped `QtWebEngine` raster threads (`--num-raster-threads=2`) and froze the view (`LifecycleState.Frozen`) whenever the YouTube tab is hidden and silent.
4. **View-gated polling:** System telemetry, workspace, audio, and network pollers run *only* while their specific sub-panel is active; Cava stops automatically when hidden or paused.
5. **Lightweight 20 FPS screensaver:** `PanelScreensaver.qml` runs at 20 FPS with burn-in-safe clock drift (~1–2% CPU active, ~0% on static tabs) and automatically inhibits while YouTube is audible or fullscreen.

### Host Bridges & Touch Ergonomics
- **Host App Launches (`scripts/echo-launch-on-host`)**: Discovers the live `HYPRLAND_INSTANCE_SIGNATURE` and launches selected `.desktop` entries via `gtk-launch` directly on the main desktop (supporting both Lua-expression and vanilla `hyprctl dispatch` syntax).
- **Echo Show 5 Speaker PipeWire Tunnel**: Captures Hermes's isolated session PulseAudio socket at startup and loads a host `module-tunnel-sink` (`Echo Show 5 Speaker`), cleanly unloading it on exit so any host audio stream can play out of the Echo Show over the USB Moonlight Opus link.
- **Hidden Touch Cursor**: `scripts/make-blank-cursor.py` procedurally generates a 16×16 transparent Xcursor theme (`echo-blank`, avoiding committed binary cursor blobs), paired with Qt's `BlankCursor` and injected `cursor: none !important` CSS in YouTube.
- **Direct 1:1 Touch**: Moonlight must be set to **Native** (`960×480`) resolution with **Use touchscreen as a trackpad: OFF** (`checkbox_touchscreen_trackpad = false`).

---

## 6. Known Host Interaction: `hermes-kms` DRM Render-Node Ordering

Loading `hermes_kms` registers a virtual DRM render node that can appear at index `0` in `libdrm`'s `drmGetDevices2()` ahead of a discrete GPU. Applications that blindly pick `drmGetDevices2()[0]` (such as Steam's Linux VAAPI streaming encoder) will fail to initialize hardware encoding on `hermes-kms` and fall back to software encoding. If you use an `LD_PRELOAD` `dlsym` shim to reorder `drmGetDevices2()` for Steam on the same host, make sure it tail-call chains `dlsym` to the next unversioned `dlsym` in `LD_PRELOAD` (rather than jumping directly to `dlvsym(RTLD_NEXT, "dlsym", "GLIBC_2.34")`), otherwise Steam's `gameoverlayrenderer.so` never initializes its internal `real_close` pointer and `close()` becomes a no-op in launched games.
