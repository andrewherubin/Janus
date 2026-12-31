"""Unit tests - v4 identity catalogue constants and side/look helpers."""

from __future__ import annotations

from content.era_profiles import load_era_profiles
from core.identity import (
    CALLSIGNS,
    FIRST_NAMES,
    GEAR_LABELS,
    HELMET_LABELS,
    HELMET_VARIANTS,
    LAST_NAMES,
    ORIGINS,
    ORIGIN_ERAS,
    ORIGIN_ERA_LABELS,
    ORIGIN_IDS,
    PATTERN_GEAR_MARKERS,
    SIDE_ACCENTS,
    SIDE_PALETTES,
    SKIN_TONE_COLORS,
    SKIN_TONES,
    UNIFORM_PALETTE_COLORS,
    UNIFORM_PALETTES,
    appearance_summary,
    catalog_look_pools,
    catalog_nicknames,
    fallback_identity_from_uuid,
    gear_label,
    generate_catalog_identity,
    helmet_label,
    helmet_variant_for_side,
    look_summary,
    origin_background,
    origin_era_label,
    origin_label,
    pattern_gear_marker,
    seed_from_uuid,
    select_catalog_look,
    select_catalog_name,
    select_catalog_nickname,
    select_catalog_origin,
    side_accent,
    side_palette,
    side_visual_identity,
)
from core.mercenary import UNIVERSAL_PATTERNS
from core.recruitment import SplitMix64, default_identity_catalog, seed_for


class FixedRNG:
    def __init__(self, index: int = 0) -> None:
        self.index = index
        self.calls = 0

    def randrange(self, upper: int) -> int:
        self.calls += 1
        return self.index % upper


class TestCatalogueTables:
    def test_name_nickname_and_origin_pools_are_populated(self):
        assert len(FIRST_NAMES) >= 20
        assert len(LAST_NAMES) >= 20
        assert len(CALLSIGNS) >= 20
        assert len(ORIGIN_IDS) >= 10
        assert tuple(ORIGINS.keys()) == ORIGIN_IDS
        for origin_id in ORIGIN_IDS:
            assert ORIGINS[origin_id]["label"]
            assert ORIGINS[origin_id]["background"]
            assert origin_label(origin_id) == ORIGINS[origin_id]["label"]
            assert origin_background(origin_id) == ORIGINS[origin_id]["background"]
        assert origin_label("missing") == "missing"
        assert origin_background("missing") == ""

    def test_color_and_label_tables_cover_options(self):
        for options, colors in (
            (SKIN_TONES, SKIN_TONE_COLORS),
            (UNIFORM_PALETTES, UNIFORM_PALETTE_COLORS),
            (tuple(SIDE_PALETTES.keys()), SIDE_ACCENTS),
        ):
            assert set(colors.keys()) == set(options)
            for value in colors.values():
                assert len(value) == 3
                assert all(0.0 <= channel <= 1.0 for channel in value)
        assert set(HELMET_VARIANTS) == set(HELMET_LABELS.keys())
        assert set(PATTERN_GEAR_MARKERS.keys()) == set(UNIVERSAL_PATTERNS)
        for gear_id, label in GEAR_LABELS.items():
            assert gear_label(gear_id) == label
        assert helmet_label("brodie_netted") == "Netted Brodie Helmet"
        assert helmet_label("missing") == "Steel Helmet"
        assert gear_label("weird_gear") == "Weird_gear"

    def test_identity_data_file_mirrors_constants_and_origin_eras(self):
        data = load_era_profiles()["profiles"]["ww1"]["content"]
        import json
        from pathlib import Path
        file_data = json.loads(Path("game/data/eras/ww1/identity_ww1.json").read_text(encoding="utf-8"))
        assert file_data["origin_eras"] == list(ORIGIN_ERAS)
        assert file_data["origin_era_labels"] == ORIGIN_ERA_LABELS
        assert tuple(file_data["first_names"]) == FIRST_NAMES
        assert tuple(file_data["last_names"]) == LAST_NAMES
        assert tuple(file_data["callsigns"]) == CALLSIGNS
        assert tuple(file_data["origins"]) == ORIGIN_IDS
        for origin_id in ORIGIN_IDS:
            assert file_data["origins"][origin_id] == ORIGINS[origin_id]
        assert tuple(file_data["skin_tones"]) == SKIN_TONES
        assert tuple(file_data["uniform_palettes"]) == UNIFORM_PALETTES
        assert tuple(file_data["helmet_variants"]) == HELMET_VARIANTS
        assert file_data["helmet_labels"] == HELMET_LABELS
        assert file_data["gear_labels"] == GEAR_LABELS
        assert file_data["era"] == "ww1"


class TestSideAndLookHelpers:
    def test_side_palette_accent_and_helmet_variants(self):
        assert side_palette("british_commonwealth") == "khaki"
        assert side_palette("german_empire") == "feldgrau"
        assert side_palette("unknown") == "khaki"
        assert side_accent("british_commonwealth") == SIDE_ACCENTS["british_commonwealth"]
        assert side_accent("german_empire") == SIDE_ACCENTS["german_empire"]
        assert side_accent("unknown") == SIDE_ACCENTS["british_commonwealth"]
        assert helmet_variant_for_side("british_commonwealth", "issue") == "brodie"
        assert helmet_variant_for_side("british_commonwealth", "veteran") == "brodie_netted"
        assert helmet_variant_for_side("british_commonwealth", "signature") == "brodie_netted"
        assert helmet_variant_for_side("german_empire", "issue") == "stahlhelm"
        assert helmet_variant_for_side("german_empire", "signature") == "stahlhelm_netted"
        assert helmet_variant_for_side("german", "issue") == "stahlhelm"
        assert helmet_variant_for_side("germany", "veteran") == "stahlhelm_netted"

    def test_pattern_gear_marker_and_origin_era_labels(self):
        assert pattern_gear_marker("line") == "ammo_bandolier"
        assert pattern_gear_marker("medic") == "medic_satchel"
        assert pattern_gear_marker("missing") == "ammo_bandolier"
        assert origin_era_label("ww1") == "World War I"
        assert origin_era_label("missing") == "missing"

    def test_look_and_appearance_summaries(self):
        look = {"skin_tone": "deep", "age": "young", "build": "wiry", "facial_hair": "stubble"}
        summary = look_summary(look)
        assert "Young" in summary and "wiry" in summary and "deep skin" in summary
        assert look_summary({}) == ",  build, ,  skin"
        text = appearance_summary(look, "british_commonwealth", "veteran")
        assert "khaki uniform" in text
        assert "Netted Brodie Helmet" in text
        visual = side_visual_identity(
            {"visual_identity": {"north": {"uniform": "Blue coat", "headgear": "Cap"}}}, "north"
        )
        assert visual["uniform"] == "Blue coat"
        custom = appearance_summary(look, "north", "issue", visual)
        assert "Blue coat" in custom and "Cap" in custom

    def test_seed_from_uuid_is_stable(self):
        assert seed_from_uuid("merc-deadbeefcafebabe") == 518296038
        assert seed_from_uuid("") == 2166136261
        assert 0 <= seed_from_uuid("legacy-merc-1") <= 0x7FFFFFFF


class TestCatalogIdentity:
    def test_identity_catalog_can_be_loaded_and_missing_fields_fail(self):
        catalog = default_identity_catalog()
        assert catalog["schema"] == "janus-identity-v1"
        assert len(catalog["nicknames"]) >= 20
        assert "Nitro" not in catalog["nicknames"]
        pools = catalog_look_pools(catalog)
        assert set(pools) == {"skin_tone", "age", "build", "facial_hair"}
        assert catalog_nicknames(catalog) == tuple(catalog["nicknames"])
        assert catalog_nicknames({"callsigns": ["Dusty"]}) == ("Dusty",)

    def test_catalog_generation_is_deterministic_and_avoids_duplicates(self):
        catalog = default_identity_catalog()
        rng = SplitMix64(seed_for("identity-test"))
        identity = generate_catalog_identity(
            rng, catalog, "ww1", used_names=["Ada Ashby"], used_nicknames=["Dusty"]
        )
        assert set(identity) == {"name", "nickname", "origin", "look"}
        assert identity["origin"]["era_id"] == "ww1"
        assert identity["origin"]["origin_id"] in catalog["origins"]
        assert identity["look"]["skin_tone"] in catalog_look_pools(catalog)["skin_tone"]
        assert identity["name"] != "Ada Ashby"
        assert identity["nickname"] != "Dusty"
        fallback = fallback_identity_from_uuid("merc-1234", catalog)
        assert fallback == fallback_identity_from_uuid("merc-1234", catalog)
        assert set(fallback["look"]) == {"skin_tone", "age", "build", "facial_hair"}

    def test_catalog_selection_helpers_and_exhaustion_suffixes(self):
        catalog = default_identity_catalog()
        base_name = f"{FIRST_NAMES[0]} {LAST_NAMES[0]}"
        assert select_catalog_name(FixedRNG(0), catalog, used_names=[base_name]) == f"{base_name} 2"
        assert (
            select_catalog_name(
                FixedRNG(0), catalog, used_names=[base_name, f"{base_name} 2"]
            )
            == f"{base_name} 3"
        )
        assert select_catalog_nickname(
            FixedRNG(0), catalog, used_nicknames=[CALLSIGNS[0]]
        ) == f"{CALLSIGNS[0]}-2"
        assert (
            select_catalog_nickname(
                FixedRNG(0), catalog, used_nicknames=[CALLSIGNS[0], f"{CALLSIGNS[0]}-2"]
            )
            == f"{CALLSIGNS[0]}-3"
        )
        origin = select_catalog_origin(FixedRNG(0), catalog, "ww1")
        assert origin["era_id"] == "ww1" and origin["origin_id"] in ORIGINS
        look = select_catalog_look(FixedRNG(1), catalog)
        assert set(look) == {"skin_tone", "age", "build", "facial_hair"}
        import pytest
        for call in (
            lambda: select_catalog_name(FixedRNG(0), {}),
            lambda: select_catalog_nickname(FixedRNG(0), {}),
            lambda: select_catalog_origin(FixedRNG(0), {}),
            lambda: select_catalog_look(FixedRNG(0), {}),
            lambda: side_visual_identity({}, "north"),
            lambda: side_visual_identity({"visual_identity": {"north": "bad"}}, "north"),
            lambda: select_catalog_origin(FixedRNG(0), {"origins": {"x": "bad"}}),
        ):
            with pytest.raises(ValueError):
                call()
