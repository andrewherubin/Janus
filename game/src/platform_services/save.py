"""Local save system — atomic writes, backups and recovery (local files only).

Schema v3 is the WW1 hard-reset profile schema (fresh British/German Somme
profile, era_pref ww1). Existing v2 profiles and their backups are cleared on
first activation instead of migrating WW2 progress.
"""

from __future__ import annotations

import hashlib
import json
import os
import shutil
import uuid
from datetime import datetime
from pathlib import Path
from typing import Any, Dict, List, Mapping, Optional, Sequence

DEFAULT_SAVE_DIR = Path(
    os.environ.get("JANUS_SAVE_DIR", str(Path.home() / ".janus"))
)
BACKUP_SUFFIX = ".bak"
BACKUP_PATTERNS = ("save.bak.*", "save.json.bak.*")
SCHEMA_VERSION = 3
ACTIVE_ERA = "ww1"


class SaveError(Exception):
    """Base class for save-system errors."""


class CorruptedSaveError(SaveError):
    """Save file contains invalid JSON."""


class SchemaMismatchError(SaveError):
    """Save data failed basic schema validation."""


def _resolve_dir(save_dir: Optional[Path] = None) -> Path:
    directory = Path(save_dir) if save_dir is not None else DEFAULT_SAVE_DIR
    directory.mkdir(parents=True, exist_ok=True)
    return directory


def _save_file(save_dir: Optional[Path] = None) -> Path:
    return _resolve_dir(save_dir) / "save.json"


def _journal_file(save_dir: Optional[Path] = None) -> Path:
    return _resolve_dir(save_dir) / "journal.json"


def default_profile() -> Dict[str, Any]:
    return {
        "version": SCHEMA_VERSION,
        "profile": {
            "id": str(uuid.uuid4()),
            "version": SCHEMA_VERSION,
            "era_pref": ACTIVE_ERA,
            "roster": [],
            "player_xp": 0,
            "player_level": 1,
        },
        "deployment_journal": {"entries": []},
        "settings": {"difficulty": "normal", "sound_enabled": True},
    }


def validate_profile(data: Any) -> bool:
    """Check v3 profile shape and required fields."""
    if not isinstance(data, dict):
        return False
    for field in ("version", "profile", "deployment_journal", "settings"):
        if field not in data:
            return False
    version = data.get("version")
    if isinstance(version, bool) or not isinstance(version, int) or version != SCHEMA_VERSION:
        return False
    profile = data.get("profile")
    if not isinstance(profile, dict):
        return False
    profile_version = profile.get("version")
    if (
        isinstance(profile_version, bool)
        or not isinstance(profile_version, int)
        or profile_version != SCHEMA_VERSION
    ):
        return False
    if profile.get("era_pref") != ACTIVE_ERA:
        return False
    if not isinstance(profile.get("roster"), list):
        return False
    player_xp = profile.get("player_xp")
    if isinstance(player_xp, bool) or not isinstance(player_xp, int) or player_xp < 0:
        return False
    player_level = profile.get("player_level")
    if isinstance(player_level, bool) or not isinstance(player_level, int) or player_level < 1:
        return False
    if not isinstance(data.get("deployment_journal"), dict):
        return False
    if not isinstance(data.get("settings"), dict):
        return False
    return True


def _legacy_version(data: Any) -> Optional[int]:
    if not isinstance(data, dict):
        return None
    raw_version = data.get("version")
    profile = data.get("profile")
    candidates: List[int] = []
    if isinstance(raw_version, int) and not isinstance(raw_version, bool):
        candidates.append(raw_version)
    if isinstance(profile, dict):
        profile_version = profile.get("version")
        if isinstance(profile_version, int) and not isinstance(profile_version, bool):
            candidates.append(profile_version)
    if not candidates:
        return None
    return min(candidates)


def _is_legacy_profile(data: Any) -> bool:
    version = _legacy_version(data)
    return version is not None and version < SCHEMA_VERSION


def _clear_legacy_state(save_dir: Optional[Path]) -> None:
    directory = _resolve_dir(save_dir)
    for name in ("save.json", "save.tmp", "save.json.tmp", "journal.json", "journal.tmp"):
        path = directory / name
        if path.exists():
            path.unlink()
    for pattern in BACKUP_PATTERNS:
        for backup in directory.glob(pattern):
            try:
                backup.unlink()
            except OSError:
                continue


def _hard_reset_legacy_profile(save_dir: Optional[Path]) -> Dict[str, Any]:
    _clear_legacy_state(save_dir)
    fresh = default_profile()
    save_profile(fresh, save_dir)
    return fresh


def _canonical(data: Any) -> str:
    return json.dumps(data, sort_keys=True, separators=(",", ":"))


def checksum(data: Any) -> str:
    return hashlib.sha256(_canonical(data).encode("utf-8")).hexdigest()


def get_profile(save_dir: Optional[Path] = None) -> Dict[str, Any]:
    """Load profile; create a default one if no save exists.

    Legacy v2 saves trigger the Gate 0 hard reset: v2 profile progress, its
    backups and the deployment journal are cleared and a fresh v3 profile is
    written. Settings reset to v3 defaults with the fresh profile.
    """
    path = _save_file(save_dir)
    if not path.exists():
        return default_profile()
    try:
        with path.open("r", encoding="utf-8") as handle:
            data = json.load(handle)
    except json.JSONDecodeError as exc:
        raise CorruptedSaveError(f"Corrupted save file: {exc}") from exc
    if _is_legacy_profile(data):
        return _hard_reset_legacy_profile(save_dir)
    if not validate_profile(data):
        raise SchemaMismatchError("Save file failed schema validation")
    return data


def save_profile(profile: Dict[str, Any], save_dir: Optional[Path] = None) -> None:
    """Atomically write profile, rotating a timestamped backup when it changes."""
    if not validate_profile(profile):
        raise SchemaMismatchError("Profile failed schema validation")
    path = _save_file(save_dir)
    temp_path = path.with_suffix(".tmp")
    legacy_existing = False
    if path.exists():
        try:
            with path.open("r", encoding="utf-8") as handle:
                old_data = json.load(handle)
        except Exception:
            old_data = None
        if _is_legacy_profile(old_data):
            legacy_existing = True
            _clear_legacy_state(save_dir)
            path.parent.mkdir(parents=True, exist_ok=True)
    try:
        with temp_path.open("w", encoding="utf-8") as handle:
            json.dump(profile, handle, sort_keys=True, indent=2)
        if path.exists() and not legacy_existing:
            try:
                old_data = json.loads(path.read_text(encoding="utf-8"))
                old_checksum = checksum(old_data)
            except Exception:
                old_checksum = None
            if old_checksum != checksum(profile):
                stamp = datetime.now().strftime("%Y%m%d%H%M%S%f")
                backup = path.with_name(f"save{BACKUP_SUFFIX}.{stamp}")
                shutil.copy2(path, backup)
        os.replace(temp_path, path)
    except Exception as exc:
        if temp_path.exists():
            temp_path.unlink()
        if isinstance(exc, SaveError):
            raise
        raise SaveError(f"Failed to save profile: {exc}") from exc


def get_deployment_journal(save_dir: Optional[Path] = None) -> List[Dict[str, Any]]:
    path = _journal_file(save_dir)
    if not path.exists():
        return []
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        return data if isinstance(data, list) else []
    except json.JSONDecodeError:
        return []


def save_deployment_journal(entries: List[Dict[str, Any]], save_dir: Optional[Path] = None) -> None:
    directory = _resolve_dir(save_dir)
    path = _journal_file(save_dir)
    temp_path = directory / "journal.tmp"
    with temp_path.open("w", encoding="utf-8") as handle:
        json.dump(entries, handle, indent=2, sort_keys=True)
    os.replace(temp_path, path)


def recover_from_backup(save_dir: Optional[Path] = None) -> Optional[Dict[str, Any]]:
    """Return the newest valid v3 backup, or None if recovery is not possible."""
    directory = _resolve_dir(save_dir)
    backups: List[Path] = []
    for pattern in BACKUP_PATTERNS:
        backups.extend(directory.glob(pattern))
    backups.sort(reverse=True)
    for backup in backups:
        try:
            data = json.loads(backup.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError):
            continue
        if validate_profile(data):
            return data
    return None


# ---------------------------------------------------------------------------
# Clean v4 company save schema (janus-company-v1). Additive until Phase 2
# switches the active GameState/SaveService path from v3 to v4.
# ---------------------------------------------------------------------------

COMPANY_SCHEMA_VERSION = 4
COMPANY_SCHEMA = "janus-company-v1"
COMPANY_ACTIVE_ERA = "ww1"
COMPANY_TOP_FIELDS = ("version", "schema", "active_era_id", "company", "eras")
COMPANY_FIELDS = (
    "id",
    "seed",
    "ledger",
    "cycle",
    "contracts_settled",
    "fees_earned",
    "pension_total_paid",
    "roster",
    "intake",
    "notice",
    "hall_of_fame",
    "veterans",
    "memorial",
    "legacy",
    "journal",
    "discovery",
    "settings",
    "onboarding",
)
COMPANY_ERA_FIELDS = (
    "completions",
    "discovery",
    "unlocks",
    "onboarding_seen",
    "contracts_completed",
)
COMPANY_PERSON_FIELDS = (
    "uuid",
    "name",
    "nickname",
    "origin",
    "look",
    "recruit_tier",
    "traits",
    "kit",
    "wounded",
    "deeds",
    "scars",
    "record",
)
COMPANY_KIT_FIELDS = ("pattern_id", "tier", "mods", "wear")
COMPANY_ORIGIN_FIELDS = ("era_id", "origin_id", "label", "background")
COMPANY_LOOK_FIELDS = ("skin_tone", "age", "build", "facial_hair")
COMPANY_LOOK_OPTIONAL_FIELDS = ("accessory", "face_seed")
COMPANY_DEED_FIELDS = ("deed_id", "contract_id", "mission_id", "era_id", "side", "hard")
COMPANY_SCAR_FIELDS = ("mission_id", "contract_id", "label", "era_id", "side")
COMPANY_RECORD_INT_FIELDS = (
    "contracts",
    "hard_contracts",
    "extracted",
    "hard_extracted",
    "downed",
    "optional_objectives",
)
COMPANY_RECORD_LAST_FIELDS = (
    "last_contract_id",
    "last_mission_id",
    "last_era_id",
    "last_side",
)
COMPANY_RECORD_FIELDS = COMPANY_RECORD_INT_FIELDS + COMPANY_RECORD_LAST_FIELDS
COMPANY_SNAPSHOT_FIELDS = (
    "retired_era_id",
    "retired_side",
    "retired_cycle",
    "mode",
    "pension_paid",
    "legend_tier_at_retirement",
    "contracts_served",
)
COMPANY_HALL_FIELDS = COMPANY_SNAPSHOT_FIELDS + ("hall_id", "keepsake")
COMPANY_MEMORIAL_FIELDS = (
    "killed_contract_id",
    "killed_mission_id",
    "killed_era_id",
    "killed_side",
    "killed_hard",
    "contracts_served",
    "legend_elect",
    "legend_tier_at_death",
    "kit_lost",
    "killed_cycle",
)
COMPANY_RECRUIT_TIERS = ("founder", "volunteer", "contractor", "specialist", "renowned")
COMPANY_KIT_TIERS = ("issue", "veteran", "signature")
COMPANY_MOD_FAMILIES = ("sight", "grip", "load", "care", "field", "signal")
COMPANY_PATTERNS = (
    "line",
    "marksman",
    "heavy",
    "skirmisher",
    "sapper",
    "signaller",
    "medic",
    "shield_anchor",
    "reach",
    "duelist",
)
COMPANY_TRAIT_IDS = (
    "steady_nerves",
    "keen_eye",
    "strong_back",
    "quick_hands",
    "iron_gut",
    "field_wise",
    "gentle_hands",
    "stretcher_bearer",
    "swift_step",
    "short_sighted",
    "hard_of_hearing",
    "game_leg",
    "by_the_book",
    "green",
    "shaky_hands",
    "loud_footed",
)
COMPANY_LEGACY_FORBIDDEN_KEYS = frozenset(
    {
        "rarity",
        "level",
        "xp",
        "specializations",
        "unlocked_specializations",
        "class_type",
        "role",
        "player_xp",
        "player_level",
        "equipment",
        "locker",
        "storage",
        "shop",
        "callsign",
        "max_health",
        "health",
        "bleed_timer",
        "state",
        "class_capacity",
        "item_id",
        "item_ids",
        "items",
        "slot",
        "slots",
        "primary",
        "sidearm",
        "gear",
        "era_pref",
        "deployment_journal",
        "difficulty_hidden",
        "reward_hidden",
        "reward_multiplier",
    }
)
COMPANY_LEGACY_FIXTURE_IDS = (
    "oak_cabinet",
    "regimental_silver",
    "trench_map_table",
)
COMPANY_PATRON_TIERS = (
    (250, "Grand Benefactor"),
    (100, "Benefactor"),
    (50, "Patron"),
    (25, "Well-Wisher"),
)
COMPANY_KEEPSAKES = (
    "engraved_pocket_watch",
    "silk_section_scarf",
    "regimental_cufflinks",
    "brass_trench_lighter",
)


class CompanySchemaError(SchemaMismatchError):
    """Company v4 save failed strict janus-company-v1 validation."""


def _company_fail(message: str) -> None:
    raise CompanySchemaError(message)


def _company_require_mapping(value: Any, label: str) -> Dict[str, Any]:
    if not isinstance(value, dict):
        _company_fail(f"{label} must be an object")
    return value


def _company_require_exact_keys(
    mapping: Dict[str, Any],
    allowed: Sequence[str],
    label: str,
    required: Optional[Sequence[str]] = None,
) -> None:
    keys = set(mapping.keys())
    allowed_set = set(allowed)
    unknown = sorted(str(key) for key in keys - allowed_set)
    if unknown:
        _company_fail(f"{label} contains unknown field(s): {', '.join(unknown)}")
    required_set = set(allowed if required is None else required)
    missing = sorted(required_set - keys)
    if missing:
        _company_fail(f"{label} missing field(s): {', '.join(missing)}")


def _company_require_str(mapping: Dict[str, Any], key: str, label: str) -> str:
    value = mapping.get(key)
    if not isinstance(value, str) or not value.strip():
        _company_fail(f"{label}.{key} must be a non-empty string")
    return value


def _company_require_int(mapping: Dict[str, Any], key: str, label: str, minimum: int = 0) -> int:
    value = mapping.get(key)
    if isinstance(value, bool) or not isinstance(value, int) or value < minimum:
        _company_fail(f"{label}.{key} must be an integer >= {minimum}")
    return value


def _company_require_bool(mapping: Dict[str, Any], key: str, label: str) -> bool:
    value = mapping.get(key)
    if not isinstance(value, bool):
        _company_fail(f"{label}.{key} must be a boolean")
    return value


def _company_check_forbidden_keys(value: Any, path: str = "$") -> None:
    if isinstance(value, dict):
        for key, item in value.items():
            if str(key) in COMPANY_LEGACY_FORBIDDEN_KEYS:
                _company_fail(f"{path}.{key}: legacy field is forbidden in v4 save")
            _company_check_forbidden_keys(item, f"{path}.{key}")
    elif isinstance(value, list):
        for index, item in enumerate(value):
            _company_check_forbidden_keys(item, f"{path}[{index}]")


def _validate_company_record(record: Any, label: str) -> None:
    mapping = _company_require_mapping(record, label)
    _company_require_exact_keys(mapping, COMPANY_RECORD_FIELDS, label, required=())
    values = {
        key: _company_require_int(mapping, key, label)
        for key in COMPANY_RECORD_INT_FIELDS
        if key in mapping
    }
    for key in COMPANY_RECORD_INT_FIELDS:
        values.setdefault(key, 0)
    for key in COMPANY_RECORD_LAST_FIELDS:
        if key in mapping and mapping[key] is not None and (
            not isinstance(mapping[key], str) or not mapping[key].strip()
        ):
            _company_fail(f"{label}.{key} must be a non-empty string or null")


def _validate_company_kit(kit: Any, label: str) -> None:
    mapping = _company_require_mapping(kit, label)
    _company_require_exact_keys(mapping, COMPANY_KIT_FIELDS, label)
    pattern_id = _company_require_str(mapping, "pattern_id", label)
    if pattern_id not in COMPANY_PATTERNS:
        _company_fail(f"{label}.pattern_id {pattern_id!r} is unknown")
    tier = _company_require_str(mapping, "tier", label)
    if tier not in COMPANY_KIT_TIERS:
        _company_fail(f"{label}.tier {tier!r} is unknown")
    mods = mapping.get("mods")
    if not isinstance(mods, list) or len(mods) > 2:
        _company_fail(f"{label}.mods must be a list of at most 2 mod families")
    seen: set[str] = set()
    for mod in mods:
        if not isinstance(mod, str) or mod not in COMPANY_MOD_FAMILIES:
            _company_fail(f"{label}.mods contains unknown mod family {mod!r}")
        if mod in seen:
            _company_fail(f"{label}.mods contains duplicate mod family {mod!r}")
        seen.add(mod)
    _company_require_int(mapping, "wear", label)


def _validate_company_person(
    person: Any,
    label: str,
    *,
    extras: Sequence[str] = (),
) -> None:
    mapping = _company_require_mapping(person, label)
    _company_require_exact_keys(
        mapping,
        COMPANY_PERSON_FIELDS + tuple(extras),
        label,
    )
    uuid_value = _company_require_str(mapping, "uuid", label)
    if (
        len(uuid_value) != 21
        or not uuid_value.startswith("merc-")
        or any(char not in "0123456789abcdef" for char in uuid_value[5:])
    ):
        _company_fail(f"{label}.uuid must look like merc-<16 hex>")
    _company_require_str(mapping, "name", label)
    _company_require_str(mapping, "nickname", label)
    origin = _company_require_mapping(mapping.get("origin"), f"{label}.origin")
    _company_require_exact_keys(origin, COMPANY_ORIGIN_FIELDS, f"{label}.origin")
    for key in COMPANY_ORIGIN_FIELDS:
        _company_require_str(origin, key, f"{label}.origin")
    look = _company_require_mapping(mapping.get("look"), f"{label}.look")
    _company_require_exact_keys(
        look,
        COMPANY_LOOK_FIELDS + COMPANY_LOOK_OPTIONAL_FIELDS,
        f"{label}.look",
        required=COMPANY_LOOK_FIELDS,
    )
    for key in COMPANY_LOOK_FIELDS:
        _company_require_str(look, key, f"{label}.look")
    if "accessory" in look:
        _company_require_str(look, "accessory", f"{label}.look")
    if "face_seed" in look:
        _company_require_int(look, "face_seed", f"{label}.look")
    tier = _company_require_str(mapping, "recruit_tier", label)
    if tier not in COMPANY_RECRUIT_TIERS:
        _company_fail(f"{label}.recruit_tier {tier!r} is unknown")
    traits = mapping.get("traits")
    if not isinstance(traits, list) or not (2 <= len(traits) <= 3):
        _company_fail(f"{label}.traits must contain 2-3 trait ids")
    seen_traits: set[str] = set()
    positives = 0
    for trait_id in traits:
        if not isinstance(trait_id, str) or trait_id not in COMPANY_TRAIT_IDS:
            _company_fail(f"{label}.traits contains unknown trait {trait_id!r}")
        if trait_id in seen_traits:
            _company_fail(f"{label}.traits contains duplicate trait {trait_id!r}")
        seen_traits.add(trait_id)
        if trait_id in COMPANY_TRAIT_IDS[:9]:
            positives += 1
    if positives > 2:
        _company_fail(f"{label}.traits may contain at most 2 positive traits")
    _validate_company_kit(mapping.get("kit"), f"{label}.kit")
    _company_require_bool(mapping, "wounded", label)
    deeds = mapping.get("deeds")
    if not isinstance(deeds, list):
        _company_fail(f"{label}.deeds must be a list")
    for index, deed in enumerate(deeds):
        deed_map = _company_require_mapping(deed, f"{label}.deeds[{index}]")
        _company_require_exact_keys(deed_map, COMPANY_DEED_FIELDS, f"{label}.deeds[{index}]")
        for key in ("deed_id", "contract_id", "mission_id", "era_id", "side"):
            _company_require_str(deed_map, key, f"{label}.deeds[{index}]")
        _company_require_bool(deed_map, "hard", f"{label}.deeds[{index}]")
    scars = mapping.get("scars")
    if not isinstance(scars, list):
        _company_fail(f"{label}.scars must be a list")
    for index, scar in enumerate(scars):
        scar_map = _company_require_mapping(scar, f"{label}.scars[{index}]")
        _company_require_exact_keys(scar_map, COMPANY_SCAR_FIELDS, f"{label}.scars[{index}]")
        for key in COMPANY_SCAR_FIELDS:
            _company_require_str(scar_map, key, f"{label}.scars[{index}]")
    _validate_company_record(mapping.get("record"), f"{label}.record")
    for extra in extras:
        if extra not in mapping:
            _company_fail(f"{label} missing snapshot field {extra!r}")


def _validate_company_snapshot(
    record: Any,
    label: str,
    extras: Sequence[str],
    *,
    require_all_extras: Sequence[str] = (),
) -> None:
    mapping = _company_require_mapping(record, label)
    _company_require_exact_keys(
        mapping,
        COMPANY_PERSON_FIELDS + tuple(extras),
        label,
    )
    # Reuse the person validator on the shared core keys only.
    person_view = {key: mapping[key] for key in COMPANY_PERSON_FIELDS}
    _validate_company_person(person_view, label)
    for key in extras:
        if key in require_all_extras or key in mapping:
            if key not in mapping:
                _company_fail(f"{label} missing snapshot field {key!r}")
            if key in ("retired_cycle", "pension_paid", "contracts_served", "killed_cycle"):
                _company_require_int(mapping, key, label)
            elif key in ("retired_era_id", "retired_side", "mode", "legend_tier_at_retirement",
                         "hall_id", "keepsake", "killed_contract_id", "killed_mission_id",
                         "killed_era_id", "killed_side", "legend_tier_at_death"):
                _company_require_str(mapping, key, label)
            elif key in ("killed_hard", "legend_elect", "kit_lost"):
                _company_require_bool(mapping, key, label)


def _company_validation_error(data: Any) -> Optional[str]:
    try:
        _validate_company_profile(data)
    except SaveError as exc:
        return str(exc)
    return None


def _validate_company_profile(data: Any) -> None:
    root = _company_require_mapping(data, "company save")
    _company_check_forbidden_keys(root)
    _company_require_exact_keys(root, COMPANY_TOP_FIELDS, "company save")
    if root.get("version") != COMPANY_SCHEMA_VERSION or isinstance(root.get("version"), bool):
        _company_fail(f"company save version must be {COMPANY_SCHEMA_VERSION}")
    if root.get("schema") != COMPANY_SCHEMA:
        _company_fail(f"company save schema must be {COMPANY_SCHEMA}")
    active_era_id = _company_require_str(root, "active_era_id", "company save")
    company = _company_require_mapping(root.get("company"), "company")
    _company_require_exact_keys(company, COMPANY_FIELDS, "company")
    _company_require_str(company, "id", "company")
    _company_require_int(company, "seed", "company", minimum=0)
    ledger = _company_require_mapping(company.get("ledger"), "company.ledger")
    _company_require_exact_keys(ledger, ("funds", "entries"), "company.ledger")
    _company_require_int(ledger, "funds", "company.ledger")
    entries = ledger.get("entries")
    if not isinstance(entries, list) or any(not isinstance(entry, dict) for entry in entries):
        _company_fail("company.ledger.entries must be a list of objects")
    for key in (
        "cycle",
        "contracts_settled",
        "fees_earned",
        "pension_total_paid",
    ):
        _company_require_int(company, key, "company")
    roster = company.get("roster")
    if not isinstance(roster, list) or len(roster) > 3:
        _company_fail("company.roster must be a list of at most 3 mercenaries")
    seen_uuids: set[str] = set()
    for index, person in enumerate(roster):
        _validate_company_person(person, f"company.roster[{index}]")
        uuid_value = str(person["uuid"])
        if uuid_value in seen_uuids:
            _company_fail(f"duplicate mercenary uuid {uuid_value!r}")
        seen_uuids.add(uuid_value)
    intake = _company_require_mapping(company.get("intake"), "company.intake")
    _company_require_exact_keys(
        intake, ("cycle", "nonce", "era_id", "candidates"), "company.intake"
    )
    _company_require_int(intake, "cycle", "company.intake")
    _company_require_int(intake, "nonce", "company.intake")
    _company_require_str(intake, "era_id", "company.intake")
    intake_candidates = intake.get("candidates")
    if not isinstance(intake_candidates, list):
        _company_fail("company.intake.candidates must be a list")
    for index, person in enumerate(intake_candidates):
        _validate_company_person(person, f"company.intake.candidates[{index}]")
    notice = _company_require_mapping(company.get("notice"), "company.notice")
    _company_require_exact_keys(
        notice,
        ("cycle", "used", "tier", "cost", "pattern_choice", "candidates"),
        "company.notice",
    )
    _company_require_int(notice, "cycle", "company.notice")
    _company_require_bool(notice, "used", "company.notice")
    if notice.get("tier") is not None:
        tier = _company_require_str(notice, "tier", "company.notice")
        if tier not in COMPANY_RECRUIT_TIERS:
            _company_fail(f"company.notice.tier {tier!r} is unknown")
    _company_require_int(notice, "cost", "company.notice")
    if notice.get("pattern_choice") is not None:
        pattern = _company_require_str(notice, "pattern_choice", "company.notice")
        if pattern not in COMPANY_PATTERNS:
            _company_fail(f"company.notice.pattern_choice {pattern!r} is unknown")
    notice_candidates = notice.get("candidates")
    if not isinstance(notice_candidates, list):
        _company_fail("company.notice.candidates must be a list")
    for index, person in enumerate(notice_candidates):
        _validate_company_person(person, f"company.notice.candidates[{index}]")
    hall = company.get("hall_of_fame")
    if not isinstance(hall, list):
        _company_fail("company.hall_of_fame must be a list")
    for index, record in enumerate(hall):
        _validate_company_snapshot(
            record,
            f"company.hall_of_fame[{index}]",
            COMPANY_HALL_FIELDS,
            require_all_extras=(
                "retired_era_id",
                "retired_side",
                "retired_cycle",
                "mode",
                "pension_paid",
                "legend_tier_at_retirement",
                "contracts_served",
                "hall_id",
                "keepsake",
            ),
        )
        if record.get("mode") != "legend":
            _company_fail("company.hall_of_fame entries must have mode 'legend'")
    veterans = company.get("veterans")
    if not isinstance(veterans, list):
        _company_fail("company.veterans must be a list")
    for index, record in enumerate(veterans):
        _validate_company_snapshot(
            record,
            f"company.veterans[{index}]",
            COMPANY_SNAPSHOT_FIELDS,
            require_all_extras=(
                "retired_era_id",
                "retired_side",
                "retired_cycle",
                "mode",
                "pension_paid",
                "legend_tier_at_retirement",
                "contracts_served",
            ),
        )
        if record.get("mode") != "veteran":
            _company_fail("company.veterans entries must have mode 'veteran'")
    memorial = company.get("memorial")
    if not isinstance(memorial, list):
        _company_fail("company.memorial must be a list")
    for index, record in enumerate(memorial):
        _validate_company_snapshot(
            record,
            f"company.memorial[{index}]",
            COMPANY_MEMORIAL_FIELDS,
            require_all_extras=(
                "killed_contract_id",
                "killed_mission_id",
                "killed_era_id",
                "killed_side",
                "killed_hard",
                "contracts_served",
                "legend_elect",
                "legend_tier_at_death",
                "kit_lost",
                "killed_cycle",
            ),
        )
    legacy = _company_require_mapping(company.get("legacy"), "company.legacy")
    _company_require_exact_keys(
        legacy, ("fixtures", "benevolent_fund"), "company.legacy"
    )
    fixtures = legacy.get("fixtures")
    if not isinstance(fixtures, list) or any(
        not isinstance(item, str) or item not in COMPANY_LEGACY_FIXTURE_IDS for item in fixtures
    ):
        _company_fail("company.legacy.fixtures contains unknown fixture id")
    if len(set(fixtures)) != len(fixtures):
        _company_fail("company.legacy.fixtures contains duplicates")
    _company_require_int(legacy, "benevolent_fund", "company.legacy")
    for key in ("journal", "discovery"):
        section = _company_require_mapping(company.get(key), f"company.{key}")
        _company_require_exact_keys(section, ("entries",), f"company.{key}")
        if not isinstance(section.get("entries"), list):
            _company_fail(f"company.{key}.entries must be a list")
    for key in ("settings", "onboarding"):
        _company_require_mapping(company.get(key), f"company.{key}")
    eras = _company_require_mapping(root.get("eras"), "company save eras")
    if active_era_id not in eras:
        _company_fail("active_era_id missing from eras buckets")
    for era_id, bucket in eras.items():
        bucket_map = _company_require_mapping(bucket, f"eras.{era_id}")
        _company_require_exact_keys(bucket_map, COMPANY_ERA_FIELDS, f"eras.{era_id}")
        for key in ("completions", "discovery", "unlocks"):
            _company_require_mapping(bucket_map.get(key), f"eras.{era_id}.{key}")
        _company_require_bool(bucket_map, "onboarding_seen", f"eras.{era_id}")
        _company_require_int(bucket_map, "contracts_completed", f"eras.{era_id}")


def validate_company_profile(data: Any) -> bool:
    """Strict janus-company-v1 / schema v4 validation (rejects legacy fields)."""
    return _company_validation_error(data) is None


# Minimal deterministic fresh-company builder for standalone save helpers. The
# app/company layer supplies the canonical core.company found_company roster in
# Phase 2; this keeps save v4 helpers self-contained and stdlib-only.
_CF_FIRST_NAMES = ("Ada", "Eamon", "Greta", "Halden", "Ingrid", "Lucian", "Maren", "Nolan")
_CF_LAST_NAMES = ("Ashby", "Falk", "Kessler", "Larkin", "Pike", "Rourke", "Thorne", "Wolfe")
_CF_NICKNAMES = (
    "Dusty", "Paddy", "Taffy", "Nobby", "Ginger", "Snowy", "Sapper", "Sandy",
    "Lofty", "Smiler", "Jock", "Topper",
)
_CF_ORIGINS = (
    ("glasgow_dockworker", "Glasgow Dockworker", "Hauled timber and cargo on the Clyde; tough in a brawl and calm under shellfire."),
    ("kent_hop_picker", "Kent Hop Picker", "Worked the Kentish harvests before the colours called; patient and used to long days."),
    ("scottish_highlander", "Scottish Highlander", "Raised in the glens; steady with a rifle and stubborn in the line."),
    ("dublin_stoker", "Dublin Stoker", "Stoked boilers on merchant ships; fearless in tight spaces and foul weather."),
)
_CF_LOOK_POOLS = {
    "skin_tone": ("fair", "light", "olive", "tan", "umber", "deep"),
    "age": ("young", "seasoned", "weathered"),
    "build": ("lean", "wiry", "stocky", "broad"),
    "facial_hair": ("clean", "moustache", "stubble", "beard"),
}
_CF_POSITIVES = COMPANY_TRAIT_IDS[:9]
_CF_FLAWS = COMPANY_TRAIT_IDS[9:]
_CF_MILD_FLAWS = ("short_sighted", "hard_of_hearing", "game_leg", "by_the_book")
_CF_PATTERNS_WW1 = (
    "line", "marksman", "heavy", "skirmisher", "sapper", "signaller", "medic", "duelist",
)
_CF_TRAIT_DOMAINS = {
    "steady_nerves": ("precision", "overwatch"),
    "keen_eye": ("precision", "recon"),
    "strong_back": ("armor", "supply"),
    "quick_hands": ("melee", "supply"),
    "iron_gut": ("overwatch", "formation", "shield"),
    "field_wise": ("breach", "stealth", "recon"),
    "gentle_hands": ("aid",),
    "stretcher_bearer": ("aid",),
    "swift_step": ("stealth", "assault"),
    "short_sighted": ("precision", "recon"),
    "hard_of_hearing": ("signal", "recon"),
    "game_leg": ("stealth", "assault"),
    "by_the_book": ("overwatch", "assault"),
    "green": ("formation", "overwatch"),
    "shaky_hands": ("precision", "melee"),
    "loud_footed": ("stealth", "recon"),
}
_MASK64 = (1 << 64) - 1


def _cf_seed_for(*parts: Any) -> int:
    value = 0xCBF29CE484222325
    for part in parts:
        for char in str(part):
            value ^= ord(char)
            value = (value * 0x100000001B3) & _MASK64
        value ^= 0xFF
        value = (value * 0x100000001B3) & _MASK64
    return value


class _CompanyFreshRng:
    def __init__(self, seed: int) -> None:
        self.state = int(seed) & _MASK64

    def next_u64(self) -> int:
        self.state = (self.state + 0x9E3779B97F4A7C15) & _MASK64
        z = self.state
        z = ((z ^ (z >> 30)) * 0xBF58476D1CE4E5B9) & _MASK64
        z = ((z ^ (z >> 27)) * 0x94D049BB133111EB) & _MASK64
        return (z ^ (z >> 31)) & _MASK64

    def below(self, n: int) -> int:
        return self.next_u64() % n

    def choice(self, seq: Sequence[Any]) -> Any:
        return seq[self.below(len(seq))]

    def shuffle(self, items: List[Any]) -> None:
        for index in range(len(items) - 1, 0, -1):
            other = self.below(index + 1)
            items[index], items[other] = items[other], items[index]


def _combinations(items: Sequence[str], count: int) -> List[Sequence[str]]:
    if count <= 0:
        return [()]
    results: List[Sequence[str]] = []

    def walk(start: int, chosen: List[str]) -> None:
        if len(chosen) == count:
            results.append(tuple(chosen))
            return
        for index in range(start, len(items)):
            chosen.append(items[index])
            walk(index + 1, chosen)
            chosen.pop()

    walk(0, [])
    return results


def _cf_person(
    rng: _CompanyFreshRng,
    tier_id: str,
    pattern_id: str,
    used_names: set[str],
    used_uuids: set[str],
    used_nicknames: set[str],
) -> Dict[str, Any]:
    name = ""
    for _ in range(64):
        name = f"{rng.choice(_CF_FIRST_NAMES)} {rng.choice(_CF_LAST_NAMES)}"
        if name not in used_names:
            break
    used_names.add(name)
    uuid_value = ""
    for _ in range(64):
        uuid_value = f"merc-{rng.next_u64():016x}"
        if uuid_value not in used_uuids:
            break
    used_uuids.add(uuid_value)
    origin_id, origin_label, background = _CF_ORIGINS[rng.below(len(_CF_ORIGINS))]
    nickname = _CF_NICKNAMES[rng.below(len(_CF_NICKNAMES))]
    if nickname in used_nicknames:
        suffix = 2
        while f"{nickname}-{suffix}" in used_nicknames:
            suffix += 1
        nickname = f"{nickname}-{suffix}"
    used_nicknames.add(nickname)
    positives = list(_CF_POSITIVES)
    rng.shuffle(positives)
    flaws = list(_CF_MILD_FLAWS if tier_id == "renowned" else _CF_FLAWS)
    rng.shuffle(flaws)
    pos_count = 1 if tier_id in ("founder", "volunteer", "contractor") else 2
    flaw_count = 1 + (1 if tier_id == "volunteer" and rng.below(100) < 35 else 0)
    traits: List[str] = []
    found = False
    for pos_combo in _combinations(positives, pos_count):
        used_domains: set[str] = set()
        ok = True
        for trait_id in pos_combo:
            domains = set(_CF_TRAIT_DOMAINS[trait_id])
            if domains & used_domains:
                ok = False
                break
            used_domains |= domains
        if not ok:
            continue
        for flaw_combo in _combinations(flaws, flaw_count):
            flaw_domains: set[str] = set()
            flaw_ok = True
            for trait_id in flaw_combo:
                domains = set(_CF_TRAIT_DOMAINS[trait_id])
                if domains & used_domains or domains & flaw_domains:
                    flaw_ok = False
                    break
                flaw_domains |= domains
            if flaw_ok:
                traits = list(pos_combo) + list(flaw_combo)
                found = True
                break
        if found:
            break
    if not found:
        traits = list(positives[:pos_count]) + list(flaws[:flaw_count])
    roll = rng.below(100)
    notice_tier = tier_id not in ("founder", "volunteer")
    if tier_id == "founder":
        kit_tier = "issue"
    elif notice_tier:
        kit_tier = "issue" if roll < 20 else ("veteran" if roll < 70 else "signature")
    else:
        kit_tier = "issue" if roll < 60 else ("veteran" if roll < 92 else "signature")
    mods: List[str] = []
    if tier_id == "renowned":
        mods = [str(rng.choice(list(COMPANY_MOD_FAMILIES)))]
    elif tier_id in ("contractor", "specialist"):
        threshold = 10 if tier_id == "contractor" else 35
        if rng.below(100) < threshold:
            mods = [str(rng.choice(list(COMPANY_MOD_FAMILIES)))]
    look = {
        "skin_tone": str(rng.choice(list(_CF_LOOK_POOLS["skin_tone"]))),
        "age": str(rng.choice(list(_CF_LOOK_POOLS["age"]))),
        "build": str(rng.choice(list(_CF_LOOK_POOLS["build"]))),
        "facial_hair": str(rng.choice(list(_CF_LOOK_POOLS["facial_hair"]))),
    }
    return {
        "uuid": uuid_value,
        "name": name,
        "nickname": nickname,
        "origin": {
            "era_id": "ww1",
            "origin_id": origin_id,
            "label": origin_label,
            "background": background,
        },
        "look": look,
        "recruit_tier": tier_id,
        "traits": traits,
        "kit": {"pattern_id": pattern_id, "tier": kit_tier, "mods": mods, "wear": 0},
        "wounded": False,
        "deeds": [],
        "scars": [],
        "record": {
            "contracts": 0,
            "hard_contracts": 0,
            "extracted": 0,
            "hard_extracted": 0,
            "downed": 0,
            "optional_objectives": 0,
            "last_contract_id": None,
            "last_mission_id": None,
            "last_era_id": None,
            "last_side": None,
        },
    }


def _fresh_company_roster(seed: int, era_id: str) -> List[Dict[str, Any]]:
    used_names: set[str] = set()
    used_uuids: set[str] = set()
    used_nicknames: set[str] = set()
    founder_rng = _CompanyFreshRng(_cf_seed_for(seed, "founder", era_id))
    roster = [
        _cf_person(
            founder_rng,
            "founder",
            "line",
            used_names,
            used_uuids,
            used_nicknames,
        )
    ]
    intake_rng = _CompanyFreshRng(_cf_seed_for(seed, "intake", 0, 0, era_id))
    patterns = list(_CF_PATTERNS_WW1)
    intake_rng.shuffle(patterns)
    for index in range(3):
        roster.append(
            _cf_person(
                intake_rng,
                "volunteer",
                patterns[index % len(patterns)],
                used_names,
                used_uuids,
                used_nicknames,
            )
        )
    return roster


def fresh_company_profile(
    seed: int = 1916,
    era_id: str = COMPANY_ACTIVE_ERA,
    *,
    roster: Optional[Sequence[Dict[str, Any]]] = None,
    company_id: Optional[str] = None,
) -> Dict[str, Any]:
    """Return a fresh valid v4 company save (Founder + 3 Volunteers + £120)."""
    if roster is None:
        roster = _fresh_company_roster(int(seed), era_id)
    roster_list = [dict(person) for person in roster]
    if roster_list:
        roster_out = [roster_list[0]]
        intake_out = list(roster_list[1:4])
    else:
        roster_out = []
        intake_out = []
    company_uuid = company_id or f"company-{_cf_seed_for('company', era_id, seed):016x}"
    profile = {
        "version": COMPANY_SCHEMA_VERSION,
        "schema": COMPANY_SCHEMA,
        "active_era_id": era_id,
        "company": {
            "id": company_uuid,
            "seed": int(seed),
            "ledger": {"funds": 120, "entries": []},
            "cycle": 0,
            "contracts_settled": 0,
            "fees_earned": 0,
            "pension_total_paid": 0,
            "roster": roster_out,
            "intake": {
                "cycle": 0,
                "nonce": 0,
                "era_id": era_id,
                "candidates": intake_out,
            },
            "notice": {
                "cycle": 0,
                "used": False,
                "tier": None,
                "cost": 0,
                "pattern_choice": None,
                "candidates": [],
            },
            "hall_of_fame": [],
            "veterans": [],
            "memorial": [],
            "legacy": {"fixtures": [], "benevolent_fund": 0},
            "journal": {"entries": []},
            "discovery": {"entries": []},
            "settings": {},
            "onboarding": {},
        },
        "eras": {
            era_id: {
                "completions": {},
                "discovery": {},
                "unlocks": {},
                "onboarding_seen": False,
                "contracts_completed": 0,
            }
        },
    }
    error = _company_validation_error(profile)
    if error is not None:
        raise CompanySchemaError(error)
    return profile


default_company_profile = fresh_company_profile


def _company_data_version(data: Any) -> Optional[int]:
    if not isinstance(data, dict):
        return None
    if data.get("schema") == COMPANY_SCHEMA:
        version = data.get("version")
        if isinstance(version, int) and not isinstance(version, bool):
            return version
        return None
    return _legacy_version(data)


def is_below_company_v4(data: Any) -> bool:
    version = _company_data_version(data)
    return version is not None and version < COMPANY_SCHEMA_VERSION


def _company_save_file(save_dir: Optional[Path] = None) -> Path:
    return _resolve_dir(save_dir) / "save.json"


def load_company_profile(save_dir: Optional[Path] = None) -> Dict[str, Any]:
    """Load v4 company save; hard reset any save/backup below v4 (no migration)."""
    path = _company_save_file(save_dir)
    if not path.exists():
        return fresh_company_profile()
    try:
        with path.open("r", encoding="utf-8") as handle:
            data = json.load(handle)
    except json.JSONDecodeError as exc:
        raise CorruptedSaveError(f"Corrupted company save file: {exc}") from exc
    if is_below_company_v4(data):
        return hard_reset_below_v4(save_dir)
    error = _company_validation_error(data)
    if error is not None:
        raise CompanySchemaError(error)
    return data


def save_company_profile(profile: Dict[str, Any], save_dir: Optional[Path] = None) -> None:
    """Atomically write a v4 company save with backup rotation."""
    error = _company_validation_error(profile)
    if error is not None:
        raise CompanySchemaError(error)
    directory = _resolve_dir(save_dir)
    path = directory / "save.json"
    temp_path = directory / "save.tmp"
    legacy_existing = False
    if path.exists():
        try:
            with path.open("r", encoding="utf-8") as handle:
                old_data = json.load(handle)
        except Exception:
            old_data = None
        if is_below_company_v4(old_data) or (
            isinstance(old_data, dict) and old_data.get("schema") != COMPANY_SCHEMA
        ):
            legacy_existing = True
            _clear_legacy_state(save_dir)
    try:
        with temp_path.open("w", encoding="utf-8") as handle:
            json.dump(profile, handle, sort_keys=True, indent=2)
            handle.write("\n")
        if path.exists() and not legacy_existing:
            try:
                old_data = json.loads(path.read_text(encoding="utf-8"))
                old_checksum = checksum(old_data)
            except Exception:
                old_checksum = None
            if old_checksum != checksum(profile):
                stamp = datetime.now().strftime("%Y%m%d%H%M%S%f")
                backup = path.with_name(f"save{BACKUP_SUFFIX}.{stamp}")
                shutil.copy2(path, backup)
        os.replace(temp_path, path)
    except Exception as exc:
        if temp_path.exists():
            temp_path.unlink()
        if isinstance(exc, SaveError):
            raise
        raise SaveError(f"Failed to save company profile: {exc}") from exc


save_company_profile_atomic = save_company_profile


def hard_reset_below_v4(
    save_dir: Optional[Path] = None,
    *,
    seed: int = 1916,
    era_id: str = COMPANY_ACTIVE_ERA,
    roster: Optional[Sequence[Dict[str, Any]]] = None,
) -> Dict[str, Any]:
    """Clear saves/backups/journal below v4 and persist a fresh v4 profile."""
    directory = _resolve_dir(save_dir)
    for name in ("save.json", "save.tmp", "save.json.tmp", "journal.json", "journal.tmp"):
        path = directory / name
        if path.exists():
            path.unlink()
    for pattern in BACKUP_PATTERNS:
        for backup in directory.glob(pattern):
            try:
                backup.unlink()
            except OSError:
                continue
    fresh = fresh_company_profile(seed=seed, era_id=era_id, roster=roster)
    save_company_profile(fresh, save_dir)
    return fresh


def recover_company_from_backup(save_dir: Optional[Path] = None) -> Optional[Dict[str, Any]]:
    """Return newest valid v4 company backup; legacy v3/lower backups are skipped."""
    directory = _resolve_dir(save_dir)
    backups: List[Path] = []
    for pattern in BACKUP_PATTERNS:
        backups.extend(directory.glob(pattern))
    backups.sort(reverse=True)
    for backup in backups:
        try:
            data = json.loads(backup.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError):
            continue
        if _company_validation_error(data) is None:
            return data
    return None


def company_patron_tier(profile_or_company: Dict[str, Any]) -> str:
    company = (
        profile_or_company.get("company", profile_or_company)
        if isinstance(profile_or_company, dict)
        else {}
    )
    legacy = company.get("legacy", {}) if isinstance(company, dict) else {}
    fund = legacy.get("benevolent_fund", 0) if isinstance(legacy, dict) else 0
    if isinstance(fund, bool) or not isinstance(fund, int):
        fund = 0
    for threshold, label in COMPANY_PATRON_TIERS:
        if fund >= threshold:
            return label
    return "None"


def company_profile_summary(profile: Mapping[str, Any]) -> Dict[str, Any]:
    """Local diagnostics summary for a validated v4 company profile."""
    company = profile.get("company", {}) if isinstance(profile, Mapping) else {}
    roster = company.get("roster", []) if isinstance(company, Mapping) else []
    intake = company.get("intake", {}) if isinstance(company, Mapping) else {}
    notice = company.get("notice", {}) if isinstance(company, Mapping) else {}
    legacy = company.get("legacy", {}) if isinstance(company, Mapping) else {}
    eras = profile.get("eras", {}) if isinstance(profile, Mapping) else {}
    ledger = company.get("ledger", {}) if isinstance(company, Mapping) else {}
    return {
        "version": profile.get("version") if isinstance(profile, Mapping) else None,
        "schema": profile.get("schema") if isinstance(profile, Mapping) else None,
        "active_era_id": profile.get("active_era_id") if isinstance(profile, Mapping) else None,
        "era_ids": sorted(str(key) for key in eras.keys()) if isinstance(eras, Mapping) else [],
        "company_id": company.get("id", "") if isinstance(company, Mapping) else "",
        "seed": company.get("seed", 0) if isinstance(company, Mapping) else 0,
        "ledger_funds": ledger.get("funds", 0) if isinstance(ledger, Mapping) else 0,
        "cycle": company.get("cycle", 0) if isinstance(company, Mapping) else 0,
        "contracts_settled": (
            company.get("contracts_settled", 0) if isinstance(company, Mapping) else 0
        ),
        "fees_earned": company.get("fees_earned", 0) if isinstance(company, Mapping) else 0,
        "pension_total_paid": (
            company.get("pension_total_paid", 0) if isinstance(company, Mapping) else 0
        ),
        "roster_count": len(roster) if isinstance(roster, list) else 0,
        "intake_count": (
            len(intake.get("candidates", []))
            if isinstance(intake, Mapping) and isinstance(intake.get("candidates"), list)
            else 0
        ),
        "notice_used": bool(notice.get("used", False)) if isinstance(notice, Mapping) else False,
        "notice_tier": notice.get("tier") if isinstance(notice, Mapping) else None,
        "hall_of_fame_count": (
            len(company.get("hall_of_fame", [])) if isinstance(company, Mapping) else 0
        ),
        "veterans_count": len(company.get("veterans", [])) if isinstance(company, Mapping) else 0,
        "memorial_count": len(company.get("memorial", [])) if isinstance(company, Mapping) else 0,
        "legacy_fixtures": list(legacy.get("fixtures", [])) if isinstance(legacy, Mapping) else [],
        "benevolent_fund": (
            legacy.get("benevolent_fund", 0) if isinstance(legacy, Mapping) else 0
        ),
        "patron_tier": company_patron_tier(profile if isinstance(profile, Mapping) else {}),
        "journal_count": (
            len(company.get("journal", {}).get("entries", []))
            if isinstance(company, Mapping) and isinstance(company.get("journal"), Mapping)
            else 0
        ),
    }
