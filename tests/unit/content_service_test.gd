extends "res://tests/framework/test_case.gd"

## Content service tests (Godot runtime JSON loading).


func test_load_weapons_returns_dictionary() -> void:
	var svc := ContentService.new()
	var weapons := svc.load_weapons()
	assert_true(typeof(weapons) == TYPE_DICTIONARY)
	assert_true(weapons.has("rifle_m24"))


func test_get_weapon_for_class_returns_expected_weapon() -> void:
	var svc := ContentService.new()
	var weapon := svc.get_weapon_for_class("support")
	assert_eq(str(weapon.get("id", "")), "pistol_1911")
	assert_eq(str(weapon.get("name", "")), ".45 ACP Pistol")
