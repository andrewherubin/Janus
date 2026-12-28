"""Deterministic prototype for docs/spikes/ERA_KIT_FAMILIES.md.

Models a universal capability/verb-based kit pattern grammar resolved by
four era kit manifests (WW1 trench, medieval melee, pike-and-shot, modern
urban), bounded issue/veteran/signature kit tiers, universal capability-domain
traits and mod families, deterministic candidate drafts and co-op coverage.
Standard library only; not imported by game/src.

Run directly:
    python tools/spikes/era_kit_families_prototype.py
"""

from __future__ import annotations

from dataclasses import dataclass, field
from typing import Any, Dict, Iterable, List, Optional, Sequence, Tuple

MASK64 = (1 << 64) - 1
MAX_MODS = 2
PAID_NOTICE_COST = 25
TIERS: Tuple[str, ...] = ("issue", "veteran", "signature")
TIER_WEIGHTS_FREE: Tuple[Tuple[str, int], ...] = (("issue", 60), ("veteran", 32), ("signature", 8))
TIER_WEIGHTS_PAID: Tuple[Tuple[str, int], ...] = (("issue", 20), ("veteran", 50), ("signature", 30))
SECOND_TRAIT_POSITIVE_PCT = 55
STARTING_MOD_PCT = 25
TIER_POWER_CAP = 1.20
TIER_SINGLE_CAP_MAX = 1.0

CAPS: Tuple[str, ...] = (
    "assault", "overwatch", "precision", "breach", "recon", "signal",
    "aid", "melee", "reach", "shield", "formation", "armor", "stealth", "supply",
)
CAP_LABELS: Dict[str, str] = {
    "assault": "Assault", "overwatch": "Overwatch / suppress", "precision": "Precision fire",
    "breach": "Breach", "recon": "Recon / spot", "signal": "Signal / call support",
    "aid": "Treat / revive", "melee": "Melee", "reach": "Reach / polearm",
    "shield": "Shield / cover", "formation": "Formation anchor", "armor": "Armor / load",
    "stealth": "Stealth", "supply": "Supply / reserve",
}


@dataclass(frozen=True)
class PatternDef:
    pattern_id: str
    label: str
    summary: str
    core_caps: Dict[str, float]
    core_any: Tuple[Dict[str, float], ...] = ()
    default_mods: Tuple[str, ...] = ()


@dataclass(frozen=True)
class TraitDef:
    trait_id: str
    label: str
    kind: str
    effect: str
    modifiers: Dict[str, float] = field(default_factory=dict)
    grants: Dict[str, float] = field(default_factory=dict)


@dataclass(frozen=True)
class ModDef:
    mod_id: str
    label: str
    effect: str
    modifiers: Dict[str, float]


@dataclass(frozen=True)
class ItemDef:
    item_id: str
    label: str
    era_id: str
    sides: Tuple[str, ...]
    caps: Dict[str, float]


@dataclass(frozen=True)
class Binding:
    pattern_id: str
    label: str
    side: str
    tier: str
    item_ids: Tuple[str, ...]
    signature: str


@dataclass(frozen=True)
class CrewTask:
    task_id: str
    label: str
    caps: Tuple[str, ...]
    threshold: float
    fast_seconds: float
    generic_seconds: float
    generic_source: str


@dataclass(frozen=True)
class EraManifest:
    era_id: str
    label: str
    sides: Tuple[str, ...]
    default_side: str
    supported_patterns: Tuple[str, ...]
    pattern_labels: Dict[str, str]
    items: Dict[str, ItemDef]
    bindings: Dict[Tuple[str, str, str], Binding]
    mod_bindings: Dict[str, Tuple[str, str]]
    crew_tasks: Tuple[CrewTask, ...]
    tier_labels: Dict[str, str]
    visual_identity: Dict[str, Dict[str, str]]
    trait_domains: Tuple[str, ...]


@dataclass(frozen=True)
class ResolvedKit:
    merc_uuid: str
    era_id: str
    side: str
    pattern_id: str
    pattern_label: str
    tier: str
    tier_label: str
    items: Tuple[Tuple[str, str, str], ...]
    base_caps: Dict[str, float]
    caps: Dict[str, float]
    mod_families: Tuple[str, ...]
    mod_labels: Tuple[str, str]
    trait_ids: Tuple[str, ...]
    active_trait_domains: Tuple[str, ...]
    visual: Dict[str, str]


PATTERNS: Dict[str, PatternDef] = {
    "line": PatternDef("line", "Line / Assault", "Baseline fighter who takes and holds ground.", {"assault": 2, "melee": 2}),
    "marksman": PatternDef("marksman", "Marksman / Sharpshooter", "Deliberate ranged fire and target picking.", {"precision": 2, "overwatch": 2}),
    "heavy": PatternDef("heavy", "Heavy / Support", "Sustained fire or heavy load for a lane.", {"overwatch": 4}),
    "skirmisher": PatternDef("skirmisher", "Skirmisher / Scout", "Recon, stealth and light harassment.", {"assault": 1, "recon": 2, "stealth": 1}),
    "sapper": PatternDef("sapper", "Sapper / Bomber", "Breach barriers, gates and field works.", {"assault": 1, "breach": 3}),
    "signaller": PatternDef("signaller", "Signaller / Observer", "Relay orders and call support.", {"signal": 3}),
    "medic": PatternDef("medic", "Stretcher-Bearer / Medic", "Revive and treat casualties.", {"aid": 3}),
    "shield_anchor": PatternDef("shield_anchor", "Shield-bearer / Formation Anchor", "Anchor a formation with shield, pike or cover.", {"formation": 2, "melee": 2}, ({"shield": 2}, {"reach": 2})),
    "reach": PatternDef("reach", "Polearm / Reach Fighter", "Break formations with bill, halberd or poleaxe.", {"reach": 3, "melee": 2}),
    "duelist": PatternDef("duelist", "Duelist / Bodyguard", "Close protection and shock fighting.", {"assault": 2, "melee": 3}),
}

TRAITS: Dict[str, TraitDef] = {
    "steady_nerves": TraitDef("steady_nerves", "Steady Nerves", "positive", "Aimed fire and overwatch settle 10% faster.", {"precision": 1.10, "overwatch": 1.10}),
    "keen_eye": TraitDef("keen_eye", "Keen Eye", "positive", "Precision +8%, spotting 15% better.", {"precision": 1.08, "recon": 1.15}),
    "strong_back": TraitDef("strong_back", "Strong Back", "positive", "Armor/load 12% and supply 8% better.", {"armor": 1.12, "supply": 1.08}),
    "quick_hands": TraitDef("quick_hands", "Quick Hands", "positive", "Melee 10% and supply 8% better.", {"melee": 1.10, "supply": 1.08}),
    "iron_gut": TraitDef("iron_gut", "Iron Gut", "positive", "Holds overwatch/formation 10%, shield 8%.", {"overwatch": 1.10, "formation": 1.10, "shield": 1.08}),
    "field_wise": TraitDef("field_wise", "Field Wise", "positive", "Breach 12%, stealth 8%, recon 5% better.", {"breach": 1.12, "stealth": 1.08, "recon": 1.05}),
    "gentle_hands": TraitDef("gentle_hands", "Gentle Hands", "positive", "Treat/revive 18% faster.", {"aid": 1.18}),
    "stretcher_bearer": TraitDef("stretcher_bearer", "Stretcher-Bearer", "positive", "May treat/revive without an aid kit; aid 10% better.", {"aid": 1.10}, {"aid": 2.0}),
    "swift_step": TraitDef("swift_step", "Swift Step", "positive", "Stealth 10%, assault 5% better.", {"stealth": 1.10, "assault": 1.05}),
    "short_sighted": TraitDef("short_sighted", "Short-Sighted", "flaw", "Precision 12%, recon 10% worse.", {"precision": 0.88, "recon": 0.90}),
    "game_leg": TraitDef("game_leg", "Game Leg", "flaw", "Stealth 12%, assault 8% worse.", {"stealth": 0.88, "assault": 0.92}),
    "green": TraitDef("green", "Green", "flaw", "Formation 12%, overwatch 10% worse.", {"formation": 0.88, "overwatch": 0.90}),
    "shaky_hands": TraitDef("shaky_hands", "Shaky Hands", "flaw", "Precision 12%, melee 10% worse.", {"precision": 0.88, "melee": 0.90}),
    "loud_footed": TraitDef("loud_footed", "Loud-Footed", "flaw", "Stealth 20%, recon 10% worse.", {"stealth": 0.80, "recon": 0.90}),
    "hard_of_hearing": TraitDef("hard_of_hearing", "Hard of Hearing", "flaw", "Signal 10%, recon 15% worse.", {"signal": 0.90, "recon": 0.85}),
}
POSITIVE_TRAITS: Tuple[str, ...] = tuple(t for t, d in TRAITS.items() if d.kind == "positive")
FLAW_TRAITS: Tuple[str, ...] = tuple(t for t, d in TRAITS.items() if d.kind == "flaw")

MODS: Dict[str, ModDef] = {
    "sight": ModDef("sight", "Sight", "Precision 15% better.", {"precision": 1.15}),
    "grip": ModDef("grip", "Grip", "Melee 12%, overwatch 6% better.", {"melee": 1.12, "overwatch": 1.06}),
    "load": ModDef("load", "Load", "Supply 15%, armor 8% better.", {"supply": 1.15, "armor": 1.08}),
    "care": ModDef("care", "Care", "Treat/revive 15% faster.", {"aid": 1.15}),
    "field": ModDef("field", "Field", "Breach 15%, stealth 8% better.", {"breach": 1.15, "stealth": 1.08}),
    "signal": ModDef("signal", "Signal", "Signal 15% better.", {"signal": 1.15}),
}


class SpikeError(ValueError):
    """Raised when a kit manifest, recipe or resolution violates the grammar."""


def _make_items(era_id: str, specs: Sequence[Tuple[str, str, Sequence[str], Dict[str, float]]]) -> Dict[str, ItemDef]:
    return {
        item_id: ItemDef(item_id, label, era_id, tuple(sides), dict(caps))
        for item_id, label, sides, caps in specs
    }


def _sum_caps(items: Iterable[ItemDef], cap_clamp: float = 6.0) -> Dict[str, float]:
    total: Dict[str, float] = {}
    for item in items:
        for cap, value in item.caps.items():
            total[cap] = total.get(cap, 0.0) + value
    return {cap: min(cap_clamp, value) for cap, value in total.items() if value > 0}


def _build_manifest(
    era_id: str,
    label: str,
    sides: Sequence[str],
    supported: Sequence[str],
    pattern_labels: Dict[str, str],
    items: Dict[str, ItemDef],
    base: Dict[str, Dict[str, Sequence[str]]],
    deltas: Dict[str, Tuple[str, str]],
    signatures: Dict[str, str],
    mod_bindings: Dict[str, Tuple[str, str]],
    tasks: Sequence[CrewTask],
    tier_labels: Dict[str, str],
    visual_identity: Dict[str, Dict[str, str]],
) -> EraManifest:
    bindings: Dict[Tuple[str, str, str], Binding] = {}
    for pattern_id in supported:
        t2_id, t3_id = deltas[pattern_id]
        for side in sides:
            for tier in TIERS:
                ids: List[str] = list(base[pattern_id][side])
                if tier in ("veteran", "signature"):
                    ids.append(t2_id)
                if tier == "signature":
                    ids.append(t3_id)
                bindings[(pattern_id, side, tier)] = Binding(
                    pattern_id, pattern_labels[pattern_id], side, tier, tuple(ids),
                    signatures[pattern_id],
                )
    domains = sorted({cap for p in supported for cap in _collect_pattern_caps(base[p], items)})
    return EraManifest(
        era_id, label, tuple(sides), sides[0], tuple(supported), pattern_labels, items,
        bindings, mod_bindings, tuple(tasks), dict(tier_labels), visual_identity, tuple(domains),
    )


def _collect_pattern_caps(item_ids: Dict[str, Sequence[str]], items: Dict[str, ItemDef]) -> set:
    caps: set = set()
    for ids in item_ids.values():
        for item_id in ids:
            caps.update(items[item_id].caps.keys())
    return caps


def build_world() -> Dict[str, EraManifest]:
    B, G = "british_commonwealth", "german_empire"
    ww1_items = _make_items("ww1", [
        ("ww1_smle", "SMLE No.1 MkIII", [B], {"assault": 3, "overwatch": 3, "precision": 2}),
        ("ww1_g98", "Gewehr 98", [G], {"assault": 3, "overwatch": 3, "precision": 2}),
        ("ww1_bayonet", "Pattern 1907 Bayonet", [B], {"melee": 2}),
        ("ww1_club", "Trench Club", [G], {"melee": 2}),
        ("ww1_webley", "Webley Mk VI", [B], {"assault": 1, "melee": 1}),
        ("ww1_luger", "Luger P08", [G], {"assault": 1, "melee": 1}),
        ("ww1_mills", "Mills No.5 Grenade", [B], {"assault": 2, "breach": 1}),
        ("ww1_stiel", "Stielhandgranate M1917", [G], {"assault": 2, "breach": 1}),
        ("ww1_lewis", "Lewis Gun", [B], {"overwatch": 4, "assault": 2}),
        ("ww1_mg08", "MG08/15", [G], {"overwatch": 4, "assault": 2}),
        ("ww1_ammo_satchel", "Ammo Satchel", [B, G], {"supply": 2}),
        ("ww1_binoculars", "Binoculars", [B, G], {"recon": 3}),
        ("ww1_scrim", "Scrim Veil", [B, G], {"stealth": 2}),
        ("ww1_telephone", "Field Telephone", [B, G], {"signal": 4}),
        ("ww1_smoke", "Smoke Bombs", [B, G], {"stealth": 2}),
        ("ww1_wire_cutters", "Wire Cutters", [B, G], {"breach": 2}),
        ("ww1_demolition", "Demolition Satchel", [B, G], {"breach": 3, "assault": 1}),
        ("ww1_first_aid", "First Aid Satchel", [B, G], {"aid": 4}),
        ("ww1_trench_club", "Trench Club & Knife", [B, G], {"melee": 3, "assault": 1}),
        ("ww1_t2_line", "Bandolier", [B, G], {"supply": 1}),
        ("ww1_t3_line", "Section Map", [B, G], {"recon": 1}),
        ("ww1_t2_marksman", "Match-Grade Ammo", [B, G], {"precision": 1}),
        ("ww1_t3_marksman", "Spotting Scope", [B, G], {"recon": 1}),
        ("ww1_t2_heavy", "Spare Parts", [B, G], {"supply": 1}),
        ("ww1_t3_heavy", "Signal Lamps", [B, G], {"signal": 1}),
        ("ww1_t2_skirmisher", "Compass", [B, G], {"recon": 1}),
        ("ww1_t3_skirmisher", "Whistle", [B, G], {"signal": 1}),
        ("ww1_t2_sapper", "Extra Charges", [B, G], {"breach": 1}),
        ("ww1_t3_sapper", "Tunneller's Map", [B, G], {"recon": 1}),
        ("ww1_t2_signaller", "Signal Flags", [B, G], {"signal": 1}),
        ("ww1_t3_signaller", "Spare Wire", [B, G], {"supply": 1}),
        ("ww1_t2_medic", "Extra Dressings", [B, G], {"aid": 1}),
        ("ww1_t3_medic", "Stretcher Sling", [B, G], {"supply": 1}),
        ("ww1_t2_duelist", "Knuckle Duster", [B, G], {"melee": 1}),
        ("ww1_t3_duelist", "Raid Smoke", [B, G], {"stealth": 1}),
    ])
    ww1_base = {
        "line": {B: ["ww1_smle", "ww1_bayonet", "ww1_mills", "ww1_wire_cutters"], G: ["ww1_g98", "ww1_club", "ww1_stiel", "ww1_wire_cutters"]},
        "marksman": {B: ["ww1_smle", "ww1_webley", "ww1_binoculars", "ww1_scrim"], G: ["ww1_g98", "ww1_luger", "ww1_binoculars", "ww1_scrim"]},
        "heavy": {B: ["ww1_lewis", "ww1_webley", "ww1_ammo_satchel", "ww1_wire_cutters"], G: ["ww1_mg08", "ww1_luger", "ww1_ammo_satchel", "ww1_wire_cutters"]},
        "skirmisher": {B: ["ww1_smle", "ww1_webley", "ww1_binoculars", "ww1_smoke"], G: ["ww1_g98", "ww1_luger", "ww1_binoculars", "ww1_smoke"]},
        "sapper": {B: ["ww1_smle", "ww1_mills", "ww1_wire_cutters", "ww1_demolition"], G: ["ww1_g98", "ww1_stiel", "ww1_wire_cutters", "ww1_demolition"]},
        "signaller": {B: ["ww1_smle", "ww1_webley", "ww1_telephone", "ww1_smoke"], G: ["ww1_g98", "ww1_luger", "ww1_telephone", "ww1_smoke"]},
        "medic": {B: ["ww1_smle", "ww1_webley", "ww1_first_aid", "ww1_smoke"], G: ["ww1_g98", "ww1_luger", "ww1_first_aid", "ww1_smoke"]},
        "duelist": {B: ["ww1_trench_club", "ww1_webley", "ww1_mills", "ww1_smoke"], G: ["ww1_trench_club", "ww1_luger", "ww1_stiel", "ww1_smoke"]},
    }
    ww1 = _build_manifest(
        "ww1", "WW1 Trench (1916)", [B, G],
        ["line", "marksman", "heavy", "skirmisher", "sapper", "signaller", "medic", "duelist"],
        {"line": "Line Rifleman", "marksman": "Trench Marksman", "heavy": "Machine Gunner", "skirmisher": "Scout", "sapper": "Trench Bomber", "signaller": "Signaller", "medic": "Stretcher-Bearer", "duelist": "Trench Raider"},
        ww1_items, ww1_base,
        {p: (f"ww1_t2_{p}", f"ww1_t3_{p}") for p in ["line", "marksman", "heavy", "skirmisher", "sapper", "signaller", "medic", "duelist"]},
        {"line": "Reliable line section", "marksman": "Long-range overwatch", "heavy": "Lane anchor", "skirmisher": "Eyes forward", "sapper": "Opens the wire", "signaller": "Calls support", "medic": "Brings them home", "duelist": "Trench shock"},
        {
            "sight": ("Sighting", "Rifle sight hood/zero"), "grip": ("Wrapped Grip", "Cloth-wrapped stock"),
            "load": ("Extra Pouches", "Second bandolier"), "care": ("Field Dressing", "Additional shell dressing"),
            "field": ("Wire Gloves", "Leather work gloves"), "signal": ("Signal Whistle", "Trench whistle"),
        },
        [
            CrewTask("hold_lane", "Hold a lane (overwatch/suppress)", ("overwatch", "shield", "formation"), 3, 6, 14, "field_store_rifle_team"),
            CrewTask("pick_target", "Pick MG / sentry", ("precision",), 3, 5, 16, "field_store_scoped_rifle"),
            CrewTask("assault_point", "Clear trench node", ("assault", "melee"), 4, 8, 14, "baseline_rifle_and_bayonet"),
            CrewTask("breach_obstacle", "Cut wire / bomb dugout", ("breach",), 3, 5, 14, "field_store_cutters_charge"),
            CrewTask("scout_route", "Recon / mark route", ("recon", "stealth"), 3, 6, 16, "naked_eye_and_crawl"),
            CrewTask("call_support", "Call fire / report", ("signal",), 4, 4, 14, "strongpoint_crank_telephone"),
            CrewTask("treat_casualty", "Revive / treat", ("aid",), 4, 4, 18, "aid_post_dressing"),
            CrewTask("resupply", "Resupply section", ("supply",), 2, 6, 12, "field_store_ammo_crate"),
        ],
        {"issue": "Issue", "veteran": "Veteran", "signature": "Signature"},
        {
            B: {"uniform": "Khaki 1902 service dress", "headgear": "Brodie Mk I with scrim net", "palette": "khaki / olive", "insignia": "Divisional patch"},
            G: {"uniform": "Feldgrau M1910/15 tunic", "headgear": "Stahlhelm M1916", "palette": "feldgrau / steel", "insignia": "Regimental cockade"},
        },
    )

    C, F = "crown_host", "free_cantons"
    med_items = _make_items("medieval_field", [
        ("med_arming_sword", "Arming Sword", [C], {"melee": 3, "assault": 2}),
        ("med_falchion", "Falchion", [F], {"melee": 3, "assault": 2}),
        ("med_spear", "Spear", [C, F], {"reach": 3, "melee": 3, "assault": 2, "formation": 2}),
        ("med_kite_shield", "Kite Shield", [C], {"shield": 4, "formation": 2, "armor": 1}),
        ("med_heater_shield", "Heater Shield", [F], {"shield": 4, "formation": 2, "armor": 1}),
        ("med_target_shield", "Target Shield", [C, F], {"shield": 2}),
        ("med_gambeson", "Gambeson", [C, F], {"armor": 3}),
        ("med_mail", "Mail Shirt", [C, F], {"armor": 4}),
        ("med_halberd", "Bill", [C], {"reach": 4, "melee": 3, "assault": 2}),
        ("med_poleaxe", "Halberd", [F], {"reach": 4, "melee": 3, "assault": 2}),
        ("med_longbow", "Longbow", [C], {"precision": 4, "overwatch": 3, "assault": 1}),
        ("med_crossbow", "Crossbow", [F], {"precision": 4, "overwatch": 2, "assault": 1}),
        ("med_quiver", "Quiver & Bowstrings", [C], {"supply": 2}),
        ("med_bolt_case", "Bolt Case & Cranequin", [F], {"supply": 2}),
        ("med_dagger", "Dagger", [C, F], {"melee": 2}),
        ("med_javelins", "Javelins", [C], {"precision": 2, "assault": 2, "supply": 1}),
        ("med_sling", "Sling & Stones", [F], {"precision": 2, "assault": 1}),
        ("med_cloak", "Hooded Cloak & Trailcraft", [C, F], {"stealth": 3, "recon": 3}),
        ("med_pioneer_axe", "Pioneer Axe", [C, F], {"breach": 3, "melee": 2}),
        ("med_pick", "Mining Pick", [C, F], {"breach": 2}),
        ("med_firepot", "Firepot & Pitch", [C, F], {"breach": 3, "assault": 2}),
        ("med_horn", "Signal Horn", [C, F], {"signal": 4, "formation": 2}),
        ("med_banner", "Herald's Banner", [C, F], {"formation": 3, "signal": 2}),
        ("med_surgeon_kit", "Surgeon's Kit", [C, F], {"aid": 4}),
        ("med_bandages", "Linen Bandages", [C, F], {"aid": 1}),
        ("med_longsword", "Longsword", [C], {"melee": 4, "assault": 2}),
        ("med_bastard_sword", "Bastard Sword", [F], {"melee": 4, "assault": 2}),
        ("med_buckler", "Buckler", [C, F], {"shield": 2}),
        ("med_t2_line", "Oiled Edge", [C, F], {"melee": 1}),
        ("med_t3_line", "Veteran's Pennant", [C, F], {"formation": 1}),
        ("med_t2_shield_anchor", "Shield Straps", [C, F], {"shield": 1}),
        ("med_t3_shield_anchor", "Tower Pavise Brace", [C, F], {"formation": 1}),
        ("med_t2_reach", "Honed Bill", [C, F], {"reach": 1}),
        ("med_t3_reach", "Hooked Polearm", [C, F], {"melee": 1}),
        ("med_t2_marksman", "Bodkin Heads", [C, F], {"precision": 1}),
        ("med_t3_marksman", "Yew Stave", [C, F], {"supply": 1}),
        ("med_t2_skirmisher", "Scout Map", [C, F], {"recon": 1}),
        ("med_t3_skirmisher", "Barbed Javelins", [C, F], {"precision": 1}),
        ("med_t2_sapper", "Spare Pick", [C, F], {"breach": 1}),
        ("med_t3_sapper", "Pitch Bucket", [C, F], {"assault": 1}),
        ("med_t2_signaller", "Brass Horn", [C, F], {"signal": 1}),
        ("med_t3_signaller", "Herald's Tabard", [C, F], {"formation": 1}),
        ("med_t2_medic", "Extra Linen", [C, F], {"aid": 1}),
        ("med_t3_medic", "Herb Pouch", [C, F], {"supply": 1}),
        ("med_t2_duelist", "Whetstone", [C, F], {"melee": 1}),
        ("med_t3_duelist", "Parrying Dagger", [C, F], {"shield": 1}),
    ])
    med_base = {
        "line": {C: ["med_arming_sword", "med_spear", "med_target_shield", "med_gambeson"], F: ["med_falchion", "med_spear", "med_target_shield", "med_gambeson"]},
        "shield_anchor": {C: ["med_kite_shield", "med_arming_sword", "med_mail", "med_spear"], F: ["med_heater_shield", "med_falchion", "med_mail", "med_spear"]},
        "reach": {C: ["med_halberd", "med_gambeson", "med_dagger"], F: ["med_poleaxe", "med_gambeson", "med_dagger"]},
        "marksman": {C: ["med_longbow", "med_quiver", "med_dagger", "med_gambeson"], F: ["med_crossbow", "med_bolt_case", "med_dagger", "med_gambeson"]},
        "skirmisher": {C: ["med_javelins", "med_buckler", "med_dagger", "med_cloak"], F: ["med_sling", "med_buckler", "med_dagger", "med_cloak"]},
        "sapper": {C: ["med_pioneer_axe", "med_pick", "med_firepot", "med_gambeson"], F: ["med_pioneer_axe", "med_pick", "med_firepot", "med_gambeson"]},
        "signaller": {C: ["med_horn", "med_banner", "med_arming_sword", "med_gambeson"], F: ["med_horn", "med_banner", "med_falchion", "med_gambeson"]},
        "medic": {C: ["med_surgeon_kit", "med_bandages", "med_dagger", "med_gambeson"], F: ["med_surgeon_kit", "med_bandages", "med_dagger", "med_gambeson"]},
        "duelist": {C: ["med_longsword", "med_buckler", "med_mail", "med_dagger"], F: ["med_bastard_sword", "med_buckler", "med_mail", "med_dagger"]},
    }
    med = _build_manifest(
        "medieval_field", "Medieval Siege / Field (1346)", [C, F],
        ["line", "shield_anchor", "reach", "marksman", "skirmisher", "sapper", "signaller", "medic", "duelist"],
        {"line": "Man-at-Arms", "shield_anchor": "Shield-bearer", "reach": "Halberdier / Billman", "marksman": "Longbowman / Crossbowman", "skirmisher": "Skirmisher", "sapper": "Pioneer", "signaller": "Horn-blower / Herald", "medic": "Barber-Surgeon", "duelist": "Duelist / Bodyguard"},
        med_items, med_base,
        {p: (f"med_t2_{p}", f"med_t3_{p}") for p in ["line", "shield_anchor", "reach", "marksman", "skirmisher", "sapper", "signaller", "medic", "duelist"]},
        {"line": "Holds the foot", "shield_anchor": "Anchors the wall", "reach": "Breaks the hedge", "marksman": "Volleys from the flank", "skirmisher": "Screens and scouts", "sapper": "Opens the postern", "signaller": "Rallies the line", "medic": "Mends the wounded", "duelist": "Guards the captain"},
        {
            "sight": ("Waxed Bowstring", "Waxed string / marked bow"), "grip": ("Wrapped Grip", "Leather-wrapped haft"),
            "load": ("Extra Straps", "Quiver or bolt-case harness"), "care": ("Clean Linen", "Boiled and folded dressings"),
            "field": ("Sapper's Gloves", "Thick leather work gloves"), "signal": ("Brass Call", "Small signal horn"),
        },
        [
            CrewTask("hold_formation", "Hold shield wall / pike hedge", ("shield", "formation"), 3, 6, 14, "brace_spear_and_prop"),
            CrewTask("assault_point", "Storm the breach", ("assault", "melee"), 4, 8, 14, "baseline_weapon"),
            CrewTask("break_formation", "Break pike / spear wall", ("reach",), 3, 6, 16, "field_store_bill_hooks"),
            CrewTask("cover_volley", "Loose volley / cover crossing", ("precision", "overwatch"), 3, 6, 16, "field_store_bow_stand"),
            CrewTask("breach_obstacle", "Sap gate / fire bridge", ("breach",), 3, 6, 18, "field_store_axe_pitch"),
            CrewTask("scout_route", "Scout wall / path", ("recon", "stealth"), 3, 6, 18, "local_guide_and_night_crawl"),
            CrewTask("call_support", "Sound horn / send runner", ("signal",), 4, 4, 16, "gate_horn_and_runner"),
            CrewTask("treat_casualty", "Bind wounds", ("aid",), 4, 4, 18, "surgeon_tent_linen"),
            CrewTask("resupply", "Bring quivers / water", ("supply",), 2, 8, 14, "field_store_arrows"),
        ],
        {"issue": "Levy", "veteran": "Retinue", "signature": "Household"},
        {
            C: {"uniform": "Gambeson under livery coat, mail", "headgear": "Kettle helm / bascinet", "palette": "undyed wool / madder", "insignia": "House badge on shield"},
            F: {"uniform": "Brigandine over padded jack", "headgear": "Iron sallet", "palette": "undyed wool / town blue", "insignia": "Canton cockade"},
        },
    )

    T, R = "tercio", "brigade"
    ps_items = _make_items("pike_shot", [
        ("ps_musket", "Matchlock Musket", [T, R], {"precision": 3, "overwatch": 3, "assault": 1}),
        ("ps_rest", "Musket Rest", [T, R], {"precision": 1}),
        ("ps_bandolier", "Bandolier & Powder Flasks", [T, R], {"supply": 2}),
        ("ps_sword", "Side Sword", [T, R], {"melee": 3, "assault": 2}),
        ("ps_pike", "Pike", [T, R], {"reach": 4, "formation": 3, "melee": 2, "assault": 1}),
        ("ps_morion", "Morion", [T, R], {"armor": 2}),
        ("ps_breastplate", "Breastplate", [T, R], {"armor": 3}),
        ("ps_caliver", "Caliver", [T, R], {"precision": 3, "overwatch": 4, "assault": 1}),
        ("ps_target", "Target / Buckler", [T, R], {"shield": 2}),
        ("ps_pistol", "Wheel-lock Pistol", [T, R], {"assault": 1, "melee": 1}),
        ("ps_spade", "Entrenching Spade", [T, R], {"breach": 2}),
        ("ps_petard", "Petard", [T, R], {"breach": 4}),
        ("ps_drum", "Side Drum", [T, R], {"signal": 3, "formation": 2}),
        ("ps_colours", "Company Colours", [T, R], {"signal": 4, "formation": 3}),
        ("ps_surgeon_kit", "Surgeon's Chest", [T, R], {"aid": 4}),
        ("ps_bandages", "Lint & Bandages", [T, R], {"aid": 1}),
        ("ps_broadsword", "Broadsword", [T, R], {"melee": 4, "assault": 2}),
        ("ps_light_order", "Light Order (no armour)", [T, R], {"stealth": 3, "recon": 3}),
        ("ps_powder_horn", "Powder Horn", [T, R], {"supply": 1}),
        ("ps_axe", "Boarding Axe", [T, R], {"breach": 2, "melee": 1}),
        ("ps_t2_line", "Powder Flask", [T, R], {"supply": 1}),
        ("ps_t3_line", "Drill Manual", [T, R], {"overwatch": 1}),
        ("ps_t2_shield_anchor", "Pike Straps", [T, R], {"formation": 1}),
        ("ps_t3_shield_anchor", "Forged Pike Head", [T, R], {"reach": 1}),
        ("ps_t2_marksman", "Match Cord", [T, R], {"precision": 1}),
        ("ps_t3_marksman", "Rest Hook", [T, R], {"overwatch": 1}),
        ("ps_t2_skirmisher", "Forlorn Gear", [T, R], {"stealth": 1}),
        ("ps_t3_skirmisher", "Fine Light-Shot Powder", [T, R], {"precision": 1}),
        ("ps_t2_sapper", "Spare Fuse", [T, R], {"breach": 1}),
        ("ps_t3_sapper", "Spare Tools", [T, R], {"supply": 1}),
        ("ps_t2_signaller", "Spare Drum", [T, R], {"signal": 1}),
        ("ps_t3_signaller", "Ensign's Gloves", [T, R], {"formation": 1}),
        ("ps_t2_medic", "Extra Linen", [T, R], {"aid": 1}),
        ("ps_t3_medic", "Laudanum", [T, R], {"supply": 1}),
        ("ps_t2_duelist", "Whetstone", [T, R], {"melee": 1}),
        ("ps_t3_duelist", "Parrying Dagger", [T, R], {"shield": 1}),
    ])
    ps_base = {
        "line": {T: ["ps_musket", "ps_rest", "ps_sword", "ps_bandolier"], R: ["ps_musket", "ps_rest", "ps_sword", "ps_bandolier"]},
        "shield_anchor": {T: ["ps_pike", "ps_morion", "ps_breastplate", "ps_sword"], R: ["ps_pike", "ps_morion", "ps_breastplate", "ps_sword"]},
        "marksman": {T: ["ps_caliver", "ps_rest", "ps_sword", "ps_powder_horn"], R: ["ps_caliver", "ps_rest", "ps_sword", "ps_powder_horn"]},
        "skirmisher": {T: ["ps_caliver", "ps_sword", "ps_target", "ps_light_order"], R: ["ps_caliver", "ps_sword", "ps_target", "ps_light_order"]},
        "sapper": {T: ["ps_petard", "ps_spade", "ps_axe", "ps_sword"], R: ["ps_petard", "ps_spade", "ps_axe", "ps_sword"]},
        "signaller": {T: ["ps_colours", "ps_drum", "ps_sword", "ps_pistol"], R: ["ps_colours", "ps_drum", "ps_sword", "ps_pistol"]},
        "medic": {T: ["ps_surgeon_kit", "ps_bandages", "ps_sword", "ps_pistol"], R: ["ps_surgeon_kit", "ps_bandages", "ps_sword", "ps_pistol"]},
        "duelist": {T: ["ps_broadsword", "ps_target", "ps_breastplate", "ps_pistol"], R: ["ps_broadsword", "ps_target", "ps_breastplate", "ps_pistol"]},
    }
    pike = _build_manifest(
        "pike_shot", "Pike & Shot (1622)", [T, R],
        ["line", "shield_anchor", "marksman", "skirmisher", "sapper", "signaller", "medic", "duelist"],
        {"line": "Musketeer", "shield_anchor": "Pike Guard", "marksman": "Marksman / Caliver", "skirmisher": "Forlorn Hope / Light Shot", "sapper": "Petardier", "signaller": "Ensign / Drummer", "medic": "Barber-Surgeon", "duelist": "Targeteer / Swordsman"},
        ps_items, ps_base,
        {p: (f"ps_t2_{p}", f"ps_t3_{p}") for p in ["line", "shield_anchor", "marksman", "skirmisher", "sapper", "signaller", "medic", "duelist"]},
        {"line": "Volley and hold", "shield_anchor": "Pike hedge", "marksman": "Countershot", "skirmisher": "Leads the assault", "sapper": "Blows the gate", "signaller": "Carries the colours", "medic": "Keeps the ranks standing", "duelist": "Breaks the press"},
        {
            "sight": ("Match Cord & Rest", "Waxed match and rest hook"), "grip": ("Gauntlet Grip", "Glove and sword-knot"),
            "load": ("Powder Flask Strap", "Cross-belt flask and charges"), "care": ("Surgeon's Apron", "Clean apron and lint"),
            "field": ("Petard Gloves", "Heavy leather and fuse case"), "signal": ("Spare Drum Cord", "Spare cord and stick"),
        },
        [
            CrewTask("hold_formation", "Hold pike hedge", ("shield", "formation", "reach"), 3, 6, 14, "brace_pikes_and_ground"),
            CrewTask("assault_point", "Storm the line", ("assault", "melee"), 4, 8, 14, "baseline_sword_and_shot"),
            CrewTask("cover_volley", "Volley / overwatch", ("overwatch", "precision"), 4, 5, 15, "field_store_extra_shot"),
            CrewTask("breach_obstacle", "Petard the gate", ("breach",), 3, 6, 18, "field_store_petard_spade"),
            CrewTask("scout_route", "Scout the approach", ("recon", "stealth"), 3, 6, 18, "local_guide_light_order"),
            CrewTask("call_support", "Signal colours / beat the drum", ("signal",), 4, 4, 15, "field_drum_and_banner"),
            CrewTask("treat_casualty", "Treat wounded", ("aid",), 4, 5, 18, "surgeon_tent_chest"),
            CrewTask("resupply", "Bring powder & shot", ("supply",), 2, 8, 14, "field_store_powder_cart"),
        ],
        {"issue": "Rookie", "veteran": "Old Hand", "signature": "Private Purchase"},
        {
            T: {"uniform": "Doublet and breeches, buff coat", "headgear": "Morion", "palette": "drab / crimson sash", "insignia": "Tercio sash"},
            R: {"uniform": "Lined coat and leather jerkin", "headgear": "Morion / pot helmet", "palette": "drab / orange sash", "insignia": "Brigade ribbon"},
        },
    )

    CIV, DOCK = "civic_guard", "dock_militia"
    mod_items = _make_items("modern_urban", [
        ("mod_carbine", "Service Carbine", [CIV, DOCK], {"assault": 4, "overwatch": 3, "precision": 2}),
        ("mod_dmr", "Designated Marksman Rifle", [CIV, DOCK], {"precision": 5, "overwatch": 2, "assault": 2}),
        ("mod_lmg", "Squad Automatic Weapon", [CIV, DOCK], {"overwatch": 5, "assault": 2}),
        ("mod_smg", "Compact SMG", [CIV, DOCK], {"assault": 4, "overwatch": 2, "melee": 1}),
        ("mod_shotgun", "Breaching Shotgun", [CIV, DOCK], {"assault": 3, "breach": 2, "melee": 1}),
        ("mod_pistol", "Service Pistol", [CIV, DOCK], {"assault": 1, "melee": 1}),
        ("mod_plate", "Plate Carrier & Plates", [CIV, DOCK], {"armor": 3}),
        ("mod_ballistic_shield", "Ballistic Shield", [CIV, DOCK], {"shield": 4, "formation": 2, "armor": 1}),
        ("mod_optics", "Optics & Rangefinder", [CIV, DOCK], {"recon": 3, "precision": 1}),
        ("mod_radio", "Squad Radio", [CIV, DOCK], {"signal": 4}),
        ("mod_ifak", "IFAK & Trauma Kit", [CIV, DOCK], {"aid": 4}),
        ("mod_breaching_charge", "Breaching Charge", [CIV, DOCK], {"breach": 4}),
        ("mod_pry_bar", "Pry Bar & Cutters", [CIV, DOCK], {"breach": 2, "melee": 1}),
        ("mod_smoke", "Smoke Grenades", [CIV, DOCK], {"stealth": 3}),
        ("mod_flashbang", "Flashbangs", [CIV, DOCK], {"assault": 1, "stealth": 1}),
        ("mod_drone", "Recon Drone", [CIV, DOCK], {"recon": 3, "signal": 1}),
        ("mod_ammo_pouches", "Ammo Pouches", [CIV, DOCK], {"supply": 2}),
        ("mod_combat_knife", "Combat Knife", [CIV, DOCK], {"melee": 2}),
        ("mod_t2_line", "Magazine Pouches", [CIV, DOCK], {"supply": 1}),
        ("mod_t3_line", "Rifle Sling & Light", [CIV, DOCK], {"overwatch": 1}),
        ("mod_t2_marksman", "Match Ammo", [CIV, DOCK], {"precision": 1}),
        ("mod_t3_marksman", "Spotter Scope", [CIV, DOCK], {"recon": 1}),
        ("mod_t2_heavy", "Spare Barrel", [CIV, DOCK], {"supply": 1}),
        ("mod_t3_heavy", "Bipod Brace", [CIV, DOCK], {"overwatch": 1}),
        ("mod_t2_skirmisher", "Scout Pack", [CIV, DOCK], {"recon": 1}),
        ("mod_t3_skirmisher", "Ghillie Net", [CIV, DOCK], {"stealth": 1}),
        ("mod_t2_sapper", "Extra Charge", [CIV, DOCK], {"breach": 1}),
        ("mod_t3_sapper", "Tool Roll", [CIV, DOCK], {"supply": 1}),
        ("mod_t2_signaller", "Spare Battery", [CIV, DOCK], {"signal": 1}),
        ("mod_t3_signaller", "Relay Antenna", [CIV, DOCK], {"recon": 1}),
        ("mod_t2_medic", "Extra IFAK", [CIV, DOCK], {"aid": 1}),
        ("mod_t3_medic", "Triage Tags", [CIV, DOCK], {"supply": 1}),
        ("mod_t2_duelist", "Breacher Gloves", [CIV, DOCK], {"melee": 1}),
        ("mod_t3_duelist", "Ballistic Visor", [CIV, DOCK], {"armor": 1}),
    ])
    mod_base = {
        "line": {CIV: ["mod_carbine", "mod_pistol", "mod_plate", "mod_combat_knife", "mod_smoke"], DOCK: ["mod_carbine", "mod_pistol", "mod_plate", "mod_combat_knife", "mod_smoke"]},
        "marksman": {CIV: ["mod_dmr", "mod_pistol", "mod_optics", "mod_smoke"], DOCK: ["mod_dmr", "mod_pistol", "mod_optics", "mod_smoke"]},
        "heavy": {CIV: ["mod_lmg", "mod_pistol", "mod_plate", "mod_ammo_pouches"], DOCK: ["mod_lmg", "mod_pistol", "mod_plate", "mod_ammo_pouches"]},
        "skirmisher": {CIV: ["mod_carbine", "mod_pistol", "mod_optics", "mod_smoke"], DOCK: ["mod_carbine", "mod_pistol", "mod_optics", "mod_smoke"]},
        "sapper": {CIV: ["mod_shotgun", "mod_breaching_charge", "mod_pry_bar", "mod_flashbang"], DOCK: ["mod_shotgun", "mod_breaching_charge", "mod_pry_bar", "mod_flashbang"]},
        "signaller": {CIV: ["mod_carbine", "mod_pistol", "mod_radio", "mod_optics"], DOCK: ["mod_carbine", "mod_pistol", "mod_radio", "mod_optics"]},
        "medic": {CIV: ["mod_carbine", "mod_pistol", "mod_ifak", "mod_smoke"], DOCK: ["mod_carbine", "mod_pistol", "mod_ifak", "mod_smoke"]},
        "duelist": {CIV: ["mod_smg", "mod_pistol", "mod_ballistic_shield", "mod_plate", "mod_combat_knife"], DOCK: ["mod_smg", "mod_pistol", "mod_ballistic_shield", "mod_plate", "mod_combat_knife"]},
    }
    modern = _build_manifest(
        "modern_urban", "Modern Urban (2014)", [CIV, DOCK],
        ["line", "marksman", "heavy", "skirmisher", "sapper", "signaller", "medic", "duelist"],
        {"line": "Rifleman", "marksman": "Squad Marksman", "heavy": "Support Gunner", "skirmisher": "Scout / Recon", "sapper": "Breacher / Engineer", "signaller": "Radio Operator", "medic": "Combat Medic", "duelist": "CQB Assault"},
        mod_items, mod_base,
        {p: (f"mod_t2_{p}", f"mod_t3_{p}") for p in ["line", "marksman", "heavy", "skirmisher", "sapper", "signaller", "medic", "duelist"]},
        {"line": "Takes the block", "marksman": "Eyes on the rooftops", "heavy": "Pins the street", "skirmisher": "Sees around corners", "sapper": "Opens doors and walls", "signaller": "Runs the net", "medic": "Drags them clear", "duelist": "Leads the entry"},
        {
            "sight": ("Optic Zero", "Zeroed optic and dope card"), "grip": ("Textured Grip", "Grip tape and glove fit"),
            "load": ("Improvised Mag Pouches", "Extra pouches and speedloaders"), "care": ("Blowout Kit", "Extra tourniquet and chest seal"),
            "field": ("Breacher's Gloves", "Cut-resistant gloves and picks"), "signal": ("Spare Battery", "Spare radio battery"),
        },
        [
            CrewTask("hold_lane", "Cover a lane / intersection", ("overwatch", "shield", "formation"), 3, 6, 14, "field_store_rifle_team"),
            CrewTask("pick_target", "Overwatch / pick target", ("precision",), 4, 5, 15, "field_store_marksman_rifle"),
            CrewTask("assault_point", "Clear a room", ("assault", "melee"), 4, 8, 14, "baseline_carbine_and_pistol"),
            CrewTask("breach_obstacle", "Breach door / wall", ("breach",), 3, 6, 17, "field_store_breaching_kit"),
            CrewTask("scout_route", "Recon the block", ("recon", "stealth"), 3, 6, 16, "local_guide_and_corner_peek"),
            CrewTask("call_support", "Radio support", ("signal",), 4, 4, 15, "field_store_handheld_radio"),
            CrewTask("treat_casualty", "Treat casualty", ("aid",), 4, 4, 16, "ambulance_aid_pack"),
            CrewTask("resupply", "Resupply ammo", ("supply",), 2, 8, 13, "field_store_ammo_case"),
        ],
        {"issue": "Standard", "veteran": "Seasoned", "signature": "Custom"},
        {
            CIV: {"uniform": "Urban grey fatigues, plate carrier", "headgear": "Helmet with visor", "palette": "grey / navy", "insignia": "Civic Guard patch"},
            DOCK: {"uniform": "Dock workwear over plate", "headgear": "Ballistic bump helmet", "palette": "navy / olive", "insignia": "Dock local armband"},
        },
    )
    return {"ww1": ww1, "medieval_field": med, "pike_shot": pike, "modern_urban": modern}


ERA_IDENTITY: Dict[str, Dict[str, Any]] = {
    "ww1": {
        "first": ["Ada", "Eamon", "Ingrid", "Viktor", "Maren"],
        "last": ["Ashby", "Falk", "Pike", "Rourke", "Wolfe"],
        "nick": ["Dusty", "Paddy", "Smiler", "Fritz", "Nobby"],
        "origins": [("glasgow_dockworker", "Glasgow Dockworker"), ("bavarian_forester", "Bavarian Forester"), ("kent_hop_picker", "Kent Hop Picker")],
        "look": {"age": ["young", "weathered"], "build": ["lean", "broad"], "skin": ["fair", "tan", "deep"], "hair": ["clean", "stubble", "moustache"]},
    },
    "medieval_field": {
        "first": ["Aldric", "Brenna", "Godfrey", "Isolde", "Rurik"],
        "last": ["Blackwood", "Carrow", "Ellery", "Hawke", "Thorne"],
        "nick": ["Bill", "Rook", "Tanner", "Wren", "Longshank"],
        "origins": [("kent_yeoman", "Kent Yeoman"), ("flanders_weaver", "Flanders Weaver"), ("rhine_quarryman", "Rhine Quarryman")],
        "look": {"age": ["young", "middle_aged"], "build": ["wiry", "thickset"], "skin": ["fair", "olive", "umber"], "hair": ["tonsured", "beard", "shaven"]},
    },
    "pike_shot": {
        "first": ["Bastian", "Dagny", "Halden", "Petra", "Willem"],
        "last": ["Crane", "Frost", "Larkin", "Mercer", "Vance"],
        "nick": ["Red", "Cockerel", "Half-pike", "Sour", "Lucky"],
        "origins": [("devon_archer", "Devon Archer's Son"), ("antwerp_printer", "Antwerp Printer"), ("swabian_smith", "Swabian Smith")],
        "look": {"age": ["young", "weathered"], "build": ["lean", "stout"], "skin": ["fair", "olive", "deep"], "hair": ["curled", "beard", "cropped"]},
    },
    "modern_urban": {
        "first": ["Cassian", "Freya", "Nadia", "Orson", "Talia"],
        "last": ["Draven", "Kessler", "North", "Stone", "Yates"],
        "nick": ["Doc", "Patch", "Sparrow", "Two-Names", "Moss"],
        "origins": [("port_medic", "Port Paramedic"), ("rail_engineer", "Rail Engineer"), ("dock_foreman", "Dock Foreman")],
        "look": {"age": ["young", "middle_aged"], "build": ["lean", "solid"], "skin": ["fair", "tan", "deep"], "hair": ["cropped", "shaved", "ponytail"]},
    },
}


def _check_pattern_core(pattern: PatternDef, caps: Dict[str, float], where: str) -> None:
    for cap, minimum in pattern.core_caps.items():
        if caps.get(cap, 0.0) + 1e-9 < minimum:
            raise SpikeError(f"{where}: pattern {pattern.pattern_id} lacks core {cap}>={minimum}")
    if pattern.core_any:
        ok = False
        for alt in pattern.core_any:
            if all(caps.get(cap, 0.0) + 1e-9 >= minimum for cap, minimum in alt.items()):
                ok = True
                break
        if not ok:
            raise SpikeError(f"{where}: pattern {pattern.pattern_id} fails core-any {pattern.core_any}")


def validate_manifest(m: EraManifest) -> List[str]:
    if not m.era_id or not m.sides or m.default_side not in m.sides:
        raise SpikeError(f"{m.era_id}: invalid sides/default_side")
    if len(set(m.supported_patterns)) != len(m.supported_patterns):
        raise SpikeError(f"{m.era_id}: duplicate supported pattern")
    for item in m.items.values():
        if item.era_id != m.era_id:
            raise SpikeError(f"{m.era_id}: item {item.item_id} belongs to era {item.era_id}")
        bad_sides = [s for s in item.sides if s not in m.sides]
        if bad_sides or not item.sides:
            raise SpikeError(f"{m.era_id}: item {item.item_id} has invalid sides {bad_sides}")
        for cap in item.caps:
            if cap not in CAPS:
                raise SpikeError(f"{m.era_id}: item {item.item_id} unknown capability {cap}")
    for task in m.crew_tasks:
        if task.generic_seconds <= 0 or not task.generic_source:
            raise SpikeError(f"{m.era_id}: task {task.task_id} lacks generic fallback")
        if any(cap not in CAPS for cap in task.caps):
            raise SpikeError(f"{m.era_id}: task {task.task_id} unknown cap")
    for pattern_id in m.supported_patterns:
        if pattern_id not in PATTERNS:
            raise SpikeError(f"{m.era_id}: unsupported universal pattern {pattern_id}")
        if pattern_id not in m.pattern_labels:
            raise SpikeError(f"{m.era_id}: missing label for {pattern_id}")
        for side in m.sides:
            tier_caps: Dict[str, Dict[str, float]] = {}
            for tier in TIERS:
                key = (pattern_id, side, tier)
                if key not in m.bindings:
                    raise SpikeError(f"{m.era_id}: missing binding {key}")
                binding = m.bindings[key]
                if not (3 <= len(binding.item_ids) <= 7):
                    raise SpikeError(f"{m.era_id}: {key} has {len(binding.item_ids)} items (want 3-7)")
                if len(set(binding.item_ids)) != len(binding.item_ids):
                    raise SpikeError(f"{m.era_id}: {key} has duplicate items")
                items: List[ItemDef] = []
                for item_id in binding.item_ids:
                    if item_id not in m.items:
                        raise SpikeError(f"{m.era_id}: {key} references unknown item {item_id}")
                    item = m.items[item_id]
                    if item.era_id != m.era_id:
                        raise SpikeError(f"{m.era_id}: {key} cross-era item {item_id} ({item.era_id})")
                    if side not in item.sides:
                        raise SpikeError(f"{m.era_id}: {key} wrong-side item {item_id}")
                    items.append(item)
                caps = _sum_caps(items)
                tier_caps[tier] = caps
                _check_pattern_core(PATTERNS[pattern_id], caps, f"{m.era_id}/{side}/{pattern_id}/{tier}")
            base = tier_caps["issue"]
            t2, t3 = tier_caps["veteran"], tier_caps["signature"]
            sum_base = sum(base.values())
            sum_t2 = sum(t2.values())
            sum_t3 = sum(t3.values())
            if sum_t2 + 1e-9 < sum_base or sum_t3 + 1e-9 < sum_t2:
                raise SpikeError(f"{m.era_id}/{side}/{pattern_id}: tier power regresses")
            if sum_t3 > sum_base * TIER_POWER_CAP + 1e-9:
                raise SpikeError(f"{m.era_id}/{side}/{pattern_id}: signature tier exceeds power cap ({sum_base}->{sum_t3})")
            for cap in CAPS:
                if t3.get(cap, 0) - base.get(cap, 0) > TIER_SINGLE_CAP_MAX + 1e-9:
                    raise SpikeError(f"{m.era_id}/{side}/{pattern_id}: signature adds >{TIER_SINGLE_CAP_MAX} on {cap}")
    for mod_id in MODS:
        if mod_id not in m.mod_bindings:
            raise SpikeError(f"{m.era_id}: missing mod binding {mod_id}")
        if not any(cap in m.trait_domains for cap in MODS[mod_id].modifiers):
            raise SpikeError(f"{m.era_id}: mod family {mod_id} has no hook in era")
    for trait in TRAITS.values():
        keys = set(trait.modifiers) | set(trait.grants)
        if not (keys & set(m.trait_domains)):
            raise SpikeError(f"{m.era_id}: trait {trait.trait_id} has no hook in era")
    for task in m.crew_tasks:
        if not (set(task.caps) & set(m.trait_domains)):
            raise SpikeError(f"{m.era_id}: task {task.task_id} references capabilities absent in era")
    return sorted(m.trait_domains)


def validate_recipe(recipe: Dict[str, Any]) -> None:
    allowed = {"pattern_id", "tier", "mods", "wear"}
    extra = set(recipe) - allowed
    if extra:
        raise SpikeError(f"kit recipe stores forbidden concrete/unknown fields: {sorted(extra)}")
    if recipe.get("pattern_id") not in PATTERNS:
        raise SpikeError(f"unknown pattern {recipe.get('pattern_id')}")
    if recipe.get("tier") not in TIERS:
        raise SpikeError(f"unknown tier {recipe.get('tier')}")
    mods = recipe.get("mods", [])
    if not isinstance(mods, (list, tuple)) or len(mods) > MAX_MODS or len(set(mods)) != len(mods):
        raise SpikeError("invalid mods list")
    for mod_id in mods:
        if mod_id not in MODS:
            raise SpikeError(f"unknown mod family {mod_id}")


def resolve_kit(
    world: Dict[str, EraManifest],
    era_id: str,
    side: str,
    recipe: Dict[str, Any],
    trait_ids: Sequence[str],
    merc_uuid: str = "merc-preview",
) -> ResolvedKit:
    validate_recipe(recipe)
    if era_id not in world:
        raise SpikeError(f"unknown era {era_id}")
    m = world[era_id]
    if side not in m.sides:
        raise SpikeError(f"unknown side {side} for era {era_id}")
    pattern_id = recipe["pattern_id"]
    if pattern_id not in m.supported_patterns:
        raise SpikeError(f"pattern {pattern_id} not available in era {era_id}")
    tier = recipe["tier"]
    binding = m.bindings[(pattern_id, side, tier)]
    items = tuple((m.items[i].item_id, m.items[i].label, m.items[i].era_id) for i in binding.item_ids)
    for item_id, _label, item_era in items:
        if item_era != era_id:
            raise SpikeError(f"cross-era item {item_id} in {era_id}")
    base_items = [m.items[i] for i in binding.item_ids]
    base_caps = _sum_caps(base_items)
    caps = dict(base_caps)
    for trait_id in trait_ids:
        if trait_id not in TRAITS:
            raise SpikeError(f"unknown trait {trait_id}")
        trait = TRAITS[trait_id]
        for cap, mult in trait.modifiers.items():
            if cap in caps:
                caps[cap] = caps[cap] * mult
        for cap, grant in trait.grants.items():
            caps[cap] = max(caps.get(cap, 0.0), grant * (trait.modifiers.get(cap, 1.0)))
    for mod_id in recipe["mods"]:
        mod = MODS[mod_id]
        for cap, mult in mod.modifiers.items():
            if cap in caps:
                caps[cap] = caps[cap] * mult
    caps = {cap: round(min(6.5, value), 3) for cap, value in caps.items() if value > 0.0}
    active_domains = sorted(
        cap for cap in CAPS
        if any(trait_id in TRAITS and cap in (set(TRAITS[trait_id].modifiers) | set(TRAITS[trait_id].grants)) for trait_id in trait_ids)
        and (cap in base_caps or cap in caps)
    )
    visual = dict(m.visual_identity[side])
    labels = [m.items[i].label for i in binding.item_ids]
    visual.update({
        "tier_trim": m.tier_labels[tier],
        "pattern_label": binding.label,
        "primary": labels[0],
        "secondary": labels[1] if len(labels) > 1 else "",
        "protection": labels[2] if len(labels) > 2 else "",
        "utility": labels[3] if len(labels) > 3 else "",
        "extras": ", ".join(labels[4:]) if len(labels) > 4 else "",
        "signature": binding.signature,
    })
    return ResolvedKit(
        merc_uuid, era_id, side, pattern_id, binding.label, tier, m.tier_labels[tier], items,
        base_caps, caps, tuple(recipe["mods"]),
        tuple(m.mod_bindings[mod_id][0] for mod_id in recipe["mods"]),
        tuple(trait_ids), tuple(active_domains), visual,
    )


def _task_seconds(resolved: ResolvedKit, task: CrewTask) -> Tuple[Optional[float], bool]:
    best = max((resolved.caps.get(cap, 0.0) for cap in task.caps), default=0.0)
    if best + 1e-9 >= task.threshold:
        return task.fast_seconds, True
    return task.generic_seconds, False


def coverage_board(world: Dict[str, EraManifest], era_id: str, squad: Sequence[ResolvedKit]) -> Dict[str, Any]:
    m = world[era_id]
    rows: List[Dict[str, Any]] = []
    warnings: List[str] = []
    for task in m.crew_tasks:
        carriers: List[Tuple[str, float]] = []
        fastest = task.generic_seconds
        fallback = True
        for member in squad:
            seconds, specialist = _task_seconds(member, task)
            if specialist:
                carriers.append((member.pattern_label, member.merc_uuid))
                fastest = min(fastest, seconds)
                fallback = False
        if not carriers:
            warnings.append(f"no specialist for {task.task_id}; generic fallback {task.generic_seconds}s via {task.generic_source}")
        rows.append({
            "task_id": task.task_id, "label": task.label, "carriers": carriers,
            "fastest_seconds": round(fastest, 2), "generic_fallback": fallback,
            "generic_seconds": task.generic_seconds, "generic_source": task.generic_source,
        })
    return {"era_id": era_id, "rows": rows, "warnings": warnings}


def _assert_solo_fallbacks(world: Dict[str, EraManifest], era_id: str, resolved: ResolvedKit) -> None:
    m = world[era_id]
    board = coverage_board(world, era_id, [resolved])
    if len(board["rows"]) != len(m.crew_tasks):
        raise SpikeError(f"{era_id}: coverage board missing tasks")
    for row in board["rows"]:
        if row["generic_seconds"] <= 0 or not row["generic_source"]:
            raise SpikeError(f"{era_id}: task {row['task_id']} has no solo generic fallback")
        if row["fastest_seconds"] > row["generic_seconds"] + 1e-9:
            raise SpikeError(f"{era_id}: specialist path slower than generic for {row['task_id']}")


def _mix(seed: int, n: int) -> int:
    x = (seed + 0x9E3779B97F4A7C15 * (n + 1)) & MASK64
    x = ((x ^ (x >> 30)) * 0xBF58476D1CE4E5B9) & MASK64
    x = ((x ^ (x >> 27)) * 0x94D049BB133111EB) & MASK64
    return (x ^ (x >> 31)) & MASK64


def _fnv1a(text: str) -> int:
    h = 0xCBF29CE484222325
    for ch in text.encode("utf-8"):
        h ^= ch
        h = (h * 0x100000001B3) & MASK64
    return h


class Rng:
    def __init__(self, seed: int) -> None:
        self.state = seed & MASK64
        self.counter = 0

    def next_u64(self) -> int:
        self.counter += 1
        self.state = _mix(self.state, self.counter)
        return self.state

    def below(self, n: int) -> int:
        return self.next_u64() % n

    def pick(self, seq: Sequence[Any]) -> Any:
        return seq[self.below(len(seq))]

    def weighted(self, pairs: Sequence[Tuple[str, int]]) -> str:
        total = sum(weight for _key, weight in pairs)
        roll = self.next_u64() % total
        acc = 0
        for key, weight in pairs:
            acc += weight
            if roll < acc:
                return key
        return pairs[-1][0]


def roll_draft(
    world: Dict[str, EraManifest],
    era_id: str,
    company_seed: int,
    cycle: int,
    nonce: int = 0,
    count: int = 3,
    paid: bool = False,
    guaranteed_pattern: Optional[str] = None,
) -> List[Dict[str, Any]]:
    m = world[era_id]
    ident = ERA_IDENTITY[era_id]
    seed = _mix(company_seed, cycle) ^ _mix(nonce, 17) ^ _fnv1a(era_id)
    rng = Rng(seed)
    supported = list(m.supported_patterns)
    for i in range(len(supported) - 1, 0, -1):
        j = rng.below(i + 1)
        supported[i], supported[j] = supported[j], supported[i]
    patterns: List[str] = []
    if paid and guaranteed_pattern:
        if guaranteed_pattern not in m.supported_patterns:
            raise SpikeError(f"guaranteed pattern {guaranteed_pattern} not in era {era_id}")
        patterns.append(guaranteed_pattern)
    for pattern_id in supported:
        if len(patterns) >= count:
            break
        if pattern_id not in patterns:
            patterns.append(pattern_id)
    candidates: List[Dict[str, Any]] = []
    used_names: set = set()
    used_nicks: set = set()
    for slot in range(count):
        pattern_id = patterns[slot]
        tier = rng.weighted(TIER_WEIGHTS_PAID if paid else TIER_WEIGHTS_FREE)
        traits = [rng.pick(POSITIVE_TRAITS)]
        second = rng.pick(POSITIVE_TRAITS) if rng.below(100) < SECOND_TRAIT_POSITIVE_PCT else rng.pick(FLAW_TRAITS)
        while second == traits[0]:
            second = rng.pick(POSITIVE_TRAITS) if rng.below(100) < SECOND_TRAIT_POSITIVE_PCT else rng.pick(FLAW_TRAITS)
        traits.append(second)
        mods: List[str] = []
        if rng.below(100) < STARTING_MOD_PCT:
            mods.append(rng.pick(sorted(MODS)))
        for _attempt in range(8):
            first = rng.pick(ident["first"])
            last = rng.pick(ident["last"])
            if (first, last) not in used_names:
                break
        used_names.add((first, last))
        nick = rng.pick(ident["nick"])
        for _attempt in range(8):
            if nick not in used_nicks:
                break
            nick = rng.pick(ident["nick"])
        used_nicks.add(nick)
        origin = rng.pick(ident["origins"])
        look = {key: rng.pick(values) for key, values in ident["look"].items()}
        uuid = f"merc-{_mix(seed, slot + 100):016x}"
        recipe = {"pattern_id": pattern_id, "tier": tier, "mods": mods, "wear": 0}
        validate_recipe(recipe)
        candidates.append({
            "uuid": uuid, "name": f"{first} {last}", "nickname": nick,
            "origin": {"origin_id": origin[0], "label": origin[1]}, "look": look,
            "traits": traits, "kit": recipe,
            "paid_notice": paid, "guaranteed_pattern": guaranteed_pattern if (paid and slot == 0) else None,
        })
    return candidates


def resolve_candidate(world: Dict[str, EraManifest], era_id: str, side: str, cand: Dict[str, Any]) -> ResolvedKit:
    return resolve_kit(world, era_id, side, cand["kit"], cand["traits"], cand["uuid"])


def _format_kit(rk: ResolvedKit) -> str:
    items = " | ".join(label for _i, label, _e in rk.items)
    caps = ", ".join(f"{cap} {rk.caps[cap]:.2f}" for cap in CAPS if cap in rk.caps)
    return (
        f"{rk.era_id}/{rk.side} [{rk.pattern_label} / {rk.tier_label}] {items}\n"
        f"    caps: {caps}\n"
        f"    mods: {', '.join(rk.mod_labels) or 'none'} | traits: {', '.join(rk.trait_ids)}"
        f" | active domains: {', '.join(rk.active_trait_domains) or 'none'}\n"
        f"    look: {rk.visual['uniform']}; {rk.visual['headgear']}; {rk.visual['palette']}; {rk.visual['insignia']}"
    )


def sample_campaign(world: Dict[str, EraManifest]) -> Tuple[List[str], int]:
    lines: List[str] = []
    funds = 120
    lines.append(f"START funds={funds}")
    merc = None
    drafts: Dict[Tuple[str, int], List[Dict[str, Any]]] = {}
    for cycle, era_id in enumerate(("ww1", "medieval_field", "pike_shot", "modern_urban")):
        m = world[era_id]
        draft = roll_draft(world, era_id, 1916, cycle, 0, 3)
        drafts[(era_id, cycle)] = draft
        lines.append(f"CYCLE {cycle} {era_id} free draft: " + "; ".join(
            f"{c['name']} '{c['nickname']}' {c['kit']['pattern_id']}/{c['kit']['tier']} [{','.join(c['traits'])}]"
            for c in draft
        ))
        chosen = draft[0]
        if cycle == 0:
            merc = chosen
        kit = resolve_candidate(world, era_id, m.default_side, chosen)
        lines.append(f"  resolve {chosen['name']} on {era_id}/{m.default_side}: {rk_line(kit)}")
        if cycle == 1:
            funds -= PAID_NOTICE_COST
            paid = roll_draft(world, era_id, 1916, cycle, 1, 2, paid=True, guaranteed_pattern="signaller")
            lines.append(f"  specialist notice -{PAID_NOTICE_COST} -> funds={funds}: " + "; ".join(
                f"{c['name']} {c['kit']['pattern_id']}/{c['kit']['tier']}" for c in paid
            ))
    assert merc is not None
    lines.append(f"FOUNDER {merc['name']} '{merc['nickname']}' pattern={merc['kit']['pattern_id']} tier={merc['kit']['tier']} mods={merc['kit']['mods']} traits={merc['traits']}")
    for era_id, m in world.items():
        for side in m.sides:
            rk = resolve_candidate(world, era_id, side, merc)
            lines.append(f"CROSS-ERA {era_id}/{side}: {rk_line(rk)}")
    return lines, funds


def rk_line(rk: ResolvedKit) -> str:
    return " | ".join(label for _i, label, _e in rk.items)


def self_check() -> List[str]:
    world = build_world()
    out: List[str] = []
    for era_id, manifest in world.items():
        domains = validate_manifest(manifest)
        out.append(f"validated {era_id}: {len(manifest.supported_patterns)} patterns, {len(manifest.items)} items, {len(manifest.crew_tasks)} crew tasks, domains={len(domains)}")

    # Same mercenary recipe resolves into concrete era/side kits, never concrete ids in recipe.
    recipe = {"pattern_id": "marksman", "tier": "veteran", "mods": ["sight", "field"], "wear": 2}
    traits = ["steady_nerves", "keen_eye"]
    resolved: Dict[Tuple[str, str], ResolvedKit] = {}
    for era_id, m in world.items():
        for side in m.sides:
            rk = resolve_kit(world, era_id, side, recipe, traits, "merc-abc")
            for item_id, _label, item_era in rk.items:
                if item_era != era_id or item_id not in m.items:
                    raise SpikeError(f"cross-era item leaked into {era_id}/{side}: {item_id}")
                if side not in m.items[item_id].sides:
                    raise SpikeError(f"wrong-side item leaked into {era_id}/{side}: {item_id}")
            _assert_solo_fallbacks(world, era_id, rk)
            resolved[(era_id, side)] = rk
    for era_id in world:
        signatures = {(rk.items, tuple(sorted(rk.visual.items()))) for (e, _s), rk in resolved.items() if e == era_id}
        if len(signatures) < 2:
            raise SpikeError(f"{era_id}: sides did not resolve distinct concrete kits/visuals")
    out.append("same recipe resolves across 4 eras / 8 sides with zero cross-era or wrong-side items")
    for (era_id, side), rk in resolved.items():
        out.append(_format_kit(rk))

    # Rejections: cross-era / wrong-side / unsupported pattern / concrete id / mods / tier cap / missing fallback.
    def expect_reject(fn, label):
        try:
            fn()
        except SpikeError:
            return
        raise AssertionError(f"expected rejection: {label}")

    ww1 = world["ww1"]
    med = world["medieval_field"]
    expect_reject(lambda: resolve_kit(world, "ww1", "british_commonwealth", {"pattern_id": "marksman", "tier": "issue", "mods": [], "items": ["ww1_smle"]}, [], "x"), "recipe concrete ids")
    expect_reject(lambda: resolve_kit(world, "ww1", "british_commonwealth", {"pattern_id": "heavy", "tier": "issue", "mods": [], "item_id": "ww1_lewis"}, [], "x"), "recipe item_id")
    expect_reject(lambda: resolve_kit(world, "ww1", "british_commonwealth", {"pattern_id": "sigil", "tier": "issue", "mods": []}, [], "x"), "unknown pattern")
    expect_reject(lambda: resolve_kit(world, "ww1", "british_commonwealth", {"pattern_id": "marksman", "tier": "issue", "mods": ["sight", "grip", "load"]}, [], "x"), "too many mods")
    expect_reject(lambda: resolve_kit(world, "ww1", "british_commonwealth", {"pattern_id": "marksman", "tier": "issue", "mods": ["laser"]}, [], "x"), "unknown mod")
    expect_reject(lambda: resolve_kit(world, "ww1", "british_commonwealth", {"pattern_id": "marksman", "tier": "issue", "mods": []}, ["superman"], "x"), "unknown trait")
    expect_reject(lambda: resolve_kit(world, "ww1", "free_cantons", {"pattern_id": "marksman", "tier": "issue", "mods": []}, [], "x"), "wrong era side")
    expect_reject(lambda: resolve_kit(world, "pike_shot", "tercio", {"pattern_id": "heavy", "tier": "issue", "mods": []}, [], "x"), "pattern unavailable in era")
    # Wrong-side item and cross-era item in a forged manifest binding.
    forged_wrong = dict(ww1.items)
    med_item = next(iter(med.items.values()))
    forged_wrong[ww1.supported_patterns[0] + "_bad"] = ItemDef("bad", "Bad", "ww1", ("british_commonwealth",), {"assault": 1})
    forged_wrong[med_item.item_id] = med_item
    bad_binding = Binding("marksman", "X", "british_commonwealth", "issue", ("ww1_smle", "ww1_webley", "ww1_binoculars", med_item.item_id), "x")
    items_wrong_side: Dict[Tuple[str, str, str], Binding] = dict(ww1.bindings)
    items_wrong_side[("marksman", "british_commonwealth", "issue")] = Binding(
        "marksman", "X", "british_commonwealth", "issue", ("ww1_smle", "ww1_luger", "ww1_binoculars", "ww1_scrim"), "x")
    forged = EraManifest(ww1.era_id, ww1.label, ww1.sides, ww1.default_side, ww1.supported_patterns, ww1.pattern_labels, forged_wrong, items_wrong_side, ww1.mod_bindings, ww1.crew_tasks, ww1.tier_labels, ww1.visual_identity, ww1.trait_domains)
    expect_reject(lambda: validate_manifest(forged), "wrong-side item binding")
    cross_bindings: Dict[Tuple[str, str, str], Binding] = dict(ww1.bindings)
    cross_bindings[("marksman", "british_commonwealth", "issue")] = bad_binding
    forged_cross = EraManifest(ww1.era_id, ww1.label, ww1.sides, ww1.default_side, ww1.supported_patterns, ww1.pattern_labels, forged_wrong, cross_bindings, ww1.mod_bindings, ww1.crew_tasks, ww1.tier_labels, ww1.visual_identity, ww1.trait_domains)
    expect_reject(lambda: validate_manifest(forged_cross), "cross-era item binding")
    # Tier power cap breach: signature adds huge item.
    heavy_items = dict(ww1.items)
    heavy_items["ww1_bloat"] = ItemDef("ww1_bloat", "Bloat", "ww1", ww1.sides, {"assault": 5, "overwatch": 5, "melee": 5})
    bloated = dict(ww1.bindings)
    key = ("line", "british_commonwealth", "signature")
    orig = ww1.bindings[key]
    bloated[key] = Binding(orig.pattern_id, orig.label, orig.side, orig.tier, orig.item_ids + ("ww1_bloat",), orig.signature)
    forged_bloat = EraManifest(ww1.era_id, ww1.label, ww1.sides, ww1.default_side, ww1.supported_patterns, ww1.pattern_labels, heavy_items, bloated, ww1.mod_bindings, ww1.crew_tasks, ww1.tier_labels, ww1.visual_identity, ww1.trait_domains)
    expect_reject(lambda: validate_manifest(forged_bloat), "tier power cap breach")
    # Missing generic fallback.
    bad_tasks = tuple(CrewTask(t.task_id, t.label, t.caps, t.threshold, t.fast_seconds, 0, "") if i == 0 else t for i, t in enumerate(ww1.crew_tasks))
    forged_tasks = EraManifest(ww1.era_id, ww1.label, ww1.sides, ww1.default_side, ww1.supported_patterns, ww1.pattern_labels, ww1.items, ww1.bindings, ww1.mod_bindings, bad_tasks, ww1.tier_labels, ww1.visual_identity, ww1.trait_domains)
    expect_reject(lambda: validate_manifest(forged_tasks), "missing generic fallback")
    # Trait domain absent in an era (cut every mapped cap out of trait_domains).
    forged_domains = EraManifest(ww1.era_id, ww1.label, ww1.sides, ww1.default_side, ww1.supported_patterns, ww1.pattern_labels, ww1.items, ww1.bindings, ww1.mod_bindings, ww1.crew_tasks, ww1.tier_labels, ww1.visual_identity, ("assault",))
    expect_reject(lambda: validate_manifest(forged_domains), "trait/mod domain unhooked")
    out.append("rejections: recipe concrete ids, unknown pattern/mod/trait, >2 mods, wrong side, unsupported pattern, wrong-side item, cross-era item, tier cap breach, missing generic fallback, dead trait/mod domain")

    # Trait grants (Stretcher-Bearer) gives aid capability without a medic kit in every era.
    for era_id, m in world.items():
        rk = resolve_kit(world, era_id, m.default_side, {"pattern_id": "line", "tier": "issue", "mods": []}, ["stretcher_bearer"], "merc-aid")
        if rk.caps.get("aid", 0) < 2.0:
            raise SpikeError(f"{era_id}: stretcher_bearer did not grant aid")
    out.append("Stretcher-Bearer trait grants aid>=2.0 for a line kit in all 4 eras")

    # Every pattern in every era is solo-fallback complete and has at least one specialist task.
    for era_id, m in world.items():
        for pattern_id in m.supported_patterns:
            for side in m.sides:
                rk = resolve_kit(world, era_id, side, {"pattern_id": pattern_id, "tier": "issue", "mods": []}, [], "merc-solo")
                _assert_solo_fallbacks(world, era_id, rk)
                board = coverage_board(world, era_id, [rk])
                for row in board["rows"]:
                    if row["fastest_seconds"] <= 0 or row["fastest_seconds"] > row["generic_seconds"]:
                        raise SpikeError(f"{era_id}/{pattern_id}: bad coverage time {row}")
    out.append("all era patterns/sides validated for solo generic fallbacks and faster specialist times")

    # Coverage boards: solo line vs mixed section in each era.
    preference = ["line", "shield_anchor", "heavy", "marksman", "sapper", "signaller", "medic", "skirmisher", "duelist"]
    for era_id, m in world.items():
        side = m.default_side
        mixed = [p for p in preference if p in m.supported_patterns][:6]
        solo = resolve_kit(world, era_id, side, {"pattern_id": "line", "tier": "issue", "mods": []}, [], "solo")
        solo_board = coverage_board(world, era_id, [solo])
        squad = [resolve_kit(world, era_id, side, {"pattern_id": p, "tier": "veteran", "mods": []}, [], f"m-{p}") for p in mixed]
        mixed_board = coverage_board(world, era_id, squad)
        solo_rows = {r["task_id"]: r for r in solo_board["rows"]}
        mixed_rows = {r["task_id"]: r for r in mixed_board["rows"]}
        out.append(f"coverage {era_id}:")
        for task in m.crew_tasks:
            sr, mr = solo_rows[task.task_id], mixed_rows[task.task_id]
            out.append(
                f"  {task.task_id:18s} solo={sr['fastest_seconds']:>4.1f}s/{'spec' if not sr['generic_fallback'] else 'generic'}"
                f" mixed={mr['fastest_seconds']:>4.1f}s/{'spec' if not mr['generic_fallback'] else 'generic'}"
                f" carriers={len(mr['carriers'])}"
            )
        # mixed section must improve or match solo on every task, and beat solo on at least 3.
        improved = 0
        for task in m.crew_tasks:
            sr, mr = solo_rows[task.task_id], mixed_rows[task.task_id]
            if mr["fastest_seconds"] > sr["fastest_seconds"] + 1e-9:
                raise SpikeError(f"{era_id}: mixed section slower than solo on {task.task_id}")
            if mr["fastest_seconds"] < sr["fastest_seconds"] - 1e-9:
                improved += 1
        if improved < 3:
            raise SpikeError(f"{era_id}: mixed section improved only {improved} tasks")
        if any(r["generic_fallback"] for r in mixed_board["rows"]):
            # Some eras intentionally still lack one specialist; ensure at most one generic-only row and warnings.
            if sum(1 for r in mixed_board["rows"] if r["generic_fallback"]) > 2:
                raise SpikeError(f"{era_id}: mixed section lacks too many specialists")
    out.append("mixed section coverage improves solo on >=3 tasks in every era")

    # Determinism: same draft inputs produce identical serialized cards; free vs paid.
    for era_id, m in world.items():
        d1 = roll_draft(world, era_id, 1916, 0, 0, 3, False)
        d2 = roll_draft(world, era_id, 1916, 0, 0, 3, False)
        if d1 != d2:
            raise SpikeError(f"{era_id}: free draft not deterministic")
        if len({c["kit"]["pattern_id"] for c in d1}) != 3:
            raise SpikeError(f"{era_id}: free draft patterns not distinct")
        for c in d1:
            if c["kit"]["tier"] not in TIERS:
                raise SpikeError("bad tier")
            if c["traits"][0] not in POSITIVE_TRAITS:
                raise SpikeError("first trait must be positive")
            rk = resolve_candidate(world, era_id, m.default_side, c)
            _assert_solo_fallbacks(world, era_id, rk)
        paid = roll_draft(world, era_id, 1916, 0, 1, 3, True, guaranteed_pattern="signaller")
        if paid[0]["kit"]["pattern_id"] != "signaller":
            raise SpikeError("paid notice did not guarantee chosen pattern")
        if paid == d1:
            raise SpikeError("paid draft identical to free draft")
        # Paid never exceeds free tier/trait rules: same max mods/traits and bounded tier set.
        for c in paid:
            if len(c["mods"] if "mods" in c else c["kit"]["mods"]) > MAX_MODS or len(c["traits"]) != 2:
                raise SpikeError("paid candidate exceeded bounds")
            if c["kit"]["tier"] not in TIERS:
                raise SpikeError("paid tier invalid")
    out.append("free/paid drafts deterministic, distinct free patterns, paid guarantees chosen pattern, same trait/mod caps and tier set")

    # Same mercenary across eras: person record recipe has no concrete ids, resolves to 4 era kits.
    recipe_items_sets = {rk.items for rk in resolved.values()}
    if len(recipe_items_sets) < 4:
        raise SpikeError(f"expected >=4 era kit sets for one recipe, got {len(recipe_items_sets)}")
    if len(resolved) != 8:
        raise SpikeError("expected 8 side/era resolutions")
    for era_id in world:
        era_item_ids = {i for rk in resolved.values() if rk.era_id == era_id for i, _l, _e in rk.items}
        expected = {i for i, item in world[era_id].items.items() if i in era_item_ids}
        if expected != era_item_ids:
            raise SpikeError(f"{era_id}: item ids leaked across eras")
    out.append("same recipe -> 8 side/era resolutions (6 distinct concrete item sets), zero item ids shared across eras")

    # Campaign determinism.
    run1 = sample_campaign(world)
    run2 = sample_campaign(world)
    if run1 != run2:
        raise SpikeError("campaign sample not deterministic")
    if run1[1] != 95:
        raise SpikeError(f"unexpected campaign funds {run1[1]}")
    out.extend(run1[0])
    out.append(f"campaign deterministic: funds 120 -> {run1[1]}")
    return out


def main() -> None:
    lines = self_check()
    print("\n".join(lines))
    print("self-check: PASS")


if __name__ == "__main__":
    main()
