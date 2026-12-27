class_name BattlefieldRules
extends RefCounted

## Deterministic two-sided battlefield simulation rules (engine-independent).
## Each map sector plus the central crossroads hosts persistent Allied and
## German squads that trade fire, take casualties, regroup with local
## replacements and contest sector control without any player involvement.

const TICK_SECONDS := 0.25
const MAX_SUBSTEPS := 4
const SQUAD_SIZE := 3
const SQUADS_PER_FACTION_PER_SECTOR := 2
const VISION_RANGE := 46.0
const FIRE_RANGE := 34.0
const PREFERRED_RANGE := 19.0
const MOVE_SPEED_ADVANCE := 1.9
const MOVE_SPEED_COMBAT := 1.25
const WITHDRAW_SPEED := 2.0
const FIRE_INTERVAL_BASE := 1.15
const FIRE_INTERVAL_JITTER := 0.85
const CAPTURE_SECONDS := 8.0
const CAPTURE_DECAY_RATE := 0.18
const SQUAD_RESPAWN_SECONDS := 32.0
const WITHDRAW_MORALE := 0.3
const RALLY_MORALE := 0.5
const MORALE_LOSS_PER_CASUALTY := 0.28
const MAP_EDGE_MARGIN := 24.0
const VIEW_ACTIVATION_RADIUS := 205.0
const VIEW_RELEASE_HYSTERESIS := 45.0
const VIEW_RANGE := 340.0
const MIN_COMBAT_RADIUS := 52.0
const MAX_COMBAT_RADIUS := 110.0
const CROSSROADS_RADIUS := 96.0
const KEY_ANCHOR_CLEARANCE := 9.0
const FACTION_STATS := {
	"allies": {
		"health": 55,
		"armor": 1,
		"damage": 12,
		"fire_interval": 1.2,
	},
	"germans": {
		"health": 62,
		"armor": 2,
		"damage": 14,
		"fire_interval": 1.35,
	},
}
const ROLE_HOLD := "hold"
const ROLE_PATROL := "patrol"
const ROLE_ASSAULT := "assault"
const FACTION_ALLIES := "allies"
const FACTION_GERMANS := "germans"
const CONTROL_CONTESTED := "contested"


static func _rng_next(state: Dictionary) -> float:
	var value := int(state.get("rng_state", 1))
	value = (value * 1103515245 + 12345) & 0x7fffffff
	state["rng_state"] = value
	return float(value >> 8) / 16777216.0


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func _flat_dir(from_pos: Vector3, to_pos: Vector3) -> Vector3:
	var delta := to_pos - from_pos
	delta.y = 0.0
	return delta


static func _facing_for_dir(dir: Vector3, fallback: float = 0.0) -> float:
	if Vector2(dir.x, dir.z).length() < 0.001:
		return fallback
	return atan2(dir.x, dir.z)


static func _stats_for(faction: String) -> Dictionary:
	return FACTION_STATS.get(faction, FACTION_STATS[FACTION_ALLIES])


static func _collect_key_anchors(layout: Dictionary) -> Array:
	var anchors: Array = []
	for raw_site in layout.get("sites", []):
		if typeof(raw_site) != TYPE_DICTIONARY:
			continue
		var site: Dictionary = raw_site
		anchors.append(site.get("center", Vector3.ZERO))
		anchors.append(site.get("staging_center", Vector3.ZERO))
		anchors.append(site.get("extraction", Vector3.ZERO))
		for key in ["insertion", "objectives", "enemy_spawns", "reinforcement_spawns"]:
			for raw_pos in site.get(key, []):
				anchors.append(raw_pos)
	return anchors


static func _point_too_close(pos: Vector3, anchors: Array, min_clear: float) -> bool:
	for raw in anchors:
		if typeof(raw) != TYPE_VECTOR3:
			continue
		var anchor: Vector3 = raw
		if _flat_distance(pos, anchor) < min_clear:
			return true
	return false


static func _safe_point(
	center: Vector3,
	radius: float,
	base_angle: float,
	anchors: Array,
	map_limit: float,
	min_clear: float = KEY_ANCHOR_CLEARANCE
) -> Vector3:
	var configured_radius := clampf(radius, 2.0, 200.0)
	var attempt := 0
	while attempt < 16:
		var angle := base_angle + float(attempt) * 0.41
		var ring_radius := configured_radius - float(attempt % 4) * 1.7
		if ring_radius < 2.0:
			ring_radius = 2.0
		var x := center.x + cos(angle) * ring_radius
		var z := center.z + sin(angle) * ring_radius
		x = clampf(x, -map_limit, map_limit)
		z = clampf(z, -map_limit, map_limit)
		var candidate := Vector3(x, 0.0, z)
		if min_clear <= 0.0 or not _point_too_close(candidate, anchors, min_clear):
			return candidate
		attempt += 1
	return Vector3(clampf(center.x + configured_radius, -map_limit, map_limit), 0.0, clampf(center.z, -map_limit, map_limit))


static func _squad_roles(control: String, faction: String) -> Array:
	if control == CONTROL_CONTESTED:
		return [ROLE_HOLD, ROLE_ASSAULT]
	if control == faction:
		return [ROLE_HOLD, ROLE_PATROL]
	return [ROLE_ASSAULT, ROLE_ASSAULT]


static func build_initial_state(layout: Dictionary, seed_value: int = 1337) -> Dictionary:
	var map_limit := maxf(32.0, float(layout.get("half_extent", 512.0)) - MAP_EDGE_MARGIN)
	var state := {
		"version": 1,
		"seed": seed_value,
		"rng_state": (seed_value * 2654435761 + 1013904223) & 0x7fffffff,
		"sim_time": 0.0,
		"accumulator": 0.0,
		"hotspots": [],
		"squads": [],
		"members": [],
		"next_squad_id": 0,
		"next_member_id": 0,
		"map_limit": map_limit,
	}
	if int(state["rng_state"]) == 0:
		state["rng_state"] = 1
	var anchors := _collect_key_anchors(layout)
	var sites: Array = []
	for raw_site in layout.get("sites", []):
		if typeof(raw_site) == TYPE_DICTIONARY:
			sites.append(raw_site)
	if sites.is_empty():
		var site_fallback: Variant = layout.get("site", {})
		if typeof(site_fallback) == TYPE_DICTIONARY and not (site_fallback as Dictionary).is_empty():
			sites.append(site_fallback)
	sites.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("id", "")) < str(b.get("id", ""))
	)
	var mission_site_id := str(layout.get("site_id", ""))
	var non_mission_site_index := 0
	for raw_site in sites:
		var site: Dictionary = raw_site
		var site_id := str(site.get("id", "site"))
		var center: Vector3 = site.get("center", Vector3.ZERO)
		center.y = 0.0
		var combat_radius := clampf(float(site.get("radius", 72.0)) * 0.38, MIN_COMBAT_RADIUS, MAX_COMBAT_RADIUS)
		var control := CONTROL_CONTESTED
		if site_id != mission_site_id:
			control = FACTION_ALLIES if non_mission_site_index % 2 == 0 else FACTION_GERMANS
			non_mission_site_index += 1
		var hotspot := _make_hotspot(
			site_id,
			str(site.get("name", site_id)),
			"site",
			center,
			combat_radius,
			control
		)
		state["hotspots"].append(hotspot)
	var crossroads_raw: Dictionary = layout.get("crossroads", {}) if typeof(layout.get("crossroads", {})) == TYPE_DICTIONARY else {}
	var crossroads_center: Vector3 = crossroads_raw.get("center", Vector3.ZERO)
	crossroads_center.y = 0.0
	state["hotspots"].append(_make_hotspot(
		"crossroads",
		str(crossroads_raw.get("name", "Crossroads")),
		"crossroads",
		crossroads_center,
		CROSSROADS_RADIUS,
		CONTROL_CONTESTED
	))
	for hotspot_index in range(state["hotspots"].size()):
		var hotspot: Dictionary = state["hotspots"][hotspot_index]
		var hotspot_center: Vector3 = hotspot["center"]
		var hotspot_radius := float(hotspot["radius"])
		var hotspot_control := str(hotspot["control"])
		var hotspot_angle_seed := _rng_next(state) * TAU
		for faction in [FACTION_ALLIES, FACTION_GERMANS]:
			var roles := _squad_roles(hotspot_control, faction)
			var faction_phase := 0.0 if faction == FACTION_ALLIES else 0.5
			for role_index in range(roles.size()):
				var role := str(roles[role_index])
				_create_squad(
					state,
					hotspot_index,
					faction,
					role,
					hotspot_center,
					hotspot_radius,
					faction_phase + hotspot_angle_seed + float(role_index) * 1.15,
					anchors,
					map_limit
				)
	return state


static func _make_hotspot(
	id: String,
	name: String,
	kind: String,
	center: Vector3,
	radius: float,
	control: String
) -> Dictionary:
	return {
		"id": id,
		"name": name,
		"kind": kind,
		"center": center,
		"radius": radius,
		"control": control,
		"allies_progress": 0.0,
		"germans_progress": 0.0,
		"allies_alive": 0,
		"germans_alive": 0,
		"intensity": 0.0,
		"flip_count": 0,
	}


static func _create_squad(
	state: Dictionary,
	hotspot_index: int,
	faction: String,
	role: String,
	center: Vector3,
	hotspot_radius: float,
	base_angle: float,
	anchors: Array,
	map_limit: float
) -> void:
	var stats := _stats_for(faction)
	var squad_id := int(state["next_squad_id"])
	state["next_squad_id"] = squad_id + 1
	var hotspot: Dictionary = state["hotspots"][hotspot_index]
	var home_ring := hotspot_radius * 0.42
	var post_ring := hotspot_radius * 0.42
	if role == ROLE_ASSAULT:
		home_ring = hotspot_radius * 0.88
		post_ring = hotspot_radius * 0.30
	elif role == ROLE_PATROL:
		home_ring = hotspot_radius * 0.52
		post_ring = hotspot_radius * 0.52
	var squad := {
		"id": squad_id,
		"faction": faction,
		"hotspot_index": hotspot_index,
		"hotspot_id": str(hotspot["id"]),
		"role": role,
		"state": ROLE_ASSAULT if role == ROLE_ASSAULT else ROLE_HOLD,
		"home": center,
		"target": center,
		"alive": SQUAD_SIZE,
		"max_members": SQUAD_SIZE,
		"morale": 1.0,
		"respawn_timer": -1.0,
		"wave": 0,
		"phase": _rng_next(state) * TAU,
	}
	var first_home := Vector3.ZERO
	for slot in range(SQUAD_SIZE):
		var slot_angle := base_angle + float(slot) * (TAU / float(SQUAD_SIZE)) * 0.62
		var home_point := _safe_point(center, home_ring, slot_angle, anchors, map_limit)
		var post_point := _safe_point(center, post_ring, slot_angle + 0.35, anchors, map_limit)
		if role == ROLE_HOLD or role == ROLE_PATROL:
			post_point = home_point
		if slot == 0:
			first_home = home_point
		var max_hp := int(stats["health"])
		var member_id := int(state["next_member_id"])
		state["next_member_id"] = member_id + 1
		state["members"].append({
			"id": member_id,
			"squad_id": squad_id,
			"faction": faction,
			"hotspot_index": hotspot_index,
			"hotspot_id": str(hotspot["id"]),
			"slot": slot,
			"pos": home_point,
			"home": home_point,
			"post": post_point,
			"hp": max_hp,
			"max_hp": max_hp,
			"armor": int(stats["armor"]),
			"damage": int(stats["damage"]),
			"alive": true,
			"state": ROLE_HOLD,
			"facing": slot_angle + PI,
			"fire_timer": _rng_next(state) * 1.1,
		})
	squad["home"] = first_home
	state["squads"].append(squad)


static func step(state: Dictionary, delta: float) -> Array:
	return _advance(state, delta, null)


static func step_subset(state: Dictionary, delta: float, active_hotspot_ids: Array) -> Array:
	if state.is_empty():
		return []
	var filter := {}
	for raw_id in active_hotspot_ids:
		var hotspot_index := hotspot_index_for_id(state, str(raw_id))
		if hotspot_index >= 0:
			filter[hotspot_index] = true
	if filter.is_empty():
		return []
	return _advance(state, delta, filter)


static func _advance(state: Dictionary, delta: float, active_filter: Variant) -> Array:
	var events: Array = []
	if state.is_empty():
		return events
	var safe_delta := clampf(delta, 0.0, 1.0)
	if safe_delta <= 0.0:
		return events
	state["accumulator"] = float(state.get("accumulator", 0.0)) + safe_delta
	var steps := 0
	while float(state["accumulator"]) >= TICK_SECONDS - 0.000001 and steps < MAX_SUBSTEPS:
		state["accumulator"] = float(state["accumulator"]) - TICK_SECONDS
		steps += 1
		_tick(state, TICK_SECONDS, events, active_filter)
	if steps >= MAX_SUBSTEPS:
		state["accumulator"] = 0.0
	return events


static func _hotspot_active(active_filter: Variant, hotspot_index: int) -> bool:
	if active_filter == null:
		return true
	return (active_filter as Dictionary).has(hotspot_index)


static func _tick(state: Dictionary, dt: float, events: Array, active_filter: Variant = null) -> void:
	state["sim_time"] = float(state.get("sim_time", 0.0)) + dt
	var sim_time := float(state["sim_time"])
	var members: Array = state["members"]
	var squads: Array = state["squads"]
	var hotspots: Array = state["hotspots"]
	var shots_by_hotspot: Dictionary = {}
	for squad in squads:
		if not _hotspot_active(active_filter, int(squad.get("hotspot_index", -1))):
			continue
		var alive_count := int(squad.get("alive", 0))
		if alive_count <= 0:
			var respawn_timer := float(squad.get("respawn_timer", -1.0))
			if respawn_timer < 0.0:
				squad["respawn_timer"] = SQUAD_RESPAWN_SECONDS
			else:
				respawn_timer -= dt
				if respawn_timer <= 0.0:
					_respawn_squad(state, squad, events)
				else:
					squad["respawn_timer"] = respawn_timer
		else:
			var morale := clampf(float(squad.get("morale", 1.0)), 0.0, 1.0)
			if str(squad.get("state", "")) == "withdraw":
				var squad_home: Vector3 = squad.get("home", Vector3.ZERO)
				var moved := false
				for member in members:
					if int(member.get("squad_id", -1)) == int(squad["id"]) and bool(member.get("alive", false)):
						if _flat_distance(member.get("pos", Vector3.ZERO), squad_home) > 4.0:
							moved = true
							break
				if not moved:
					morale = clampf(morale + dt * 0.12, 0.0, 1.0)
					if morale >= RALLY_MORALE:
						squad["state"] = "engage"
				squad["morale"] = morale
	for member in members:
		if not bool(member.get("alive", false)):
			continue
		var member_hotspot := int(member.get("hotspot_index", -1))
		if not _hotspot_active(active_filter, member_hotspot):
			continue
		var fire_timer := maxf(0.0, float(member.get("fire_timer", 0.0)) - dt)
		member["fire_timer"] = fire_timer
		var squad: Dictionary = squads[int(member.get("squad_id", 0))]
		var hotspot_index := member_hotspot
		var hotspot: Dictionary = hotspots[hotspot_index]
		var target := _nearest_enemy(member, members, active_filter)
		var position: Vector3 = member.get("pos", Vector3.ZERO)
		if target.is_empty():
			if str(squad.get("role", "")) == ROLE_ASSAULT or str(hotspot.get("control", "")) != str(member.get("faction", "")):
				var post: Vector3 = member.get("post", hotspot.get("center", Vector3.ZERO))
				var to_post := _flat_dir(position, post)
				var post_dist := to_post.length()
				var desired := Vector3.ZERO
				if post_dist > 2.5:
					desired = to_post / post_dist * MOVE_SPEED_ADVANCE
					member["state"] = "advance"
					member["facing"] = _facing_for_dir(to_post, float(member.get("facing", 0.0)))
				else:
					var orbit_angle := sim_time * 0.55 + float(member.get("id", 0)) * 1.7
					var orbit_target := post + Vector3(cos(orbit_angle), 0.0, sin(orbit_angle)) * 2.4
					var to_orbit := _flat_dir(position, orbit_target)
					if to_orbit.length() > 0.2:
						desired = to_orbit.normalized() * 0.65
					member["state"] = ROLE_HOLD
					member["facing"] = _facing_for_dir(to_orbit, float(member.get("facing", 0.0)))
				_apply_movement(member, desired, dt, hotspot, state)
			else:
				var home: Vector3 = member.get("home", position)
				var to_home := _flat_dir(position, home)
				var home_dist := to_home.length()
				var desired := Vector3.ZERO
				if home_dist > 2.0:
					desired = to_home / home_dist * 1.35
					member["facing"] = _facing_for_dir(to_home, float(member.get("facing", 0.0)))
				elif str(squad.get("role", "")) == ROLE_PATROL:
					var patrol_angle := sim_time * 0.35 + float(squad.get("phase", 0.0)) + float(member.get("slot", 0)) * 1.3
					var patrol_target := home + Vector3(cos(patrol_angle), 0.0, sin(patrol_angle)) * 4.2
					var to_patrol := _flat_dir(position, patrol_target)
					if to_patrol.length() > 0.25:
						desired = to_patrol.normalized() * 0.9
						member["facing"] = _facing_for_dir(to_patrol, float(member.get("facing", 0.0)))
				else:
					var sway := sin(sim_time * 0.4 + float(member.get("id", 0)) * 1.1) * 0.18
					desired = Vector3(cos(float(member.get("facing", 0.0))) * sway, 0.0, -sin(float(member.get("facing", 0.0))) * sway)
				member["state"] = ROLE_HOLD
				_apply_movement(member, desired, dt, hotspot, state)
			continue
		var to_target := _flat_dir(position, target.get("pos", Vector3.ZERO))
		var dist := to_target.length()
		var dir := to_target / dist if dist > 0.001 else Vector3.ZERO
		member["state"] = "engage"
		if str(squad.get("state", "")) == "withdraw":
			member["state"] = "withdraw"
		member["facing"] = _facing_for_dir(dir, float(member.get("facing", 0.0)))
		var strafe_sign := 1.0 if int(member.get("id", 0)) % 2 == 0 else -1.0
		var strafe := Vector3(-dir.z, 0.0, dir.x) * strafe_sign
		var desired := Vector3.ZERO
		if str(squad.get("state", "")) == "withdraw":
			var retreat_home: Vector3 = squad.get("home", hotspot.get("center", Vector3.ZERO))
			var to_retreat := _flat_dir(position, retreat_home)
			if to_retreat.length() > 0.2:
				desired = to_retreat.normalized() * WITHDRAW_SPEED
		elif dist > PREFERRED_RANGE + 4.0:
			desired = dir * MOVE_SPEED_COMBAT + strafe * 0.3
		elif dist < PREFERRED_RANGE - 7.0:
			desired = -dir * MOVE_SPEED_COMBAT * 0.85 + strafe * 0.35
		else:
			var weave := sin(sim_time * 1.1 + float(member.get("id", 0)) * 0.9) * 0.18
			desired = strafe * 0.75 + dir * weave
		_apply_movement(member, desired, dt, hotspot, state)
		if dist <= FIRE_RANGE and float(member.get("fire_timer", 0.0)) <= 0.0:
			var stats := _stats_for(str(member.get("faction", FACTION_ALLIES)))
			var interval := float(stats.get("fire_interval", FIRE_INTERVAL_BASE))
			member["fire_timer"] = interval + _rng_next(state) * FIRE_INTERVAL_JITTER
			var chance := clampf(0.58 - dist * 0.006, 0.2, 0.55)
			var hit := _rng_next(state) < chance
			var damage := 0
			var killed := false
			if hit:
				var target_armor := int(target.get("armor", 1))
				damage = maxi(2, int(member.get("damage", 12)) - target_armor * 2 + int(_rng_next(state) * 4.0))
				target["hp"] = maxi(0, int(target.get("hp", 1)) - damage)
				if int(target["hp"]) <= 0:
					target["alive"] = false
					target["state"] = "down"
					killed = true
			var shot_event := {
				"type": "shot",
				"faction": str(member.get("faction", "")),
				"from": position,
				"to": target.get("pos", Vector3.ZERO),
				"hit": hit,
				"damage": damage,
				"killer_id": int(member.get("id", -1)),
				"target_id": int(target.get("id", -1)),
				"hotspot_id": str(member.get("hotspot_id", "")),
				"killed": killed,
			}
			events.append(shot_event)
			shots_by_hotspot[hotspot_index] = int(shots_by_hotspot.get(hotspot_index, 0)) + 1
			if killed:
				var victim_squad: Dictionary = squads[int(target.get("squad_id", 0))]
				var victim_morale := clampf(float(victim_squad.get("morale", 1.0)) - MORALE_LOSS_PER_CASUALTY, 0.0, 1.0)
				victim_squad["morale"] = victim_morale
				if victim_morale <= WITHDRAW_MORALE and str(victim_squad.get("role", "")) == ROLE_ASSAULT:
					victim_squad["state"] = "withdraw"
				var shooter_squad: Dictionary = squads[int(member.get("squad_id", 0))]
				shooter_squad["morale"] = clampf(float(shooter_squad.get("morale", 1.0)) + 0.04, 0.0, 1.0)
				events.append({
					"type": "kill",
					"victim_id": int(target.get("id", -1)),
					"victim_faction": str(target.get("faction", "")),
					"killer_id": int(member.get("id", -1)),
					"killer_faction": str(member.get("faction", "")),
					"hotspot_id": str(member.get("hotspot_id", "")),
					"pos": target.get("pos", Vector3.ZERO),
				})
	for squad in squads:
		if not _hotspot_active(active_filter, int(squad.get("hotspot_index", -1))):
			continue
		squad["alive"] = 0
	for member in members:
		if not _hotspot_active(active_filter, int(member.get("hotspot_index", -1))):
			continue
		if bool(member.get("alive", false)):
			var squad: Dictionary = squads[int(member.get("squad_id", 0))]
			squad["alive"] = int(squad.get("alive", 0)) + 1
	for squad in squads:
		if not _hotspot_active(active_filter, int(squad.get("hotspot_index", -1))):
			continue
		if int(squad.get("alive", 0)) <= 0 and float(squad.get("respawn_timer", -1.0)) < 0.0:
			squad["respawn_timer"] = SQUAD_RESPAWN_SECONDS
	for hotspot_index in range(hotspots.size()):
		if not _hotspot_active(active_filter, hotspot_index):
			continue
		var hotspot: Dictionary = hotspots[hotspot_index]
		var allies_alive := 0
		var germans_alive := 0
		for member in members:
			if not bool(member.get("alive", false)) or int(member.get("hotspot_index", -1)) != hotspot_index:
				continue
			if str(member.get("faction", "")) == FACTION_ALLIES:
				allies_alive += 1
			else:
				germans_alive += 1
		hotspot["allies_alive"] = allies_alive
		hotspot["germans_alive"] = germans_alive
		var allies_progress := float(hotspot.get("allies_progress", 0.0))
		var germans_progress := float(hotspot.get("germans_progress", 0.0))
		if allies_alive > 0 and germans_alive == 0:
			allies_progress = minf(1.0, allies_progress + dt / CAPTURE_SECONDS)
			germans_progress = maxf(0.0, germans_progress - dt * CAPTURE_DECAY_RATE)
		elif germans_alive > 0 and allies_alive == 0:
			germans_progress = minf(1.0, germans_progress + dt / CAPTURE_SECONDS)
			allies_progress = maxf(0.0, allies_progress - dt * CAPTURE_DECAY_RATE)
		elif allies_alive > 0 and germans_alive > 0:
			allies_progress = maxf(0.0, allies_progress - dt * 0.03)
			germans_progress = maxf(0.0, germans_progress - dt * 0.03)
		else:
			allies_progress = maxf(0.0, allies_progress - dt * 0.02)
			germans_progress = maxf(0.0, germans_progress - dt * 0.02)
		hotspot["allies_progress"] = allies_progress
		hotspot["germans_progress"] = germans_progress
		var previous_control := str(hotspot.get("control", CONTROL_CONTESTED))
		var new_control := previous_control
		if allies_progress >= 1.0 and previous_control != FACTION_ALLIES:
			new_control = FACTION_ALLIES
			hotspot["allies_progress"] = 0.0
			hotspot["germans_progress"] = 0.0
		elif germans_progress >= 1.0 and previous_control != FACTION_GERMANS:
			new_control = FACTION_GERMANS
			hotspot["allies_progress"] = 0.0
			hotspot["germans_progress"] = 0.0
		if new_control != previous_control:
			hotspot["control"] = new_control
			hotspot["flip_count"] = int(hotspot.get("flip_count", 0)) + 1
			events.append({
				"type": "control",
				"hotspot_id": str(hotspot.get("id", "")),
				"name": str(hotspot.get("name", "")),
				"previous": previous_control,
				"control": new_control,
			})
		var shots := int(shots_by_hotspot.get(hotspot_index, 0))
		var intensity := maxf(0.0, float(hotspot.get("intensity", 0.0)) * 0.975 + float(shots) * 0.12)
		if allies_alive > 0 and germans_alive > 0:
			intensity = maxf(intensity, 0.25)
		hotspot["intensity"] = clampf(intensity, 0.0, 1.0)


static func _apply_movement(
	member: Dictionary,
	desired: Vector3,
	dt: float,
	hotspot: Dictionary,
	state: Dictionary
) -> void:
	var position: Vector3 = member.get("pos", Vector3.ZERO)
	var next_pos := position + desired * dt
	next_pos.y = 0.0
	var center: Vector3 = hotspot.get("center", Vector3.ZERO)
	var leash_radius := float(hotspot.get("radius", 64.0))
	var offset := _flat_dir(center, next_pos)
	if offset.length() > leash_radius:
		next_pos = center + offset.normalized() * leash_radius
		next_pos.y = 0.0
	var map_limit := float(state.get("map_limit", 488.0))
	next_pos.x = clampf(next_pos.x, -map_limit, map_limit)
	next_pos.z = clampf(next_pos.z, -map_limit, map_limit)
	member["pos"] = next_pos


static func _nearest_enemy(member: Dictionary, members: Array, active_filter: Variant = null) -> Dictionary:
	var best: Dictionary = {}
	var best_dist := VISION_RANGE
	var position: Vector3 = member.get("pos", Vector3.ZERO)
	var faction := str(member.get("faction", ""))
	for raw in members:
		var other: Dictionary = raw
		if not bool(other.get("alive", false)) or str(other.get("faction", "")) == faction:
			continue
		if not _hotspot_active(active_filter, int(other.get("hotspot_index", -1))):
			continue
		var dist := _flat_distance(position, other.get("pos", Vector3.ZERO))
		if dist <= best_dist:
			best_dist = dist
			best = other
	return best


static func hotspot_in_view(
	hotspot: Dictionary,
	camera_pos: Vector3,
	view_forward: Vector3,
	fov_degrees: float = 75.0,
	aspect: float = 16.0 / 9.0,
	view_range: float = VIEW_RANGE
) -> bool:
	var center: Vector3 = hotspot.get("center", Vector3.ZERO)
	var radius := maxf(20.0, float(hotspot.get("radius", 52.0)))
	var dx := center.x - camera_pos.x
	var dz := center.z - camera_pos.z
	var dist := sqrt(dx * dx + dz * dz)
	if dist - radius > view_range:
		return false
	if dist <= radius:
		return true
	var flat_forward := Vector3(view_forward.x, 0.0, view_forward.z)
	if flat_forward.length_squared() < 0.0001:
		return false
	flat_forward = flat_forward.normalized()
	var dir := Vector3(dx, 0.0, dz) / dist
	var half_fov := atan(tan(deg_to_rad(clampf(fov_degrees, 30.0, 120.0)) * 0.5) * clampf(aspect, 0.5, 3.0))
	var angular_radius := asin(clampf(radius / dist, 0.0, 1.0))
	return acos(clampf(flat_forward.dot(dir), -1.0, 1.0)) <= half_fov + angular_radius


static func active_hotspot_ids_for_view(
	state: Dictionary,
	player_pos: Vector3,
	camera_pos: Vector3,
	view_forward: Vector3,
	fov_degrees: float = 75.0,
	aspect: float = 16.0 / 9.0,
	previously_active_ids: Array = [],
	activation_radius: float = VIEW_ACTIVATION_RADIUS,
	release_radius: float = VIEW_ACTIVATION_RADIUS + VIEW_RELEASE_HYSTERESIS,
	view_range: float = VIEW_RANGE
) -> Array[String]:
	var result: Array[String] = []
	var previous: Dictionary = {}
	for raw_previous in previously_active_ids:
		previous[str(raw_previous)] = true
	for raw_hotspot in state.get("hotspots", []):
		var hotspot: Dictionary = raw_hotspot
		var hotspot_id := str(hotspot.get("id", ""))
		if hotspot_id == "":
			continue
		var center: Vector3 = hotspot.get("center", Vector3.ZERO)
		var dist := Vector2(player_pos.x - center.x, player_pos.z - center.z).length()
		var was_active := previous.has(hotspot_id)
		var nearby := dist <= activation_radius or (was_active and dist <= release_radius)
		if nearby or hotspot_in_view(hotspot, camera_pos, view_forward, fov_degrees, aspect, view_range):
			result.append(hotspot_id)
	return result


static func _respawn_squad(state: Dictionary, squad: Dictionary, events: Array) -> void:
	var squad_id := int(squad.get("id", -1))
	var respawn_count := 0
	var first_pos := Vector3.ZERO
	for raw in state["members"]:
		var member: Dictionary = raw
		if int(member.get("squad_id", -1)) != squad_id:
			continue
		member["alive"] = true
		member["hp"] = int(member.get("max_hp", 50))
		member["pos"] = member.get("home", Vector3.ZERO)
		member["state"] = ROLE_HOLD
		member["fire_timer"] = _rng_next(state) * 1.0
		if respawn_count == 0:
			first_pos = member.get("pos", Vector3.ZERO)
		respawn_count += 1
	squad["alive"] = respawn_count
	squad["morale"] = 1.0
	squad["state"] = ROLE_ASSAULT if str(squad.get("role", "")) == ROLE_ASSAULT else ROLE_HOLD
	squad["respawn_timer"] = -1.0
	squad["wave"] = int(squad.get("wave", 0)) + 1
	events.append({
		"type": "reinforce",
		"squad_id": squad_id,
		"faction": str(squad.get("faction", "")),
		"hotspot_id": str(squad.get("hotspot_id", "")),
		"count": respawn_count,
		"pos": first_pos,
	})


static func snapshot(state: Dictionary) -> Dictionary:
	if state.is_empty():
		return {}
	return state.duplicate(true)


static func net_snapshot(state: Dictionary) -> Dictionary:
	if state.is_empty():
		return {}
	var hotspot_entries: Array = []
	for raw_hotspot in state.get("hotspots", []):
		var hotspot: Dictionary = raw_hotspot
		hotspot_entries.append({
			"id": str(hotspot.get("id", "")),
			"control": str(hotspot.get("control", CONTROL_CONTESTED)),
			"allies_progress": float(hotspot.get("allies_progress", 0.0)),
			"germans_progress": float(hotspot.get("germans_progress", 0.0)),
			"allies_alive": int(hotspot.get("allies_alive", 0)),
			"germans_alive": int(hotspot.get("germans_alive", 0)),
			"intensity": float(hotspot.get("intensity", 0.0)),
		})
	var member_entries: Array = []
	for raw_member in state.get("members", []):
		var member: Dictionary = raw_member
		member_entries.append({
			"id": int(member.get("id", -1)),
			"pos": member.get("pos", Vector3.ZERO),
			"hp": int(member.get("hp", 0)),
			"alive": bool(member.get("alive", false)),
			"facing": float(member.get("facing", 0.0)),
			"state": str(member.get("state", ROLE_HOLD)),
		})
	return {
		"sim_time": float(state.get("sim_time", 0.0)),
		"hotspots": hotspot_entries,
		"members": member_entries,
	}


static func apply_net_snapshot(state: Dictionary, net_data: Dictionary) -> void:
	if net_data.is_empty() or state.is_empty():
		return
	state["sim_time"] = float(net_data.get("sim_time", state.get("sim_time", 0.0)))
	for raw_hotspot in net_data.get("hotspots", []):
		if typeof(raw_hotspot) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw_hotspot
		var hotspot_index := hotspot_index_for_id(state, str(entry.get("id", "")))
		if hotspot_index < 0:
			continue
		var hotspot: Dictionary = state["hotspots"][hotspot_index]
		hotspot["control"] = str(entry.get("control", hotspot.get("control", CONTROL_CONTESTED)))
		hotspot["allies_progress"] = float(entry.get("allies_progress", hotspot.get("allies_progress", 0.0)))
		hotspot["germans_progress"] = float(entry.get("germans_progress", hotspot.get("germans_progress", 0.0)))
		hotspot["allies_alive"] = int(entry.get("allies_alive", hotspot.get("allies_alive", 0)))
		hotspot["germans_alive"] = int(entry.get("germans_alive", hotspot.get("germans_alive", 0)))
		hotspot["intensity"] = float(entry.get("intensity", hotspot.get("intensity", 0.0)))
	for raw_member in net_data.get("members", []):
		if typeof(raw_member) != TYPE_DICTIONARY:
			continue
		var member_entry: Dictionary = raw_member
		var member_index := int(member_entry.get("id", -1))
		if member_index < 0 or member_index >= (state["members"] as Array).size():
			continue
		var member: Dictionary = state["members"][member_index]
		member["pos"] = member_entry.get("pos", member.get("pos", Vector3.ZERO))
		member["hp"] = int(member_entry.get("hp", member.get("hp", 1)))
		member["alive"] = bool(member_entry.get("alive", member.get("alive", false)))
		member["facing"] = float(member_entry.get("facing", member.get("facing", 0.0)))
		member["state"] = str(member_entry.get("state", member.get("state", ROLE_HOLD)))


static func apply_snapshot(state: Dictionary, snapshot_data: Dictionary) -> void:
	if snapshot_data.is_empty():
		return
	var copy: Dictionary = snapshot_data.duplicate(true)
	state.clear()
	for key in copy.keys():
		state[key] = copy[key]


static func summary(state: Dictionary) -> Dictionary:
	var hotspots_summary: Array = []
	var total_allies := 0
	var total_germans := 0
	var alive_members := 0
	var total_members := 0
	for raw_member in state.get("members", []):
		var member: Dictionary = raw_member
		total_members += 1
		if bool(member.get("alive", false)):
			alive_members += 1
			if str(member.get("faction", "")) == FACTION_ALLIES:
				total_allies += 1
			else:
				total_germans += 1
	for raw_hotspot in state.get("hotspots", []):
		var hotspot: Dictionary = raw_hotspot
		hotspots_summary.append({
			"id": str(hotspot.get("id", "")),
			"name": str(hotspot.get("name", "")),
			"kind": str(hotspot.get("kind", "")),
			"control": str(hotspot.get("control", CONTROL_CONTESTED)),
			"allies_progress": float(hotspot.get("allies_progress", 0.0)),
			"germans_progress": float(hotspot.get("germans_progress", 0.0)),
			"intensity": float(hotspot.get("intensity", 0.0)),
			"allies_alive": int(hotspot.get("allies_alive", 0)),
			"germans_alive": int(hotspot.get("germans_alive", 0)),
		})
	return {
		"sim_time": float(state.get("sim_time", 0.0)),
		"hotspots": hotspots_summary,
		"total_members": total_members,
		"alive_members": alive_members,
		"allies_alive": total_allies,
		"germans_alive": total_germans,
	}


static func member_by_id(state: Dictionary, member_id: int) -> Dictionary:
	var members: Array = state.get("members", [])
	if member_id >= 0 and member_id < members.size():
		return members[member_id]
	return {}


static func hotspot_index_for_id(state: Dictionary, hotspot_id: String) -> int:
	var hotspots: Array = state.get("hotspots", [])
	for index in range(hotspots.size()):
		var hotspot: Dictionary = hotspots[index]
		if str(hotspot.get("id", "")) == hotspot_id:
			return index
	return -1


static func totals(state: Dictionary) -> Dictionary:
	var summary_data := summary(state)
	return {
		"allies": int(summary_data.get("allies_alive", 0)),
		"germans": int(summary_data.get("germans_alive", 0)),
		"alive": int(summary_data.get("alive_members", 0)),
		"total": int(summary_data.get("total_members", 0)),
	}
