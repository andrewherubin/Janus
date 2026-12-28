extends "res://tests/framework/test_case.gd"

## v4 identity helpers: origins, look, side-driven uniform/helmet visuals,
## seed parity and summary labels shared by the 3-tab UI / Results / previews.


func test_identity_tables_cover_origins_skins_palettes_and_helmets() -> void:
	assert_greater(IdentityRules.ORIGIN_IDS.size(), 10)
	assert_eq(IdentityRules.ORIGIN_IDS.size(), IdentityRules.ORIGINS.size())
	for origin_id in IdentityRules.ORIGIN_IDS:
		var entry: Dictionary = IdentityRules.ORIGINS[origin_id]
		assert_false(str(entry.get("label", "")).is_empty())
		assert_false(str(entry.get("background", "")).is_empty())
		assert_eq(IdentityRules.origin_label(str(origin_id)), str(entry.get("label", "")))
		assert_eq(IdentityRules.origin_background(str(origin_id)), str(entry.get("background", "")))
	assert_eq(IdentityRules.SKIN_TONE_COLORS.size(), IdentityRules.SKIN_TONES.size())
	assert_eq(IdentityRules.UNIFORM_PALETTE_COLORS.size(), IdentityRules.UNIFORM_PALETTES.size())
	assert_eq(IdentityRules.HELMET_LABELS.size(), IdentityRules.HELMET_VARIANTS.size())
	assert_eq(IdentityRules.SIDE_PALETTES.size(), 2)
	assert_eq(IdentityRules.side_palette("british_commonwealth"), "khaki")
	assert_eq(IdentityRules.side_palette("german_empire"), "feldgrau")
	for pattern_id in MercenaryData.V4_PATTERNS:
		assert_false(IdentityRules.pattern_gear_marker(pattern_id).is_empty())
	assert_eq(IdentityRules.pattern_gear_marker("line"), "ammo_bandolier")
	assert_eq(IdentityRules.pattern_gear_marker("missing"), "ammo_bandolier")


func test_seed_from_uuid_matches_python_parity_constant() -> void:
	assert_eq(IdentityRules.seed_from_uuid("merc-deadbeefcafebabe"), 518296038)
	assert_eq(IdentityRules.seed_from_uuid("merc-deadbeefcafebabe"), 518296038)
	assert_eq(IdentityRules.seed_from_uuid(""), 2166136261)
	assert_true(IdentityRules.seed_from_uuid("legacy-merc-1") >= 0)


func test_side_driven_uniform_helmet_and_side_accent() -> void:
	assert_eq(IdentityRules.helmet_variant_for_side("british_commonwealth", "issue"), "brodie")
	assert_eq(IdentityRules.helmet_variant_for_side("british_commonwealth", "veteran"), "brodie_netted")
	assert_eq(IdentityRules.helmet_variant_for_side("british_commonwealth", "signature"), "brodie_netted")
	assert_eq(IdentityRules.helmet_variant_for_side("german_empire", "issue"), "stahlhelm")
	assert_eq(IdentityRules.helmet_variant_for_side("german_empire", "veteran"), "stahlhelm_netted")
	assert_eq(IdentityRules.helmet_variant_for_side("german_empire", "signature"), "stahlhelm_netted")
	assert_ne(IdentityRules.side_accent("british_commonwealth"), IdentityRules.side_accent("german_empire"))
	assert_eq(IdentityRules.helmet_label("brodie_netted"), "Netted Brodie Helmet")
	assert_eq(IdentityRules.helmet_label("missing"), "Steel Helmet")
	assert_eq(IdentityRules.gear_label("first_aid_satchel"), "First Aid Satchel")
	assert_eq(IdentityRules.gear_label("weird_gear"), "Weird Gear")
	assert_eq(IdentityRules.origin_label("missing_origin"), "missing_origin")
	var british_visuals := IdentityRules.side_visual_identity("british_commonwealth", "ww1")
	assert_true(str(british_visuals.get("uniform", "")).contains("Khaki"))
	var german_visuals := IdentityRules.side_visual_identity("german_empire", "ww1")
	assert_true(str(german_visuals.get("uniform", "")).contains("Feldgrau"))
	var fallback_visuals := IdentityRules.side_visual_identity("unknown_side", "missing_era")
	assert_true(str(fallback_visuals.get("uniform", "")).contains("service dress"))
	assert_eq(str(fallback_visuals.get("palette", "")), "khaki")


func test_look_and_appearance_summaries_ignore_legacy_classes() -> void:
	var merc := MercenaryData.new("merc-0123456789abcdef")
	merc.name = "Ada Falk"
	merc.nickname = "Nell"
	merc.look = MercenaryData.Look.new("deep", "young", "wiry", "stubble")
	merc.kit = MercenaryData.KitRecipe.new("line", "veteran", [], 0)
	assert_eq(merc.display_name(), "Ada Falk \"Nell\"")
	var look := IdentityRules.look_summary(merc.look)
	assert_true(look.contains("Young"))
	assert_true(look.contains("wiry"))
	assert_true(look.contains("stubble"))
	assert_true(look.contains("deep skin"))
	var summary := IdentityRules.appearance_summary(merc, "british_commonwealth")
	assert_true(summary.contains("Khaki uniform"))
	assert_true(summary.contains("Netted Brodie Helmet"))
	assert_true(summary.contains("deep skin"))
	var german_summary := IdentityRules.appearance_summary(merc, "german_empire")
	assert_true(german_summary.contains("Feldgrau uniform"))
	assert_true(german_summary.contains("Netted Stahlhelm"))
	assert_eq(IdentityRules.appearance_summary(null), "")
	assert_eq(IdentityRules.look_summary(null), "")
	assert_eq(IdentityRules.origin_era_label("ww1"), "World War I")
	assert_eq(IdentityRules.origin_era_label("missing"), "missing")


func test_colors_and_fallbacks() -> void:
	assert_eq(IdentityRules.skin_color("deep"), Color(0.28, 0.20, 0.15, 1.0))
	assert_eq(IdentityRules.skin_color("missing"), IdentityRules.skin_color("tan"))
	assert_eq(IdentityRules.uniform_color("field_brown"), Color(0.34, 0.27, 0.18, 1.0))
	assert_eq(IdentityRules.uniform_color("missing"), IdentityRules.uniform_color("olive"))
	assert_eq(IdentityRules.uniform_dark_color("olive"), IdentityRules.uniform_color("olive").darkened(0.28))
	assert_eq(IdentityRules.helmet_color("netted", "olive"), IdentityRules.uniform_color("olive").darkened(0.40))
	assert_eq(IdentityRules.helmet_color("stahlhelm", "feldgrau"), IdentityRules.uniform_color("feldgrau").darkened(0.32))
	assert_eq(IdentityRules.helmet_color("brodie", "khaki"), IdentityRules.uniform_color("khaki").darkened(0.22))


func test_v4_person_to_dict_roundtrip_preserves_look_and_origin() -> void:
	var merc := MercenaryData.new("merc-0123456789abcdef")
	merc.name = "Eamon Falk"
	merc.nickname = "Dusty"
	merc.origin = MercenaryData.Origin.new("ww1", "glasgow_dockworker", "Glasgow Dockworker", "Clyde docks.")
	merc.look = MercenaryData.Look.new("deep", "young", "lean", "stubble")
	merc.recruit_tier = "founder"
	merc.traits = ["stretcher_bearer", "short_sighted"]
	merc.kit = MercenaryData.KitRecipe.new("line", "issue", ["sight"], 2)
	merc.wounded = true
	var payload := merc.to_dict()
	assert_eq(str(payload.get("name", "")), "Eamon Falk")
	assert_eq(str(payload.get("nickname", "")), "Dusty")
	assert_eq(str((payload.get("origin", {}) as Dictionary).get("origin_id", "")), "glasgow_dockworker")
	assert_eq(str((payload.get("look", {}) as Dictionary).get("skin_tone", "")), "deep")
	assert_eq((payload.get("traits", []) as Array).size(), 2)
	assert_eq((payload.get("kit", {}) as Dictionary).get("wear", -1), 2)
	var restored := MercenaryData.from_dict(payload)
	assert_is_not_null(restored)
	assert_eq(restored.to_dict(), payload)
	assert_eq(restored.display_name(), merc.display_name())
	assert_eq(restored.max_health(), 70)
	restored.wounded = false
	assert_eq(restored.max_health(), 100)
