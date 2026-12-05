#!/usr/bin/env python3
"""Multi-browser YouTube/Google cookie discovery & decryption for Echo Panel.

Supports:
- qutebrowser (QtWebEngine Chromium SQLite, unencrypted)
- Zen Browser & Firefox (Gecko moz_cookies SQLite, unencrypted)
- Chromium / Google Chrome / Brave / Vivaldi (AES-128-CBC v10 'peanuts' & v11
  libsecret/KWallet keyring via secret-tool, including Chromium v130+ meta>=24
  32-byte SHA-256 domain-hash prefix stripping)
"""
from __future__ import annotations

import hashlib
import json
import os
import shutil
import sqlite3
import subprocess
import tempfile
from pathlib import Path
from typing import Any

HOME = Path.home()
AUTH_COOKIE_NAMES = {
    "SID",
    "HSID",
    "SSID",
    "APISID",
    "SAPISID",
    "__Secure-1PSID",
    "__Secure-3PSID",
    "__Secure-1PAPISID",
    "__Secure-3PAPISID",
    "LOGIN_INFO",
}

CHROMIUM_BASES = [
    ("chromium", "Chromium", HOME / ".config" / "chromium", ["chromium", "chrome"]),
    ("chrome", "Google Chrome", HOME / ".config" / "google-chrome", ["chrome", "chromium"]),
    ("brave", "Brave", HOME / ".config" / "BraveSoftware" / "Brave-Browser", ["brave", "chromium"]),
    ("vivaldi", "Vivaldi", HOME / ".config" / "vivaldi", ["vivaldi", "chromium"]),
]

GECKO_BASES = [
    ("zen", "Zen Browser", HOME / ".config" / "zen"),
    ("zen", "Zen Browser", HOME / ".zen"),
    ("firefox", "Firefox", HOME / ".mozilla" / "firefox"),
]

QUTE_COOKIES = HOME / ".local" / "share" / "qutebrowser" / "webengine" / "Cookies"


def _copy_sqlite_bundle(db_path: Path, tmp_dir: Path) -> Path:
    """Copy a SQLite DB along with its -wal/-shm sidecars without locking it."""
    dst = tmp_dir / db_path.name
    shutil.copy2(db_path, dst)
    for ext in ("-wal", "-shm"):
        side = Path(str(db_path) + ext)
        if side.is_file():
            try:
                shutil.copy2(side, Path(str(dst) + ext))
            except Exception:
                pass
    return dst


def _chromium_profile_account(profile_dir: Path) -> str:
    prefs = profile_dir / "Preferences"
    if not prefs.is_file():
        return ""
    try:
        data = json.loads(prefs.read_text(encoding="utf-8", errors="ignore"))
        accts = data.get("account_info") or []
        if isinstance(accts, list) and accts:
            first = accts[0]
            if isinstance(first, dict):
                email = str(first.get("email") or "").strip()
                name = str(first.get("full_name") or "").strip()
                if email:
                    return email
                if name:
                    return name
        prof = data.get("profile") or {}
        if isinstance(prof, dict):
            pname = str(prof.get("name") or "").strip()
            if pname and pname.lower() != "person 1":
                return pname
    except Exception:
        pass
    return ""


def _gecko_profile_label(profile_dir: Path) -> str:
    name = profile_dir.name
    if "." in name:
        name = name.split(".", 1)[1]
    signed = profile_dir / "signedInUser.json"
    if signed.is_file():
        try:
            d = json.loads(signed.read_text(encoding="utf-8", errors="ignore"))
            acct = d.get("accountData") or {}
            email = str(acct.get("email") or "").strip()
            if email:
                return f"{name} ({email})"
        except Exception:
            pass
    return name


def _count_yt_auth_chromium(db_path: Path) -> tuple[int, int]:
    try:
        with tempfile.TemporaryDirectory(prefix="echo-ck-") as td:
            copy_db = _copy_sqlite_bundle(db_path, Path(td))
            con = sqlite3.connect(str(copy_db), timeout=2.0)
            rows = con.execute(
                "SELECT name FROM cookies WHERE host_key LIKE '%youtube.com' OR host_key LIKE '%google.com'"
            ).fetchall()
            con.close()
            auth = sum(1 for (n,) in rows if n in AUTH_COOKIE_NAMES)
            return len(rows), auth
    except Exception:
        return 0, 0


def _count_yt_auth_gecko(db_path: Path) -> tuple[int, int]:
    try:
        with tempfile.TemporaryDirectory(prefix="echo-ck-") as td:
            copy_db = _copy_sqlite_bundle(db_path, Path(td))
            con = sqlite3.connect(str(copy_db), timeout=2.0)
            rows = con.execute(
                "SELECT name FROM moz_cookies WHERE host LIKE '%youtube.com' OR host LIKE '%google.com'"
            ).fetchall()
            con.close()
            auth = sum(1 for (n,) in rows if n in AUTH_COOKIE_NAMES)
            return len(rows), auth
    except Exception:
        return 0, 0


def discover_browser_sources() -> list[dict[str, Any]]:
    """Return all discovered browser profiles with YouTube sign-in status."""
    sources: list[dict[str, Any]] = []
    seen_paths: set[str] = set()

    # 1. qutebrowser
    if QUTE_COOKIES.is_file():
        key = str(QUTE_COOKIES.resolve())
        seen_paths.add(key)
        total, auth = _count_yt_auth_chromium(QUTE_COOKIES)
        sources.append(
            {
                "id": "qutebrowser",
                "engine": "qutebrowser",
                "browser": "qutebrowser",
                "profile": "Default",
                "label": "qutebrowser",
                "sublabel": "Signed in" if auth >= 2 else "Not signed in",
                "icon": "language",
                "path": key,
                "signedIn": auth >= 2,
                "authCount": auth,
                "totalCount": total,
            }
        )

    # 2. Zen Browser & Firefox (Gecko)
    for slug, bname, base in GECKO_BASES:
        if not base.is_dir():
            continue
        for db in sorted(base.glob("*/cookies.sqlite")):
            if not db.is_file():
                continue
            key = str(db.resolve())
            if key in seen_paths:
                continue
            seen_paths.add(key)
            prof_label = _gecko_profile_label(db.parent)
            total, auth = _count_yt_auth_gecko(db)
            sources.append(
                {
                    "id": f"{slug}:{db.parent.name}",
                    "engine": "gecko",
                    "browser": bname,
                    "profile": prof_label,
                    "label": f"{bname} · {prof_label}",
                    "sublabel": "Signed in" if auth >= 2 else "Not signed in",
                    "icon": "public",
                    "path": key,
                    "signedIn": auth >= 2,
                    "authCount": auth,
                    "totalCount": total,
                }
            )

    # 3. Chromium-family browsers
    for slug, bname, base, secret_apps in CHROMIUM_BASES:
        if not base.is_dir():
            continue
        candidates = []
        if (base / "Default" / "Cookies").is_file():
            candidates.append(base / "Default")
        for p in sorted(base.glob("Profile *")):
            if (p / "Cookies").is_file():
                candidates.append(p)
        for pdir in candidates:
            db = pdir / "Cookies"
            key = str(db.resolve())
            if key in seen_paths:
                continue
            seen_paths.add(key)
            acct = _chromium_profile_account(pdir)
            prof_name = f"{pdir.name} ({acct})" if acct else pdir.name
            total, auth = _count_yt_auth_chromium(db)
            sources.append(
                {
                    "id": f"{slug}:{pdir.name}",
                    "engine": "chromium",
                    "browser": bname,
                    "profile": prof_name,
                    "label": f"{bname} · {prof_name}",
                    "sublabel": "Signed in" if auth >= 2 else "Not signed in",
                    "icon": "travel_explore",
                    "path": key,
                    "secretApps": secret_apps,
                    "signedIn": auth >= 2,
                    "authCount": auth,
                    "totalCount": total,
                }
            )

    sources.sort(key=lambda s: (not s["signedIn"], -s["authCount"], s["label"].lower()))
    return sources


def _lookup_chromium_secret(apps: list[str], env: dict[str, str] | None = None) -> bytes | None:
    if not shutil.which("secret-tool"):
        return None
    lookups = [
        ["secret-tool", "lookup", "xdg:schema", "chrome_libsecret_os_crypt_password_v2"],
    ]
    for app in apps:
        lookups.append(["secret-tool", "lookup", "application", app])
    for cmd in lookups:
        try:
            res = subprocess.run(cmd, env=env, capture_output=True, timeout=2.0)
            if res.returncode == 0 and res.stdout:
                return res.stdout.strip()
        except Exception:
            pass
    return None


def _decrypt_chromium_value(
    enc: bytes,
    v10_key: bytes,
    v11_key: bytes | None,
    strip_domain_hash: bool,
) -> str:
    if not enc:
        return ""
    prefix = enc[:3]
    if prefix == b"v10":
        key = v10_key
    elif prefix == b"v11":
        if not v11_key:
            return ""
        key = v11_key
    else:
        try:
            return enc.decode("utf-8", errors="ignore")
        except Exception:
            return ""

    ct = enc[3:]
    if not ct or len(ct) % 16 != 0:
        return ""
    try:
        from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes

        cipher = Cipher(algorithms.AES(key), modes.CBC(b" " * 16))
        dec = cipher.decryptor()
        padded = dec.update(ct) + dec.finalize()
        pad_len = padded[-1]
        if 1 <= pad_len <= 16 and padded.endswith(bytes([pad_len]) * pad_len):
            plain = padded[:-pad_len]
        else:
            plain = padded
        if strip_domain_hash and len(plain) > 32:
            plain = plain[32:]
        return plain.decode("utf-8", errors="strict")
    except Exception:
        return ""


def extract_youtube_cookies(source: dict[str, Any], host_env: dict[str, str] | None = None) -> list[dict[str, Any]]:
    """Extract normalized YouTube/Google cookies from a discovered browser source."""
    db_path = Path(source["path"])
    if not db_path.is_file():
        return []
    engine = source.get("engine", "")
    cookies: list[dict[str, Any]] = []

    with tempfile.TemporaryDirectory(prefix="echo-ck-imp-") as td:
        copy_db = _copy_sqlite_bundle(db_path, Path(td))
        con = sqlite3.connect(str(copy_db), timeout=3.0)
        try:
            if engine == "gecko":
                rows = con.execute(
                    "SELECT host, name, value, path, expiry, isSecure, isHttpOnly "
                    "FROM moz_cookies "
                    "WHERE host LIKE '%youtube.com' OR host LIKE '%google.com'"
                ).fetchall()
                for host, name, val, path, expiry, sec, http_only in rows:
                    if not name or val is None:
                        continue
                    cookies.append(
                        {
                            "domain": str(host),
                            "name": str(name),
                            "value": str(val),
                            "path": str(path or "/"),
                            "expiry": int(expiry or 0),
                            "secure": bool(sec),
                            "httpOnly": bool(http_only),
                        }
                    )
            else:
                meta_ver = 0
                try:
                    row = con.execute("SELECT value FROM meta WHERE key='version'").fetchone()
                    if row:
                        meta_ver = int(row[0])
                except Exception:
                    pass
                strip_hash = meta_ver >= 24

                v10_key = hashlib.pbkdf2_hmac("sha1", b"peanuts", b"saltysalt", 1, 16)
                v11_key = None
                if engine == "chromium":
                    secret = _lookup_chromium_secret(source.get("secretApps") or ["chromium", "chrome"], env=host_env)
                    if secret:
                        v11_key = hashlib.pbkdf2_hmac("sha1", secret, b"saltysalt", 1, 16)

                rows = con.execute(
                    "SELECT host_key, name, value, encrypted_value, path, expires_utc, is_secure, is_httponly "
                    "FROM cookies "
                    "WHERE host_key LIKE '%youtube.com' OR host_key LIKE '%google.com'"
                ).fetchall()
                for host, name, val, enc_val, path, exp_utc, sec, http_only in rows:
                    if not name:
                        continue
                    final_val = str(val or "")
                    if not final_val and enc_val:
                        final_val = _decrypt_chromium_value(bytes(enc_val), v10_key, v11_key, strip_hash)
                    if not final_val:
                        continue
                    # Chromium expires_utc is microseconds since 1601-01-01
                    unix_exp = 0
                    if exp_utc and int(exp_utc) > 11644473600000000:
                        unix_exp = int((int(exp_utc) - 11644473600000000) // 1000000)
                    cookies.append(
                        {
                            "domain": str(host),
                            "name": str(name),
                            "value": final_val,
                            "path": str(path or "/"),
                            "expiry": unix_exp,
                            "secure": bool(sec),
                            "httpOnly": bool(http_only),
                        }
                    )
        finally:
            con.close()

    return cookies


def inject_cookies_into_profile(yt_profile, cookies: list[dict[str, Any]], clear_first: bool = True) -> int:
    """Inject extracted session entries into a live QQuickWebEngineProfile cookie store."""
    from PyQt6.QtCore import QDateTime, QUrl
    from PyQt6.QtNetwork import QNetworkCookie

    store = yt_profile.cookieStore()
    if clear_first:
        store.deleteAllCookies()
    count = 0
    for c in cookies:
        dom = c["domain"]
        name = c["name"]
        qc = QNetworkCookie(name.encode("utf-8"), c["value"].encode("utf-8"))
        # __Host- cookies must not set explicit domain attribute; __Secure- must be secure.
        if not name.startswith("__Host-"):
            qc.setDomain(dom)
        qc.setPath(c.get("path") or "/")
        is_sec = bool(c.get("secure", False)) or name.startswith(("__Secure-", "__Host-"))
        qc.setSecure(is_sec)
        qc.setHttpOnly(bool(c.get("httpOnly", False)))
        exp = int(c.get("expiry") or 0)
        if exp > 0:
            qc.setExpirationDate(QDateTime.fromSecsSinceEpoch(exp))
        host_clean = dom.lstrip(".")
        scheme = "https" if is_sec else "http"
        origin = QUrl(f"{scheme}://{host_clean}{qc.path()}")
        store.setCookie(qc, origin)
        count += 1
    return count


def has_direct_youtube_login(cookies: list[dict[str, Any]]) -> bool:
    """Return True if cookies already contain an active youtube.com session."""
    yt_names = {c["name"] for c in cookies if "youtube.com" in c.get("domain", "")}
    return "LOGIN_INFO" in yt_names and bool(yt_names & {"SID", "__Secure-1PSID", "__Secure-3PSID", "SAPISID"})


if __name__ == "__main__":
    srcs = discover_browser_sources()
    for s in srcs:
        cks = extract_youtube_cookies(s)
        auth_ok = sum(1 for c in cks if c["name"] in AUTH_COOKIE_NAMES)
        print(f"{s['id']:38s} signedIn={str(s['signedIn']):5s} extracted={len(cks):3d} auth_decrypted={auth_ok}")
