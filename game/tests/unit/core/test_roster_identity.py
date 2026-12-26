"""Unit tests - mercenary identity persistence integrated with roster rules."""

from __future__ import annotations

from core.identity import (
    CLASS_GEAR_VARIANTS,
    CLASS_MODEL_VARIANTS,
    GEAR_LABELS,
    HELMET_VARIANTS,
    ORIGINS,
    SKIN_TONES,
    UNIFORM_PALETTES,
)
from core.roster import Mercenary, recruit_merc


class TestRecruitIdentity:
    def test_seeded_recruitment_generates_reproducible_identity(self):
        first = recruit_merc(rng_seed=42, level=2, class_type="marksman")
        second = recruit_merc(rng_seed=42, level=2, class_type="marksman")
        assert first.uuid == second.uuid
        assert first.name == second.name
        assert first.callsign == second.callsign
        assert first.origin == second.origin
        assert first.background == second.background
        assert first.skin_tone == second.skin_tone
        assert first.uniform_palette == second.uniform_palette
        assert first.helmet_variant == second.helmet_variant
        assert first.gear_variant == second.gear_variant
        assert first.model_variant == "marksman_scout"
        assert first.gear_variant in CLASS_GEAR_VARIANTS["marksman"]

    def test_recruit_avoids_existing_roster_names_and_callsigns(self):
        first = recruit_merc(rng_seed=77, class_type="vanguard")
        second = recruit_merc(
            rng_seed=77,
            class_type="vanguard",
            used_names=[first.name],
            used_callsigns=[first.callsign],
        )
        assert second.name != first.name
        assert second.callsign != first.callsign
        assert first.name and second.name
        assert first.callsign and second.callsign

    def test_unseeded_recruitment_has_complete_identity(self):
        merc = recruit_merc(class_type="support")
        assert merc.name
        assert merc.callsign
        assert merc.origin in ORIGINS
        assert merc.background
        assert merc.skin_tone in SKIN_TONES
        assert merc.uniform_palette in UNIFORM_PALETTES
        assert merc.helmet_variant in HELMET_VARIANTS
        assert merc.gear_variant in CLASS_GEAR_VARIANTS["support"]
        assert merc.model_variant == CLASS_MODEL_VARIANTS["support"]


class TestMercenaryIdentityPersistence:
    def test_direct_construction_generates_deterministic_identity(self):
        first = Mercenary(uuid="merc-deadbeefcafebabe", class_type="specialist")
        second = Mercenary(uuid="merc-deadbeefcafebabe", class_type="specialist")
        assert first.name == second.name
        assert first.callsign == second.callsign
        assert first.model_variant == "specialist_engineer"
        assert first.gear_variant in CLASS_GEAR_VARIANTS["specialist"]

    def test_to_dict_from_dict_roundtrip_preserves_identity(self):
        merc = recruit_merc(rng_seed=123, class_type="support")
        merc.equip("pistol_1911")
        payload = merc.to_dict()
        for field in (
            "name",
            "callsign",
            "origin",
            "background",
            "skin_tone",
            "uniform_palette",
            "helmet_variant",
            "gear_variant",
            "model_variant",
        ):
            assert payload[field] == getattr(merc, field)
        loaded = Mercenary.from_dict(payload)
        assert loaded.to_dict() == payload
        assert loaded.equipment == ["pistol_1911"]

    def test_legacy_dict_migrates_missing_identity_deterministically(self):
        legacy = {
            "uuid": "merc-0000000000000001",
            "class_type": "support",
            "rarity": "rare",
            "level": 3,
            "xp": 220,
            "health": 75,
            "state": "active",
            "equipment": "not-a-list",
        }
        first = Mercenary.from_dict(legacy)
        second = Mercenary.from_dict(legacy)
        assert first.to_dict() == second.to_dict()
        assert first.name and first.callsign
        assert first.origin in ORIGINS
        assert first.gear_variant in CLASS_GEAR_VARIANTS["support"]
        assert first.equipment == []
        assert first.max_health == 100
        assert first.health == 75

    def test_partial_identity_keeps_valid_fields_and_fixes_invalid(self):
        loaded = Mercenary.from_dict(
            {
                "uuid": "legacy-1",
                "class_type": "unknown_class",
                "name": "Saved Name",
                "callsign": "Echo",
                "origin": "not_real",
                "skin_tone": "deep",
                "uniform_palette": "",
                "helmet_variant": "netted",
                "gear_variant": "not_gear",
                "model_variant": "",
            }
        )
        assert loaded.name == "Saved Name"
        assert loaded.callsign == "Echo"
        assert loaded.origin in ORIGINS
        assert loaded.skin_tone == "deep"
        assert loaded.uniform_palette in UNIFORM_PALETTES
        assert loaded.helmet_variant == "netted"
        assert loaded.gear_variant in GEAR_LABELS
        assert loaded.model_variant == "vanguard_assault"

    def test_display_name_fallbacks(self):
        merc = Mercenary(uuid="m1")
        assert merc.name and merc.callsign
        assert merc.display_name() == f'{merc.name} "{merc.callsign}"'
        merc.name = "Ada Falk"
        merc.callsign = "Ghost"
        assert merc.display_name() == 'Ada Falk "Ghost"'
        merc.callsign = ""
        assert merc.display_name() == "Ada Falk"
        merc.name = ""
        assert merc.display_name() == "m1"
        merc.uuid = ""
        assert merc.display_name() == "Unknown"

    def test_ensure_identity_repairs_mutated_fields_and_returns_self(self):
        merc = Mercenary(uuid="m2", class_type="vanguard")
        merc.name = ""
        merc.helmet_variant = "invalid"
        assert merc.ensure_identity() is merc
        assert merc.name
        assert merc.helmet_variant in HELMET_VARIANTS
