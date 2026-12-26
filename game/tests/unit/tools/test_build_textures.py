"""Tests for the deterministic procedural texture generator (tools/build_textures.py)."""

from __future__ import annotations

import struct
import sys
import zlib
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[4]
TOOLS_DIR = REPO_ROOT / "tools"
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import build_textures as textures  # noqa: E402

EXPECTED_TEXTURES = [
    "ground_grass",
    "ground_grass_n",
    "ground_mud",
    "ground_mud_n",
    "ground_dirt",
    "ground_dirt_n",
    "plaster",
    "plaster_n",
    "brick",
    "brick_n",
    "concrete",
    "concrete_n",
    "wood",
    "wood_n",
    "roof",
    "roof_n",
    "metal",
    "metal_n",
    "rock",
    "rock_n",
    "foliage",
    "foliage_n",
    "fabric",
    "fabric_n",
    "water",
    "water_n",
    "sky_overcast",
    "smoke_puff",
]


def _decode_png(data: bytes):
    assert data[:8] == b"\x89PNG\r\n\x1a\n"
    pos = 8
    chunks = {}
    idat = bytearray()
    while pos < len(data):
        length = struct.unpack(">I", data[pos : pos + 4])[0]
        tag = data[pos + 4 : pos + 8]
        payload = data[pos + 8 : pos + 8 + length]
        crc = struct.unpack(">I", data[pos + 8 + length : pos + 12 + length])[0]
        assert crc == (zlib.crc32(tag + payload) & 0xFFFFFFFF), f"bad CRC for {tag!r}"
        chunks[tag] = payload
        if tag == b"IDAT":
            idat.extend(payload)
        pos += 12 + length
    width, height, bit_depth, color_type, comp, filt, interlace = struct.unpack(">IIBBBBB", chunks[b"IHDR"])
    assert bit_depth == 8
    assert comp == 0 and filt == 0 and interlace == 0
    channels = {2: 3, 6: 4}[color_type]
    raw = zlib.decompress(bytes(idat))
    stride = width * channels
    assert len(raw) == height * (stride + 1)
    rows = []
    for y in range(height):
        offset = y * (stride + 1)
        assert raw[offset] == 0, "generator writes filter type 0 scanlines"
        rows.append(raw[offset + 1 : offset + 1 + stride])
    return width, height, color_type, rows


def _channel_stats(rows, color_type, channel):
    channels = 3 if color_type == 2 else 4
    total = 0
    count = 0
    low = 255
    high = 0
    for row in rows:
        for i in range(channel, len(row), channels):
            value = row[i]
            total += value
            count += 1
            low = min(low, value)
            high = max(high, value)
    return total / count / 255.0, low / 255.0, high / 255.0


def test_texture_registry_and_names():
    names = textures.texture_names()
    assert names == EXPECTED_TEXTURES
    assets = textures.render_assets()
    assert len(assets) == len(EXPECTED_TEXTURES)
    for stem in EXPECTED_TEXTURES:
        width, height, color_type, rows = assets[stem]
        assert width > 0 and height > 0
        assert len(rows) == height
        expected_channels = 4 if color_type == 6 else 3
        assert all(len(row) == width * expected_channels for row in rows)


def test_normal_maps_are_tangent_space_blue_dominant():
    assets = textures.render_assets()
    for stem in EXPECTED_TEXTURES:
        if not stem.endswith("_n"):
            continue
        width, height, color_type, rows = assets[stem]
        assert color_type == 2
        r_mean, _, _ = _channel_stats(rows, color_type, 0)
        g_mean, _, _ = _channel_stats(rows, color_type, 1)
        b_mean, _, _ = _channel_stats(rows, color_type, 2)
        assert b_mean > 0.7, f"{stem} normal map should be blue-dominant"
        assert 0.35 < r_mean < 0.65 and 0.35 < g_mean < 0.65, f"{stem} normal map should be centered"
        # Normal maps must encode real height variation, not a flat plane.
        _, r_low, r_high = _channel_stats(rows, color_type, 0)
        _, g_low, g_high = _channel_stats(rows, color_type, 1)
        assert (r_high - r_low) > 0.02 and (g_high - g_low) > 0.02, f"{stem} has no normal detail"


def test_albedo_detail_textures_have_grounded_variation():
    assets = textures.render_assets()
    for stem in (
        "ground_grass",
        "ground_mud",
        "ground_dirt",
        "plaster",
        "brick",
        "concrete",
        "wood",
        "roof",
        "metal",
        "rock",
        "foliage",
        "fabric",
        "water",
    ):
        _, _, color_type, rows = assets[stem]
        assert color_type == 2
        means = [_channel_stats(rows, color_type, c)[0] for c in range(3)]
        assert all(0.20 < m < 0.92 for m in means), f"{stem} mean too extreme: {means}"
        spreads = []
        for c in range(3):
            _, low, high = _channel_stats(rows, color_type, c)
            spreads.append(high - low)
        assert max(spreads) > 0.18, f"{stem} has too little detail contrast"


def test_sky_panorama_and_smoke_puff_properties():
    assets = textures.render_assets()
    width, height, color_type, rows = assets["sky_overcast"]
    assert width >= 512 and height >= 256
    assert width == height * 2
    assert color_type == 2
    top = _channel_stats([rows[height // 12]], color_type, 0)[0]
    horizon = _channel_stats([rows[height // 2 - 8]], color_type, 0)[0]
    assert horizon > top, "overcast horizon should be brighter than the zenith"
    assert 0.25 < top < 0.65 and 0.45 < horizon < 0.85

    sw, sh, smoke_type, smoke_rows = assets["smoke_puff"]
    assert sw == sh == 64
    assert smoke_type == 6
    center_alpha = smoke_rows[sh // 2][(sw // 2) * 4 + 3] / 255.0
    corner_alpha = smoke_rows[0][3] / 255.0
    assert center_alpha > 0.45
    assert corner_alpha < 0.05


def test_build_all_writes_files_and_check_roundtrips(tmp_path):
    written = textures.build_all(tmp_path)
    assert len(written) == len(EXPECTED_TEXTURES)
    for stem in EXPECTED_TEXTURES:
        path = tmp_path / f"{stem}.png"
        assert path.is_file()
        assert path.read_bytes()[:8] == b"\x89PNG\r\n\x1a\n"
    first_trunk = (tmp_path / "ground_grass.png").read_bytes()
    textures.build_all(tmp_path)
    assert (tmp_path / "ground_grass.png").read_bytes() == first_trunk, "generator must be deterministic"
    checked = textures.build_all(tmp_path, check=True)
    assert len(checked) == len(written)
    (tmp_path / "smoke_puff.png").write_bytes(b"stale")
    try:
        textures.build_all(tmp_path, check=True)
    except SystemExit as exc:
        assert "Out-of-date generated textures" in str(exc)
    else:
        raise AssertionError("check mode should fail when a texture drifts")


def test_committed_textures_match_generator_output():
    textures_dir = REPO_ROOT / "game" / "assets" / "textures"
    assert textures_dir.is_dir()
    checked = textures.build_all(textures_dir, check=True)
    assert len(checked) == len(EXPECTED_TEXTURES)
    for stem in EXPECTED_TEXTURES:
        path = textures_dir / f"{stem}.png"
        width, height, color_type, _rows = _decode_png(path.read_bytes())
        if stem == "smoke_puff":
            assert color_type == 6
        else:
            assert color_type == 2
        if stem == "sky_overcast":
            assert width == height * 2
        else:
            assert width == height


def test_cli_list_out_and_check(tmp_path, capsys):
    assert textures.main(["--list"]) == 0
    listed = [line.strip() for line in capsys.readouterr().out.splitlines() if line.strip()]
    assert listed == EXPECTED_TEXTURES

    out_dir = tmp_path / "textures"
    assert textures.main(["--out", str(out_dir), "--list"]) == 0
    assert not out_dir.exists()
    assert textures.main(["--out", str(out_dir)]) == 0
    assert len(list(out_dir.iterdir())) == len(EXPECTED_TEXTURES)
    assert textures.main(["--out", str(out_dir), "--check"]) == 0
