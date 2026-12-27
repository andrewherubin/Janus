"""Tests for the shared Janus brand logo/icon assets and shortcut wiring."""

from __future__ import annotations

import struct
import xml.etree.ElementTree as ET
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[4]

SVG_COPIES = (
    REPO_ROOT / "game" / "assets" / "logo.svg",
    REPO_ROOT / "site" / "logo.svg",
    REPO_ROOT / "site" / "favicon.svg",
)
ICO_COPIES = (
    REPO_ROOT / "game" / "assets" / "janus.ico",
    REPO_ROOT / "site" / "janus.ico",
)
EXPECTED_ICO_SIZES = {256, 128, 64, 48, 32, 24, 16}
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"


def _parse_ico(blob: bytes) -> dict[int, bytes]:
    reserved, icon_type, count = struct.unpack_from("<HHH", blob, 0)
    assert reserved == 0
    assert icon_type == 1
    assert count == len(EXPECTED_ICO_SIZES)
    images: dict[int, bytes] = {}
    for index in range(count):
        entry_offset = 6 + index * 16
        width, height, colors, entry_reserved, planes, bit_count, size, offset = struct.unpack_from(
            "<BBBBHHII", blob, entry_offset
        )
        dimension = 256 if width == 0 else width
        assert height == width, "icon entries should be square"
        assert colors == 0 and entry_reserved == 0
        assert planes == 1 and bit_count == 32
        assert offset + size <= len(blob)
        images[dimension] = blob[offset : offset + size]
    assert set(images) == EXPECTED_ICO_SIZES
    return images


def test_brand_svg_is_shared_godot_safe_and_text_free():
    svg_bytes = [path.read_bytes() for path in SVG_COPIES]
    assert svg_bytes[0] == svg_bytes[1] == svg_bytes[2]
    root = ET.fromstring(svg_bytes[0])
    assert root.tag == "{http://www.w3.org/2000/svg}svg"
    assert root.attrib.get("viewBox") == "0 0 512 512"
    assert "Janus" in root.attrib.get("aria-label", "")
    tags = {element.tag.rsplit("}", 1)[-1] for element in root.iter()}
    assert {"defs", "linearGradient", "radialGradient", "rect", "circle", "path", "g"} <= tags
    assert not ({"text", "filter", "foreignObject", "script", "image"} & tags)


def test_windows_ico_contains_multi_size_png_icons():
    ico_bytes = [path.read_bytes() for path in ICO_COPIES]
    assert ico_bytes[0] == ico_bytes[1]
    images = _parse_ico(ico_bytes[0])
    for size, data in images.items():
        assert data.startswith(PNG_SIGNATURE)
        assert data[12:16] == b"IHDR"
        width, height = struct.unpack_from(">II", data, 16)
        assert (width, height) == (size, size)


def test_game_and_pages_point_at_the_shared_brand_assets():
    project = (REPO_ROOT / "project.godot").read_text(encoding="utf-8")
    assert 'config/icon="res://game/assets/logo.svg"' in project
    page = (REPO_ROOT / "site" / "index.html").read_text(encoding="utf-8")
    assert 'href="favicon.svg?v=2"' in page
    assert 'src="logo.svg?v=2"' in page


def test_installers_wire_and_refresh_the_desktop_shortcut_icon():
    installer = (REPO_ROOT / "tools" / "installer" / "Installer.cs").read_text(encoding="utf-8")
    assert 'Path.Combine(target, "game", "assets", "janus.ico")' in installer
    assert "CacheBustedIcon" in installer
    assert "SHA256" in installer
    assert 'Path.Combine(baseDir, "Janus", "icons")' in installer
    assert '"janus-" + stamp + ".ico"' in installer
    assert "SHChangeNotify" in installer
    assert "IconLocation" in installer

    install_script = (REPO_ROOT / "install.ps1").read_text(encoding="utf-8")
    assert 'Join-Path $repoRoot "game\\assets\\janus.ico"' in install_script
    assert "function Get-ShortcutIconPath" in install_script
    assert "function Get-Sha256Hex" in install_script
    assert "Get-ShortcutIconPath $repoRoot" in install_script
    assert "Get-Sha256Hex $iconPath" in install_script
    assert "SHA256" in install_script
    assert 'Join-Path $base "Janus\\icons"' in install_script
    assert '"janus-" + $stamp + ".ico"' in install_script
    assert "IconLocation" in install_script

    update_script = (REPO_ROOT / "update.ps1").read_text(encoding="utf-8")
    assert "function Update-DesktopShortcutIcon" in update_script
    assert 'Join-Path $Root "game\\assets\\janus.ico"' in update_script
    assert "function Get-ShortcutIconPath" in update_script
    assert "function Get-Sha256Hex" in update_script
    assert "Get-ShortcutIconPath $Root" in update_script
    assert "Get-Sha256Hex $iconPath" in update_script
    assert "SHA256" in update_script
    assert 'Join-Path $base "Janus\\icons"' in update_script
    assert '"janus-" + $stamp + ".ico"' in update_script
    assert "Invoke-ShellIconRefresh" in update_script
    assert "SHChangeNotify" in update_script
    assert "0x00002000" in update_script
    assert "0x08000000" in update_script
    assert "IconLocation" in update_script
