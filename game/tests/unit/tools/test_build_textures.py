"""Tests for the deterministic procedural texture generator (tools/build_textures.py)."""

from __future__ import annotations

import math
import struct
import sys
import zlib
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[4]
TOOLS_DIR = REPO_ROOT / "tools"
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import build_textures as textures  # noqa: E402

_ORIGINAL_ENCODE_PNG = textures._encode_png
_ENCODE_CACHE: dict[tuple[int, int, int, int], tuple[list[list[int]], bytes]] = {}


def _patch_cached_encoding(monkeypatch) -> None:
    def cached_encode(width, height, rows, color_type=2):
        key = (id(rows), width, height, color_type)
        entry = _ENCODE_CACHE.get(key)
        if entry is not None and entry[0] is rows:
            return entry[1]
        encoded = _ORIGINAL_ENCODE_PNG(width, height, rows, color_type)
        _ENCODE_CACHE[key] = (rows, encoded)
        return encoded

    monkeypatch.setattr(textures, "_encode_png", cached_encode)

EXPECTED_TEXTURES = [
    "ground_grass",
    "ground_grass_n",
    "ground_grass_r",
    "ground_grass_ao",
    "ground_mud",
    "ground_mud_n",
    "ground_mud_r",
    "ground_mud_ao",
    "ground_dirt",
    "ground_dirt_n",
    "ground_dirt_r",
    "ground_dirt_ao",
    "plaster",
    "plaster_n",
    "plaster_r",
    "plaster_ao",
    "brick",
    "brick_n",
    "brick_r",
    "brick_ao",
    "concrete",
    "concrete_n",
    "concrete_r",
    "concrete_ao",
    "wood",
    "wood_n",
    "wood_r",
    "wood_ao",
    "roof",
    "roof_n",
    "roof_r",
    "roof_ao",
    "roof_m",
    "metal",
    "metal_n",
    "metal_r",
    "metal_ao",
    "metal_m",
    "rock",
    "rock_n",
    "rock_r",
    "rock_ao",
    "foliage",
    "foliage_n",
    "foliage_r",
    "foliage_ao",
    "fabric",
    "fabric_n",
    "fabric_r",
    "fabric_ao",
    "water",
    "water_n",
    "water_r",
    "char_skin",
    "char_skin_n",
    "char_skin_r",
    "char_skin_ao",
    "char_wool",
    "char_wool_n",
    "char_wool_r",
    "char_wool_ao",
    "char_leather",
    "char_leather_n",
    "char_leather_r",
    "char_leather_ao",
    "char_canvas",
    "char_canvas_n",
    "char_canvas_r",
    "char_canvas_ao",
    "char_helmet_paint",
    "char_helmet_paint_n",
    "char_helmet_paint_r",
    "char_helmet_paint_ao",
    "char_helmet_paint_m",
    "char_weapon_wood",
    "char_weapon_wood_n",
    "char_weapon_wood_r",
    "char_weapon_wood_ao",
    "char_weapon_steel",
    "char_weapon_steel_n",
    "char_weapon_steel_r",
    "char_weapon_steel_ao",
    "char_weapon_steel_m",
    "sky_overcast",
    "smoke_puff",
]

BASE_MATERIALS = [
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
]
AO_MATERIALS = {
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
}
METAL_MATERIALS = {"roof", "metal"}
CHARACTER_MATERIALS = [
    "char_skin",
    "char_wool",
    "char_leather",
    "char_canvas",
    "char_helmet_paint",
    "char_weapon_wood",
    "char_weapon_steel",
]
CHARACTER_METAL_MATERIALS = {"char_helmet_paint", "char_weapon_steel"}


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
        values = row[channel::channels]
        if not values:
            continue
        total += sum(values)
        count += len(values)
        low = min(low, min(values))
        high = max(high, max(values))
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
        assert all(0.17 < m < 0.92 for m in means), f"{stem} mean too extreme: {means}"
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
    assert sw == sh == 128
    assert smoke_type == 6
    center_alpha = smoke_rows[sh // 2][(sw // 2) * 4 + 3] / 255.0
    corner_alpha = smoke_rows[0][3] / 255.0
    assert center_alpha > 0.45
    assert corner_alpha < 0.05


def test_build_all_writes_files_and_check_roundtrips(tmp_path, monkeypatch):
    _patch_cached_encoding(monkeypatch)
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


def test_committed_textures_match_generator_output(monkeypatch):
    _patch_cached_encoding(monkeypatch)
    textures_dir = REPO_ROOT / "game" / "assets" / "textures"
    assert textures_dir.is_dir()
    checked = textures.build_all(textures_dir, check=True)
    assert len(checked) == len(EXPECTED_TEXTURES)
    total_bytes = 0
    for stem in EXPECTED_TEXTURES:
        path = textures_dir / f"{stem}.png"
        total_bytes += path.stat().st_size
        width, height, color_type, _rows = _decode_png(path.read_bytes())
        if stem == "smoke_puff":
            assert color_type == 6
        else:
            assert color_type == 2
        if stem == "sky_overcast":
            assert width == height * 2
        else:
            assert width == height
    assert total_bytes <= 15 * 1024 * 1024, f"texture set exceeds 15 MB budget: {total_bytes}"


def test_cli_list_out_and_check(tmp_path, capsys, monkeypatch):
    _patch_cached_encoding(monkeypatch)
    assert textures.main(["--list"]) == 0
    listed = [line.strip() for line in capsys.readouterr().out.splitlines() if line.strip()]
    assert listed == EXPECTED_TEXTURES

    out_dir = tmp_path / "textures"
    assert textures.main(["--out", str(out_dir), "--list"]) == 0
    assert not out_dir.exists()
    assert textures.main(["--out", str(out_dir)]) == 0
    assert len(list(out_dir.iterdir())) == len(EXPECTED_TEXTURES)
    assert textures.main(["--out", str(out_dir), "--check"]) == 0


def test_higher_resolution_detail_maps_and_panorama():
    assets = textures.render_assets()
    assert assets["ground_grass"][0] == 512
    assert assets["ground_mud"][0] == 512
    assert assets["ground_dirt"][0] == 512
    for hero in ("plaster", "brick", "concrete", "wood", "roof", "metal", "rock"):
        assert assets[hero][0] == assets[hero][1] == 512, f"{hero} should use higher-resolution detail"
    for base in BASE_MATERIALS:
        if not base.startswith("ground_"):
            assert assets[base][0] >= 256 and assets[base][1] >= 256, f"{base} resolution too low"
        for suffix in ("", "_n", "_r"):
            width, height, color_type, _rows = assets[base + suffix]
            assert color_type == 2
            assert (width, height) == (assets[base][0], assets[base][1]), f"{base}{suffix} size mismatch"
    sky_w, sky_h, sky_type, _ = assets["sky_overcast"]
    assert sky_w >= 1024 and sky_h >= 512 and sky_w == sky_h * 2 and sky_type == 2
    smoke_w, smoke_h, smoke_type, _ = assets["smoke_puff"]
    assert smoke_w == smoke_h >= 128 and smoke_type == 6


def test_companion_roughness_ao_and_metallic_maps_are_meaningful():
    assets = textures.render_assets()
    for base in BASE_MATERIALS:
        assert base + "_r" in assets
        width, height, color_type, rows = assets[base + "_r"]
        mean, low, high = _channel_stats(rows, color_type, 0)
        assert 0.12 < mean < 0.98, f"{base}_r mean out of range: {mean}"
        assert high - low > 0.04, f"{base}_r has no roughness variation"
        r_mean = _channel_stats(rows, color_type, 0)[0]
        g_mean = _channel_stats(rows, color_type, 1)[0]
        b_mean = _channel_stats(rows, color_type, 2)[0]
        assert abs(r_mean - g_mean) < 1e-6 and abs(g_mean - b_mean) < 1e-6, f"{base}_r should be grayscale"
        if base in AO_MATERIALS:
            assert base + "_ao" in assets
            aw, ah, act, arows = assets[base + "_ao"]
            assert (aw, ah, act) == (width, height, 2)
            a_mean, a_low, a_high = _channel_stats(arows, act, 0)
            assert a_mean > 0.78, f"{base}_ao is too dark on average: {a_mean}"
            assert a_low < 0.75, f"{base}_ao has no occlusion cavities"
        else:
            assert base + "_ao" not in assets
        if base in METAL_MATERIALS:
            assert base + "_m" in assets
            mw, mh, mct, mrows = assets[base + "_m"]
            assert (mw, mh, mct) == (width, height, 2)
            m_mean, m_low, m_high = _channel_stats(mrows, mct, 0)
            assert m_high - m_low > 0.05, f"{base}_m has no metallic variation"
        else:
            assert base + "_m" not in assets
    metal_r = _channel_stats(assets["metal_r"][3], 2, 0)[0]
    grass_r = _channel_stats(assets["ground_grass_r"][3], 2, 0)[0]
    assert metal_r < grass_r, "metal should be smoother than grass"
    metal_m, metal_m_low, metal_m_high = _channel_stats(assets["metal_m"][3], 2, 0)
    roof_m = _channel_stats(assets["roof_m"][3], 2, 0)[0]
    assert metal_m < 0.30, "weathered painted steel should stay mostly non-metallic"
    assert metal_m_high > 0.75 and metal_m_low < 0.12, "metal chips/edge wear should carry bare-steel metallic response"
    assert roof_m < 0.20, "weathered roof should stay low metallic"
    water_r = _channel_stats(assets["water_r"][3], 2, 0)[0]
    assert water_r < 0.35, "water roughness map should be wet/glossy"
    mud_r = assets["ground_mud_r"]
    mud_rough = mud_r[3]
    # Local puddle areas in the roughness map should drop far below dry mud.
    _, low, high = _channel_stats(mud_rough, 2, 0)
    assert high - low > 0.25, "wet mud should vary strongly in roughness"


def test_textures_tile_without_obvious_seams():
    assets = textures.render_assets()

    def jump(a_row, ai, b_row, bi):
        base_a = ai * 3
        base_b = bi * 3
        return (
            abs(a_row[base_a] - b_row[base_b])
            + abs(a_row[base_a + 1] - b_row[base_b + 1])
            + abs(a_row[base_a + 2] - b_row[base_b + 2])
        ) / 3.0

    for base in BASE_MATERIALS:
        width, height, color_type, rows = assets[base]
        seam = 0.0
        seam_n = 0
        internal_max = 0.0
        internal_sum = 0.0
        internal_n = 0
        step = max(1, width // 96)
        for y in range(0, height, step):
            row = rows[y]
            seam += jump(row, width - 1, row, 0)
            seam_n += 1
            for x in range(0, width - 1, step):
                j = jump(row, x, row, x + 1)
                internal_sum += j
                internal_n += 1
                if j > internal_max:
                    internal_max = j
        for x in range(0, width, step):
            seam += jump(rows[height - 1], x, rows[0], x)
            seam_n += 1
        for y in range(0, height - 1, step):
            row0 = rows[y]
            row1 = rows[y + 1]
            for x in range(0, width, max(1, step * 4)):
                j = jump(row0, x, row1, x)
                if j > internal_max:
                    internal_max = j
        seam_abs = seam / max(1, seam_n)
        internal_abs = internal_sum / max(1, internal_n)
        # Seam jumps must be in family with the texture's own detail jumps (pattern seams such as
        # plank/tile joints add a local shadow line, but must not exceed the interior detail scale).
        assert seam_abs <= max(internal_max * 1.2, 8.0), (
            f"{base} shows a tile seam: edge jump {seam_abs:.2f} vs internal max {internal_max:.2f} avg {internal_abs:.2f}"
        )
        assert internal_abs > 0.2, f"{base} albedo is unexpectedly flat"
    # Sky panorama must wrap seamlessly in U.
    width, height, _ct, rows = assets["sky_overcast"]
    seam = 0.0
    internal = 0.0
    n = 0
    for y in range(0, height, 8):
        row = rows[y]
        seam += jump(row, width - 1, row, 0)
        for x in range(0, width - 1, 96):
            internal += jump(row, x, row, x + 1)
            n += 1
    assert seam / (height // 8) < 2.0
    assert internal / max(1, n) < 12.0


def test_weathering_detail_variation_and_cloud_structure():
    assets = textures.render_assets()
    # Brick should contain distinct mortar and brick tones, wood distinct planks/knots.
    for stem in ("brick", "wood", "roof", "metal", "plaster", "ground_mud"):
        _, _, ct, rows = assets[stem]
        r_mean, r_low, r_high = _channel_stats(rows, ct, 0)
        assert r_high - r_low > 0.30, f"{stem} lacks strong weathered tonal variation"
    # Sky cloud deck should have horizontally stretched structure, not flat gradient.
    sw, sh, sct, srows = assets["sky_overcast"]
    top_row = srows[sh // 12]
    top_r = top_row[0::3]
    assert max(top_r) - min(top_r) > 40, "overcast sky clouds have too little structure"
    row_means = []
    for y in range(0, sh, max(1, sh // 16)):
        row = srows[y]
        row_means.append(sum(row[0::3]) / max(1, len(row[0::3])) / 255.0)
    assert max(row_means) - min(row_means) > 0.2, "sky lacks vertical cloud/ground variation"
    # Smoke sprite should be soft, irregular and mostly transparent outside the puff.
    pw, ph, pct, prows = assets["smoke_puff"]
    alphas = []
    for y in range(ph):
        row = prows[y]
        for x in range(pw):
            alphas.append(row[x * 4 + 3] / 255.0)
    transparent = sum(1 for a in alphas if a < 0.05) / len(alphas)
    opaque = sum(1 for a in alphas if a > 0.45) / len(alphas)
    assert transparent > 0.25, "smoke sprite should have a soft transparent border"
    assert 0.12 < opaque < 0.60, "smoke sprite should occupy a soft, irregular core"
    # Alphas along a horizontal slice should vary (no perfect circular falloff).
    slice_y = ph // 2
    row_alpha = [prows[slice_y][x * 4 + 3] for x in range(pw)]
    diffs = sum(abs(row_alpha[x + 1] - row_alpha[x]) for x in range(pw - 1)) / (pw - 1)
    assert diffs > 0.12, "smoke sprite edge is too smooth/geometric"


def test_normal_maps_have_multi_scale_detail():
    assets = textures.render_assets()
    for base in BASE_MATERIALS:
        _w, _h, _ct, rows = assets[base + "_n"]
        r = []
        g = []
        b = []
        for row in rows:
            r.extend(row[0::3])
            g.extend(row[1::3])
            b.extend(row[2::3])
        mr = sum(r) / len(r) / 255.0
        mg = sum(g) / len(g) / 255.0
        mb = sum(b) / len(b) / 255.0
        assert mb > 0.72, f"{base}_n should be blue-dominant"
        assert 0.35 < mr < 0.65 and 0.35 < mg < 0.65
        assert (max(r) - min(r)) > 8 and (max(g) - min(g)) > 8, f"{base}_n lacks detail"
        mean_r = mr * 255.0
        variance = sum((v - mean_r) ** 2 for v in r) / len(r)
        assert math.sqrt(variance) / 255.0 > 0.02, f"{base}_n is too flat physically"


def test_grounded_muted_palette_and_no_cartoon_guards():
    assets = textures.render_assets()
    for base in BASE_MATERIALS:
        rows = assets[base][3]
        width = assets[base][0]
        sats = []
        vivid = 0
        clipped = 0
        reds = []
        for y in range(0, len(rows), 4):
            row = rows[y]
            for x in range(0, width, 4):
                rr = row[x * 3] / 255.0
                gg = row[x * 3 + 1] / 255.0
                bb = row[x * 3 + 2] / 255.0
                high = max(rr, gg, bb)
                low = min(rr, gg, bb)
                sat = (high - low) / max(1e-6, high)
                sats.append(sat)
                if sat > 0.55:
                    vivid += 1
                if high >= 0.97:
                    clipped += 1
                reds.append(rr)
        count = len(sats)
        assert sum(sats) / count <= 0.40, f"{base} palette is too saturated"
        assert vivid / count <= 0.06, f"{base} contains too many vivid/cartoonish pixels"
        assert clipped / count <= 0.005, f"{base} has clipped highlights"
        mean_r = sum(reds) / count
        variance = sum((v - mean_r) ** 2 for v in reds) / count
        assert math.sqrt(variance) > 0.02, f"{base} lacks local weathered variation"


def test_pbr_maps_are_consistent_with_surface_moisture_and_material_roles():
    assets = textures.render_assets()

    def pct(rows, q):
        vals = sorted(row[i] for row in rows[::2] for i in range(0, len(row), 6))
        return vals[min(len(vals) - 1, int(len(vals) * q))] / 255.0

    water_r = assets["water_r"][3]
    assert pct(water_r, 0.0) < 0.15 and pct(water_r, 0.95) < 0.35, "water should stay glossy"
    mud_r = assets["ground_mud_r"][3]
    assert pct(mud_r, 0.0) < 0.30 and pct(mud_r, 0.90) > 0.80, "mud needs wet/dry roughness contrast"
    assert pct(assets["ground_grass_r"][3], 0.50) > 0.80, "grass should be matte"
    assert pct(assets["fabric_r"][3], 0.50) > 0.80, "cloth should be rough and matte"
    metal_r = assets["metal_r"][3]
    assert pct(metal_r, 0.10) < 0.65 and pct(metal_r, 0.10) < pct(metal_r, 0.90), "metal needs paint/rust roughness spread"
    metal_m = assets["metal_m"][3]
    assert pct(metal_m, 0.5) < 0.20 and pct(metal_m, 0.99) > 0.65, "only bare chips/scratches on metal should be metallic"
    assert pct(assets["roof_m"][3], 0.99) < 0.40, "weathered roof tiles should remain mostly non-metallic"
    for base in ("ground_grass", "ground_mud", "ground_dirt", "plaster", "brick", "concrete", "wood", "roof", "metal", "rock", "foliage", "fabric"):
        ao = assets[base + "_ao"][3]
        _, ao_low, _ = _channel_stats(ao, 2, 0)
        assert ao_low < 0.75, f"{base}_ao lacks deep occlusion crevices"
        assert pct(ao, 0.50) > 0.72, f"{base}_ao is too dark overall"


def test_sky_and_smoke_are_soft_muted_and_non_clipped():
    assets = textures.render_assets()
    width, height, color_type, rows = assets["sky_overcast"]
    sats = []
    clipped = 0
    count = 0
    for y in range(0, height, 8):
        row = rows[y]
        for x in range(0, width, 16):
            rr = row[x * 3] / 255.0
            gg = row[x * 3 + 1] / 255.0
            bb = row[x * 3 + 2] / 255.0
            high = max(rr, gg, bb)
            low = min(rr, gg, bb)
            sats.append((high - low) / max(1e-6, high))
            if high >= 0.97:
                clipped += 1
            count += 1
    assert sum(sats) / count <= 0.30, "overcast sky should stay desaturated"
    assert clipped / count <= 0.002, "overcast sky should not clip to white"
    sw, sh, smoke_type, smoke_rows = assets["smoke_puff"]
    assert smoke_type == 6
    smoke_sats = []
    max_alpha = 0
    for y in range(0, sh, 4):
        row = smoke_rows[y]
        for x in range(0, sw, 4):
            rr = row[x * 4] / 255.0
            gg = row[x * 4 + 1] / 255.0
            bb = row[x * 4 + 2] / 255.0
            high = max(rr, gg, bb)
            low = min(rr, gg, bb)
            smoke_sats.append((high - low) / max(1e-6, high))
            max_alpha = max(max_alpha, row[x * 4 + 3])
    assert sum(smoke_sats) / len(smoke_sats) <= 0.18, "smoke should be neutral grey"
    assert 0.55 <= max_alpha / 255.0 <= 0.93, "smoke density should stay soft"
def test_character_pbr_texture_sets_are_detailed_and_complete():
    assets = textures.render_assets()
    for base in CHARACTER_MATERIALS:
        width, height, color_type, rows = assets[base]
        assert color_type == 2
        assert width in (256, 512) and height == width
        expected_companions = [base + "_n", base + "_r", base + "_ao"]
        if base in CHARACTER_METAL_MATERIALS:
            expected_companions.append(base + "_m")
        else:
            assert base + "_m" not in assets
        for stem in [base, *expected_companions]:
            assert assets[stem][0] == width and assets[stem][1] == height
        mean, low, high = _channel_stats(rows, color_type, 0)
        assert 0.45 < mean < 0.90, f"{base} albedo mean out of range: {mean}"
        assert high - low > 0.12, f"{base} albedo lacks detail contrast"
        r_mean, r_low, r_high = _channel_stats(assets[base + "_r"][3], 2, 0)
        assert 0.25 < r_mean < 0.97
        assert r_high - r_low > 0.08, f"{base}_r lacks roughness variation"
        a_mean, a_low, _a_high = _channel_stats(assets[base + "_ao"][3], 2, 0)
        assert a_mean > 0.75 and a_low < 0.85
        if base in CHARACTER_METAL_MATERIALS:
            m_mean, m_low, m_high = _channel_stats(assets[base + "_m"][3], 2, 0)
            assert 0.05 < m_mean < 0.95 and m_high - m_low > 0.20
    # Skin is higher-resolution portrait detail, wool/leather/helmet are 512, utility maps 256.
    assert assets["char_skin"][0] == 512
    assert assets["char_wool"][0] == 512
    assert assets["char_leather"][0] == 512
    assert assets["char_helmet_paint"][0] == 512
    assert assets["char_canvas"][0] == 256
    assert assets["char_weapon_wood"][0] == 256
    assert assets["char_weapon_steel"][0] == 256
    # Glossy leather/boot grain should be smoother than coarse wool webbing.
    leather_r = _channel_stats(assets["char_leather_r"][3], 2, 0)[0]
    wool_r = _channel_stats(assets["char_wool_r"][3], 2, 0)[0]
    steel_r = _channel_stats(assets["char_weapon_steel_r"][3], 2, 0)[0]
    assert leather_r < wool_r and steel_r < wool_r


def test_character_textures_tile_seamlessly():
    assets = textures.render_assets()

    def jump(a_row, ai, b_row, bi):
        base_a = ai * 3
        base_b = bi * 3
        return (
            abs(a_row[base_a] - b_row[base_b])
            + abs(a_row[base_a + 1] - b_row[base_b + 1])
            + abs(a_row[base_a + 2] - b_row[base_b + 2])
        ) / 3.0

    for base in CHARACTER_MATERIALS:
        width, height, _ct, rows = assets[base]
        seam = 0.0
        seam_n = 0
        internal_max = 0.0
        internal_sum = 0.0
        internal_n = 0
        step = max(1, width // 96)
        for y in range(0, height, step):
            row = rows[y]
            seam += jump(row, width - 1, row, 0)
            seam_n += 1
            for x in range(0, width - 1, step):
                j = jump(row, x, row, x + 1)
                internal_sum += j
                internal_n += 1
                internal_max = max(internal_max, j)
        for x in range(0, width, step):
            seam += jump(rows[height - 1], x, rows[0], x)
            seam_n += 1
        for y in range(0, height - 1, step):
            row0, row1 = rows[y], rows[y + 1]
            for x in range(0, width, max(1, step * 4)):
                internal_max = max(internal_max, jump(row0, x, row1, x))
        assert seam / max(1, seam_n) <= max(internal_max * 1.2, 8.0), f"{base} shows a tile seam"
        assert internal_sum / max(1, internal_n) > 0.2, f"{base} albedo is unexpectedly flat"

