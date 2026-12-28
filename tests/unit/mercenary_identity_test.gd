extends "res://tests/framework/test_case.gd"

## Mercenary identity, appearance, migration and UI helper tests.


func test_identity_tables_match_runtime_rules() -> void:
	assert_greater(IdentityRules.FIRST_NAMES.size(), 20)
	assert_greater(IdentityRules.LAST_NAMES.size(), 20)
	assert_greater(IdentityRules.CALLSIGNS.size(), 20)
	assert_greater(IdentityRules.ORIGIN_IDS.size(), 10)
	assert_eq(IdentityRules.ORIGIN_IDS.size(), IdentityRules.ORIGINS.size())
	for class_type in RosterRules.CLASS_CAPACITY.keys():
		assert_has(IdentityRules.CLASS_GEAR_VARIANTS, class_type)
		assert_has(IdentityRules.CLASS_MODEL_VARIANTS, class_type)
		assert_has(IdentityRules.CLASS_ROLE_TITLES, class_type)
		assert_has(IdentityRules.CLASS_ACCENTS, class_type)
		var gear_list: Array = IdentityRules.CLASS_GEAR_VARIANTS[class_type]
		assert_greater_equal(gear_list.size(), 2)
		for gear_id in gear_list:
			assert_has(IdentityRules.GEAR_LABELS, gear_id)
	for origin_id in IdentityRules.ORIGIN_IDS:
		var entry: Dictionary = IdentityRules.ORIGINS[origin_id]
		assert_false(str(entry.get("label", "")).is_empty())
		assert_false(str(entry.get("background", "")).is_empty())
	assert_eq(IdentityRules.SKIN_TONE_COLORS.size(), IdentityRules.SKIN_TONES.size())
	assert_eq(IdentityRules.UNIFORM_PALETTE_COLORS.size(), IdentityRules.UNIFORM_PALETTES.size())
	assert_eq(IdentityRules.HELMET_LABELS.size(), IdentityRules.HELMET_VARIANTS.size())


func test_seed_from_uuid_matches_python_parity_constant() -> void:
	assert_eq(IdentityRules.seed_from_uuid("merc-deadbeefcafebabe"), 518296038)
	assert_eq(IdentityRules.seed_from_uuid("merc-deadbeefcafebabe"), 518296038)
	assert_eq(IdentityRules.seed_from_uuid(""), 2166136261)
	assert_true(IdentityRules.seed_from_uuid("legacy-merc-1") >= 0)


func test_seeded_recruitment_generates_reproducible_identity() -> void:
	var a := RosterRules.recruit_merc(42, 2, "marksman")
	var b := RosterRules.recruit_merc(42, 2, "marksman")
	assert_eq(a.merc_uuid, b.merc_uuid)
	assert_eq(a.name, b.name)
	assert_eq(a.callsign, b.callsign)
	assert_eq(a.origin, b.origin)
	assert_eq(a.background, b.background)
	assert_eq(a.skin_tone, b.skin_tone)
	assert_eq(a.uniform_palette, b.uniform_palette)
	assert_eq(a.helmet_variant, b.helmet_variant)
	assert_eq(a.gear_variant, b.gear_variant)
	assert_eq(a.model_variant, "sniper_1916")
	assert_false(a.name.is_empty())
	assert_false(a.callsign.is_empty())


func test_recruit_avoids_existing_names_and_callsigns() -> void:
	var first := RosterRules.recruit_merc(77, 1, "vanguard")
	var second := RosterRules.recruit_merc(77, 1, "vanguard", [first.name], [first.callsign])
	assert_ne(second.name, first.name)
	assert_ne(second.callsign, first.callsign)
	var third := RosterRules.recruit_merc(
		77,
		1,
		"vanguard",
		[first.name, second.name],
		[first.callsign, second.callsign]
	)
	assert_ne(third.name, first.name)
	assert_ne(third.name, second.name)
	assert_ne(third.callsign, first.callsign)
	assert_ne(third.callsign, second.callsign)


func test_unknown_class_uses_vanguard_fallbacks() -> void:
	var identity := IdentityRules.generate(_seeded_rng(3), "unknown")
	assert_eq(str(identity.get("model_variant", "")), "rifleman_1916")
	assert_true((IdentityRules.CLASS_GEAR_VARIANTS["vanguard"] as Array).has(str(identity.get("gear_variant", ""))))


func _seeded_rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func test_identity_field_validation_and_colors() -> void:
	assert_true(IdentityRules.is_valid_field("name", "Ada Falk"))
	assert_false(IdentityRules.is_valid_field("name", ""))
	assert_true(IdentityRules.is_valid_field("origin", str(IdentityRules.ORIGIN_IDS[0])))
	assert_false(IdentityRules.is_valid_field("origin", "nowhere"))
	assert_true(IdentityRules.is_valid_field("skin_tone", str(IdentityRules.SKIN_TONES[0])))
	assert_false(IdentityRules.is_valid_field("skin_tone", "grey"))
	assert_true(IdentityRules.is_valid_field("uniform_palette", str(IdentityRules.UNIFORM_PALETTES[0])))
	assert_false(IdentityRules.is_valid_field("uniform_palette", "neon"))
	assert_true(IdentityRules.is_valid_field("helmet_variant", str(IdentityRules.HELMET_VARIANTS[0])))
	assert_false(IdentityRules.is_valid_field("helmet_variant", "beret"))
	assert_true(IdentityRules.is_valid_field("gear_variant", "first_aid_satchel"))
	assert_false(IdentityRules.is_valid_field("gear_variant", "jetpack"))
	assert_true(IdentityRules.is_valid_field("model_variant", "signaller_1916"))
	assert_false(IdentityRules.is_valid_field("model_variant", "wrong"))
	assert_eq(IdentityRules.skin_color("deep"), Color(0.28, 0.20, 0.15, 1.0))
	assert_eq(IdentityRules.skin_color("missing"), IdentityRules.skin_color("tan"))
	assert_eq(IdentityRules.uniform_color("field_brown"), Color(0.34, 0.27, 0.18, 1.0))
	assert_eq(IdentityRules.uniform_color("missing"), IdentityRules.uniform_color("olive"))
	assert_eq(
		IdentityRules.uniform_dark_color("olive"),
		IdentityRules.uniform_color("olive").darkened(0.28)
	)
	assert_eq(
		IdentityRules.helmet_color("netted", "olive"),
		IdentityRules.uniform_color("olive").darkened(0.40)
	)
	assert_eq(IdentityRules.helmet_color("field_cap", "khaki"), IdentityRules.uniform_color("khaki"))
	assert_eq(
		IdentityRules.helmet_color("standard", "sand"),
		IdentityRules.uniform_color("sand").darkened(0.25)
	)
	assert_eq(
		IdentityRules.class_accent("marksman"),
		IdentityRules.CLASS_ACCENTS["marksman"] as Color
	)
	assert_eq(IdentityRules.class_accent("missing"), IdentityRules.class_accent("vanguard"))


func test_identity_summary_helpers() -> void:
	var merc := RosterRules.recruit_merc(11, 2, "support")
	assert_eq(IdentityRules.role_title("support"), "Signaller - Bearer")
	assert_eq(IdentityRules.role_title("missing"), "Mercenary")
	assert_eq(IdentityRules.origin_label(merc.origin), str((IdentityRules.ORIGINS[merc.origin] as Dictionary)["label"]))
	assert_eq(IdentityRules.origin_label("missing"), "Unknown Origin")
	assert_eq(IdentityRules.helmet_label("brodie_netted"), "Netted Brodie Helmet")
	assert_eq(IdentityRules.helmet_label("missing"), "Steel Helmet")
	assert_eq(IdentityRules.gear_label("first_aid_satchel"), "First Aid Satchel")
	assert_eq(IdentityRules.gear_label("unknown_gear"), "Unknown Gear")
	var summary := IdentityRules.appearance_summary(merc)
	assert_true(summary.contains("uniform"))
	assert_true(summary.contains(IdentityRules.helmet_label(merc.helmet_variant)))
	assert_true(summary.contains(IdentityRules.gear_label(merc.gear_variant)))
	var reveal := IdentityRules.recruit_reveal(merc)
	assert_true(reveal.contains("NEW RECRUIT"))
	assert_true(reveal.contains(merc.display_name()))
	assert_true(reveal.contains(IdentityRules.origin_label(merc.origin)))
	assert_true(reveal.contains(merc.background))


func test_display_name_and_migration_from_legacy_dict() -> void:
	var legacy_data := {
		"uuid": "legacy-merc-1",
		"class_type": "support",
		"rarity": "rare",
		"level": 3,
		"xp": 210,
		"health": 80,
		"equipment": ["pistol_1911"],
	}
	var first := MercenaryData.from_dict(legacy_data)
	var second := MercenaryData.from_dict(legacy_data)
	assert_true(IdentityRules.has_complete_identity(first))
	assert_eq(first.name, second.name)
	assert_eq(first.callsign, second.callsign)
	assert_eq(first.origin, second.origin)
	assert_eq(first.skin_tone, second.skin_tone)
	assert_eq(first.uniform_palette, second.uniform_palette)
	assert_eq(first.helmet_variant, second.helmet_variant)
	assert_eq(first.gear_variant, second.gear_variant)
	assert_eq(first.model_variant, "signaller_1916")
	assert_eq(first.origin_era, "ww1")
	assert_eq(IdentityRules.origin_era_label(first.origin_era), "World War I")
	assert_eq(IdentityRules.origin_era_label("missing"), "Unknown Era")
	assert_true(IdentityRules.ORIGIN_ERAS.has(first.origin_era))
	assert_true((IdentityRules.CLASS_GEAR_VARIANTS["support"] as Array).has(first.gear_variant))
	assert_eq(first.display_name(), "%s \"%s\"" % [first.name, first.callsign])

	first.name = ""
	first.callsign = ""
	assert_eq(first.display_name(), "legacy-merc-1")
	first.merc_uuid = ""
	assert_eq(first.display_name(), "Unknown")
	first.name = "Kept Name"
	assert_eq(first.display_name(), "Kept Name")


func test_partial_identity_preserves_valid_values_and_repairs_invalid() -> void:
	var loaded := MercenaryData.from_dict({
		"uuid": "legacy-merc-2",
		"class_type": "marksman",
		"name": "Saved Name",
		"callsign": "Echo",
		"origin": "not_real",
		"skin_tone": "deep",
		"uniform_palette": "",
		"helmet_variant": "brodie_netted",
		"gear_variant": "not_gear",
		"model_variant": "",
	})
	assert_eq(loaded.name, "Saved Name")
	assert_eq(loaded.callsign, "Echo")
	assert_true((IdentityRules.ORIGIN_IDS as Array).has(loaded.origin))
	assert_eq(loaded.skin_tone, "deep")
	assert_true((IdentityRules.UNIFORM_PALETTES as Array).has(loaded.uniform_palette))
	assert_eq(loaded.helmet_variant, "brodie_netted")
	assert_true(IdentityRules.GEAR_LABELS.has(loaded.gear_variant))
	assert_eq(loaded.model_variant, "sniper_1916")
	assert_eq(loaded.origin_era, "ww1", "legacy saves without origin_era migrate to the enabled era")
	assert_eq(IdentityRules.recruit_reveal(loaded).contains("Era: World War I"), true)
	IdentityRules.ensure_identity(null)
	assert_true(IdentityRules.has_complete_identity(loaded))


func test_to_dict_from_dict_roundtrip_preserves_identity() -> void:
	var merc := RosterRules.recruit_merc(123, 1, "specialist")
	merc.equip("rifle_30cal")
	var payload := merc.to_dict()
	assert_has(payload, "callsign")
	assert_has(payload, "background")
	assert_has(payload, "skin_tone")
	assert_has(payload, "uniform_palette")
	assert_has(payload, "helmet_variant")
	assert_has(payload, "gear_variant")
	assert_has(payload, "model_variant")
	assert_eq(str(payload.get("origin_era", "")), "ww1")
	var restored := MercenaryData.from_dict(payload)
	assert_eq(restored.origin_era, "ww1")
	assert_eq(restored.to_dict(), payload)
	assert_eq(restored.display_name(), merc.display_name())


func test_roster_used_name_collectors() -> void:
	var a := RosterRules.recruit_merc(5, 1, "vanguard")
	var b := RosterRules.recruit_merc(6, 1, "support")
	var roster: Array = [a, b, "not a merc"]
	assert_eq(RosterRules.collect_used_names(roster), [a.name, b.name])
	assert_eq(RosterRules.collect_used_callsigns(roster), [a.callsign, b.callsign])
	var blank := MercenaryData.new("m-blank", "vanguard", "common", 1)
	blank.name = ""
	blank.callsign = ""
	assert_true(RosterRules.collect_used_names([blank]).is_empty())
