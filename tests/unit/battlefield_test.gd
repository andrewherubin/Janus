extends "res://tests/framework/test_case.gd"

## Deterministic two-sided battlefield rules, LOD runtime and snapshot sync tests.

const MissionScript = preload("res://game/src/ui/mission.gd")
const Rules = preload("res://game/src/rules/battlefield_rules.gd")
const RuntimeScript = preload("res://game/src/ui/battlefield_runtime.gd")


func _layout(mission_id: String = "wwii_patrol") -> Dictionary:
	var content := ContentService.new()
	return content.resolve_mission_layout(mission_id, mission_id, "wwii")


func _step_for(state: Dictionary, seconds: float, delta: float = 0.25) -> Array:
	var events: Array = []
	var steps := int(ceil(seconds / delta))
	for i in range(steps):
		var frame_events: Array = Rules.step(state, delta)
		events.append_array(frame_events)
	return events


func _new_runtime_host(mission_id: String = "wwii_patrol", player_pos: Vector3 = Vector3.ZERO) -> Dictionary:
	var content := ContentService.new()
	var mission: Variant = MissionScript.new()
	mission.name = "Mission"
	mission._mission_def = content.get_mission(mission_id)
	mission._ensure_layout()
	var player := CharacterBody3D.new()
	player.name = "TestPlayer"
	player.position = player_pos
	mission.add_child(player)
	mission._player = player
	mission._build_battlefield()
	return {"mission": mission, "player": player, "runtime": mission._battlefield}


func test_battlefield_spawns_two_factions_in_every_sector_and_crossroads() -> void:
	var layout := _layout("wwii_patrol")
	var state := Rules.build_initial_state(layout, 4242)
	assert_eq((state["hotspots"] as Array).size(), 5, "four mission sectors plus central crossroads")
	assert_eq((state["squads"] as Array).size(), 20)
	assert_eq((state["members"] as Array).size(), 60)
	var hotspot_ids: Array = []
	var faction_members: Dictionary = {}
	for raw_hotspot in state["hotspots"]:
		var hotspot: Dictionary = raw_hotspot
		var hotspot_id := str(hotspot.get("id", ""))
		hotspot_ids.append(hotspot_id)
		faction_members[hotspot_id] = {"allies": 0, "germans": 0}
		var center: Vector3 = hotspot.get("center", Vector3.ZERO)
		var radius := float(hotspot.get("radius", 0.0))
		assert_greater(radius, 20.0)
		assert_true(center.length() < 1024.0)
		for raw_member in state["members"]:
			var member: Dictionary = raw_member
			if str(member.get("hotspot_id", "")) != hotspot_id:
				continue
			var faction := str(member.get("faction", ""))
			faction_members[hotspot_id][faction] = int(faction_members[hotspot_id].get(faction, 0)) + 1
			var pos: Vector3 = member.get("pos", Vector3.ZERO)
			assert_less_equal(Vector2(pos.x - center.x, pos.z - center.z).length(), radius + 0.1)
			assert_less_equal(absf(pos.x), 1000.0)
			assert_less_equal(absf(pos.z), 1000.0)
			assert_true(bool(member.get("alive", false)))
			assert_greater(int(member.get("hp", 0)), 0)
	for site_id in ["village_outskirts", "hill_strongpoint", "supply_depot", "woodland_bridge", "crossroads"]:
		assert_has(hotspot_ids, site_id)
		var counts: Dictionary = faction_members[site_id]
		assert_greater_equal(int(counts.get("allies", 0)), 6, "%s should host an Allied force" % site_id)
		assert_greater_equal(int(counts.get("germans", 0)), 6, "%s should host a German force" % site_id)
	var squad_factions: Dictionary = {}
	for raw_squad in state["squads"]:
		var squad: Dictionary = raw_squad
		assert_true(str(squad.get("faction", "")) in ["allies", "germans"])
		assert_eq(int(squad.get("alive", 0)), 3)
		squad_factions[str(squad.get("faction", ""))] = true
	assert_true(bool(squad_factions.get("allies", false)) and bool(squad_factions.get("germans", false)))
	var summary := Rules.summary(state)
	assert_eq(int(summary.get("total_members", 0)), 60)
	assert_eq(int(summary.get("alive_members", 0)), 60)
	assert_eq((summary.get("hotspots", []) as Array).size(), 5)


func test_seeded_battle_simulation_is_deterministic_and_resolves_casualties() -> void:
	var layout := _layout("wwii_patrol")
	var state_a := Rules.build_initial_state(layout, 777)
	var state_b := Rules.build_initial_state(layout, 777)
	assert_eq(Rules.snapshot(state_a), Rules.snapshot(state_b), "same seed should build identical battle state")
	var events_a := _step_for(state_a, 45.0)
	var events_b := _step_for(state_b, 45.0)
	assert_eq(Rules.snapshot(state_a), Rules.snapshot(state_b), "seeded simulation must stay deterministic")
	assert_eq(events_a.size(), events_b.size())
	var kills_a := 0
	var shots_a := 0
	for raw_event in events_a:
		var event: Dictionary = raw_event
		if str(event.get("type", "")) == "kill":
			kills_a += 1
		elif str(event.get("type", "")) == "shot":
			shots_a += 1
	assert_greater(shots_a, 10, "ambient groups should exchange fire without a player")
	assert_greater(kills_a, 0, "ambient skirmish must resolve real casualties")
	var alive_after := int(Rules.totals(state_a).get("alive", 0))
	assert_less(alive_after, 60, "skirmishes should reduce the living roster")
	assert_less(alive_after, int(Rules.totals(state_a).get("total", 0)) + 1)
	# Different seed changes deterministic placement / battle rolls.
	var other := Rules.build_initial_state(layout, 778)
	assert_ne(Rules.snapshot(other), Rules.snapshot(Rules.build_initial_state(layout, 777)))


func test_battle_continues_in_several_sectors_and_stays_bounded_without_player() -> void:
	var layout := _layout("wwii_patrol")
	var state := Rules.build_initial_state(layout, 2026)
	var initial_positions: Dictionary = {}
	for raw_member in state["members"]:
		var member: Dictionary = raw_member
		initial_positions[int(member.get("id", -1))] = member.get("pos", Vector3.ZERO)
	var events := _step_for(state, 75.0)
	var active_hotspots: Dictionary = {}
	var reinforce_events := 0
	for raw_event in events:
		var event: Dictionary = raw_event
		var kind := str(event.get("type", ""))
		if kind == "shot" or kind == "kill":
			active_hotspots[str(event.get("hotspot_id", ""))] = true
		elif kind == "reinforce":
			reinforce_events += 1
	assert_greater_equal(active_hotspots.size(), 2, "more than one sector should see fighting")
	assert_greater(reinforce_events, 0, "wiped squads should call local replacements")
	var moved_hotspots: Dictionary = {}
	for raw_member in state["members"]:
		var member: Dictionary = raw_member
		var id := int(member.get("id", -1))
		var old_pos: Vector3 = initial_positions.get(id, Vector3.ZERO)
		var new_pos: Vector3 = member.get("pos", Vector3.ZERO)
		if Vector2(new_pos.x - old_pos.x, new_pos.z - old_pos.z).length() > 2.0:
			moved_hotspots[str(member.get("hotspot_id", ""))] = true
	assert_greater_equal(moved_hotspots.size(), 3, "distant sectors should keep moving/fighting independently")
	assert_eq((state["members"] as Array).size(), 60, "member population must stay bounded")
	for raw_member in state["members"]:
		var member: Dictionary = raw_member
		var pos: Vector3 = member.get("pos", Vector3.ZERO)
		assert_less_equal(absf(pos.x), 1000.0)
		assert_less_equal(absf(pos.z), 1000.0)
	assert_greater(float(state.get("sim_time", 0.0)), 70.0)


func test_control_can_flip_and_squad_reinforcements_recover_wiped_force() -> void:
	var layout := _layout("wwii_patrol")
	var state := Rules.build_initial_state(layout, 99)
	var target_index := Rules.hotspot_index_for_id(state, "hill_strongpoint")
	assert_greater_equal(target_index, 0)
	var hotspot_before: Dictionary = state["hotspots"][target_index]
	hotspot_before["control"] = "germans"
	hotspot_before["germans_progress"] = 0.0
	hotspot_before["allies_progress"] = 0.0
	var wiped_members := 0
	for raw_member in state["members"]:
		var member: Dictionary = raw_member
		if str(member.get("hotspot_id", "")) == "hill_strongpoint" and str(member.get("faction", "")) == "germans":
			member["alive"] = false
			member["hp"] = 0
			wiped_members += 1
	assert_greater_equal(wiped_members, 6)
	var events := _step_for(state, 10.0)
	var control_event := false
	for raw_event in events:
		var event: Dictionary = raw_event
		if str(event.get("type", "")) == "control" and str(event.get("hotspot_id", "")) == "hill_strongpoint":
			control_event = true
			assert_eq(str(event.get("control", "")), "allies")
			assert_eq(str(event.get("previous", "")), "germans")
	assert_true(control_event, "uncontested presence should flip sector control after capture time")
	assert_eq(str((state["hotspots"][target_index] as Dictionary).get("control", "")), "allies")
	var reinforce_after := _step_for(state, 40.0)
	var reinforced := false
	for raw_event in reinforce_after:
		var event: Dictionary = raw_event
		if str(event.get("type", "")) == "reinforce" and str(event.get("hotspot_id", "")) == "hill_strongpoint":
			reinforced = true
	assert_true(reinforced, "wiped squads should regroup with local replacements")


func test_battlefield_snapshot_round_trip_and_identical_continuation() -> void:
	var layout := _layout("wwii_strongpoint")
	var host := Rules.build_initial_state(layout, 551)
	var client := Rules.build_initial_state(layout, 551)
	_step_for(host, 18.0)
	var snapshot_data := Rules.snapshot(host)
	Rules.apply_snapshot(client, snapshot_data)
	assert_eq(Rules.snapshot(client), Rules.snapshot(host), "snapshot apply should reproduce host state")
	var host_events := _step_for(host, 12.0)
	var client_events := _step_for(client, 12.0)
	assert_eq(Rules.snapshot(client), Rules.snapshot(host), "applied snapshot should continue identically")
	assert_eq(host_events.size(), client_events.size())
	Rules.apply_snapshot(client, {})
	var before := Rules.snapshot(client)
	Rules.apply_snapshot(client, {})
	assert_eq(Rules.snapshot(client), before, "empty snapshots must not mutate state")


func test_runtime_lod_activates_nearby_sector_actors_and_cleans_up() -> void:
	var layout := _layout("wwii_patrol")
	var village_site: Dictionary = (layout.get("sites_by_id", {}) as Dictionary).get("village_outskirts", {})
	var hill_site: Dictionary = (layout.get("sites_by_id", {}) as Dictionary).get("hill_strongpoint", {})
	var village_center: Vector3 = village_site.get("center", Vector3.ZERO)
	var hill_center: Vector3 = hill_site.get("center", Vector3.ZERO)
	var pair := _new_runtime_host("wwii_patrol", village_center)
	var mission: Variant = pair["mission"]
	var player: Node3D = pair["player"]
	var runtime = pair["runtime"]
	assert_is_not_null(runtime)
	assert_true(runtime.has_state())
	runtime.update(0.1)
	assert_true(runtime.active_sector_ids().has("village_outskirts"))
	assert_false(runtime.active_sector_ids().has("hill_strongpoint"))
	assert_greater(runtime.active_actor_count(), 0)
	assert_less_equal(runtime.active_actor_count(), int(RuntimeScript.MAX_ACTIVE_ACTORS))
	var initial_actor_ids: Array = runtime.active_actor_member_ids().duplicate()
	assert_greater(initial_actor_ids.size(), 0)
	var first_node: Node3D = runtime.actor_node(int(initial_actor_ids[0]))
	assert_is_not_null(first_node)
	if first_node != null:
		assert_less_equal(absf(first_node.position.y - (mission._terrain_height(first_node.position.x, first_node.position.z) + RuntimeScript.ACTOR_GROUND_Y)), 0.01)
		assert_greater(first_node.get_child_count(), 0)
	# Step the runtime and verify distant sectors still simulate while only local actors exist.
	var state_before: Dictionary = Rules.snapshot(runtime.state_ref())
	runtime.update(2.0)
	var state_after: Dictionary = Rules.snapshot(runtime.state_ref())
	assert_ne(state_after, state_before, "host runtime should keep simulating the whole battlefield")
	assert_less_equal(runtime.active_actor_count(), int(RuntimeScript.MAX_ACTIVE_ACTORS))
	# Approach another sector: old actors deactivate and new sector actors stream in.
	player.position = hill_center
	runtime.update(0.1)
	assert_true(runtime.active_sector_ids().has("hill_strongpoint"))
	assert_false(runtime.active_sector_ids().has("village_outskirts"))
	assert_less_equal(runtime.active_actor_count(), int(RuntimeScript.MAX_ACTIVE_ACTORS))
	for member_id in initial_actor_ids:
		if runtime._actors.has(int(member_id)):
			assert_ne(str((runtime._actors[int(member_id)] as Dictionary).get("hotspot_id", "")), "village_outskirts")
	# Move far from every hotspot: all actor nodes are cleaned up and far hotspots sleep.
	player.position = Vector3(980.0, 0.0, 980.0)
	runtime.update(0.1)
	assert_eq(runtime.active_actor_count(), 0, "far player should deactivate all rendered battle actors")
	assert_eq(runtime.active_sector_ids().size(), 0)
	assert_eq(runtime.sim_active_sector_ids().size(), 0, "far/unseen sectors should not be simulated")
	var state_far_before: Dictionary = Rules.snapshot(runtime.state_ref())
	runtime.update(3.0)
	assert_eq(Rules.snapshot(runtime.state_ref()), state_far_before, "far/unseen hotspots must not advance while sleeping")
	mission.free()


func test_runtime_visibility_gates_simulation_and_actors_with_hysteresis() -> void:
	var layout := _layout("wwii_patrol")
	var hill_site: Dictionary = (layout.get("sites_by_id", {}) as Dictionary).get("hill_strongpoint", {})
	var hill_center: Vector3 = hill_site.get("center", Vector3.ZERO)
	var pair := _new_runtime_host("wwii_patrol", Vector3(-300.0, 0.0, -760.0))
	var mission: Variant = pair["mission"]
	var player: Node3D = pair["player"]
	var runtime = pair["runtime"]
	var camera := Camera3D.new()
	camera.fov = 75.0
	camera.position = player.position + Vector3(0.0, 1.4, 0.0)
	mission.add_child(camera)
	mission._camera = camera
	var to_hill := hill_center - player.position
	to_hill.y = 0.0
	camera.rotation = Basis.looking_at(to_hill.normalized(), Vector3.UP).get_euler()
	runtime.update(0.1)
	assert_true(runtime.sim_active_sector_ids().has("hill_strongpoint"), "sector in front of the camera within view range should simulate")
	assert_false(runtime.sim_active_sector_ids().has("village_outskirts"), "distant off-camera sector should sleep")
	assert_false(runtime.sim_active_sector_ids().has("crossroads"), "unrelated distant sector should sleep")
	var before: Dictionary = Rules.snapshot(runtime.state_ref())
	var village_before: Array = []
	var hill_before: Array = []
	for raw_member in before["members"]:
		var member: Dictionary = raw_member
		if str(member.get("hotspot_id", "")) == "village_outskirts":
			village_before.append(member.duplicate(true))
		elif str(member.get("hotspot_id", "")) == "hill_strongpoint":
			hill_before.append(member.duplicate(true))
	runtime.update(2.0)
	var after: Dictionary = Rules.snapshot(runtime.state_ref())
	var village_after: Array = []
	var hill_after: Array = []
	for raw_member in after["members"]:
		var member2: Dictionary = raw_member
		if str(member2.get("hotspot_id", "")) == "village_outskirts":
			village_after.append(member2.duplicate(true))
		elif str(member2.get("hotspot_id", "")) == "hill_strongpoint":
			hill_after.append(member2.duplicate(true))
	assert_eq(village_after, village_before, "inactive far sector members must stay frozen")
	assert_ne(hill_after, hill_before, "visible sector should keep fighting")
	# Turning away from the far (outside nearby radius) sector lets it sleep.
	player.position = Vector3(-300.0, 0.0, -760.0)
	camera.position = player.position + Vector3(0.0, 1.4, 0.0)
	camera.rotation = Basis.looking_at(-to_hill.normalized(), Vector3.UP).get_euler()
	var state_before_sleep: Dictionary = Rules.snapshot(runtime.state_ref())
	runtime.update(0.1)
	assert_false(runtime.sim_active_sector_ids().has("hill_strongpoint"), "visible sector far from player should sleep once out of view")
	assert_eq(runtime.active_actor_count(), 0, "far sleeping sector should not keep rendered actors")
	runtime.update(3.0)
	assert_eq(Rules.snapshot(runtime.state_ref()), state_before_sleep, "sleeping sector state must remain frozen")
	# A nearby sector still simulates when the player looks away (audio/proximity activation).
	player.position = hill_center
	runtime.update(0.1)
	assert_true(runtime.sim_active_sector_ids().has("hill_strongpoint"), "nearby sector stays simulated even when facing away")
	assert_greater(runtime.active_actor_count(), 0)
	mission.free()


func test_rules_step_subset_is_deterministic_and_network_compatible() -> void:
	var layout := _layout("wwii_patrol")
	var state_a := Rules.build_initial_state(layout, 909)
	var state_b := Rules.build_initial_state(layout, 909)
	var active := ["village_outskirts"]
	var events_a: Array = []
	var events_b: Array = []
	for i in range(40):
		events_a.append_array(Rules.step_subset(state_a, 0.25, active))
		events_b.append_array(Rules.step_subset(state_b, 0.25, active))
	assert_eq(Rules.snapshot(state_a), Rules.snapshot(state_b), "subset stepping must stay deterministic")
	assert_eq(events_a.size(), events_b.size())
	assert_greater(events_a.size(), 0, "active sector should see combat events")
	for raw_event in events_a:
		assert_eq(str((raw_event as Dictionary).get("hotspot_id", "")), "village_outskirts", "subset events must belong to active sectors")
	var before_inactive: Dictionary = Rules.snapshot(state_a)
	var village_index := Rules.hotspot_index_for_id(state_a, "village_outskirts")
	var hill_index := Rules.hotspot_index_for_id(state_a, "hill_strongpoint")
	var hill_hotspot: Dictionary = (before_inactive["hotspots"] as Array)[hill_index]
	var hill_alive_progress := float(hill_hotspot.get("allies_progress", 0.0))
	assert_eq(Rules.step_subset(state_a, 5.0, []), [], "empty active subset must not advance or emit events")
	var inactive_snapshot: Dictionary = Rules.snapshot(state_a)
	for raw_member in inactive_snapshot["members"]:
		var member: Dictionary = raw_member
		if str(member.get("hotspot_id", "")) == "hill_strongpoint":
			assert_eq(member, ((before_inactive["members"] as Array)[int(member.get("id", 0))] as Dictionary), "inactive member must stay frozen")
	assert_in_delta(float((inactive_snapshot["hotspots"] as Array)[hill_index].get("allies_progress", 0.0)), hill_alive_progress, 0.0001)
	assert_true(village_index >= 0)
	# Host snapshots of subset-stepped state remain compatible with client apply.
	var net := Rules.net_snapshot(state_a)
	var client := Rules.build_initial_state(layout, 909)
	Rules.apply_net_snapshot(client, net)
	assert_eq(Rules.net_snapshot(client), net, "client apply must round-trip subset-stepped host snapshots")
	for i in range(8):
		Rules.step_subset(state_a, 0.25, active)
	assert_eq(Rules.net_snapshot(client), net, "client must not simulate on its own")


func test_runtime_client_applies_host_snapshots_without_simulating() -> void:
	var pair := _new_runtime_host("wwii_patrol", Vector3(-560.0, 0.0, 520.0))
	var mission: Variant = pair["mission"]
	var runtime = pair["runtime"]
	var client_state := Rules.build_initial_state(mission._ensure_layout(), mission._battlefield_seed())
	_step_for(client_state, 20.0)
	var net_snapshot := Rules.net_snapshot(client_state)
	runtime._authority = false
	runtime.apply_net_snapshot(net_snapshot)
	assert_eq(Rules.net_snapshot(runtime.state_ref()), net_snapshot)
	var before := Rules.net_snapshot(runtime.state_ref())
	runtime.update(4.0)
	assert_eq(Rules.net_snapshot(runtime.state_ref()), before, "client runtime must not step authoritative rules")
	runtime.update(0.1)
	assert_less_equal(runtime.active_actor_count(), int(RuntimeScript.MAX_ACTIVE_ACTORS))
	runtime.apply_net_snapshot({})
	assert_eq(Rules.net_snapshot(runtime.state_ref()), before, "empty snapshot apply is a no-op")
	mission.free()


func test_runtime_corpse_budget_and_visual_events_are_capped() -> void:
	var pair := _new_runtime_host("wwii_patrol", Vector3(-560.0, 0.0, 520.0))
	var mission: Variant = pair["mission"]
	var runtime = pair["runtime"]
	runtime.update(0.1)
	assert_greater(runtime.active_actor_count(), 0)
	var before_shots: int = runtime.shots_seen
	for i in range(8):
		runtime.update(2.0)
	assert_greater_equal(runtime.shots_seen, before_shots)
	assert_less_equal(runtime.corpse_count(), int(RuntimeScript.MAX_CORPSES))
	assert_less_equal(runtime.active_actor_count(), int(RuntimeScript.MAX_ACTIVE_ACTORS))
	assert_greater(runtime.sector_status_text().length(), 0)
	mission.free()
