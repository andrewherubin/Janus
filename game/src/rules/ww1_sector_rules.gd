class_name WW1SectorRules
extends RefCounted

## Pure deterministic WW1 trench sector and mission rules mirroring Python
## game/src/core/ww1_sector.py: side parameterization, phase clock, creeping
## barrage schedule, wire gaps/cutting, trench node and strongpoint capture,
## dugout charges/fuses, seeded counterattack waves, relief/victory/loss
## outcomes and compact snapshot round-trips.

const SIDES: Array[String] = ["british_commonwealth", "german_empire"]
const MISSION_KINDS: Array[String] = ["assault", "defense"]
const PHASES: Array[String] = ["prep", "barrage", "assault", "consolidate", "counterattack", "relief"]
const ACTION_ALLOWED_PHASES: Array[String] = ["barrage", "assault", "consolidate", "counterattack"]
const EPS: float = 1e-9


static func u64_hex(value: int) -> String:
	var high: int = (value >> 32) & 0xFFFFFFFF
	var low: int = value & 0xFFFFFFFF
	return "%08x%08x" % [high, low]


static func u64_mod(value: int, stop: int) -> int:
	return DeterministicRng._u64_mod(value, stop)


static func sector_from_data(data: Dictionary) -> Dictionary:
	return SectorState._sector_from_data(data)


static func mission_from_data(data: Dictionary) -> Variant:
	return SectorState._mission_from_data(data)


static func build_barrage_schedule(barrage: Dictionary, nml_depth_m: Variant) -> Variant:
	return SectorState._build_barrage_schedule(barrage, nml_depth_m)


static func schedule_line_at(schedule: Dictionary, elapsed: float) -> float:
	return SectorState._schedule_line_at(schedule, elapsed)


static func schedule_time_to_reach(schedule: Dictionary, distance: float) -> float:
	return SectorState._schedule_time_to_reach(schedule, distance)


static func sector_state_from_data(
	sector_data: Dictionary, mission_data: Dictionary, player_side: String, seed_value: int = 0
) -> Variant:
	var sector: Dictionary = SectorState._sector_from_data(sector_data)
	var mission_value: Variant = SectorState._mission_from_data(mission_data)
	if typeof(mission_value) == TYPE_DICTIONARY and (mission_value as Dictionary).has("error"):
		return mission_value
	return SectorState.create(sector, mission_value as Dictionary, player_side, seed_value)


static func sector_state_create(
	sector: Dictionary, mission: Dictionary, player_side: String, seed_value: int = 0
) -> Variant:
	return SectorState.create(sector, mission, player_side, seed_value)


static func sector_state_from_snapshot(
	snapshot: Dictionary, sector: Dictionary, mission: Dictionary
) -> Variant:
	return SectorState.from_snapshot(snapshot, sector, mission)


class DeterministicRng extends RefCounted:
	const GAMMA: int = -7046029254386353131
	const MIX_A: int = -4658895280553007687
	const MIX_B: int = -7723592293110705685
	var state: int = 0

	func _init(seed_value: int = 0) -> void:
		state = seed_value

	func next_u64() -> int:
		state = state + GAMMA
		var z: int = state
		var s1: int = (z >> 30) & 0x3FFFFFFFF
		z = (z ^ s1) * MIX_A
		var s2: int = (z >> 27) & 0x1FFFFFFFFF
		z = (z ^ s2) * MIX_B
		var s3: int = (z >> 31) & 0x1FFFFFFFF
		return z ^ s3

	func random() -> float:
		var value: int = next_u64()
		var mantissa: int = (value >> 11) & 0x1FFFFFFFFFFFFF
		return float(mantissa) / 9007199254740992.0

	static func _u64_mod(value: int, stop: int) -> int:
		if stop <= 0:
			return 0
		var high: int = (value >> 32) & 0xFFFFFFFF
		var low: int = value & 0xFFFFFFFF
		var base: int = 4294967296 % stop
		return int((((high % stop) * base) % stop + (low % stop)) % stop)

	func randrange(stop: int) -> int:
		if stop <= 0:
			return -1
		return _u64_mod(next_u64(), stop)

	func choice(sequence: Array) -> Variant:
		if sequence.is_empty():
			return null
		return sequence[randrange(sequence.size())]


class SectorState extends RefCounted:
	var sector: Dictionary = {}
	var mission: Dictionary = {}
	var player_side: String = ""
	var enemy_side: String = ""
	var rng: DeterministicRng = null
	var started_emitted: bool = false
	var time: float = 0.0
	var outcome: String = ""
	var outcome_reason: String = ""
	var pending_events: Array = []
	var active: Variant = null
	var _barrage_phase_index: int = -1
	var objectives: Array = []
	var node_states: Dictionary = {}
	var dugout_states: Dictionary = {}
	var dugout_fuses: Dictionary = {}
	var _hold_targets: Array = []
	var _actionable_node_targets: Array = []
	var _dugout_objective_ids: Array = []
	var own_front: Dictionary = {}
	var enemy_front: Dictionary = {}
	var _attack_dir: Array = [0.0, 0.0]
	var nml_depth_m: float = 0.0
	var defender_side: String = ""
	var _barrage_schedule: Variant = null
	var wire_states: Dictionary = {}
	var _wire_open_times: Dictionary = {}
	var _wire_midpoints: Dictionary = {}
	var phase_index: int = 0
	var phase_started_at: float = 0.0
	var ca_state: String = ""
	var ca_deadline_at: Variant = null
	var waves_spawned: int = 0
	var waves_repelled: int = 0
	var wave_picks: Array = []
	var last_error: String = ""

	static func _error(message: String) -> Dictionary:
		return {"error": message}

	static func _is_error(value: Variant) -> bool:
		return typeof(value) == TYPE_DICTIONARY and (value as Dictionary).has("error")

	static func _is_numeric(value: Variant) -> bool:
		var kind: int = typeof(value)
		return kind == TYPE_INT or kind == TYPE_FLOAT

	static func _finite(value: Variant, label: String) -> Variant:
		if not _is_numeric(value):
			return _error("%s must be numeric" % label)
		var number: float = float(value)
		if is_nan(number) or is_inf(number):
			return _error("%s must be finite" % label)
		return number

	static func _positive(value: Variant, label: String) -> Variant:
		var number_value: Variant = _finite(value, label)
		if _is_error(number_value):
			return number_value
		if float(number_value) <= 0.0:
			return _error("%s must be positive" % label)
		return number_value

	static func _non_negative(value: Variant, label: String) -> Variant:
		var number_value: Variant = _finite(value, label)
		if _is_error(number_value):
			return number_value
		if float(number_value) < 0.0:
			return _error("%s must be non-negative" % label)
		return number_value

	static func _point(raw: Variant) -> Array:
		var pair: Array = raw as Array
		return [float(pair[0]), float(pair[1])]

	static func _parse_barrage(raw: Variant) -> Variant:
		if raw == null:
			return null
		var data: Dictionary = raw as Dictionary
		var holds: Array = []
		for item in (data.get("holds", []) as Array):
			var hold: Dictionary = item as Dictionary
			var at_v: Variant = _finite(hold.get("at_m", null), "barrage hold at_m")
			if _is_error(at_v):
				return at_v
			var hold_v: Variant = _non_negative(
				hold.get("hold_seconds", null), "barrage hold hold_seconds"
			)
			if _is_error(hold_v):
				return hold_v
			holds.append({"at_m": float(at_v), "hold_seconds": float(hold_v)})
		var start_v: Variant = _non_negative(data.get("start_ahead_m", null), "barrage start_ahead_m")
		if _is_error(start_v):
			return start_v
		var speed_v: Variant = _positive(data.get("speed_mps", null), "barrage speed_mps")
		if _is_error(speed_v):
			return speed_v
		var margin_v: Variant = _non_negative(data.get("safety_margin_m", null), "barrage safety_margin_m")
		if _is_error(margin_v):
			return margin_v
		var offset_v: Variant = _non_negative(
			data.get("lift_offset_seconds", 0.0), "barrage lift_offset_seconds"
		)
		if _is_error(offset_v):
			return offset_v
		return {
			"start_ahead_m": float(start_v),
			"speed_mps": float(speed_v),
			"safety_margin_m": float(margin_v),
			"lift_offset_seconds": float(offset_v),
			"holds": holds,
		}

	static func _sector_from_data(data: Dictionary) -> Dictionary:
		var nodes: Array = []
		for raw in (data.get("trench_nodes", []) as Array):
			var node: Dictionary = raw as Dictionary
			nodes.append({
				"id": str(node["id"]),
				"role": str(node["role"]),
				"side": str(node["side"]),
				"kind": str(node["kind"]),
				"pos": _point(node["pos"]),
				"yaw": float(node.get("yaw", 0.0)),
				"radius_m": float(node.get("radius_m", 1.0)),
				"defenders": int(node.get("defenders", 0)),
				"clear_seconds": float(node.get("clear_seconds", 0.0)),
				"capture_seconds": float(node.get("capture_seconds", 0.0)),
			})
		var wires: Array = []
		for raw in (data.get("wire_belts", []) as Array):
			var wire: Dictionary = raw as Dictionary
			var polyline: Array = []
			for point_raw in (wire.get("polyline", []) as Array):
				polyline.append(_point(point_raw))
			wires.append({
				"id": str(wire["id"]),
				"role": str(wire["role"]),
				"side": str(wire["side"]),
				"gap_kind": str(wire["gap_kind"]),
				"cut_seconds": float(wire["cut_seconds"]),
				"depth_m": float(wire["depth_m"]),
				"polyline": polyline,
			})
		var dugouts: Array = []
		for raw in (data.get("dugouts", []) as Array):
			var dugout: Dictionary = raw as Dictionary
			dugouts.append({
				"id": str(dugout["id"]),
				"role": str(dugout["role"]),
				"side": str(dugout["side"]),
				"node_role": str(dugout["node_role"]),
				"entry_pos": _point(dugout["entry_pos"]),
				"plant_seconds": float(dugout["plant_seconds"]),
				"fuse_seconds": float(dugout["fuse_seconds"]),
				"occupants": int(dugout.get("occupants", 0)),
			})
		var lanes: Array = []
		for raw in (data.get("spawn_lanes", []) as Array):
			var lane: Dictionary = raw as Dictionary
			lanes.append({
				"id": str(lane["id"]),
				"role": str(lane["role"]),
				"side": str(lane["side"]),
				"kind": str(lane["kind"]),
				"pos": _point(lane["pos"]),
				"yaw": float(lane.get("yaw", 0.0)),
			})
		var crater_lanes: Array = []
		for raw in (data.get("crater_lanes", []) as Array):
			var crater: Dictionary = raw as Dictionary
			crater_lanes.append({
				"id": str(crater["id"]),
				"start": _point(crater["from"]),
				"end": _point(crater["to"]),
				"crater_count": int(crater.get("crater_count", 0)),
				"flare_exposure": float(crater.get("flare_exposure", 0.0)),
			})
		var landmarks: Array = []
		for raw in (data.get("landmarks", []) as Array):
			var landmark: Dictionary = raw as Dictionary
			landmarks.append({
				"id": str(landmark["id"]),
				"kind": str(landmark["kind"]),
				"pos": _point(landmark["pos"]),
			})
		var links: Array = []
		for raw in (data.get("trench_links", []) as Array):
			var pair: Array = raw as Array
			links.append([str(pair[0]), str(pair[1])])
		return {
			"id": str(data["id"]),
			"map_id": str(data["map_id"]),
			"label": str(data["label"]),
			"anchor_side": str(data["anchor_side"]),
			"sides": (data.get("sides", SIDES) as Array).duplicate(),
			"sector_size_m": float(data["sector_size_m"]),
			"frontage_m": float(data["frontage_m"]),
			"depth_m": float(data["depth_m"]),
			"nominal_pocket_m": float(data["nominal_pocket_m"]),
			"nodes": nodes,
			"links": links,
			"wires": wires,
			"dugouts": dugouts,
			"lanes": lanes,
			"crater_lanes": crater_lanes,
			"landmarks": landmarks,
		}

	static func _mission_from_data(data: Dictionary) -> Variant:
		var objectives: Array = []
		for raw in (data.get("objectives", []) as Array):
			var objective: Dictionary = raw as Dictionary
			objectives.append({
				"kind": str(objective["kind"]),
				"role": str(objective["role"]),
				"side_selector": str(objective["side_selector"]),
			})
		var phase_plan: Array = []
		for raw in (data.get("phase_plan", []) as Array):
			var phase_raw: Dictionary = raw as Dictionary
			var waves: Array = []
			for wave_raw in (phase_raw.get("waves", []) as Array):
				var wave: Dictionary = wave_raw as Dictionary
				var delay_v: Variant = _non_negative(wave.get("delay_seconds", null), "wave delay_seconds")
				if _is_error(delay_v):
					return delay_v
				var repel_v: Variant = _positive(wave.get("repel_seconds", null), "wave repel_seconds")
				if _is_error(repel_v):
					return repel_v
				var lane_roles: Array = []
				for role in (wave.get("lane_roles", []) as Array):
					lane_roles.append(str(role))
				waves.append({
					"delay_seconds": float(delay_v),
					"size": int(wave.get("size", 0)),
					"repel_seconds": float(repel_v),
					"lane_roles": lane_roles,
				})
			var duration: Variant = null
			if phase_raw.get("duration_seconds", null) != null:
				var duration_v: Variant = _positive(
					phase_raw.get("duration_seconds"), "phase duration_seconds"
				)
				if _is_error(duration_v):
					return duration_v
				duration = float(duration_v)
			var max_seconds: Variant = null
			if phase_raw.get("max_seconds", null) != null:
				var max_v: Variant = _positive(phase_raw.get("max_seconds"), "phase max_seconds")
				if _is_error(max_v):
					return max_v
				max_seconds = float(max_v)
			var warning_v: Variant = _non_negative(
				phase_raw.get("warning_seconds", 0.0), "phase warning_seconds"
			)
			if _is_error(warning_v):
				return warning_v
			phase_plan.append({
				"phase": str(phase_raw["phase"]),
				"duration_seconds": duration,
				"trigger": str(phase_raw["trigger"]) if phase_raw.get("trigger", null) != null else null,
				"max_seconds": max_seconds,
				"warning_seconds": float(warning_v),
				"waves": waves,
			})
		var anchor_raw: Variant = data.get("relief_anchor", null)
		if typeof(anchor_raw) != TYPE_DICTIONARY:
			return _error("mission relief_anchor is required")
		var anchor: Dictionary = anchor_raw as Dictionary
		var extraction_raw: Variant = data.get("extraction_anchor", null)
		var extraction: Dictionary = extraction_raw as Dictionary if typeof(extraction_raw) == TYPE_DICTIONARY else anchor
		var extraction_radius_v: Variant = _positive(
			extraction.get("radius_m", 6.0), "extraction radius_m"
		)
		if _is_error(extraction_radius_v):
			return extraction_radius_v
		var time_limit_v: Variant = _positive(data.get("time_limit_seconds", null), "time_limit_seconds")
		if _is_error(time_limit_v):
			return time_limit_v
		var barrage_value: Variant = _parse_barrage(data.get("barrage", null))
		if _is_error(barrage_value):
			return barrage_value
		var player_sides: Array = []
		for side in (data.get("player_sides", SIDES) as Array):
			player_sides.append(str(side))
		return {
			"id": str(data["id"]),
			"name": str(data["name"]),
			"kind": str(data["kind"]),
			"sector_id": str(data["sector_id"]),
			"side_selectable": bool(data.get("side_selectable", false)),
			"player_sides": player_sides,
			"anchor_side": str(data.get("anchor_side", "british_commonwealth")),
			"time_of_day": str(data.get("time_of_day", "dawn")),
			"weather": str(data.get("weather", "overcast")),
			"time_limit_seconds": float(time_limit_v),
			"spawn_role": str(data["spawn_role"]),
			"relief_anchor_role": str(anchor["role"]),
			"relief_anchor_selector": str(anchor["side_selector"]),
			"extraction_anchor_role": str(extraction["role"]),
			"extraction_anchor_selector": str(extraction["side_selector"]),
			"extraction_radius_m": float(extraction_radius_v),
			"extraction_label": str(extraction.get("label", "Extraction Point")),
			"objectives": objectives,
			"phase_plan": phase_plan,
			"barrage": barrage_value,
		}

	static func _build_barrage_schedule(barrage: Dictionary, nml_depth_m: Variant) -> Variant:
		var depth_v: Variant = _positive(nml_depth_m, "nml_depth_m")
		if _is_error(depth_v):
			return depth_v
		var depth: float = float(depth_v)
		var start_ahead: float = float(barrage["start_ahead_m"])
		var speed: float = float(barrage["speed_mps"])
		var margin: float = float(barrage["safety_margin_m"])
		var lift_offset: float = float(barrage.get("lift_offset_seconds", 0.0))
		var lift_target: float = depth - margin
		if lift_target <= start_ahead + EPS:
			return _error("barrage lift target must exceed start_ahead_m")
		var line: float = start_ahead
		var elapsed: float = 0.0
		var segments: Array = []
		for item in (barrage.get("holds", []) as Array):
			var hold: Dictionary = item as Dictionary
			var at_m: float = float(hold["at_m"])
			var hold_seconds: float = float(hold["hold_seconds"])
			if at_m <= line + EPS or at_m >= lift_target - EPS:
				return _error("barrage hold distance must be inside the travel span")
			var travel: float = (at_m - line) / speed
			segments.append([elapsed, elapsed + travel, line, at_m])
			elapsed += travel
			line = at_m
			segments.append([elapsed, elapsed + hold_seconds, line, line])
			elapsed += hold_seconds
		var travel_final: float = (lift_target - line) / speed
		segments.append([elapsed, elapsed + travel_final, line, lift_target])
		elapsed += travel_final
		var lift_time: float = elapsed + lift_offset
		var final_line: float = lift_target + speed * lift_offset
		if lift_offset > 0.0:
			segments.append([elapsed, lift_time, lift_target, final_line])
		return {
			"start_ahead_m": start_ahead,
			"speed_mps": speed,
			"lift_target_m": lift_target,
			"lift_offset_seconds": lift_offset,
			"segments": segments,
			"lift_time_s": lift_time,
			"final_line_m": final_line,
		}

	static func _schedule_line_at(schedule: Dictionary, elapsed: float) -> float:
		var start_ahead: float = float(schedule["start_ahead_m"])
		if elapsed <= 0.0:
			return start_ahead
		if elapsed >= float(schedule["lift_time_s"]):
			return float(schedule["final_line_m"])
		for item in (schedule["segments"] as Array):
			var seg: Array = item as Array
			var start_t: float = float(seg[0])
			var end_t: float = float(seg[1])
			var start_line: float = float(seg[2])
			var end_line: float = float(seg[3])
			if elapsed <= end_t + EPS:
				if end_t - start_t <= EPS:
					return start_line
				var fraction: float = (elapsed - start_t) / (end_t - start_t)
				return start_line + (end_line - start_line) * fraction
		return float(schedule["final_line_m"])

	static func _schedule_time_to_reach(schedule: Dictionary, distance: float) -> float:
		var start_ahead: float = float(schedule["start_ahead_m"])
		if distance <= start_ahead:
			return 0.0
		for item in (schedule["segments"] as Array):
			var seg: Array = item as Array
			var start_t: float = float(seg[0])
			var end_t: float = float(seg[1])
			var start_line: float = float(seg[2])
			var end_line: float = float(seg[3])
			if end_line > start_line + EPS and distance <= end_line + EPS:
				var fraction: float = (distance - start_line) / (end_line - start_line)
				return start_t + fraction * (end_t - start_t)
		return (
			float(schedule["lift_time_s"])
			+ (distance - float(schedule["final_line_m"])) / float(schedule["speed_mps"])
		)

	static func _opponent(side: String) -> String:
		if not SIDES.has(side):
			return ""
		return SIDES[1] if side == SIDES[0] else SIDES[0]

	static func create(
		sector: Dictionary, mission: Dictionary, player_side: String, seed_value: int
	) -> Variant:
		if not SIDES.has(player_side):
			return _error("unknown player_side: '%s'" % player_side)
		var player_sides: Array = mission.get("player_sides", []) as Array
		if not player_sides.has(player_side):
			return _error(
				"mission '%s' does not allow player_side '%s'" % [
					str(mission.get("id", "")), player_side
				]
			)
		if not bool(mission.get("side_selectable", false)):
			return _error("WW1 mission must be side-selectable")
		if str(mission.get("sector_id", "")) != str(sector.get("id", "")):
			return _error("mission sector_id does not match sector definition")
		if str(mission.get("anchor_side", "")) != str(sector.get("anchor_side", "")):
			return _error("mission anchor_side does not match sector definition")
		var phase_plan: Array = mission.get("phase_plan", []) as Array
		if phase_plan.is_empty():
			return _error("mission phase plan must not be empty")
		var state: SectorState = SectorState.new()
		state.sector = sector
		state.mission = mission
		state.player_side = player_side
		state.enemy_side = _opponent(player_side)
		state.rng = DeterministicRng.new(seed_value)
		state.started_emitted = false
		state.time = 0.0
		state.outcome = ""
		state.outcome_reason = ""
		state.pending_events = []
		state.active = null
		state._barrage_phase_index = -1
		for index in range(phase_plan.size()):
			var spec: Dictionary = phase_plan[index] as Dictionary
			if str(spec.get("phase", "")) == "barrage":
				state._barrage_phase_index = index
				if mission.get("barrage", null) == null:
					return _error("barrage phase requires mission barrage spec")
				break
		for item in phase_plan:
			var spec2: Dictionary = item as Dictionary
			if str(spec2.get("trigger", "")) == "barrage_lift" and mission.get("barrage", null) == null:
				return _error("barrage_lift trigger requires mission barrage spec")
		var objectives_value: Variant = state._resolve_objectives()
		if _is_error(objectives_value):
			return objectives_value
		state.objectives = objectives_value as Array
		state.node_states = {}
		state.dugout_states = {}
		state.dugout_fuses = {}
		for item in state.objectives:
			var objective: Dictionary = item as Dictionary
			if str(objective["kind"]) == "bomb_dugout":
				state.dugout_states[str(objective["target_id"])] = "intact"
			else:
				state.node_states[str(objective["target_id"])] = "held"
		state._hold_targets = []
		state._actionable_node_targets = []
		for item in state.objectives:
			var objective2: Dictionary = item as Dictionary
			var kind: String = str(objective2["kind"])
			if kind == "hold_node":
				state._hold_targets.append(str(objective2["target_id"]))
			if kind == "clear_node" or kind == "capture_strongpoint":
				state._actionable_node_targets.append(str(objective2["target_id"]))
		state._dugout_objective_ids = state.dugout_states.keys()
		var own_node: Dictionary = state._node_for("front_line", player_side)
		var enemy_node: Dictionary = state._node_for("front_line", state.enemy_side)
		if own_node.is_empty() or enemy_node.is_empty():
			return _error("no front_line trench nodes for sides")
		state.own_front = state.node_in_player_frame(own_node)
		state.enemy_front = state.node_in_player_frame(enemy_node)
		var own_pos: Array = state.own_front["pos"] as Array
		var enemy_pos: Array = state.enemy_front["pos"] as Array
		var ax: float = float(enemy_pos[0]) - float(own_pos[0])
		var az: float = float(enemy_pos[1]) - float(own_pos[1])
		var attack_len: float = sqrt(ax * ax + az * az)
		if attack_len <= EPS:
			return _error("own and enemy front_line anchors must be distinct")
		state._attack_dir = [ax / attack_len, az / attack_len]
		state.nml_depth_m = attack_len
		state.defender_side = state.enemy_side if str(mission.get("kind", "")) == "assault" else state.player_side
		state._barrage_schedule = null
		if mission.get("barrage", null) != null:
			var schedule_value: Variant = _build_barrage_schedule(
				mission["barrage"] as Dictionary, state.nml_depth_m
			)
			if _is_error(schedule_value):
				return schedule_value
			state._barrage_schedule = schedule_value
		state.wire_states = {}
		state._wire_open_times = {}
		state._wire_midpoints = {}
		for item in state._wires_for_side(state.defender_side):
			var wire: Dictionary = item as Dictionary
			var wire_id: String = str(wire["id"])
			var midpoint: Array = state._transform_point(
				state._polyline_midpoint(wire["polyline"] as Array)
			)
			state._wire_midpoints[wire_id] = midpoint
			if str(wire["gap_kind"]) == "shell_cut":
				if str(mission.get("kind", "")) == "assault" and mission.get("barrage", null) != null:
					state.wire_states[wire_id] = "pending"
					var distance: float = state._distance_ahead(midpoint)
					state._wire_open_times[wire_id] = _schedule_time_to_reach(
						state._barrage_schedule as Dictionary, distance
					)
				else:
					state.wire_states[wire_id] = "open"
			else:
				state.wire_states[wire_id] = "intact"
		state.phase_index = 0
		state.phase_started_at = 0.0
		state.ca_state = ""
		state.ca_deadline_at = null
		state.waves_spawned = 0
		state.waves_repelled = 0
		state.wave_picks = []
		state._setup_phase(0)
		return state

	static func from_snapshot(
		snapshot: Dictionary, sector: Dictionary, mission: Dictionary
	) -> Variant:
		if str(snapshot.get("schema", "")) != "janus-ww1-sector-state-v1":
			return _error("unsupported sector snapshot schema")
		if str(snapshot.get("sector_id", "")) != str(sector.get("id", "")):
			return _error("snapshot sector_id mismatch")
		if str(snapshot.get("mission_id", "")) != str(mission.get("id", "")):
			return _error("snapshot mission_id mismatch")
		var created: Variant = create(
			sector, mission, str(snapshot.get("player_side", "")), 0
		)
		if _is_error(created):
			return created
		var state: SectorState = created as SectorState
		state.rng = DeterministicRng.new(int(snapshot.get("rng_state", 0)))
		state.started_emitted = bool(snapshot.get("started_emitted", false))
		state.time = float(snapshot.get("time", 0.0))
		state.phase_index = int(snapshot.get("phase_index", 0))
		state.phase_started_at = float(snapshot.get("phase_started_at", 0.0))
		state.outcome = str(snapshot.get("outcome", ""))
		state.outcome_reason = str(snapshot.get("outcome_reason", ""))
		state.node_states = {}
		for key in (snapshot.get("node_states", {}) as Dictionary).keys():
			state.node_states[str(key)] = str((snapshot["node_states"] as Dictionary)[key])
		state.dugout_states = {}
		for key in (snapshot.get("dugout_states", {}) as Dictionary).keys():
			state.dugout_states[str(key)] = str((snapshot["dugout_states"] as Dictionary)[key])
		state.dugout_fuses = {}
		for key in (snapshot.get("dugout_fuses", {}) as Dictionary).keys():
			state.dugout_fuses[str(key)] = float((snapshot["dugout_fuses"] as Dictionary)[key])
		state.wire_states = {}
		for key in (snapshot.get("wire_states", {}) as Dictionary).keys():
			state.wire_states[str(key)] = str((snapshot["wire_states"] as Dictionary)[key])
		var raw_active: Variant = snapshot.get("active", null)
		state.active = null
		if raw_active != null:
			var active_raw: Dictionary = raw_active as Dictionary
			state.active = {
				"kind": str(active_raw.get("kind", "")),
				"target_id": str(active_raw.get("target_id", "")),
				"started_at": float(active_raw.get("started_at", 0.0)),
				"duration": float(active_raw.get("duration", 0.0)),
				"clear_duration": float(active_raw.get("clear_duration", 0.0)),
				"capture_duration": float(active_raw.get("capture_duration", 0.0)),
				"cleared": bool(active_raw.get("cleared", false)),
				"captured": bool(active_raw.get("captured", false)),
			}
		state.ca_state = str(snapshot.get("ca_state", ""))
		var raw_deadline: Variant = snapshot.get("ca_deadline_at", null)
		state.ca_deadline_at = null if raw_deadline == null else float(raw_deadline)
		state.waves_spawned = int(snapshot.get("waves_spawned", 0))
		state.waves_repelled = int(snapshot.get("waves_repelled", 0))
		state.wave_picks = []
		for picks_raw in (snapshot.get("wave_picks", []) as Array):
			var picks: Array = []
			for lane in (picks_raw as Array):
				picks.append(str(lane))
			state.wave_picks.append(picks)
		state.pending_events = []
		for event_raw in (snapshot.get("pending_events", []) as Array):
			var event: Dictionary = event_raw as Dictionary
			state.pending_events.append({
				"time": float(event.get("time", 0.0)),
				"name": str(event.get("name", "")),
				"data": (event.get("data", {}) as Dictionary).duplicate(true),
			})
		return state

	func _node_by_id(node_id: String) -> Dictionary:
		for item in (sector["nodes"] as Array):
			var node: Dictionary = item as Dictionary
			if str(node["id"]) == node_id:
				return node
		return {}

	func _node_for(role: String, side: String) -> Dictionary:
		for item in (sector["nodes"] as Array):
			var node: Dictionary = item as Dictionary
			if str(node["role"]) == role and str(node["side"]) == side:
				return node
		return {}

	func _dugout_by_id(dugout_id: String) -> Dictionary:
		for item in (sector["dugouts"] as Array):
			var dugout: Dictionary = item as Dictionary
			if str(dugout["id"]) == dugout_id:
				return dugout
		return {}

	func _dugout_for(role: String, side: String) -> Dictionary:
		for item in (sector["dugouts"] as Array):
			var dugout: Dictionary = item as Dictionary
			if str(dugout["role"]) == role and str(dugout["side"]) == side:
				return dugout
		return {}

	func _wire_by_id(wire_id: String) -> Dictionary:
		for item in (sector["wires"] as Array):
			var wire: Dictionary = item as Dictionary
			if str(wire["id"]) == wire_id:
				return wire
		return {}

	func _wires_for_side(side: String) -> Array:
		var out: Array = []
		for item in (sector["wires"] as Array):
			var wire: Dictionary = item as Dictionary
			if str(wire["side"]) == side:
				out.append(wire)
		return out

	func _lane_for(role: String, side: String) -> Dictionary:
		for item in (sector["lanes"] as Array):
			var lane: Dictionary = item as Dictionary
			if str(lane["role"]) == role and str(lane["side"]) == side:
				return lane
		return {}

	func _resolve_objectives() -> Variant:
		var resolved: Array = []
		for item in (mission["objectives"] as Array):
			var objective: Dictionary = item as Dictionary
			var selector: String = str(objective["side_selector"])
			var side: String = resolve_side(selector)
			if side == "":
				return _error("unknown side selector: '%s'" % selector)
			var kind: String = str(objective["kind"])
			var role: String = str(objective["role"])
			var target_id: String = ""
			if kind == "bomb_dugout":
				var dugout: Dictionary = _dugout_for(role, side)
				if dugout.is_empty():
					return _error("no dugout for role '%s' on side '%s'" % [role, side])
				target_id = str(dugout["id"])
			else:
				var node: Dictionary = _node_for(role, side)
				if node.is_empty():
					return _error("no trench node for role '%s' on side '%s'" % [role, side])
				target_id = str(node["id"])
			resolved.append({
				"kind": kind,
				"role": role,
				"side_selector": selector,
				"side": side,
				"target_id": target_id,
			})
		return resolved

	func resolve_side(selector: String) -> String:
		if selector == "own":
			return player_side
		if selector == "enemy":
			return enemy_side
		return ""

	func _transform_point(point: Array) -> Array:
		var px: float = float(point[0])
		var pz: float = float(point[1])
		if player_side == str(sector["anchor_side"]):
			return [px, pz]
		return [-px, -pz]

	func _transform_yaw(yaw: float) -> float:
		if player_side == str(sector["anchor_side"]):
			return fposmod(yaw, 360.0)
		return fposmod(yaw + 180.0, 360.0)

	func node_in_player_frame(node: Dictionary) -> Dictionary:
		var pos: Array = _transform_point(node["pos"] as Array)
		return {
			"id": str(node["id"]),
			"role": str(node["role"]),
			"side": str(node["side"]),
			"kind": str(node["kind"]),
			"pos": [float(pos[0]), float(pos[1])],
			"yaw": _transform_yaw(float(node.get("yaw", 0.0))),
		}

	func lane_in_player_frame(lane: Dictionary) -> Dictionary:
		var pos: Array = _transform_point(lane["pos"] as Array)
		return {
			"id": str(lane["id"]),
			"role": str(lane["role"]),
			"side": str(lane["side"]),
			"kind": str(lane["kind"]),
			"pos": [float(pos[0]), float(pos[1])],
			"yaw": _transform_yaw(float(lane.get("yaw", 0.0))),
		}

	func _polyline_midpoint(points: Array) -> Array:
		if points.size() == 1:
			var only: Array = points[0] as Array
			return [float(only[0]), float(only[1])]
		var sum_x: float = 0.0
		var sum_z: float = 0.0
		for item in points:
			var point: Array = item as Array
			sum_x += float(point[0])
			sum_z += float(point[1])
		var count: float = float(points.size())
		return [sum_x / count, sum_z / count]

	func _distance_ahead(point: Array) -> float:
		var own_pos: Array = own_front["pos"] as Array
		var dx: float = float(point[0]) - float(own_pos[0])
		var dz: float = float(point[1]) - float(own_pos[1])
		return dx * float(_attack_dir[0]) + dz * float(_attack_dir[1])

	func phase() -> String:
		var plan: Array = mission["phase_plan"] as Array
		var spec: Dictionary = plan[phase_index] as Dictionary
		return str(spec["phase"])

	func phase_elapsed() -> float:
		return time - phase_started_at

	func active_action_kind() -> String:
		if active == null:
			return ""
		return str((active as Dictionary)["kind"])

	func barrage_active() -> bool:
		return phase() == "barrage" and _barrage_schedule != null

	func barrage_line_m() -> float:
		if _barrage_schedule == null:
			return 0.0
		var schedule: Dictionary = _barrage_schedule as Dictionary
		if _barrage_phase_index < 0 or phase_index < _barrage_phase_index:
			return 0.0
		if phase() == "barrage":
			return _schedule_line_at(schedule, phase_elapsed())
		return float(schedule["final_line_m"])

	func barrage_lift_time_seconds() -> float:
		if _barrage_schedule == null:
			return 0.0
		return float((_barrage_schedule as Dictionary)["lift_time_s"])

	func is_finished() -> bool:
		return outcome != ""

	func is_victory() -> bool:
		return outcome == "victory"

	func is_loss() -> bool:
		return outcome == "loss"

	func spawn_anchor() -> Dictionary:
		var node: Dictionary = _node_for(str(mission["spawn_role"]), player_side)
		return node_in_player_frame(node)

	func relief_anchor() -> Dictionary:
		var side: String = resolve_side(str(mission["relief_anchor_selector"]))
		var node: Dictionary = _node_for(str(mission["relief_anchor_role"]), side)
		return node_in_player_frame(node)

	func extraction_anchor() -> Dictionary:
		var side: String = resolve_side(str(mission["extraction_anchor_selector"]))
		var node: Dictionary = _node_for(str(mission["extraction_anchor_role"]), side)
		var out: Dictionary = node_in_player_frame(node)
		out["radius_m"] = float(mission["extraction_radius_m"])
		out["label"] = str(mission["extraction_label"])
		return out

	func extraction_ready() -> bool:
		return outcome == "" and phase() == "relief"

	func complete_extraction() -> Dictionary:
		if outcome != "":
			return _action_result(false, "already_finished")
		if phase() != "relief":
			return _action_result(false, "not_in_relief")
		_set_victory("relief_handover", pending_events)
		return _action_result(true, "", "extract", "relief_handover")

	func objective_done(objective: Dictionary) -> bool:
		var kind: String = str(objective["kind"])
		var target_id: String = str(objective["target_id"])
		if kind == "bomb_dugout":
			return str(dugout_states.get(target_id, "")) == "destroyed"
		if kind == "hold_node":
			return str(node_states.get(target_id, "")) == "held"
		return str(node_states.get(target_id, "")) == "captured"

	func objectives_complete() -> bool:
		for item in objectives:
			if not objective_done(item as Dictionary):
				return false
		return true

	func node_status(node_id: String) -> String:
		return str(node_states.get(node_id, "held"))

	func dugout_status(dugout_id: String) -> String:
		return str(dugout_states.get(dugout_id, "intact"))

	func wire_status(wire_id: String) -> Variant:
		if not wire_states.has(wire_id):
			return _error("wire '%s' is not active for this mission side" % wire_id)
		return str(wire_states[wire_id])

	func active_wire_ids() -> Array:
		return wire_states.keys()

	func wave_lane_picks(index: int) -> Array:
		return ((wave_picks[index] as Array).duplicate())

	func relief_remaining() -> float:
		if outcome != "" or phase() != "relief":
			return 0.0
		var plan: Array = mission["phase_plan"] as Array
		var spec: Dictionary = plan[phase_index] as Dictionary
		var duration: Variant = spec.get("duration_seconds", null)
		if duration == null:
			return 0.0
		return maxf(0.0, phase_started_at + float(duration) - time)

	func time_limit_remaining() -> float:
		return maxf(0.0, float(mission["time_limit_seconds"]) - time)

	func _setup_phase(index: int) -> void:
		var plan: Array = mission["phase_plan"] as Array
		var spec: Dictionary = plan[index] as Dictionary
		phase_index = index
		phase_started_at = time
		ca_state = ""
		ca_deadline_at = null
		if str(spec["phase"]) == "counterattack":
			var waves: Array = spec.get("waves", []) as Array
			if waves.is_empty():
				ca_state = "done"
			else:
				ca_state = "warning"
				ca_deadline_at = time + float(spec.get("warning_seconds", 0.0))

	func _event(event_time: float, event_name: String, data: Dictionary) -> Dictionary:
		return {"time": event_time, "name": event_name, "data": data}

	func _queue_event(event_name: String, data: Dictionary) -> void:
		pending_events.append(_event(time, event_name, data.duplicate(true)))

	func _set_victory(reason: String, events: Array) -> void:
		outcome = "victory"
		outcome_reason = reason
		active = null
		events.append(_event(time, "mission_ended", {"outcome": "victory", "reason": reason}))

	func _set_loss(reason: String, events: Array) -> void:
		outcome = "loss"
		outcome_reason = reason
		active = null
		events.append(_event(time, "mission_ended", {"outcome": "loss", "reason": reason}))

	func _action_result(
		ok: bool, reason: String = "", action_name: String = "",
		target: String = "", duration: float = 0.0
	) -> Dictionary:
		return {
			"ok": ok,
			"reason": reason,
			"action": action_name,
			"target": target,
			"duration": duration,
		}

	func fail_mission(reason: String) -> Dictionary:
		if outcome != "":
			return _action_result(false, "already_finished")
		_set_loss(reason, pending_events)
		return _action_result(true, "", "fail", reason)

	func breach_node(node_id: String) -> Dictionary:
		if outcome != "":
			return _action_result(false, "already_finished")
		if str(mission["kind"]) != "defense" or not _hold_targets.has(node_id):
			return _action_result(false, "not_defendable")
		if str(node_states.get(node_id, "")) == "lost":
			return _action_result(true, "already_lost", "", node_id)
		node_states[node_id] = "lost"
		_queue_event("node_lost", {"node_id": node_id})
		var all_lost: bool = true
		for target in _hold_targets:
			if str(node_states.get(str(target), "")) != "lost":
				all_lost = false
				break
		if all_lost:
			_set_loss("line_breached", pending_events)
		return _action_result(true, "", "breach", node_id)

	func _action_block_reason() -> String:
		if outcome != "":
			return "mission_finished"
		if active != null:
			return "busy"
		if not ACTION_ALLOWED_PHASES.has(phase()):
			return "wrong_phase"
		return ""

	func begin_node_action(node_id: String) -> Dictionary:
		var reason: String = _action_block_reason()
		if reason != "":
			return _action_result(false, reason)
		if not _actionable_node_targets.has(node_id):
			if node_states.has(node_id) and _hold_targets.has(node_id):
				return _action_result(false, "not_actionable")
			return _action_result(false, "not_objective")
		if str(node_states.get(node_id, "")) == "captured":
			return _action_result(false, "already_captured")
		var node: Dictionary = _node_by_id(node_id)
		var total: float = float(node.get("clear_seconds", 0.0)) + float(node.get("capture_seconds", 0.0))
		if total <= 0.0:
			return _action_result(false, "no_action_duration")
		active = {
			"kind": "node_action",
			"target_id": node_id,
			"started_at": time,
			"duration": total,
			"clear_duration": float(node.get("clear_seconds", 0.0)),
			"capture_duration": float(node.get("capture_seconds", 0.0)),
			"cleared": false,
			"captured": false,
		}
		return _action_result(true, "", "node_action", node_id, total)

	func begin_wire_cut(wire_id: String, cut_seconds: Variant = null) -> Dictionary:
		var reason: String = _action_block_reason()
		if reason != "":
			return _action_result(false, reason)
		if not wire_states.has(wire_id):
			return _action_result(false, "unknown_wire")
		var state_status: String = str(wire_states[wire_id])
		if state_status == "open":
			return _action_result(false, "already_open")
		if state_status == "pending":
			return _action_result(false, "shell_cut_pending")
		var wire: Dictionary = _wire_by_id(wire_id)
		var duration: float = float(wire.get("cut_seconds", 0.0))
		if cut_seconds != null:
			var cut_v: Variant = _positive(cut_seconds, "cut_seconds")
			if _is_error(cut_v):
				return cut_v
			duration = float(cut_v)
		active = {
			"kind": "wire_cut",
			"target_id": wire_id,
			"started_at": time,
			"duration": duration,
			"clear_duration": 0.0,
			"capture_duration": 0.0,
			"cleared": false,
			"captured": false,
		}
		return _action_result(true, "", "wire_cut", wire_id, duration)

	func begin_dugout_charge(dugout_id: String) -> Dictionary:
		var reason: String = _action_block_reason()
		if reason != "":
			return _action_result(false, reason)
		if not dugout_states.has(dugout_id):
			return _action_result(false, "not_objective")
		var status: String = str(dugout_states[dugout_id])
		if status == "charge_planted":
			return _action_result(false, "already_planted")
		if status == "destroyed":
			return _action_result(false, "already_destroyed")
		var dugout: Dictionary = _dugout_by_id(dugout_id)
		var plant_seconds: float = float(dugout.get("plant_seconds", 0.0))
		active = {
			"kind": "dugout_charge",
			"target_id": dugout_id,
			"started_at": time,
			"duration": plant_seconds,
			"clear_duration": 0.0,
			"capture_duration": 0.0,
			"cleared": false,
			"captured": false,
		}
		return _action_result(true, "", "dugout_charge", dugout_id, plant_seconds)

	func cancel_action() -> Dictionary:
		if active == null:
			return _action_result(false, "no_action")
		var cancelled: String = str((active as Dictionary)["kind"])
		var target: String = str((active as Dictionary)["target_id"])
		active = null
		return _action_result(true, cancelled, "cancel", target)

	func _active_action_deadline() -> Variant:
		if active == null:
			return null
		var action: Dictionary = active as Dictionary
		if str(action["kind"]) == "node_action":
			if not bool(action.get("cleared", false)):
				return float(action["started_at"]) + float(action.get("clear_duration", 0.0))
			return (
				float(action["started_at"])
				+ float(action.get("clear_duration", 0.0))
				+ float(action.get("capture_duration", 0.0))
			)
		return float(action["started_at"]) + float(action["duration"])

	func _process_active_action(events: Array) -> bool:
		if active == null:
			return false
		var action: Dictionary = active as Dictionary
		var deadline: Variant = _active_action_deadline()
		if deadline == null or time < float(deadline) - EPS:
			return false
		var kind: String = str(action["kind"])
		var target_id: String = str(action["target_id"])
		if kind == "wire_cut":
			wire_states[target_id] = "open"
			events.append(_event(
				time, "wire_gap_open", {"wire_id": target_id, "cause": "cut"}
			))
			active = null
			return true
		if kind == "dugout_charge":
			var dugout: Dictionary = _dugout_by_id(target_id)
			dugout_states[target_id] = "charge_planted"
			dugout_fuses[target_id] = time + float(dugout.get("fuse_seconds", 0.0))
			events.append(_event(
				time, "dugout_charge_planted",
				{"dugout_id": target_id, "fuse_seconds": float(dugout.get("fuse_seconds", 0.0))}
			))
			active = null
			return true
		var node: Dictionary = _node_by_id(target_id)
		if not bool(action.get("cleared", false)):
			node_states[target_id] = "cleared"
			action["cleared"] = true
			events.append(_event(
				time, "node_cleared", {"node_id": target_id, "role": str(node.get("role", ""))}
			))
			if float(action.get("capture_duration", 0.0)) <= EPS:
				node_states[target_id] = "captured"
				action["captured"] = true
				events.append(_event(
					time, "node_captured", {"node_id": target_id, "role": str(node.get("role", ""))}
				))
				active = null
			return true
		node_states[target_id] = "captured"
		action["captured"] = true
		events.append(_event(
			time, "node_captured", {"node_id": target_id, "role": str(node.get("role", ""))}
		))
		active = null
		return true

	func _process_fuses(events: Array) -> bool:
		var keys: Array = dugout_fuses.keys()
		keys.sort()
		for key in keys:
			var dugout_id: String = str(key)
			var end_at: float = float(dugout_fuses[dugout_id])
			if time >= end_at - EPS:
				dugout_fuses.erase(dugout_id)
				dugout_states[dugout_id] = "destroyed"
				var dugout: Dictionary = _dugout_by_id(dugout_id)
				events.append(_event(
					time, "dugout_detonated",
					{"dugout_id": dugout_id, "role": str(dugout.get("role", ""))}
				))
				return true
		return false

	func _spawn_wave(wave_index: int, events: Array) -> void:
		var plan: Array = mission["phase_plan"] as Array
		var spec: Dictionary = plan[phase_index] as Dictionary
		var waves: Array = spec.get("waves", []) as Array
		var wave: Dictionary = waves[wave_index] as Dictionary
		var lane_ids: Array = []
		for role in (wave.get("lane_roles", []) as Array):
			var lane: Dictionary = _lane_for(str(role), enemy_side)
			if not lane.is_empty():
				lane_ids.append(str(lane["id"]))
		if lane_ids.is_empty():
			last_error = "counterattack wave has no lanes"
			return
		var picks: Array = []
		var size: int = int(wave.get("size", 0))
		for _i in range(size):
			picks.append(lane_ids[rng.randrange(lane_ids.size())])
		wave_picks.append(picks.duplicate())
		waves_spawned += 1
		ca_state = "active"
		ca_deadline_at = time + float(wave.get("repel_seconds", 0.0))
		events.append(_event(
			time, "wave_spawned",
			{
				"index": wave_index,
				"size": size,
				"lanes": picks.duplicate(),
				"side": enemy_side,
			}
		))

	func _process_counterattack(events: Array) -> bool:
		if phase() != "counterattack":
			return false
		if ca_deadline_at == null:
			return false
		if time < float(ca_deadline_at) - EPS:
			return false
		var plan: Array = mission["phase_plan"] as Array
		var spec: Dictionary = plan[phase_index] as Dictionary
		if ca_state == "warning":
			_spawn_wave(0, events)
			return true
		if ca_state == "delay":
			_spawn_wave(waves_spawned, events)
			return true
		if ca_state == "active":
			var waves: Array = spec.get("waves", []) as Array
			var wave_index: int = waves_repelled
			var wave: Dictionary = waves[wave_index] as Dictionary
			waves_repelled += 1
			events.append(_event(
				time, "wave_repelled",
				{"index": wave_index, "size": int(wave.get("size", 0))}
			))
			if waves_repelled >= waves.size():
				ca_state = "done"
				ca_deadline_at = null
			else:
				var next_wave: Dictionary = waves[waves_spawned] as Dictionary
				ca_state = "delay"
				ca_deadline_at = time + float(next_wave.get("delay_seconds", 0.0))
			return true
		return false

	func _process_wire_opens(events: Array) -> bool:
		if phase() != "barrage":
			return false
		var keys: Array = wire_states.keys()
		keys.sort()
		for key in keys:
			var wire_id: String = str(key)
			if str(wire_states[wire_id]) != "pending":
				continue
			var open_time: float = float(_wire_open_times.get(wire_id, 0.0))
			if phase_elapsed() >= open_time - EPS:
				wire_states[wire_id] = "open"
				events.append(_event(
					time, "wire_gap_open", {"wire_id": wire_id, "cause": "barrage"}
				))
				return true
		return false

	func _phase_completion_due() -> bool:
		var plan: Array = mission["phase_plan"] as Array
		var spec: Dictionary = plan[phase_index] as Dictionary
		var spec_phase: String = str(spec["phase"])
		if spec_phase == "counterattack":
			return ca_state == "done"
		if spec_phase == "relief":
			return false
		var trigger: Variant = spec.get("trigger", null)
		if trigger != null and str(trigger) == "barrage_lift":
			if _barrage_schedule == null:
				return false
			return (
				phase() == "barrage"
				and phase_elapsed() >= float((_barrage_schedule as Dictionary)["lift_time_s"]) - EPS
			)
		if trigger != null and str(trigger) == "objectives_complete":
			return objectives_complete()
		var duration: Variant = spec.get("duration_seconds", null)
		if duration != null:
			return phase_elapsed() >= float(duration) - EPS
		return false

	func _complete_phase(events: Array) -> bool:
		var plan: Array = mission["phase_plan"] as Array
		var spec: Dictionary = plan[phase_index] as Dictionary
		var phase_name: String = str(spec["phase"])
		if phase_name == "barrage":
			var keys: Array = wire_states.keys()
			keys.sort()
			for key in keys:
				var wire_id: String = str(key)
				if str(wire_states[wire_id]) == "pending":
					wire_states[wire_id] = "open"
					events.append(_event(
						time, "wire_gap_open",
						{"wire_id": wire_id, "cause": "barrage_lift"}
					))
			events.append(_event(time, "barrage_lift", {"line_m": barrage_line_m()}))
		var next_index: int = phase_index + 1
		if next_index >= plan.size():
			_set_victory("phase_plan_complete", events)
			return true
		var next_spec: Dictionary = plan[next_index] as Dictionary
		_setup_phase(next_index)
		events.append(_event(
			time, "phase_changed",
			{"from": phase_name, "to": str(next_spec["phase"]), "index": next_index}
		))
		if str(next_spec["phase"]) == "barrage":
			events.append(_event(time, "zero_hour", {"phase": "barrage"}))
		if str(next_spec["phase"]) == "counterattack":
			events.append(_event(
				time, "counterattack_warning",
				{
					"waves": (next_spec.get("waves", []) as Array).size(),
					"warning_seconds": float(next_spec.get("warning_seconds", 0.0)),
				}
			))
		if str(next_spec["phase"]) == "relief":
			var anchor: Dictionary = relief_anchor()
			var anchor_pos: Array = anchor["pos"] as Array
			events.append(_event(
				time, "relief_arrived",
				{
					"node_id": str(anchor["id"]),
					"role": str(anchor["role"]),
					"side": str(anchor["side"]),
					"pos": [float(anchor_pos[0]), float(anchor_pos[1])],
				}
			))
		return true

	func _process_due(events: Array) -> bool:
		if time >= float(mission["time_limit_seconds"]) - EPS:
			_set_loss("timeout", events)
			return true
		var plan: Array = mission["phase_plan"] as Array
		var spec: Dictionary = plan[phase_index] as Dictionary
		var trigger: Variant = spec.get("trigger", null)
		var max_seconds: Variant = spec.get("max_seconds", null)
		if (
			max_seconds != null
			and trigger != null
			and str(trigger) == "objectives_complete"
			and not objectives_complete()
			and time >= phase_started_at + float(max_seconds) - EPS
		):
			_set_loss("phase_timeout", events)
			return true
		if _process_active_action(events):
			return true
		if _process_fuses(events):
			return true
		if _process_counterattack(events):
			return true
		if _process_wire_opens(events):
			return true
		if _phase_completion_due():
			return _complete_phase(events)
		return false

	func _next_deadline() -> float:
		var candidates: Array = [float(mission["time_limit_seconds"])]
		var plan: Array = mission["phase_plan"] as Array
		var spec: Dictionary = plan[phase_index] as Dictionary
		var complete: bool = objectives_complete()
		var trigger: Variant = spec.get("trigger", null)
		var max_seconds: Variant = spec.get("max_seconds", null)
		if (
			max_seconds != null
			and trigger != null
			and str(trigger) == "objectives_complete"
			and not complete
		):
			candidates.append(phase_started_at + float(max_seconds))
		var action_deadline: Variant = _active_action_deadline()
		if action_deadline != null:
			candidates.append(float(action_deadline))
		for value in dugout_fuses.values():
			candidates.append(float(value))
		if phase() == "barrage":
			var keys: Array = wire_states.keys()
			keys.sort()
			for key in keys:
				var wire_id: String = str(key)
				if str(wire_states[wire_id]) == "pending":
					candidates.append(
						phase_started_at + float(_wire_open_times.get(wire_id, 0.0))
					)
		if str(spec["phase"]) == "counterattack":
			if ca_deadline_at != null:
				candidates.append(float(ca_deadline_at))
		elif str(spec["phase"]) == "relief":
			pass
		elif trigger != null and str(trigger) == "barrage_lift":
			if _barrage_schedule != null:
				candidates.append(
					phase_started_at + float((_barrage_schedule as Dictionary)["lift_time_s"])
				)
		elif spec.get("duration_seconds", null) != null:
			candidates.append(phase_started_at + float(spec["duration_seconds"]))
		var best: float = float(candidates[0])
		for value in candidates:
			best = minf(best, float(value))
		return best

	func step(dt: Variant) -> Array:
		var delta_v: Variant = _non_negative(dt, "dt")
		if _is_error(delta_v):
			last_error = str((delta_v as Dictionary)["error"])
			return [{"error": last_error}]
		var delta: float = float(delta_v)
		var events: Array = pending_events.duplicate(true)
		pending_events = []
		if outcome != "":
			return events
		if not started_emitted:
			started_emitted = true
			events.append(_event(
				0.0, "phase_started", {"index": phase_index, "phase": phase()}
			))
		var target_time: float = time + delta
		var guard: int = 0
		while true:
			guard += 1
			if guard > 5000:
				last_error = "sector timeline step did not converge"
				break
			while outcome == "":
				if not _process_due(events):
					break
			if outcome != "":
				break
			var next_deadline: float = _next_deadline()
			if next_deadline > target_time + EPS:
				time = target_time
				break
			if next_deadline > time + 1e-12:
				time = next_deadline
				continue
			if target_time <= time + 1e-12:
				break
			time = minf(target_time, time + 1e-9)
		return events

	func snapshot() -> Dictionary:
		var sorted_fuses: Dictionary = {}
		var fuse_keys: Array = dugout_fuses.keys()
		fuse_keys.sort()
		for key in fuse_keys:
			sorted_fuses[str(key)] = float(dugout_fuses[key])
		var picks_out: Array = []
		for picks in wave_picks:
			var row: Array = []
			for lane in (picks as Array):
				row.append(str(lane))
			picks_out.append(row)
		var pending_out: Array = []
		for event in pending_events:
			var ev: Dictionary = event as Dictionary
			pending_out.append({
				"time": float(ev.get("time", 0.0)),
				"name": str(ev.get("name", "")),
				"data": (ev.get("data", {}) as Dictionary).duplicate(true),
			})
		return {
			"schema": "janus-ww1-sector-state-v1",
			"sector_id": str(sector["id"]),
			"mission_id": str(mission["id"]),
			"player_side": player_side,
			"rng_state": rng.state,
			"started_emitted": started_emitted,
			"time": time,
			"phase_index": phase_index,
			"phase_started_at": phase_started_at,
			"outcome": outcome,
			"outcome_reason": outcome_reason,
			"node_states": node_states.duplicate(true),
			"dugout_states": dugout_states.duplicate(true),
			"dugout_fuses": sorted_fuses,
			"wire_states": wire_states.duplicate(true),
			"active": (active as Dictionary).duplicate(true) if active != null else null,
			"ca_state": ca_state,
			"ca_deadline_at": ca_deadline_at,
			"waves_spawned": waves_spawned,
			"waves_repelled": waves_repelled,
			"wave_picks": picks_out,
			"pending_events": pending_out,
		}
