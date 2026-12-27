class_name MapLivelinessRules
extends RefCounted

## Deterministic authored map-liveliness rules: landmark kinds/footprints,
## roadside visual patrol routes, and pure pose sampling for animated visual
## dressing. Purely presentational; no gameplay or network state lives here.

const LANDMARK_KINDS: Array[String] = [
	"checkpoint",
	"field_kitchen",
	"aid_post",
	"supply_dump",
	"mortar_pit",
	"aa_post",
	"artillery_pit",
	"bivouac",
	"farmstead",
	"ruined_farm",
	"glider_wreck",
	"convoy",
	"roadside_shrine",
	"bocage_gate",
	"dugout_trench",
	"wreck_truck",
]

const KIND_FOOTPRINTS := {
	"checkpoint": 5.2,
	"field_kitchen": 5.2,
	"aid_post": 5.0,
	"supply_dump": 5.0,
	"mortar_pit": 5.5,
	"aa_post": 5.2,
	"artillery_pit": 6.2,
	"bivouac": 6.5,
	"farmstead": 6.0,
	"ruined_farm": 7.0,
	"glider_wreck": 10.5,
	"convoy": 9.5,
	"roadside_shrine": 3.2,
	"bocage_gate": 4.0,
	"dugout_trench": 6.0,
	"wreck_truck": 5.0,
}

const FLAG_ANCHOR_LOCAL := {
	"checkpoint": Vector2(-3.2, -2.6),
	"field_kitchen": Vector2(2.9, -3.0),
	"aid_post": Vector2(-3.1, -3.1),
	"bivouac": Vector2(3.4, -3.0),
	"supply_dump": Vector2(3.3, 2.5),
}

const SENTRY_ANCHOR_LOCAL := {
	"checkpoint": Vector2(1.4, 2.3),
	"dugout_trench": Vector2(0.4, 1.9),
	"mortar_pit": Vector2(1.2, 2.2),
	"aa_post": Vector2(-1.6, 2.2),
	"artillery_pit": Vector2(1.8, 2.7),
}

const MAX_LANDMARKS := 56
const MAX_SENTRIES := 12
const MAX_PATROL_ROUTES := 4
const MAX_PATROL_SOLDIERS := 8
const MAX_AMBIENT_FLAGS := 18
const MAX_AMBIENT_FIRE_LIGHTS := 8
const MAX_AMBIENT_SMOKE_EMITTERS := 16
const MAX_LIVELINESS_GLOWS := 18
const MAX_BIRD_FLOCKS := 2

const PATROL_SPEED := 1.15
const PATROL_ROAD_OFFSET := 2.4
const PATROL_ROUTE_START_FRAC := 0.20
const PATROL_ROUTE_END_FRAC := 0.80
const PATROL_VISIBLE_RADIUS := 245.0
const SENTRY_VISIBLE_RADIUS := 190.0
const AMBIENT_VISIBILITY_RANGE := 245.0
const CLUSTER_VISIBILITY_RANGE := 420.0
const CLUSTER_MAX_SURFACES := 12

const PATROL_ROUTE_SPECS: Array[Dictionary] = [
	{"id": "patrol_village_leg", "road_id": "village_country_road", "side": 1.0, "faction": "allies", "phase": 0.0},
	{"id": "patrol_hill_leg", "road_id": "hill_country_road", "side": -1.0, "faction": "enemy", "phase": 0.37},
	{"id": "patrol_depot_leg", "road_id": "depot_country_road", "side": 1.0, "faction": "enemy", "phase": 0.63},
	{"id": "patrol_farm_leg", "road_id": "farm_country_road", "side": -1.0, "faction": "allies", "phase": 0.81},
]

const BIRD_FLOCK_DEFS: Array[Dictionary] = [
	{"id": "fields", "center": Vector2(-310.0, 190.0), "height": 36.0, "phase": 1.4},
	{"id": "pond", "center": Vector2(430.0, 610.0), "height": 31.0, "phase": 3.1},
]


static func kind_is_valid(kind: String) -> bool:
	return LANDMARK_KINDS.has(kind)


static func footprint_for_kind(kind: String) -> float:
	return float(KIND_FOOTPRINTS.get(kind, 5.0))


static func flag_anchor_for_kind(kind: String) -> Variant:
	if FLAG_ANCHOR_LOCAL.has(kind):
		return FLAG_ANCHOR_LOCAL[kind]
	return null


static func sentry_anchor_for_kind(kind: String) -> Variant:
	if SENTRY_ANCHOR_LOCAL.has(kind):
		return SENTRY_ANCHOR_LOCAL[kind]
	return null


static func landmark_footprint_zones(layout: Dictionary) -> Array:
	var zones: Array = []
	var landmarks: Array = layout.get("landmarks", [])
	for raw_landmark in landmarks:
		if typeof(raw_landmark) != TYPE_DICTIONARY:
			continue
		var landmark: Dictionary = raw_landmark
		var kind := str(landmark.get("kind", ""))
		if not kind_is_valid(kind):
			continue
		var center: Vector3 = landmark.get("center", Vector3.ZERO)
		zones.append([Vector3(center.x, 0.0, center.z), footprint_for_kind(kind)])
	return zones


static func patrol_routes(layout: Dictionary) -> Array:
	var routes: Array = []
	var roads: Array = layout.get("roads", [])
	for raw_spec in PATROL_ROUTE_SPECS:
		if routes.size() >= MAX_PATROL_ROUTES:
			break
		var spec: Dictionary = raw_spec
		var road_id := str(spec.get("road_id", ""))
		var road := _road_by_id(roads, road_id)
		if road.is_empty():
			continue
		var a: Vector3 = road.get("a", Vector3.ZERO)
		var b: Vector3 = road.get("b", Vector3.ZERO)
		var flat := Vector2(b.x - a.x, b.z - a.z)
		var length := flat.length()
		if length < 20.0:
			continue
		var dir := flat / length
		var perp := Vector2(-dir.y, dir.x)
		var width := float(road.get("width", 4.0))
		var lateral := float(spec.get("side", 1.0)) * (width * 0.5 + PATROL_ROAD_OFFSET)
		var start_pt := Vector2(a.x, a.z) + flat * PATROL_ROUTE_START_FRAC + perp * lateral
		var end_pt := Vector2(a.x, a.z) + flat * PATROL_ROUTE_END_FRAC + perp * lateral
		var route_len := start_pt.distance_to(end_pt)
		if route_len < 10.0:
			continue
		routes.append({
			"id": str(spec.get("id", "patrol")),
			"road_id": road_id,
			"a": Vector3(start_pt.x, 0.0, start_pt.y),
			"b": Vector3(end_pt.x, 0.0, end_pt.y),
			"length": route_len,
			"speed": PATROL_SPEED,
			"phase": float(spec.get("phase", 0.0)),
			"faction": str(spec.get("faction", "allies")),
		})
	return routes


static func _road_by_id(roads: Array, road_id: String) -> Dictionary:
	for raw_road in roads:
		if typeof(raw_road) != TYPE_DICTIONARY:
			continue
		var road: Dictionary = raw_road
		if str(road.get("id", "")) == road_id:
			return road
	return {}


static func patrol_sample(route: Dictionary, time_s: float) -> Dictionary:
	var length := maxf(1.0, float(route.get("length", 1.0)))
	var speed := maxf(0.05, float(route.get("speed", PATROL_SPEED)))
	var phase := float(route.get("phase", 0.0))
	var cycle := length * 2.0
	var travel := fposmod(time_s * speed + phase * cycle, cycle)
	var forward := travel <= length
	var distance := travel if forward else cycle - travel
	var a: Vector3 = route.get("a", Vector3.ZERO)
	var b: Vector3 = route.get("b", Vector3.ZERO)
	var delta := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var span := delta.length()
	var dir := delta / span if span > 0.001 else Vector3(0.0, 0.0, 1.0)
	var pos := Vector3(a.x + dir.x * distance, 0.0, a.z + dir.z * distance)
	var yaw := atan2(dir.x, dir.z)
	if not forward:
		yaw = atan2(-dir.x, -dir.z)
	return {
		"pos": pos,
		"yaw": yaw,
		"forward": forward,
		"distance": distance,
		"step_phase": time_s * speed * 3.4 + phase * TAU,
	}


static func sentry_pose(time_s: float, base_yaw: float, phase: float) -> Dictionary:
	return {
		"yaw": base_yaw + sin(time_s * 0.45 + phase) * 0.20,
		"bob": sin(time_s * 1.4 + phase) * 0.006,
	}


static func flag_pose(time_s: float, base_yaw: float, phase: float) -> Dictionary:
	var sway := sin(time_s * 2.4 + phase)
	return {
		"yaw": base_yaw + sway * 0.25,
		"offset": Vector3(sway * 0.05, 0.0, 0.0),
	}
