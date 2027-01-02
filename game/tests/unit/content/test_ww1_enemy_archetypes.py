"""Unit tests for WW1 enemy archetypes - sergeant and MG gunner roles."""

from __future__ import annotations

from content.loaders import load_enemies, load_weapons

def test_sergeant_and_mg_gunner_exist_for_both_sides():
    """Verify sergeant and mg_gunner archetypes exist for British and German sides."""
    enemies = load_enemies()
    
    expected_ids = [
        "british_sergeant",
        "german_sergeant",
        "british_mg_gunner",
        "german_mg_gunner",
    ]
    
    for enemy_id in expected_ids:
        assert enemy_id in enemies, f"Missing enemy archetype: {enemy_id}"

def test_sergeant_has_leader_ai_role():
    """Verify sergeant archetype has leader AI role."""
    enemies = load_enemies()
    
    for side in ("british_commonwealth", "german_empire"):
        sergeant_id = f"{side.split('_')[0]}_sergeant"
        sergeant = enemies[sergeant_id]
        assert sergeant["ai_role"] == "leader", f"{sergeant_id} should have ai_role=leader"
        assert sergeant["squad_role"] == "leader", f"{sergeant_id} should have squad_role=leader"

def test_mg_gunner_has_gunner_ai_role():
    """Verify MG gunner archetype has gunner AI role."""
    enemies = load_enemies()
    
    for side in ("british_commonwealth", "german_empire"):
        mg_gunner_id = f"{side.split('_')[0]}_mg_gunner"
        mg_gunner = enemies[mg_gunner_id]
        assert mg_gunner["ai_role"] == "gunner", f"{mg_gunner_id} should have ai_role=gunner"
        assert mg_gunner["squad_role"] == "support", f"{mg_gunner_id} should have squad_role=support"

def test_sergeant_weapon_correct():
    """Verify sergeant uses correct side-appropriate pistol."""
    enemies = load_enemies()
    weapons = load_weapons()
    
    british_sergeant = enemies["british_sergeant"]
    german_sergeant = enemies["german_sergeant"]
    
    assert british_sergeant["weapon_id"] == "webley_mk6"
    assert german_sergeant["weapon_id"] == "luger_p08"
    
    assert british_sergeant["weapon_id"] in weapons
    assert german_sergeant["weapon_id"] in weapons

def test_mg_gunner_weapon_correct():
    """Verify MG gunner uses correct side-appropriate LMG."""
    enemies = load_enemies()
    weapons = load_weapons()
    
    british_mg = enemies["british_mg_gunner"]
    german_mg = enemies["german_mg_gunner"]
    
    assert british_mg["weapon_id"] == "lewis_gun"
    assert german_mg["weapon_id"] == "mg08_15"
    
    assert british_mg["weapon_id"] in weapons
    assert german_mg["weapon_id"] in weapons

def test_sergeant_stats_balanced():
    """Verify sergeant stats are balanced between rifleman and signaller."""
    enemies = load_enemies()
    
    british_rifleman = enemies["british_rifleman"]
    british_signaller = enemies["british_signaller"]
    british_sergeant = enemies["british_sergeant"]
    
    # Sergeant should be tougher than rifleman but not as tough as signaller
    assert british_rifleman["health"] < british_sergeant["health"] < british_signaller["health"]
    assert british_rifleman["max_health"] < british_sergeant["max_health"] < british_signaller["max_health"]
    
    # Sergeant movement speed between rifleman and signaller
    assert british_rifleman["movement_speed"] < british_sergeant["movement_speed"] < british_signaller["movement_speed"]

def test_mg_gunner_stats_balanced():
    """Verify MG gunner stats are appropriate for support role."""
    enemies = load_enemies()
    
    british_rifleman = enemies["british_rifleman"]
    british_sniper = enemies["british_sniper"]
    british_mg = enemies["british_mg_gunner"]
    
    # MG gunner has more health than sniper (support needs survivability)
    assert british_mg["health"] > british_sniper["health"]
    
    # MG gunner has better vision than rifleman (needs to spot targets)
    assert british_mg["vision_range"] > british_rifleman["vision_range"]
    
    # MG gunner has longer attack range than rifleman (support weapon)
    assert british_mg["attack_range"] > british_rifleman["attack_range"]

def test_mg_gunner_has_appropriate_type():
    """Verify MG gunner has ambush type like sniper."""
    enemies = load_enemies()
    
    british_mg = enemies["british_mg_gunner"]
    german_mg = enemies["german_mg_gunner"]
    
    # MG gunners are stationary support, should be ambush type
    assert british_mg["type"] == "ambush"
    assert german_mg["type"] == "ambush"

def test_all_roles_covered_per_side():
    """Verify both sides have all 6 roles."""
    enemies = load_enemies()
    
    expected_roles = {"rifleman", "bomber", "sniper", "signaller", "sergeant", "mg_gunner"}
    
    for side in ("british_commonwealth", "german_empire"):
        side_roles = {entry["role"] for entry in enemies.values() if entry.get("side") == side}
        assert side_roles == expected_roles, f"{side} missing roles: {expected_roles - side_roles}"
