#!/usr/bin/env python3
"""Generates a 16x16 transparent Xcursor theme (echo-blank) for touch kiosks."""

from pathlib import Path
import struct
import sys

CURSOR_ALIASES = [
    "alias", "all-scroll", "arrow", "cell", "closedhand", "col-resize",
    "context-menu", "copy", "cross", "crosshair", "default", "dnd-copy",
    "dnd-link", "dnd-move", "dnd-none", "ew-resize", "fleur", "forbidden",
    "grab", "grabbing", "hand", "hand1", "hand2", "help", "ibeam",
    "left_ptr_watch", "move", "nesw-resize", "no-drop", "not-allowed",
    "ns-resize", "nwse-resize", "openhand", "pointer", "progress",
    "question_arrow", "row-resize", "sb_h_double_arrow", "sb_v_double_arrow",
    "text", "top_left_arrow", "vertical-text", "wait", "watch", "xterm",
    "zoom-in", "zoom-out",
]


def build_blank_xcursor(size: int = 16) -> bytes:
    """Packs a single-frame transparent Xcursor image chunk."""
    img_type = 0xFFFD0002
    header = b"Xcur" + struct.pack("<III", 16, 0x00010000, 1)
    toc = struct.pack("<III", img_type, size, 28)
    chunk = struct.pack("<IIIIIIIII", 36, img_type, size, 1, size, size, 0, 0, 0)
    pixels = b"\x00" * (size * size * 4)
    return header + toc + chunk + pixels


def install_theme(theme_dir: Path) -> None:
    """Writes index.theme, left_ptr, and standard cursor symlinks."""
    cursors_dir = theme_dir / "cursors"
    cursors_dir.mkdir(parents=True, exist_ok=True)
    (theme_dir / "index.theme").write_text(
        "[Icon Theme]\nName=echo-blank\nComment=Transparent cursor for Echo Show touch kiosk\n",
        encoding="utf-8",
    )
    (cursors_dir / "left_ptr").write_bytes(build_blank_xcursor(16))
    for alias in CURSOR_ALIASES:
        link = cursors_dir / alias
        if link.is_symlink() or link.exists():
            link.unlink()
        link.symlink_to("left_ptr")


def main() -> int:
    home = Path(sys.argv[1]) if len(sys.argv) > 1 else Path.home()
    for base in (home / ".local" / "share" / "icons", home / ".icons"):
        install_theme(base / "echo-blank")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
