"""Unit tests - deterministic mercenary identity and appearance generation."""

from __future__ import annotations

import random

import pytest
from core.identity import (
    CALLSIGNS,
    CLASS_ACCENTS,
    CLASS_GEAR_VARIANTS,
    CLASS_MODEL_VARIANTS,
    CLASS_ROLE_TITLES,
    FIRST_NAMES,
    GEAR_LABELS,
    HELMET_LABELS,
    HELMET_VARIANTS,
    IDENTITY_FIELDS,
    LAST_NAMES,
    ORIGIN_ERA_LABELS,
    ORIGIN_ERAS,
    ORIGIN_IDS,
    ORIGINS,
    SKIN_TONE_COLORS,
    SKIN_TONES,
    UNIFORM_PALETTE_COLORS,
    UNIFORM_PALETTES,
    fill_identity_fields,
    generate_identity,
    seed_from_uuid,
)
from core.roster import CLASS_CAPACITY


class FixedRNG:
    """Deterministic RNG returning a fixed index."""

    def __init__(self, index: int = 0):
        self.index = index
        self.calls = 0

    def randrange(self, upper: int) -> int:
        self.calls += 1
        return self.index % upper


class TestIdentityTables:
    def test_name_and_callsign_pools_are_populated_and_unique(self):
        assert len(FIRST_NAMES) >= 20
        assert len(LAST_NAMES) >= 20
        assert len(CALLSIGNS) >= 20
        assert len(set(FIRST_NAMES)) == len(FIRST_NAMES)
        assert len(set(LAST_NAMES)) == len(LAST_NAMES)
        assert len(set(CALLSIGNS)) == len(CALLSIGNS)

    def test_origins_cover_ids_with_labels_and_backgrounds(self):
        assert len(ORIGIN_IDS) >= 10
        assert tuple(ORIGINS.keys()) == ORIGIN_IDS
        for origin_id in ORIGIN_IDS:
            assert ORIGINS[origin_id]["label"]
            assert ORIGINS[origin_id]["background"]

    @pytest.mark.parametrize(
        "options,colors",
        [
            (SKIN_TONES, SKIN_TONE_COLORS),
            (UNIFORM_PALETTES, UNIFORM_PALETTE_COLORS),
            (tuple(CLASS_CAPACITY.keys()), CLASS_ACCENTS),
        ],
    )
    def test_color_tables_cover_options(self, options, colors):
        assert set(colors.keys()) == set(options)
        for value in colors.values():
            assert len(value) == 3
            assert all(0.0 <= channel <= 1.0 for channel in value)

    @pytest.mark.parametrize("class_type", list(CLASS_CAPACITY))
    def test_class_tables_cover_every_class(self, class_type):
        assert class_type in CLASS_GEAR_VARIANTS
        assert class_type in CLASS_MODEL_VARIANTS
        assert class_type in CLASS_ROLE_TITLES
        assert class_type in CLASS_ACCENTS
        assert len(CLASS_GEAR_VARIANTS[class_type]) >= 2
        for gear in CLASS_GEAR_VARIANTS[class_type]:
            assert gear in GEAR_LABELS
    def test_helmet_variants_have_labels(self):
        assert set(HELMET_VARIANTS) == set(HELMET_LABELS.keys())
        assert set(CLASS_MODEL_VARIANTS.values()) == {
            "rifleman_1916",
            "sniper_1916",
            "signaller_1916",
            "bomber_1916",
        }


class TestGenerateIdentity:
    def test_seeded_generation_is_reproducible(self):
        first = generate_identity(random.Random(42), "marksman")
        second = generate_identity(random.Random(42), "marksman")
        assert first == second
        assert first.name in {f"{a} {b}" for a in FIRST_NAMES for b in LAST_NAMES}
        assert first.callsign in CALLSIGNS
        assert first.origin in ORIGINS
        assert first.background == ORIGINS[first.origin]["background"]
        assert first.skin_tone in SKIN_TONES
        assert first.uniform_palette in UNIFORM_PALETTES
        assert first.helmet_variant in HELMET_VARIANTS
        assert first.gear_variant in CLASS_GEAR_VARIANTS["marksman"]
        assert first.model_variant == "sniper_1916"

    def test_different_seeds_generate_different_fields(self):
        identities = {generate_identity(random.Random(seed), "support") for seed in range(12)}
        assert len(identities) > 1

    def test_unknown_class_uses_vanguard_defaults(self):
        identity = generate_identity(random.Random(7), "wizard")
        assert identity.model_variant == "rifleman_1916"
        assert identity.gear_variant in CLASS_GEAR_VARIANTS["vanguard"]

    def test_used_names_and_callsigns_are_avoided(self):
        seed_identity = generate_identity(random.Random(99), "vanguard")
        avoided = generate_identity(
            random.Random(99),
            "vanguard",
            used_names=[seed_identity.name],
            used_callsigns=[seed_identity.callsign],
        )
        assert avoided.name != seed_identity.name
        assert avoided.callsign != seed_identity.callsign

    def test_exhausted_pools_fall_back_to_unique_suffixes(self):
        base_name = f"{FIRST_NAMES[0]} {LAST_NAMES[0]}"
        rng = FixedRNG(0)
        identity = generate_identity(
            rng,
            "vanguard",
            used_names=[base_name],
            used_callsigns=[CALLSIGNS[0]],
        )
        assert identity.name == f"{base_name} 2"
        assert identity.callsign == f"{CALLSIGNS[0]}-2"

        rng2 = FixedRNG(0)
        identity2 = generate_identity(
            rng2,
            "vanguard",
            used_names=[base_name, f"{base_name} 2"],
            used_callsigns=[CALLSIGNS[0], f"{CALLSIGNS[0]}-2"],
        )
        assert identity2.name == f"{base_name} 3"
        assert identity2.callsign == f"{CALLSIGNS[0]}-3"
        assert rng.calls >= 14
        assert rng2.calls >= 14

    def test_as_dict_contains_all_identity_fields(self):
        identity = generate_identity(random.Random(5), "specialist")
        payload = identity.as_dict()
        assert tuple(payload.keys()) == IDENTITY_FIELDS
        assert all(isinstance(value, str) and value for value in payload.values())


class TestSeedAndMigration:
    def test_seed_from_uuid_is_stable_and_portable(self):
        assert seed_from_uuid("merc-deadbeefcafebabe") == 518296038
        assert seed_from_uuid("merc-deadbeefcafebabe") == seed_from_uuid("merc-deadbeefcafebabe")
        assert seed_from_uuid("") == 2166136261
        assert 0 <= seed_from_uuid("legacy-merc-1") <= 0x7FFFFFFF

    def test_fill_identity_preserves_valid_fields_and_fills_missing(self):
        filled = fill_identity_fields(
            {
                "name": "Old Name",
                "callsign": "",
                "origin": "not_a_real_origin",
                "skin_tone": "deep",
                "uniform_palette": "neon",
                "helmet_variant": 123,
                "gear_variant": "unknown_gear",
                "model_variant": "wrong_model",
            },
            "support",
            42,
        )
        assert set(filled.keys()) == set(IDENTITY_FIELDS)
        assert filled["name"] == "Old Name"
        assert filled["skin_tone"] == "deep"
        assert filled["origin"] in ORIGINS
        assert filled["uniform_palette"] in UNIFORM_PALETTES
        assert filled["helmet_variant"] in HELMET_VARIANTS
        assert filled["gear_variant"] in GEAR_LABELS
        assert filled["model_variant"] == "signaller_1916"
        assert filled["callsign"]
        assert filled["background"]

    def test_fill_identity_is_deterministic_for_empty_data(self):
        first = fill_identity_fields({}, "vanguard", 1234)
        second = fill_identity_fields({}, "vanguard", 1234)
        assert first == second

    def test_fill_identity_accepts_every_valid_choice(self):
        data = {
            "name": "Keeper",
            "callsign": "Keeper",
            "origin": ORIGIN_IDS[0],
            "background": "Custom background",
            "skin_tone": SKIN_TONES[0],
            "uniform_palette": UNIFORM_PALETTES[0],
            "helmet_variant": HELMET_VARIANTS[0],
            "gear_variant": list(GEAR_LABELS.keys())[0],
            "model_variant": CLASS_MODEL_VARIANTS["vanguard"],
            "origin_era": ORIGIN_ERAS[0],
        }
        assert fill_identity_fields(data, "vanguard", 1) == data

    def test_origin_era_defaults_to_enabled_era(self):
        identity = generate_identity(random.Random(42), "vanguard")
        assert identity.origin_era == "ww1"
        assert ORIGIN_ERA_LABELS[identity.origin_era] == "World War I"
        legacy = fill_identity_fields({"name": "Old Timer"}, "vanguard", 7)
        assert legacy["origin_era"] == "ww1"

    def test_generated_identity_appearance_matches_origin_side(self):
        for seed in range(40):
            identity = generate_identity(random.Random(seed), "vanguard")
            if identity.origin in {
                "scottish_highlander", "glasgow_dockworker", "london_east_end",
                "dublin_stoker", "kent_hop_picker", "welsh_collier",
                "canadian_timber_camp", "australian_outback",
                "newfoundland_fisherman", "south_african_prospector",
            }:
                assert identity.helmet_variant in {"brodie", "brodie_netted"}
                assert identity.uniform_palette in {"khaki", "sand", "field_brown"}
            else:
                assert identity.helmet_variant in {"stahlhelm", "stahlhelm_netted"}
                assert identity.uniform_palette in {"feldgrau", "slate", "field_brown"}

    def test_identity_data_file_mirrors_runtime_tables(self):
        import json
        from pathlib import Path
        from core import identity as runtime_identity
        data_path = Path(__file__).resolve().parents[4] / "game" / "data" / "ww1" / "identity_ww1.json"
        data = json.loads(data_path.read_text(encoding="utf-8"))
        assert data["origin_eras"] == list(ORIGIN_ERAS)
        assert data["origin_era_labels"] == ORIGIN_ERA_LABELS
        assert tuple(data["first_names"]) == FIRST_NAMES
        assert tuple(data["last_names"]) == LAST_NAMES
        assert tuple(data["callsigns"]) == CALLSIGNS
        assert tuple(data["origins"]) == ORIGIN_IDS
        for origin_id, entry in ORIGINS.items():
            assert data["origins"][origin_id] == entry
        assert tuple(data["skin_tones"]) == SKIN_TONES
        assert tuple(data["uniform_palettes"]) == UNIFORM_PALETTES
        assert tuple(data["helmet_variants"]) == HELMET_VARIANTS
        assert data["helmet_labels"] == HELMET_LABELS
        assert data["gear_labels"] == GEAR_LABELS
        assert data["class_model_variants"] == CLASS_MODEL_VARIANTS
        assert data["class_role_titles"] == CLASS_ROLE_TITLES
        for class_type, variants in CLASS_GEAR_VARIANTS.items():
            assert tuple(data["class_gear_variants"][class_type]) == variants
        assert set(data["class_accents"]) == set(runtime_identity.CLASS_CAPACITY if hasattr(runtime_identity, "CLASS_CAPACITY") else CLASS_ACCENTS)
