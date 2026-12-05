#!/usr/bin/env python3
"""Unified Echo Show 5 Panel (Apps, Games, Media, embedded YouTube).

Runs as a single fullscreen QML + QtWebEngineQuick window inside Hermes's
isolated Weston kiosk-shell while bridging:
- App/Game launches -> host Hyprland display (echo-launch-on-host)
- Audio + MPRIS + Cava -> host PipeWire/PulseAudio & D-Bus session bus
- YouTube credentials + adblock -> safe snapshot of host qutebrowser profile
"""
import atexit
import configparser
import glob
import json
import os
import random
import re
import signal
import sqlite3
import subprocess
import sys
import threading
import time
from pathlib import Path

HOST_UID = os.getuid()
HOST_RUN = f"/run/user/{HOST_UID}"
HOST_PULSE_SERVER = f"unix:{HOST_RUN}/pulse/native"

# Capture Hermes's isolated session audio endpoint BEFORE redirecting our own
# audio to the host PipeWire server, so we can bridge it as a selectable
# "Echo Show 5 Speaker" output sink on the host PC.
SESSION_PULSE_SERVER = os.environ.get("PULSE_SERVER", "")
SESSION_PULSE_SINK = os.environ.get("PULSE_SINK", "")

# Preserve XDG_RUNTIME_DIR & WAYLAND_DISPLAY for Weston, while pointing audio
# and D-Bus (MPRIS + keyring) at the host desktop session.
os.environ["PULSE_SERVER"] = HOST_PULSE_SERVER
os.environ["PIPEWIRE_RUNTIME_DIR"] = HOST_RUN
os.environ["PIPEWIRE_REMOTE"] = "pipewire-0"
os.environ["DBUS_SESSION_BUS_ADDRESS"] = f"unix:path={HOST_RUN}/bus"
os.environ["QT_QPA_PLATFORM"] = "wayland"
# hermes_kms has no 3D GPU render node, so OpenGL falls back to 16-thread CPU
# llvmpipe (~50% CPU). Qt Quick's dirty-rect 2D software backend cuts CPU ~15x.
os.environ["QT_QUICK_BACKEND"] = "software"
os.environ["XCURSOR_THEME"] = "echo-blank"
os.environ["XCURSOR_SIZE"] = "16"
os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
os.environ.setdefault(
    "QTWEBENGINE_CHROMIUM_FLAGS",
    "--autoplay-policy=no-user-gesture-required --touch-events=enabled --enable-features=OverlayScrollbar --num-raster-threads=2 --renderer-process-limit=2",
)

from PyQt6.QtCore import (
    QEvent,
    QFileSystemWatcher,
    QObject,
    QProcess,
    QProcessEnvironment,
    QSize,
    Qt,
    QTimer,
    QUrl,
    pyqtProperty,
    pyqtSignal,
    pyqtSlot,
)
from PyQt6.QtGui import QColor, QGuiApplication, QIcon, QImage
from PyQt6.QtQml import QQmlApplicationEngine
from PyQt6.QtQuick import QQuickImageProvider
from PyQt6.QtWebEngineCore import (
    QWebEngineScript,
    QWebEngineUrlRequestInterceptor,
)
from PyQt6.QtWebEngineQuick import QQuickWebEngineProfile, QtWebEngineQuick

import browser_cookies

HOME = Path.home()
PANEL_DIR = HOME / ".config" / "echo-panel"
WALLPAPER_DIR = Path(
    os.environ.get("ECHO_WALLPAPER_DIR", str(HOME / "Pictures" / "Wallpapers" / "EchoShow"))
).expanduser()
FALLBACK_WALLPAPER_DIR = HOME / "Pictures" / "Wallpapers"
VIBE_STATE = HOME / ".cache" / "vibe_state.json"
VIBE_MEDIA = HOME / ".cache" / "vibe_media_state.json"
VIBE_CURRENT = HOME / ".cache" / "current_vibe"
VIBE_OVERRIDE = HOME / ".cache" / "vibe_manual_override"
VIBE_RGB_TOGGLES = HOME / ".cache" / "vibe_rgb_toggles.json"
MATUGEN_STATE = HOME / ".cache" / "matugen_theme.json"
MATUGEN_BIN = HOME / ".local" / "bin" / "matugen-theme"
VIBE_MANAGER_BIN = HOME / ".config" / "hypr" / "scripts" / "vibe-manager"
VIBE_WALLPAPER_POOL_BIN = HOME / ".config" / "hypr" / "scripts" / "vibe-wallpaper-pool"
RICECTL_BIN = HOME / ".config" / "hypr" / "scripts" / "ricectl"
EASYEFFECTS_OUT_DIR = HOME / ".local" / "share" / "easyeffects" / "output"
PREFS_PATH = HOME / ".cache" / "echo_panel_prefs.json"
TIME_SETTINGS_PATH = HOME / ".cache" / "time_settings.json"
QUICKSHELL_BAR_JSON = HOME / ".config" / "quickshell" / "bar.json"
WEATHER_CONF_PATH = HOME / ".config" / "hypr" / "weather-vibes.conf"
QUTE_DIR = HOME / ".local" / "share" / "qutebrowser"
QUTE_COOKIES = QUTE_DIR / "webengine" / "Cookies"
QUTE_BLOCKED = QUTE_DIR / "blocked-hosts"
YT_PROFILE_DIR = HOME / ".local" / "share" / "echo-youtube"
YT_STORAGE_DIR = YT_PROFILE_DIR / "storage"
YT_CACHE_DIR = YT_PROFILE_DIR / "cache"
LAUNCH_HELPER = HOME / ".local" / "bin" / "echo-launch-on-host"

HIDDEN_IDS = {
    "apollo",
    "io.github.mroz59.Hermes",
    "io.github.mroz59.Hermes.GameMode",
    "io.github.loot.loot",
    "nak-nxm-handler",
    "uuctl",
    "limine-snapper-restore",
    "jconsole-java-openjdk",
    "java-java-openjdk",
    "jshell-java-openjdk",
    "yazi",
}

DEFAULT_AD_HOSTS = {
    "doubleclick.net",
    "googlesyndication.com",
    "googleadservices.com",
    "adservice.google.com",
    "pagead2.googlesyndication.com",
    "static.doubleclick.net",
}

YOUTUBE_CLEANUP_JS = r"""
(function() {
  const host = document.head || document.documentElement;
  if (!host) return;

  if (!document.getElementById('echo-yt-clean')) {
    const style = document.createElement('style');
    style.id = 'echo-yt-clean';
    style.textContent = `
      html, body {
        user-select: none !important;
        -webkit-user-select: none !important;
        overscroll-behavior-y: contain !important;
      }
      *, *::before, *::after {
        cursor: none !important;
      }

      /* Top masthead: hamburger, logo, search, mic, create, notifications, profile */
      ytd-masthead,
      #masthead-container,
      #masthead,
      #frosted-glass {
        display: none !important;
        height: 0 !important;
        min-height: 0 !important;
      }

      /* Homepage category filter chips ("top selections") & promo/premium banners */
      ytd-feed-filter-chip-bar-renderer,
      #chips-wrapper,
      ytd-rich-grid-renderer > #header,
      ytd-banner-promo-renderer,
      ytd-primetime-promo-renderer,
      ytd-statement-banner-renderer,
      ytd-mealbar-promo-renderer,
      ytd-brand-video-singleton-renderer,
      ytd-feed-nudge-renderer,
      #big-yoodle {
        display: none !important;
        height: 0 !important;
        min-height: 0 !important;
      }

      /* Left rail: Home, Shorts, Subscriptions, You icons + slide-out drawer */
      ytd-mini-guide-renderer,
      #mini-guide,
      ytd-guide-renderer,
      #guide,
      tp-yt-app-drawer,
      #scrim {
        display: none !important;
        width: 0 !important;
        min-width: 0 !important;
      }

      /* Reclaim top & left space cleanly */
      ytd-app,
      ytd-app[mini-guide-visible],
      ytd-app[guide-persistent-and-visible] {
        --ytd-masthead-height: 0px !important;
        --ytd-mini-guide-width: 0px !important;
        --app-drawer-width: 0px !important;
      }
      ytd-page-manager,
      #page-manager {
        margin-top: 0 !important;
        margin-left: 0 !important;
        padding-top: 0 !important;
      }
      ytd-browse[page-subtype="home"] #primary,
      ytd-browse #contents.ytd-rich-grid-renderer {
        padding-left: 8px !important;
        padding-right: 8px !important;
        padding-top: 8px !important;
        margin-left: 0 !important;
      }

      /* Hide right-side sidebar/recommendations on video watch pages and expand player full width */
      ytd-watch-flexy #secondary,
      ytd-watch-flexy #secondary-inner,
      ytd-watch-flexy #related,
      ytd-watch-flexy #panels {
        display: none !important;
        width: 0 !important;
        min-width: 0 !important;
      }
      ytd-watch-flexy #columns {
        max-width: 100% !important;
        padding: 0 !important;
        margin: 0 !important;
        display: block !important;
      }
      ytd-watch-flexy #primary {
        max-width: 100% !important;
        width: 100% !important;
        min-width: 0 !important;
        padding: 0 6px !important;
        margin: 0 !important;
      }
      ytd-watch-flexy #player,
      ytd-watch-flexy #player-container-outer,
      ytd-watch-flexy #player-container-inner {
        max-width: 100% !important;
        width: 100% !important;
      }

      .ytp-ad-overlay-container,
      ytd-ad-slot-renderer,
      ytd-promoted-sparkles-web-renderer {
        display: none !important;
      }
    `;
    host.appendChild(style);
  }

  if (window.__echoYtHandlersInstalled) return;
  window.__echoYtHandlersInstalled = true;

  // Smooth touch/pointer drag-to-scroll with momentum, without breaking video player controls.
  let dragging = false;
  let moved = false;
  let startY = 0;
  let lastY = 0;
  let lastT = 0;
  let velocity = 0;
  let rafId = 0;
  let suppressClickUntil = 0;

  function stopMomentum() {
    if (rafId) {
      cancelAnimationFrame(rafId);
      rafId = 0;
    }
  }

  function startMomentum() {
    stopMomentum();
    let v = velocity;
    function step() {
      if (Math.abs(v) < 0.4) {
        rafId = 0;
        return;
      }
      window.scrollBy(0, v);
      v *= 0.92;
      rafId = requestAnimationFrame(step);
    }
    if (Math.abs(v) > 1.5) {
      rafId = requestAnimationFrame(step);
    }
  }

  function inPlayerControls(target) {
    return target && target.closest && target.closest('.ytp-chrome-bottom, .ytp-progress-bar-container, input, textarea, button');
  }

  window.addEventListener('pointerdown', (e) => {
    if (e.button !== 0 || inPlayerControls(e.target)) return;
    stopMomentum();
    dragging = true;
    moved = false;
    startY = lastY = e.clientY;
    lastT = performance.now();
    velocity = 0;
  }, { capture: true, passive: true });

  window.addEventListener('pointermove', (e) => {
    if (!dragging) return;
    const now = performance.now();
    const dy = lastY - e.clientY;
    if (!moved && Math.abs(e.clientY - startY) > 10) {
      moved = true;
    }
    if (moved) {
      window.scrollBy(0, dy);
      const dt = Math.max(1, now - lastT);
      velocity = (dy / dt) * 16;
      lastY = e.clientY;
      lastT = now;
    }
  }, { capture: true, passive: true });

  function endDrag() {
    if (!dragging) return;
    dragging = false;
    if (moved) {
      suppressClickUntil = performance.now() + 260;
      startMomentum();
    }
  }

  window.addEventListener('pointerup', endDrag, { capture: true, passive: true });
  window.addEventListener('pointercancel', endDrag, { capture: true, passive: true });

  window.addEventListener('click', (e) => {
    if (performance.now() < suppressClickUntil) {
      e.preventDefault();
      e.stopPropagation();
    }
  }, true);

  setInterval(() => {
    const skip = document.querySelector('.ytp-skip-ad-button, .ytp-ad-skip-button, .ytp-ad-skip-button-modern');
    if (skip) skip.click();
  }, 800);
})();
"""


def sync_qutebrowser_cookies():
    """Safely snapshot qutebrowser's QtWebEngine Cookies DB using SQLite backup API."""
    if not QUTE_COOKIES.is_file():
        return
    YT_STORAGE_DIR.mkdir(parents=True, exist_ok=True)
    dst_cookies = YT_STORAGE_DIR / "Cookies"
    try:
        # Use read-only URI + online backup so a running qutebrowser is never locked or modified.
        src = sqlite3.connect(f"file:{QUTE_COOKIES}?mode=ro", uri=True, timeout=2.0)
        dst = sqlite3.connect(str(dst_cookies), timeout=2.0)
        with dst:
            src.backup(dst)
        dst.close()
        src.close()
    except Exception as exc:
        print(f"[echo-panel] cookie sync skipped: {exc}", file=sys.stderr)


def load_blocked_hosts() -> set[str]:
    hosts = set(DEFAULT_AD_HOSTS)
    if not QUTE_BLOCKED.is_file():
        return hosts
    try:
        with QUTE_BLOCKED.open("r", encoding="utf-8", errors="ignore") as f:
            for line in f:
                s = line.strip()
                if not s or s.startswith("#"):
                    continue
                parts = s.split()
                host = parts[-1].lower()
                if host and host not in ("localhost", "0.0.0.0", "127.0.0.1"):
                    hosts.add(host)
    except Exception:
        pass
    return hosts


class AdBlockInterceptor(QWebEngineUrlRequestInterceptor):
    def __init__(self, blocked_hosts: set[str], parent=None):
        super().__init__(parent)
        self._blocked = blocked_hosts

    def interceptRequest(self, info):
        host = info.requestUrl().host().lower()
        if not host:
            return
        if host in self._blocked:
            info.block(True)
            return
        # Check parent domains (e.g. sub.doubleclick.net -> doubleclick.net)
        parts = host.split(".")
        for i in range(1, len(parts) - 1):
            if ".".join(parts[i:]) in self._blocked:
                info.block(True)
                return


class AppIconProvider(QQuickImageProvider):
    """Resolves FreeDesktop icon names & paths (including Steam hicolor icons)."""

    def __init__(self):
        super().__init__(QQuickImageProvider.ImageType.Image)
        self._cache: dict[str, str] = {}
        self._icon_dirs = [
            HOME / ".local/share/icons/hicolor",
            HOME / ".local/share/icons",
            Path("/usr/share/icons/hicolor"),
            Path("/usr/share/icons/breeze-dark"),
            Path("/usr/share/icons/breeze"),
            Path("/usr/share/icons/Adwaita"),
            Path("/usr/share/pixmaps"),
            Path("/var/lib/flatpak/exports/share/icons/hicolor"),
        ]

    def _find_icon_file(self, name: str) -> str:
        if not name:
            return ""
        if name in self._cache:
            return self._cache[name]
        p = Path(name)
        if p.is_absolute() and p.is_file():
            self._cache[name] = str(p)
            return str(p)

        # Direct scan in preferred size order for fast, reliable lookup (especially Steam icons).
        sizes = ("256x256", "128x128", "scalable", "96x96", "64x64", "48x48", "32x32")
        exts = (".png", ".svg", ".webp", ".xpm", ".jpg")
        for base in self._icon_dirs:
            if not base.is_dir():
                continue
            for ext in exts:
                direct = base / (name + ext)
                if direct.is_file():
                    self._cache[name] = str(direct)
                    return str(direct)
            for sz in sizes:
                for sub in ("apps", "games", "categories", "places", "mimetypes"):
                    d = base / sz / sub
                    if not d.is_dir():
                        continue
                    for ext in exts:
                        cand = d / (name + ext)
                        if cand.is_file():
                            self._cache[name] = str(cand)
                            return str(cand)
        self._cache[name] = ""
        return ""

    def requestImage(self, icon_id: str, requested_size: QSize):
        size = requested_size if requested_size.isValid() and requested_size.width() > 0 else QSize(96, 96)
        name = QUrl.fromPercentEncoding(icon_id.encode("utf-8"))
        icon = QIcon.fromTheme(name)
        if icon.isNull():
            found = self._find_icon_file(name)
            if found:
                icon = QIcon(found)
        if icon.isNull():
            return QImage(), QSize(0, 0)
        pixmap = icon.pixmap(size)
        if pixmap.isNull():
            return QImage(), QSize(0, 0)
        img = pixmap.toImage()
        return img, img.size()


def host_process_env() -> QProcessEnvironment:
    env = QProcessEnvironment.systemEnvironment()
    env.insert("DBUS_SESSION_BUS_ADDRESS", f"unix:path={HOST_RUN}/bus")
    env.insert("XDG_RUNTIME_DIR", HOST_RUN)
    env.insert("PULSE_SERVER", f"unix:{HOST_RUN}/pulse/native")
    env.insert("PIPEWIRE_RUNTIME_DIR", HOST_RUN)
    env.insert("PIPEWIRE_REMOTE", "pipewire-0")
    return env


def host_subprocess_env(need_hypr: bool = False) -> dict[str, str]:
    env = os.environ.copy()
    env["DBUS_SESSION_BUS_ADDRESS"] = f"unix:path={HOST_RUN}/bus"
    env["XDG_RUNTIME_DIR"] = HOST_RUN
    env["PULSE_SERVER"] = f"unix:{HOST_RUN}/pulse/native"
    env["PIPEWIRE_RUNTIME_DIR"] = HOST_RUN
    env["PIPEWIRE_REMOTE"] = "pipewire-0"
    if need_hypr:
        sig = env.get("HYPRLAND_INSTANCE_SIGNATURE", "")
        if not sig or not os.path.exists(f"{HOST_RUN}/hypr/{sig}/.socket.sock"):
            for sock in sorted(glob.glob(f"{HOST_RUN}/hypr/*/.socket.sock")):
                env["HYPRLAND_INSTANCE_SIGNATURE"] = os.path.basename(os.path.dirname(sock))
                break
    return env


KANJI_NUMBERS = ["一", "二", "三", "四", "五", "六", "七", "八", "九", "十"]
MAC_RE = re.compile(r"^[0-9A-Fa-f]{2}(:[0-9A-Fa-f]{2}){5}$")


class EchoBackend(QObject):
    themeChanged = pyqtSignal()
    appsChanged = pyqtSignal()
    wallpapersChanged = pyqtSignal()
    mediaChanged = pyqtSignal()
    volumeChanged = pyqtSignal()
    cavaChanged = pyqtSignal()
    visualizerModeChanged = pyqtSignal()
    perfChanged = pyqtSignal()
    workspacesChanged = pyqtSignal()
    vibeControlChanged = pyqtSignal()
    audioChanged = pyqtSignal()
    netBtChanged = pyqtSignal()
    toastRequested = pyqtSignal(str)
    screensaverChanged = pyqtSignal()
    screensaverRequested = pyqtSignal()
    activityDetected = pyqtSignal()
    timeSettingsChanged = pyqtSignal()

    # Internal thread-safe marshaling signals (worker thread -> GUI thread)
    _perfReady = pyqtSignal(object)
    _wsReady = pyqtSignal(object)
    _audioReady = pyqtSignal(object)
    _netReady = pyqtSignal(object)
    _btReady = pyqtSignal(object)
    _timeLocReady = pyqtSignal(object)
    ytAccountsChanged = pyqtSignal()
    ytReloadRequested = pyqtSignal(str)
    _ytSourcesReady = pyqtSignal(object)
    _ytImportReady = pyqtSignal(object)
    materialDataChanged = pyqtSignal()
    _materialDataReady = pyqtSignal(object)

    def __init__(self, parent=None):
        super().__init__(parent)
        self._bg = "#14141c"
        self._fg = "#f5ebe0"
        self._base_accent = "#5fa89a"
        self._media_accent = "#5fa89a"
        self._media_playing = False
        self._media_sat = 0.0
        self._font_body = "Inter"
        self._font_heading = "Manrope"
        self._matugen_active = False
        self._matugen_scheme = "scheme-tonal-spot"
        self._matugen_mode = "dark"
        self._matugen_wallpaper = ""
        self._matugen_wallpapers: dict = {}
        self._desktop_monitors: list[str] = []
        self._desktop_wallpaper_pool: list[dict] = []
        self._yt_profile = None
        self._yt_sources: list[dict] = []
        self._yt_active_source = ""
        self._yt_importing = False

        self._regular_apps: list[dict] = []
        self._game_apps: list[dict] = []
        self._wallpapers: list[str] = []

        # Media state
        self._media_active_tab = False
        self._playback_status = "Stopped"
        self._track_title = ""
        self._track_artist = ""
        self._art_url = ""
        self._track_length = 0.0
        self._display_pos = 0.0
        self._player_name = ""
        self._app_volume = 100
        self._app_sink_input = -1
        self._cava_bars = [0] * 32
        self._visualizer_mode = "wave"

        # System panels state
        self._sys_active = False
        self._sys_subtab = 0
        self._screensaver_timeout_secs = 120
        self._last_activity_ts = 0.0
        self._use_24h = True
        self._time_loc_data: dict = {
            "timezone": "",
            "locationName": "",
            "lat": "",
            "lon": "",
            "defaultVibe": "clear-night",
            "detecting": False,
            "refreshing": False,
        }
        self._load_prefs()
        self._load_time_settings()
        self._load_visualizer_mode()
        self._load_weather_conf()
        self._prev_cpu_total = 0
        self._prev_cpu_idle = 0
        self._prev_net_rx = 0
        self._prev_net_tx = 0
        self._prev_net_ts = 0.0
        self._prev_gpu_ns: dict[int, tuple[int, int]] = {}
        self._proc_sort = "cpu"
        self._last_storage_ts = 0.0
        self._busy_flags: dict[str, bool] = {}

        self._perf_data: dict = {
            "cpuPct": 0,
            "cpuGhz": 0.0,
            "ramPct": 0,
            "ramUsedGb": 0.0,
            "ramTotalGb": 0.0,
            "gpu0Pct": 0,
            "gpu1Pct": 0,
            "gpu0PowerW": 0,
            "vramPct": 0,
            "vramUsedGb": 0.0,
            "vramTotalGb": 0.0,
            "hasVram": False,
            "cpuTemp": 0,
            "gpu0Temp": 0,
            "gpu0HotspotTemp": 0,
            "gpu1Temp": 0,
            "nvme0Temp": 0,
            "nvme1Temp": 0,
            "rootPct": 0,
            "rootUsedGb": 0,
            "rootTotalGb": 0,
            "storPct": 0,
            "storUsedGb": 0,
            "storTotalGb": 0,
            "hasStor": False,
            "uptimeStr": "",
            "loadAvg": "",
            "netRxBps": 0.0,
            "netTxBps": 0.0,
            "procSort": "cpu",
            "topProcs": [],
        }
        self._workspace_monitors: list[dict] = []
        self._current_vibe = ""
        self._vibe_auto = True
        self._audio_reactive_on = True
        self._album_art_on = True
        self._audio_data: dict = {
            "sinkName": "",
            "sinkLabel": "",
            "sinkVolume": 0,
            "sinkMuted": False,
            "sourceName": "",
            "sourceLabel": "",
            "sourceVolume": 0,
            "sourceMuted": False,
            "sinks": [],
            "sources": [],
            "eqPresets": [],
            "eqActivePreset": "",
            "eqBypassed": False,
        }
        self._pending_sink_vol = -1
        self._pending_src_vol = -1
        self._net_data: dict = {
            "wired": False,
            "ssid": "",
            "signalPct": 0,
            "ipAddr": "",
            "iface": "",
            "connected": False,
            "wifiEnabled": True,
            "scanning": False,
            "networks": [],
        }
        self._bt_data: dict = {
            "powered": False,
            "scanning": False,
            "connectedCount": 0,
            "connectedName": "",
            "devices": [],
        }
        self._bt_scan_proc: subprocess.Popen | None = None

        self._perfReady.connect(self._apply_perf)
        self._wsReady.connect(self._apply_workspaces)
        self._audioReady.connect(self._apply_audio)
        self._netReady.connect(self._apply_net)
        self._btReady.connect(self._apply_bt)
        self._timeLocReady.connect(self._apply_time_loc)
        self._ytSourcesReady.connect(self._apply_yt_sources)
        self._ytImportReady.connect(self._apply_yt_import)
        self._materialDataReady.connect(self._apply_material_data)

        self._load_theme()
        self._load_vibe_control_state()
        self._scan_wallpapers()
        self._scan_apps()
        self.refreshMaterialWallpapers()

        # Watch Vibe + Matugen theme + shared time/location + Quickshell bar.json
        self._watcher = QFileSystemWatcher(self)
        for p in (VIBE_STATE, VIBE_MEDIA, VIBE_CURRENT, VIBE_RGB_TOGGLES, MATUGEN_STATE, TIME_SETTINGS_PATH, WEATHER_CONF_PATH, QUICKSHELL_BAR_JSON):
            if p.exists():
                self._watcher.addPath(str(p))
        for d in (HOME / ".cache", HOME / ".config" / "quickshell"):
            if d.is_dir():
                self._watcher.addPath(str(d))
        self._watcher.fileChanged.connect(self._on_theme_file_changed)
        self._watcher.directoryChanged.connect(self._on_cache_dir_changed)

        # Start host playerctl watchers
        self._playerctl_proc = QProcess(self)
        self._playerctl_proc.setProcessEnvironment(host_process_env())
        self._playerctl_proc.readyReadStandardOutput.connect(self._on_playerctl_output)
        self._playerctl_proc.finished.connect(
            lambda _c, _s: QTimer.singleShot(2000, self._start_playerctl)
        )
        self._start_playerctl()

        self._player_name_proc = QProcess(self)
        self._player_name_proc.setProcessEnvironment(host_process_env())
        self._player_name_proc.readyReadStandardOutput.connect(self._on_player_name_output)
        self._player_name_proc.finished.connect(
            lambda _c, _s: QTimer.singleShot(2000, self._start_player_name)
        )
        self._start_player_name()

        # 1s local playback position advance
        self._pos_timer = QTimer(self)
        self._pos_timer.setInterval(1000)
        self._pos_timer.timeout.connect(self._advance_pos)
        self._pos_timer.start()

        # Poll pactl sink-inputs when Media tab is active
        self._vol_timer = QTimer(self)
        self._vol_timer.setInterval(2500)
        self._vol_timer.timeout.connect(self._poll_volume)
        self._vol_timer.start()

        self._vol_apply_timer = QTimer(self)
        self._vol_apply_timer.setSingleShot(True)
        self._vol_apply_timer.setInterval(80)
        self._vol_apply_timer.timeout.connect(self._apply_volume)

        # Debounced master sink / source volume timers
        self._sink_vol_timer = QTimer(self)
        self._sink_vol_timer.setSingleShot(True)
        self._sink_vol_timer.setInterval(80)
        self._sink_vol_timer.timeout.connect(self._commit_output_volume)

        self._src_vol_timer = QTimer(self)
        self._src_vol_timer.setSingleShot(True)
        self._src_vol_timer.setInterval(80)
        self._src_vol_timer.timeout.connect(self._commit_input_volume)

        # Gated system tab poller (only polls active subtab while System tab is open)
        self._sys_timer = QTimer(self)
        self._sys_timer.setInterval(2000)
        self._sys_timer.timeout.connect(self._poll_active_system_tab)

        # Cava spectrum process (runs only while Media tab is visible and playing)
        self._cava_proc = QProcess(self)
        self._cava_proc.setProcessEnvironment(host_process_env())
        self._cava_proc.readyReadStandardOutput.connect(self._on_cava_output)
        self._cava_proc.finished.connect(self._on_cava_finished)

    # ── Theme properties ────────────────────────────────────────────────────
    def _on_cache_dir_changed(self, changed_dir: str):
        if changed_dir == str(HOME / ".config" / "quickshell"):
            sp = str(QUICKSHELL_BAR_JSON)
            if QUICKSHELL_BAR_JSON.exists() and sp not in self._watcher.files():
                self._watcher.addPath(sp)
            QTimer.singleShot(80, self._load_visualizer_mode)
            return
        for p in (MATUGEN_STATE, VIBE_STATE, TIME_SETTINGS_PATH):
            sp = str(p)
            if p.exists() and sp not in self._watcher.files():
                self._watcher.addPath(sp)
        QTimer.singleShot(120, self._load_theme)

    def _on_theme_file_changed(self, path: str):
        # Re-add path in case atomic rename replaced the inode.
        if os.path.exists(path) and path not in self._watcher.files():
            self._watcher.addPath(path)
        if path == str(QUICKSHELL_BAR_JSON):
            QTimer.singleShot(80, self._load_visualizer_mode)
            return
        if path == str(TIME_SETTINGS_PATH):
            QTimer.singleShot(80, self._load_time_settings)
            return
        if path == str(WEATHER_CONF_PATH):
            QTimer.singleShot(80, self._load_weather_conf)
            return
        QTimer.singleShot(120, self._load_theme)
        QTimer.singleShot(150, self._load_vibe_control_state)

    def _load_visualizer_mode(self):
        if not QUICKSHELL_BAR_JSON.is_file():
            return
        try:
            data = json.loads(QUICKSHELL_BAR_JSON.read_text(encoding="utf-8"))
            mode = str(data.get("visualizerMode") or "").strip().lower()
            if mode in ("wave", "bars", "mirror") and mode != self._visualizer_mode:
                self._visualizer_mode = mode
                self.visualizerModeChanged.emit()
        except Exception:
            pass

    @pyqtProperty(str, notify=visualizerModeChanged)
    def visualizerMode(self):
        return self._visualizer_mode

    @pyqtSlot(str)
    def setVisualizerMode(self, mode: str):
        mode = (mode or "").strip().lower()
        if mode not in ("wave", "bars", "mirror"):
            return
        if mode != self._visualizer_mode:
            self._visualizer_mode = mode
            self.visualizerModeChanged.emit()
        if QUICKSHELL_BAR_JSON.is_file():
            try:
                data = json.loads(QUICKSHELL_BAR_JSON.read_text(encoding="utf-8"))
                data["visualizerMode"] = mode
                tmp = QUICKSHELL_BAR_JSON.with_suffix(".json.tmp")
                tmp.write_text(json.dumps(data, indent=4) + "\n", encoding="utf-8")
                tmp.replace(QUICKSHELL_BAR_JSON)
            except Exception:
                pass

    def _load_theme(self):
        # Check Matugen (Material 3) override first; when enabled it supersedes Vibe.
        mat_enabled = False
        if MATUGEN_STATE.is_file():
            try:
                md = json.loads(MATUGEN_STATE.read_text(encoding="utf-8"))
                self._matugen_scheme = str(md.get("scheme") or self._matugen_scheme)
                self._matugen_mode = str(md.get("mode") or self._matugen_mode)
                self._matugen_wallpaper = str(md.get("wallpaper") or "")
                wps = md.get("wallpapers")
                self._matugen_wallpapers = dict(wps) if isinstance(wps, dict) else {}
                if md.get("enabled"):
                    mat_enabled = True
                    mcols = md.get("colors") or {}
                    self._bg = mcols.get("background", self._bg)
                    self._fg = mcols.get("foreground", self._fg)
                    self._base_accent = mcols.get("accent", self._base_accent)
                    self._media_playing = False
            except Exception:
                pass
        self._matugen_active = mat_enabled

        if not mat_enabled:
            try:
                data = json.loads(VIBE_STATE.read_text(encoding="utf-8"))
                cols = data.get("colors", {})
                self._bg = cols.get("background", self._bg)
                self._fg = cols.get("foreground", self._fg)
                self._base_accent = cols.get("accent", self._base_accent)
                fonts = data.get("fonts", {})
                self._font_body = fonts.get("body", self._font_body)
                self._font_heading = fonts.get("heading", self._font_heading)
            except Exception:
                pass
            try:
                m = json.loads(VIBE_MEDIA.read_text(encoding="utf-8"))
                self._media_playing = bool(m.get("playing", False))
                if m.get("accent"):
                    self._media_accent = m["accent"]
                sat = float(m.get("saturation", 0.0))
                self._media_sat = max(0.0, min(1.0, sat))
            except Exception:
                pass
        self.themeChanged.emit()
        self.vibeControlChanged.emit()

    @pyqtProperty(bool, notify=themeChanged)
    def matugenActive(self):
        return self._matugen_active

    @pyqtProperty(str, notify=themeChanged)
    def matugenScheme(self):
        return self._matugen_scheme

    @pyqtProperty(str, notify=themeChanged)
    def matugenMode(self):
        return self._matugen_mode

    @pyqtProperty(str, notify=themeChanged)
    def matugenWallpaper(self):
        return self._matugen_wallpaper

    @pyqtProperty("QVariantMap", notify=themeChanged)
    def matugenWallpapers(self):
        return self._matugen_wallpapers

    @pyqtProperty("QVariantList", notify=materialDataChanged)
    def desktopMonitors(self):
        return self._desktop_monitors

    @pyqtProperty("QVariantList", notify=materialDataChanged)
    def desktopWallpaperPool(self):
        return self._desktop_wallpaper_pool

    def _apply_material_data(self, payload: dict):
        self._desktop_monitors = payload.get("monitors") or []
        self._desktop_wallpaper_pool = payload.get("wallpapers") or []
        self.materialDataChanged.emit()

    @pyqtSlot()
    def refreshMaterialWallpapers(self):
        def worker():
            mons = []
            try:
                env = host_subprocess_env(need_hypr=True)
                raw = subprocess.check_output(
                    ["hyprctl", "-j", "monitors"], env=env, text=True, stderr=subprocess.DEVNULL, timeout=3.0
                )
                for m in json.loads(raw):
                    name = str(m.get("name") or "")
                    if name and not name.startswith("HEADLESS"):
                        mons.append(name)
            except Exception:
                pass

            img_exts = {".png", ".jpg", ".jpeg", ".webp", ".gif"}
            vid_exts = {".mp4", ".webm", ".mkv", ".mov"}
            items = []
            seen = set()
            roots = [
                HOME / "Pictures" / "Wallpapers",
                HOME / "Pictures",
            ]
            for base in roots:
                if not base.is_dir():
                    continue
                iterator = sorted(base.rglob("*")) if base.name == "Wallpapers" else sorted(base.iterdir())
                for p in iterator:
                    if not p.is_file():
                        continue
                    ext = p.suffix.lower()
                    if ext not in img_exts and ext not in vid_exts:
                        continue
                    rp = str(p.resolve())
                    if rp in seen:
                        continue
                    seen.add(rp)
                    is_vid = ext in vid_exts
                    items.append(
                        {
                            "path": rp,
                            "name": p.stem.replace("_", " ").replace("-", " "),
                            "isVideo": is_vid,
                            "isGif": ext == ".gif",
                            "thumbUrl": "" if is_vid else QUrl.fromLocalFile(rp).toString(),
                        }
                    )
                    if len(items) >= 60:
                        break
                if len(items) >= 60:
                    break

            self._materialDataReady.emit({"monitors": mons, "wallpapers": items})

        threading.Thread(target=worker, daemon=True).start()

    @pyqtSlot(bool)
    def setMatugenEnabled(self, enabled: bool):
        if not MATUGEN_BIN.is_file():
            self.toastRequested.emit("matugen-theme helper not found")
            return
        self._matugen_active = bool(enabled)
        self.themeChanged.emit()
        self.vibeControlChanged.emit()
        self.toastRequested.emit("Material theme enabled" if enabled else "Vibe theme resumed")
        if enabled:
            self.refreshMaterialWallpapers()

        def worker():
            env = host_subprocess_env(need_hypr=True)
            cmd = (
                [str(MATUGEN_BIN), "apply", "--scheme", self._matugen_scheme, "--mode", self._matugen_mode]
                if enabled
                else [str(MATUGEN_BIN), "disable"]
            )
            subprocess.run(cmd, env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=15.0)

        threading.Thread(target=worker, daemon=True).start()
        QTimer.singleShot(500, self._load_theme)

    @pyqtSlot(str, str)
    def setMatugenDisplayWallpaper(self, monitor: str, wp_path: str):
        if not wp_path or not MATUGEN_BIN.is_file():
            return
        mon = (monitor or "all").strip()
        self._matugen_active = True
        if mon.lower() == "all":
            self._matugen_wallpaper = wp_path
            self._matugen_wallpapers = {}
        else:
            updated = dict(self._matugen_wallpapers)
            updated[mon] = wp_path
            self._matugen_wallpapers = updated
        self.themeChanged.emit()
        self.vibeControlChanged.emit()
        target_lbl = "All Displays" if mon.lower() == "all" else mon
        self.toastRequested.emit(f"Wallpaper applied to {target_lbl}")

        def worker():
            env = host_subprocess_env(need_hypr=True)
            subprocess.run(
                [
                    str(MATUGEN_BIN),
                    "apply",
                    wp_path,
                    "--monitor",
                    mon,
                    "--scheme",
                    self._matugen_scheme,
                    "--mode",
                    self._matugen_mode,
                ],
                env=env,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=20.0,
            )

        threading.Thread(target=worker, daemon=True).start()
        QTimer.singleShot(600, self._load_theme)

    @pyqtSlot(str)
    def setMatugenScheme(self, scheme: str):
        if not scheme or not MATUGEN_BIN.is_file():
            return
        self._matugen_scheme = scheme
        self.themeChanged.emit()

        def worker():
            env = host_subprocess_env(need_hypr=True)
            subprocess.run(
                [str(MATUGEN_BIN), "apply", "--scheme", scheme, "--mode", self._matugen_mode],
                env=env,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=15.0,
            )

        threading.Thread(target=worker, daemon=True).start()

    @pyqtSlot(str)
    def setMatugenMode(self, mode: str):
        if mode not in ("dark", "light") or not MATUGEN_BIN.is_file():
            return
        self._matugen_mode = mode
        self.themeChanged.emit()

        def worker():
            env = host_subprocess_env(need_hypr=True)
            subprocess.run(
                [str(MATUGEN_BIN), "apply", "--scheme", self._matugen_scheme, "--mode", mode],
                env=env,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=15.0,
            )

        threading.Thread(target=worker, daemon=True).start()

    # ── Multi-browser YouTube account import ────────────────────────────────
    def attach_yt_profile(self, yt_profile):
        self._yt_profile = yt_profile
        self.refreshYoutubeSources()

    @pyqtProperty("QVariantList", notify=ytAccountsChanged)
    def ytAccountSources(self):
        return self._yt_sources

    @pyqtProperty(str, notify=ytAccountsChanged)
    def ytActiveSource(self):
        return self._yt_active_source

    @pyqtProperty(bool, notify=ytAccountsChanged)
    def ytImporting(self):
        return self._yt_importing

    def _apply_yt_sources(self, sources):
        self._yt_sources = sources or []
        self.ytAccountsChanged.emit()

    def _apply_yt_import(self, result: dict):
        cookies = result.get("cookies") or []
        source_id = str(result.get("sourceId") or "")
        label = str(result.get("label") or source_id)
        if not self._yt_profile or not cookies:
            self._yt_importing = False
            self.ytAccountsChanged.emit()
            self.toastRequested.emit(f"No YouTube account found in {label}")
            return

        # Two-stage async flush: deleteAllCookies() runs asynchronously on Chromium's IO thread,
        # so wait briefly before injecting and before navigating so sessions never race.
        direct_yt = browser_cookies.has_direct_youtube_login(cookies)
        target_url = (
            "https://www.youtube.com"
            if direct_yt
            else "https://www.youtube.com/signin?action_handle_signin=true&app=desktop&next=https%3A%2F%2Fwww.youtube.com"
        )
        try:
            self._yt_profile.cookieStore().deleteAllCookies()
        except Exception:
            pass

        def _stage_inject():
            try:
                browser_cookies.inject_cookies_into_profile(self._yt_profile, cookies, clear_first=False)
                self._yt_active_source = source_id
                self._save_yt_source_pref(source_id)
            except Exception as exc:
                self._yt_importing = False
                self.ytAccountsChanged.emit()
                self.toastRequested.emit(f"Account import failed: {exc}")
                return

            def _stage_nav():
                self._yt_importing = False
                self.ytAccountsChanged.emit()
                self.toastRequested.emit(
                    f"Signed in via {label}" if direct_yt else f"Completing sign-in via {label}…"
                )
                self.ytReloadRequested.emit(target_url)

            QTimer.singleShot(280, _stage_nav)

        QTimer.singleShot(180, _stage_inject)

    def _save_yt_source_pref(self, source_id: str):
        try:
            data = {}
            if PREFS_PATH.is_file():
                data = json.loads(PREFS_PATH.read_text(encoding="utf-8"))
            data["youtubeCookieSource"] = source_id
            PREFS_PATH.parent.mkdir(parents=True, exist_ok=True)
            tmp = PREFS_PATH.with_suffix(".tmp")
            tmp.write_text(json.dumps(data, indent=2), encoding="utf-8")
            tmp.replace(PREFS_PATH)
        except Exception:
            pass

    @pyqtSlot()
    def refreshYoutubeSources(self):
        def worker():
            try:
                srcs = browser_cookies.discover_browser_sources()
            except Exception:
                srcs = []
            self._ytSourcesReady.emit(srcs)

        threading.Thread(target=worker, daemon=True).start()

    @pyqtSlot(str)
    def importYoutubeAccount(self, source_id: str):
        if self._yt_importing or not source_id:
            return
        match = next((s for s in self._yt_sources if s.get("id") == source_id), None)
        if not match:
            self.toastRequested.emit("Browser profile not found")
            return
        self._yt_importing = True
        self.ytAccountsChanged.emit()
        self.toastRequested.emit(f"Signing in via {match.get('label', source_id)}…")

        def worker():
            try:
                cks = browser_cookies.extract_youtube_cookies(match, host_env=host_subprocess_env())
            except Exception:
                cks = []
            self._ytImportReady.emit({"sourceId": source_id, "label": match.get("label", source_id), "cookies": cks})

        threading.Thread(target=worker, daemon=True).start()

    @pyqtSlot()
    def clearYoutubeSession(self):
        if self._yt_profile:
            try:
                self._yt_profile.cookieStore().deleteAllCookies()
            except Exception:
                pass
        self._yt_active_source = "manual"
        self._save_yt_source_pref("manual")
        self.ytAccountsChanged.emit()
        self.toastRequested.emit("Ready for manual YouTube sign-in")
        QTimer.singleShot(
            180,
            lambda: self.ytReloadRequested.emit(
                "https://accounts.google.com/ServiceLogin?service=youtube&continue=https%3A%2F%2Fwww.youtube.com"
            ),
        )

    @pyqtProperty(str, notify=themeChanged)
    def bg(self):
        return self._bg

    @pyqtProperty(str, notify=themeChanged)
    def fg(self):
        return self._fg

    @pyqtProperty(str, notify=themeChanged)
    def accent(self):
        if not self._media_playing:
            return self._base_accent
        b = QColor(self._base_accent)
        m = QColor(self._media_accent)
        if not b.isValid() or not m.isValid():
            return self._base_accent
        w = max(0.3, min(0.8, 0.3 + self._media_sat * 0.5))
        c = QColor.fromRgbF(
            b.redF() + (m.redF() - b.redF()) * w,
            b.greenF() + (m.greenF() - b.greenF()) * w,
            b.blueF() + (m.blueF() - b.blueF()) * w,
        )
        return c.name()

    @pyqtProperty(bool, notify=themeChanged)
    def vibeMediaPlaying(self):
        return self._media_playing

    @pyqtProperty(str, notify=themeChanged)
    def fontBody(self):
        return self._font_body

    @pyqtProperty(str, notify=themeChanged)
    def fontHeading(self):
        return self._font_heading

    # ── Wallpapers ──────────────────────────────────────────────────────────
    def _scan_wallpapers(self):
        exts = {".jpg", ".jpeg", ".png", ".webp"}
        files = []
        search_dirs = [WALLPAPER_DIR, FALLBACK_WALLPAPER_DIR]
        for wdir in search_dirs:
            if wdir.is_dir():
                for p in sorted(wdir.iterdir()):
                    if p.is_file() and p.suffix.lower() in exts:
                        files.append(f"file://{p}")
            if files:
                break
        random.shuffle(files)
        self._wallpapers = files
        self.wallpapersChanged.emit()

    @pyqtProperty("QVariantList", notify=wallpapersChanged)
    def wallpapers(self):
        return self._wallpapers

    # ── Desktop apps & games ────────────────────────────────────────────────
    def _scan_apps(self):
        dirs = [
            "/usr/share/applications",
            "/var/lib/flatpak/exports/share/applications",
            str(HOME / ".local/share/applications"),
        ]
        seen: dict[str, dict] = {}
        for d in dirs:
            if not os.path.isdir(d):
                continue
            for p in sorted(glob.glob(os.path.join(d, "*.desktop"))):
                app_id = os.path.basename(p)[:-8]
                cp = configparser.ConfigParser(interpolation=None, strict=False)
                try:
                    cp.read(p, encoding="utf-8")
                except Exception:
                    continue
                if "Desktop Entry" not in cp:
                    continue
                sec = cp["Desktop Entry"]
                seen[app_id] = {
                    "id": app_id,
                    "name": sec.get("Name", "").strip(),
                    "icon": sec.get("Icon", "").strip(),
                    "exec": sec.get("Exec", "").strip(),
                    "cats": [c.strip() for c in sec.get("Categories", "").split(";") if c.strip()],
                    "nodisplay": sec.get("NoDisplay", "").lower() == "true",
                    "hidden": sec.get("Hidden", "").lower() == "true",
                    "terminal": sec.get("Terminal", "").lower() == "true",
                }

        regular = []
        games = []
        for app_id, e in seen.items():
            if e["nodisplay"] or e["hidden"] or not e["name"] or e["terminal"]:
                continue
            if app_id in HIDDEN_IDS or app_id.lower().endswith("-handler"):
                continue
            if re.search(r"\bsystemctl\b", e["exec"]) or "hermes-gamemode" in e["exec"]:
                continue
            is_game = "steam://rungameid/" in e["exec"] or any(
                c.lower() == "game" for c in e["cats"]
            )
            item = {"id": app_id, "name": e["name"], "icon": e["icon"]}
            if is_game:
                games.append(item)
            else:
                regular.append(item)

        regular.sort(key=lambda x: x["name"].lower())
        games.sort(key=lambda x: x["name"].lower())
        self._regular_apps = regular
        self._game_apps = games
        self.appsChanged.emit()

    @pyqtProperty("QVariantList", notify=appsChanged)
    def regularApps(self):
        return self._regular_apps

    @pyqtProperty("QVariantList", notify=appsChanged)
    def gameApps(self):
        return self._game_apps

    @pyqtSlot(str)
    def launchApp(self, app_id: str):
        if not app_id:
            return
        try:
            subprocess.Popen(
                [str(LAUNCH_HELPER), app_id],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
        except Exception as exc:
            print(f"[echo-panel] launch failed: {exc}", file=sys.stderr)

    # ── Media (host playerctld + pactl + cava) ──────────────────────────────
    def _start_playerctl(self):
        if self._playerctl_proc.state() != QProcess.ProcessState.NotRunning:
            return
        self._playerctl_proc.start(
            "playerctl",
            [
                "--player=playerctld",
                "--follow",
                "metadata",
                "-f",
                "{{status}}\x1f{{title}}\x1f{{artist}}\x1f{{mpris:artUrl}}\x1f{{mpris:length}}\x1f{{position}}",
            ],
        )

    def _start_player_name(self):
        if self._player_name_proc.state() != QProcess.ProcessState.NotRunning:
            return
        self._player_name_proc.start(
            "playerctl",
            ["--follow", "metadata", "-f", "{{playerName}}"],
        )

    def _on_playerctl_output(self):
        raw = bytes(self._playerctl_proc.readAllStandardOutput()).decode("utf-8", errors="ignore")
        for line in raw.splitlines():
            l = line.strip()
            if not l or l.startswith("No players"):
                self._playback_status = "Stopped"
                self._track_title = ""
                self._track_artist = ""
                self._art_url = ""
                self._track_length = 0.0
                self._display_pos = 0.0
                self.mediaChanged.emit()
                self._sync_cava()
                continue
            parts = l.split("\x1f")
            if len(parts) < 6:
                continue
            self._playback_status = parts[0].strip() or "Stopped"
            self._track_title = parts[1].strip()
            self._track_artist = parts[2].strip()
            art = parts[3].strip()
            self._art_url = art if re.match(r"^(file|https?|data):", art) else ""
            try:
                self._track_length = int(parts[4]) / 1_000_000.0
            except ValueError:
                self._track_length = 0.0
            try:
                self._display_pos = int(parts[5]) / 1_000_000.0
            except ValueError:
                self._display_pos = 0.0
            self.mediaChanged.emit()
            self._sync_cava()

    def _on_player_name_output(self):
        raw = bytes(self._player_name_proc.readAllStandardOutput()).decode("utf-8", errors="ignore")
        lines = [s.strip() for s in raw.splitlines() if s.strip()]
        if lines:
            self._player_name = lines[-1]
            self.mediaChanged.emit()

    def _advance_pos(self):
        if self._playback_status != "Playing":
            return
        if self._track_length > 0:
            self._display_pos = min(self._display_pos + 1.0, self._track_length)
        else:
            self._display_pos += 1.0
        self.mediaChanged.emit()

    @pyqtSlot(bool)
    def setMediaTabActive(self, active: bool):
        if self._media_active_tab == active:
            return
        self._media_active_tab = active
        if active:
            self._poll_volume()
        self._sync_cava()

    def _sync_cava(self):
        want = self._media_active_tab and self._playback_status == "Playing"
        running = self._cava_proc.state() != QProcess.ProcessState.NotRunning
        if want and not running:
            cfg = str(HOME / ".config/cava/panel")
            if os.path.isfile(cfg):
                self._cava_proc.start("cava", ["-p", cfg])
        elif not want and running:
            self._cava_proc.terminate()
            self._cava_bars = [0] * 32
            self.cavaChanged.emit()

    def _on_cava_output(self):
        raw = bytes(self._cava_proc.readAllStandardOutput()).decode("utf-8", errors="ignore")
        lines = [s.strip() for s in raw.splitlines() if s.strip()]
        if not lines:
            return
        vals = lines[-1].split(";")
        if len(vals) < 2:
            return
        bars = [0] * 32
        for i in range(min(len(vals), 32)):
            try:
                bars[i] = min(100, max(0, int(vals[i])))
            except ValueError:
                pass
        self._cava_bars = bars
        self.cavaChanged.emit()

    def _on_cava_finished(self):
        self._cava_bars = [0] * 32
        self.cavaChanged.emit()
        if self._media_active_tab and self._playback_status == "Playing":
            QTimer.singleShot(2500, self._sync_cava)

    def _poll_volume(self):
        if not self._media_active_tab or not self._player_name:
            return
        try:
            env = os.environ.copy()
            env["XDG_RUNTIME_DIR"] = HOST_RUN
            out = subprocess.check_output(
                ["pactl", "list", "sink-inputs"],
                env=env,
                text=True,
                stderr=subprocess.DEVNULL,
                timeout=1.5,
            )
        except Exception:
            return
        app_key = self._player_name.split(".")[0].lower()
        found_idx = -1
        found_vol = self._app_volume
        for block in re.split(r"\n(?=Sink Input #)", out):
            fields = re.findall(r'application\.(?:name|process\.binary|icon_name) = "([^"]*)"', block, re.I)
            if app_key not in " ".join(fields).lower():
                continue
            m_idx = re.search(r"Sink Input #(\d+)", block)
            m_vol = re.search(r"Volume:.*?(\d+)%", block)
            if m_idx:
                found_idx = int(m_idx.group(1))
            if m_vol:
                found_vol = min(100, int(m_vol.group(1)))
            break
        if found_idx != self._app_sink_input or found_vol != self._app_volume:
            self._app_sink_input = found_idx
            self._app_volume = found_vol
            self.volumeChanged.emit()

    @pyqtSlot(int)
    def setAppVolume(self, pct: int):
        pct = max(0, min(100, int(pct)))
        self._app_volume = pct
        self.volumeChanged.emit()
        self._vol_apply_timer.start()

    def _apply_volume(self):
        if self._app_sink_input < 0:
            return
        env = os.environ.copy()
        env["XDG_RUNTIME_DIR"] = HOST_RUN
        subprocess.Popen(
            ["pactl", "set-sink-input-volume", str(self._app_sink_input), f"{self._app_volume}%"],
            env=env,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )

    @pyqtSlot(str)
    def mediaControl(self, action: str):
        if action not in ("play-pause", "next", "previous"):
            return
        env = os.environ.copy()
        env["XDG_RUNTIME_DIR"] = HOST_RUN
        subprocess.Popen(
            ["playerctl", "--player=playerctld", action],
            env=env,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )

    @pyqtSlot(float)
    def seekTo(self, secs: float):
        self._display_pos = max(0.0, secs)
        self.mediaChanged.emit()
        env = os.environ.copy()
        env["XDG_RUNTIME_DIR"] = HOST_RUN
        subprocess.Popen(
            ["playerctl", "--player=playerctld", "position", str(int(round(self._display_pos)))],
            env=env,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )

    @pyqtProperty(str, notify=mediaChanged)
    def playbackStatus(self):
        return self._playback_status

    @pyqtProperty(bool, notify=mediaChanged)
    def isPlaying(self):
        return self._playback_status == "Playing"

    @pyqtProperty(bool, notify=mediaChanged)
    def hasMedia(self):
        return bool(self._track_title) and self._playback_status != "Stopped"

    @pyqtProperty(str, notify=mediaChanged)
    def trackTitle(self):
        return self._track_title

    @pyqtProperty(str, notify=mediaChanged)
    def trackArtist(self):
        return self._track_artist

    @pyqtProperty(str, notify=mediaChanged)
    def artUrl(self):
        return self._art_url

    @pyqtProperty(float, notify=mediaChanged)
    def trackLength(self):
        return self._track_length

    @pyqtProperty(float, notify=mediaChanged)
    def displayPos(self):
        return self._display_pos

    @pyqtProperty(str, notify=mediaChanged)
    def playerName(self):
        return self._player_name

    @pyqtProperty(int, notify=volumeChanged)
    def appVolume(self):
        return self._app_volume

    @pyqtProperty(int, notify=volumeChanged)
    def appSinkInputIndex(self):
        return self._app_sink_input

    @pyqtProperty("QVariantList", notify=cavaChanged)
    def cavaBars(self):
        return self._cava_bars

    @pyqtProperty(str, constant=True)
    def youtubeCleanupJs(self):
        return YOUTUBE_CLEANUP_JS

    # ── System panels gating & worker runner ────────────────────────────────
    def _run_bg(self, key: str, fn):
        if self._busy_flags.get(key):
            return
        self._busy_flags[key] = True

        def wrapper():
            try:
                fn()
            except Exception as exc:
                print(f"[echo-panel] {key} error: {exc}", file=sys.stderr)
            finally:
                self._busy_flags[key] = False

        threading.Thread(target=wrapper, daemon=True).start()

    @pyqtSlot(bool, int)
    def setSystemView(self, active: bool, subtab: int):
        changed = (self._sys_active != active) or (self._sys_subtab != subtab)
        self._sys_active = bool(active)
        self._sys_subtab = int(subtab)
        if not self._sys_active:
            self._sys_timer.stop()
            self._stop_bt_scan()
            return
        if self._sys_subtab != 4:
            self._stop_bt_scan()
        # Tune polling cadence per active subtab
        intervals = {0: 2000, 1: 2000, 2: 5000, 3: 3000, 4: 4000, 5: 10000, 6: 10000}
        self._sys_timer.setInterval(intervals.get(self._sys_subtab, 3000))
        if not self._sys_timer.isActive():
            self._sys_timer.start()
        if changed:
            self._poll_active_system_tab()

    @pyqtSlot()
    def refreshActiveSystemTab(self):
        self._poll_active_system_tab(force_full=True)

    def _poll_active_system_tab(self, force_full: bool = False):
        if not self._sys_active:
            return
        sub = self._sys_subtab
        if sub == 0:
            self._run_bg("perf", lambda: self._collect_perf(force_storage=force_full))
        elif sub == 1:
            self._run_bg("ws", self._collect_workspaces)
        elif sub == 2:
            self._load_vibe_control_state()
        elif sub == 3:
            self._run_bg("audio", self._collect_audio)
        elif sub == 4:
            self._run_bg("net", lambda: self._collect_net(scan=force_full))
            self._run_bg("bt", self._collect_bt)
        elif sub == 5:
            self._load_time_settings()
            self._load_weather_conf()
            self._run_bg("tz", self._collect_timezone)

    # ── 0. System Usage / Performance ───────────────────────────────────────
    @pyqtSlot(str)
    def setProcSort(self, mode: str):
        if mode not in ("cpu", "mem", "gpu"):
            return
        self._proc_sort = mode
        d = dict(self._perf_data)
        d["procSort"] = mode
        procs = list(d.get("topProcs") or [])
        key_map = {
            "cpu": lambda x: (-x.get("cpu", 0.0), -x.get("memMb", 0)),
            "mem": lambda x: (-x.get("memMb", 0), -x.get("cpu", 0.0)),
            "gpu": lambda x: (-x.get("gpu", 0), -x.get("cpu", 0.0)),
        }
        procs.sort(key=key_map[mode])
        d["topProcs"] = procs
        self._perf_data = d
        self.perfChanged.emit()
        self._run_bg("perf", lambda: self._collect_perf(force_storage=False))

    def _collect_perf(self, force_storage: bool = False):
        data = dict(self._perf_data)
        data["procSort"] = self._proc_sort

        # CPU %
        try:
            with open("/proc/stat", "r", encoding="utf-8") as f:
                parts = f.readline().split()
            if len(parts) >= 8 and parts[0] == "cpu":
                vals = [int(x) for x in parts[1:8]]
                total = sum(vals)
                idle = vals[3] + vals[4]
                if self._prev_cpu_total > 0 and total > self._prev_cpu_total:
                    dt = total - self._prev_cpu_total
                    di = idle - self._prev_cpu_idle
                    data["cpuPct"] = max(0, min(100, round(100 * (dt - di) / dt)))
                self._prev_cpu_total = total
                self._prev_cpu_idle = idle
        except Exception:
            pass

        # CPU average frequency (GHz)
        try:
            freqs = []
            for p in glob.glob("/sys/devices/system/cpu/cpufreq/policy*/scaling_cur_freq"):
                try:
                    freqs.append(int(Path(p).read_text(encoding="utf-8").strip()))
                except Exception:
                    pass
            if freqs:
                data["cpuGhz"] = round((sum(freqs) / len(freqs)) / 1_000_000.0, 2)
        except Exception:
            pass

        # Uptime & Load Avg
        try:
            up_secs = int(float(Path("/proc/uptime").read_text(encoding="utf-8").split()[0]))
            days, rem = divmod(up_secs, 86400)
            hrs, rem = divmod(rem, 3600)
            mins = rem // 60
            if days > 0:
                data["uptimeStr"] = f"{days}d {hrs}h {mins}m"
            elif hrs > 0:
                data["uptimeStr"] = f"{hrs}h {mins}m"
            else:
                data["uptimeStr"] = f"{mins}m"
        except Exception:
            pass
        try:
            data["loadAvg"] = Path("/proc/loadavg").read_text(encoding="utf-8").split()[0]
        except Exception:
            pass

        # RAM
        try:
            mem_total = 0
            mem_avail = 0
            with open("/proc/meminfo", "r", encoding="utf-8") as f:
                for line in f:
                    if line.startswith("MemTotal:"):
                        mem_total = int(line.split()[1])
                    elif line.startswith("MemAvailable:"):
                        mem_avail = int(line.split()[1])
                    if mem_total and mem_avail:
                        break
            if mem_total > 0:
                used_kb = max(0, mem_total - mem_avail)
                data["ramPct"] = int(100 * used_kb / mem_total)
                data["ramUsedGb"] = round(used_kb / (1024 * 1024), 1)
                data["ramTotalGb"] = round(mem_total / (1024 * 1024), 1)
        except Exception:
            pass

        # GPUs + VRAM (dGPU = card with largest VRAM or boot_vga=1)
        g0, g1, idx = 0, 0, 0
        vram_used = 0
        vram_total = 0
        for busy_path in sorted(glob.glob("/sys/class/drm/card[0-9]*/device/gpu_busy_percent")):
            try:
                val = int(Path(busy_path).read_text(encoding="utf-8").strip())
            except Exception:
                continue
            dev_dir = Path(busy_path).parent
            bv = "0"
            try:
                bv = (dev_dir / "boot_vga").read_text(encoding="utf-8").strip()
            except Exception:
                pass
            # Read VRAM for discrete GPU (largest total VRAM)
            try:
                vt = int((dev_dir / "mem_info_vram_total").read_text(encoding="utf-8").strip())
                vu = int((dev_dir / "mem_info_vram_used").read_text(encoding="utf-8").strip())
                if vt > vram_total:
                    vram_total = vt
                    vram_used = vu
            except Exception:
                pass
            if bv == "1" and g0 == 0:
                g0 = val
            elif idx == 0:
                g1 = val
            else:
                g0 = val
            idx += 1
        data["gpu0Pct"] = g0
        data["gpu1Pct"] = g1
        if vram_total > 0:
            data["hasVram"] = True
            data["vramUsedGb"] = round(vram_used / (1024**3), 1)
            data["vramTotalGb"] = round(vram_total / (1024**3), 1)
            data["vramPct"] = max(0, min(100, round(100 * vram_used / vram_total)))

        # Temps + dGPU Power (/sys/class/hwmon/hwmon*)
        def read_c(p: Path) -> int:
            try:
                return int(p.read_text(encoding="utf-8").strip()) // 1000
            except Exception:
                return 0

        ct = g0t = g0h = g1t = n0t = n1t = g0w = 0
        nv = 0
        for hw in sorted(glob.glob("/sys/class/hwmon/hwmon*")):
            hwp = Path(hw)
            try:
                nm = (hwp / "name").read_text(encoding="utf-8").strip()
            except Exception:
                continue
            if nm in ("k10temp", "coretemp"):
                ct = read_c(hwp / "temp1_input")
            elif nm == "amdgpu":
                edge = read_c(hwp / "temp1_input")
                junc = 0
                for lf in hwp.glob("temp*_label"):
                    try:
                        if lf.read_text(encoding="utf-8").strip() == "junction":
                            junc = read_c(Path(str(lf).replace("_label", "_input")))
                    except Exception:
                        pass
                pwr = 0
                for pf in (hwp / "power1_average", hwp / "power1_input"):
                    if pf.is_file():
                        try:
                            pwr = int(pf.read_text(encoding="utf-8").strip()) // 1_000_000
                            break
                        except Exception:
                            pass
                if junc > 0:
                    g0t = edge
                    g0h = junc
                    if pwr > 0:
                        g0w = pwr
                elif g1t == 0:
                    g1t = edge
                elif g0t == 0:
                    g0t = edge
                    if pwr > 0:
                        g0w = pwr
            elif nm == "nvme":
                if nv == 0:
                    n0t = read_c(hwp / "temp1_input")
                elif nv == 1:
                    n1t = read_c(hwp / "temp1_input")
                nv += 1
        data["cpuTemp"] = ct
        data["gpu0Temp"] = g0t
        data["gpu0HotspotTemp"] = g0h
        data["gpu1Temp"] = g1t
        data["nvme0Temp"] = n0t
        data["nvme1Temp"] = n1t
        data["gpu0PowerW"] = g0w

        # Network throughput (RX/TX bytes/sec across non-loopback interfaces)
        now = time.monotonic()
        try:
            rx_tot = 0
            tx_tot = 0
            with open("/proc/net/dev", "r", encoding="utf-8") as f:
                for line in f.readlines()[2:]:
                    if ":" not in line:
                        continue
                    iface, rest = line.split(":", 1)
                    iface = iface.strip()
                    if iface == "lo" or iface.startswith(("docker", "br-", "veth", "virbr")):
                        continue
                    cols = rest.split()
                    if len(cols) >= 9:
                        rx_tot += int(cols[0])
                        tx_tot += int(cols[8])
            if self._prev_net_ts > 0 and now > self._prev_net_ts:
                dt = now - self._prev_net_ts
                data["netRxBps"] = max(0.0, (rx_tot - self._prev_net_rx) / dt)
                data["netTxBps"] = max(0.0, (tx_tot - self._prev_net_tx) / dt)
            self._prev_net_rx = rx_tot
            self._prev_net_tx = tx_tot
            self._prev_net_ts = now
        except Exception:
            pass

        # Storage (every 15s or forced)
        if force_storage or (now - self._last_storage_ts) >= 15.0:
            self._last_storage_ts = now
            try:
                st = os.statvfs("/")
                tot = (st.f_blocks * st.f_frsize) / (1024**3)
                used = ((st.f_blocks - st.f_bfree) * st.f_frsize) / (1024**3)
                avail_tot = ((st.f_blocks - st.f_bfree + st.f_bavail) * st.f_frsize) / (1024**3)
                data["rootTotalGb"] = int(round(tot))
                data["rootUsedGb"] = int(round(used))
                data["rootPct"] = int(round(100 * used / avail_tot)) if avail_tot > 0 else 0
            except Exception:
                pass
            sec_mount = os.environ.get("ECHO_STORAGE_MOUNT", "").strip()
            if not sec_mount or not os.path.ismount(sec_mount):
                sec_mount = ""
                for base in ("/mnt", "/media", f"/run/media/{os.environ.get('USER', '')}"):
                    if not os.path.isdir(base):
                        continue
                    try:
                        for entry in sorted(os.listdir(base)):
                            cand = os.path.join(base, entry)
                            if os.path.ismount(cand):
                                sec_mount = cand
                                break
                    except OSError:
                        pass
                    if sec_mount:
                        break
            if sec_mount:
                try:
                    st = os.statvfs(sec_mount)
                    tot = (st.f_blocks * st.f_frsize) / (1024**3)
                    used = ((st.f_blocks - st.f_bfree) * st.f_frsize) / (1024**3)
                    avail_tot = ((st.f_blocks - st.f_bfree + st.f_bavail) * st.f_frsize) / (1024**3)
                    data["storTotalGb"] = int(round(tot))
                    data["storUsedGb"] = int(round(used))
                    data["storPct"] = int(round(100 * used / avail_tot)) if avail_tot > 0 else 0
                    data["hasStor"] = True
                except Exception:
                    data["hasStor"] = False
            else:
                data["hasStor"] = False

        # Processes: CPU%, RAM (RSS MB), and per-process DRM GPU%
        try:
            sort_flag = "-rss" if self._proc_sort == "mem" else "-pcpu"
            out = subprocess.check_output(
                ["ps", "-eo", "pid,pcpu,rss,comm", f"--sort={sort_flag}", "--no-headers"],
                text=True,
                stderr=subprocess.DEVNULL,
                timeout=1.5,
            )
            candidates = []
            for line in out.splitlines():
                parts = line.strip().split(None, 3)
                if len(parts) < 4:
                    continue
                try:
                    pid = int(parts[0])
                    cpu_val = float(parts[1])
                    rss_mb = int(parts[2]) / 1024.0
                except ValueError:
                    continue
                name = parts[3]
                if name == "ps":
                    continue
                candidates.append((pid, cpu_val, rss_mb, name))
                if len(candidates) >= 24:
                    break

            ts_now_ns = time.monotonic_ns()
            next_gpu_ns: dict[int, tuple[int, int]] = {}
            procs = []
            for pid, cpu_val, rss_mb, name in candidates:
                gfx_ns = 0
                fdinfo_dir = f"/proc/{pid}/fdinfo"
                try:
                    for fname in os.listdir(fdinfo_dir):
                        try:
                            with open(f"{fdinfo_dir}/{fname}", "r", encoding="utf-8", errors="ignore") as f:
                                for ln in f:
                                    if ln.startswith("drm-engine-gfx:"):
                                        gfx_ns += int(ln.split()[1])
                        except OSError:
                            continue
                except OSError:
                    pass
                prev = self._prev_gpu_ns.get(pid)
                gpu_pct = 0
                if prev is not None:
                    prev_ns, prev_ts = prev
                    dns = gfx_ns - prev_ns
                    dts = ts_now_ns - prev_ts
                    if dts > 0 and dns > 0:
                        gpu_pct = min(100, int((dns * 100) // dts))
                if gfx_ns > 0:
                    next_gpu_ns[pid] = (gfx_ns, ts_now_ns)

                mem_str = f"{rss_mb / 1024.0:.1f}G" if rss_mb >= 1024.0 else f"{int(round(rss_mb))}M"
                procs.append(
                    {
                        "pid": str(pid),
                        "name": name,
                        "cpu": round(cpu_val, 1),
                        "memMb": int(round(rss_mb)),
                        "memStr": mem_str,
                        "gpu": gpu_pct,
                    }
                )
            self._prev_gpu_ns = next_gpu_ns

            if self._proc_sort == "mem":
                procs.sort(key=lambda x: (-x["memMb"], -x["cpu"]))
            elif self._proc_sort == "gpu":
                procs.sort(key=lambda x: (-x["gpu"], -x["cpu"], -x["memMb"]))
            else:
                procs.sort(key=lambda x: (-x["cpu"], -x["memMb"]))
            data["topProcs"] = procs[:16]
        except Exception:
            pass

        self._perfReady.emit(data)

    def _apply_perf(self, data: dict):
        self._perf_data = data
        self.perfChanged.emit()

    @pyqtProperty("QVariantMap", notify=perfChanged)
    def perfData(self):
        return self._perf_data

    # ── 1. Workspace Selector (Hyprland) ────────────────────────────────────
    def _collect_workspaces(self):
        env = host_subprocess_env(need_hypr=True)
        try:
            mons = json.loads(
                subprocess.check_output(
                    ["hyprctl", "-j", "monitors"], env=env, text=True, stderr=subprocess.DEVNULL, timeout=2.0
                )
            )
            wss = json.loads(
                subprocess.check_output(
                    ["hyprctl", "-j", "workspaces"], env=env, text=True, stderr=subprocess.DEVNULL, timeout=2.0
                )
            )
            clients = json.loads(
                subprocess.check_output(
                    ["hyprctl", "-j", "clients"], env=env, text=True, stderr=subprocess.DEVNULL, timeout=2.0
                )
            )
        except Exception:
            return

        ws_win_counts: dict[int, int] = {}
        for w in wss:
            wid = int(w.get("id", -1))
            if wid > 0:
                ws_win_counts[wid] = int(w.get("windows", 0))

        ws_apps: dict[int, list[str]] = {}
        for c in clients:
            wid = int((c.get("workspace") or {}).get("id", -1))
            if wid <= 0:
                continue
            cls = (c.get("class") or c.get("initialClass") or c.get("title") or "").strip()
            if not cls:
                continue
            short = cls.split(".")[-1]
            arr = ws_apps.setdefault(wid, [])
            if short not in arr and len(arr) < 3:
                arr.append(short)

        # Filter out HEADLESS-* outputs and sort primary (largest pixel area) first.
        real_mons = [m for m in mons if not str(m.get("name", "")).startswith("HEADLESS")]
        real_mons.sort(key=lambda m: (-(int(m.get("width", 0)) * int(m.get("height", 0))), int(m.get("x", 0))))

        result = []
        multi = len(real_mons) > 1
        for idx, m in enumerate(real_mons[:2]):
            mname = str(m.get("name", ""))
            active_id = int((m.get("activeWorkspace") or {}).get("id", -1))
            if multi:
                slot_ids = [1, 3, 5, 7, 9] if idx == 0 else [2, 4, 6, 8, 10]
            else:
                slot_ids = list(range(1, 11))
            ws_items = []
            for wid in slot_ids:
                wins = ws_win_counts.get(wid, 0)
                ws_items.append(
                    {
                        "id": wid,
                        "kanji": KANJI_NUMBERS[wid - 1] if 1 <= wid <= len(KANJI_NUMBERS) else str(wid),
                        "active": wid == active_id,
                        "occupied": wins > 0,
                        "windows": wins,
                        "apps": ws_apps.get(wid, []),
                    }
                )
            result.append(
                {
                    "name": mname,
                    "role": "Primary" if idx == 0 else "Secondary",
                    "res": f"{m.get('width', 0)}×{m.get('height', 0)}",
                    "activeId": active_id,
                    "focused": bool(m.get("focused", False)),
                    "workspaces": ws_items,
                }
            )
        self._wsReady.emit(result)

    def _apply_workspaces(self, mons: list):
        self._workspace_monitors = mons
        self.workspacesChanged.emit()

    @pyqtProperty("QVariantList", notify=workspacesChanged)
    def workspaceMonitors(self):
        return self._workspace_monitors

    @pyqtSlot(int)
    def focusWorkspace(self, ws_id: int):
        ws_id = int(ws_id)
        if ws_id < 1 or ws_id > 10:
            return
        # Optimistic active highlight update
        updated = []
        for mon in self._workspace_monitors:
            mcopy = dict(mon)
            wlist = []
            contains = any(w["id"] == ws_id for w in mon.get("workspaces", []))
            for w in mon.get("workspaces", []):
                wc = dict(w)
                if contains:
                    wc["active"] = wc["id"] == ws_id
                wlist.append(wc)
            if contains:
                mcopy["activeId"] = ws_id
            mcopy["workspaces"] = wlist
            updated.append(mcopy)
        if updated:
            self._workspace_monitors = updated
            self.workspacesChanged.emit()

        def worker():
            env = host_subprocess_env(need_hypr=True)
            res = subprocess.run(
                ["hyprctl", "dispatch", f"hl.dsp.focus({{workspace = {ws_id}}})"],
                env=env,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=2.0,
            )
            if res.returncode != 0:
                subprocess.run(
                    ["hyprctl", "dispatch", "workspace", str(ws_id)],
                    env=env,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    timeout=2.0,
                )
            time.sleep(0.12)
            self._collect_workspaces()

        threading.Thread(target=worker, daemon=True).start()
        self.toastRequested.emit(f"Workspace {ws_id}")

    # ── 2. Theme / Vibe Selector ────────────────────────────────────────────
    def _load_vibe_control_state(self):
        try:
            self._current_vibe = VIBE_CURRENT.read_text(encoding="utf-8").strip()
        except Exception:
            pass
        self._vibe_auto = not VIBE_OVERRIDE.exists()
        try:
            raw = VIBE_RGB_TOGGLES.read_text(encoding="utf-8").strip()
            if raw:
                parsed = json.loads(raw)
                if isinstance(parsed.get("audioReactive"), bool):
                    self._audio_reactive_on = parsed["audioReactive"]
                if isinstance(parsed.get("albumArt"), bool):
                    self._album_art_on = parsed["albumArt"]
        except Exception:
            pass
        self.vibeControlChanged.emit()

    @pyqtProperty(str, notify=vibeControlChanged)
    def currentVibe(self):
        return self._current_vibe

    @pyqtProperty(bool, notify=vibeControlChanged)
    def vibeAutoMode(self):
        return self._vibe_auto

    @pyqtProperty(bool, notify=vibeControlChanged)
    def audioReactiveOn(self):
        return self._audio_reactive_on

    @pyqtProperty(bool, notify=vibeControlChanged)
    def albumArtOn(self):
        return self._album_art_on

    @pyqtSlot(str)
    def setVibe(self, vibe_name: str):
        vibe_name = vibe_name.strip().lower()
        if not re.match(r"^[a-z]+-[a-z]+$", vibe_name):
            return
        was_matugen = self._matugen_active
        self._matugen_active = False
        self._current_vibe = vibe_name
        self._vibe_auto = False
        self.themeChanged.emit()
        self.vibeControlChanged.emit()
        self.toastRequested.emit(f"Theme · {vibe_name}")

        def worker():
            env = host_subprocess_env(need_hypr=True)
            if was_matugen and MATUGEN_BIN.is_file():
                subprocess.run(
                    [str(MATUGEN_BIN), "disable"],
                    env=env,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    timeout=10.0,
                )
            try:
                VIBE_OVERRIDE.parent.mkdir(parents=True, exist_ok=True)
                tmp = VIBE_OVERRIDE.with_suffix(".tmp")
                tmp.write_text(vibe_name, encoding="utf-8")
                tmp.replace(VIBE_OVERRIDE)
            except Exception:
                pass
            if VIBE_MANAGER_BIN.is_file():
                subprocess.run(
                    [str(VIBE_MANAGER_BIN), vibe_name],
                    env=env,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    timeout=10.0,
                )

        threading.Thread(target=worker, daemon=True).start()
        QTimer.singleShot(450, self._load_theme)
        QTimer.singleShot(500, self._load_vibe_control_state)

    @pyqtSlot()
    def setVibeAuto(self):
        was_matugen = self._matugen_active
        try:
            VIBE_OVERRIDE.unlink(missing_ok=True)
        except Exception:
            pass
        self._matugen_active = False
        self._vibe_auto = True
        self.themeChanged.emit()
        self.vibeControlChanged.emit()
        self.toastRequested.emit("Theme · Auto Vibe enabled")
        if was_matugen and MATUGEN_BIN.is_file():
            def worker():
                env = host_subprocess_env(need_hypr=True)
                subprocess.run(
                    [str(MATUGEN_BIN), "disable"],
                    env=env,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    timeout=10.0,
                )
            threading.Thread(target=worker, daemon=True).start()
            QTimer.singleShot(450, self._load_theme)

    @pyqtSlot()
    def shuffleDesktopWallpapers(self):
        vibe = self._current_vibe or "clear-night"
        self.toastRequested.emit("Shuffling desktop wallpapers…")

        def worker():
            env = host_subprocess_env(need_hypr=True)
            if VIBE_WALLPAPER_POOL_BIN.is_file():
                subprocess.run(
                    [str(VIBE_WALLPAPER_POOL_BIN), vibe],
                    env=env,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    timeout=8.0,
                )

        threading.Thread(target=worker, daemon=True).start()

    @pyqtSlot(str, bool)
    def setRgbToggle(self, key: str, value: bool):
        if key == "audioReactive":
            self._audio_reactive_on = bool(value)
        elif key == "albumArt":
            self._album_art_on = bool(value)
        else:
            return
        self.vibeControlChanged.emit()
        try:
            VIBE_RGB_TOGGLES.parent.mkdir(parents=True, exist_ok=True)
            tmp = VIBE_RGB_TOGGLES.with_suffix(".tmp")
            tmp.write_text(
                json.dumps(
                    {
                        "audioReactive": self._audio_reactive_on,
                        "albumArt": self._album_art_on,
                    },
                    indent=4,
                ),
                encoding="utf-8",
            )
            tmp.replace(VIBE_RGB_TOGGLES)
        except Exception:
            pass
        if key == "albumArt":
            env = host_subprocess_env()
            subprocess.Popen(
                ["systemctl", "--user", "start" if value else "stop", "vibe-media.service"],
                env=env,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )

    # ── 3. Audio (Host PipeWire / PulseAudio + EasyEffects) ─────────────────
    @staticmethod
    def _parse_pactl_devices(text: str, prefix_re: str, skip_monitor: bool = False) -> list[dict]:
        devices = []
        cur_name = ""
        cur_desc = ""
        for line in text.splitlines():
            if line.startswith("\tName:"):
                cur_name = line.split(":", 1)[1].strip()
                cur_desc = ""
            elif line.startswith("\tDescription:"):
                cur_desc = line.split(":", 1)[1].strip()
                if cur_name and re.match(prefix_re, cur_name):
                    if skip_monitor and cur_name.endswith(".monitor"):
                        continue
                    icon = "speaker"
                    if cur_name == "echo_show_speaker":
                        icon = "smart_display"
                    elif "bluez" in cur_name:
                        icon = "headset" if not skip_monitor else "bluetooth_audio"
                    elif "hdmi" in cur_name:
                        icon = "tv"
                    elif skip_monitor:
                        icon = "mic"
                    devices.append({"name": cur_name, "label": cur_desc or cur_name, "icon": icon})
        return devices

    @staticmethod
    def _parse_first_pct(text: str) -> int:
        m = re.search(r"/\s*(\d+)%", text)
        return min(150, int(m.group(1))) if m else 0

    def _collect_audio(self):
        env = host_subprocess_env()
        data = dict(self._audio_data)

        def run_out(cmd: list[str], timeout: float = 2.0) -> str:
            try:
                return subprocess.check_output(cmd, env=env, text=True, stderr=subprocess.DEVNULL, timeout=timeout).strip()
            except Exception:
                return ""

        # Resolve active hardware endpoints via ricectl (fallback pactl)
        sink = run_out([str(RICECTL_BIN), "audio", "resolve-endpoint", "sink"]) if RICECTL_BIN.is_file() else ""
        if not sink:
            sink = run_out(["pactl", "get-default-sink"])
        source = run_out([str(RICECTL_BIN), "audio", "resolve-endpoint", "source"]) if RICECTL_BIN.is_file() else ""
        if not source:
            source = run_out(["pactl", "get-default-source"])

        sinks_raw = run_out(["pactl", "list", "sinks"])
        sources_raw = run_out(["pactl", "list", "sources"])
        sinks = self._parse_pactl_devices(sinks_raw, r"^(alsa_output\.|bluez_output\.|echo_show_speaker$)")
        sources = self._parse_pactl_devices(sources_raw, r"^(alsa|bluez)_input\.", skip_monitor=True)

        data["sinkName"] = sink
        data["sourceName"] = source
        data["sinks"] = sinks
        data["sources"] = sources
        data["sinkLabel"] = next((s["label"] for s in sinks if s["name"] == sink), sink.split(".")[-1] if sink else "Output")
        data["sourceLabel"] = next((s["label"] for s in sources if s["name"] == source), source.split(".")[-1] if source else "Input")

        if sink:
            if not self._sink_vol_timer.isActive():
                data["sinkVolume"] = min(100, self._parse_first_pct(run_out(["pactl", "get-sink-volume", sink])))
            data["sinkMuted"] = "yes" in run_out(["pactl", "get-sink-mute", sink]).lower()
        if source:
            if not self._src_vol_timer.isActive():
                data["sourceVolume"] = min(100, self._parse_first_pct(run_out(["pactl", "get-source-volume", source])))
            data["sourceMuted"] = "yes" in run_out(["pactl", "get-source-mute", source]).lower()

        # EasyEffects presets
        presets = []
        if EASYEFFECTS_OUT_DIR.is_dir():
            for p in sorted(EASYEFFECTS_OUT_DIR.glob("*.json")):
                presets.append({"name": p.stem})
        data["eqPresets"] = presets
        if presets:
            last_p = run_out(["easyeffects", "--last-loaded-preset", "output"], timeout=1.5)
            if last_p:
                data["eqActivePreset"] = last_p.splitlines()[-1].strip()
            byp = run_out(["easyeffects", "--bypass", "3"], timeout=1.5)
            if byp:
                data["eqBypassed"] = byp.splitlines()[-1].strip() == "1"

        self._audioReady.emit(data)

    def _apply_audio(self, data: dict):
        self._audio_data = data
        self.audioChanged.emit()

    @pyqtProperty("QVariantMap", notify=audioChanged)
    def audioData(self):
        return self._audio_data

    @pyqtSlot(int)
    def setOutputVolume(self, pct: int):
        pct = max(0, min(100, int(pct)))
        self._pending_sink_vol = pct
        d = dict(self._audio_data)
        d["sinkVolume"] = pct
        self._audio_data = d
        self.audioChanged.emit()
        self._sink_vol_timer.start()

    def _commit_output_volume(self):
        sink = self._audio_data.get("sinkName", "")
        if not sink or self._pending_sink_vol < 0:
            return
        subprocess.Popen(
            ["pactl", "set-sink-volume", sink, f"{self._pending_sink_vol}%"],
            env=host_subprocess_env(),
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )

    @pyqtSlot()
    def toggleOutputMute(self):
        sink = self._audio_data.get("sinkName", "")
        if not sink:
            return
        d = dict(self._audio_data)
        d["sinkMuted"] = not d.get("sinkMuted", False)
        self._audio_data = d
        self.audioChanged.emit()

        def worker():
            subprocess.run(
                ["pactl", "set-sink-mute", sink, "toggle"],
                env=host_subprocess_env(),
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=2.0,
            )
            self._collect_audio()

        threading.Thread(target=worker, daemon=True).start()

    @pyqtSlot(str)
    def selectOutputSink(self, name: str):
        if not name:
            return
        self.toastRequested.emit("Switching audio output…")

        def worker():
            env = host_subprocess_env()
            if RICECTL_BIN.is_file():
                subprocess.run(
                    [str(RICECTL_BIN), "audio", "switch-output", name],
                    env=env,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    timeout=3.0,
                )
            else:
                subprocess.run(
                    ["pactl", "set-default-sink", name],
                    env=env,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    timeout=2.0,
                )
            time.sleep(0.15)
            self._collect_audio()

        threading.Thread(target=worker, daemon=True).start()

    @pyqtSlot(int)
    def setInputVolume(self, pct: int):
        pct = max(0, min(100, int(pct)))
        self._pending_src_vol = pct
        d = dict(self._audio_data)
        d["sourceVolume"] = pct
        self._audio_data = d
        self.audioChanged.emit()
        self._src_vol_timer.start()

    def _commit_input_volume(self):
        src = self._audio_data.get("sourceName", "")
        if not src or self._pending_src_vol < 0:
            return
        subprocess.Popen(
            ["pactl", "set-source-volume", src, f"{self._pending_src_vol}%"],
            env=host_subprocess_env(),
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )

    @pyqtSlot()
    def toggleInputMute(self):
        src = self._audio_data.get("sourceName", "")
        if not src:
            return
        d = dict(self._audio_data)
        d["sourceMuted"] = not d.get("sourceMuted", False)
        self._audio_data = d
        self.audioChanged.emit()

        def worker():
            subprocess.run(
                ["pactl", "set-source-mute", src, "toggle"],
                env=host_subprocess_env(),
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=2.0,
            )
            self._collect_audio()

        threading.Thread(target=worker, daemon=True).start()

    @pyqtSlot(str)
    def selectInputSource(self, name: str):
        if not name:
            return
        self.toastRequested.emit("Switching microphone…")

        def worker():
            subprocess.run(
                ["pactl", "set-default-source", name],
                env=host_subprocess_env(),
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=2.0,
            )
            time.sleep(0.15)
            self._collect_audio()

        threading.Thread(target=worker, daemon=True).start()

    @pyqtSlot(str)
    def loadEqPreset(self, preset: str):
        if not preset:
            return
        d = dict(self._audio_data)
        d["eqActivePreset"] = preset
        d["eqBypassed"] = False
        self._audio_data = d
        self.audioChanged.emit()
        self.toastRequested.emit(f"EQ · {preset}")

        def worker():
            env = host_subprocess_env()
            subprocess.run(["easyeffects", "--bypass", "2"], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=2.0)
            subprocess.run(["easyeffects", "--load-preset", preset], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=3.0)

        threading.Thread(target=worker, daemon=True).start()

    @pyqtSlot(bool)
    def setEqBypass(self, bypass: bool):
        d = dict(self._audio_data)
        d["eqBypassed"] = bool(bypass)
        self._audio_data = d
        self.audioChanged.emit()
        subprocess.Popen(
            ["easyeffects", "--bypass", "1" if bypass else "2"],
            env=host_subprocess_env(),
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )

    # ── 4. System Networking & Bluetooth ────────────────────────────────────
    def _collect_net(self, scan: bool = False):
        env = host_subprocess_env()
        data = dict(self._net_data)
        if scan:
            data["scanning"] = True
            self._netReady.emit(dict(data))

        def run_out(cmd: list[str], timeout: float = 4.0) -> str:
            try:
                return subprocess.check_output(cmd, env=env, text=True, stderr=subprocess.DEVNULL, timeout=timeout).strip()
            except Exception:
                return ""

        wifi_radio = run_out(["nmcli", "radio", "wifi"], timeout=2.0).lower()
        data["wifiEnabled"] = wifi_radio == "enabled"

        # Active Wi-Fi
        ssid = ""
        sig = 0
        dev = ""
        wifi_out = run_out(["nmcli", "-t", "-f", "IN-USE,SIGNAL,DEVICE,SSID", "dev", "wifi", "list", "--rescan", "no"], timeout=3.0)
        for line in wifi_out.splitlines():
            if line.startswith("*:"):
                parts = line.split(":", 3)
                if len(parts) >= 4:
                    try:
                        sig = int(parts[1])
                    except ValueError:
                        sig = 0
                    dev = parts[2]
                    ssid = parts[3].replace(r"\:", ":")
                break

        # Active Ethernet
        wired = False
        eth_out = run_out(["nmcli", "-t", "-f", "TYPE,STATE,DEVICE", "dev", "status"], timeout=2.0)
        for line in eth_out.splitlines():
            parts = line.split(":")
            if len(parts) >= 3 and parts[0] == "ethernet" and parts[1] == "connected":
                wired = True
                if not dev:
                    dev = parts[2]
                break

        ip_addr = ""
        if dev:
            ip_out = run_out(["ip", "-4", "addr", "show", "dev", dev, "scope", "global"], timeout=2.0)
            m = re.search(r"inet\s+([0-9.]+)/", ip_out)
            if m:
                ip_addr = m.group(1)
        if not ip_addr:
            ip_out = run_out(["ip", "-4", "addr", "show", "scope", "global"], timeout=2.0)
            m = re.search(r"inet\s+([0-9.]+)/", ip_out)
            if m:
                ip_addr = m.group(1)

        data["wired"] = wired
        data["ssid"] = ssid
        data["signalPct"] = sig
        data["iface"] = dev
        data["ipAddr"] = ip_addr
        data["connected"] = bool(ssid) or wired

        # Saved / visible Wi-Fi networks list (on initial load or explicit scan)
        if scan or not data.get("networks"):
            nets = []
            if RICECTL_BIN.is_file() and data["wifiEnabled"]:
                raw_nets = run_out([str(RICECTL_BIN), "misc", "wifi-list"], timeout=6.0)
                for line in raw_nets.splitlines():
                    p = line.strip().split("|")
                    if len(p) < 4:
                        continue
                    n_ssid = "|".join(p[1 : len(p) - 2])
                    if not n_ssid:
                        continue
                    try:
                        n_sig = int(p[-2])
                    except ValueError:
                        n_sig = 0
                    nets.append(
                        {
                            "inUse": p[0] == "1",
                            "ssid": n_ssid,
                            "signal": n_sig,
                            "secured": p[-1] == "1",
                        }
                    )
            data["networks"] = nets

        data["scanning"] = False
        self._netReady.emit(data)

    def _apply_net(self, data: dict):
        self._net_data = data
        self.netBtChanged.emit()

    @pyqtProperty("QVariantMap", notify=netBtChanged)
    def netData(self):
        return self._net_data

    @pyqtSlot(bool)
    def setWifiEnabled(self, enabled: bool):
        d = dict(self._net_data)
        d["wifiEnabled"] = bool(enabled)
        self._net_data = d
        self.netBtChanged.emit()
        self.toastRequested.emit("Wi-Fi On" if enabled else "Wi-Fi Off")

        def worker():
            subprocess.run(
                ["nmcli", "radio", "wifi", "on" if enabled else "off"],
                env=host_subprocess_env(),
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=4.0,
            )
            time.sleep(0.5)
            self._collect_net(scan=enabled)

        threading.Thread(target=worker, daemon=True).start()

    @pyqtSlot()
    def scanWifi(self):
        self._run_bg("net", lambda: self._collect_net(scan=True))

    @pyqtSlot(str)
    def connectWifi(self, ssid: str):
        if not ssid:
            return
        self.toastRequested.emit(f"Connecting to {ssid}…")

        def worker():
            res = subprocess.run(
                ["nmcli", "dev", "wifi", "connect", ssid],
                env=host_subprocess_env(),
                stdout=subprocess.DEVNULL,
                stderr=subprocess.PIPE,
                text=True,
                timeout=12.0,
            )
            if res.returncode != 0:
                self.toastRequested.emit(f"Could not connect to {ssid}")
            self._collect_net(scan=True)

        threading.Thread(target=worker, daemon=True).start()

    @pyqtSlot()
    def disconnectWifi(self):
        iface = self._net_data.get("iface") or "wlan0"
        self.toastRequested.emit("Disconnecting Wi-Fi…")

        def worker():
            subprocess.run(
                ["nmcli", "dev", "disconnect", "--", iface],
                env=host_subprocess_env(),
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=5.0,
            )
            self._collect_net(scan=True)

        threading.Thread(target=worker, daemon=True).start()

    def _collect_bt(self):
        env = host_subprocess_env()
        data = dict(self._bt_data)

        def run_out(cmd: list[str], timeout: float = 3.0) -> str:
            try:
                return subprocess.check_output(cmd, env=env, text=True, stderr=subprocess.DEVNULL, timeout=timeout)
            except Exception:
                return ""

        show_out = run_out(["bluetoothctl", "show"])
        powered = "Powered: yes" in show_out
        data["powered"] = powered

        devs: list[dict] = []
        seen_macs: set[str] = set()
        if powered and RICECTL_BIN.is_file():
            raw = run_out([str(RICECTL_BIN), "bt", "devices"], timeout=4.0)
            for line in raw.splitlines():
                p = line.strip().split("|")
                if len(p) < 4 or not p[0]:
                    continue
                mac = p[0]
                if mac in seen_macs:
                    continue
                seen_macs.add(mac)
                name = "|".join(p[1 : len(p) - 2])
                devs.append(
                    {
                        "mac": mac,
                        "name": name or mac,
                        "connected": p[-2] == "1",
                        "paired": p[-1] == "1",
                    }
                )
        devs.sort(key=lambda x: (not x["connected"], not x["paired"], x["name"].lower()))
        connected_devs = [d for d in devs if d["connected"]]
        data["devices"] = devs
        data["connectedCount"] = len(connected_devs)
        data["connectedName"] = connected_devs[0]["name"] if connected_devs else ""
        data["scanning"] = self._bt_scan_proc is not None and self._bt_scan_proc.poll() is None
        self._btReady.emit(data)

    def _apply_bt(self, data: dict):
        self._bt_data = data
        self.netBtChanged.emit()

    @pyqtProperty("QVariantMap", notify=netBtChanged)
    def btData(self):
        return self._bt_data

    def _stop_bt_scan(self):
        proc = self._bt_scan_proc
        self._bt_scan_proc = None
        if proc is not None and proc.poll() is None:
            try:
                proc.terminate()
            except Exception:
                pass
            subprocess.Popen(
                ["bluetoothctl", "scan", "off"],
                env=host_subprocess_env(),
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )

    @pyqtSlot(bool)
    def setBluetoothPower(self, enabled: bool):
        d = dict(self._bt_data)
        d["powered"] = bool(enabled)
        self._bt_data = d
        self.netBtChanged.emit()
        self.toastRequested.emit("Bluetooth On" if enabled else "Bluetooth Off")

        def worker():
            subprocess.run(
                ["bluetoothctl", "power", "on" if enabled else "off"],
                env=host_subprocess_env(),
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=4.0,
            )
            time.sleep(0.3)
            self._collect_bt()

        threading.Thread(target=worker, daemon=True).start()

    @pyqtSlot()
    def scanBluetooth(self):
        if self._bt_scan_proc is not None and self._bt_scan_proc.poll() is None:
            return
        d = dict(self._bt_data)
        d["scanning"] = True
        self._bt_data = d
        self.netBtChanged.emit()
        self.toastRequested.emit("Scanning Bluetooth devices…")

        def worker():
            env = host_subprocess_env()
            proc = subprocess.Popen(
                ["bash", "-c", "(echo 'scan on'; sleep 14) | bluetoothctl"],
                env=env,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
            self._bt_scan_proc = proc
            for _ in range(7):
                if proc.poll() is not None:
                    break
                time.sleep(2.0)
                self._collect_bt()
            self._stop_bt_scan()
            self._collect_bt()

        threading.Thread(target=worker, daemon=True).start()

    @pyqtSlot(str, bool, bool)
    def bluetoothDeviceAction(self, mac: str, do_pair: bool, do_connect: bool):
        if not MAC_RE.match(mac or ""):
            return
        verb = "Pairing" if do_pair else ("Connecting" if do_connect else "Disconnecting")
        self.toastRequested.emit(f"Bluetooth · {verb}…")

        def worker():
            env = host_subprocess_env()
            if do_pair:
                subprocess.run(
                    [
                        "bash",
                        "-c",
                        "(printf 'agent NoInputNoOutput\\ndefault-agent\\npair %s\\ntrust %s\\nconnect %s\\n' \"$1\" \"$1\" \"$1\"; sleep 12; echo quit) | bluetoothctl",
                        "_",
                        mac,
                    ],
                    env=env,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    timeout=18.0,
                )
            else:
                subprocess.run(
                    ["bluetoothctl", "connect" if do_connect else "disconnect", mac],
                    env=env,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    timeout=12.0,
                )
            self._collect_bt()

        threading.Thread(target=worker, daemon=True).start()

    # ── 5. System Power ─────────────────────────────────────────────────────
    @pyqtSlot(str)
    def runPowerAction(self, action: str):
        commands = {
            "lock": [
                "bash", "-c",
                '[ -x "$HOME/.config/hypr/scripts/lock.sh" ] && "$HOME/.config/hypr/scripts/lock.sh"'
                ' || qs ipc call lockscreen lock || hyprlock',
            ],
            "suspend": ["bash", "-c", "systemctl suspend || systemctl suspend -i"],
            "hibernate": ["bash", "-c", "systemctl hibernate || systemctl hibernate -i"],
            "logout": [
                "bash", "-c",
                "uwsm check is-active >/dev/null 2>&1 && uwsm stop"
                " || hyprctl dispatch 'hl.dsp.exit()' || hyprctl dispatch exit",
            ],
            "reboot": ["bash", "-c", "systemctl reboot || systemctl reboot -i"],
            "poweroff": ["bash", "-c", "systemctl poweroff || systemctl poweroff -i"],
        }
        cmd = commands.get(action)
        if not cmd:
            return
        self.toastRequested.emit(f"Executing {action}…")

        def worker():
            try:
                res = subprocess.run(
                    cmd,
                    env=host_subprocess_env(need_hypr=True),
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.PIPE,
                    text=True,
                    start_new_session=True,
                )
                if res.returncode != 0:
                    err = (res.stderr or "").strip().splitlines()
                    msg = err[-1] if err else f"exit {res.returncode}"
                    print(f"[echo-panel] power action '{action}' failed: {msg}", file=sys.stderr)
                    self.toastRequested.emit(f"{action} failed: {msg[:80]}")
            except Exception as exc:
                print(f"[echo-panel] power action failed: {exc}", file=sys.stderr)
                self.toastRequested.emit(f"{action} failed")

        threading.Thread(target=worker, daemon=True).start()


    # ── 6. Time & Location (Synced with Desktop Quickshell) ─────────────────
    def _load_time_settings(self):
        if not TIME_SETTINGS_PATH.exists():
            try:
                TIME_SETTINGS_PATH.parent.mkdir(parents=True, exist_ok=True)
                tmp = TIME_SETTINGS_PATH.with_suffix(".tmp")
                tmp.write_text(json.dumps({"use24Hour": self._use_24h}, indent=4) + "\n", encoding="utf-8")
                tmp.replace(TIME_SETTINGS_PATH)
            except Exception:
                pass
        try:
            data = json.loads(TIME_SETTINGS_PATH.read_text(encoding="utf-8"))
            if isinstance(data.get("use24Hour"), bool):
                self._use_24h = data["use24Hour"]
        except Exception:
            pass
        if hasattr(self, "_watcher") and TIME_SETTINGS_PATH.exists() and str(TIME_SETTINGS_PATH) not in self._watcher.files():
            self._watcher.addPath(str(TIME_SETTINGS_PATH))
        self.timeSettingsChanged.emit()

    def _load_weather_conf(self):
        d = dict(self._time_loc_data)
        try:
            raw = WEATHER_CONF_PATH.read_text(encoding="utf-8")
            for line in raw.splitlines():
                s = line.strip()
                m = re.match(r'^LAT=["\']?([^"\'\s#]+)["\']?', s)
                if m:
                    d["lat"] = m.group(1)
                    continue
                m = re.match(r'^LON=["\']?([^"\'\s#]+)["\']?', s)
                if m:
                    d["lon"] = m.group(1)
                    continue
                m = re.match(r'^DEFAULT_VIBE=["\']?([^"\'\s#]+)["\']?', s)
                if m:
                    d["defaultVibe"] = m.group(1)
                    continue
                m = re.match(r'^#?\s*LOCATION_NAME=["\']([^"\']+)["\']', s)
                if m:
                    d["locationName"] = m.group(1)
        except Exception:
            pass
        self._time_loc_data = d
        self.timeSettingsChanged.emit()

    def _collect_timezone(self):
        d = dict(self._time_loc_data)
        try:
            tz = subprocess.check_output(
                ["timedatectl", "show", "-p", "Timezone", "--value"],
                env=host_subprocess_env(),
                text=True,
                stderr=subprocess.DEVNULL,
                timeout=2.0,
            ).strip()
            if tz:
                d["timezone"] = tz
        except Exception:
            pass
        self._timeLocReady.emit(d)

    def _apply_time_loc(self, d: dict):
        self._time_loc_data = d
        self.timeSettingsChanged.emit()

    @pyqtProperty(bool, notify=timeSettingsChanged)
    def use24Hour(self):
        return self._use_24h

    @pyqtProperty("QVariantMap", notify=timeSettingsChanged)
    def timeLocationData(self):
        return self._time_loc_data

    @pyqtSlot(bool)
    def setUse24Hour(self, val: bool):
        val = bool(val)
        if self._use_24h == val:
            return
        self._use_24h = val
        try:
            TIME_SETTINGS_PATH.parent.mkdir(parents=True, exist_ok=True)
            tmp = TIME_SETTINGS_PATH.with_suffix(".tmp")
            tmp.write_text(json.dumps({"use24Hour": val}, indent=4) + "\n", encoding="utf-8")
            tmp.replace(TIME_SETTINGS_PATH)
        except Exception:
            pass
        self.timeSettingsChanged.emit()
        self.toastRequested.emit("Clock · 24-Hour" if val else "Clock · 12-Hour")

    @pyqtSlot(str, str, str)
    def setLocation(self, name: str, lat: str, lon: str):
        try:
            lat_f = float(lat)
            lon_f = float(lon)
            if not (-90.0 <= lat_f <= 90.0 and -180.0 <= lon_f <= 180.0):
                return
        except ValueError:
            return
        clean_lat = f"{lat_f:.4f}"
        clean_lon = f"{lon_f:.4f}"
        clean_name = re.sub(r'["\r\n]', "", name or "").strip() or f"{clean_lat}, {clean_lon}"
        d = dict(self._time_loc_data)
        d["lat"] = clean_lat
        d["lon"] = clean_lon
        d["locationName"] = clean_name
        self._time_loc_data = d
        self.timeSettingsChanged.emit()
        try:
            WEATHER_CONF_PATH.parent.mkdir(parents=True, exist_ok=True)
            conf = (
                "# Weather coordinates and fallback vibe read by vibe-engine.\n"
                f'DEFAULT_VIBE="{d.get("defaultVibe") or "clear-night"}"\n\n'
                f'LAT="{clean_lat}"\n'
                f'LON="{clean_lon}"\n'
                f'# LOCATION_NAME="{clean_name}"\n'
            )
            tmp = WEATHER_CONF_PATH.with_suffix(".tmp")
            tmp.write_text(conf, encoding="utf-8")
            tmp.replace(WEATHER_CONF_PATH)
        except Exception:
            pass
        self.toastRequested.emit(f"Location · {clean_name}")
        self.refreshWeather()

    @pyqtSlot()
    def autoDetectLocation(self):
        d = dict(self._time_loc_data)
        d["detecting"] = True
        self._time_loc_data = d
        self.timeSettingsChanged.emit()
        self.toastRequested.emit("Detecting location…")

        def worker():
            import urllib.request
            try:
                req = urllib.request.Request("https://ipinfo.io/json", headers={"User-Agent": "EchoPanel/1.0"})
                with urllib.request.urlopen(req, timeout=8) as r:
                    info = json.loads(r.read().decode("utf-8"))
                loc = (info.get("loc") or "").split(",")
                if len(loc) == 2:
                    parts = [info.get("city", ""), info.get("region", "")]
                    name = ", ".join([p for p in parts if p])
                    lat_f = float(loc[0])
                    lon_f = float(loc[1])
                    clean_lat = f"{lat_f:.4f}"
                    clean_lon = f"{lon_f:.4f}"
                    clean_name = re.sub(r'["\r\n]', "", name).strip() or f"{clean_lat}, {clean_lon}"
                    nd = dict(self._time_loc_data)
                    nd["lat"] = clean_lat
                    nd["lon"] = clean_lon
                    nd["locationName"] = clean_name
                    nd["detecting"] = False
                    conf = (
                        "# Weather coordinates and fallback vibe read by vibe-engine.\n"
                        f'DEFAULT_VIBE="{nd.get("defaultVibe") or "clear-night"}"\n\n'
                        f'LAT="{clean_lat}"\n'
                        f'LON="{clean_lon}"\n'
                        f'# LOCATION_NAME="{clean_name}"\n'
                    )
                    tmp = WEATHER_CONF_PATH.with_suffix(".tmp")
                    tmp.write_text(conf, encoding="utf-8")
                    tmp.replace(WEATHER_CONF_PATH)
                    self._timeLocReady.emit(nd)
                    self.toastRequested.emit(f"Location · {clean_name}")
                    self._do_refresh_weather()
                    return
            except Exception:
                pass
            nd = dict(self._time_loc_data)
            nd["detecting"] = False
            self._timeLocReady.emit(nd)
            self.toastRequested.emit("Location detect failed")

        threading.Thread(target=worker, daemon=True).start()

    def _do_refresh_weather(self):
        try:
            subprocess.run(
                [
                    "bash",
                    "-c",
                    'set -o pipefail; source "$HOME/.config/hypr/weather-vibes.conf" 2>/dev/null || exit 0; '
                    '[ -n "${LAT:-}" ] && [ -n "${LON:-}" ] || exit 0; '
                    'tmp="$(mktemp "$HOME/.cache/weather_full.json.tmp.XXXXXX")"; trap \'rm -f "$tmp"\' EXIT; '
                    'if curl -sf --connect-timeout 10 --max-time 20 "https://wttr.in/${LAT},${LON}?format=j1&m" -o "$tmp" 2>/dev/null && [ -s "$tmp" ]; then '
                    'mv "$tmp" "$HOME/.cache/weather_full.json"; fi',
                ],
                env=host_subprocess_env(),
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=22.0,
            )
        except Exception:
            pass

    @pyqtSlot()
    def refreshWeather(self):
        d = dict(self._time_loc_data)
        d["refreshing"] = True
        self._time_loc_data = d
        self.timeSettingsChanged.emit()

        def worker():
            self._do_refresh_weather()
            nd = dict(self._time_loc_data)
            nd["refreshing"] = False
            self._timeLocReady.emit(nd)

        threading.Thread(target=worker, daemon=True).start()

    # ── 7. Screensaver & Idle Activity ──────────────────────────────────────
    def _load_prefs(self):
        try:
            data = json.loads(PREFS_PATH.read_text(encoding="utf-8"))
            val = int(data.get("screensaverTimeoutSecs", 120))
            if val in (0, 30, 60, 120, 300, 600):
                self._screensaver_timeout_secs = val
        except Exception:
            pass

    @pyqtProperty(int, notify=screensaverChanged)
    def screensaverTimeoutSecs(self):
        return self._screensaver_timeout_secs

    @pyqtSlot(int)
    def setScreensaverTimeout(self, secs: int):
        secs = int(secs)
        if secs not in (0, 30, 60, 120, 300, 600):
            return
        self._screensaver_timeout_secs = secs
        self.screensaverChanged.emit()
        try:
            PREFS_PATH.parent.mkdir(parents=True, exist_ok=True)
            PREFS_PATH.write_text(json.dumps({"screensaverTimeoutSecs": secs}), encoding="utf-8")
        except Exception:
            pass
        label = "Off" if secs == 0 else (f"{secs}s" if secs < 60 else f"{secs // 60}m")
        self.toastRequested.emit(f"Screensaver · {label}")

    @pyqtSlot()
    def startScreensaver(self):
        self.screensaverRequested.emit()

    def note_activity(self):
        now = time.monotonic()
        if (now - self._last_activity_ts) < 0.4:
            return
        self._last_activity_ts = now
        self.activityDetected.emit()


class ActivityFilter(QObject):
    """Captures touch/mouse/wheel/key events app-wide (including WebEngineView)."""

    _ACTIVE_TYPES = {
        QEvent.Type.TouchBegin,
        QEvent.Type.TouchUpdate,
        QEvent.Type.MouseButtonPress,
        QEvent.Type.MouseMove,
        QEvent.Type.Wheel,
        QEvent.Type.KeyPress,
    }

    def __init__(self, backend: EchoBackend, parent=None):
        super().__init__(parent)
        self._backend = backend

    def eventFilter(self, obj, event):
        if event.type() in self._ACTIVE_TYPES:
            self._backend.note_activity()
        return False


_ECHO_SPEAKER_MODULE_ID: str = ""


def _unload_existing_echo_speakers(env: dict[str, str]):
    """Unload any stale echo_show_speaker tunnel modules on the host PipeWire."""
    try:
        out = subprocess.check_output(
            ["pactl", "list", "short", "modules"],
            env=env,
            text=True,
            stderr=subprocess.DEVNULL,
            timeout=2.0,
        )
        for line in out.splitlines():
            if "sink_name=echo_show_speaker" in line:
                mod_id = line.split("\t", 1)[0].strip()
                if mod_id.isdigit():
                    subprocess.run(
                        ["pactl", "unload-module", mod_id],
                        env=env,
                        stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL,
                        timeout=2.0,
                    )
    except Exception:
        pass


def setup_echo_speaker_bridge():
    """Expose the Echo Show 5's Moonlight audio channel as a host PipeWire sink."""
    global _ECHO_SPEAKER_MODULE_ID
    if not SESSION_PULSE_SERVER or not SESSION_PULSE_SINK:
        return
    if SESSION_PULSE_SERVER == HOST_PULSE_SERVER:
        return

    # Ensure the session sink inside Hermes is unmuted and at 100% gain so
    # volume is controlled cleanly from the host PipeWire sink.
    sess_env = os.environ.copy()
    sess_env["PULSE_SERVER"] = SESSION_PULSE_SERVER
    for cmd in (
        ["pactl", "set-sink-mute", SESSION_PULSE_SINK, "0"],
        ["pactl", "set-sink-volume", SESSION_PULSE_SINK, "100%"],
    ):
        try:
            subprocess.run(cmd, env=sess_env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=2.0)
        except Exception:
            pass

    host_env = host_subprocess_env()
    _unload_existing_echo_speakers(host_env)
    try:
        mod_id = subprocess.check_output(
            [
                "pactl",
                "load-module",
                "module-tunnel-sink",
                f"server={SESSION_PULSE_SERVER}",
                f"sink={SESSION_PULSE_SINK}",
                "sink_name=echo_show_speaker",
                'sink_properties=\'device.description="Echo Show 5 Speaker"\'',
            ],
            env=host_env,
            text=True,
            stderr=subprocess.DEVNULL,
            timeout=3.0,
        ).strip()
        if mod_id.isdigit():
            _ECHO_SPEAKER_MODULE_ID = mod_id
    except Exception as exc:
        print(f"[echo-panel] echo speaker bridge skipped: {exc}", file=sys.stderr)


def teardown_echo_speaker_bridge():
    """Unload our Echo Show speaker tunnel cleanly when the session exits."""
    global _ECHO_SPEAKER_MODULE_ID
    if not _ECHO_SPEAKER_MODULE_ID:
        return
    mod_id = _ECHO_SPEAKER_MODULE_ID
    _ECHO_SPEAKER_MODULE_ID = ""
    try:
        subprocess.run(
            ["pactl", "unload-module", mod_id],
            env=host_subprocess_env(),
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=2.0,
        )
    except Exception:
        pass


def main():
    def _handle_term(_sig, _frame):
        teardown_echo_speaker_bridge()
        sys.exit(0)

    signal.signal(signal.SIGINT, _handle_term)
    signal.signal(signal.SIGTERM, _handle_term)
    atexit.register(teardown_echo_speaker_bridge)

    setup_echo_speaker_bridge()
    # Only auto-snapshot qutebrowser cookies if user hasn't chosen another browser/manual account.
    _saved_yt_src = ""
    if PREFS_PATH.is_file():
        try:
            _saved_yt_src = str(json.loads(PREFS_PATH.read_text(encoding="utf-8")).get("youtubeCookieSource") or "")
        except Exception:
            _saved_yt_src = ""
    if _saved_yt_src in ("", "qutebrowser"):
        sync_qutebrowser_cookies()

    QtWebEngineQuick.initialize()
    app = QGuiApplication(sys.argv)
    app.setApplicationName("EchoPanel")
    app.setOverrideCursor(Qt.CursorShape.BlankCursor)
    QIcon.setThemeName("breeze-dark")

    # Configure shared YouTube WebEngine profile with host cookies + qutebrowser adblock.
    YT_STORAGE_DIR.mkdir(parents=True, exist_ok=True)
    YT_CACHE_DIR.mkdir(parents=True, exist_ok=True)
    yt_profile = QQuickWebEngineProfile(app)
    yt_profile.setStorageName("echo-youtube")
    yt_profile.setPersistentStoragePath(str(YT_STORAGE_DIR))
    yt_profile.setCachePath(str(YT_CACHE_DIR))
    yt_profile.setOffTheRecord(False)
    yt_profile.setPersistentCookiesPolicy(
        QQuickWebEngineProfile.PersistentCookiesPolicy.ForcePersistentCookies
    )

    interceptor = AdBlockInterceptor(load_blocked_hosts(), yt_profile)
    yt_profile.setUrlRequestInterceptor(interceptor)

    backend = EchoBackend(app)
    backend.attach_yt_profile(yt_profile)
    activity_filter = ActivityFilter(backend, app)
    app.installEventFilter(activity_filter)

    engine = QQmlApplicationEngine()
    engine.addImageProvider("appicon", AppIconProvider())
    ctx = engine.rootContext()
    ctx.setContextProperty("backend", backend)
    ctx.setContextProperty("ytProfile", yt_profile)

    engine.load(QUrl.fromLocalFile(str(PANEL_DIR / "Panel.qml")))
    if not engine.rootObjects():
        teardown_echo_speaker_bridge()
        sys.exit(1)

    for obj in engine.rootObjects():
        if hasattr(obj, "setCursor"):
            obj.setCursor(Qt.CursorShape.BlankCursor)

    code = app.exec()
    teardown_echo_speaker_bridge()
    sys.exit(code)


if __name__ == "__main__":
    main()
