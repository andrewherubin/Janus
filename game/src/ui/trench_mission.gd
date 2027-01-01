extends Node3D

## Lean playable WW1 Juniper Trench mission runtime (assault + defense, both
## sides). Reuses the compiled 256 m pocket world, WW1SectorRules phase/wave/
## objective machine, WW1TerrainField grounding, WW1MovementRules heavy-sim
## movement, WW1ActionTimeline weapon handling, Feel Lab FP rig/audio bridge,
## shared character GLBs + animation library for enemies, pooled FX and a
## minimal atmospheric HUD. Solo playable; host-authoritative snapshot/apply
## and co-op revive hooks are exposed for later wiring.

signal mission_ready
signal mission_ended(result: Dictionary)

const WORLD_SCRIPT = preload("res://game/src/ui/ww1_pocket_world.gd")
const PLAYER_SCRIPT = preload("res://game/src/ui/trench_player.gd")
const ENEMY_SCRIPT = preload("res://game/src/ui/trench_enemy_actor.gd")
const FX_SCRIPT = preload("res://game/src/ui/trench_fx.gd")
const HUD_SCRIPT = preload("res://game/src/ui/trench_mission_hud.gd")
const AMBIENT_SCRIPT = preload("res://game/src/ui/ambient_battle.gd")
const Rules = preload("res://game/src/rules/ww1_trench_mission_rules.gd")
const Ballistics = preload("res://game/src/rules/ww1_ballistics_rules.gd")
const AudioRules = preload("res://game/src/rules/ww1_audio_rules.gd")
const Guidance = preload("res://game/src/rules/ww1_guidance_rules.gd")
const WaypointScript = preload("res://game/src/ui/trench_waypoint_marker.gd")

const SECTOR_PATH := "res://game/data/eras/ww1/sector_ancre_juniper.json"
const MISSIONS_PATH := "res://game/data/eras/ww1/missions_ww1.json"
const ENEMIES_PATH := "res://game/data/enemies.json"
const ROLES_PATH := "res://game/data/eras/ww1/roles_ww1.json"
const LIBRARY_PATH := "res://game/assets/eras/ww1/animations/ww1_animation_library.res"
const GRIP_PATH := "res://game/assets/eras/ww1/characters/grip_poses.json"
const CHAR_DIR := "res://game/assets/eras/ww1/characters/"
const WEAPON_DIR := "res://game/assets/eras/ww1/weapons/"
const MISSION_IDS := ["ww1_over_the_top", "ww1_stand_to"]
const PROJECTILE_POOL := 128
const PROJECTILE_TRAIL_MAX_DISTANCE_M := 220.0
const PROJECTILE_TERRAIN_SAMPLE_M := 0.45
const PLAYER_HIT_CAPSULE_RADIUS_M := 0.32
const ENEMY_EXPOSED_COVER_MAX := 0.35
const MAX_EXPOSED_ADVANCERS := 4
const PROBE_TELEGRAPH_LEAD_S := 6.0
const ENEMY_EXPOSED_FIRE_RANGE_BONUS_M := 16.0
const ENEMY_EXPOSED_TOP_DAMAGE_MULT := 1.25
const ENEMY_SUPPRESSION_TIME_S := 2.2
const ENEMY_SUPPRESSION_RADIUS_M := 4.5
const GARRISON_SUPPRESSION_TIME_S := 2.4
const GARRISON_SUPPRESSION_RADIUS_M := 5.5
# Enemy locomotion smoothing: accelerate/decelerate toward the target stride
# speed and settle onto ground height instead of snapping velocity/position, so
# advancing soldiers start, turn and stop without foot-slide or jerky pops.
const ENEMY_ACCEL_RATE := 9.0
const ENEMY_DECEL_RATE := 13.0
const ENEMY_GROUND_SETTLE_MPS := 12.0
const SIDE_ALIASES := {
	"british": Rules.SIDE_BRITISH,
	"british_commonwealth": Rules.SIDE_BRITISH,
	"german": Rules.SIDE_GERMAN,
	"german_empire": Rules.SIDE_GERMAN,
}
const SIDE_LABELS := {Rules.SIDE_BRITISH: "British Commonwealth", Rules.SIDE_GERMAN: "German Empire"}
const ROLE_LABELS := {
	"front_bay_1": "Fire Bay I",
	"front_bay_2": "Fire Bay II",
	"front_traverse": "Traverse",
	"front_strongpoint": "Strongpoint",
	"front_dugout": "Dugout",
	"front_line": "Front Line",
	"listening_post": "Listening Post",
}
const PHASE_BANNERS := {
	"prep": ["STAND TO", "Reconnoitre the line and prepare to move"],
	"barrage": ["ZERO HOUR", "Creeping barrage away — wait for it to lift"],
	"assault": ["OVER THE TOP", "Keep close behind the fire and clear the objectives"],
	"consolidate": ["CONSOLIDATE", "Dig in and watch No Man's Land"],
	"counterattack": ["COUNTERATTACK", "Stand to the parapet and repel the waves"],
	"relief": ["RELIEF", "Hand over the line and withdraw"],
}
const CLOCK_TEXT_PHASE := {
	"prep": "PREP",
	"barrage": "BARRAGE",
	"assault": "ASSAULT",
	"consolidate": "CONSOLIDATE",
	"counterattack": "COUNTERATTACK",
	"relief": "RELIEF",
}

var args: Dictionary = {}
var mission_id: String = "ww1_over_the_top"
var player_side: String = Rules.SIDE_BRITISH
var enemy_side: String = Rules.SIDE_GERMAN
var seed_value: int = 1916
var anchor_side: String = Rules.SIDE_BRITISH
var mission_kind: String = "assault"
var probe_mode: bool = false
var auto_advance: bool = true
var override_mission_id: String = ""
var override_side: String = ""
var override_seed: int = -1
var flow_mode: bool = false
var force_probe_mode: bool = false
var force_no_briefing: bool = false
var ready_done: bool = false
var load_failed: bool = false
var load_stats: Dictionary = {}
var load_error: String = ""

var sector_raw: Dictionary = {}
var mission_raw: Dictionary = {}
var enemies_raw: Dictionary = {}
var roles_raw: Dictionary = {}
var world: Node3D
var field: WW1TerrainField
var pocket_meta: Dictionary = {}
var pocket_kit: Dictionary = {}
var state: RefCounted
var player: Node3D
var kit_colliders: WW1KitColliders
var fx: Node3D
var ambient: Node3D
var enemy_root: Node3D
var hud: CanvasLayer
var grip_doc: Dictionary = {}
var library: AnimationLibrary
var templates: Dictionary = {}

var enemies: Array = []
var next_enemy_id: int = 1
var kills: int = 0
var shots_hit: int = 0
var _projectiles: Array = []
var _projectile_cursor: int = 0
var _projectile_id_next: int = 1
var projectiles_spawned_total: int = 0
var _extraction_pos: Vector3 = Vector3.ZERO
var _extraction_radius_m: float = 9.0
var _extraction_inside: bool = false
var grenades: Array = []
var grenade_meshes: Array = []
var grenade_cursor: int = 0
var _grenade_mesh: SphereMesh
var _grenade_mat: StandardMaterial3D

var anchors: Dictionary = {}
var traversal_anchors: Array = []
var _wire_world: Dictionary = {}
var _wire_gap_by_belt: Dictionary = {}
var _objectives_cache: Array = []
var _own_front_rules: Vector2 = Vector2(0.0, 90.0)
var _enemy_front_rules: Vector2 = Vector2(0.0, -90.0)
var _attack_dir_rules: Vector2 = Vector2(0.0, -1.0)
var _world_own_front: Vector2 = Vector2.ZERO
var _world_enemy_front: Vector2 = Vector2.ZERO
var _world_attack_dir: Vector2 = Vector2(0.0, -1.0)

var _rng_ai: RandomNumberGenerator = RandomNumberGenerator.new()
var _rng_combat: RandomNumberGenerator = RandomNumberGenerator.new()
var _rng_vfx: RandomNumberGenerator = RandomNumberGenerator.new()
var _sound_seq: int = 0

var mission_elapsed: float = 0.0
var mission_finished: bool = false
var result: Dictionary = {}
var _last_phase: String = ""
var _briefing_done: bool = false
var _no_briefing: bool = false
var _virtual_input: Dictionary = {}
var _virtual_interact_edge: bool = false
var _debug_interact_hold: bool = false
var _interact_hold_consumed: bool = false
var _barrage_emit_accum: float = 0.0
var _barrage_audio_accum: float = 0.0
var _atmos_artillery_next_s: float = 0.0
var _atmos_battle_next_s: float = 0.0
var _atmos_seq: int = 0
var _atmos_artillery_played: int = 0
var _atmos_battle_played: int = 0
var _atmos_last_event: String = ""
var _probe_index: int = 0
var _probe_spawned: int = 0
var _probe_warned_index: int = 0
var _wave_meta: Dictionary = {}
var _was_bayonet_window: bool = false
var _player_gunfire_alert_t: float = 0.0
var _overlay_frame: int = 0
var _ambient_set: bool = false
var _detail_emitters: Array = []
var _started_ms: int = 0
var _ready_ms: int = 0
var _background_loading: bool = false
var _templates_loaded: Array = []
var _result_panel_shown: bool = false
var _loading_layer: CanvasLayer
var _loading_shown_ms: int = 0
var _waypoint_markers: Array = []
var _guidance: Dictionary = {}
var _guide_time: float = 0.0
var mission_enemy_shots: int = 0
var mission_enemy_hits: int = 0
var mission_enemy_near_misses: int = 0
var garrison_kills: int = 0
var _incoming_hit_time: float = -1.0
var _incoming_same_time_damage: float = 0.0
var _last_damage_source_world: Vector3 = Vector3.INF


func configure_runtime(options: Dictionary) -> void:
	if options.has("mission_id"):
		override_mission_id = str(options.get("mission_id", ""))
	if options.has("player_side"):
		override_side = str(options.get("player_side", ""))
	if options.has("seed"):
		override_seed = int(options.get("seed", -1))
	if options.has("flow_mode"):
		flow_mode = bool(options.get("flow_mode", false))
	if options.has("briefing") and not bool(options.get("briefing", true)):
		force_no_briefing = true


func _ready() -> void:
	_started_ms = Time.get_ticks_msec()
	args = _parse_args()
	var requested_mission: String = override_mission_id if override_mission_id != "" else str(args.get("mission", "ww1_over_the_top"))
	mission_id = requested_mission if MISSION_IDS.has(requested_mission) else "ww1_over_the_top"
	var requested_side: String = (override_side if override_side != "" else str(args.get("side", Rules.SIDE_BRITISH))).to_lower()
	player_side = str(SIDE_ALIASES.get(requested_side, Rules.SIDE_BRITISH))
	enemy_side = Rules.opponent(player_side)
	if override_seed >= 0:
		seed_value = override_seed
	else:
		seed_value = int(str(args.get("seed", "1916")))
	if flow_mode:
		probe_mode = false
		_no_briefing = force_no_briefing
	else:
		probe_mode = force_probe_mode or str(args.get("probe", "0")) != "0"
		_no_briefing = probe_mode or force_no_briefing or str(args.get("no-briefing", "0")) != "0"
	if not probe_mode and not flow_mode:
		_configure_window(int(str(args.get("width", "1280"))), int(str(args.get("height", "720"))))
	_show_loading_overlay()
	add_to_group("trench_mission")
	_load_mission()


func _show_loading_overlay() -> void:
	_loading_layer = CanvasLayer.new()
	_loading_layer.name = "LoadingOverlay"
	_loading_layer.layer = 60
	add_child(_loading_layer)
	var bg: ColorRect = ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.035, 0.04, 0.036, 1.0)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_loading_layer.add_child(bg)
	var title: Label = Label.new()
	title.text = "JUNIPER TRENCH"
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(0.90, 0.86, 0.74))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.set_anchors_preset(Control.PRESET_CENTER)
	title.position = Vector2(-260.0, -46.0)
	title.size = Vector2(520.0, 44.0)
	_loading_layer.add_child(title)
	var sub: Label = Label.new()
	sub.text = "Moving up to the line..."
	sub.add_theme_font_size_override("font_size", 16)
	sub.add_theme_color_override("font_color", Color(0.70, 0.68, 0.60))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.set_anchors_preset(Control.PRESET_CENTER)
	sub.position = Vector2(-260.0, 4.0)
	sub.size = Vector2(520.0, 26.0)
	_loading_layer.add_child(sub)


func _hide_loading_overlay() -> void:
	if _loading_layer != null and is_instance_valid(_loading_layer):
		_loading_layer.queue_free()
	_loading_layer = null


func _parse_args() -> Dictionary:
	var out: Dictionary = {}
	for raw in OS.get_cmdline_user_args():
		var s: String = String(raw)
		if not s.begins_with("--"):
			continue
		var t: String = s.substr(2)
		var idx: int = t.find("=")
		if idx >= 0:
			out[t.substr(0, idx)] = t.substr(idx + 1)
		else:
			out[t] = "1"
	return out


func _configure_window(width: int, height: int) -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var window: Window = get_window()
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	window.content_scale_factor = 1.0
	window.size = Vector2i(width, height)
	DisplayServer.window_set_size(Vector2i(width, height))
	var screen: Vector2i = DisplayServer.screen_get_size()
	if screen.x > width + 60 and screen.y > height + 80:
		DisplayServer.window_set_position(Vector2i(20, 40))


func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var text: String = FileAccess.get_file_as_string(path)
	return JSON.parse_string(text)


func _load_mission() -> void:
	var sector_v: Variant = _read_json(SECTOR_PATH)
	var missions_v: Variant = _read_json(MISSIONS_PATH)
	var enemies_v: Variant = _read_json(ENEMIES_PATH)
	var roles_v: Variant = _read_json(ROLES_PATH)
	if not (sector_v is Dictionary) or not (missions_v is Dictionary) or not (enemies_v is Dictionary):
		load_failed = true
		load_error = "mission data JSON missing or invalid"
		push_error(load_error)
		return
	sector_raw = sector_v as Dictionary
	enemies_raw = enemies_v as Dictionary if not (enemies_v as Dictionary).has("enemies") else (enemies_v as Dictionary)["enemies"] as Dictionary
	roles_raw = roles_v as Dictionary if roles_v is Dictionary else {}
	anchor_side = str(sector_raw.get("anchor_side", Rules.SIDE_BRITISH))
	var missions_map: Dictionary = (missions_v as Dictionary).get("missions", {}) as Dictionary
	if not missions_map.has(mission_id):
		load_failed = true
		load_error = "unknown mission id %s" % mission_id
		push_error(load_error)
		return
	mission_raw = missions_map[mission_id] as Dictionary
	mission_kind = str(mission_raw.get("kind", "assault"))

	var state_v: Variant = WW1SectorRules.sector_state_from_data(sector_raw, mission_raw, player_side, seed_value)
	if typeof(state_v) == TYPE_DICTIONARY and (state_v as Dictionary).has("error"):
		load_failed = true
		load_error = "sector state error: %s" % str((state_v as Dictionary)["error"])
		push_error(load_error)
		return
	state = state_v as RefCounted
	_rng_ai.seed = seed_value * 31 + 17
	_rng_combat.seed = seed_value * 131 + 71
	_rng_vfx.seed = seed_value * 733 + 9

	library = load(LIBRARY_PATH) as AnimationLibrary
	var grip_v: Variant = _read_json(GRIP_PATH)
	if grip_v is Dictionary:
		grip_doc = grip_v as Dictionary

	load_stats = {"started_ms": _started_ms, "stages": {}, "max_step_ms": 0.0}
	var t_stage: int = Time.get_ticks_msec()
	world = WORLD_SCRIPT.new()
	world.name = "PocketWorld"
	add_child(world)
	world.call("build_async", {"use_kit": true, "compress_textures": false})
	var world_sig: Signal = world.world_ready
	await world_sig
	field = world.get("terrain") as WW1TerrainField
	pocket_meta = world.get("meta") as Dictionary
	pocket_kit = world.get("kit_layout") as Dictionary
	load_stats["stages"]["world_ms"] = Time.get_ticks_msec() - t_stage
	load_stats["world_load"] = world.get("load_stats")
	_apply_weather_preset(str(mission_raw.get("weather", "overcast")))

	t_stage = Time.get_ticks_msec()
	_build_anchor_tables()
	_build_wire_world()
	_refresh_wire_open_states_from_state()
	_build_frame_vectors()
	_build_objective_cache()
	load_stats["stages"]["tables_ms"] = Time.get_ticks_msec() - t_stage

	t_stage = Time.get_ticks_msec()
	# Runtime start at the side's safe rear staging / communication trench
	# anchor (sector spawn_role = rear_staging): ~40 m behind the own front
	# line, out of enemy sight/aggression. The player marches up through the
	# friendly trench system to reach the battleground.
	var anchor: Dictionary = state.spawn_anchor()
	var anchor_pos: Array = anchor.get("pos", [0.0, 130.0]) as Array
	var spawn2: Vector2 = Rules.player_to_world(float(anchor_pos[0]), float(anchor_pos[1]), player_side, anchor_side)
	if anchors.has(str(anchor.get("id", ""))):
		var snapped_a: Array = (anchors[str(anchor.get("id", ""))] as Dictionary).get("pos", [spawn2.x, 0.0, spawn2.y]) as Array
		spawn2 = Vector2(float(snapped_a[0]), float(snapped_a[2]))
	if not field.capsule_standable(spawn2.x, spawn2.y):
		for attempt in range(12):
			var off: Vector2 = Vector2(cos(float(attempt) * 0.52), sin(float(attempt) * 0.52)) * (0.4 + 0.3 * float(attempt))
			if field.capsule_standable(spawn2.x + off.x, spawn2.y + off.y):
				spawn2 += off
				break
	var spawn_y: float = field.ground_height(spawn2.x, spawn2.y)
	var spawn_feet: Vector3 = Vector3(spawn2.x, spawn_y, spawn2.y)
	var to_own_front: Vector2 = _world_own_front - spawn2
	var facing_yaw: float = rad_to_deg(atan2(-to_own_front.x, -to_own_front.y))
	if is_zero_approx(to_own_front.length()):
		facing_yaw = WW1TerrainField.view_yaw_deg_for_side(player_side)
	facing_yaw = fposmod(facing_yaw, 360.0)
	_extraction_pos = _extraction_world_pos()
	_extraction_radius_m = float((state.extraction_anchor() as Dictionary).get("radius_m", 9.0))
	player = PLAYER_SCRIPT.new() as Node3D
	player.name = "Player"
	add_child(player)
	player.interactive = not probe_mode
	var faction_folder: String = str(Rules.FACTION_FOLDER[player_side])
	var weapon_id: String = str(Rules.PRIMARY_WEAPON[player_side])
	var ok_player: bool = bool(player.setup(field, player_side, weapon_id, faction_folder, grip_doc, self, spawn_feet, facing_yaw, seed_value + 5))
	if not ok_player:
		load_failed = true
		load_error = "player setup failed"
		push_error(load_error)
		return
	player.connect("shot_fired", Callable(self, "_on_player_shot_fired"))
	player.connect("grenade_released", Callable(self, "_on_player_grenade_released"))
	player.connect("player_damaged", Callable(self, "_on_player_damaged"))
	player.connect("player_downed", Callable(self, "_on_player_downed"))
	player.interaction_check = Callable(self, "_can_player_move")
	kit_colliders = WW1KitColliders.new()
	kit_colliders.load_from_data(pocket_kit, world.get("kit_manifest") as Dictionary)
	player.set("kit_colliders", kit_colliders)
	load_stats["stages"]["player_ms"] = Time.get_ticks_msec() - t_stage
	load_stats["kit_colliders"] = kit_colliders.collider_count

	t_stage = Time.get_ticks_msec()
	fx = FX_SCRIPT.new()
	fx.name = "CombatFX"
	add_child(fx)
	fx.setup()
	enemy_root = Node3D.new()
	enemy_root.name = "Enemies"
	add_child(enemy_root)
	_setup_grenade_pool()
	_setup_projectile_pool()
	load_stats["stages"]["fx_pool_ms"] = Time.get_ticks_msec() - t_stage

	t_stage = Time.get_ticks_msec()
	hud = HUD_SCRIPT.new()
	hud.name = "HUD"
	add_child(hud)
	load_stats["stages"]["hud_ms"] = Time.get_ticks_msec() - t_stage

	t_stage = Time.get_ticks_msec()
	_ensure_template("char_%s_2" % str(Rules.FACTION_FOLDER[enemy_side]))
	_ensure_template("weapon_%s" % _enemy_visual_weapon())
	load_stats["stages"]["template_lod2_ms"] = Time.get_ticks_msec() - t_stage

	_setup_waypoint_markers()
	_setup_ambient()
	if mission_kind == "assault":
		_spawn_initial_defenders()
	t_stage = Time.get_ticks_msec()
	_setup_ambient_battle()
	load_stats["stages"]["ambient_ms"] = Time.get_ticks_msec() - t_stage
	load_stats["ambient_actors"] = (ambient.call("get_state") as Dictionary).get("actor_count", 0) if ambient != null else 0
	_probe_index = 0
	_refresh_phase_visuals(true)
	player.teleport_to(spawn_feet, facing_yaw)
	_refresh_hud()
	_update_waypoints(0.0)
	load_stats["ready_ms"] = Time.get_ticks_msec() - _started_ms
	_ready_ms = int(load_stats["ready_ms"])
	load_stats["max_step_ms"] = float((load_stats.get("world_load", {}) as Dictionary).get("max_step_ms", 0.0))
	ready_done = true
	_hide_loading_overlay()
	mission_ready.emit()
	print("TRENCH_MISSION_READY mission=%s side=%s kind=%s seed=%d ready_ms=%d world_ms=%s player_ms=%s templates=%s" % [
		mission_id, player_side, mission_kind, seed_value, _ready_ms,
		str(load_stats["stages"].get("world_ms", -1)),
		str(load_stats["stages"].get("player_ms", -1)),
		str(_templates_loaded),
	])
	_start_background_template_load()


func _apply_weather_preset(weather: String) -> void:
	var env_node: WorldEnvironment = world.get("environment_node") as WorldEnvironment
	if env_node == null or env_node.environment == null:
		return
	var env: Environment = env_node.environment
	# Pocket/look-dev overcast grade: muted exposure, sky reflection, warm low
	# sun from the integrated look-dev direction so viewmodel steel stays matte.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 0.48
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.88
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.18
	env.glow_strength = 0.85
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.30
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.12
	env.adjustment_saturation = 0.86
	env.fog_enabled = true
	env.fog_light_color = Color(0.50, 0.54, 0.56)
	env.fog_light_energy = 0.90
	env.fog_sun_scatter = 0.10
	env.fog_sky_affect = 0.28
	env.fog_aerial_perspective = 0.28
	env.fog_height = 1.4
	env.fog_height_density = 0.014
	env.volumetric_fog_enabled = true
	env.volumetric_fog_albedo = Color(0.68, 0.72, 0.74)
	env.volumetric_fog_emission = Color(0.01, 0.013, 0.016)
	env.volumetric_fog_anisotropy = 0.35
	env.volumetric_fog_length = 110.0
	env.volumetric_fog_detail_spread = 1.6
	env.volumetric_fog_ambient_inject = 0.35
	env.volumetric_fog_sky_affect = 0.35
	if weather == "mist":
		env.fog_density = 0.0014
		env.volumetric_fog_density = 0.0022
	elif weather == "mud_rain":
		env.fog_density = 0.0011
		env.volumetric_fog_density = 0.0019
	else:
		env.fog_density = 0.0010
		env.volumetric_fog_density = 0.0017
	var sun: DirectionalLight3D = world.get("sun") as DirectionalLight3D
	if sun != null:
		sun.rotation_degrees = Vector3(-22.0, -78.0, 0.0)
		sun.light_color = Color(1.0, 0.87, 0.75)
		sun.light_energy = 1.38
		sun.shadow_opacity = 0.82
	var fill: DirectionalLight3D = world.get("fill") as DirectionalLight3D
	if fill != null:
		fill.rotation_degrees = Vector3(-58.0, 52.0, 0.0)
		fill.light_color = Color(0.72, 0.80, 0.92)
		fill.light_energy = 0.14

	_apply_phase_atmosphere(state.phase() if state != null else "prep")


func _apply_phase_atmosphere(phase_name: String) -> void:
	if world == null:
		return
	var env_node: WorldEnvironment = world.get("environment_node") as WorldEnvironment
	if env_node == null or env_node.environment == null:
		return
	var env: Environment = env_node.environment
	var fog_mult: float = 1.0
	var vol_mult: float = 1.0
	var exposure: float = 0.88
	var saturation: float = 0.86
	var contrast: float = 1.12
	match phase_name:
		"barrage":
			fog_mult = 1.18
			vol_mult = 1.28
			exposure = 0.84
			saturation = 0.78
			contrast = 1.16
		"assault":
			fog_mult = 1.05
			vol_mult = 1.10
			exposure = 0.86
			saturation = 0.82
			contrast = 1.14
		"consolidate":
			fog_mult = 1.0
			vol_mult = 1.0
			exposure = 0.88
			saturation = 0.86
		"counterattack":
			fog_mult = 1.10
			vol_mult = 1.18
			exposure = 0.84
			saturation = 0.74
			contrast = 1.18
		"relief":
			fog_mult = 0.92
			vol_mult = 0.90
			exposure = 0.90
			saturation = 0.90
			contrast = 1.08
		_:
			fog_mult = 1.0
			vol_mult = 1.0
	var base_fog: float = 0.0010
	var base_vol: float = 0.0017
	var weather_name: String = str(mission_raw.get("weather", "overcast")) if mission_raw is Dictionary else "overcast"
	if weather_name == "mist":
		base_fog = 0.0014
		base_vol = 0.0022
	elif weather_name == "mud_rain":
		base_fog = 0.0011
		base_vol = 0.0019
	env.fog_density = base_fog * fog_mult
	env.volumetric_fog_density = base_vol * vol_mult
	env.tonemap_exposure = exposure
	env.adjustment_saturation = saturation
	env.adjustment_contrast = contrast


func _start_background_template_load() -> void:
	if _background_loading:
		return
	_background_loading = true
	_load_background_templates_async()


func _load_background_templates_async() -> void:
	var folders: Array = [
		str(Rules.FACTION_FOLDER[enemy_side]),
		str(Rules.FACTION_FOLDER[player_side]),
	]
	for folder_v in folders:
		var folder: String = str(folder_v)
		for lod in [1, 0]:
			if not templates.has("char_%s_%d" % [folder, lod]):
				await get_tree().process_frame
				if not is_inside_tree():
					return
				_ensure_template("char_%s_%d" % [folder, lod])
				await get_tree().process_frame
	_background_loading = false


func preload_all_enemy_templates() -> void:
	while _background_loading:
		await get_tree().process_frame
	for side_v in [enemy_side, player_side]:
		var folder: String = str(Rules.FACTION_FOLDER[side_v])
		for lod in [0, 1, 2]:
			_ensure_template("char_%s_%d" % [folder, lod])
	_ensure_template("weapon_smle_no1_mk3")
	_ensure_template("weapon_gewehr_98")


func _setup_ambient_battle() -> void:
	ambient = null
	if player == null or field == null:
		return
	# Ambient friendlies/enemies need both faction LOD2 templates plus the
	# friendly LOD1 silhouette and both world rifles before the layer spawns.
	for side_v in [player_side, enemy_side]:
		var folder: String = str(Rules.FACTION_FOLDER[side_v])
		_ensure_template("char_%s_2" % folder)
	_ensure_template("char_%s_1" % str(Rules.FACTION_FOLDER[player_side]))
	# The opposing garrison raises to LOD1 when near the player (two-hand rifle
	# hold + readable silhouette), so its LOD1 template must be available too.
	_ensure_template("char_%s_1" % str(Rules.FACTION_FOLDER[enemy_side]))
	_ensure_template("weapon_smle_no1_mk3")
	_ensure_template("weapon_gewehr_98")
	var node: Node3D = AMBIENT_SCRIPT.new() as Node3D
	node.name = "AmbientBattle"
	add_child(node)
	var ok: bool = bool(node.call(
		"setup", self, field, player, anchors, sector_raw, seed_value, player_side, enemy_side, ENEMY_SCRIPT
	))
	if not ok:
		node.queue_free()
		return
	ambient = node


func get_ambient_state() -> Dictionary:
	if ambient == null or not is_instance_valid(ambient):
		return {"ok": false}
	return ambient.call("get_state") as Dictionary


func _enemy_visual_weapon() -> String:
	return "smle_no1_mk3" if enemy_side == Rules.SIDE_BRITISH else "gewehr_98"


func _ensure_template(key: String) -> bool:
	if templates.has(key):
		return true
	var path: String = ""
	if key.begins_with("char_"):
		var parts: PackedStringArray = key.split("_")
		if parts.size() >= 3:
			var folder: String = parts[1]
			var lod: String = parts[2]
			path = "%s%s/%s_rifleman_lod%s.glb" % [CHAR_DIR, folder, folder, lod]
	elif key.begins_with("weapon_"):
		var wid: String = key.substr(7)
		path = "%s%s/%s_world.glb" % [WEAPON_DIR, wid, wid]
		if not FileAccess.file_exists(path):
			path = "%s%s/%s_lod1.glb" % [WEAPON_DIR, wid, wid]
	if path == "" or not FileAccess.file_exists(path):
		return false
	var doc: GLTFDocument = GLTFDocument.new()
	var st: GLTFState = GLTFState.new()
	var err: int = doc.append_from_file(ProjectSettings.globalize_path(path), st)
	if err != OK:
		push_error("trench mission template load failed %s err=%d" % [path, err])
		return false
	var scene: Node3D = doc.generate_scene(st) as Node3D
	if scene == null:
		return false
	_tone_template_materials(scene)
	if key.begins_with("char_"):
		var tint_parts: PackedStringArray = key.split("_")
		if tint_parts.size() >= 2:
			_tint_template_materials(scene, String(tint_parts[1]))
	templates[key] = scene
	_templates_loaded.append(key)
	return true


func _tone_template_materials(root: Node) -> void:
	# Tone down character/weapon metal/specular response so GLB viewmodel and
	# enemy actors read as matte overcast steel/cloth like the look-dev bay.
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back() as Node
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D:
			var mi: MeshInstance3D = n as MeshInstance3D
			if mi.mesh == null:
				continue
			for s in range(mi.mesh.get_surface_count()):
				var mat: Material = mi.get_active_material(s)
				if mat is StandardMaterial3D:
					var dup: StandardMaterial3D = (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					if dup.metallic_texture != null:
						dup.metallic = clampf(dup.metallic, 0.0, 0.32)
					dup.metallic_specular = clampf(dup.metallic_specular, 0.0, 0.22)
					dup.roughness = maxf(dup.roughness, 0.86)
					dup.rim_enabled = false
					if dup.metallic_texture != null:
						dup.albedo_color = dup.albedo_color.darkened(0.14)
					mi.mesh.surface_set_material(s, dup)
				elif mat is ORMMaterial3D:
					var dup_o: ORMMaterial3D = (mat as ORMMaterial3D).duplicate() as ORMMaterial3D
					dup_o.metallic = clampf(dup_o.metallic, 0.0, 0.32)
					dup_o.metallic_specular = clampf(dup_o.metallic_specular, 0.0, 0.22)
					dup_o.roughness = maxf(dup_o.roughness, 0.86)
					dup_o.rim_enabled = false
					dup_o.albedo_color = dup_o.albedo_color.darkened(0.14)
					mi.mesh.surface_set_material(s, dup_o)


func _tint_template_materials(root: Node, folder: String) -> void:
	# Bake the faction-wide warm/cool side tint into the shared character
	# template once (instead of duplicating a unique material per actor), so
	# British and German soldiers read as distinct sides without per-enemy
	# material churn or soft glow.
	var tint: Color = Color(1.0, 0.99, 0.95, 1.0)
	var accent: Color = Color(0.96, 0.93, 0.84, 1.0)
	if folder == "german":
		tint = Color(0.93, 0.95, 0.98, 1.0)
		accent = Color(0.86, 0.90, 0.92, 1.0)
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back() as Node
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D:
			var mi: MeshInstance3D = n as MeshInstance3D
			if mi.mesh == null:
				continue
			for s in range(mi.mesh.get_surface_count()):
				var mat: Material = mi.get_active_material(s)
				if mat == null:
					mat = mi.mesh.surface_get_material(s)
				if mat is BaseMaterial3D:
					var dup: BaseMaterial3D = (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
					var c: Color = dup.albedo_color
					dup.albedo_color = Color(c.r * tint.r, c.g * tint.g, c.b * tint.b, c.a)
					dup.roughness = clampf(dup.roughness + (0.02 if accent.b > accent.r else 0.0), 0.0, 1.0)
					mi.mesh.surface_set_material(s, dup)


func _build_anchor_tables() -> void:
	anchors.clear()
	traversal_anchors.clear()
	for a_v in (pocket_meta.get("anchors", []) as Array):
		var a: Dictionary = a_v as Dictionary
		anchors[str(a.get("id", ""))] = a
	for t_v in (pocket_meta.get("traversal_anchors", []) as Array):
		traversal_anchors.append(t_v as Dictionary)
	for gap_v in (pocket_kit.get("wire_gaps", []) as Array):
		var gap: Dictionary = gap_v as Dictionary
		var center: Array = gap.get("center", [0.0, 0.0]) as Array
		_wire_gap_by_belt[str(gap.get("belt", ""))] = {
			"center": Vector2(float(center[0]), float(center[1])),
			"half_width": float(gap.get("clear_half_width_m", 4.0)),
		}


func _build_wire_world() -> void:
	_wire_world.clear()
	for w_v in (sector_raw.get("wire_belts", []) as Array):
		var w: Dictionary = w_v as Dictionary
		var wid: String = str(w["id"])
		var pts: Array = []
		for p_v in (w.get("polyline", []) as Array):
			var p: Array = p_v as Array
			pts.append(Vector2(float(p[0]), float(p[1])))
		var gap: Dictionary = _wire_gap_by_belt.get(wid, {}) as Dictionary
		var fx_point: Vector2 = gap.get("center", Vector2.ZERO) as Vector2
		if gap.is_empty():
			var mid: Vector2 = Vector2.ZERO
			if not pts.is_empty():
				if pts.size() == 1:
					mid = pts[0] as Vector2
				else:
					for pv in pts:
						mid += pv as Vector2
					mid /= float(pts.size())
			fx_point = mid
		_wire_world[wid] = {
			"id": wid,
			"role": str(w.get("role", "")),
			"side": str(w.get("side", "")),
			"gap_kind": str(w.get("gap_kind", "intact")),
			"cut_seconds": float(w.get("cut_seconds", 9.0)),
			"points": pts,
			"gap_center": gap.get("center", Vector2.ZERO) as Vector2,
			"gap_half": float(gap.get("half_width", 4.0)),
			"fx_point": fx_point,
			"has_gap": not gap.is_empty(),
		}


func _build_frame_vectors() -> void:
	var own: Array = state.own_front["pos"] as Array
	var enemy: Array = state.enemy_front["pos"] as Array
	_own_front_rules = Vector2(float(own[0]), float(own[1]))
	_enemy_front_rules = Vector2(float(enemy[0]), float(enemy[1]))
	_attack_dir_rules = (_enemy_front_rules - _own_front_rules).normalized()
	_world_own_front = _rules_to_world_2(_own_front_rules)
	_world_enemy_front = _rules_to_world_2(_enemy_front_rules)
	_world_attack_dir = (_world_enemy_front - _world_own_front).normalized()


func _rules_to_world_2(p: Vector2) -> Vector2:
	return Rules.player_to_world(p.x, p.y, player_side, anchor_side)


func _ground_pos_2(p: Vector2) -> Vector3:
	return Vector3(p.x, field.ground_height(p.x, p.y), p.y)


func _raw_node(role: String, side: String) -> Dictionary:
	for node_v in (sector_raw.get("trench_nodes", []) as Array):
		var node: Dictionary = node_v as Dictionary
		if str(node.get("role", "")) == role and str(node.get("side", "")) == side:
			return node
	return {}


func _raw_node_by_id(node_id: String) -> Dictionary:
	for node_v in (sector_raw.get("trench_nodes", []) as Array):
		var node: Dictionary = node_v as Dictionary
		if str(node.get("id", "")) == node_id:
			return node
	return {}


func _raw_lane(role: String, side: String) -> Dictionary:
	for lane_v in (sector_raw.get("spawn_lanes", []) as Array):
		var lane: Dictionary = lane_v as Dictionary
		if str(lane.get("role", "")) == role and str(lane.get("side", "")) == side:
			return lane
	return {}


func _raw_dugout_by_id(dugout_id: String) -> Dictionary:
	for d_v in (sector_raw.get("dugouts", []) as Array):
		var d: Dictionary = d_v as Dictionary
		if str(d.get("id", "")) == dugout_id:
			return d
	return {}


func _raw_wire_by_id(wire_id: String) -> Dictionary:
	for w_v in (sector_raw.get("wire_belts", []) as Array):
		var w: Dictionary = w_v as Dictionary
		if str(w.get("id", "")) == wire_id:
			return w
	return {}


func _role_label(role: String) -> String:
	return str(ROLE_LABELS.get(role, role.capitalize()))


func _build_objective_cache() -> void:
	_objectives_cache.clear()
	for obj_v in (state.objectives as Array):
		var obj: Dictionary = obj_v as Dictionary
		var kind: String = str(obj["kind"])
		var role: String = str(obj["role"])
		var target_id: String = str(obj["target_id"])
		var entry: Dictionary = {
			"kind": kind,
			"role": role,
			"target_id": target_id,
			"side_selector": str(obj["side_selector"]),
			"label": _objective_label(kind, role),
		}
		var pos_world := Vector2.ZERO
		var radius: float = 4.0
		if kind == "bomb_dugout":
			var dugout: Dictionary = _raw_dugout_by_id(target_id)
			var entry_raw: Array = dugout.get("entry_pos", [0.0, 0.0]) as Array
			pos_world = Vector2(float(entry_raw[0]), float(entry_raw[1]))
			radius = 3.2
			entry["label"] = "Bomb the Dugout"
		else:
			var node: Dictionary = _raw_node_by_id(target_id)
			var raw_pos: Array = node.get("pos", [0.0, 0.0]) as Array
			pos_world = Vector2(float(raw_pos[0]), float(raw_pos[1]))
			radius = float(node.get("radius_m", 4.0))
		if anchors.has(target_id):
			var snapped_obj: Array = (anchors[target_id] as Dictionary).get("pos", [0.0, 0.0, 0.0]) as Array
			pos_world = Vector2(float(snapped_obj[0]), float(snapped_obj[2]))
		entry["pos_world"] = _ground_pos_2(pos_world)
		entry["radius"] = radius
		_objectives_cache.append(entry)


func _objective_label(kind: String, role: String) -> String:
	var name: String = _role_label(role)
	match kind:
		"clear_node":
			return "Clear %s" % name
		"capture_strongpoint":
			return "Take the %s" % name
		"bomb_dugout":
			return "Bomb the %s" % name
		"hold_node":
			return "Hold %s" % name
	return name


func _setup_waypoint_markers() -> void:
	_waypoint_markers.clear()
	for spec in [["ObjectiveBeacon", "primary"], ["HoldBeaconA", "secondary"], ["HoldBeaconB", "secondary"], ["LaneBeacon", "lane"]]:
		var m: Node3D = WaypointScript.new() as Node3D
		m.name = str(spec[0])
		add_child(m)
		m.call("setup", str(spec[1]))
		m.visible = false
		_waypoint_markers.append(m)


func _setup_grenade_pool() -> void:
	_grenade_mesh = SphereMesh.new()
	_grenade_mesh.radius = 0.065
	_grenade_mesh.height = 0.17
	_grenade_mesh.radial_segments = 8
	_grenade_mesh.rings = 4
	_grenade_mat = StandardMaterial3D.new()
	_grenade_mat.albedo_color = Color(0.20, 0.22, 0.19)
	_grenade_mat.roughness = 0.62
	_grenade_mat.metallic = 0.25
	for i in range(8):
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = "Grenade_%d" % i
		mi.mesh = _grenade_mesh
		mi.material_override = _grenade_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		grenade_meshes.append(mi)
		grenades.append({"active": false, "mesh": mi, "pos": Vector3.ZERO, "vel": Vector3.ZERO, "fuse": 0.0, "side": "", "owner": ""})
	# grenade meshes are parented to the mission root, not the enemy root.


func _extraction_world_pos() -> Vector3:
	if state == null:
		return Vector3.ZERO
	var ex: Dictionary = state.extraction_anchor()
	var ep: Array = ex.get("pos", [0.0, 130.0]) as Array
	var p2: Vector2 = Rules.player_to_world(float(ep[0]), float(ep[1]), player_side, anchor_side)
	if anchors.has(str(ex.get("id", ""))):
		var snapped_e: Array = (anchors[str(ex.get("id", ""))] as Dictionary).get("pos", [p2.x, 0.0, p2.y]) as Array
		p2 = Vector2(float(snapped_e[0]), float(snapped_e[2]))
	return _ground_pos_2(p2)


func _rebuild_extraction_anchor() -> void:
	if state == null or field == null:
		return
	_extraction_pos = _extraction_world_pos()
	_extraction_radius_m = float((state.extraction_anchor() as Dictionary).get("radius_m", 9.0))


func _setup_projectile_pool() -> void:
	_projectiles.clear()
	_projectile_cursor = 0
	_projectile_id_next = 1
	projectiles_spawned_total = 0
	for i in range(PROJECTILE_POOL):
		_projectiles.append({
			"active": false, "id": 0, "pos": Vector3.ZERO, "vel": Vector3.ZERO,
			"age": 0.0, "distance": 0.0, "weapon_id": "smle_no1_mk3",
			"kind": "player", "side": "", "shooter_id": 0, "damage": 0.0,
			"is_pistol": false, "whiz": false, "lifetime": 1.5, "range": 760.0,
			"gravity": 9.81, "drag": 0.35,
		})


func get_projectiles() -> Array:
	return _projectiles


func get_extraction_state() -> Dictionary:
	var ppos: Vector3 = player.position if player != null else Vector3.ZERO
	var dist: float = Vector2(ppos.x - _extraction_pos.x, ppos.z - _extraction_pos.z).length()
	return {
		"ready": state != null and bool(state.extraction_ready()),
		"inside": _extraction_inside,
		"distance": dist,
		"radius": _extraction_radius_m,
		"pos": _extraction_pos,
	}


func fire_projectile(
	origin: Vector3, direction: Vector3, weapon_id: String, kind: String,
	side_value: String, params: Dictionary = {}
) -> Dictionary:
	if mission_finished:
		return {}
	var projectile: Dictionary = {}
	for p_v in _projectiles:
		var cand: Dictionary = p_v as Dictionary
		if not bool(cand.get("active", false)):
			projectile = cand
			break
	if projectile.is_empty():
		projectile = _projectiles[_projectile_cursor % _projectiles.size()] as Dictionary
		_projectile_cursor = (_projectile_cursor + 1) % _projectiles.size()
	var profile: Dictionary = Ballistics.weapon_ballistics(weapon_id)
	var speed: float = float(profile["muzzle_velocity_mps"])
	projectile["active"] = true
	projectile["id"] = _projectile_id_next
	_projectile_id_next += 1
	projectile["pos"] = origin
	projectile["vel"] = Ballistics.initial_velocity(direction, speed)
	projectile["age"] = 0.0
	projectile["distance"] = 0.0
	projectile["weapon_id"] = weapon_id
	projectile["kind"] = kind
	projectile["side"] = side_value
	projectile["shooter_id"] = int(params.get("shooter_id", 0))
	projectile["damage"] = float(params.get("damage", 0.0))
	projectile["is_pistol"] = bool(params.get("is_pistol", false))
	projectile["whiz"] = false
	projectile["lifetime"] = float(profile["projectile_lifetime_s"])
	projectile["range"] = float(profile["projectile_range_m"])
	projectile["gravity"] = float(profile["gravity_mps2"])
	projectile["drag"] = float(profile["drag_per_second"])
	projectiles_spawned_total += 1
	return projectile


func _setup_ambient() -> void:
	var rt: Node = _audio_runtime()
	if rt == null or _ambient_set:
		return
	# Soft atmospheric background beds for the trench mission: low-gain trench
	# wind and distant battle rumble run continuously beneath the intermittent
	# distant artillery and battle texture one-shots, giving a softer, more
	# atmospheric background layer. Two low-gain detail emitters (drip + wood
	# creak) add life at long intervals with per-event cooldowns so they never
	# overlap into a glitchy chatter.
	if rt.has_method("set_ambient_profile"):
		rt.set_ambient_profile({
			"ambience.wind_trench": 0.28,
			"ambience.distant_rumble": 0.18,
		}, true)
	if rt.has_method("set_detail_emitters"):
		var own_front_3d: Vector3 = _ground_pos_2(_world_own_front)
		var support_3d: Vector3 = _ground_pos_2(_world_own_front + _world_attack_dir * 16.0)
		rt.set_detail_emitters([
			{"id": "drip_1", "event_id": "detail.drip", "position": own_front_3d, "interval_s": 9.0, "gain_db": -6.0},
			{"id": "creak_1", "event_id": "detail.wood_creak", "position": support_3d, "interval_s": 12.0, "gain_db": -6.0},
		], player.eye_world())
	_detail_emitters = []
	_atmos_seq = 0
	_atmos_artillery_played = 0
	_atmos_battle_played = 0
	_atmos_last_event = ""
	_atmos_artillery_next_s = AudioRules.atmospheric_interval(
		seed_value, 0, 11,
		AudioRules.DISTANT_ARTILLERY_FIRST_DELAY_S[0], AudioRules.DISTANT_ARTILLERY_FIRST_DELAY_S[1]
	)
	_atmos_battle_next_s = AudioRules.atmospheric_interval(
		seed_value, 0, 23,
		AudioRules.DISTANT_BATTLE_FIRST_DELAY_S[0], AudioRules.DISTANT_BATTLE_FIRST_DELAY_S[1]
	)
	_ambient_set = true


func _update_atmosphere(delta: float) -> void:
	if _audio_runtime() == null or delta <= 0.0:
		return
	if mission_elapsed >= _atmos_artillery_next_s:
		_play_distant_artillery()
		_atmos_seq += 1
		_atmos_artillery_next_s = mission_elapsed + AudioRules.atmospheric_interval(
			seed_value, _atmos_seq, 31,
			AudioRules.DISTANT_ARTILLERY_INTERVAL_S[0], AudioRules.DISTANT_ARTILLERY_INTERVAL_S[1]
		)
	if mission_elapsed >= _atmos_battle_next_s:
		_play_distant_battle_texture()
		_atmos_seq += 1
		_atmos_battle_next_s = mission_elapsed + AudioRules.atmospheric_interval(
			seed_value, _atmos_seq, 47,
			AudioRules.DISTANT_BATTLE_INTERVAL_S[0], AudioRules.DISTANT_BATTLE_INTERVAL_S[1]
		)


func _play_distant_artillery() -> void:
	var rt: Node = _audio_runtime()
	if rt == null:
		return
	_sound_seq += 1
	var side_flip: bool = (_atmos_artillery_played % 2) == 0
	var base_world: Vector2 = _world_enemy_front if side_flip else _world_own_front
	var perp: Vector2 = Vector2(-_world_attack_dir.y, _world_attack_dir.x)
	var offset: float = AudioRules.atmospheric_interval(seed_value, _atmos_seq, 41, -76.0, 76.0)
	var depth: float = AudioRules.atmospheric_interval(seed_value, _atmos_seq, 43, 60.0, 190.0)
	var p2: Vector2 = base_world + perp * offset + _world_attack_dir * (-depth if side_flip else depth * 0.55)
	p2.x = clampf(p2.x, Rules.ARENA_MIN_X, Rules.ARENA_MAX_X)
	p2.y = clampf(p2.y, Rules.ARENA_MIN_Z, Rules.ARENA_MAX_Z)
	var pos: Vector3 = _ground_pos_2(p2)
	rt.play_at("artillery.distant.boom", pos, {
		"seed": (seed_value * 41 + _sound_seq * 65537) & 0x7FFFFFFF,
		"gain_db": -4.0 + AudioRules.MISSION_EVENT_TRIM_DB,
	})
	_atmos_artillery_played += 1
	_atmos_last_event = "artillery.distant.boom"


func _play_distant_battle_texture() -> void:
	var rt: Node = _audio_runtime()
	if rt == null:
		return
	_sound_seq += 1
	var picks: Array[String] = [
		"weapon.smle.fire.far", "weapon.gew98.fire.far", "weapon.mg.fire.far",
		"weapon.smle.fire.far", "explosion.grenade.far",
	]
	var pick: String = picks[_atmos_battle_played % picks.size()]
	var base_world: Vector2 = _world_enemy_front if (_atmos_battle_played % 2) == 0 else _world_own_front
	var perp: Vector2 = Vector2(-_world_attack_dir.y, _world_attack_dir.x)
	var offset: float = AudioRules.atmospheric_interval(seed_value, _atmos_seq, 61, -95.0, 95.0)
	var depth: float = AudioRules.atmospheric_interval(seed_value, _atmos_seq, 67, 35.0, 150.0)
	var p2: Vector2 = base_world + perp * offset + _world_attack_dir * depth
	p2.x = clampf(p2.x, Rules.ARENA_MIN_X, Rules.ARENA_MAX_X)
	p2.y = clampf(p2.y, Rules.ARENA_MIN_Z, Rules.ARENA_MAX_Z)
	var pos: Vector3 = _ground_pos_2(p2)
	var extra_gain: float = -7.0 if pick == "explosion.grenade.far" else -5.0
	rt.play_at(pick, pos, {
		"seed": (seed_value * 59 + _sound_seq * 104729) & 0x7FFFFFFF,
		"gain_db": extra_gain + AudioRules.MISSION_EVENT_TRIM_DB,
	})
	_atmos_battle_played += 1
	_atmos_last_event = pick


func _audio_runtime() -> Node:
	if player == null or player.audio_bridge == null:
		return null
	if not bool(player.audio_bridge.initialized):
		return null
	return player.audio_bridge.runtime as Node


func _play_2d(event_id: String, gain_db: float = 0.0) -> Dictionary:
	var rt: Node = _audio_runtime()
	if rt == null:
		return {"played": false, "reason": "audio_unavailable"}
	_sound_seq += 1
	return rt.play_event(event_id, {
		"seed": (seed_value * 17 + _sound_seq * 7919) & 0x7FFFFFFF,
		"gain_db": gain_db + AudioRules.MISSION_EVENT_TRIM_DB,
	})


func _play_3d(event_id: String, pos: Vector3, gain_db: float = 0.0, mechanical: bool = false) -> Dictionary:
	var rt: Node = _audio_runtime()
	if rt == null:
		return {"played": false, "reason": "audio_unavailable"}
	_sound_seq += 1
	var opts: Dictionary = {
		"seed": (seed_value * 23 + _sound_seq * 104729) & 0x7FFFFFFF,
		"gain_db": gain_db + AudioRules.MISSION_EVENT_TRIM_DB,
	}
	if mechanical:
		opts["mechanical"] = true
	return rt.play_at(event_id, pos, opts)


func _enemy_data(enemy_side_value: String, role: String) -> Dictionary:
	var prefix: String = "british_" if enemy_side_value == Rules.SIDE_BRITISH else "german_"
	var key: String = prefix + role
	if enemies_raw.has(key):
		return enemies_raw[key] as Dictionary
	return enemies_raw.get(prefix + "rifleman", {}) as Dictionary


func _active_enemy_count() -> int:
	var count: int = 0
	for rec_v in enemies:
		var rec: Dictionary = rec_v as Dictionary
		if bool(rec.get("alive", false)):
			count += 1
	return count


func _terrain_cover_at(pos: Vector3) -> float:
	if field == null:
		return 0.0
	var y: float = field.ground_height(pos.x, pos.z)
	var max_rise: float = 0.0
	var r: float = 2.6
	for off in [Vector2(r, 0.0), Vector2(-r, 0.0), Vector2(0.0, r), Vector2(0.0, -r)]:
		var h: float = field.ground_height(pos.x + off.x, pos.z + off.y)
		if h - y > max_rise:
			max_rise = h - y
	var terrain_cover: float = clampf(max_rise / 1.5, 0.0, 1.0)
	# Also measure cover from nearby kit colliders (sandbags, crates, barrels, etc.)
	# Sample kit height at the position and at offsets to get a cover contribution
	var kit_cover: float = 0.0
	if kit_colliders != null:
		# Measure kit support height at the position (eye level reference ~1.45m)
		var eye_y: float = pos.y + 1.45
		var kit_top: float = kit_colliders.support_height(pos.x, pos.z, eye_y, 0.22)
		if kit_top > pos.y + 0.1:
			# Kit rises above ground; compute how much it shields eye height
			var kit_rise: float = clampf((kit_top - pos.y) / 1.5, 0.0, 1.0)
			kit_cover = kit_rise
		# Also sample at cardinal offsets to catch nearby tall kit (walls, crates)
		var kit_offs: Array = [Vector2(1.2, 0.0), Vector2(-1.2, 0.0), Vector2(0.0, 1.2), Vector2(0.0, -1.2)]
		var max_kit_off: float = 0.0
		for koff in kit_offs:
			var koff_top: float = kit_colliders.support_height(pos.x + koff.x, pos.z + koff.y, eye_y, 0.22)
			if koff_top > pos.y + 0.1:
				var off_rise: float = clampf((koff_top - pos.y) / 1.8, 0.0, 1.0)
				if off_rise > max_kit_off:
					max_kit_off = off_rise
		kit_cover = maxf(kit_cover, max_kit_off * 0.85)
	# Combine terrain and kit cover, clamped to [0,1]
	# Weight kit cover moderately so terrain remains dominant but kit matters
	return clampf(max(terrain_cover, kit_cover * 0.7), 0.0, 1.0)


func _is_exposed_pos(pos: Vector3) -> bool:
	return _terrain_cover_at(pos) < ENEMY_EXPOSED_COVER_MAX


func _nearest_covered_point(x: float, z: float) -> Vector2:
	for ring in [2.0, 3.0, 4.0, 5.0, 6.0, 8.0, 10.0, 12.0, 14.0, 16.0]:
		for k in range(16):
			var ang: float = float(k) * TAU / 16.0
			var cx: float = clampf(x + cos(ang) * float(ring), Rules.ARENA_MIN_X, Rules.ARENA_MAX_X)
			var cz: float = clampf(z + sin(ang) * float(ring), Rules.ARENA_MIN_Z, Rules.ARENA_MAX_Z)
			if field.slope_deg(cx, cz) > 35.0:
				continue
			var cpos: Vector3 = Vector3(cx, field.ground_height(cx, cz), cz)
			if _terrain_cover_at(cpos) >= 0.50:
				return Vector2(cx, cz)
	return Vector2.INF


func _route_between(start: Vector2, hold: Vector2, p: Vector2) -> bool:
	var axis: Vector2 = hold - start
	var total: float = axis.length()
	if total < 1.0:
		return false
	var dir: Vector2 = axis / total
	var rel: Vector2 = p - start
	var along: float = rel.dot(dir)
	if along < total * 0.10 or along > total * 0.90:
		return false
	var lateral: float = absf(rel.x * dir.y - rel.y * dir.x)
	return lateral <= total * 0.45


func _build_enemy_route(side_value: String, start: Vector3, hold: Vector2) -> Array:
	var out: Array = []
	var start2: Vector2 = Vector2(start.x, start.z)
	if hold.distance_to(start2) > 1.0:
		for role_step in ["support_trench", "front_line"]:
			var pt_xz := Vector2.ZERO
			var found_pt: bool = false
			for a_id in anchors.keys():
				var a: Dictionary = anchors[a_id] as Dictionary
				if str(a.get("side", "")) == side_value and str(a.get("role", "")) == str(role_step):
					var ap: Array = a.get("pos", []) as Array
					if ap.size() >= 3:
						pt_xz = Vector2(float(ap[0]), float(ap[2]))
						found_pt = true
						break
			if found_pt and _route_between(start2, hold, pt_xz):
				if out.is_empty() or (out[out.size() - 1] as Vector2).distance_to(pt_xz) > 1.6:
					out.append(pt_xz)
		var best_lane: Dictionary = {}
		var best_score: float = 1.0e18
		for l_v in (sector_raw.get("crater_lanes", []) as Array):
			var l: Dictionary = l_v as Dictionary
			var f_v: Array = l.get("from", []) as Array
			var t_v: Array = l.get("to", []) as Array
			if f_v.size() < 2 or t_v.size() < 2:
				continue
			var a2: Vector2 = Vector2(float(f_v[0]), float(f_v[1]))
			var b2: Vector2 = Vector2(float(t_v[0]), float(t_v[1]))
			var mid: Vector2 = (start2 + hold) * 0.5
			var score: float = ((a2 + b2) * 0.5).distance_to(mid)
			if score < best_score:
				best_score = score
				best_lane = {"a": a2, "b": b2}
		if not best_lane.is_empty():
			var ca: Vector2 = best_lane["a"] as Vector2
			var cb: Vector2 = best_lane["b"] as Vector2
			if ca.distance_to(start2) > cb.distance_to(start2):
				var tmp: Vector2 = ca
				ca = cb
				cb = tmp
			if _route_between(start2, hold, ca):
				if out.is_empty() or (out[out.size() - 1] as Vector2).distance_to(ca) > 2.0:
					out.append(ca)
			if _route_between(start2, hold, cb):
				if out.is_empty() or (out[out.size() - 1] as Vector2).distance_to(cb) > 2.0:
					out.append(cb)
	out.append(hold)
	return out


func _spawn_enemy(
	side_value: String,
	role: String,
	world_feet: Vector3,
	aim_yaw_deg: float,
	group: String,
	extra: Dictionary = {}
) -> Dictionary:
	if _active_enemy_count() >= Rules.MAX_ACTIVE_ENEMIES:
		return {}
	var ppos: Vector3 = player.position
	var flat: Vector2 = Vector2(world_feet.x - ppos.x, world_feet.z - ppos.z)
	if flat.length() < 2.6 and group != "defender":
		if flat.length() < 0.01:
			flat = Vector2(1.0, 0.0)
		flat = flat.normalized() * 3.2
		world_feet = Vector3(ppos.x + flat.x, 0.0, ppos.z + flat.y)
	world_feet.x = clampf(world_feet.x, Rules.ARENA_MIN_X, Rules.ARENA_MAX_X)
	world_feet.z = clampf(world_feet.z, Rules.ARENA_MIN_Z, Rules.ARENA_MAX_Z)
	world_feet.y = field.ground_height(world_feet.x, world_feet.z)
	if (group == "wave" or group == "probe") and not extra.has("route") \
			and _terrain_cover_at(world_feet) < ENEMY_EXPOSED_COVER_MAX:
		var covered: Vector2 = _nearest_covered_point(world_feet.x, world_feet.z)
		if covered != Vector2.INF:
			world_feet = Vector3(covered.x, field.ground_height(covered.x, covered.y), covered.y)
	var data: Dictionary = _enemy_data(side_value, role)
	if data.is_empty():
		return {}
	var faction_folder: String = str(Rules.FACTION_FOLDER[side_value])
	var visual_weapon: String = "smle_no1_mk3" if side_value == Rules.SIDE_BRITISH else "gewehr_98"
	var dist_to_player: float = world_feet.distance_to(player.position)
	var lod: int = Rules.enemy_lod_for_distance(dist_to_player)
	for attempt in [lod, 2, 1, 0]:
		if templates.has("char_%s_%d" % [faction_folder, int(attempt)]):
			lod = int(attempt)
			break
	_ensure_template("char_%s_%d" % [faction_folder, lod])
	_ensure_template("weapon_%s" % visual_weapon)
	var actor: Node3D = ENEMY_SCRIPT.new() as Node3D
	actor.name = "Enemy_%d" % next_enemy_id
	enemy_root.add_child(actor)
	actor.position = world_feet
	var ok: bool = bool(actor.setup(faction_folder, visual_weapon, library, grip_doc, templates, lod))
	if not ok:
		actor.queue_free()
		return {}
	actor.set_facing_yaw(aim_yaw_deg)
	actor.call("advance_initial", 0.13 * float(next_enemy_id % 7))
	var route: Array = []
	if extra.has("route"):
		for pair_v in (extra["route"] as Array):
			var pair: Array = pair_v as Array
			if pair.size() >= 2:
				route.append(Vector2(float(pair[0]), float(pair[1])))
	elif extra.has("hold_pos"):
		var hp: Array = extra["hold_pos"] as Array
		if hp.size() >= 2:
			route = _build_enemy_route(side_value, world_feet, Vector2(float(hp[0]), float(hp[1])))
	var health: float = Rules.enemy_health(data)
	var rec: Dictionary = {
		"id": next_enemy_id,
		"actor": actor,
		"side": side_value,
		"role": role,
		"archetype_id": ("british_" if side_value == Rules.SIDE_BRITISH else "german_") + role,
		"data": data,
		"health": health,
		"max_health": health,
		"alive": true,
		"group": group,
		"state": str(extra.get("state", "hold" if group == "defender" else "advance")),
		"home": world_feet,
		"home_yaw": aim_yaw_deg,
		"aim_yaw": aim_yaw_deg,
		"target_role": str(extra.get("target_role", "")),
		"target_node": str(extra.get("target_node", "")),
		"lane": str(extra.get("lane", "")),
		"wave_index": int(extra.get("wave_index", -1)),
		"route": route,
		"route_i": int(extra.get("route_i", 0)),
		"alert": false,
		"discovered": false,
		"alert_timer": 0.0,
		"awareness_t": 0.0,
		"aim_t": 0.0,
		"shots_at_target": 0,
		"suppressed_t": 0.0,
		"lost_los_t": 0.0,
		"fire_cd": _rng_ai.randf_range(0.4, 1.6),
		"capture_t": 0.0,
		"move_speed": 0.0,
		"crouch": float(extra.get("crouch", 0.30 if group == "defender" else 0.0)),
		"cover": 1.0,
		"exposed": false,
		"dead_time": 0.0,
		"last_seen": world_feet,
		"hit_flash": 0.0,
		"dist_to_player": dist_to_player,
		"overlay": false,
	}
	next_enemy_id += 1
	enemies.append(rec)
	return rec


func _spawn_initial_defenders() -> void:
	var roster_nodes: Array = []
	for node_v in (sector_raw.get("trench_nodes", []) as Array):
		var node: Dictionary = node_v as Dictionary
		if str(node.get("side", "")) == enemy_side and int(node.get("defenders", 0)) > 0:
			roster_nodes.append(node)
	for node_v in roster_nodes:
		var node: Dictionary = node_v as Dictionary
		var count: int = int(node.get("defenders", 0))
		var roles: Array = Rules.defender_archetype_roster(str(node.get("kind", "")), count)
		var pos_a: Array = node.get("pos", [0.0, 0.0]) as Array
		var center: Vector2 = Vector2(float(pos_a[0]), float(pos_a[1]))
		var anchor_id: String = str(node.get("id", ""))
		if anchors.has(anchor_id):
			var snapped_d: Array = (anchors[anchor_id] as Dictionary).get("pos", [0.0, 0.0, 0.0]) as Array
			center = Vector2(float(snapped_d[0]), float(snapped_d[2]))
		var radius: float = float(node.get("radius_m", 4.0))
		var own_world: Array = state.own_front["pos"] as Array
		var own_world2: Vector2 = _rules_to_world_2(Vector2(float(own_world[0]), float(own_world[1])))
		var node_yaw_rad: float = deg_to_rad(float(node.get("yaw", 0.0)))
		var tangent: Vector2 = Vector2(cos(node_yaw_rad), sin(node_yaw_rad))
		var normal: Vector2 = Vector2(-tangent.y, tangent.x)
		for i in range(roles.size()):
			var role: String = str(roles[i])
			var best: Vector2 = center
			var placed: bool = false
			var order: float = float(i) - float(roles.size() - 1) * 0.5
			for attempt in range(7):
				var along: float = (order + (0.32 * float(attempt - 3) if attempt > 0 else 0.0)) * 1.12
				var lateral: float = (0.26 if i % 2 == 0 else -0.26) * (1.0 if attempt % 2 == 0 else -1.0)
				var cand: Vector2 = center + tangent * along + normal * lateral
				cand.x = clampf(cand.x, Rules.ARENA_MIN_X, Rules.ARENA_MAX_X)
				cand.y = clampf(cand.y, Rules.ARENA_MIN_Z, Rules.ARENA_MAX_Z)
				if field.capsule_standable(cand.x, cand.y) and field.slope_deg(cand.x, cand.y) <= 40.0 \
						and _terrain_cover_at(Vector3(cand.x, field.ground_height(cand.x, cand.y), cand.y)) >= 0.45:
					best = cand
					placed = true
					break
			if not placed:
				for attempt in range(10):
					var ang: float = float(i) * 2.399963 + float(attempt) * 1.13
					var rad: float = 0.55 + 0.22 * float(i % 4) + 0.18 * float(attempt % 2)
					if rad > radius * 0.55:
						rad = radius * 0.45
					var cand2: Vector2 = center + Vector2(cos(ang), sin(ang)) * rad
					if field.capsule_standable(cand2.x, cand2.y) and field.slope_deg(cand2.x, cand2.y) <= 40.0 \
							and _terrain_cover_at(Vector3(cand2.x, field.ground_height(cand2.x, cand2.y), cand2.y)) >= 0.35:
						best = cand2
						placed = true
						break
			if not placed:
				best = center
			var feet: Vector3 = Vector3(best.x, field.ground_height(best.x, best.y), best.y)
			var to_own: Vector2 = own_world2 - best
			var yaw_deg: float = rad_to_deg(atan2(-to_own.x, -to_own.y)) + float((i % 3) - 1) * 6.0
			_spawn_enemy(
				enemy_side, role, feet, yaw_deg, "defender",
				{
					"state": "hold", "target_node": str(node.get("id", "")),
					"crouch": 0.10 + 0.08 * float(i % 4),
				}
			)


func _spawn_wave_from_event(data: Dictionary) -> void:
	var wave_index: int = int(data.get("index", 0))
	var lanes: Array = data.get("lanes", []) as Array
	var size: int = int(data.get("size", lanes.size()))
	var roles: Array = Rules.wave_archetypes(wave_index, size)
	var online: int = 0
	for i in range(mini(lanes.size(), roles.size())):
		var lane_id: String = str(lanes[i])
		var lane: Dictionary = {}
		for lane_v in (sector_raw.get("spawn_lanes", []) as Array):
			var l: Dictionary = lane_v as Dictionary
			if str(l.get("id", "")) == lane_id:
				lane = l
				break
		if lane.is_empty():
			continue
		var lane_pos: Array = lane.get("pos", [0.0, -110.0]) as Array
		var spawn2: Vector2 = Vector2(float(lane_pos[0]), float(lane_pos[1]))
		var target_role: String = ""
		var target_node_id: String = ""
		var target_pos: Vector2 = Vector2.ZERO
		if mission_kind == "defense":
			var defense_roles: Array = ["front_bay_1", "front_traverse", "front_strongpoint"]
			target_role = str(defense_roles[wave_index % defense_roles.size()])
			var tn: Dictionary = _raw_node(target_role, player_side)
			var tnp: Array = tn.get("pos", [0.0, 88.0]) as Array
			target_pos = Vector2(float(tnp[0]), float(tnp[1]))
			target_node_id = str(tn.get("id", ""))
		else:
			var relief: Dictionary = state.relief_anchor()
			var relief_pos: Array = relief.get("pos", [0.0, -96.0]) as Array
			target_pos = _rules_to_world_2(Vector2(float(relief_pos[0]), float(relief_pos[1])))
		# Keep waves within a playable approach distance so they cross NML and
		# engage inside the counterattack window instead of walking 200 m.
		var to_target: Vector2 = target_pos - spawn2
		var dist: float = to_target.length()
		if dist > 96.0:
			spawn2 = target_pos + (spawn2 - target_pos).normalized() * 94.0
		var side_dir: Vector2 = Vector2(-to_target.y, to_target.x).normalized()
		spawn2 += side_dir * (float(i % 5) - 2.0) * 1.25
		spawn2.x = clampf(spawn2.x, Rules.ARENA_MIN_X, Rules.ARENA_MAX_X)
		spawn2.y = clampf(spawn2.y, Rules.ARENA_MIN_Z, Rules.ARENA_MAX_Z)
		var feet: Vector3 = Vector3(spawn2.x, field.ground_height(spawn2.x, spawn2.y), spawn2.y)
		var aim_dir: Vector2 = target_pos - spawn2
		var yaw_deg: float = rad_to_deg(atan2(-aim_dir.x, -aim_dir.y))
		var rec: Dictionary = _spawn_enemy(
			enemy_side, str(roles[i]), feet, yaw_deg, "wave",
			{
				"state": "advance", "lane": lane_id, "wave_index": wave_index,
				"target_role": target_role, "target_node": target_node_id,
				"hold_pos": [target_pos.x, target_pos.y],
			}
		)
		if not rec.is_empty():
			online += 1
	if _wave_meta.has(wave_index):
		(_wave_meta[wave_index] as Dictionary)["spawned"] = online
	else:
		_wave_meta[wave_index] = {"spawned": online, "size": size}


func _spawn_probe_entry(entry: Dictionary) -> void:
	var lane: Dictionary = _raw_lane(str(entry["lane_role"]), enemy_side)
	if lane.is_empty():
		return
	var lane_pos: Array = lane.get("pos", [0.0, -100.0]) as Array
	var spawn2: Vector2 = Vector2(float(lane_pos[0]), float(lane_pos[1]))
	var target_role: String = str(entry["target_role"])
	var target_node: Dictionary = _raw_node(target_role, player_side)
	var target_world: Array = target_node.get("pos", [0.0, 90.0]) as Array
	var target_pos: Vector2 = Vector2(float(target_world[0]), float(target_world[1]))
	var to_target: Vector2 = target_pos - spawn2
	if to_target.length() > 98.0:
		spawn2 = target_pos + (spawn2 - target_pos).normalized() * 96.0
	var side_dir: Vector2 = Vector2(-to_target.y, to_target.x).normalized()
	var size: int = int(entry["size"])
	var roles: Array = Rules.wave_archetypes(int(entry.get("index", _probe_spawned)), size)
	for i in range(size):
		var p2: Vector2 = spawn2 + side_dir * (float(i) - float(size - 1) * 0.5) * 1.4
		p2.x = clampf(p2.x, Rules.ARENA_MIN_X, Rules.ARENA_MAX_X)
		p2.y = clampf(p2.y, Rules.ARENA_MIN_Z, Rules.ARENA_MAX_Z)
		var feet: Vector3 = Vector3(p2.x, field.ground_height(p2.x, p2.y), p2.y)
		var aim_dir: Vector2 = target_pos - p2
		_spawn_enemy(
			enemy_side, str(roles[i]), feet, rad_to_deg(atan2(-aim_dir.x, -aim_dir.y)), "probe",
			{
				"state": "advance", "lane": str(lane.get("id", "")), "target_role": target_role,
				"target_node": str(target_node.get("id", "")),
				"hold_pos": [target_pos.x, target_pos.y],
			}
		)


func _remove_enemies_of_group(group: String, wave_index: int = -1) -> int:
	var removed: int = 0
	var kept: Array = []
	for rec_v in enemies:
		var rec: Dictionary = rec_v as Dictionary
		var matches: bool = str(rec.get("group", "")) == group
		if matches and wave_index >= 0:
			matches = int(rec.get("wave_index", -1)) == wave_index
		if matches and bool(rec.get("alive", false)):
			rec["alive"] = false
			rec["dead_time"] = 99.0
			var actor: Node3D = rec["actor"] as Node3D
			if actor != null and is_instance_valid(actor):
				actor.queue_free()
			removed += 1
		else:
			kept.append(rec)
	enemies = kept
	return removed


func _process(delta: float) -> void:
	if not ready_done or not auto_advance:
		return
	if mission_finished:
		if hud != null:
			hud.advance(delta)
		return
	advance(minf(delta, 0.05))


func set_virtual_input(input: Dictionary) -> void:
	_virtual_input = input.duplicate()


func press_interact() -> void:
	_virtual_interact_edge = true


func advance(dt: float) -> void:
	if not ready_done or mission_finished:
		return
	var delta: float = clampf(dt, 0.0, 0.1)
	mission_elapsed += delta
	var events: Array = state.step(delta)
	_handle_sector_events(events)
	if mission_finished:
		hud.advance(delta)
		return
	# Downed bleed-out timer (solo ends in failure once bleed-out completes;
	# co-op revive hook remains available).
	if player.vitals.downed and not player.vitals.dead:
		var bt: Dictionary = player.vitals.tick(delta)
		if bool(bt.get("bled_out", false)):
			state.fail_mission("bled_out")
			var ev2: Array = state.step(0.0)
			_handle_sector_events(ev2)
			if mission_finished:
				hud.advance(delta)
				return
	_update_phase_logic(delta)
	_player_gunfire_alert_t = maxf(0.0, _player_gunfire_alert_t - delta)
	var input_for_player: Dictionary = _virtual_input if not _virtual_input.is_empty() else {}
	player.step(delta, input_for_player)
	if not _virtual_input.is_empty():
		for key in ["fire", "reload", "grenade", "melee", "jump"]:
			_virtual_input[key] = false
		_virtual_input["look"] = Vector2.ZERO
	_update_melee_window()
	_update_interaction(delta)
	_update_extraction()
	if mission_finished:
		hud.advance(delta)
		return
	_update_barrage(delta)
	_update_atmosphere(delta)
	_update_probe_spawns()
	_update_probe_telegraph()
	_update_enemies(delta)
	_update_projectiles(delta)
	_update_grenades(delta)
	if ambient != null and is_instance_valid(ambient):
		ambient.call("advance", delta, float(state.time), mission_elapsed)
	if fx != null:
		fx.advance(delta)
	var rt: Node = _audio_runtime()
	if rt != null and rt.has_method("update_detail_emitters"):
		rt.update_detail_emitters(player.eye_world(), delta)
	_refresh_hud()
	_update_waypoints(delta)
	hud.advance(delta)


func _update_phase_logic(_delta: float) -> void:
	if state.phase() == "counterattack" and state.ca_state == "done":
		_remove_enemies_of_group("wave")


func _phase_banner(phase_name: String) -> Array:
	if mission_kind == "assault":
		match phase_name:
			"prep":
				return ["ZERO HOUR IN %s" % _format_time(_phase_remaining(state)), "Follow the brass beacon to Fire Bay I and stand to"]
			"barrage":
				return ["ZERO HOUR", "Creeping barrage away — wait for it to lift before going over"]
			"assault":
				return ["OVER THE TOP", "Clear Fire Bay I, then bomb the Dugout in order"]
			"consolidate":
				return ["STRONGPOINT TAKEN", "Dig in — the counterattack is forming"]
			"counterattack":
				return ["COUNTERATTACK", "Hold the strongpoint — repel every wave"]
			"relief":
				return ["WITHDRAW", "The line is handed over — reach the extraction point"]
	else:
		match phase_name:
			"prep":
				return ["STAND TO", "Hold Fire Bay I, the Traverse and the Strongpoint"]
			"assault":
				return ["PROBE ATTACK", "Enemy probes crossing No Man's Land — defend the points"]
			"consolidate":
				return ["STAND TO", "Resupply — the main counterattack is forming"]
			"counterattack":
				return ["COUNTERATTACK", "Hold all three points — repel the waves"]
			"relief":
				return ["RELIEF HANDOVER", "Reach the extraction point at rear staging"]
	return [phase_name.to_upper(), ""]


func _update_extraction() -> void:
	if mission_finished or state == null or player == null:
		return
	var dist: float = Vector2(player.position.x - _extraction_pos.x, player.position.z - _extraction_pos.z).length()
	_extraction_inside = dist <= _extraction_radius_m
	if not state.extraction_ready() or not _extraction_inside or not player.is_alive():
		return
	var res: Dictionary = state.complete_extraction()
	if bool(res.get("ok", false)):
		var evs: Array = state.step(0.0)
		_handle_sector_events(evs)


func _on_phase_entered(phase_name: String, initial: bool) -> void:
	_last_phase = phase_name
	_apply_phase_atmosphere(phase_name)
	var banner: Array = _phase_banner(phase_name)
	var title: String = str(banner[0])
	var sub: String = str(banner[1])
	if initial and not _briefing_done:
		_briefing_done = true
		if not _no_briefing:
			hud.show_briefing(_briefing_title(), _briefing_body(), _controls_text(), 10.5, _briefing_steps())
			hud.show_banner(title, sub, 14.0)
		else:
			hud.show_banner(title, sub, 4.4)
		_play_2d("ui.paper.rustle", -5.0)
		return
	hud.show_banner(title, sub, 3.6)
	_play_2d("ui.field_telephone", -6.0)
	if phase_name == "barrage":
		_play_3d("artillery.distant.boom", _world_own_front_3d(), -4.0)
	if phase_name == "assault" and mission_kind == "defense":
		_probe_index = 0
		_probe_spawned = 0
		_probe_warned_index = 0
		_play_3d("artillery.distant.boom", _world_enemy_front_3d(), -5.0)
	if phase_name == "counterattack":
		_play_2d("ui.metal.click", -5.0)


func _briefing_title() -> String:
	var name: String = str(mission_raw.get("name", mission_id))
	return "%s — %s" % [name.to_upper(), str(SIDE_LABELS.get(player_side, player_side)).to_upper()]


func _briefing_sub() -> String:
	if mission_kind == "assault":
		return "Juniper Trench · September 1916"
	return "Stand-to · Juniper Trench · September 1916"


func _briefing_body() -> String:
	return Guidance.briefing_summary(mission_kind)


func _briefing_steps() -> String:
	return Guidance.briefing_route_text(mission_kind)


func _controls_text() -> String:
	return Guidance.briefing_controls_text()


func _refresh_phase_visuals(initial: bool) -> void:
	if state == null:
		return
	_on_phase_entered(state.phase(), initial)


func _world_own_front_3d() -> Vector3:
	return _ground_pos_2(_world_own_front)


func _world_enemy_front_3d() -> Vector3:
	return _ground_pos_2(_world_enemy_front)


func _handle_sector_events(events: Array) -> void:
	for ev_v in events:
		var ev: Dictionary = ev_v as Dictionary
		var name: String = str(ev.get("name", ""))
		var data: Dictionary = ev.get("data", {}) as Dictionary
		match name:
			"phase_started":
				_refresh_phase_visuals(true)
			"phase_changed":
				var to_phase: String = str(data.get("to", ""))
				_on_phase_entered(to_phase, false)
			"zero_hour":
				hud.show_banner("ZERO HOUR", "Creeping barrage away — follow it in", 3.8)
				_play_2d("ui.field_telephone", -4.0)
			"barrage_lift":
				hud.show_banner("BARRAGE LIFTING", "Over the top", 3.2)
				_play_2d("ui.field_telephone", -4.0)
			"wire_gap_open":
				_interact_hold_consumed = true
				_on_wire_gap_open(str(data.get("wire_id", "")), str(data.get("cause", "")))
			"node_cleared":
				_interact_hold_consumed = true
				var role: String = str(data.get("role", ""))
				var next_lbl: String = _next_assault_objective_label()
				hud.show_banner(
					"%s CLEARED" % _role_label(role).to_upper(),
					"Next: %s" % next_lbl if next_lbl != "" else "Hold the Strongpoint — counterattack forming",
					3.0
				)
				_play_2d("ui.metal.click", -5.0)
				hud.show_hit_marker()
			"node_captured":
				_interact_hold_consumed = true
				var role2: String = str(data.get("role", ""))
				hud.show_banner("%s TAKEN" % _role_label(role2).to_upper(), "Hold it — counterattack forming", 3.4)
				_play_2d("ui.field_telephone", -5.0)
				_refresh_wire_open_states()
			"dugout_charge_planted":
				_interact_hold_consumed = true
				hud.show_banner("CHARGE PLANTED", "Fuse lit — stand clear of the dugout", 2.6)
				_play_2d("ui.metal.click", -4.0)
			"dugout_detonated":
				_interact_hold_consumed = true
				_on_dugout_detonated(str(data.get("dugout_id", "")))
			"counterattack_warning":
				var waves: int = int(data.get("waves", 1))
				hud.show_banner("COUNTERATTACK IMMINENT", "%d waves forming up — stand to all points" % waves, 3.8)
				_play_2d("ui.field_telephone", -3.0)
				_play_red_flare_fx()
			"wave_spawned":
				_spawn_wave_from_event(data)
				var idx: int = int(data.get("index", 0))
				var total_waves: int = _total_waves()
				hud.show_banner("COUNTERATTACK — WAVE %d/%d" % [idx + 1, total_waves], "%d attackers coming across No Man's Land" % int(data.get("size", 0)), 3.2)
				_play_2d("ui.field_telephone", -4.0)
			"wave_repelled":
				var widx: int = int(data.get("index", 0))
				var prev_wave: Dictionary = _wave_meta.get(widx, {}) as Dictionary
				_remove_enemies_of_group("wave", widx)
				_wave_meta[widx] = {
					"spawned": int(prev_wave.get("spawned", int(data.get("size", 0)))),
					"size": int(data.get("size", 0)),
					"repelled": true,
				}
				hud.show_banner("WAVE REPELLED", "Stand by — watch No Man's Land", 3.0)
				_play_2d("ui.metal.click", -5.0)
			"node_lost":
				var node_id: String = str(data.get("node_id", ""))
				hud.show_banner("POSITION LOST", _lost_node_label(node_id).to_upper(), 3.2)
				hud.flash_damage(0.8)
				_play_2d("ui.field_telephone", -2.0)
			"relief_arrived":
				hud.show_banner("RELIEF ARRIVED", "Withdraw to the extraction point at rear staging", 3.6)
				_play_2d("ui.field_telephone", -5.0)
			"mission_ended":
				_finish_mission(str(data.get("outcome", "")), str(data.get("reason", "")))
				return


func _lost_node_label(node_id: String) -> String:
	var node: Dictionary = _raw_node_by_id(node_id)
	return _role_label(str(node.get("role", node_id)))


func _total_waves() -> int:
	for obj_v in (state.mission.get("phase_plan", []) as Array):
		var spec: Dictionary = obj_v as Dictionary
		if str(spec.get("phase", "")) == "counterattack":
			return (spec.get("waves", []) as Array).size()
	return 0


func _refresh_wire_open_states() -> void:
	_refresh_wire_fx_for_open_wires()


func _refresh_wire_fx_for_open_wires() -> void:
	for wid in _wire_world.keys():
		var info: Dictionary = _wire_world[wid] as Dictionary
		var st: String = str(state.wire_states.get(wid, ""))
		info["open_anywhere"] = st == "open"


func _on_wire_gap_open(wire_id: String, cause: String) -> void:
	if _wire_world.has(wire_id):
		(_wire_world[wire_id] as Dictionary)["open_anywhere"] = true
		var gap_center: Vector2 = (_wire_world[wire_id] as Dictionary).get("fx_point", Vector2.ZERO) as Vector2
		var p: Vector3 = _ground_pos_2(gap_center)
		if fx != null:
			fx.spawn_artillery_impact(p)
		_play_3d("explosion.grenade", p, -2.0)
	if cause == "cut":
		hud.show_banner("WIRE CUT", "", 2.2)
	else:
		hud.show_banner("WIRE BREACHED", "", 2.2)


func _on_dugout_detonated(dugout_id: String) -> void:
	var dugout: Dictionary = _raw_dugout_by_id(dugout_id)
	var entry_raw: Array = dugout.get("entry_pos", [0.0, 0.0]) as Array
	var p2: Vector2 = Vector2(float(entry_raw[0]), float(entry_raw[1]))
	var p: Vector3 = _ground_pos_2(p2)
	if fx != null:
		fx.spawn_explosion(p, 1.9)
	_play_3d("explosion.grenade", p, 0.0)
	var next_lbl: String = _next_assault_objective_label()
	hud.show_banner("DUGOUT DESTROYED", "Next: %s" % next_lbl if next_lbl != "" else "Hold the Strongpoint", 3.2)
	# Blast kills opposing defenders in the dugout and can wound a careless player.
	for rec_v in enemies:
		var rec: Dictionary = rec_v as Dictionary
		if not bool(rec.get("alive", false)):
			continue
		var actor: Node3D = rec["actor"] as Node3D
		if actor == null or not is_instance_valid(actor):
			continue
		if actor.position.distance_to(p) <= 6.5:
			_damage_enemy(rec, 200.0, "torso", p)
	if player.position.distance_to(p) <= 5.5 and player.is_alive():
		var falloff: float = 1.0 - player.position.distance_to(p) / 5.5
		_last_damage_source_world = p
		player.take_damage(45.0 * clampf(falloff, 0.0, 1.0), enemy_side)


func _play_red_flare_fx() -> void:
	if fx == null:
		return
	var enemy_rear_rules: Vector2 = _enemy_front_rules + _attack_dir_rules * (-18.0)
	var base_world: Vector2 = _rules_to_world_2(enemy_rear_rules)
	for i in range(2):
		var p: Vector3 = _ground_pos_2(base_world + Vector2(-24.0 + 48.0 * float(i), 0.0)) + Vector3(0.0, 4.5, 0.0)
		fx.spawn_puff(p, Color(0.90, 0.26, 0.20), 0.4, 2.6, 3.2, Vector3(0.0, 1.7, 0.0), 0.55)
		fx.spawn_muzzle(p, 2.0)
	_play_3d("artillery.distant.boom", _ground_pos_2(base_world), -6.0)


func _update_barrage(delta: float) -> void:
	if state.phase() != "barrage" or not state.barrage_active():
		return
	var line_m: float = state.barrage_line_m()
	var center_rules: Vector2 = _own_front_rules + _attack_dir_rules * line_m
	var center_world: Vector2 = _rules_to_world_2(center_rules)
	var perp: Vector2 = Vector2(-_world_attack_dir.y, _world_attack_dir.x)
	_barrage_emit_accum += delta
	var emit_interval: float = 0.20
	while _barrage_emit_accum >= emit_interval:
		_barrage_emit_accum -= emit_interval
		var lateral: float = _rng_vfx.randf_range(-108.0, 108.0)
		var ahead: float = _rng_vfx.randf_range(-2.5, 5.0)
		var p2: Vector2 = center_world + _world_attack_dir * ahead + perp * lateral
		p2.x = clampf(p2.x, Rules.ARENA_MIN_X, Rules.ARENA_MAX_X)
		p2.y = clampf(p2.y, Rules.ARENA_MIN_Z, Rules.ARENA_MAX_Z)
		var pos: Vector3 = Vector3(p2.x, field.ground_height(p2.x, p2.y), p2.y)
		if fx != null:
			fx.spawn_artillery_impact(pos)
		_play_barrage_audio(pos)
		if player != null and is_instance_valid(player):
			var d: float = pos.distance_to(player.position)
			if d < 55.0:
				var intensity: float = clampf(1.0 - d / 55.0, 0.0, 1.0)
				player.landing_dip = minf(player.landing_dip, -0.012 * intensity)
				if hud != null and d < 22.0:
					hud.flash_damage(0.06 * intensity)
	_barrage_audio_accum += delta


func _play_barrage_audio(pos: Vector3) -> void:
	if _barrage_audio_accum < AudioRules.BARRAGE_AUDIO_INTERVAL_S[0]:
		return
	# Randomize the next interval within the configured 2.4-4.2 s window so the
	# barrage does not read as a metronome (glitchy machine-gun cadence).
	_barrage_audio_accum = -_rng_vfx.randf_range(0.0, AudioRules.BARRAGE_AUDIO_INTERVAL_S[1] - AudioRules.BARRAGE_AUDIO_INTERVAL_S[0])
	var rt: Node = _audio_runtime()
	if rt == null:
		return
	_sound_seq += 1
	rt.play_at("artillery.distant.boom", pos, {
		"seed": (seed_value * 41 + _sound_seq * 65537) & 0x7FFFFFFF,
		"gain_db": -8.0 + AudioRules.MISSION_EVENT_TRIM_DB,
	})


func _update_probe_spawns() -> void:
	if mission_kind != "defense" or state.phase() != "assault":
		return
	var schedule: Array = Rules.defense_probe_schedule()
	var elapsed_phase: float = state.phase_elapsed()
	while _probe_index < schedule.size():
		var entry: Dictionary = (schedule[_probe_index] as Dictionary).duplicate()
		if float(entry["time_s"]) > elapsed_phase:
			break
		entry["index"] = _probe_index
		_spawn_probe_entry(entry)
		_probe_index += 1
		_probe_spawned += 1
		var target_label: String = _role_label(str(entry.get("target_role", ""))).to_upper()
		hud.show_banner("ENEMY PROBE", "Infantry moving through No Man's Land on %s" % target_label, 2.8)
		_play_2d("ui.field_telephone", -6.0)


func _update_probe_telegraph() -> void:
	if mission_kind != "defense" or state.phase() != "assault" or mission_finished:
		_probe_warned_index = _probe_index
		return
	var schedule: Array = Rules.defense_probe_schedule()
	var elapsed_phase: float = state.phase_elapsed()
	while _probe_warned_index < schedule.size():
		var entry: Dictionary = schedule[_probe_warned_index] as Dictionary
		var t: float = float(entry.get("time_s", 0.0))
		if t - elapsed_phase > PROBE_TELEGRAPH_LEAD_S:
			break
		if t <= elapsed_phase:
			_probe_warned_index += 1
			continue
		var target_label: String = _role_label(str(entry.get("target_role", ""))).to_upper()
		hud.show_banner("PROBE FORMING", "Enemy infantry massing for %s — stand to" % target_label, 2.6)
		_play_2d("ui.field_telephone", -6.0)
		_probe_warned_index += 1


func _update_interaction(delta: float) -> void:
	if player == null or not player.is_alive() or player.movement.traversal != null:
		hud.show_prompt("")
		_cancel_active_if_released(false)
		return
	var e_held: bool = _debug_interact_hold
	var e_edge: bool = false
	if player.interactive:
		e_held = e_held or Input.is_action_pressed("interact")
		e_edge = Input.is_action_just_pressed("interact")
	if _virtual_interact_edge:
		e_edge = true
		_virtual_interact_edge = false
		e_held = true
	if not e_held:
		_interact_hold_consumed = false
	if _interact_hold_consumed and e_held:
		hud.show_prompt("")
		return
	var ppos: Vector3 = player.position
	var prompt: String = ""
	var handled: bool = false
	var allowed_phase: bool = WW1SectorRules.ACTION_ALLOWED_PHASES.has(state.phase())
	# 1) objectives (prompts appear from just outside the ring, before arrival).
	for entry_v in _objectives_cache:
		var entry: Dictionary = entry_v as Dictionary
		var obj: Dictionary = _objective_for_target(str(entry["target_id"]))
		if obj.is_empty() or state.objective_done(obj):
			continue
		var kind: String = str(entry["kind"])
		if kind == "hold_node":
			continue
		var pos: Vector3 = entry["pos_world"] as Vector3
		var radius: float = float(entry["radius"])
		var dist: float = Vector2(ppos.x - pos.x, ppos.z - pos.z).length()
		if dist > radius + 5.0:
			continue
		handled = true
		var target_id: String = str(entry["target_id"])
		var role_name: String = _role_label(str(entry["role"])).to_upper()
		var label_up: String = str(entry["label"]).to_upper()
		var in_range: bool = dist <= radius + 0.8
		if not allowed_phase:
			if state.phase() == "barrage":
				prompt = "%s — WAIT FOR BARRAGE TO LIFT (%s)" % [label_up, _format_time(_phase_remaining(state))]
			else:
				prompt = "%s — WAIT FOR ZERO HOUR (%s)" % [label_up, _format_time(_phase_remaining(state))]
			break
		var blockers: int = _living_enemies_in_radius(pos, radius + 1.5)
		var active: Variant = state.active
		if active != null:
			var act: Dictionary = active as Dictionary
			if str(act.get("target_id", "")) == target_id:
				var total: float = float(act.get("duration", 0.0))
				var started: float = float(act.get("started_at", 0.0))
				var remain: float = maxf(0.0, started + total - float(state.time))
				var verb: String = "PLANTING CHARGE" if kind == "bomb_dugout" else ("CLEARING & CAPTURING" if kind == "capture_strongpoint" else "CLEARING")
				prompt = "%s %s... %.1fs" % [verb, role_name, remain]
				if not e_held:
					state.cancel_action()
			else:
				prompt = "BUSY"
			break
		if kind == "bomb_dugout" and str(state.dugout_status(target_id)) == "charge_planted":
			var fuse_rem: float = 0.0
			if state.dugout_fuses.has(target_id):
				fuse_rem = maxf(0.0, float(state.dugout_fuses[target_id]) - float(state.time))
			prompt = "CHARGE PLANTED — STAND CLEAR  %.1fs" % fuse_rem
			break
		if blockers > 0:
			prompt = "CLEAR THE DEFENDERS FIRST — %s (%d)" % [label_up, blockers]
			break
		if not in_range:
			if kind == "bomb_dugout":
				prompt = "MOVE TO THE DUGOUT — HOLD F TO PLANT CHARGE"
			elif kind == "capture_strongpoint":
				prompt = "MOVE INTO THE RING — HOLD F TO CAPTURE"
			else:
				prompt = "MOVE INTO THE RING — HOLD F TO CLEAR"
			break
		if kind == "bomb_dugout":
			prompt = "HOLD F — PLANT CHARGE AT DUGOUT"
			if e_held:
				if str(state.active_action_kind()) != "dugout_charge":
					var res_d: Dictionary = state.begin_dugout_charge(target_id)
					if not bool(res_d.get("ok", false)):
						prompt = str(res_d.get("reason", "")).to_upper()
				else:
					var act_d: Dictionary = state.active as Dictionary
					var remain_d: float = maxf(0.0, float(act_d.get("started_at", 0.0)) + float(act_d.get("duration", 0.0)) - float(state.time))
					prompt = "PLANTING CHARGE... %.1fs" % remain_d
			else:
				_cancel_active_if_released(true)
		else:
			var verb2: String = "CLEAR & CAPTURE" if kind == "capture_strongpoint" else "CLEAR"
			prompt = "HOLD F — %s %s" % [verb2, role_name]
			if e_held:
				var res_n: Dictionary = state.begin_node_action(target_id)
				if not bool(res_n.get("ok", false)):
					prompt = str(res_n.get("reason", "")).to_upper()
			else:
				_cancel_active_if_released(true)
		break
	# 2) wire cutting
	if not handled and state.active != null and state.active_action_kind() == "wire_cut":
		var active_wire: Dictionary = state.active as Dictionary
		var awid: String = str(active_wire["target_id"])
		if _wire_world.has(awid):
			var awd: Dictionary = _wire_world[awid] as Dictionary
			if _distance_to_polyline(Vector2(ppos.x, ppos.z), awd["points"] as Array) <= Rules.WIRE_CUT_RANGE_M + 0.8:
				var remain_w: float = maxf(0.0, float(active_wire.get("started_at", 0.0)) + float(active_wire.get("duration", 0.0)) - float(state.time))
				prompt = "CUTTING WIRE... %.1fs" % remain_w
				handled = true
	if not handled and state.active == null:
		# Show pending/intact wire guidance for the closest belt within reach.
		var best_wire_id: String = ""
		var best_wire_dist: float = 1.0e9
		for wid_v in state.wire_states.keys():
			var wid: String = str(wid_v)
			var wst_loop: String = str(state.wire_states[wid])
			if wst_loop != "pending" and wst_loop != "intact":
				continue
			if not _wire_world.has(wid):
				continue
			var wd: Dictionary = _wire_world[wid] as Dictionary
			var dw: float = _distance_to_polyline(Vector2(ppos.x, ppos.z), wd["points"] as Array)
			if dw <= Rules.WIRE_CUT_RANGE_M and dw < best_wire_dist:
				best_wire_dist = dw
				best_wire_id = wid
		if best_wire_id != "":
			handled = true
			var wst: String = str(state.wire_states[best_wire_id])
			if wst == "pending":
				if state.phase() == "barrage":
					prompt = "WIRE BELT BLOCKS THE LINE — WAIT FOR BARRAGE TO LIFT (%s)" % _format_time(_phase_remaining(state))
				elif state.phase() == "prep":
					prompt = "WIRE BELT BLOCKS THE LINE — WAIT FOR ZERO HOUR (%s)" % _format_time(_phase_remaining(state))
				else:
					prompt = "WIRE BELT BLOCKS THE LINE — FOLLOW THE BARRAGE"
			elif wst == "intact":
				if not allowed_phase:
					prompt = "WIRE — WAIT FOR ZERO HOUR (%s)" % _format_time(_phase_remaining(state))
				else:
					prompt = "HOLD F — CUT WIRE"
					if e_held:
						var res_w: Dictionary = state.begin_wire_cut(best_wire_id)
						if not bool(res_w.get("ok", false)):
							prompt = str(res_w.get("reason", "")).to_upper()
					else:
						_cancel_active_if_released(true)
	# 2b) defensive point pressure / stand-to guidance.
	if not handled and not e_held and mission_kind == "defense":
		var threat: Dictionary = _defense_threat_prompt(ppos)
		if not threat.is_empty():
			prompt = str(threat.get("text", ""))
			handled = true
	if not handled and mission_kind == "defense":
		for entry_v in _objectives_cache:
			var entry_d: Dictionary = entry_v as Dictionary
			if str(entry_d["kind"]) != "hold_node":
				continue
			var pos_d: Vector3 = entry_d["pos_world"] as Vector3
			if Vector2(ppos.x - pos_d.x, ppos.z - pos_d.z).length() <= float(entry_d["radius"]) + 1.0:
				if state.node_status(str(entry_d["target_id"])) != "lost":
					prompt = "DEFEND %s — KEEP THE ENEMY OUT OF THE RING" % _role_label(str(entry_d["role"])).to_upper()
				break
	# 3) traversal anchors (ladders and vaults, either side; ladders work both ways)
	if not handled and state.active == null:
		for t_v in traversal_anchors:
			var t: Dictionary = t_v as Dictionary
			var pos_a: Array = t.get("pos", [0.0, 0.0, 0.0]) as Array
			var bp: Vector2 = Vector2(float(pos_a[0]), float(pos_a[2]))
			var kind_t: String = str(t.get("kind", ""))
			var anchor_side: String = str(t.get("side", ""))
			if kind_t == "ladder":
				var outward: Vector2 = Vector2(0.0, -1.0) if anchor_side == Rules.SIDE_BRITISH else Vector2(0.0, 1.0)
				var base_g: float = field.ground_height(bp.x, bp.y)
				var top_xz: Vector2 = Vector2.ZERO
				var top_g: float = 0.0
				for step_out in [1.5, 1.1, 2.0, 2.6, 0.6]:
					var cand: Vector2 = Rules.clamp_to_arena(bp.x + outward.x * float(step_out), bp.y + outward.y * float(step_out))
					var cg: float = field.ground_height(cand.x, cand.y)
					if cg > base_g + 0.35 and field.capsule_standable(cand.x, cand.y) and field.slope_deg(cand.x, cand.y) <= 40.0:
						top_xz = cand
						top_g = cg
						break
				if top_xz == Vector2.ZERO:
					continue
				var near_base: bool = Vector2(ppos.x, ppos.z).distance_to(bp) <= 1.7 and absf(ppos.y - base_g) <= 0.75
				var near_top: bool = Vector2(ppos.x, ppos.z).distance_to(top_xz) <= 1.7 and absf(ppos.y - top_g) <= 0.85
				if not near_base and not near_top:
					continue
				var going_up: bool = near_base and (not near_top or absf(ppos.y - base_g) <= absf(ppos.y - top_g))
				handled = true
				prompt = "E — %s" % ("CLIMB LADDER" if going_up else "DESCEND LADDER")
				if e_edge or e_held:
					var dest: Vector2 = top_xz if going_up else bp
					dest = Rules.clamp_to_arena(dest.x, dest.y)
					var target_feet: Vector3 = Vector3(dest.x, field.ground_height(dest.x, dest.y), dest.y)
					var top_hint: Variant = t.get("top", pos_a)
					var params: Dictionary = {
						"height_m": float(t.get("height_m", 1.0)),
						"clearance_m": float(t.get("clearance_m", 1.0)),
						"gap_m": float(t.get("gap_m", 0.0)),
						"floor_angle_deg": float(t.get("floor_angle_deg", 0.0)),
						"has_ladder": true,
						"ladder_base": [float(pos_a[0]), float(pos_a[1]), float(pos_a[2])],
						"ladder_top": top_hint,
					}
					var tr: Dictionary = player.request_traversal("ladder", params, target_feet)
					if bool(tr.get("ok", false)):
						_play_2d("gear.rattle.sprint", -6.0)
					else:
						prompt = str(tr.get("reason", "")).to_upper()
				break
			if kind_t == "vault":
				var base_v: float = field.ground_height(bp.x, bp.y)
				if Vector2(ppos.x, ppos.z).distance_to(bp) > 1.7 or absf(ppos.y - base_v) > 0.75:
					continue
				handled = true
				prompt = "E — VAULT"
				if e_edge or e_held:
					var land_a: Array = t.get("land_pos", [pos_a[0], pos_a[1], pos_a[2]]) as Array
					var dest_v: Vector2 = Rules.clamp_to_arena(float(land_a[0]), float(land_a[2]))
					var target_feet_v: Vector3 = Vector3(dest_v.x, field.ground_height(dest_v.x, dest_v.y), dest_v.y)
					var params_v: Dictionary = {
						"height_m": float(t.get("height_m", 1.0)),
						"clearance_m": float(t.get("clearance_m", 1.0)),
						"gap_m": float(t.get("gap_m", 0.0)),
						"floor_angle_deg": float(t.get("floor_angle_deg", 0.0)),
						"has_ladder": false,
					}
					var trv: Dictionary = player.request_traversal("vault", params_v, target_feet_v)
					if bool(trv.get("ok", false)):
						_play_2d("gear.rattle.sprint", -6.0)
					else:
						prompt = str(trv.get("reason", "")).to_upper()
				break
	# active hold action cancel when released / moved away
	if state.active != null:
		var kind_a: String = state.active_action_kind()
		if kind_a in ["node_action", "wire_cut", "dugout_charge"] and not e_held:
			state.cancel_action()
		elif kind_a == "node_action":
			var tgt: String = str((state.active as Dictionary)["target_id"])
			for entry_v in _objectives_cache:
				var entry2: Dictionary = entry_v as Dictionary
				if str(entry2["target_id"]) == tgt:
					var pos2: Vector3 = entry2["pos_world"] as Vector3
					if Vector2(ppos.x - pos2.x, ppos.z - pos2.z).length() > float(entry2["radius"]) + 2.5:
						state.cancel_action()
					break
		elif kind_a == "wire_cut":
			var wid2: String = str((state.active as Dictionary)["target_id"])
			if _wire_world.has(wid2):
				var wd2: Dictionary = _wire_world[wid2] as Dictionary
				if _distance_to_polyline(Vector2(ppos.x, ppos.z), wd2["points"] as Array) > Rules.WIRE_CUT_RANGE_M + 1.4:
					state.cancel_action()
	if prompt == "" and str(player.hd_state().get("prompt_block", "")) != "":
		prompt = str(player.hd_state().get("prompt_block", ""))
	hud.show_prompt(prompt)


func _cancel_active_if_released(clear_only: bool) -> void:
	if state.active == null:
		return
	var kind: String = state.active_action_kind()
	if kind in ["node_action", "wire_cut", "dugout_charge"] and (not clear_only or true):
		state.cancel_action()


func _objective_for_target(target_id: String) -> Dictionary:
	for obj_v in (state.objectives as Array):
		var obj: Dictionary = obj_v as Dictionary
		if str(obj.get("target_id", "")) == target_id:
			return obj
	return {}


func _living_enemies_in_radius(pos: Vector3, radius: float) -> int:
	var count: int = 0
	for rec_v in enemies:
		var rec: Dictionary = rec_v as Dictionary
		if not bool(rec.get("alive", false)):
			continue
		var actor: Node3D = rec["actor"] as Node3D
		if actor == null or not is_instance_valid(actor):
			continue
		if Vector2(actor.position.x - pos.x, actor.position.z - pos.z).length() <= radius:
			count += 1
	return count


func _distance_to_polyline(p: Vector2, pts: Array) -> float:
	var best: float = 1.0e9
	for i in range(pts.size() - 1):
		var a: Vector2 = pts[i] as Vector2
		var b: Vector2 = pts[i + 1] as Vector2
		best = minf(best, _distance_to_segment(p, a, b))
	return best


func _distance_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var len2: float = ab.length_squared()
	if len2 <= 0.000001:
		return p.distance_to(a)
	var t: float = clampf((p - a).dot(ab) / len2, 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _segments_intersect(p1: Vector2, p2: Vector2, q1: Vector2, q2: Vector2) -> Variant:
	var r: Vector2 = p2 - p1
	var s: Vector2 = q2 - q1
	var denom: float = r.x * s.y - r.y * s.x
	if absf(denom) < 1e-9:
		return null
	var t: float = ((q1.x - p1.x) * s.y - (q1.y - p1.y) * s.x) / denom
	var u: float = ((q1.x - p1.x) * r.y - (q1.y - p1.y) * r.x) / denom
	if t >= 0.0 and t <= 1.0 and u >= 0.0 and u <= 1.0:
		return {"t": t, "u": u, "point": p1 + r * t}
	return null


func _can_player_move(old_x: float, old_z: float, new_x: float, new_z: float) -> bool:
	if _wire_world.is_empty():
		return true
	var a: Vector2 = Vector2(old_x, old_z)
	var b: Vector2 = Vector2(new_x, new_z)
	for wid_v in _wire_world.keys():
		var wid: String = str(wid_v)
		var wd: Dictionary = _wire_world[wid] as Dictionary
		var pts: Array = wd["points"] as Array
		for i in range(pts.size() - 1):
			var hit: Variant = _segments_intersect(a, b, pts[i] as Vector2, pts[i + 1] as Vector2)
			if hit == null:
				continue
			var st: String = str(state.wire_states.get(wid, ""))
			if st == "open":
				break
			if st == "pending" or st == "intact":
				return false
			var point: Vector2 = (hit as Dictionary)["point"] as Vector2
			var gap_center: Vector2 = wd.get("gap_center", Vector2.ZERO) as Vector2
			if point.distance_to(gap_center) <= float(wd.get("gap_half", 4.0)) + 0.35:
				break
			return false
	return true


func _enemy_can_move_through_wire(from_xz: Vector2, to_xz: Vector2) -> bool:
	## Check if an enemy can move between two points without crossing intact wire.
	## Mirrors _can_player_move but tuned for enemy capsule radius.
	if _wire_world.is_empty():
		return true
	for wid_v in _wire_world.keys():
		var wid: String = str(wid_v)
		var wd: Dictionary = _wire_world[wid] as Dictionary
		var pts: Array = wd["points"] as Array
		for i in range(pts.size() - 1):
			var hit: Variant = _segments_intersect(from_xz, to_xz, pts[i] as Vector2, pts[i + 1] as Vector2)
			if hit == null:
				continue
			var st: String = str(state.wire_states.get(wid, ""))
			if st == "open":
				break
			if st == "pending" or st == "intact":
				return false
			var point: Vector2 = (hit as Dictionary)["point"] as Vector2
			var gap_center: Vector2 = wd.get("gap_center", Vector2.ZERO) as Vector2
			if point.distance_to(gap_center) <= float(wd.get("gap_half", 4.0)) + 0.5:
				break
			return false
	return true


func _refresh_wire_open_states_from_state() -> void:
	for wid_v in _wire_world.keys():
		var wid: String = str(wid_v)
		var wd: Dictionary = _wire_world[wid] as Dictionary
		var st: String = str(state.wire_states.get(wid, ""))
		wd["open_anywhere"] = st == "open"


func _on_player_shot_fired(muzzle_world: Vector3, aim_dir: Vector3, snap: Dictionary) -> void:
	if mission_finished:
		return
	_player_gunfire_alert_t = 0.7
	var prof: Dictionary = Rules.weapon_profile(player.weapon_id)
	var moving: bool = player.last_moved_distance > 0.0005
	var spread: float = CombatBallistics.spread_degrees(
		float(prof["spread_hip"]),
		float(prof["spread_ads"]),
		float(prof["spread_move"]),
		float(snap.get("aim_blend", 0.0)),
		moving,
		str(player.movement.stance) == "crouch",
		maxf(0.0, player.bloom - 0.55)
	)
	var shot_dir: Vector3 = Ballistics.disperse_direction(aim_dir, spread, _rng_combat.randf(), _rng_combat.randf())
	if fx != null:
		fx.spawn_gun_smoke(muzzle_world, shot_dir, 1.0)
	# Real flying projectile: damage/impact resolves later when the swept
	# projectile segment actually reaches a character or world collider.
	fire_projectile(muzzle_world, shot_dir, player.weapon_id, "player", player_side, {"shooter_id": 0})
	_alert_enemies_near(muzzle_world, 42.0, 6.0)


func _sweep_terrain_t(start: Vector3, end: Vector3) -> float:
	var seg: Vector3 = end - start
	var length: float = seg.length()
	if length <= 0.000001:
		return -1.0
	# Terrain is bounded by WW1TerrainField.MAX_H; high shots skip all sampling.
	if minf(start.y, end.y) > WW1TerrainField.MAX_H + 0.05:
		return -1.0
	var g0: float = field.ground_height(start.x, start.z)
	if start.y <= g0 + 0.03:
		return 0.0
	var steps: int = maxi(1, int(ceil(length / PROJECTILE_TERRAIN_SAMPLE_M)))
	var prev_t: float = 0.0
	for i in range(1, steps + 1):
		var t: float = float(i) / float(steps)
		var p: Vector3 = start + seg * t
		if p.y <= field.ground_height(p.x, p.z) + 0.03:
			var lo: float = prev_t
			var hi: float = t
			for _j in range(8):
				var mid: float = 0.5 * (lo + hi)
				var mp: Vector3 = start + seg * mid
				if mp.y <= field.ground_height(mp.x, mp.z) + 0.03:
					hi = mid
				else:
					lo = mid
			return hi
		prev_t = t
	return -1.0


func _sweep_projectile_segment(proj: Dictionary, start: Vector3, end: Vector3) -> Dictionary:
	var best_t: float = 2.0
	var hit_kind: String = ""
	var hit_rec: Dictionary = {}
	var hit_data: Dictionary = {}
	var hit_garrison_id: int = -1
	var seg_len: float = start.distance_to(end)
	if seg_len <= 0.00001:
		return {"t": 2.0, "kind": "", "rec": {}, "hit": {}, "garrison_id": -1}
	var terrain_t: float = _sweep_terrain_t(start, end)
	if terrain_t >= 0.0 and terrain_t < best_t:
		best_t = terrain_t
		hit_kind = "terrain"
	if kit_colliders != null:
		var kit_t: float = kit_colliders.segment_blocked_t(start, end, 0.015)
		if kit_t >= 0.0 and kit_t < best_t:
			best_t = kit_t
			hit_kind = "kit"
	var pkind: String = str(proj.get("kind", "player"))
	var pside: String = str(proj.get("side", ""))
	if pkind == "player":
		var seg_min: Vector3 = start.min(end)
		var seg_max: Vector3 = start.max(end)
		for rec_v in enemies:
			var rec: Dictionary = rec_v as Dictionary
			if not bool(rec.get("alive", false)):
				continue
			if str(rec.get("side", "")) == pside:
				continue
			var actor: Node3D = rec.get("actor", null) as Node3D
			if actor == null or not is_instance_valid(actor):
				continue
			# Cheap broad-phase reject: enemy stands at actor.position with body
			# span ~0..1.75 m and ~0.5 m radius.
			var ap: Vector3 = actor.position
			if ap.x < seg_min.x - 1.0 or ap.x > seg_max.x + 1.0 \
					or ap.z < seg_min.z - 1.0 or ap.z > seg_max.z + 1.0 \
					or ap.y > seg_max.y + 0.2 or ap.y + 1.75 < seg_min.y:
				continue
			var hit: Dictionary = CombatBallistics.locate_hit_segment(
				start, end, actor.call("hit_origin"), float(actor.get("aim_yaw_deg")), true
			)
			if hit.is_empty():
				continue
			var hd: float = float(hit.get("distance", seg_len))
			var t: float = clampf(hd / seg_len, 0.0, 1.0)
			if t < best_t:
				best_t = t
				hit_kind = "enemy"
				hit_rec = rec
				hit_data = hit
				hit_garrison_id = -1
		if ambient != null and is_instance_valid(ambient):
			for target_v in (ambient.call("get_hittable_garrison") as Array):
				var target: Dictionary = target_v as Dictionary
				var g_actor: Node3D = target.get("actor", null) as Node3D
				if g_actor == null or not is_instance_valid(g_actor):
					continue
				var g_hit: Dictionary = CombatBallistics.locate_hit_segment(
					start, end, g_actor.call("hit_origin"), float(g_actor.get("aim_yaw_deg")), true
				)
				if g_hit.is_empty():
					continue
				var gd: float = float(g_hit.get("distance", seg_len))
				var gt: float = clampf(gd / seg_len, 0.0, 1.0)
				if gt < best_t:
					best_t = gt
					hit_kind = "garrison"
					hit_rec = {}
					hit_data = g_hit
					hit_garrison_id = int(target.get("id", -1))
	elif pkind == "enemy":
		if player != null and player.is_alive() and pside != player_side:
			var feet: Vector3 = player.position
			var eye_h: float = maxf(0.5, player.eye_world().y - feet.y)
			# Friendly fire stays disabled: only opposing-side projectiles test
			# the player capsule.
			var cap_a: Vector3 = feet + Vector3(0.0, 0.12, 0.0)
			var cap_b: Vector3 = feet + Vector3(0.0, eye_h, 0.0)
			var pt: float = Ballistics.segment_capsule_t(
				start, end, cap_a, cap_b, PLAYER_HIT_CAPSULE_RADIUS_M
			)
			if pt >= 0.0 and pt < best_t:
				best_t = pt
				hit_kind = "player"
				hit_data = {"point": start.lerp(end, pt), "zone": "torso"}
	return {"t": best_t, "kind": hit_kind, "rec": hit_rec, "hit": hit_data, "garrison_id": hit_garrison_id}


func _resolve_projectile_impact(proj: Dictionary, hit: Dictionary, hit_pos: Vector3, travelled: float) -> void:
	var hk: String = str(hit.get("kind", ""))
	var kind_label: String = ("player" if hk == "enemy" else ("enemy" if hk == "player" else "world"))
	if hk == "garrison":
		var gid: int = int(hit.get("garrison_id", -1))
		var g_hit_data: Dictionary = hit.get("hit", {}) as Dictionary
		var g_zone: String = str(g_hit_data.get("zone", "torso"))
		var g_damage: float = float(Rules.player_hit_damage(
			str(proj.get("weapon_id", "smle_no1_mk3")), g_zone, travelled, _rng_combat.randf()
		))
		shots_hit += 1
		if hud != null:
			hud.show_hit_marker()
		if fx != null:
			fx.spawn_impact(hit_pos, "stone" if g_zone == "head" else "mud")
		_play_3d("impact.mud", hit_pos, -6.0)
		if ambient != null and is_instance_valid(ambient) and gid >= 0:
			var g_res: Dictionary = ambient.call("apply_garrison_hit", gid, g_damage, g_zone, hit_pos) as Dictionary
			if bool(g_res.get("killed", false)):
				garrison_kills += 1
				if hud != null:
					hud.show_kill_marker()
		_alert_enemies_near(hit_pos, 18.0, 12.0)
		_suppress_enemies_near(hit_pos, ENEMY_SUPPRESSION_RADIUS_M, 1.6)
		if ambient != null and is_instance_valid(ambient):
			ambient.call("suppress_near", hit_pos, GARRISON_SUPPRESSION_RADIUS_M, GARRISON_SUPPRESSION_TIME_S)
		return
	if hk == "enemy":
		var rec: Dictionary = hit.get("rec", {}) as Dictionary
		if rec.is_empty() or not bool(rec.get("alive", false)):
			return
		var hit_data: Dictionary = hit.get("hit", {}) as Dictionary
		var zone: String = str(hit_data.get("zone", "torso"))
		var damage: float = float(Rules.player_hit_damage(
			str(proj.get("weapon_id", "smle_no1_mk3")), zone, travelled, _rng_combat.randf()
		))
		var target_actor: Node3D = rec.get("actor", null) as Node3D
		if target_actor != null and is_instance_valid(target_actor):
			if _terrain_cover_at(target_actor.position) < ENEMY_EXPOSED_COVER_MAX:
				damage *= ENEMY_EXPOSED_TOP_DAMAGE_MULT
		shots_hit += 1
		if hud != null:
			hud.show_hit_marker()
		if fx != null:
			fx.spawn_impact(hit_pos, "stone" if zone == "head" else "mud")
		_play_3d("impact.mud", hit_pos, -6.0)
		_damage_enemy(rec, damage, zone, hit_pos)
		_alert_enemies_near(hit_pos, 18.0, 12.0)
		_suppress_enemies_near(hit_pos, ENEMY_SUPPRESSION_RADIUS_M, ENEMY_SUPPRESSION_TIME_S)
		if ambient != null and is_instance_valid(ambient):
			ambient.call("suppress_near", hit_pos, GARRISON_SUPPRESSION_RADIUS_M, GARRISON_SUPPRESSION_TIME_S)
	elif hk == "player":
		var dmg: float = float(proj.get("damage", 0.0))
		if player != null and player.is_alive() and dmg > 0.0:
			var now_t: float = float(state.time) if state != null else mission_elapsed
			if absf(now_t - _incoming_hit_time) <= 1.0e-6:
				_incoming_same_time_damage += dmg
			else:
				_incoming_hit_time = now_t
				_incoming_same_time_damage = dmg
			if float(player.vitals.health) >= 1.0:
				var prior_dmg: float = _incoming_same_time_damage - dmg
				var room: float = maxf(0.0, float(player.vitals.health) - 1.0 - prior_dmg)
				dmg = minf(dmg, room)
			if dmg > 0.0:
				var src: Vector3 = hit_pos
				var pvel: Vector3 = proj.get("vel", Vector3.ZERO) as Vector3
				if pvel.length_squared() > 0.001:
					src = hit_pos - pvel.normalized() * 2.0
				_last_damage_source_world = src
				player.take_damage(dmg, str(proj.get("side", "")))
		if fx != null:
			fx.spawn_impact(hit_pos, "mud")
		_play_3d("impact.mud", hit_pos, -7.0)
	else:
		if fx != null:
			fx.spawn_impact(hit_pos, "stone" if hk == "kit" else _surface_at_world(hit_pos))
		_play_3d("impact.mud", hit_pos, -9.0)
		if str(proj.get("kind", "")) == "player":
			_alert_enemies_near(hit_pos, 28.0, 5.0)
			_suppress_enemies_near(hit_pos, ENEMY_SUPPRESSION_RADIUS_M, 1.4)
			if ambient != null and is_instance_valid(ambient):
				ambient.call("suppress_near", hit_pos, GARRISON_SUPPRESSION_RADIUS_M, 1.4)
	if str(proj.get("kind", "")) == "player":
		proj["last_impact"] = kind_label


func _update_projectiles(delta: float) -> void:
	if _projectiles.is_empty():
		return
	for p_v in _projectiles:
		var proj: Dictionary = p_v as Dictionary
		if not bool(proj.get("active", false)):
			continue
		var age: float = float(proj.get("age", 0.0))
		var lifetime: float = float(proj.get("lifetime", 1.5))
		var dt: float = minf(delta, maxf(0.0, lifetime - age))
		if dt <= 0.0:
			proj["active"] = false
			continue
		var pos: Vector3 = proj["pos"] as Vector3
		var vel: Vector3 = proj["vel"] as Vector3
		var dist: float = float(proj.get("distance", 0.0))
		var max_range: float = float(proj.get("range", 760.0))
		var gravity: float = float(proj.get("gravity", 9.81))
		var drag: float = float(proj.get("drag", 0.35))
		# Fixed substeps: inline closed-form linear-drag + gravity integration
		# (same math as WW1BallisticsRules.advance_motion) to avoid per-substep
		# dictionary allocation in the hot pooled projectile loop.
		var n_sub: int = Ballistics.substep_count(vel, dt)
		var sub_dt: float = dt / float(maxi(1, n_sub))
		var decay: float = 1.0
		var factor: float = sub_dt
		var pos_factor: float = 0.5 * sub_dt * sub_dt
		if drag > Ballistics.PROJECTILE_EPSILON:
			decay = exp(-drag * sub_dt)
			factor = (1.0 - decay) / drag
			pos_factor = (sub_dt - factor) / drag
		var down_accel: Vector3 = Vector3(0.0, -gravity, 0.0)
		var alive: bool = true
		var age_adv: float = 0.0
		for _sub_i in range(n_sub):
			if not alive:
				break
			var start: Vector3 = pos
			var end: Vector3 = pos + vel * factor + down_accel * pos_factor
			var new_vel: Vector3 = vel * decay + down_accel * factor
			var seg_len: float = start.distance_to(end)
			var clipped: bool = false
			var remaining: float = max_range - dist
			if remaining <= 0.0001:
				alive = false
				break
			if seg_len >= remaining:
				var frac: float = remaining / maxf(seg_len, 0.00001)
				end = start.lerp(end, frac)
				seg_len *= frac
				clipped = true
			# High-air early-out: terrain max is bounded (WW1TerrainField.MAX_H)
			# and all characters/kit sit well below 30 m.
			if end.y > 30.0 and start.y > 30.0:
				pos = end
				vel = new_vel
				dist += seg_len
				age_adv += sub_dt
				if clipped:
					alive = false
					break
				continue
			var hit: Dictionary = _sweep_projectile_segment(proj, start, end)
			var ht: float = float(hit.get("t", 2.0))
			if ht <= 1.0 and str(hit.get("kind", "")) != "":
				var hpos: Vector3 = start.lerp(end, clampf(ht, 0.0, 1.0))
				age_adv += sub_dt * ht
				_resolve_projectile_impact(proj, hit, hpos, dist + seg_len * ht)
				pos = hpos
				alive = false
				break
			pos = end
			vel = new_vel
			dist += seg_len
			age_adv += sub_dt
			if clipped:
				alive = false
				break
		proj["pos"] = pos
		proj["vel"] = vel
		proj["distance"] = dist
		proj["age"] = age + age_adv
		if alive:
			if float(proj["age"]) >= lifetime - 1e-5 or dist >= max_range - 1e-4 or pos.y < -20.0:
				proj["active"] = false
			elif str(proj.get("kind", "")) == "enemy" and not bool(proj.get("whiz", false)) and player != null:
				var eye: Vector3 = player.eye_world()
				if pos.distance_to(eye) <= 5.0:
					proj["whiz"] = true
					var rt: Node = _audio_runtime()
					if rt != null and rt.has_method("play_whiz_crack"):
						_sound_seq += 1
						rt.play_whiz_crack(pos - vel * 0.02, vel, eye, {
							"seed": (seed_value * 53 + _sound_seq * 31337) & 0x7FFFFFFF,
							"gain_db": AudioRules.MISSION_EVENT_TRIM_DB - 1.0,
						})
		else:
			proj["active"] = false
	if fx != null:
		var cam_pos: Vector3 = player.eye_world() if player != null else Vector3.ZERO
		fx.update_projectile_trails(_projectiles, cam_pos, PROJECTILE_TRAIL_MAX_DISTANCE_M)


func _surface_at_world(p: Vector3) -> String:
	if field.ground_source(p.x, p.z) == "strip":
		return "wood"
	return "mud"


func get_combat_target_state() -> Dictionary:
	if player == null or not is_instance_valid(player):
		return {"alive": false}
	var exposed: bool = _is_exposed_pos(player.position)
	return {
		"alive": bool(player.call("is_alive")),
		"position": player.position,
		"eye": player.eye_world(),
		"exposed": exposed,
		"crouched": str(player.movement.stance) == "crouch",
		"moving": player.last_moved_distance > 0.0005,
		"sprinting": bool(player.movement.sprinting),
		"noisy": _player_gunfire_alert_t > 0.0,
		"lean_amount": float(player.get("lean_amount")),
		"is_leaning": bool(player.call("is_leaning")) if player.has_method("is_leaning") else false,
		"health": float(player.vitals.health),
	}


func _alert_enemies_near(pos: Vector3, radius: float, alert_seconds: float) -> void:
	for rec_v in enemies:
		var rec: Dictionary = rec_v as Dictionary
		if not bool(rec.get("alive", false)):
			continue
		var actor: Node3D = rec["actor"] as Node3D
		if actor == null or not is_instance_valid(actor):
			continue
		if Vector2(actor.position.x - pos.x, actor.position.z - pos.z).length() <= radius:
			rec["alert"] = true
			rec["alert_timer"] = maxf(float(rec.get("alert_timer", 0.0)), alert_seconds)
			rec["awareness_t"] = maxf(float(rec.get("awareness_t", 0.0)), 0.35)
			rec["last_seen"] = player.position


func _suppress_enemies_near(pos: Vector3, radius: float, seconds: float) -> void:
	for rec_v in enemies:
		var rec: Dictionary = rec_v as Dictionary
		if not bool(rec.get("alive", false)):
			continue
		var actor: Node3D = rec["actor"] as Node3D
		if actor == null or not is_instance_valid(actor):
			continue
		if Vector2(actor.position.x - pos.x, actor.position.z - pos.z).length() <= radius:
			rec["suppressed_t"] = maxf(float(rec.get("suppressed_t", 0.0)), seconds)
			rec["aim_t"] = maxf(0.0, float(rec.get("aim_t", 0.0)) * 0.25)
			rec["fire_cd"] = maxf(float(rec.get("fire_cd", 0.0)), 0.35)


func _damage_enemy(rec: Dictionary, damage: float, zone: String, hit_point: Vector3) -> void:
	if not bool(rec.get("alive", false)):
		return
	rec["health"] = float(rec["health"]) - damage
	rec["alert"] = true
	rec["alert_timer"] = 15.0
	rec["awareness_t"] = maxf(float(rec.get("awareness_t", 0.0)), 4.0)
	rec["discovered"] = true
	rec["last_seen"] = player.position
	var actor: Node3D = rec["actor"] as Node3D
	if float(rec["health"]) <= 0.0:
		rec["alive"] = false
		rec["dead_time"] = 0.0
		kills += 1
		if actor != null and is_instance_valid(actor):
			actor.call("die")
		_play_3d("impact.mud", hit_point, -4.0)
		if hud != null:
			hud.show_kill_marker()
			hud.show_hit_marker()
	elif actor != null and is_instance_valid(actor):
		rec["aim_t"] = 0.0
		rec["suppressed_t"] = maxf(float(rec.get("suppressed_t", 0.0)), 1.8)
		if zone == "head":
			rec["fire_cd"] = maxf(float(rec.get("fire_cd", 0.0)), 1.4)


func _update_melee_window() -> void:
	var snap: Dictionary = player.last_snapshot
	var is_open: bool = bool(snap.get("bayonet_hit_window", false))
	if is_open and not _was_bayonet_window:
		_resolve_melee()
	_was_bayonet_window = is_open


func _resolve_melee() -> void:
	var fwd: Vector3 = player.aim_direction()
	var origin: Vector3 = player.eye_world()
	var candidates: Array = []
	for rec_v in enemies:
		var rec: Dictionary = rec_v as Dictionary
		if not bool(rec.get("alive", false)):
			continue
		var actor: Node3D = rec["actor"] as Node3D
		if actor == null or not is_instance_valid(actor):
			continue
		var to: Vector3 = actor.position + Vector3(0.0, 0.9, 0.0) - origin
		if to.length() <= Rules.MELEE_RANGE_M and fwd.dot(to.normalized()) >= 0.45:
			candidates.append({"rec": rec, "dist": to.length()})
	if candidates.is_empty():
		return
	candidates.sort_custom(func(a, b): return float((a as Dictionary)["dist"]) < float((b as Dictionary)["dist"]))
	var target: Dictionary = (candidates[0] as Dictionary)["rec"] as Dictionary
	var actor2: Node3D = target["actor"] as Node3D
	var hit_p: Vector3 = actor2.position + Vector3(0.0, 1.1, 0.0) if actor2 != null and is_instance_valid(actor2) else origin + fwd * 1.2
	hud.show_hit_marker()
	if fx != null:
		fx.spawn_impact(hit_p, "mud")
	_play_3d("melee.bayonet.stab", hit_p, -3.0)
	_damage_enemy(target, 85.0, "torso", hit_p)


func _on_player_grenade_released(origin: Vector3, aim_dir: Vector3, _snap: Dictionary) -> void:
	if mission_finished:
		return
	var vel: Vector3 = aim_dir * 13.5 + Vector3(0.0, 3.4, 0.0)
	var forward_move: Vector3 = Vector3(-sin(player.yaw), 0.0, -cos(player.yaw)) * player.last_speed_mps * 0.35
	_spawn_grenade(origin, vel + forward_move, 3.6, player_side, "player")
	_play_3d("gear.rattle.sprint", origin, -4.0)


func _spawn_grenade(pos: Vector3, vel: Vector3, fuse: float, owner_side: String, owner: String) -> void:
	var g: Dictionary = {}
	for g_v in grenades:
		var cand: Dictionary = g_v as Dictionary
		if not bool(cand.get("active", false)):
			g = cand
			break
	if g.is_empty():
		g = grenades[grenade_cursor % grenades.size()] as Dictionary
		grenade_cursor += 1
	g["active"] = true
	g["pos"] = pos
	g["vel"] = vel
	g["fuse"] = fuse
	g["side"] = owner_side
	g["owner"] = owner
	var mesh: MeshInstance3D = g["mesh"] as MeshInstance3D
	mesh.position = pos
	mesh.visible = true


func _update_grenades(delta: float) -> void:
	for g_v in grenades:
		var g: Dictionary = g_v as Dictionary
		if not bool(g.get("active", false)):
			continue
		var pos: Vector3 = g["pos"] as Vector3
		var vel: Vector3 = g["vel"] as Vector3
		vel.y -= 9.81 * delta
		pos += vel * delta
		var gy: float = field.ground_height(pos.x, pos.z) + 0.065
		if pos.y <= gy:
			pos.y = gy
			if vel.y < 0.0:
				vel.y = -vel.y * 0.28
			vel.x *= 0.52
			vel.z *= 0.52
		if absf(pos.x) > 130.0 or absf(pos.z) > 162.0:
			vel.x *= -0.3
			vel.z *= -0.3
			pos.x = clampf(pos.x, -129.0, 129.0)
			pos.z = clampf(pos.z, -161.0, 161.0)
		g["pos"] = pos
		g["vel"] = vel
		var fuse: float = float(g["fuse"]) - delta
		g["fuse"] = fuse
		var mesh: MeshInstance3D = g["mesh"] as MeshInstance3D
		mesh.position = pos
		mesh.rotation.x += delta * 5.0
		if fuse <= 0.0:
			_detonate_grenade(g)


func _detonate_grenade(g: Dictionary) -> void:
	g["active"] = false
	var mesh: MeshInstance3D = g["mesh"] as MeshInstance3D
	mesh.visible = false
	var pos: Vector3 = g["pos"] as Vector3
	if fx != null:
		fx.spawn_explosion(pos, 1.25)
	_play_3d("explosion.grenade", pos, 0.0)
	var owner_side: String = str(g["side"])
	var owner: String = str(g["owner"])
	if owner == "player":
		for rec_v in enemies:
			var rec: Dictionary = rec_v as Dictionary
			if not bool(rec.get("alive", false)):
				continue
			var actor: Node3D = rec["actor"] as Node3D
			if actor == null or not is_instance_valid(actor):
				continue
			if str(rec["side"]) == owner_side:
				continue
			var d: float = actor.position.distance_to(pos)
			if d <= 7.5:
				var dmg: float = float(CombatBallistics.calculate_hit_damage(96, "torso", d, 12.0, 2.0, 0.15, 0.0))
				_damage_enemy(rec, dmg, "torso", actor.position + Vector3(0.0, 0.9, 0.0))
		if player.is_alive() and str(g.get("owner", "")) == "player":
			var d_self: float = player.position.distance_to(pos)
			if d_self <= 5.0:
				_last_damage_source_world = pos
				player.take_damage(30.0 * (1.0 - d_self / 5.0), enemy_side)
	else:
		if player.is_alive() and str(g["side"]) != player_side:
			var dp: float = player.position.distance_to(pos)
			if dp <= 7.0:
				var dmg2: float = 78.0 * clampf(1.0 - dp / 8.0, 0.18, 1.0)
				_last_damage_source_world = pos
				player.take_damage(dmg2, str(g["side"]))


func _on_player_damaged(result: Dictionary) -> void:
	if hud == null or float(result.get("amount", 0.0)) <= 0.0:
		return
	var amount: float = clampf(float(result.get("amount", 0.0)) / 24.0, 0.25, 1.0)
	hud.flash_damage(amount)
	if _last_damage_source_world != Vector3.INF:
		_show_damage_direction_from_world(_last_damage_source_world, amount)
		_last_damage_source_world = Vector3.INF


func _show_damage_direction_from_world(source_world: Vector3, amount: float = 1.0) -> void:
	if hud == null or player == null or not is_instance_valid(player):
		return
	var to_source: Vector3 = source_world - player.global_position
	to_source.y = 0.0
	if to_source.length_squared() < 0.0001:
		hud.show_damage_direction(0.0, amount)
		return
	var local: Vector3 = player.global_transform.basis.inverse() * to_source.normalized()
	# local.z negative is forward in Godot; map to screen angle where 0=top (front), PI/2=right.
	var angle: float = atan2(local.x, -local.z)
	hud.show_damage_direction(angle, amount)


func _on_player_downed(result: Dictionary) -> void:
	hud.show_banner("DOWN", "Bleed-out in %.0fs — no support in solo" % float(result.get("bleed_timer", Rules.PLAYER_BLEEDOUT_SECONDS)), 4.0)
	hud.flash_damage(1.0)
	_play_2d("impact.mud", -2.0)
	player.refresh_prompt_block("DOWN — BLEEDING OUT")


func try_revive_support(restore_health: float = 35.0) -> bool:
	# Host-authoritative co-op revive hook; solo mission never calls this.
	if player == null or not player.vitals.downed or player.vitals.dead:
		return false
	var ok: bool = bool(player.vitals.revive(restore_health))
	if ok:
		player.enabled = true
		player.refresh_prompt_block("")
		hud.show_banner("REVIVED", "", 2.2)
		_play_2d("ui.field_telephone", -4.0)
	return ok


func _has_los(from_pos: Vector3, to_pos: Vector3) -> bool:
	var delta: Vector3 = to_pos - from_pos
	var dist: float = delta.length()
	if dist < 0.5:
		return true
	var dir: Vector3 = delta / dist
	var step: float = 2.0
	var t: float = step
	# Check terrain first (existing behaviour)
	while t < dist - 0.5:
		var p: Vector3 = from_pos + dir * t
		if field.ground_height(p.x, p.z) > p.y + 0.18:
			return false
		t += step
	# Also check kit colliders (sandbags, crates, revetments, etc.)
	# Use a small radius appropriate for bullet LOS (matches projectile sweep)
	if kit_colliders != null:
		var kit_t: float = kit_colliders.segment_blocked_t(from_pos, to_pos, 0.015)
		if kit_t >= 0.0 and kit_t < 1.0:
			return false
	return true


func _update_enemies(delta: float) -> void:
	if player == null:
		return
	var p_eye: Vector3 = player.eye_world()
	var p_pos: Vector3 = player.position
	var crouched: bool = str(player.movement.stance) == "crouch"
	var moving: bool = player.last_moved_distance > 0.0005
	var sprinting: bool = bool(player.movement.sprinting)
	var player_exposed: bool = player.is_alive() and _is_exposed_pos(p_pos)
	var player_noisy: bool = _player_gunfire_alert_t > 0.0
	var kept: Array = []
	var overlay_candidates: Array = []
	var exposed_runners: int = 0
	for rec_v in enemies:
		var pre: Dictionary = rec_v as Dictionary
		if not bool(pre.get("alive", false)):
			continue
		var pre_actor: Node3D = pre.get("actor", null) as Node3D
		if pre_actor == null or not is_instance_valid(pre_actor):
			continue
		var pre_pos: Vector3 = pre_actor.position
		var pre_cover: float = float(pre.get("cover", 0.0))
		var cached_pos: Vector2 = pre.get("cover_pos", Vector2(9999.0, 9999.0)) as Vector2
		if not bool(pre.get("cover_valid", false)) \
				or Vector2(pre_pos.x - cached_pos.x, pre_pos.z - cached_pos.y).length_squared() > 0.09:
			pre_cover = _terrain_cover_at(pre_pos)
			pre["cover_pos"] = Vector2(pre_pos.x, pre_pos.z)
			pre["cover_valid"] = true
		pre["cover"] = pre_cover
		pre["exposed"] = pre_cover < ENEMY_EXPOSED_COVER_MAX
		var pre_group: String = str(pre.get("group", ""))
		if (pre_group == "wave" or pre_group == "probe") and bool(pre["exposed"]):
			exposed_runners += 1
	for rec_v in enemies:
		var rec: Dictionary = rec_v as Dictionary
		var actor: Node3D = rec["actor"] as Node3D
		if not bool(rec.get("alive", false)):
			var dead_t: float = float(rec.get("dead_time", 0.0)) + delta
			rec["dead_time"] = dead_t
			if actor != null and is_instance_valid(actor):
				if dead_t < 2.6:
					actor.call("advance", delta, false)
				elif dead_t > 26.0:
					actor.queue_free()
					continue
			kept.append(rec)
			continue
		var pos: Vector3 = actor.position
		var dist: float = pos.distance_to(p_pos)
		rec["dist_to_player"] = dist
		var data: Dictionary = rec["data"] as Dictionary
		var to_player: Vector3 = p_eye - (pos + Vector3(0.0, 1.45, 0.0))
		var flat_to: Vector2 = Vector2(to_player.x, to_player.z)
		var flat_dist: float = flat_to.length()
		var yaw_rad: float = deg_to_rad(float(rec["aim_yaw"]))
		var facing: Vector2 = Vector2(-sin(yaw_rad), -cos(yaw_rad))
		var facing_dot: float = 0.0
		if flat_dist > 0.001:
			facing_dot = facing.dot(flat_to / flat_dist)
		var vision: float = float(data.get("vision_range", 42.0))
		var fov_half_cos: float = cos(deg_to_rad(clampf(float(data.get("fov_degrees", 180.0)) * 0.5, 30.0, 180.0)))
		var can_see: bool = false
		var want_los: bool = false
		var heard_gunfire: bool = player_noisy and flat_dist <= float(data.get("hearing_range", 46.0))
		if flat_dist < 7.5 and player.is_alive():
			want_los = true
		elif flat_dist <= vision * 1.15 and facing_dot >= fov_half_cos * 0.85:
			want_los = true
		elif player_exposed and flat_dist <= minf(vision * 1.75, 62.0) and facing_dot >= -0.25:
			want_los = true
		elif heard_gunfire and facing_dot >= -0.5:
			want_los = true
		if want_los and player.is_alive():
			can_see = _has_los(pos + Vector3(0.0, 1.35, 0.0), p_eye)
		var los: bool = can_see and player.is_alive()
		var awareness_t: float = float(rec.get("awareness_t", 0.0))
		var discovery_delay: float = Rules.enemy_discovery_delay(data, flat_dist, crouched, player_exposed, heard_gunfire)
		if los:
			var rate: float = Rules.enemy_awareness_rate(player_exposed, crouched, moving, player_noisy, heard_gunfire)
			awareness_t = minf(discovery_delay * 1.5 + 1.0, awareness_t + delta * rate)
			rec["last_seen"] = p_pos
		elif heard_gunfire:
			awareness_t = minf(discovery_delay, awareness_t + delta * 0.75)
			rec["last_seen"] = p_pos
		else:
			awareness_t = maxf(0.0, awareness_t - delta * 0.85)
		rec["awareness_t"] = awareness_t
		var discovered_now: bool = los and Rules.enemy_discovered(awareness_t, discovery_delay)
		rec["discovered"] = discovered_now
		if discovered_now:
			rec["alert"] = true
			rec["alert_timer"] = maxf(float(rec["alert_timer"]), 5.0)
		elif heard_gunfire:
			rec["alert"] = true
			rec["alert_timer"] = maxf(float(rec["alert_timer"]), 2.4)
		else:
			rec["alert_timer"] = maxf(0.0, float(rec["alert_timer"]) - delta)
			if float(rec["alert_timer"]) <= 0.0:
				rec["alert"] = false
		var suppressed_t: float = maxf(0.0, float(rec.get("suppressed_t", 0.0)) - delta)
		rec["suppressed_t"] = suppressed_t
		var group: String = str(rec["group"])
		var role: String = str(rec["role"])
		var cover: float = float(rec.get("cover", _terrain_cover_at(pos)))
		var enemy_exposed: bool = cover < ENEMY_EXPOSED_COVER_MAX
		# Defenders in trench nodes should stay low/hidden when not engaged
		if group == "defender" and not discovered_now and not bool(rec.get("alert", false)):
			cover = maxf(cover, 0.85)
		var move_speed_target: float = 0.0
		var desired_yaw: float = float(rec["aim_yaw"])
		var aiming: bool = false
		var speed_base: float = Rules.enemy_speed(data)
		var target_pos: Vector3 = pos
		var crouch_target: float = clampf(float(rec.get("crouch", 0.0)), 0.0, 1.0)
		var cur_speed: float = maxf(0.0, float(rec.get("move_speed", 0.0)))
		if group == "defender":
			desired_yaw = float(rec["home_yaw"])
			if not bool(rec.get("alert", false)) and not discovered_now:
				crouch_target = maxf(crouch_target, 0.85)
			if bool(rec["alert"]):
				var tgt: Vector3 = rec["last_seen"] as Vector3
				var d2: Vector2 = Vector2(tgt.x - pos.x, tgt.z - pos.z)
				if d2.length() > 0.2:
					desired_yaw = rad_to_deg(atan2(-d2.x, -d2.y))
			if discovered_now and los and flat_dist < 72.0:
				aiming = true
			if suppressed_t > 0.0:
				crouch_target = maxf(crouch_target, 0.62)
		else:
			var route: Array = rec.get("route", []) as Array
			var route_i: int = int(rec.get("route_i", 0))
			if not route.is_empty():
				while route_i < route.size() - 1:
					var wp: Vector2 = route[route_i] as Vector2
					if Vector2(pos.x - wp.x, pos.z - wp.y).length() <= 1.8:
						route_i += 1
					else:
						break
				rec["route_i"] = route_i
				var wp2: Vector2 = route[route_i] as Vector2
				target_pos = Vector3(wp2.x, field.ground_height(wp2.x, wp2.y), wp2.y)
			elif group == "probe" or (mission_kind == "defense" and str(rec.get("target_node", "")) != ""):
				var tn: Dictionary = _raw_node_by_id(str(rec["target_node"]))
				var tnp: Array = tn.get("pos", [0.0, 90.0]) as Array
				target_pos = Vector3(float(tnp[0]), field.ground_height(float(tnp[0]), float(tnp[1])), float(tnp[1]))
			else:
				target_pos = p_pos
			var to_t: Vector2 = Vector2(target_pos.x - pos.x, target_pos.z - pos.z)
			var dist_t: float = to_t.length()
			var stop_for_fight: bool = los and flat_dist <= maxf(16.0, float(data.get("preferred_range", 14.0)) + 4.0)
			var fire_pause: bool = false
			if enemy_exposed:
				var cycle: float = fmod(float(state.time) + float(rec["id"]) * 1.37, 5.5)
				if cycle > 3.9:
					fire_pause = true
			var at_final_waypoint: bool = route.is_empty() or route_i >= route.size() - 1
			if group == "probe" and at_final_waypoint and dist_t <= 2.2:
				stop_for_fight = false
				move_speed_target = 0.0
				aiming = true
			elif stop_for_fight or (fire_pause and los and flat_dist <= 46.0):
				move_speed_target = 0.0
				aiming = true
				if fire_pause and enemy_exposed:
					crouch_target = 0.72
			elif dist_t > 1.2:
				var step_speed: float = speed_base * (0.86 if enemy_exposed else 1.0)
				var dir2: Vector2 = to_t / maxf(0.001, dist_t)
				var sep := Vector2.ZERO
				for other_v in enemies:
					var other: Dictionary = other_v as Dictionary
					if int(other["id"]) == int(rec["id"]) or not bool(other.get("alive", false)):
						continue
					var oa: Node3D = other["actor"] as Node3D
					if oa == null or not is_instance_valid(oa):
						continue
					var od: Vector2 = Vector2(pos.x - oa.position.x, pos.z - oa.position.z)
					var ol: float = od.length()
					if ol > 0.01 and ol < 1.8:
						sep += od / ol * (1.8 - ol)
				dir2 = (dir2 + sep * 0.6).normalized()
				desired_yaw = rad_to_deg(atan2(-dir2.x, -dir2.y))
				# Ramp toward the stride speed instead of snapping to it so
				# acceleration and stops are smooth (no foot-slide/jerk).
				var speed_now: float = EnemyAIRules.stride_speed_blend(
					cur_speed, step_speed, delta,
					ENEMY_ACCEL_RATE if step_speed > cur_speed else ENEMY_DECEL_RATE
				)
				var step_len: float = speed_now * delta
				var nx: float = clampf(pos.x + dir2.x * step_len, Rules.ARENA_MIN_X, Rules.ARENA_MAX_X)
				var nz: float = clampf(pos.z + dir2.y * step_len, Rules.ARENA_MIN_Z, Rules.ARENA_MAX_Z)
				var ng: float = field.ground_height(nx, nz)
				# Check kit collider collision (enemy capsule radius ~0.4 m, similar to player)
				var kit_blocked: bool = false
				if kit_colliders != null:
					# Test the step segment for kit collision
					var kit_t: float = kit_colliders.segment_blocked_t(
						Vector3(pos.x, pos.y, pos.z),
						Vector3(nx, pos.y, nz),
						0.4
					)
					if kit_t >= 0.0 and kit_t < 1.0:
						kit_blocked = true
					# Also test vertical overlap at candidate position
					if not kit_blocked:
						kit_blocked = kit_colliders.overlaps_capsule(nx, nz, ng, 1.6, 0.4)
				# Check wire belt collision (enemies cannot cross intact wire except through gaps)
				var wire_blocked: bool = false
				if not kit_blocked and not _wire_world.is_empty():
					if not _enemy_can_move_through_wire(Vector2(pos.x, pos.z), Vector2(nx, nz)):
						wire_blocked = true
				var next_cover: float = _terrain_cover_at(Vector3(nx, ng, nz))
				var entering_open: bool = (not enemy_exposed) and next_cover < ENEMY_EXPOSED_COVER_MAX
				if entering_open and exposed_runners >= MAX_EXPOSED_ADVANCERS:
					# Hold in cover; only a bounded number of runners cross the open top at once.
					move_speed_target = 0.0
					crouch_target = 0.72
					if los and flat_dist <= 60.0:
						aiming = true
				elif kit_blocked or wire_blocked or ng - pos.y > 0.75:
					# Blocked by kit collider, wire belt, or steep ground step — hold position
					move_speed_target = 0.0
					crouch_target = 0.55 if enemy_exposed else crouch_target
				else:
					move_speed_target = speed_now
					if enemy_exposed:
						crouch_target = 0.55
					pos.x = nx
					pos.z = nz
					pos.y = EnemyAIRules.settle_ground_y(pos.y, ng, delta, ENEMY_GROUND_SETTLE_MPS)
					if entering_open:
						exposed_runners += 1
					elif enemy_exposed and next_cover >= ENEMY_EXPOSED_COVER_MAX:
						exposed_runners = maxi(0, exposed_runners - 1)
					rec["cover"] = next_cover
					rec["cover_pos"] = Vector2(pos.x, pos.z)
					rec["exposed"] = next_cover < ENEMY_EXPOSED_COVER_MAX
			if heard_gunfire and bool(rec["alert"]):
				var patrol_tp: Vector2 = Vector2(p_pos.x - pos.x, p_pos.z - pos.z)
				if patrol_tp.length() > 0.2:
					desired_yaw = rad_to_deg(atan2(-patrol_tp.x, -patrol_tp.y))
			if discovered_now and los and flat_dist <= 70.0:
				aiming = true
				var tp: Vector2 = Vector2(p_pos.x - pos.x, p_pos.z - pos.z)
				if tp.length() > 0.2:
					desired_yaw = rad_to_deg(atan2(-tp.x, -tp.y))
			if suppressed_t > 0.0:
				crouch_target = maxf(crouch_target, 0.62)
				move_speed_target *= 0.65
			# Probe/defense wave capture pressure on hold nodes.
			if mission_kind == "defense" and (group == "probe" or group == "wave"):
				var node_id: String = str(rec.get("target_node", ""))
				if node_id != "":
					var node_def: Dictionary = _raw_node_by_id(node_id)
					var np: Array = node_def.get("pos", [0.0, 90.0]) as Array
					var node_pos: Vector2 = Vector2(float(np[0]), float(np[1]))
					var n_radius: float = float(node_def.get("radius_m", 4.0))
					var enemy_at_node: float = Vector2(pos.x, pos.z).distance_to(node_pos)
					var player_at_node: float = Vector2(p_pos.x, p_pos.z).distance_to(node_pos)
					var node_state: String = state.node_status(node_id)
					if node_state != "lost" and enemy_at_node <= n_radius + 0.5:
						if player_at_node > n_radius + 1.2 or not player.is_alive():
							rec["capture_t"] = float(rec["capture_t"]) + delta
							if float(rec["capture_t"]) >= 3.0:
								var br: Dictionary = state.breach_node(node_id)
								if bool(br.get("ok", false)):
									rec["capture_t"] = 0.0
									rec["target_node"] = ""
									rec["state"] = "hold"
						else:
							rec["capture_t"] = maxf(0.0, float(rec["capture_t"]) - delta * 2.0)
		rec["crouch"] = crouch_target
		rec["aim_pose"] = aiming
		# Commit logical position to the visual actor before firing/LOD updates.
		if actor != null and is_instance_valid(actor):
			actor.position = pos
		# Firing / grenade attacks: discovery + aim settle before any shot.
		rec["fire_cd"] = maxf(0.0, float(rec["fire_cd"]) - delta)
		var weapon_id: String = str(data.get("weapon_id", "smle_no1_mk3"))
		var is_pistol: bool = weapon_id in ["webley_mk6", "luger_p08"]
		var fire_range: float = 34.0 if is_pistol else (66.0 if role == "sniper" else 58.0)
		if player_exposed and discovered_now and los:
			fire_range += ENEMY_EXPOSED_FIRE_RANGE_BONUS_M
		if discovered_now and los and flat_dist <= fire_range and suppressed_t <= 0.0:
			aiming = true
			rec["aim_pose"] = true
			rec["aim_t"] = float(rec["aim_t"]) + delta
			rec["lost_los_t"] = 0.0
			var settle: float = Rules.enemy_aim_settle_time(data, flat_dist, player_exposed)
			var role_bomber: bool = role == "bomber"
			if role_bomber and flat_dist >= 7.0 and flat_dist <= 23.0 and float(rec["aim_t"]) >= 1.15 and float(rec["fire_cd"]) <= 0.0:
				_enemy_throw_grenade(rec, p_pos)
				rec["aim_t"] = 0.0
				rec["fire_cd"] = 5.8
			elif float(rec["aim_t"]) >= settle and float(rec["fire_cd"]) <= 0.0 and role != "bomber":
				var first_shot: bool = int(rec.get("shots_at_target", 0)) == 0
				var suppression_amt: float = clampf(suppressed_t / maxf(0.1, ENEMY_SUPPRESSION_TIME_S), 0.0, 1.0)
				_enemy_fire(rec, p_eye, flat_dist, crouched, moving, sprinting, is_pistol, player_exposed, first_shot, suppression_amt)
				rec["aim_t"] = 0.0
				rec["shots_at_target"] = int(rec.get("shots_at_target", 0)) + 1
				var base_cd: float = 1.25 if is_pistol else (3.15 if role == "sniper" else 2.45)
				rec["fire_cd"] = base_cd + _rng_ai.randf() * 0.8
		else:
			rec["aim_t"] = maxf(0.0, float(rec["aim_t"]) - delta * (1.6 if not los else 0.8))
			if los:
				rec["lost_los_t"] = 0.0
			else:
				rec["lost_los_t"] = float(rec.get("lost_los_t", 0.0)) + delta
				if float(rec["lost_los_t"]) >= 0.35:
					rec["aim_t"] = 0.0
				if float(rec["lost_los_t"]) >= 1.2:
					rec["shots_at_target"] = 0
		# Smooth facing and update actor state
		var cur_yaw: float = float(rec["aim_yaw"])
		var turn_speed: float = 260.0 if aiming else 200.0
		var diff: float = wrapf(desired_yaw - cur_yaw, -180.0, 180.0)
		var new_yaw: float = cur_yaw + clampf(diff, -turn_speed * delta, turn_speed * delta)
		rec["aim_yaw"] = fposmod(new_yaw, 360.0)
		# When not advancing (stopping to fight, waiting in cover, suppressed)
		# ease the recorded speed to zero so the walk cycle winds down naturally
		# instead of cutting mid-stride.
		if move_speed_target > 0.0:
			rec["move_speed"] = move_speed_target
		else:
			rec["move_speed"] = EnemyAIRules.stride_speed_blend(cur_speed, 0.0, delta, ENEMY_DECEL_RATE)
		if actor != null and is_instance_valid(actor):
			actor.rotation.y = deg_to_rad(float(rec["aim_yaw"]) + 180.0)
			actor.call("set_facing_yaw", float(rec["aim_yaw"]))
			var want_lod: int = Rules.enemy_lod_for_distance_hysteresis(dist, int(actor.get("lod")))
			var faction_folder: String = str(Rules.FACTION_FOLDER[str(rec["side"])])
			if int(actor.get("lod")) != want_lod and templates.has("char_%s_%d" % [faction_folder, want_lod]):
				actor.call("set_lod", want_lod)
			if dist <= Rules.ENEMY_OVERLAY_MAX_M:
				overlay_candidates.append({"rec": rec, "dist": dist})
		kept.append(rec)
	enemies = kept
	overlay_candidates.sort_custom(func(a, b): return float((a as Dictionary)["dist"]) < float((b as Dictionary)["dist"]))
	var overlay_ids: Dictionary = {}
	for i in range(mini(overlay_candidates.size(), Rules.PLAYER_OVERLAY_MAX_ACTORS)):
		var orec: Dictionary = (overlay_candidates[i] as Dictionary)["rec"] as Dictionary
		overlay_ids[int(orec["id"])] = true
	for rec_v in enemies:
		var rec: Dictionary = rec_v as Dictionary
		if not bool(rec.get("alive", false)):
			continue
		var actor: Node3D = rec["actor"] as Node3D
		if actor == null or not is_instance_valid(actor):
			continue
		var aim_flag: bool = bool(rec["alert"]) or bool(rec.get("aim_pose", false))
		actor.call("set_state", float(rec["move_speed"]), float(rec["crouch"]), aim_flag)
		actor.call("advance", delta, overlay_ids.has(int(rec["id"])))


func _enemy_fire(
	rec: Dictionary,
	p_eye: Vector3,
	flat_dist: float,
	crouched: bool,
	moving: bool,
	sprinting: bool,
	is_pistol: bool,
	target_exposed: bool = false,
	first_shot: bool = false,
	suppression: float = 0.0
) -> void:
	var actor: Node3D = rec["actor"] as Node3D
	if actor == null or not is_instance_valid(actor):
		return
	var data: Dictionary = rec["data"] as Dictionary
	var muzzle: Vector3 = actor.call("muzzle_world")
	resolve_incoming_shot({
		"source": "mission_enemy",
		"actor": actor,
		"origin": muzzle,
		"target": p_eye,
		"side": str(rec["side"]),
		"role": str(rec["role"]),
		"enemy_data": data,
		"weapon_id": str(data.get("weapon_id", "smle_no1_mk3")),
		"flat_dist": flat_dist,
		"target_crouched": crouched,
		"target_moving": moving,
		"target_sprinting": sprinting,
		"target_exposed": target_exposed,
		"aim_seconds": float(rec.get("aim_t", 0.0)),
		"awareness_seconds": float(rec.get("awareness_t", 0.0)),
		"first_shot": first_shot,
		"suppression": suppression,
		"is_pistol": is_pistol,
		"shooter_id": int(rec.get("id", 0)),
	})


func resolve_incoming_shot(payload: Dictionary) -> Dictionary:
	## Single enemy-to-player shot boundary used by mission AI and the opposing
	## trench garrison: fairness roll decides the aim point, then a real flying
	## projectile (travel time, drop, drag, swept collision) carries the shot.
	if mission_finished or player == null or not player.is_alive():
		return {"fired": false, "hit": false, "reason": "unavailable"}
	var source_name: String = str(payload.get("source", "mission_enemy"))
	var origin: Vector3 = payload.get("origin", Vector3.ZERO) as Vector3
	var target: Vector3 = payload.get("target", player.eye_world()) as Vector3
	var side_value: String = str(payload.get("side", enemy_side))
	var data_v: Variant = payload.get("enemy_data", null)
	var data: Dictionary = data_v as Dictionary if data_v is Dictionary else {"weapon_id": "smle_no1_mk3", "damage": 16, "accuracy": 1.0}
	var weapon_id: String = str(payload.get("weapon_id", data.get("weapon_id", "smle_no1_mk3")))
	var is_pistol: bool = bool(payload.get("is_pistol", weapon_id in ["webley_mk6", "luger_p08"]))
	var flat_dist: float = float(payload.get("flat_dist", origin.distance_to(target)))
	var crouched: bool = bool(payload.get("target_crouched", str(player.movement.stance) == "crouch"))
	var moving: bool = bool(payload.get("target_moving", player.last_moved_distance > 0.0005))
	var sprinting: bool = bool(payload.get("target_sprinting", bool(player.movement.sprinting)))
	var target_exposed: bool = bool(payload.get("target_exposed", false))
	var aim_s: float = float(payload.get("aim_seconds", 0.0))
	var awareness_s: float = float(payload.get("awareness_seconds", -1.0))
	var first_shot: bool = bool(payload.get("first_shot", false))
	var suppression: float = float(payload.get("suppression", 0.0))
	var chance: float = Rules.enemy_hit_chance(
		data, flat_dist, crouched, moving, sprinting, aim_s, target_exposed,
		awareness_s, first_shot, suppression
	)
	if is_pistol:
		chance *= 0.82
	if source_name == "garrison":
		chance = minf(chance * 2.0, Rules.GARRISON_PLAYER_HIT_CAP)
	var roll_v: Variant = payload.get("roll", null)
	var roll: float = float(roll_v) if typeof(roll_v) == TYPE_FLOAT or typeof(roll_v) == TYPE_INT else _rng_combat.randf()
	var hit: bool = Rules.roll_enemy_shot(chance, roll)
	var end_point: Vector3 = target
	var miss_dist: float = 0.0
	if not hit:
		var miss_offset_v: Variant = payload.get("miss_offset", null)
		var miss_offset: Vector3
		if typeof(miss_offset_v) == TYPE_VECTOR3:
			miss_offset = miss_offset_v as Vector3
		else:
			miss_offset = (
				_rng_vfx.randf_range(-1.0, 1.0) * Vector3(1.0, 0.0, 0.0)
				+ Vector3(0.0, _rng_vfx.randf_range(0.05, 0.9), 0.0)
				+ _rng_vfx.randf_range(-1.0, 1.0) * Vector3(0.0, 0.0, 1.0)
			).normalized()
			miss_offset *= _rng_vfx.randf_range(0.7, 2.4)
			if first_shot:
				miss_offset *= 1.25
		end_point = target + miss_offset
		miss_dist = miss_offset.length()
	var shot_dir: Vector3 = end_point - origin
	if shot_dir.length() < 0.01:
		shot_dir = Vector3(0.0, 0.0, -1.0)
	shot_dir = shot_dir.normalized()
	if fx != null:
		fx.spawn_muzzle(origin, 0.85)
		fx.spawn_gun_smoke(origin, shot_dir, 0.8)
		# Immediate visible tracer line for readability; projectile carries the
		# real delayed impact/flight.
		fx.spawn_tracer(origin, end_point)
	var actor_v: Variant = payload.get("actor", null)
	if actor_v is Node3D and is_instance_valid(actor_v as Node3D):
		(actor_v as Node3D).call("kick_fire")
	var fire_event: String = "weapon.%s.fire" % ("smle" if side_value == Rules.SIDE_BRITISH else "gew98")
	if is_pistol:
		fire_event = "weapon.pistol.fire"
	if source_name == "mission_enemy" or flat_dist <= 120.0:
		_play_3d(fire_event, origin, 0.0)
	if source_name == "mission_enemy":
		mission_enemy_shots += 1
		if hit:
			mission_enemy_hits += 1
		else:
			mission_enemy_near_misses += 1
	var dmg: float = 0.0
	if hit:
		dmg = float(Rules.player_damage_for_hit(data)) * float(payload.get("damage_mult", 1.0))
		if is_pistol:
			dmg = maxf(6.0, round(dmg * 0.72))
	elif miss_dist <= Rules.GARRISON_NEAR_MISS_M and hud != null and flat_dist <= 220.0:
		hud.flash_damage(0.07)
	# Actual damage/impact resolves when the projectile reaches the player or
	# world collider (can be dodged, blocked by parapets/terrain or miss).
	fire_projectile(origin, shot_dir, weapon_id, "enemy", side_value, {
		"shooter_id": int(payload.get("shooter_id", 0)),
		"damage": dmg,
		"is_pistol": is_pistol,
	})
	return {
		"fired": true,
		"hit": hit,
		"chance": snappedf(chance, 0.0001),
		"roll": snappedf(roll, 0.0001),
		"damage": dmg,
		"end_point": end_point,
		"miss_distance": miss_dist,
		"source": source_name,
		"projectile": true,
	}


func _enemy_throw_grenade(rec: Dictionary, target_feet: Vector3) -> void:
	var actor: Node3D = rec["actor"] as Node3D
	if actor == null or not is_instance_valid(actor):
		return
	var from: Vector3 = actor.position + Vector3(0.0, 1.55, 0.0)
	var to: Vector3 = target_feet + Vector3(_rng_vfx.randf_range(-2.5, 2.5), 0.0, _rng_vfx.randf_range(-2.5, 2.5))
	var fuse: float = 2.8
	var delta: Vector3 = to - from
	var g: float = 9.81
	var vx: float = delta.x / fuse
	var vz: float = delta.z / fuse
	var vy: float = (delta.y + 0.5 * g * fuse * fuse) / fuse
	_spawn_grenade(from, Vector3(vx, vy, vz), fuse, str(rec["side"]), "enemy")
	_play_3d("melee.scabbard.rattle", from, -4.0)
	rec["aim_t"] = 0.0


func _finish_mission(outcome: String, reason: String) -> void:
	if mission_finished:
		return
	mission_finished = true
	player.enabled = false
	if player.interactive and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var victory: bool = outcome == "victory"
	var objectives_done: int = 0
	for obj_v in (state.objectives as Array):
		if state.objective_done(obj_v as Dictionary):
			objectives_done += 1
	result = {
		"mission_id": mission_id,
		"side": player_side,
		"kind": mission_kind,
		"outcome": outcome,
		"reason": reason,
		"victory": victory,
		"elapsed_s": snappedf(float(state.time), 0.01),
		"kills": kills,
		"shots_fired": int(player.shots_fired_total),
		"shots_hit": shots_hit,
		"accuracy": snappedf(float(shots_hit) / float(maxi(1, int(player.shots_fired_total))), 0.001),
		"objectives_done": objectives_done,
		"objectives_total": (state.objectives as Array).size(),
		"waves_repelled": int(state.waves_repelled),
		"waves_spawned": int(state.waves_spawned),
		"damage_taken": snappedf(float(player.vitals.damage_taken), 0.1),
		"health": snappedf(float(player.vitals.health), 0.1),
		"enemies_remaining": _active_enemy_count(),
	}
	var result_title: String = "RELIEF HANDOVER" if victory else "MISSION FAILED"
	if victory and reason == "phase_plan_complete":
		result_title = "OBJECTIVE TAKEN"
	var result_reason: String = _reason_text(reason)
	var result_subtitle: String = "%s  ·  %s  ·  Juniper Trench, September 1916" % [
		str(mission_raw.get("name", mission_id)).to_upper(), str(SIDE_LABELS.get(player_side, player_side)).to_upper()
	]
	var accuracy_pct: int = int(round(100.0 * float(shots_hit) / float(maxi(1, int(player.shots_fired_total)))))
	var stats_text: String = (
		"TIME  %s\nOBJECTIVES  %d / %d\nENEMIES ACCOUNTED FOR  %d\nSHOTS  %d   HITS  %d  (%d%%)\nWOUNDS  %d   HEALTH  %d\nWAVES REPELLED  %d / %d" % [
			_format_time(float(state.time)),
			objectives_done, (state.objectives as Array).size(),
			kills,
			int(player.shots_fired_total), shots_hit, accuracy_pct,
			int(round(float(player.vitals.damage_taken))), int(round(float(player.vitals.health))),
			int(state.waves_repelled), _total_waves(),
		]
	)
	result["title"] = result_title
	result["subtitle"] = result_subtitle
	result["reason_text"] = result_reason
	if not flow_mode:
		hud.show_result({
			"title": result_title,
			"subtitle": result_subtitle,
			"victory": victory,
			"reason_text": result_reason,
			"stats_text": stats_text,
			"hint": "Esc / click - leave the line" if not probe_mode else "",
		})
		_result_panel_shown = true
		_play_2d("ui.paper.rustle", -4.0)
	print("TRENCH_MISSION_ENDED %s" % JSON.stringify(result))
	mission_ended.emit(result)


func _reason_text(reason: String) -> String:
	match reason:
		"relief_handover":
			return "Reached the extraction point. Relief handover complete."
		"phase_plan_complete":
			return "Objective complete. Relief handover underway."
		"line_breached":
			return "The front line was breached."
		"player_killed", "bled_out":
			return "Your operator fell in the line. Permadeath — the contract is lost."
		"phase_timeout":
			return "The assault stalled. Time ran out."
		"timeout":
			return "Mission clock expired."
	return reason.capitalize()


func _format_time(seconds: float) -> String:
	var total: int = maxi(0, int(round(seconds)))
	return "%02d:%02d" % [total / 60, total % 60]


func _next_assault_objective_label() -> String:
	if mission_kind != "assault":
		return ""
	for entry_v in _objectives_cache:
		var entry: Dictionary = entry_v as Dictionary
		var obj: Dictionary = _objective_for_target(str(entry["target_id"]))
		if obj.is_empty() or not state.objective_done(obj):
			return str(entry["label"])
	return ""


func _objective_action_hint(entry: Dictionary) -> String:
	var kind: String = str(entry.get("kind", ""))
	match kind:
		"bomb_dugout":
			return "Clear defenders, then HOLD F at the dugout to plant a charge. Stand clear of the blast."
		"capture_strongpoint":
			return "Clear defenders, then HOLD F to capture. Hold it against the counterattack until relief."
		"clear_node":
			return "Clear defenders, then HOLD F inside the ring to clear this position."
		"hold_node":
			return "Keep attackers out of the ring — they breach a point in 3 s."
	return "Follow the brass beacon to the objective."


func _node_threat_info(entry: Dictionary) -> Dictionary:
	var target_id: String = str(entry.get("target_id", ""))
	var pos: Vector3 = entry.get("pos_world", Vector3.ZERO) as Vector3
	var radius: float = float(entry.get("radius", 4.0))
	var count: int = 0
	var capture: float = 0.0
	var presence: bool = false
	var min_dist: float = 100000.0
	for rec_v in enemies:
		var rec: Dictionary = rec_v as Dictionary
		if not bool(rec.get("alive", false)):
			continue
		var actor: Node3D = rec.get("actor", null) as Node3D
		if actor == null or not is_instance_valid(actor):
			continue
		var d: float = Vector2(actor.position.x - pos.x, actor.position.z - pos.z).length()
		var tn: String = str(rec.get("target_node", ""))
		var grp: String = str(rec.get("group", ""))
		if tn == target_id or (grp in ["probe", "wave"] and d <= radius + 2.0):
			presence = true
			min_dist = minf(min_dist, d)
			capture = maxf(capture, float(rec.get("capture_t", 0.0)))
			if d <= radius + 10.0:
				count += 1
	return {"presence": presence, "count": count, "capture": capture, "min_dist": min_dist}


func _defense_predicted_target_index(wave_index: int) -> int:
	var roles: Array = ["front_bay_1", "front_traverse", "front_strongpoint"]
	var role: String = str(roles[posmod(wave_index, roles.size())])
	for i in range(_objectives_cache.size()):
		if str((_objectives_cache[i] as Dictionary).get("role", "")) == role:
			return i
	return -1


func _defense_threat_prompt(ppos: Vector3) -> Dictionary:
	for entry_v in _objectives_cache:
		var entry: Dictionary = entry_v as Dictionary
		if str(entry["kind"]) != "hold_node":
			continue
		var target_id: String = str(entry["target_id"])
		if state.node_status(target_id) == "lost":
			continue
		var info: Dictionary = _node_threat_info(entry)
		if bool(info.get("presence", false)) and (int(info.get("count", 0)) > 0 or float(info.get("capture", 0.0)) > 0.0):
			var name_up: String = _role_label(str(entry["role"])).to_upper()
			if float(info.get("capture", 0.0)) > 0.0:
				return {"text": "ENEMY TAKING %s — STOP THEM NOW" % name_up, "target_id": target_id}
			return {"text": "%s UNDER ATTACK — CLEAR THE ATTACKERS NOW" % name_up, "target_id": target_id}
	return {}


func _contact_bearings() -> Array:
	var cand: Array = []
	for rec_v in enemies:
		var rec: Dictionary = rec_v as Dictionary
		if not bool(rec.get("alive", false)):
			continue
		var actor: Node3D = rec.get("actor", null) as Node3D
		if actor == null or not is_instance_valid(actor):
			continue
		var d: float = actor.position.distance_to(player.position)
		if d > 135.0:
			continue
		var grp: String = str(rec.get("group", ""))
		var priority: int = 0 if grp in ["probe", "wave"] else 1
		cand.append({"priority": priority, "dist": d, "bearing": _bearing_to(actor.position + Vector3(0.0, 1.0, 0.0))})
	cand.sort_custom(func(a, b):
		if int((a as Dictionary)["priority"]) != int((b as Dictionary)["priority"]):
			return int((a as Dictionary)["priority"]) < int((b as Dictionary)["priority"])
		return float((a as Dictionary)["dist"]) < float((b as Dictionary)["dist"]))
	var out: Array = []
	for item_v in cand:
		var item: Dictionary = item_v as Dictionary
		var bearing: float = float(item["bearing"])
		var dup: bool = false
		for existing in out:
			if absf(wrapf(bearing - float(existing), -180.0, 180.0)) < 18.0:
				dup = true
				break
		if dup:
			continue
		out.append(bearing)
		if out.size() >= 2:
			break
	return out


func _optional_wire_text() -> String:
	if mission_kind != "assault" or state == null:
		return ""
	var prefix: String = "german" if enemy_side == Rules.SIDE_GERMAN else "british"
	var wid: String = prefix + "_wire_south"
	if not state.wire_states.has(wid):
		return ""
	if str(state.wire_states[wid]) == "intact":
		return "OPTIONAL · Cut the south wire (HOLD F) to open a second lane"
	return ""


func _wire_gap_marker_spec() -> Dictionary:
	if mission_kind != "assault" or state == null or player == null:
		return {}
	var phase_name: String = state.phase()
	if not (phase_name in ["prep", "barrage", "assault"]):
		return {}
	var prefix: String = "german" if enemy_side == Rules.SIDE_GERMAN else "british"
	var wid: String = prefix + "_wire_north"
	if not state.wire_states.has(wid) or not _wire_world.has(wid):
		return {}
	var wst: String = str(state.wire_states[wid])
	if wst != "pending" and wst != "open":
		return {}
	var wd: Dictionary = _wire_world[wid] as Dictionary
	var gap_center: Vector2 = wd.get("fx_point", Vector2.ZERO) as Vector2
	var gp: Vector3 = _ground_pos_2(gap_center)
	var rel: Vector2 = Vector2(player.position.x - gp.x, player.position.z - gp.z)
	if rel.dot(_world_attack_dir) > 4.0:
		return {}
	if rel.length() < 7.0:
		return {}
	return {"slot": 3, "pos": gp, "text": "WIRE GAP\nLANE TO FIRE BAY I", "primary": false, "danger": false}


func _compute_guidance() -> Dictionary:
	var out: Dictionary = {
		"active": false, "headline": "", "sub": "", "hint": "", "danger": false,
		"active_world": Vector3.ZERO, "distance": 0.0, "rows": [],
		"optional_text": _optional_wire_text(),
		"optional_done": false,
		"compass_bearings": [], "compass_ranges": [], "compass_indices": [],
		"compass_active": 0, "contacts": [], "markers": [], "active_index": -1,
		"zone_inside": false, "zone_kind": "", "zone_radius": 0.0, "zone_label": "",
		"zone_danger": false, "inside_objective_zone": false,
	}
	if state == null or player == null or _objectives_cache.is_empty():
		return out
	var ppos: Vector3 = player.position
	var phase_name: String = state.phase()
	var total: int = _objectives_cache.size()
	var done_flags: Array = []
	var node_states: Array = []
	var threat_infos: Array = []
	for entry_v in _objectives_cache:
		var entry: Dictionary = entry_v as Dictionary
		var obj: Dictionary = _objective_for_target(str(entry["target_id"]))
		done_flags.append((not obj.is_empty()) and state.objective_done(obj))
		node_states.append(state.node_status(str(entry["target_id"])))
		if mission_kind == "defense":
			threat_infos.append(_node_threat_info(entry))
	var rows: Array = []
	var markers: Array = []
	var headline: String = ""
	var sub: String = ""
	var hint: String = ""
	var danger: bool = false
	var active_world: Vector3 = Vector3.ZERO
	var active_dist: float = 0.0
	var active_index: int = -1
	var compass_bearings: Array = []
	var compass_ranges: Array = []
	var compass_indices: Array = []
	var compass_active: int = 0
	var zone_radius: float = 0.0
	var zone_name: String = ""
	var zone_kind_override: String = ""
	var zone_label_override: String = ""
	# ---------------- Relief / extraction overrides the objective card ----------------
	if phase_name == "relief":
		var rp3: Vector3 = _extraction_pos
		active_world = rp3
		active_dist = Vector2(ppos.x - rp3.x, ppos.z - rp3.z).length()
		var in_extract: bool = active_dist <= _extraction_radius_m
		headline = "REACH THE EXTRACTION POINT"
		if in_extract:
			sub = "IN EXTRACTION AREA  ·  HOLDING FOR HANDOVER"
		else:
			sub = "WITHDRAW TO REAR STAGING  ·  %s" % Guidance.format_distance(active_dist)
		hint = (
			"Reach the extraction point at rear staging to hand over the line."
			if mission_kind == "defense"
			else "The relief has taken the line — withdraw to the extraction point at rear staging."
		)
		zone_radius = _extraction_radius_m
		zone_name = "EXTRACTION POINT"
		zone_kind_override = "extraction"
		zone_label_override = "IN EXTRACTION AREA"
		compass_bearings.append(_bearing_to(rp3))
		compass_ranges.append(active_dist)
		compass_indices.append("EX")
		markers.append({
			"slot": 0, "pos": rp3, "primary": true, "danger": false,
			"text": "EXTRACTION\n%s" % Guidance.format_distance(active_dist),
		})
	# ---------------- Assault ----------------
	elif mission_kind == "assault":
		active_index = Guidance.assault_active_index(done_flags)
		for i in range(total):
			var entry_a: Dictionary = _objectives_cache[i] as Dictionary
			var done_a: bool = bool(done_flags[i])
			var tone_a: String = "done" if done_a else ("active" if i == active_index else "pending")
			var prefix_a: String = "✓" if done_a else ("▸" if i == active_index else "·")
			rows.append({
				"text": "%s %d  %s%s" % [prefix_a, i + 1, str(entry_a["label"]), "  — DONE" if done_a else ""],
				"tone": tone_a,
			})
		var wire_spec: Dictionary = _wire_gap_marker_spec()
		if not wire_spec.is_empty():
			markers.append(wire_spec)
		if active_index >= 0:
			var entry: Dictionary = _objectives_cache[active_index] as Dictionary
			var pos_a: Vector3 = entry["pos_world"] as Vector3
			active_world = pos_a
			active_dist = Vector2(ppos.x - pos_a.x, ppos.z - pos_a.z).length()
			var name_up: String = str(entry["label"]).to_upper()
			headline = "%d/%d  %s" % [active_index + 1, total, name_up]
			var radius_a: float = float(entry["radius"])
			zone_radius = radius_a + 0.8
			zone_name = _role_label(str(entry["role"])).to_upper()
			var blockers_a: int = _living_enemies_in_radius(pos_a, radius_a + 1.5)
			if phase_name == "prep":
				sub = "WAIT FOR ZERO HOUR %s  ·  %s" % [_format_time(_phase_remaining(state)), Guidance.format_distance(active_dist)]
			elif phase_name == "barrage":
				sub = "WAIT FOR BARRAGE TO LIFT  ·  %s" % Guidance.format_distance(active_dist)
			elif active_dist <= radius_a + 0.8:
				sub = "AT %s  ·  HOLD F" % _role_label(str(entry["role"])).to_upper()
				danger = blockers_a > 0
				if blockers_a > 0:
					sub = "CLEAR THE DEFENDERS  ·  %d LEFT" % blockers_a
			elif blockers_a > 0 and active_dist <= radius_a + 16.0:
				sub = "CLEAR THE DEFENDERS  ·  %s" % Guidance.format_distance(active_dist)
				danger = true
			else:
				sub = "FOLLOW THE BRASS BEACON  ·  %s" % Guidance.format_distance(active_dist)
			hint = _objective_action_hint(entry)
			compass_bearings.append(_bearing_to(pos_a))
			compass_ranges.append(active_dist)
			compass_indices.append(str(active_index + 1))
			compass_active = 0
			for j in range(active_index + 1, total):
				if not bool(done_flags[j]):
					var entry_n: Dictionary = _objectives_cache[j] as Dictionary
					var pos_n: Vector3 = entry_n["pos_world"] as Vector3
					compass_bearings.append(_bearing_to(pos_n))
					compass_ranges.append(Vector2(ppos.x - pos_n.x, ppos.z - pos_n.z).length())
					compass_indices.append(str(j + 1))
					break
			markers.append({
				"slot": 0, "pos": pos_a, "primary": true, "danger": danger,
				"text": "%d/%d  %s\n%s" % [active_index + 1, total, name_up, Guidance.format_distance(active_dist)],
			})
		else:
			# All required objectives taken; hold the strongpoint through the counterattack.
			var strong_entry: Dictionary = {}
			var strong_idx: int = total - 1
			for i in range(total):
				var e_s: Dictionary = _objectives_cache[i] as Dictionary
				if str(e_s["kind"]) == "capture_strongpoint":
					strong_entry = e_s
					strong_idx = i
					break
			if strong_entry.is_empty():
				strong_entry = _objectives_cache[total - 1] as Dictionary
			var pos_s: Vector3 = strong_entry["pos_world"] as Vector3
			active_world = pos_s
			active_dist = Vector2(ppos.x - pos_s.x, ppos.z - pos_s.z).length()
			active_index = strong_idx
			zone_radius = float(strong_entry["radius"]) + 0.8
			zone_name = "STRONGPOINT"
			headline = "HOLD THE STRONGPOINT"
			if phase_name == "counterattack":
				var ca: String = str(state.ca_state)
				var total_w: int = _total_waves()
				if ca == "active" and state.ca_deadline_at != null:
					headline = "REPEL WAVE %d/%d" % [mini(int(state.waves_spawned), total_w), total_w]
					sub = "HOLD THE STRONGPOINT  ·  %s LEFT" % _format_time(maxf(0.0, float(state.ca_deadline_at) - float(state.time)))
					danger = true
					hint = "Kill the attackers before they take the strongpoint."
				elif ca == "delay" and state.ca_deadline_at != null:
					sub = "WAVE %d REPELLED  ·  NEXT WAVE %s" % [int(state.waves_repelled), _format_time(maxf(0.0, float(state.ca_deadline_at) - float(state.time)))]
					hint = "Stand by — watch No Man's Land for the next wave."
				elif ca == "warning" and state.ca_deadline_at != null:
					sub = "COUNTERATTACK IN %s  ·  %d WAVES" % [_format_time(maxf(0.0, float(state.ca_deadline_at) - float(state.time))), total_w]
					danger = true
					hint = "Stand to the strongpoint — repel the counterattack."
				else:
					sub = "COUNTERATTACK BROKEN  ·  HOLD FOR RELIEF"
					hint = "Keep the strongpoint until the relief arrives."
			else:
				sub = "COUNTERATTACK IN %s  ·  HOLD IT" % _format_time(_phase_remaining(state))
				hint = "Dig in on the strongpoint. Keep the enemy out of the ring."
			compass_bearings.append(_bearing_to(pos_s))
			compass_ranges.append(active_dist)
			compass_indices.append(str(strong_idx + 1))
			compass_active = 0
			markers.append({
				"slot": 0, "pos": pos_s, "primary": true, "danger": danger,
				"text": "%s\n%s" % [headline, Guidance.format_distance(active_dist)],
			})
	# ---------------- Defense ----------------
	else:
		var threat_flags: Array = []
		var lost_flags: Array = []
		for i in range(total):
			var lost_i: bool = str(node_states[i]) == "lost"
			lost_flags.append(lost_i)
			var ti: Dictionary = threat_infos[i] as Dictionary
			var under_i: bool = (not lost_i) and (
				float(ti.get("capture", 0.0)) > 0.0 or int(ti.get("count", 0)) > 0
			)
			threat_flags.append(under_i)
		var active_idx: int = Guidance.defense_active_index(threat_flags, lost_flags, 0)
		var expected_idx: int = -1
		for i in range(total):
			if bool(lost_flags[i]):
				continue
			if bool((threat_infos[i] as Dictionary).get("presence", false)):
				expected_idx = i
				break
		var predicted_only: bool = false
		var expected_only: bool = false
		if active_idx >= 0 and not bool(threat_flags[active_idx]):
			if expected_idx >= 0:
				active_idx = expected_idx
				predicted_only = true
				expected_only = true
			elif phase_name == "counterattack" and int(state.waves_spawned) < _total_waves():
				var pred_idx: int = _defense_predicted_target_index(int(state.waves_spawned))
				if pred_idx >= 0 and not bool(lost_flags[pred_idx]):
					active_idx = pred_idx
					predicted_only = true
		var active_danger: bool = active_idx >= 0 and bool(threat_flags[active_idx])
		for i in range(total):
			var entry_d: Dictionary = _objectives_cache[i] as Dictionary
			var lost_d: bool = bool(lost_flags[i])
			var th_d: bool = bool(threat_flags[i])
			var st_text: String = "LOST" if lost_d else ("UNDER ATTACK" if th_d else "HELD")
			var prefix_d: String = "×" if lost_d else ("!" if th_d else "✓")
			var tone_d: String = "danger" if (lost_d or th_d) else ("active" if i == active_idx else "done")
			rows.append({
				"text": "%s %d  %s  — %s" % [prefix_d, i + 1, _role_label(str(entry_d["role"])), st_text],
				"tone": tone_d,
			})
		if active_idx >= 0:
			var entry_b: Dictionary = _objectives_cache[active_idx] as Dictionary
			var pos_b: Vector3 = entry_b["pos_world"] as Vector3
			var name_b: String = _role_label(str(entry_b["role"])).to_upper()
			active_world = pos_b
			active_dist = Vector2(ppos.x - pos_b.x, ppos.z - pos_b.z).length()
			headline = "HOLD %s" % name_b
			var radius_b: float = float(entry_b["radius"])
			zone_radius = radius_b + 0.8
			zone_name = name_b
			if active_danger:
				danger = true
				headline = "DEFEND %s" % name_b
				var ti_b: Dictionary = threat_infos[active_idx] as Dictionary
				if float(ti_b.get("capture", 0.0)) > 0.0:
					sub = "ENEMY TAKING THE POINT  ·  %s" % Guidance.format_distance(active_dist)
				else:
					sub = "UNDER ATTACK  ·  %s" % Guidance.format_distance(active_dist)
				hint = "Kill the attackers inside the ring — they breach a point in 3 s."
			elif predicted_only and expected_only:
				danger = true
				sub = "ENEMY CROSSING NML TO THIS POINT  ·  %s" % Guidance.format_distance(active_dist)
				hint = "Move to the ring and stop them before they plant."
			elif predicted_only:
				sub = "NEXT WAVE TARGET  ·  %s" % Guidance.format_distance(active_dist)
				hint = "Stand to this point — the counterattack is coming."
			elif active_dist <= radius_b + 1.2:
				sub = "IN POSITION  ·  KEEP ENEMIES OUT OF THE RING"
				hint = "Hold all three points. Keep enemies out of the rings until relief."
			else:
				sub = "FOLLOW THE BRASS BEACON  ·  %s" % Guidance.format_distance(active_dist)
				hint = "Hold all three points. Keep enemies out of the rings until relief."
			for i in range(total):
				var entry_m: Dictionary = _objectives_cache[i] as Dictionary
				var pos_m: Vector3 = entry_m["pos_world"] as Vector3
				var is_active_m: bool = i == active_idx
				var m_danger: bool = bool(threat_flags[i]) or bool(lost_flags[i]) or (is_active_m and active_danger)
				var status_m: String = "LOST" if bool(lost_flags[i]) else ("UNDER ATTACK" if bool(threat_flags[i]) else "HELD")
				var text_m: String = "%s\n%s" % [_role_label(str(entry_m["role"])).to_upper(), status_m]
				if is_active_m:
					text_m = "%s\n%s" % [_role_label(str(entry_m["role"])).to_upper(), Guidance.format_distance(active_dist)]
				markers.append({
					"slot": i, "pos": pos_m, "primary": is_active_m, "danger": m_danger, "text": text_m,
				})
				compass_bearings.append(_bearing_to(pos_m))
				compass_ranges.append(Vector2(ppos.x - pos_m.x, ppos.z - pos_m.z).length())
				compass_indices.append(str(i + 1))
			compass_active = active_idx
	out["active"] = headline != ""
	out["headline"] = headline
	out["sub"] = sub
	out["hint"] = hint
	out["danger"] = danger
	out["active_world"] = active_world
	out["distance"] = active_dist
	out["rows"] = rows
	out["active_index"] = active_index
	out["compass_bearings"] = compass_bearings
	out["compass_ranges"] = compass_ranges
	out["compass_indices"] = compass_indices
	out["compass_active"] = compass_active
	out["contacts"] = _contact_bearings()
	var p2: Vector2 = Vector2(ppos.x, ppos.z)
	var inside_obj: bool = active_world != Vector3.ZERO and zone_radius > 0.01 and Guidance.in_zone(ppos.x, ppos.z, active_world.x, active_world.z, zone_radius)
	var zone_inside: bool = inside_obj
	var zone_kind: String = zone_kind_override if (inside_obj and zone_kind_override != "") else ("objective" if inside_obj else "")
	var zone_label: String = zone_label_override if (inside_obj and zone_label_override != "") else (("IN OBJECTIVE AREA  ·  %s" % zone_name) if inside_obj else "")
	var zone_danger: bool = inside_obj and danger
	if not inside_obj and mission_kind == "assault" and phase_name in ["barrage", "assault", "counterattack"]:
		if Guidance.in_corridor(ppos.x, ppos.z, _world_own_front.x, _world_own_front.y, _world_enemy_front.x, _world_enemy_front.y, 8.0, 22.0):
			zone_inside = true
			zone_kind = "nml"
			zone_label = "CROSSING NO MAN'S LAND  ·  FOLLOW THE BARRAGE"
			zone_danger = false
	elif not inside_obj and mission_kind == "defense" and phase_name in ["assault", "counterattack"]:
		if Guidance.in_corridor(ppos.x, ppos.z, _world_own_front.x, _world_own_front.y, _world_enemy_front.x, _world_enemy_front.y, 8.0, 22.0):
			zone_inside = true
			zone_kind = "nml"
			zone_label = "IN NO MAN'S LAND  ·  WATCH FOR PROBES"
			zone_danger = false
	for mk_v in markers:
		var mk: Dictionary = mk_v as Dictionary
		if bool(mk.get("primary", false)) and zone_radius > 0.01:
			mk["zone_radius"] = zone_radius
			mk["inside_zone"] = inside_obj
		else:
			mk["zone_radius"] = 0.0
			mk["inside_zone"] = false
	out["zone_inside"] = zone_inside
	out["zone_kind"] = zone_kind
	out["zone_radius"] = zone_radius
	out["zone_label"] = zone_label
	out["zone_danger"] = zone_danger
	out["inside_objective_zone"] = inside_obj
	out["markers"] = markers
	return out


func _project_guidance_pointer(world_pos: Vector3, p_danger: bool, label_text: String, distance_m: float) -> Dictionary:
	if player == null or player.camera == null or not player.camera.is_inside_tree():
		return {}
	if Vector2(player.position.x - world_pos.x, player.position.z - world_pos.z).length() < 1.2:
		return {}
	var cam: Camera3D = player.camera
	var anchor: Vector3 = world_pos + Vector3(0.0, 2.8, 0.0)
	var cam_xf: Transform3D = cam.global_transform
	var local: Vector3 = cam_xf.basis.inverse() * (anchor - cam_xf.origin)
	var in_front: bool = not cam.is_position_behind(anchor)
	var projected: Vector2 = cam.unproject_position(anchor)
	var vsize: Vector2 = get_viewport().get_visible_rect().size
	if vsize.x <= 1.0 or vsize.y <= 1.0:
		vsize = Vector2(1280.0, 720.0)
	var safe: Rect2 = Rect2(436.0, 224.0, maxf(240.0, vsize.x - 436.0 - 70.0), maxf(180.0, vsize.y - 224.0 - 190.0))
	var layout: Dictionary = Guidance.pointer_layout(vsize, safe, local, in_front, projected)
	return {
		"active": true,
		"mode": str(layout["mode"]),
		"pos": layout["pos"] as Vector2,
		"dir": layout["dir"] as Vector2,
		"label": label_text,
		"distance_m": distance_m,
		"distance_text": Guidance.format_distance(distance_m),
		"danger": p_danger,
	}


func _update_waypoints(delta: float) -> void:
	if _waypoint_markers.is_empty() or player == null:
		return
	var cam: Camera3D = player.camera
	var cam_pos: Vector3 = cam.global_position if cam != null and cam.is_inside_tree() else player.eye_world()
	var used: Dictionary = {}
	var specs: Array = _guidance.get("markers", []) as Array
	for spec_v in specs:
		var spec: Dictionary = spec_v as Dictionary
		var slot: int = int(spec.get("slot", 0))
		if slot < 0 or slot >= _waypoint_markers.size():
			continue
		var marker: Node3D = _waypoint_markers[slot] as Node3D
		marker.call(
			"set_objective", spec["pos"] as Vector3, str(spec.get("text", "")),
			bool(spec.get("primary", true)), bool(spec.get("danger", false)),
			float(spec.get("zone_radius", 0.0)), bool(spec.get("inside_zone", false))
		)
		marker.call("advance", delta, cam_pos)
		used[slot] = true
	for i in range(_waypoint_markers.size()):
		if not used.has(i):
			var marker_i: Node3D = _waypoint_markers[i] as Node3D
			marker_i.call("hide_marker")


func _refresh_hud() -> void:
	if hud == null or player == null:
		return
	var hd: Dictionary = player.hd_state()
	var g: Dictionary = _compute_guidance()
	_guidance = g
	var phase_name: String = state.phase()
	var clock_txt: String = "%s  ·  T+%s  ·  MISSION %s LEFT" % [
		str(CLOCK_TEXT_PHASE.get(phase_name, phase_name.to_upper())),
		_format_time(float(state.time)),
		_format_time(state.time_limit_remaining()),
	]
	if phase_name == "relief":
		clock_txt = "RELIEF HANDOVER  ·  REACH THE EXTRACTION POINT"
	var wave_text: String = ""
	if phase_name == "barrage":
		wave_text = "BARRAGE LINE  +%d m  ·  %s TO LIFT" % [int(round(state.barrage_line_m())), _format_time(_phase_remaining(state))]
	elif phase_name == "counterattack":
		var ca: String = str(state.ca_state)
		var total_w: int = _total_waves()
		if ca == "warning" and state.ca_deadline_at != null:
			wave_text = "COUNTERATTACK FORMING  ·  %s  ·  %d WAVES" % [_format_time(maxf(0.0, float(state.ca_deadline_at) - float(state.time))), total_w]
		elif ca == "active" and state.ca_deadline_at != null:
			wave_text = "WAVE %d / %d  ·  HOLD %s" % [mini(int(state.waves_spawned), total_w), total_w, _format_time(maxf(0.0, float(state.ca_deadline_at) - float(state.time)))]
		elif ca == "delay" and state.ca_deadline_at != null:
			wave_text = "WAVE %d REPELLED  ·  NEXT WAVE %s" % [int(state.waves_repelled), _format_time(maxf(0.0, float(state.ca_deadline_at) - float(state.time)))]
		elif ca == "done":
			wave_text = "COUNTERATTACK BROKEN"
	elif phase_name == "assault" and mission_kind == "defense":
		var active_probes: int = 0
		for rec_v in enemies:
			var rec: Dictionary = rec_v as Dictionary
			if bool(rec.get("alive", false)):
				active_probes += 1
		wave_text = "PROBE ATTACK  ·  %s  ·  %d HOSTILES IN NML" % [_format_time(maxf(0.0, float(_phase_remaining(state)))), active_probes]
	elif phase_name == "assault":
		wave_text = "PHASE TIME  %s" % _format_time(maxf(0.0, float(_phase_remaining(state))))
	elif phase_name == "prep" or phase_name == "consolidate":
		wave_text = "PHASE TIME  %s" % _format_time(maxf(0.0, float(_phase_remaining(state))))
	elif phase_name == "relief":
		wave_text = "EXTRACTION READY  ·  REAR STAGING AID POST"
	var ammo_text: String = "%d / %d" % [int(hd["rounds"]), int(hd["reserve_ammo"])]
	var weapon_name: String = "SMLE No.1 MkIII" if player.weapon_id == "smle_no1_mk3" else "Gewehr 98"
	var reserve_text: String = "%s  ·  Grenades %d" % [weapon_name, int(hd["grenades"])]
	var wstate: String = str(hd["weapon_state"])
	var state_txt: String = "HIP"
	if bool(hd["downed"]):
		state_txt = "DOWN — BLEED %.0fs" % float(hd["bleed_timer"])
	elif bool(hd["traversing"]):
		state_txt = "CLIMBING"
	elif wstate == "reload":
		state_txt = "RELOADING  %s" % str(hd["reload_phase"]).to_upper()
	elif wstate == "bolt_cycle":
		state_txt = "BOLT CYCLE"
	elif wstate == "fire":
		state_txt = "FIRING"
	elif wstate == "sprint" or wstate == "sprint_enter" or wstate == "sprint_out":
		state_txt = "DOUBLE-TIME"
	elif wstate == "bayonet":
		state_txt = "BAYONET"
	elif wstate == "grenade":
		state_txt = "GRENADE"
	elif float(hd["aim_blend"]) > 0.5:
		state_txt = "AIMING"
	if int(hd["rounds"]) == 0 and state_txt == "HIP":
		state_txt = "EMPTY — R TO RELOAD"
	var status_parts: Array = []
	if bool(hd["downed"]):
		status_parts.append("DOWN — BLEED-OUT %.1fs" % float(hd["bleed_timer"]))
	else:
		status_parts.append("CROUCH" if str(hd["stance"]) == "crouch" else ("DOUBLE-TIME" if bool(hd["sprinting"]) else "STAND"))
		if bool(hd["sprinting"]):
			status_parts.append("STAMINA %d" % int(round(float(hd["stamina"]))))
		else:
			var max_st: float = maxf(1.0, float(hd["max_stamina"]))
			var block_reason: String = str(hd.get("sprint_block", ""))
			if float(hd["stamina"]) < max_st * 0.25 or block_reason == "cooldown" or block_reason == "exhausted":
				status_parts.append("WINDED %d" % int(round(float(hd["stamina"]))))
	var guide: Dictionary = {}
	if bool(g.get("active", false)) and not bool(hd["downed"]) and not mission_finished and not bool(g.get("inside_objective_zone", false)):
		guide = _project_guidance_pointer(
			g["active_world"] as Vector3,
			bool(g.get("danger", false)),
			str(g.get("headline", "")),
			float(g.get("distance", 0.0))
		)
	hud.refresh({
		"phase_label": "%s  ·  %s" % [str(mission_raw.get("name", mission_id)).to_upper(), str(SIDE_LABELS.get(player_side, "")).to_upper()],
		"objective_headline": str(g.get("headline", "")),
		"objective_sub": str(g.get("sub", "")),
		"objective_hint": str(g.get("hint", "")),
		"objective_danger": bool(g.get("danger", false)),
		"checklist_rows": g.get("rows", []),
		"optional_text": str(g.get("optional_text", "")),
		"optional_done": bool(g.get("optional_done", false)),
		"clock_text": clock_txt,
		"wave_text": wave_text,
		"ammo_text": ammo_text,
		"reserve_text": reserve_text,
		"weapon_state_text": state_txt,
		"status_text": "  ·  ".join(status_parts),
		"health": float(hd["health"]),
		"max_health": float(hd["max_health"]),
		"stamina": float(hd["stamina"]),
		"max_stamina": float(hd["max_stamina"]),
		"bearing_deg": fposmod(-rad_to_deg(player.yaw), 360.0),
		"objective_bearings": g.get("compass_bearings", []),
		"objective_ranges": g.get("compass_ranges", []),
		"objective_indices": g.get("compass_indices", []),
		"compass_active_index": int(g.get("compass_active", 0)),
		"contact_bearings": g.get("contacts", []),
		"guide": guide,
		"zone_inside": bool(g.get("zone_inside", false)),
		"zone_label": str(g.get("zone_label", "")),
		"zone_danger": bool(g.get("zone_danger", false)),
		"downed": bool(hd["downed"]),
		"bleed_timer": float(hd.get("bleed_timer", 0.0)),
		"kills": kills + garrison_kills,
		"low_ammo": int(hd.get("rounds", 0)) <= 2 and int(hd.get("reserve_ammo", 0)) > 0,
		"empty_ammo": int(hd.get("rounds", 0)) == 0,
	})


func _bearing_to(pos: Vector3) -> float:
	var dx: float = pos.x - player.position.x
	var dz: float = pos.z - player.position.z
	return fposmod(rad_to_deg(atan2(dx, -dz)), 360.0)


func _phase_remaining(state_ref: RefCounted) -> float:
	var plan: Array = state_ref.mission.get("phase_plan", []) as Array
	var idx: int = int(state_ref.phase_index)
	if idx < 0 or idx >= plan.size():
		return 0.0
	var spec: Dictionary = plan[idx] as Dictionary
	var trigger: Variant = spec.get("trigger", null)
	var dur: Variant = spec.get("duration_seconds", null)
	if trigger != null and str(trigger) == "barrage_lift":
		return maxf(0.0, state_ref.barrage_lift_time_seconds() - state_ref.phase_elapsed())
	if trigger != null and str(trigger) == "objectives_complete":
		var max_s: Variant = spec.get("max_seconds", null)
		if max_s != null:
			return maxf(0.0, float(max_s) - state_ref.phase_elapsed())
		return 0.0
	if dur != null:
		return maxf(0.0, float(dur) - state_ref.phase_elapsed())
	return 0.0


func _unhandled_input(event: InputEvent) -> void:
	if not ready_done:
		return
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var key: int = (event as InputEventKey).physical_keycode
		if key == KEY_ESCAPE:
			if mission_finished:
				if not probe_mode and not flow_mode:
					get_tree().quit(0)
			elif player != null and player.interactive and DisplayServer.get_name() != "headless":
				if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				else:
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			get_viewport().set_input_as_handled()
	if mission_finished and event is InputEventMouseButton and (event as InputEventMouseButton).pressed and not probe_mode and not flow_mode:
		get_tree().quit(0)


func get_mission_state() -> Dictionary:
	return get_snapshot()


func apply_snapshot(snapshot: Dictionary) -> bool:
	return restore_snapshot(snapshot)


func validate_remote_action(peer_id: int, action: Dictionary) -> Dictionary:
	# Host-authoritative validation hook for a future ENet mission layer. Solo
	# play drives the local player directly; this validates and reports reasons
	# without mutating state so a host can reject remote actions consistently.
	if mission_finished:
		return {"ok": false, "reason": "mission_finished", "peer_id": peer_id}
	var action_name: String = str(action.get("action", ""))
	if action_name not in ["move", "look", "fire", "reload", "ads", "sprint", "crouch", "interact", "grenade", "melee", "traverse", "revive", "jump"]:
		return {"ok": false, "reason": "unknown_action", "peer_id": peer_id}
	if player == null or not player.is_alive():
		if action_name != "revive":
			return {"ok": false, "reason": "player_down", "peer_id": peer_id}
	if action_name == "interact" and state.active != null:
		return {"ok": false, "reason": "busy", "peer_id": peer_id}
	if action_name == "fire" and not bool(player.last_snapshot.get("can_fire", false)):
		return {"ok": false, "reason": "cannot_fire", "peer_id": peer_id}
	return {"ok": true, "reason": "", "peer_id": peer_id, "action": action_name}


func _projectile_specs() -> Array:
	var out: Array = []
	for p_v in _projectiles:
		var p: Dictionary = p_v as Dictionary
		if not bool(p.get("active", false)):
			continue
		var pos: Vector3 = p["pos"] as Vector3
		var vel: Vector3 = p["vel"] as Vector3
		out.append({
			"id": int(p["id"]),
			"pos": [pos.x, pos.y, pos.z],
			"vel": [vel.x, vel.y, vel.z],
			"age": float(p["age"]),
			"distance": float(p["distance"]),
			"weapon_id": str(p["weapon_id"]),
			"kind": str(p["kind"]),
			"side": str(p["side"]),
			"shooter_id": int(p["shooter_id"]),
			"damage": float(p["damage"]),
			"is_pistol": bool(p["is_pistol"]),
			"whiz": bool(p["whiz"]),
			"lifetime": float(p["lifetime"]),
			"range": float(p["range"]),
			"gravity": float(p["gravity"]),
			"drag": float(p["drag"]),
		})
	return out


func _restore_projectiles_from_snapshot(specs: Array) -> void:
	for p_v in _projectiles:
		var p: Dictionary = p_v as Dictionary
		p["active"] = false
	var cursor: int = 0
	for spec_v in specs:
		if cursor >= _projectiles.size():
			break
		var spec: Dictionary = spec_v as Dictionary
		var p: Dictionary = _projectiles[cursor] as Dictionary
		var pos_a: Array = spec.get("pos", [0.0, 0.0, 0.0]) as Array
		var vel_a: Array = spec.get("vel", [0.0, 0.0, 0.0]) as Array
		p["active"] = true
		p["id"] = int(spec.get("id", 0))
		p["pos"] = Vector3(float(pos_a[0]), float(pos_a[1]), float(pos_a[2]))
		p["vel"] = Vector3(float(vel_a[0]), float(vel_a[1]), float(vel_a[2]))
		p["age"] = float(spec.get("age", 0.0))
		p["distance"] = float(spec.get("distance", 0.0))
		p["weapon_id"] = str(spec.get("weapon_id", "smle_no1_mk3"))
		p["kind"] = str(spec.get("kind", "player"))
		p["side"] = str(spec.get("side", ""))
		p["shooter_id"] = int(spec.get("shooter_id", 0))
		p["damage"] = float(spec.get("damage", 0.0))
		p["is_pistol"] = bool(spec.get("is_pistol", false))
		p["whiz"] = bool(spec.get("whiz", false))
		p["lifetime"] = float(spec.get("lifetime", 1.5))
		p["range"] = float(spec.get("range", 760.0))
		p["gravity"] = float(spec.get("gravity", 9.81))
		p["drag"] = float(spec.get("drag", 0.35))
		cursor += 1


func _route_to_snapshot(route: Array) -> Array:
	var out: Array = []
	for wp_v in route:
		var wp: Vector2 = wp_v as Vector2
		out.append([snappedf(wp.x, 0.001), snappedf(wp.y, 0.001)])
	return out


func get_snapshot() -> Dictionary:
	if not ready_done or state == null:
		return {}
	var enemy_specs: Array = []
	for rec_v in enemies:
		var rec: Dictionary = rec_v as Dictionary
		if not bool(rec.get("alive", false)):
			continue
		var actor: Node3D = rec["actor"] as Node3D
		if actor == null or not is_instance_valid(actor):
			continue
		enemy_specs.append({
			"side": str(rec["side"]),
			"role": str(rec["role"]),
			"pos": [actor.position.x, actor.position.y, actor.position.z],
			"yaw": float(rec["aim_yaw"]),
			"health": float(rec["health"]),
			"group": str(rec["group"]),
			"state": str(rec["state"]),
			"target_role": str(rec.get("target_role", "")),
			"target_node": str(rec.get("target_node", "")),
			"lane": str(rec.get("lane", "")),
			"wave_index": int(rec.get("wave_index", -1)),
			"route": _route_to_snapshot(rec.get("route", []) as Array),
			"route_i": int(rec.get("route_i", 0)),
			"alert": bool(rec.get("alert", false)),
			"discovered": bool(rec.get("discovered", false)),
			"alert_timer": float(rec.get("alert_timer", 0.0)),
			"awareness_t": float(rec.get("awareness_t", 0.0)),
			"aim_t": float(rec.get("aim_t", 0.0)),
			"shots_at_target": int(rec.get("shots_at_target", 0)),
			"suppressed_t": float(rec.get("suppressed_t", 0.0)),
			"lost_los_t": float(rec.get("lost_los_t", 0.0)),
			"fire_cd": float(rec.get("fire_cd", 0.0)),
			"capture_t": float(rec.get("capture_t", 0.0)),
			"crouch": float(rec.get("crouch", 0.0)),
			"home_yaw": float(rec.get("home_yaw", 0.0)),
			"move_speed": float(rec.get("move_speed", 0.0)),
			"last_seen": [float((rec.get("last_seen", Vector3.ZERO) as Vector3).x), float((rec.get("last_seen", Vector3.ZERO) as Vector3).y), float((rec.get("last_seen", Vector3.ZERO) as Vector3).z)],
		})
	var extras: Dictionary = {
		"probe_index": _probe_index,
		"probe_spawned": _probe_spawned,
		"kills": kills,
		"shots_hit": shots_hit,
		"mission_elapsed": mission_elapsed,
		"rng_ai": _rng_ai.state,
		"rng_combat": _rng_combat.state,
		"rng_vfx": _rng_vfx.state,
		"sound_seq": _sound_seq,
		"enemies": enemy_specs,
		"player_gunfire_alert_t": _player_gunfire_alert_t,
		"briefing_done": _briefing_done,
		"wave_meta": _wave_meta.duplicate(true),
		"finished": mission_finished,
		"result": result.duplicate(true),
		"barrage_emit_accum": _barrage_emit_accum,
		"barrage_audio_accum": _barrage_audio_accum,
		"atmos_artillery_next_s": _atmos_artillery_next_s,
		"atmos_battle_next_s": _atmos_battle_next_s,
		"atmos_seq": _atmos_seq,
		"atmos_artillery_played": _atmos_artillery_played,
		"atmos_battle_played": _atmos_battle_played,
		"atmos_last_event": _atmos_last_event,
		"was_bayonet_window": _was_bayonet_window,
		"interact_hold_consumed": _interact_hold_consumed,
		"mission_enemy_shots": mission_enemy_shots,
		"mission_enemy_hits": mission_enemy_hits,
		"mission_enemy_near_misses": mission_enemy_near_misses,
		"garrison_kills": garrison_kills,
		"incoming_hit_time": _incoming_hit_time,
		"incoming_same_time_damage": _incoming_same_time_damage,
		"projectile_cursor": _projectile_cursor,
		"projectile_id_next": _projectile_id_next,
		"projectiles_spawned_total": projectiles_spawned_total,
		"extraction_inside": _extraction_inside,
		"projectiles": _projectile_specs(),
		"ambient": ambient.call("get_snapshot") if ambient != null and is_instance_valid(ambient) and ambient.has_method("get_snapshot") else {},
	}
	var player_snap: Dictionary = player.get_player_snapshot()
	return Rules.mission_snapshot(mission_id, player_side, seed_value, state.snapshot(), player_snap, extras)


func restore_snapshot(snapshot: Dictionary) -> bool:
	if not ready_done:
		return false
	var err: String = Rules.validate_mission_snapshot(snapshot)
	if err != "":
		push_error("trench mission restore failed: %s" % err)
		return false
	if str(snapshot.get("mission_id", "")) != mission_id or str(snapshot.get("player_side", "")) != player_side:
		push_error("trench mission snapshot mission/side mismatch")
		return false
	var sector_snap: Dictionary = snapshot["sector"] as Dictionary
	var restored: Variant = WW1SectorRules.sector_state_from_snapshot(sector_snap, state.sector, state.mission)
	if typeof(restored) == TYPE_DICTIONARY and (restored as Dictionary).has("error"):
		push_error("trench mission sector restore failed: %s" % str((restored as Dictionary)["error"]))
		return false
	state = restored as RefCounted
	var extras: Dictionary = snapshot.get("extras", {}) as Dictionary
	for rec_v in enemies:
		var rec: Dictionary = rec_v as Dictionary
		var actor: Node3D = rec.get("actor", null) as Node3D
		if actor != null and is_instance_valid(actor):
			actor.queue_free()
	enemies.clear()
	next_enemy_id = 1
	_kills_reset(int(extras.get("kills", 0)))
	shots_hit = int(extras.get("shots_hit", 0))
	_probe_index = int(extras.get("probe_index", 0))
	_probe_spawned = int(extras.get("probe_spawned", 0))
	mission_elapsed = float(extras.get("mission_elapsed", 0.0))
	_sound_seq = int(extras.get("sound_seq", 0))
	_player_gunfire_alert_t = float(extras.get("player_gunfire_alert_t", 0.0))
	_briefing_done = bool(extras.get("briefing_done", true))
	_wave_meta = (extras.get("wave_meta", {}) as Dictionary).duplicate(true)
	_barrage_emit_accum = float(extras.get("barrage_emit_accum", 0.0))
	_barrage_audio_accum = float(extras.get("barrage_audio_accum", 0.0))
	_atmos_artillery_next_s = float(extras.get("atmos_artillery_next_s", _atmos_artillery_next_s))
	_atmos_battle_next_s = float(extras.get("atmos_battle_next_s", _atmos_battle_next_s))
	_atmos_seq = int(extras.get("atmos_seq", _atmos_seq))
	_atmos_artillery_played = int(extras.get("atmos_artillery_played", _atmos_artillery_played))
	_atmos_battle_played = int(extras.get("atmos_battle_played", _atmos_battle_played))
	_atmos_last_event = str(extras.get("atmos_last_event", _atmos_last_event))
	_was_bayonet_window = bool(extras.get("was_bayonet_window", false))
	_interact_hold_consumed = bool(extras.get("interact_hold_consumed", false))
	mission_enemy_shots = int(extras.get("mission_enemy_shots", 0))
	mission_enemy_hits = int(extras.get("mission_enemy_hits", 0))
	mission_enemy_near_misses = int(extras.get("mission_enemy_near_misses", 0))
	garrison_kills = int(extras.get("garrison_kills", 0))
	_incoming_hit_time = float(extras.get("incoming_hit_time", -1.0))
	_incoming_same_time_damage = float(extras.get("incoming_same_time_damage", 0.0))
	_projectile_cursor = int(extras.get("projectile_cursor", 0))
	_projectile_id_next = int(extras.get("projectile_id_next", 1))
	projectiles_spawned_total = int(extras.get("projectiles_spawned_total", 0))
	_extraction_inside = bool(extras.get("extraction_inside", false))
	_restore_projectiles_from_snapshot(extras.get("projectiles", []) as Array)
	if fx != null and fx.has_method("clear_projectile_trails"):
		fx.clear_projectile_trails()
	if ambient != null and is_instance_valid(ambient) and ambient.has_method("restore_snapshot"):
		ambient.call("restore_snapshot", extras.get("ambient", {}) as Dictionary)
	mission_finished = false
	result = {}
	_result_panel_shown = false
	player.restore_from_snapshot(snapshot["player"] as Dictionary)
	for spec_v in (extras.get("enemies", []) as Array):
		var spec: Dictionary = spec_v as Dictionary
		var pos_arr: Array = spec.get("pos", [0.0, 0.0, 0.0]) as Array
		var feet: Vector3 = Vector3(float(pos_arr[0]), float(pos_arr[1]), float(pos_arr[2]))
		var rec: Dictionary = _spawn_enemy(
			str(spec.get("side", enemy_side)), str(spec.get("role", "rifleman")), feet, float(spec.get("yaw", 0.0)),
			str(spec.get("group", "defender")),
			{
				"state": str(spec.get("state", "hold")),
				"target_role": str(spec.get("target_role", "")),
				"target_node": str(spec.get("target_node", "")),
				"lane": str(spec.get("lane", "")),
				"wave_index": int(spec.get("wave_index", -1)),
				"route": spec.get("route", []) as Array,
				"route_i": int(spec.get("route_i", 0)),
			}
		)
		if not rec.is_empty():
			rec["health"] = clampf(float(spec.get("health", rec["max_health"])), 1.0, float(rec["max_health"]))
			rec["alert"] = bool(spec.get("alert", false))
			rec["discovered"] = bool(spec.get("discovered", false))
			rec["alert_timer"] = float(spec.get("alert_timer", 0.0))
			rec["awareness_t"] = float(spec.get("awareness_t", 0.0))
			rec["aim_t"] = float(spec.get("aim_t", 0.0))
			rec["shots_at_target"] = int(spec.get("shots_at_target", 0))
			rec["suppressed_t"] = float(spec.get("suppressed_t", 0.0))
			rec["lost_los_t"] = float(spec.get("lost_los_t", 0.0))
			rec["fire_cd"] = float(spec.get("fire_cd", 0.0))
			rec["capture_t"] = float(spec.get("capture_t", 0.0))
			rec["crouch"] = float(spec.get("crouch", 0.0))
			rec["home_yaw"] = float(spec.get("home_yaw", float(spec.get("yaw", 0.0))))
			rec["move_speed"] = float(spec.get("move_speed", 0.0))
			var ls: Array = spec.get("last_seen", [feet.x, feet.y, feet.z]) as Array
			rec["last_seen"] = Vector3(float(ls[0]), float(ls[1]), float(ls[2]))
	# Restore RNG state after deterministic re-spawn so future rolls replay exactly.
	_rng_ai.state = int(extras.get("rng_ai", _rng_ai.state))
	_rng_combat.state = int(extras.get("rng_combat", _rng_combat.state))
	_rng_vfx.state = int(extras.get("rng_vfx", _rng_vfx.state))
	_refresh_wire_open_states_from_state()
	_build_objective_cache()
	_rebuild_extraction_anchor()
	if hud != null and hud.has_method("hide_result"):
		hud.call("hide_result")
	_last_phase = ""
	_refresh_hud()
	_update_waypoints(0.0)
	return true


func _kills_reset(value: int) -> void:
	kills = maxi(0, value)


func _exit_tree() -> void:
	var rt: Node = _audio_runtime()
	if rt != null:
		rt.stop_all_voices()
		rt.clear_delayed_events()
		rt.stop_detail_emitters()
	if player != null and is_instance_valid(player):
		player.shutdown()
	if ambient != null and is_instance_valid(ambient):
		ambient.call("shutdown")
		ambient.queue_free()
		ambient = null
	for rec_v in enemies:
		var rec: Dictionary = rec_v as Dictionary
		var actor: Node3D = rec.get("actor", null) as Node3D
		if actor != null and is_instance_valid(actor):
			actor.queue_free()
	enemies.clear()
	for key in templates.keys():
		var t: Variant = templates[key]
		if t is Node and is_instance_valid(t as Node):
			var tn: Node = t as Node
			if not tn.is_inside_tree():
				tn.call_deferred("free")
	templates.clear()
