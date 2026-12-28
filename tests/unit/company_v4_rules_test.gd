extends "res://tests/framework/test_case.gd"

## Unit tests - Phase 1A GDScript v4 person/company/recruitment/deeds rules.

const BRITISH := "british_commonwealth"


func _company(seed_value: int = 1916) -> Dictionary:
	return CompanyRules.found_company(seed_value, "ww1")


func _contract(overrides: Dictionary = {}) -> Dictionary:
	var contract := {
		"id": "c1",
		"mission_id": "ww1_over_the_top",
		"label": "Over the Top",
		"era_id": "ww1",
		"side": BRITISH,
		"hard": false,
		"kind": "assault",
	}
	for key in overrides.keys():
		contract[key] = overrides[key]
	return contract


func _base_person() -> Dictionary:
	return {
		"uuid": "merc-0123456789abcdef",
		"name": "Eamon Falk",
		"nickname": "Dusty",
		"origin": {
			"era_id": "ww1", "origin_id": "glasgow_dockworker",
			"label": "Glasgow Dockworker", "background": "Clyde docks.",
		},
		"look": {
			"skin_tone": "deep", "age": "young", "build": "lean", "facial_hair": "stubble",
		},
		"recruit_tier": "founder",
		"traits": ["stretcher_bearer", "short_sighted"],
		"kit": {"pattern_id": "line", "tier": "issue", "mods": [], "wear": 0},
		"wounded": false,
		"deeds": [],
		"scars": [],
		"record": {
			"contracts": 0, "hard_contracts": 0, "extracted": 0, "hard_extracted": 0,
			"downed": 0, "optional_objectives": 0, "last_contract_id": null,
			"last_mission_id": null, "last_era_id": null, "last_side": null,
		},
	}


func test_v4_person_validation_and_classes() -> void:
	var traits := RecruitmentRules.traits_catalog()
	var identity := RecruitmentRules.identity_catalog()
	var valid := _base_person()
	assert_true(MercenaryData.validate_v4(valid, traits, identity))
	assert_eq(MercenaryData.v4_validation_error(valid, traits, identity), "")
	assert_eq(MercenaryData.wounded_max_health(false), 100)
	assert_eq(MercenaryData.wounded_max_health(true), 70)
	assert_eq(MercenaryData.wounded_max_health({"wounded": true}), 70)
	var legacy_merc := MercenaryData.new("merc-0123456789abcdef")
	legacy_merc.wounded = true
	assert_eq(MercenaryData.wounded_max_health(legacy_merc), 70)
	assert_eq(MercenaryData.display_name_from(valid), "Eamon Falk \"Dusty\"")
	valid["nickname"] = ""
	assert_eq(MercenaryData.display_name_from(valid), "Eamon Falk")
	valid["nickname"] = "Dusty"

	var person: Variant = MercenaryData.from_v4_dict(valid, traits, identity)
	assert_eq(typeof(person), TYPE_OBJECT)
	var person_typed: MercenaryData.Person = person as MercenaryData.Person
	assert_eq(person_typed.to_dict(), valid)
	assert_eq(person_typed.max_health(), 100)
	assert_eq(MercenaryData.Person.new().display_name(), "")
	var invalid_result: Variant = MercenaryData.from_v4_dict({"uuid": "bad"}, traits, identity)
	assert_true(typeof(invalid_result) == TYPE_DICTIONARY and (invalid_result as Dictionary).has("error"))

	var recipe := MercenaryData.KitRecipe.new("medic", "signature", ["care"], 2)
	assert_eq(recipe.validate(), "")
	assert_eq(recipe.to_dict()["mods"], ["care"])
	assert_true(not MercenaryData.KitRecipe.new("laser").validate().is_empty())
	assert_true(not MercenaryData.KitRecipe.new("line", "gold").validate().is_empty())
	assert_true(not MercenaryData.KitRecipe.new("line", "issue", ["sight", "sight"]).validate().is_empty())
	assert_true(not MercenaryData.KitRecipe.new("line", "issue", ["sight", "grip", "load"]).validate().is_empty())
	assert_true(not MercenaryData.KitRecipe.new("line", "issue", ["laser"]).validate().is_empty())
	assert_true(not MercenaryData.KitRecipe.new("line", "issue", [], -1).validate().is_empty())
	var record := MercenaryData.Record.from_dict({"contracts": 2, "last_side": "german_empire"})
	assert_eq(record.contracts, 2)
	assert_eq(record.to_dict()["last_side"], "german_empire")
	var origin := MercenaryData.Origin.new("ww1", "o", "O", "B")
	assert_eq(origin.to_dict()["origin_id"], "o")
	var look := MercenaryData.Look.new("fair", "young", "lean", "clean")
	look.accessory = "scarf"
	look.face_seed = 4
	assert_eq((look.to_dict() as Dictionary).get("accessory"), "scarf")
	var deed_entry := MercenaryData.DeedEntry.new()
	deed_entry.deed_id = "took_strongpoint"
	assert_eq(deed_entry.to_dict()["deed_id"], "took_strongpoint")
	var scar := MercenaryData.Scar.new()
	scar.label = "Over the Top"
	assert_eq(scar.to_dict()["label"], "Over the Top")


func test_v4_person_validation_rejections() -> void:
	for mutation in [
		func(p: Dictionary) -> void: p["rarity"] = "rare",
		func(p: Dictionary) -> void: p["level"] = 2,
		func(p: Dictionary) -> void: p["unknown"] = 1,
		func(p: Dictionary) -> void: p.erase("name"),
		func(p: Dictionary) -> void: p["uuid"] = "merc-1",
		func(p: Dictionary) -> void: p["uuid"] = "merc-zzzzzzzzzzzzzzzz",
		func(p: Dictionary) -> void: p["name"] = "",
		func(p: Dictionary) -> void: p["nickname"] = "",
		func(p: Dictionary) -> void: p["origin"] = "bad",
		func(p: Dictionary) -> void: p["origin"]["label"] = "",
		func(p: Dictionary) -> void: p["origin"]["extra"] = "x",
		func(p: Dictionary) -> void: p["look"] = "bad",
		func(p: Dictionary) -> void: p["look"].erase("age"),
		func(p: Dictionary) -> void: p["look"]["extra"] = "x",
		func(p: Dictionary) -> void: p["recruit_tier"] = "legend",
		func(p: Dictionary) -> void: p["traits"] = "steady_nerves",
		func(p: Dictionary) -> void: p["traits"] = ["steady_nerves"],
		func(p: Dictionary) -> void: p["traits"] = ["steady_nerves", "steady_nerves"],
		func(p: Dictionary) -> void: p["traits"] = ["steady_nerves", "missing"],
		func(p: Dictionary) -> void: p["traits"] = ["steady_nerves", "keen_eye", "strong_back"],
		func(p: Dictionary) -> void: p["traits"] = ["steady_nerves", "keen_eye", "strong_back", "green"],
		func(p: Dictionary) -> void: p["kit"] = "bad",
		func(p: Dictionary) -> void: p["kit"]["items"] = ["smle_no1_mk3"],
		func(p: Dictionary) -> void: p["kit"]["slot"] = "primary",
		func(p: Dictionary) -> void: p["kit"]["pattern_id"] = "laser",
		func(p: Dictionary) -> void: p["kit"]["tier"] = "gold",
		func(p: Dictionary) -> void: p["kit"]["mods"] = ["sight", "sight"],
		func(p: Dictionary) -> void: p["kit"]["mods"] = ["sight", "grip", "load"],
		func(p: Dictionary) -> void: p["kit"]["mods"] = ["laser"],
		func(p: Dictionary) -> void: p["kit"]["mods"] = "sight",
		func(p: Dictionary) -> void: p["kit"]["wear"] = -1,
		func(p: Dictionary) -> void: p["wounded"] = "no",
		func(p: Dictionary) -> void: p["deeds"] = "bad",
		func(p: Dictionary) -> void: p["deeds"] = ["bad"],
		func(p: Dictionary) -> void: p["deeds"] = [{"deed_id": "x"}],
		func(p: Dictionary) -> void: p["scars"] = "bad",
		func(p: Dictionary) -> void: p["scars"] = ["bad"],
		func(p: Dictionary) -> void: p["scars"] = [{"mission_id": "m"}],
		func(p: Dictionary) -> void: p["record"] = "bad",
		func(p: Dictionary) -> void: p["record"]["contracts"] = -1,
		func(p: Dictionary) -> void: p["record"]["extra"] = 1,
		func(p: Dictionary) -> void: p["record"]["last_side"] = "",
	]:
		var person := _base_person()
		(mutation as Callable).call(person)
		assert_false(
			MercenaryData.validate_v4(person, RecruitmentRules.traits_catalog(), RecruitmentRules.identity_catalog()),
			"mutation should reject"
		)
	assert_false(MercenaryData.validate_v4("bad"))
	var valid_deed := _base_person()
	valid_deed["deeds"] = [{
		"deed_id": "took_strongpoint", "contract_id": "c", "mission_id": "m",
		"era_id": "ww1", "side": BRITISH, "hard": false,
	}]
	assert_true(MercenaryData.validate_v4(valid_deed))
	var valid_scar := _base_person()
	valid_scar["scars"] = [{
		"mission_id": "m", "contract_id": "c", "label": "Over the Top",
		"era_id": "ww1", "side": BRITISH,
	}]
	assert_true(MercenaryData.validate_v4(valid_scar))


func test_recruitment_tiers_guards_and_helpers() -> void:
	var defs := RecruitmentRules.tier_defs()
	assert_eq(int((defs["renowned"] as Dictionary)["cost"]), 140)
	assert_eq(int((defs["founder"] as Dictionary)["candidates"]), 1)
	assert_eq(str((defs["founder"] as Dictionary)["fixed_pattern"]), "line")
	assert_true(RecruitmentRules.tier_defs()["renowned"]["mild_flaws_only"], "renowned mild")
	assert_eq(
		RecruitmentRules._supported_patterns_for("ww1", {"pattern_bindings": {"line": {}, "medic": {}}}),
		["line", "medic"] as Array[String]
	)
	assert_eq(
		RecruitmentRules._supported_patterns_for("other", {"supported_patterns": ["line", "line", "medic"]}),
		["line", "medic"] as Array[String]
	)
	assert_eq(
		RecruitmentRules._supported_patterns_for("ww1", func(): return ["line"]),
		["line"] as Array[String]
	)
	assert_true(RecruitmentRules._supported_patterns_for("ww1", null, ["laser"]).is_empty(), "bad pattern empty")
	var rng := RecruitmentRules.SplitMix64.new(1916)
	var bad: Dictionary = RecruitmentRules.generate_candidate("bad", "ww1", "volunteer")
	assert_true(bad.has("error"), "bad rng")
	bad = RecruitmentRules.generate_candidate(1, "ww1", "legend")
	assert_true(bad.has("error"), "legend tier")
	bad = RecruitmentRules.generate_candidate(1, "ww1", "founder", [], [], "medic")
	assert_true(bad.has("error"), "founder pattern")
	bad = RecruitmentRules.generate_candidate(1, "ww1", "contractor", [], [], "line", {"pattern_choice": "medic"})
	assert_true(bad.has("error"), "conflict pattern")
	bad = RecruitmentRules.generate_candidate(1, "ww1", "volunteer", [], [], "phantom")
	assert_true(bad.has("error"))
	bad = RecruitmentRules.generate_candidate(1, "ww1", "volunteer", [], [], "", {"supported_patterns": []})
	assert_true(bad.has("error"), "phantom pattern")
	bad = RecruitmentRules.generate_candidate(
		1, "ww1", "volunteer", [], [], "",
		{"identity_catalog": {"origins": {}, "first_names": [], "last_names": [], "nicknames": [], "look": {}}}
	)
	assert_true(bad.has("error"), "identity empty")
	assert_eq(RecruitmentRules.SplitMix64.u64_mod(7, 0), 0)
	var candidate: Dictionary = RecruitmentRules.generate_candidate(
		rng, "ww1", "volunteer", ["Used Name"], ["merc-0000000000000001"], "",
		{"used_nicknames": ["Dusty"], "supported_patterns": ["line", "medic", "signaller"]}
	)
	assert_false(candidate.has("error"))
	assert_ne(str(candidate["name"]), "Used Name")
	assert_ne(str(candidate["nickname"]), "Dusty")
	for tier_id in ["founder", "volunteer", "contractor", "specialist", "renowned"]:
		for seed_index in range(6):
			var seed_value := RecruitmentRules.seed_for(["gd-sweep", tier_id, seed_index])
			var sweep: Dictionary = RecruitmentRules.generate_candidate(
				RecruitmentRules.SplitMix64.new(seed_value),
				"ww1",
				tier_id,
				[],
				[],
				"line" if tier_id == "founder" else ""
			)
			assert_false(sweep.has("error"), "tier sweep should generate")
			assert_true(sweep["traits"].size() >= 2 and sweep["traits"].size() <= 3, "sweep traits %s" % tier_id)
			if tier_id == "renowned":
				assert_eq(sweep["kit"]["mods"].size(), 1)


func test_notice_intake_hire_cycle_and_floor() -> void:
	var company := _company(42)
	assert_false(RecruitmentRules.post_notice(company, "volunteer", ""))
	assert_false(RecruitmentRules.post_notice(company, "renowned", "line"))
	assert_false(RecruitmentRules.post_notice(company, "contractor", "not_a_pattern"))
	assert_true(RecruitmentRules.post_notice(company, "contractor", ""))
	assert_eq(int((company["ledger"] as Dictionary)["funds"]), 80)
	assert_false(RecruitmentRules.post_notice(company, "contractor", "line"))
	var notice: Dictionary = company["notice"] as Dictionary
	assert_true(bool(notice["used"]))
	assert_eq(int(notice["cost"]), 40)
	assert_eq(str(notice["pattern_choice"]), "line")
	assert_eq((notice["candidates"] as Array).size(), 2)
	var hired: Variant = RecruitmentRules.hire_candidate(company, "notice", 0)
	assert_is_not_null(hired)
	assert_eq((company["roster"] as Array).size(), 2)
	assert_true(RecruitmentRules.hire_candidate(company, "notice", 99) == null)
	assert_true(RecruitmentRules.hire_candidate(company, "intake", -1) == null)
	assert_true(RecruitmentRules.hire_candidate(company, "bogus", 0) == null)
	var before := (company["intake"] as Dictionary).duplicate(true)
	RecruitmentRules.roll_intake(company, {})
	assert_eq(company["intake"], before)
	var cycle_before := int(company["cycle"])
	RecruitmentRules.advance_cycle(company, {})
	assert_eq(int(company["cycle"]), cycle_before + 1)
	assert_false(bool((company["notice"] as Dictionary)["used"]))
	assert_eq((company["notice"]["candidates"] as Array).size(), 0)
	# Roster-full guards.
	var full := _company(43)
	while (full["roster"] as Array).size() < 3:
		RecruitmentRules.hire_candidate(full, "intake", 0)
	assert_false(RecruitmentRules.post_notice(full, "contractor", "line"))
	# Emergency floor at zero funds.
	var broke := _company(44)
	broke["roster"] = []
	(broke["intake"] as Dictionary)["candidates"] = []
	(broke["ledger"] as Dictionary)["funds"] = 0
	assert_true(RecruitmentRules.ensure_free_floor(broke, {}))
	assert_eq((broke["intake"]["candidates"] as Array).size(), 3)
	var entries: Array = (broke["ledger"] as Dictionary)["entries"] as Array
	assert_eq(str((entries[entries.size() - 1] as Dictionary)["kind"]), "emergency_volunteer_intake")
	assert_false(RecruitmentRules.ensure_free_floor(broke, {}))


func test_company_settlement_treatment_retirement_and_legacy() -> void:
	var company := _company(1916)
	var founder: Dictionary = (company["roster"] as Array)[0] as Dictionary
	var founder_uuid := str(founder["uuid"])
	var result := CompanyRules.settle_contract(company, _contract(), founder_uuid, {
		"extracted": true, "objectives_completed": true, "optional_complete": true, "downed": true,
	}, ["wire_under_fire"], {})
	assert_eq(str(result["status"]), "extracted")
	assert_eq(int(result["fee"]), 120)
	assert_eq(int(result["optional_bonus"]), 30)
	assert_eq(int(result["payout"]), 150)
	assert_true(bool(result["wounded_after"]))
	assert_eq((result["deeds_earned"] as Array).size(), 5)
	assert_eq((result["field_mod_offer"] as Array).size(), 2)
	assert_true(CompanyRules.treat_wound(company, founder_uuid, {}))
	assert_false(bool(founder["wounded"]))
	assert_false(CompanyRules.treat_wound(company, founder_uuid, {}))
	assert_true(CompanyRules.treat_wound(company, "missing", {}) == false)

	assert_true(CompanyRules.apply_field_mod(company, founder_uuid, "grip"))
	assert_false(CompanyRules.apply_field_mod(company, founder_uuid, "grip"))
	assert_false(CompanyRules.apply_field_mod(company, founder_uuid, "laser"))
	assert_false(CompanyRules.apply_field_mod(company, "missing", "grip"))

	# Field mod offer empty when two mods already installed.
	(founder["kit"] as Dictionary)["mods"] = ["grip", "sight"]
	var with_mods := CompanyRules.settle_contract(
		company, _contract({"id": "hard", "hard": true}), founder_uuid,
		{"extracted": true, "objectives_completed": true, "optional_complete": false}, [], {}
	)
	assert_eq((with_mods["field_mod_offer"] as Array).size(), 0)

	# Killed / gratuity clamp / memorial.
	var death_company := _company(7)
	var death_uuid := str(((death_company["roster"] as Array)[0] as Dictionary)["uuid"])
	(death_company["ledger"] as Dictionary)["funds"] = 5
	var killed := CompanyRules.settle_contract(
		death_company, _contract({"id": "death", "hard": true}), death_uuid,
		{"killed": true, "objectives_completed": true, "optional_complete": true},
		["wire_under_fire"], {}
	)
	assert_eq(str(killed["status"]), "killed")
	assert_eq(int(killed["gratuity"]), 5)
	assert_eq((death_company["roster"] as Array).size(), 0)
	assert_eq((death_company["memorial"] as Array).size(), 1)
	assert_eq((killed["deeds_earned"] as Array).size(), 0)

	var vocab := _company(8)
	var v_merc: Dictionary = (vocab["roster"] as Array)[0] as Dictionary
	var v_uuid := str(v_merc["uuid"])
	vocab["deployed_uuid"] = v_uuid
	var blocked := CompanyRules.retire_merc(vocab, v_uuid, false, {})
	assert_false(bool(blocked["ok"]))
	assert_eq(str(blocked["reason"]), "deployed")
	vocab.erase("deployed_uuid")
	var not_eligible := CompanyRules.retire_merc(vocab, v_uuid, true, {})
	assert_eq(str(not_eligible["reason"]), "not_legend_eligible")
	var veteran := CompanyRules.retire_merc(vocab, v_uuid, false, {})
	assert_true(bool(veteran["ok"]))
	assert_eq(str(veteran["mode"]), "veteran")
	assert_eq(int(veteran["pension"]), 0)
	assert_eq((vocab["veterans"] as Array).size(), 1)
	assert_eq(CompanyRules.retire_merc(vocab, v_uuid, false, {})["reason"], "not_in_roster")

	# Legend retirement.
	var legend_company := _company(9)
	var legend_merc: Dictionary = (legend_company["roster"] as Array)[0] as Dictionary
	var legend_uuid := str(legend_merc["uuid"])
	(legend_merc["record"] as Dictionary)["extracted"] = 3
	(legend_merc["record"] as Dictionary)["hard_extracted"] = 2
	(legend_merc["record"] as Dictionary)["contracts"] = 3
	for deed_id in ["took_strongpoint", "bombed_dugout", "hard_extraction"]:
		(legend_merc["deeds"] as Array).append({
			"deed_id": deed_id, "contract_id": "c", "mission_id": "m",
			"era_id": "ww1", "side": BRITISH, "hard": true,
		})
	var legend := CompanyRules.retire_merc(legend_company, legend_uuid, true, {})
	assert_true(bool(legend["ok"]))
	assert_eq(str(legend["mode"]), "legend")
	assert_eq(int(legend["pension"]), 120)
	assert_eq(str((legend["hall"] as Dictionary)["hall_id"]), "hall-001")
	assert_eq((legend_company["hall_of_fame"] as Array).size(), 1)

	# Legacy sinks.
	var rich := _company(10)
	(rich["ledger"] as Dictionary)["funds"] = 500
	assert_false(CompanyRules.donate_to_fund(rich, 10, {}))
	assert_true(CompanyRules.donate_to_fund(rich, 25, {}))
	assert_eq(CompanyRules.patron_tier(rich, {}), "Well-Wisher")
	assert_true(CompanyRules.donate_to_fund(rich, 25, {}))
	assert_eq(CompanyRules.patron_tier(rich, {}), "Patron")
	assert_true(CompanyRules.donate_to_fund(rich, 50, {}))
	assert_eq(CompanyRules.patron_tier(rich, {}), "Benefactor")
	assert_true(CompanyRules.donate_to_fund(rich, 150, {}))
	assert_eq(CompanyRules.patron_tier(rich, {}), "Grand Benefactor")
	assert_true(CompanyRules.buy_legacy_fixture(rich, "oak_cabinet", {}))
	assert_false(CompanyRules.buy_legacy_fixture(rich, "oak_cabinet", {}))
	assert_false(CompanyRules.buy_legacy_fixture(rich, "unknown", {}))
	var poor := _company(11)
	(poor["ledger"] as Dictionary)["funds"] = 0
	assert_false(CompanyRules.buy_legacy_fixture(poor, "regimental_silver", {}))

	# Serialization helpers.
	var snapshot := CompanyRules.snapshot(rich)
	assert_false(snapshot.has("max_roster"))
	var profile := CompanyRules.to_v4_profile(rich)
	assert_eq(profile["schema"], "janus-company-v1")
	assert_eq(profile["version"], 4)
	assert_true((profile["eras"] as Dictionary).has("ww1"))
	assert_false((profile["company"] as Dictionary).has("active_era_id"))


func test_deeds_rules_direct_branches() -> void:
	var merc := {
		"uuid": "merc-0000000000000004",
		"record": {
			"contracts": 3, "hard_contracts": 2, "extracted": 3,
			"hard_extracted": 2, "downed": 0, "optional_objectives": 0,
		},
		"deeds": [
			{"deed_id": "took_strongpoint"}, {"deed_id": "bombed_dugout"},
			{"deed_id": "hard_extraction"},
		],
	}
	assert_eq(DeedsRules.legend_tier(merc), "LEGEND-ELECT")
	assert_true(DeedsRules.is_legend_eligible(merc))
	assert_eq(int(DeedsRules.veteran_pension(merc)), 40)
	assert_eq(int(DeedsRules.legend_pension(merc)), 120)
	var checklist := DeedsRules.legend_checklist(merc)
	assert_true(bool(checklist["complete"]))
	assert_eq(str(checklist["next"]), "")
	assert_eq(DeedsRules.keepsake_for(merc, 1916), DeedsRules.keepsake_for("merc-0000000000000004", 1916))
	assert_eq(DeedsRules.keepsake_for("merc-1", 5, ["only"]), "only")
	var fresh := {"uuid": "merc-0000000000000005", "record": {"extracted": 0, "hard_extracted": 0}, "deeds": []}
	assert_eq(DeedsRules.legend_tier(fresh), "NONE")
	assert_eq(int(DeedsRules.veteran_pension(fresh)), 0)
	assert_eq(int(DeedsRules.legend_pension(fresh)), 0)
	assert_eq(str(DeedsRules.legend_checklist(fresh)["next"]), "3 more extraction(s)")
	assert_eq(DeedsRules.derive_deeds([], {}, {"extracted": false}), [] as Array[String])
	assert_eq(DeedsRules.derive_deeds([], {}, {"killed": true}), [] as Array[String])
	assert_eq(
		DeedsRules.derive_deeds(["saved_ally"], {}, {"player_count": 2, "mission_kind": ""}),
		["saved_ally"] as Array[String]
	)
	assert_eq(
		DeedsRules.derive_deeds(["saved_ally"], {}, {"player_count": 1}),
		[] as Array[String]
	)
	assert_true(DeedsRules.load_deeds_catalog({"deeds": {"a": {"label": "A"}}}).has("a"))
	assert_true(DeedsRules.load_deeds_catalog({}).has("took_strongpoint"))
