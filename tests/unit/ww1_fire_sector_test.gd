extends "res://tests/framework/test_case.gd"

## Deterministic fire-sector sightline/cover geometry tests for the WW1 trench
## map. Asserts that the lowered fire-bay lip (tools/ww1_art/pocket_field.py)
## lets a standing soldier's eye clear the near parapet so they can fire over it
## from the fire step / trench floor, while a crouched soldier's eye stays
## shielded behind the lip, for all six combat fire positions on both sides.
## No GPU: all assertions are heightfield maths over the committed pocket.

const POCKET_DIR := "res://game/assets/eras/ww1/pocket"
const META_PATH := POCKET_DIR + "/pocket.meta.json"

const SIDE_BRITISH := "british_commonwealth"
const SIDE_GERMAN := "german_empire"
const FIRE_ROLES := [
	"front_bay_1", "front_bay_2", "front_traverse",
	"front_strongpoint", "front_dugout_position", "listening_post",
]
# Deep fire trenches must give standing-over / crouch-under cover. The listening
# post is an intentionally shallow sap (its ground is already below standing eye),
# so only it is exempted from the crouch-shield / raised-lip assertions.
const DEEP_ROLES := [
	"front_bay_1", "front_bay_2", "front_traverse",
	"front_strongpoint", "front_dugout_position",
]

var _field: WW1TerrainField
var _anchors: Dictionary = {}


func before_each() -> void:
	if _field == null:
		_field = WW1TerrainField.new()
		var err: int = _field.load_from_dir(POCKET_DIR)
		assert_eq(err, OK, "pocket terrain field should load")
	if _anchors.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(META_PATH))
		assert_true(parsed is Dictionary, "pocket meta JSON should parse")
		for a_v in (parsed as Dictionary).get("anchors", []) as Array:
			var a: Dictionary = a_v as Dictionary
			_anchors["%s|%s" % [str(a.get("side", "")), str(a.get("role", ""))]] = a


func _fire_anchor(side: String, role: String) -> Dictionary:
	return _anchors.get("%s|%s" % [side, role], {}) as Dictionary


func _lip_crest(anchor: Dictionary, side: String) -> float:
	var pos: Array = anchor["pos"] as Array
	var x: float = float(pos[0])
	var z: float = float(pos[2])
	# Facing toward No Man's Land: -Z from the British line, +Z mirrored.
	var dir: Vector2 = Vector2(0.0, -1.0) if side == SIDE_BRITISH else Vector2(0.0, 1.0)
	return _field.forward_crest(x, z, dir, 0.3, 3.0, 0.2)


func test_fire_bay_lip_standing_clears_crouch_shielded() -> void:
	var checked: int = 0
	for side in [SIDE_BRITISH, SIDE_GERMAN]:
		for role in FIRE_ROLES:
			var anchor: Dictionary = _fire_anchor(side, role)
			assert_false(anchor.is_empty(), "missing fire anchor %s_%s" % [side, role])
			var pos: Array = anchor["pos"] as Array
			var floor: float = float(pos[1])
			var crest: float = _lip_crest(anchor, side)
			var stand_eye: float = floor + WW1TerrainField.STAND_EYE_M
			var crouch_eye: float = floor + WW1TerrainField.CROUCH_EYE_M
			# A standing soldier sees over the lip.
			assert_true(
				crest <= stand_eye + 0.05,
				"%s_%s: standing eye %.2f should clear the crest %.2f" % [side, role, stand_eye, crest]
			)
			if DEEP_ROLES.has(role):
				# Crouching on the floor stays shielded behind the lowered lip.
				assert_true(
					crest >= crouch_eye + 0.02,
					"%s_%s: crouched eye %.2f should stay below the crest %.2f" % [side, role, crouch_eye, crest]
				)
				# The lip is a real raised lip above the floor, not a flat excavation.
				assert_true(crest > floor + 0.8, "%s_%s lip should remain a raised lip above the floor" % [side, role])
			checked += 1
	assert_eq(checked, 12, "all six fire positions per side verified")


func test_fire_bay_british_german_geometry_is_mirrored() -> void:
	# The fire lip is applied symmetrically: mirrored positions share heights.
	for role in FIRE_ROLES:
		var brit: Dictionary = _fire_anchor(SIDE_BRITISH, role)
		var ger: Dictionary = _fire_anchor(SIDE_GERMAN, role)
		assert_in_delta(float((brit["pos"] as Array)[1]), float((ger["pos"] as Array)[1]), 1e-3,
			"mirrored floor heights match for %s" % role)
		assert_in_delta(float((brit["pos"] as Array)[0]), -float((ger["pos"] as Array)[0]), 1e-3)
		assert_in_delta(float((brit["pos"] as Array)[2]), -float((ger["pos"] as Array)[2]), 1e-3)


func test_terrain_field_sightline_and_cover_helpers() -> void:
	# forward_crest returns the max ground height along a ray.
	var x: float = -18.06
	var z: float = 89.2
	var crest: float = _field.forward_crest(x, z, Vector2(0.0, -1.0), 0.0, 2.0, 0.25)
	assert_greater(crest, _field.ground_height(x, z), "front lip rises above the trench floor")
	assert_less(crest, _field.ground_height(x, z) + WW1TerrainField.STAND_EYE_M + 0.35)
	# cover_normalized is 0..1 and mirrors the 4-sample rise classification.
	var floor_cover: float = _field.cover_normalized(x, z)
	assert_true(floor_cover > 0.5, "deep trench floor should classify as covered")
	assert_true(floor_cover <= 1.0)
	# los_clear: terrain-only raycast, blocked when a column rises into the line.
	assert_true(_field.los_clear(x, _field.ground_height(x, z) + 1.9, z, x, 9.0, z - 20.0))
	assert_false(_field.los_clear(x, 0.0, z, x, 0.05, z - 10.0), "ground-level ray should hit the trench walls")
