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
const Rules = preload("res://game/src/rules/ww1_trench_mission_rules.gd")

const SECTOR_PATH := "res://game/data/ww1/sector_ancre_juniper.json"
const MISSIONS_PATH := "res://game/data/ww1/missions_ww1.json"
const ENEMIES_PATH := "res://game/data/enemies.json"
const ROLES_PATH := "res://game/data/ww1/roles_ww1.json"
const LIBRARY_PATH := "res://game/assets/ww1/animations/ww1_animation_library.res"
const GRIP_PATH := "res://game/assets/ww1/characters/grip_poses.json"
const CHAR_DIR := "res://game/assets/ww1/characters/"
const WEAPON_DIR := "res://game/assets/ww1/weapons/"
const MISSION_IDS := ["ww1_over_the_top", "ww1_stand_to"]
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
	"prep": ["STAND TO", "Reconnoitre the line"],
	"barrage": ["ZERO HOUR", "Creeping barrage away"],
	"assault": ["OVER THE TOP", "Keep close behind the fire"],
	"consolidate": ["CONSOLIDATE", "Dig in and watch No Man's Land"],
	"counterattack": ["COUNTERATTACK", "Stand to the parapet"],
	"relief": ["RELIEF", "Hand over the line"],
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
var enemy_root: Node3D
var hud: CanvasLayer
var grip_doc: Dictionary = {}
var library: AnimationLibrary
var templates: Dictionary = {}

var enemies: Array = []
var next_enemy_id: int = 1
var kills: int = 0
var shots_hit: int = 0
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
var _probe_index: int = 0
var _probe_spawned: int = 0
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
	# Runtime start at the side's dressed hero fire bay (revetments, sandbags,
	# fire-step boards, duckboards, supplies and ladder in view) instead of the
	# sparse rear communication trench; the sector spawn anchor remains the
	# rules fallback.
	var hero_anchor_id: String = "british_front_bay_2" if player_side == Rules.SIDE_BRITISH else "german_front_bay_2"
	var spawn2 := Vector2.ZERO
	var facing_yaw: float = WW1TerrainField.view_yaw_deg_for_side(player_side)
	var placed_hero: bool = false
	if anchors.has(hero_anchor_id):
		var hero_pos: Array = (anchors[hero_anchor_id] as Dictionary).get("pos", [0.0, 0.0, 0.0]) as Array
		spawn2 = Vector2(float(hero_pos[0]), float(hero_pos[2]))
		facing_yaw = 90.0 if player_side == Rules.SIDE_BRITISH else -90.0
		if field.capsule_standable(spawn2.x, spawn2.y):
			placed_hero = true
		else:
			for attempt in range(8):
				var off_h: Vector2 = Vector2(cos(float(attempt) * 0.8), sin(float(attempt) * 0.8)) * (0.35 + 0.25 * float(attempt))
				if field.capsule_standable(spawn2.x + off_h.x, spawn2.y + off_h.y):
					spawn2 += off_h
					placed_hero = true
					break
	if not placed_hero:
		var anchor: Dictionary = state.spawn_anchor()
		var anchor_pos: Array = anchor.get("pos", [0.0, 130.0]) as Array
		spawn2 = Rules.player_to_world(float(anchor_pos[0]), float(anchor_pos[1]), player_side, anchor_side)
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
	facing_yaw = fposmod(facing_yaw, 360.0)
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

	_setup_ambient()
	if mission_kind == "assault":
		_spawn_initial_defenders()
	_probe_index = 0
	_refresh_phase_visuals(true)
	player.teleport_to(spawn_feet, facing_yaw)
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


func _start_background_template_load() -> void:
	if _background_loading:
		return
	_background_loading = true
	_load_background_templates_async()


func _load_background_templates_async() -> void:
	var folder: String = str(Rules.FACTION_FOLDER[enemy_side])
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
	var folder: String = str(Rules.FACTION_FOLDER[enemy_side])
	for lod in [0, 1, 2]:
		_ensure_template("char_%s_%d" % [folder, lod])
	_ensure_template("weapon_%s" % _enemy_visual_weapon())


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


func _setup_ambient() -> void:
	var rt: Node = _audio_runtime()
	if rt == null or _ambient_set:
		return
	var weather: String = str(mission_raw.get("weather", "overcast"))
	var profile: Dictionary = {
		"ambience.wind_open": 0.42 if weather == "mist" else 0.55,
		"ambience.wind_trench": 0.35,
		"ambience.distant_battle": 0.40 + (0.12 if player_side == Rules.SIDE_GERMAN else 0.0),
		"ambience.rain": 0.0,
		"ambience.distant_rumble": 0.22,
	}
	rt.set_ambient_profile(profile, true)
	_detail_emitters = []
	var defs: Array = [
		{"id": "drip_front", "event_id": "detail.drip", "anchor": "british_front_line", "interval_s": 5.2},
		{"id": "creak_support", "event_id": "detail.wood_creak", "anchor": "british_support_trench", "interval_s": 7.5},
		{"id": "rat_trench", "event_id": "detail.rat", "anchor": "german_front_traverse", "interval_s": 6.4},
		{"id": "telephone_aid", "event_id": "detail.field_telephone", "anchor": "aid_post_dugout", "interval_s": 11.0},
	]
	for def_v in defs:
		var def: Dictionary = def_v as Dictionary
		var a: Dictionary = anchors.get(str(def["anchor"]), {}) as Dictionary
		if a.is_empty():
			continue
		var pos_a: Array = a.get("pos", [0.0, 3.0, 0.0]) as Array
		var p: Vector3 = Vector3(float(pos_a[0]), float(pos_a[1]) + 0.9, float(pos_a[2]))
		_detail_emitters.append({
			"id": str(def["id"]),
			"event_id": str(def["event_id"]),
			"position": p,
			"interval_s": float(def["interval_s"]),
		})
	if rt.has_method("set_detail_emitters"):
		rt.set_detail_emitters(_detail_emitters, player.eye_world())
	_ambient_set = true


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
	return rt.play_event(event_id, {"seed": (seed_value * 17 + _sound_seq * 7919) & 0x7FFFFFFF, "gain_db": gain_db})


func _play_3d(event_id: String, pos: Vector3, gain_db: float = 0.0, mechanical: bool = false) -> Dictionary:
	var rt: Node = _audio_runtime()
	if rt == null:
		return {"played": false, "reason": "audio_unavailable"}
	_sound_seq += 1
	var opts: Dictionary = {
		"seed": (seed_value * 23 + _sound_seq * 104729) & 0x7FFFFFFF,
		"gain_db": gain_db,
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
		"alert": false,
		"alert_timer": 0.0,
		"aim_t": 0.0,
		"fire_cd": _rng_ai.randf_range(0.4, 1.6),
		"capture_t": 0.0,
		"move_speed": 0.0,
		"crouch": float(extra.get("crouch", 0.30 if group == "defender" else 0.0)),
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
				if field.capsule_standable(cand.x, cand.y) and field.slope_deg(cand.x, cand.y) <= 40.0:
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
					if field.capsule_standable(cand2.x, cand2.y) and field.slope_deg(cand2.x, cand2.y) <= 40.0:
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
			{"state": "advance", "lane": lane_id, "wave_index": wave_index, "target_role": target_role, "target_node": target_node_id}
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
			{"state": "advance", "lane": str(lane.get("id", "")), "target_role": target_role, "target_node": str(target_node.get("id", ""))}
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
		for key in ["fire", "reload", "grenade", "melee", "crouch_toggle", "jump"]:
			_virtual_input[key] = false
		_virtual_input["look"] = Vector2.ZERO
	_update_melee_window()
	_update_interaction(delta)
	_update_barrage(delta)
	_update_probe_spawns()
	_update_enemies(delta)
	_update_grenades(delta)
	if fx != null:
		fx.advance(delta)
	var rt: Node = _audio_runtime()
	if rt != null and rt.has_method("update_detail_emitters"):
		rt.update_detail_emitters(player.eye_world(), delta)
	_refresh_hud()
	hud.advance(delta)


func _update_phase_logic(_delta: float) -> void:
	if state.phase() == "counterattack" and state.ca_state == "done":
		_remove_enemies_of_group("wave")


func _phase_banner(phase_name: String) -> Array:
	if mission_kind == "assault":
		match phase_name:
			"prep":
				return ["OVER THE TOP", "Zero hour in %s" % _format_time(_phase_remaining(state))]
			"barrage":
				return ["ZERO HOUR", "Creeping barrage away - keep behind it"]
			"assault":
				return ["OVER THE TOP", "Clear the bays, dugout and strongpoint"]
			"consolidate":
				return ["CONSOLIDATE", "Dig in - counterattack expected"]
			"counterattack":
				return ["COUNTERATTACK", "Stand to the parapet"]
			"relief":
				return ["RELIEF", "Handover in %s" % _format_time(state.relief_remaining())]
	else:
		match phase_name:
			"prep":
				return ["STAND TO", "Watch No Man's Land - attack expected"]
			"assault":
				return ["PROBE ATTACK", "Enemy parties crossing No Man's Land"]
			"consolidate":
				return ["STAND TO", "Resupply - the main attack is coming"]
			"counterattack":
				return ["COUNTERATTACK", "Hold the line"]
			"relief":
				return ["RELIEF", "Handover in %s" % _format_time(state.relief_remaining())]
	return [phase_name.to_upper(), ""]


func _on_phase_entered(phase_name: String, initial: bool) -> void:
	_last_phase = phase_name
	var banner: Array = _phase_banner(phase_name)
	var title: String = str(banner[0])
	var sub: String = str(banner[1])
	if initial and not _briefing_done:
		_briefing_done = true
		if not _no_briefing:
			hud.show_briefing(_briefing_title(), _briefing_body(), _controls_text(), 8.0)
			hud.show_banner(title, sub, 11.5)
		else:
			hud.show_banner(title, sub, 4.4)
		_play_2d("ui.paper.rustle", -5.0)
		return
	hud.show_banner(title, sub, 3.6)
	_play_2d("ui.field_telephone", -6.0)
	if phase_name == "barrage":
		_play_3d("artillery.fire", _world_own_front_3d() + Vector3(0.0, 0.0, 0.0), -2.0)
	if phase_name == "assault" and mission_kind == "defense":
		_probe_index = 0
		_probe_spawned = 0
		_play_3d("artillery.fire", _world_enemy_front_3d(), -4.0)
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
	if mission_kind == "assault":
		return (
			"Zero hour approaches. Follow the creeping barrage across No Man's Land: " +
			"clear the fire bays, bomb the dugout, take the strongpoint, then hold it " +
			"against the counterattack until relief. Wounds do not heal."
		)
	return (
		"Dawn stand-to on the Juniper line. Hold Fire Bay I, the traverse and the " +
		"strongpoint through enemy probes and counterattack waves until relief. " +
		"Yield the line and the contract is lost; wounds do not heal."
	)


func _controls_text() -> String:
	return "WASD move · Mouse look · Space jump · Shift double-time · C/Ctrl crouch · RMB aim · LMB fire · R reload · G grenade · V bayonet · E interact · Esc release mouse"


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
				hud.show_banner("%s CLEARED" % _role_label(role).to_upper(), "", 2.6)
				_play_2d("ui.metal.click", -5.0)
				hud.show_hit_marker()
			"node_captured":
				_interact_hold_consumed = true
				var role2: String = str(data.get("role", ""))
				hud.show_banner("%s TAKEN" % _role_label(role2).to_upper(), "Hold it", 3.0)
				_play_2d("ui.field_telephone", -5.0)
				_refresh_wire_open_states()
			"dugout_charge_planted":
				_interact_hold_consumed = true
				hud.show_banner("CHARGE PLANTED", "Fuse lit — clear the dugout", 2.6)
				_play_2d("ui.metal.click", -4.0)
			"dugout_detonated":
				_interact_hold_consumed = true
				_on_dugout_detonated(str(data.get("dugout_id", "")))
			"counterattack_warning":
				var waves: int = int(data.get("waves", 1))
				hud.show_banner("COUNTERATTACK IMMINENT", "%d waves forming up — stand to" % waves, 3.8)
				_play_2d("ui.field_telephone", -3.0)
				_play_red_flare_fx()
			"wave_spawned":
				_spawn_wave_from_event(data)
				var idx: int = int(data.get("index", 0))
				var total_waves: int = _total_waves()
				hud.show_banner("COUNTERATTACK — WAVE %d/%d" % [idx + 1, total_waves], "%d strong coming across No Man's Land" % int(data.get("size", 0)), 3.2)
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
				hud.show_banner("RELIEF ARRIVING", "Hand over the line", 3.6)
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
	hud.show_banner("DUGOUT DESTROYED", "", 3.0)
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
	_play_3d("artillery.fire", _ground_pos_2(base_world), -4.0)


func _update_barrage(delta: float) -> void:
	if state.phase() != "barrage" or not state.barrage_active():
		return
	var line_m: float = state.barrage_line_m()
	var center_rules: Vector2 = _own_front_rules + _attack_dir_rules * line_m
	var center_world: Vector2 = _rules_to_world_2(center_rules)
	var perp: Vector2 = Vector2(-_world_attack_dir.y, _world_attack_dir.x)
	_barrage_emit_accum += delta
	var emit_interval: float = 0.12
	while _barrage_emit_accum >= emit_interval:
		_barrage_emit_accum -= emit_interval
		for k in range(2):
			var lateral: float = _rng_vfx.randf_range(-108.0, 108.0)
			var ahead: float = _rng_vfx.randf_range(-2.5, 5.0)
			var p2: Vector2 = center_world + _world_attack_dir * ahead + perp * lateral
			p2.x = clampf(p2.x, Rules.ARENA_MIN_X, Rules.ARENA_MAX_X)
			p2.y = clampf(p2.y, Rules.ARENA_MIN_Z, Rules.ARENA_MAX_Z)
			var pos: Vector3 = Vector3(p2.x, field.ground_height(p2.x, p2.y), p2.y)
			if fx != null:
				fx.spawn_artillery_impact(pos)
			_play_barrage_audio(pos)
	_barrage_audio_accum += delta


func _play_barrage_audio(pos: Vector3) -> void:
	if _barrage_audio_accum < 0.34:
		return
	_barrage_audio_accum = 0.0
	var rt: Node = _audio_runtime()
	if rt == null:
		return
	_sound_seq += 1
	rt.play_at("artillery.fire", pos, {
		"seed": (seed_value * 41 + _sound_seq * 65537) & 0x7FFFFFFF,
		"gain_db": -5.0,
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
		hud.show_banner("ENEMY PROBE", "Infantry moving through No Man's Land", 2.8)
		_play_2d("ui.field_telephone", -6.0)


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
	# 1) objectives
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
		if dist > radius + 0.8:
			continue
		handled = true
		var target_id: String = str(entry["target_id"])
		var allowed_phase: bool = WW1SectorRules.ACTION_ALLOWED_PHASES.has(state.phase())
		if not allowed_phase:
			prompt = "%s — WAIT FOR ZERO HOUR" % str(entry["label"]).to_upper()
			break
		var blockers: int = _living_enemies_in_radius(pos, radius + 1.5)
		var active: Variant = state.active
		if active != null:
			var act: Dictionary = active as Dictionary
			if str(act.get("target_id", "")) == target_id:
				var total: float = float(act.get("duration", 0.0))
				var started: float = float(act.get("started_at", 0.0))
				var remain: float = maxf(0.0, started + total - float(state.time))
				var verb: String = "PLANTING CHARGE" if kind == "bomb_dugout" else "CLEARING"
				prompt = "%s... %.1fs" % [verb, remain]
				if not e_held:
					state.cancel_action()
			else:
				prompt = "BUSY"
			break
		if blockers > 0:
			prompt = "CLEAR THE DEFENDERS FIRST"
			break
		if kind == "bomb_dugout":
			if str(state.dugout_status(target_id)) == "charge_planted":
				prompt = "CHARGE PLANTED — STAND CLEAR"
				break
			prompt = "HOLD E — PLANT CHARGE"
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
			prompt = "HOLD E — %s" % verb2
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
		for wid_v in state.wire_states.keys():
			var wid: String = str(wid_v)
			if str(state.wire_states[wid]) != "intact":
				continue
			if not _wire_world.has(wid):
				continue
			var wd: Dictionary = _wire_world[wid] as Dictionary
			var dist_w: float = _distance_to_polyline(Vector2(ppos.x, ppos.z), wd["points"] as Array)
			if dist_w > Rules.WIRE_CUT_RANGE_M:
				continue
			handled = true
			if not WW1SectorRules.ACTION_ALLOWED_PHASES.has(state.phase()):
				prompt = "WIRE — WAIT FOR ZERO HOUR"
				break
			prompt = "HOLD E — CUT WIRE"
			if e_held:
				var res_w: Dictionary = state.begin_wire_cut(wid)
				if not bool(res_w.get("ok", false)):
					prompt = str(res_w.get("reason", "")).to_upper()
			else:
				_cancel_active_if_released(true)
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
	var shot_dir: Vector3 = CombatBallistics.apply_spread_direction(aim_dir, spread, _rng_combat.randf(), _rng_combat.randf())
	var origin: Vector3 = player.eye_world()
	var max_range: float = float(prof["range_m"])
	var best_t: float = max_range
	var best_rec: Dictionary = {}
	var best_hit: Dictionary = {}
	for rec_v in enemies:
		var rec: Dictionary = rec_v as Dictionary
		if not bool(rec.get("alive", false)):
			continue
		var actor: Node3D = rec["actor"] as Node3D
		if actor == null or not is_instance_valid(actor):
			continue
		var hit: Dictionary = CombatBallistics.locate_hit(
			origin, shot_dir, actor.call("hit_origin"), float(actor.get("aim_yaw_deg")), best_t, true
		)
		if hit.is_empty():
			continue
		var hd: float = float(hit.get("distance", 0.0))
		if hd > 0.0 and hd < best_t:
			best_t = hd
			best_rec = rec
			best_hit = hit
	var terrain_hit: bool = false
	var trace_t: float = best_t
	var step: float = 1.6
	var t_scan: float = step
	while t_scan < trace_t:
		var p: Vector3 = origin + shot_dir * t_scan
		if p.y <= field.ground_height(p.x, p.z) + 0.04:
			trace_t = t_scan
			terrain_hit = true
			break
		t_scan += step
	if trace_t >= max_range:
		trace_t = max_range
		terrain_hit = best_rec.is_empty()
	var end_point: Vector3 = origin + shot_dir * trace_t
	if fx != null:
		fx.spawn_tracer(muzzle_world, end_point)
		fx.spawn_gun_smoke(muzzle_world, shot_dir, 1.0)
	if terrain_hit or best_rec.is_empty():
		if fx != null:
			fx.spawn_impact(end_point, _surface_at_world(end_point))
		_play_3d("impact.mud", end_point, -8.0)
		_alert_enemies_near(origin, 42.0, 6.0)
		return
	var hit_data: Dictionary = best_hit
	var hit_point: Vector3 = hit_data.get("point", end_point) as Vector3
	var zone: String = str(hit_data.get("zone", "torso"))
	var dist: float = float(hit_data.get("distance", trace_t))
	var damage: float = float(Rules.player_hit_damage(player.weapon_id, zone, dist, _rng_combat.randf()))
	shots_hit += 1
	hud.show_hit_marker()
	if fx != null:
		fx.spawn_impact(hit_point, "stone" if zone == "head" else "mud")
	_play_3d("impact.mud", hit_point, -6.0)
	_damage_enemy(best_rec, damage, zone, hit_point)
	_alert_enemies_near(hit_point, 18.0, 15.0)


func _surface_at_world(p: Vector3) -> String:
	if field.ground_source(p.x, p.z) == "strip":
		return "wood"
	return "mud"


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
			rec["last_seen"] = player.position


func _damage_enemy(rec: Dictionary, damage: float, zone: String, hit_point: Vector3) -> void:
	if not bool(rec.get("alive", false)):
		return
	rec["health"] = float(rec["health"]) - damage
	rec["alert"] = true
	rec["alert_timer"] = 15.0
	rec["last_seen"] = player.position
	var actor: Node3D = rec["actor"] as Node3D
	if float(rec["health"]) <= 0.0:
		rec["alive"] = false
		rec["dead_time"] = 0.0
		kills += 1
		if actor != null and is_instance_valid(actor):
			actor.call("die")
		_play_3d("impact.mud", hit_point, -4.0)
	elif actor != null and is_instance_valid(actor):
		rec["aim_t"] = 0.0
		if zone == "head":
			rec["fire_cd"] = maxf(float(rec.get("fire_cd", 0.0)), 1.0)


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
				player.take_damage(30.0 * (1.0 - d_self / 5.0), enemy_side)
	else:
		if player.is_alive() and str(g["side"]) != player_side:
			var dp: float = player.position.distance_to(pos)
			if dp <= 7.0:
				var dmg2: float = 78.0 * clampf(1.0 - dp / 8.0, 0.18, 1.0)
				player.take_damage(dmg2, str(g["side"]))


func _on_player_damaged(result: Dictionary) -> void:
	if hud != null and float(result.get("amount", 0.0)) > 0.0:
		hud.flash_damage(clampf(float(result.get("amount", 0.0)) / 24.0, 0.25, 1.0))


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
	while t < dist - 0.5:
		var p: Vector3 = from_pos + dir * t
		if field.ground_height(p.x, p.z) > p.y + 0.18:
			return false
		t += step
	return true


func _update_enemies(delta: float) -> void:
	if player == null:
		return
	var p_eye: Vector3 = player.eye_world()
	var p_pos: Vector3 = player.position
	var crouched: bool = str(player.movement.stance) == "crouch"
	var moving: bool = player.last_moved_distance > 0.0005
	var sprinting: bool = bool(player.movement.sprinting)
	var kept: Array = []
	var overlay_candidates: Array = []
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
		if flat_dist < 7.5:
			can_see = true
		elif flat_dist <= vision * 1.15 and facing_dot >= fov_half_cos * 0.85:
			can_see = _has_los(pos + Vector3(0.0, 1.35, 0.0), p_eye)
		var heard_gunfire: bool = _player_gunfire_alert_t > 0.0 and flat_dist <= float(data.get("hearing_range", 46.0))
		if can_see and player.is_alive():
			rec["alert"] = true
			rec["alert_timer"] = maxf(float(rec["alert_timer"]), 5.0)
			rec["last_seen"] = p_pos
		elif heard_gunfire:
			rec["alert"] = true
			rec["alert_timer"] = maxf(float(rec["alert_timer"]), 3.5)
			rec["last_seen"] = p_pos
		else:
			rec["alert_timer"] = maxf(0.0, float(rec["alert_timer"]) - delta)
			if float(rec["alert_timer"]) <= 0.0:
				rec["alert"] = false
		var los: bool = can_see and player.is_alive()
		var group: String = str(rec["group"])
		var role: String = str(rec["role"])
		var state_name: String = str(rec["state"])
		var move_speed_target: float = 0.0
		var desired_yaw: float = float(rec["aim_yaw"])
		var aiming: bool = false
		var speed_base: float = Rules.enemy_speed(data)
		if group == "wave" or group == "probe":
			speed_base = maxf(speed_base, 2.75)
		var target_pos: Vector3 = pos
		var has_advance_target: bool = false
		if group == "defender":
			desired_yaw = float(rec["home_yaw"])
			if bool(rec["alert"]):
				var tgt: Vector3 = (rec["last_seen"] as Vector3)
				var d2: Vector2 = Vector2(tgt.x - pos.x, tgt.z - pos.z)
				if d2.length() > 0.2:
					desired_yaw = rad_to_deg(atan2(-d2.x, -d2.y))
			# Defenders hold their trench post, facing the threat.
			if bool(rec["alert"]) and los and flat_dist < 72.0:
				aiming = true
		else:
			# Advancers (probe/wave) move on their target node or the player.
			if group == "probe" or (mission_kind == "defense" and str(rec.get("target_node", "")) != ""):
				var tn: Dictionary = _raw_node_by_id(str(rec["target_node"]))
				var tnp: Array = tn.get("pos", [0.0, 90.0]) as Array
				target_pos = Vector3(float(tnp[0]), field.ground_height(float(tnp[0]), float(tnp[1])), float(tnp[1]))
				has_advance_target = true
			else:
				target_pos = p_pos
				has_advance_target = true
			var to_t: Vector2 = Vector2(target_pos.x - pos.x, target_pos.z - pos.z)
			var dist_t: float = to_t.length()
			var stop_for_fight: bool = los and flat_dist <= maxf(16.0, float(data.get("preferred_range", 14.0)) + 4.0)
			if group == "probe" and dist_t <= 2.2:
				stop_for_fight = false
				move_speed_target = 0.0
				aiming = true
			elif stop_for_fight:
				move_speed_target = 0.0
				aiming = true
			elif dist_t > 1.2:
				move_speed_target = speed_base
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
				var step_len: float = move_speed_target * delta
				var nx: float = pos.x + dir2.x * step_len
				var nz: float = pos.z + dir2.y * step_len
				nx = clampf(nx, Rules.ARENA_MIN_X, Rules.ARENA_MAX_X)
				nz = clampf(nz, Rules.ARENA_MIN_Z, Rules.ARENA_MAX_Z)
				var ng: float = field.ground_height(nx, nz)
				if ng - pos.y <= 0.75:
					pos.x = nx
					pos.z = nz
					pos.y = ng
			if bool(rec["alert"]) and los and flat_dist <= 70.0:
				aiming = true
				var tp: Vector2 = Vector2(p_pos.x - pos.x, p_pos.z - pos.z)
				if tp.length() > 0.2:
					desired_yaw = rad_to_deg(atan2(-tp.x, -tp.y))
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
		# Commit logical position to the visual actor before firing/LOD updates.
		if actor != null and is_instance_valid(actor):
			actor.position = pos
		# Firing / grenade attacks
		rec["fire_cd"] = maxf(0.0, float(rec["fire_cd"]) - delta)
		var weapon_id: String = str(data.get("weapon_id", "smle_no1_mk3"))
		var is_pistol: bool = weapon_id in ["webley_mk6", "luger_p08"]
		var fire_range: float = 34.0 if is_pistol else (66.0 if role == "sniper" else 58.0)
		if bool(rec["alert"]) and los and flat_dist <= fire_range:
			aiming = true
			rec["aim_t"] = float(rec["aim_t"]) + delta
			var settle: float = 1.25 if role == "sniper" else (0.9 if not is_pistol else 0.65)
			var role_bomber: bool = role == "bomber"
			if role_bomber and flat_dist >= 7.0 and flat_dist <= 23.0 and float(rec["aim_t"]) >= 1.1 and float(rec["fire_cd"]) <= 0.0:
				_enemy_throw_grenade(rec, p_pos)
				rec["aim_t"] = 0.0
				rec["fire_cd"] = 5.8
			elif float(rec["aim_t"]) >= settle and float(rec["fire_cd"]) <= 0.0 and role != "bomber":
				_enemy_fire(rec, p_eye, flat_dist, crouched, moving, sprinting, is_pistol)
				rec["aim_t"] = 0.0
				var base_cd: float = 1.15 if is_pistol else (2.7 if role == "sniper" else 2.15)
				rec["fire_cd"] = base_cd + _rng_ai.randf() * 0.6
		else:
			rec["aim_t"] = maxf(0.0, float(rec["aim_t"]) - delta * 0.8)
		# Smooth facing and update actor state
		var cur_yaw: float = float(rec["aim_yaw"])
		var turn_speed: float = 260.0 if aiming else 200.0
		var diff: float = wrapf(desired_yaw - cur_yaw, -180.0, 180.0)
		var new_yaw: float = cur_yaw + clampf(diff, -turn_speed * delta, turn_speed * delta)
		rec["aim_yaw"] = fposmod(new_yaw, 360.0)
		rec["move_speed"] = move_speed_target
		if actor != null and is_instance_valid(actor):
			actor.rotation.y = deg_to_rad(float(rec["aim_yaw"]) + 180.0)
			actor.call("set_facing_yaw", float(rec["aim_yaw"]))
			var want_lod: int = Rules.enemy_lod_for_distance(dist)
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
		var aim_flag: bool = bool(rec["alert"]) and bool(rec.get("alive", false))
		actor.call("set_state", float(rec["move_speed"]), float(rec["crouch"]), aim_flag)
		actor.call("advance", delta, overlay_ids.has(int(rec["id"])))


func _enemy_fire(rec: Dictionary, p_eye: Vector3, flat_dist: float, crouched: bool, moving: bool, sprinting: bool, is_pistol: bool) -> void:
	var actor: Node3D = rec["actor"] as Node3D
	if actor == null or not is_instance_valid(actor):
		return
	var data: Dictionary = rec["data"] as Dictionary
	var muzzle: Vector3 = actor.call("muzzle_world")
	var target: Vector3 = p_eye
	var chance: float = Rules.enemy_hit_chance(data, flat_dist, crouched, moving, sprinting, float(rec["aim_t"]))
	if is_pistol:
		chance *= 0.82
	var hit: bool = Rules.roll_enemy_shot(chance, _rng_combat.randf())
	var end_point: Vector3 = target
	if not hit:
		var miss_dir: Vector3 = (_rng_vfx.randf_range(-1.0, 1.0) * Vector3(1.0, 0.0, 0.0) + Vector3(0.0, _rng_vfx.randf_range(0.05, 0.9), 0.0) + _rng_vfx.randf_range(-1.0, 1.0) * Vector3(0.0, 0.0, 1.0)).normalized()
		var miss_dist: float = _rng_vfx.randf_range(0.7, 2.4)
		end_point = target + miss_dir * miss_dist
	var tracer_end: Vector3 = end_point
	var tracer_dir: Vector3 = (end_point - muzzle)
	var muzzle_dist: float = maxf(0.1, tracer_dir.length())
	var tracer_dir_n: Vector3 = tracer_dir / muzzle_dist
	var seg_len: float = clampf(muzzle_dist * 0.35, 1.0, 3.2)
	tracer_end = muzzle + tracer_dir_n * seg_len
	if fx != null:
		fx.spawn_tracer(muzzle, tracer_end)
		fx.spawn_muzzle(muzzle, 0.85)
		fx.spawn_gun_smoke(muzzle, tracer_dir_n, 0.8)
	actor.call("kick_fire")
	var fire_event: String = "weapon.%s.fire" % ("smle" if str(rec["side"]) == Rules.SIDE_BRITISH else "gew98")
	if is_pistol:
		fire_event = "weapon.pistol.fire"
	_play_3d(fire_event, muzzle, 0.0)
	var rt: Node = _audio_runtime()
	if hit:
		var dmg: int = Rules.player_damage_for_hit(data)
		if is_pistol:
			dmg = maxi(6, int(round(float(dmg) * 0.72)))
		player.take_damage(float(dmg), str(rec["side"]))
	else:
		if flat_dist < 22.0 and rt != null and rt.has_method("play_whiz_crack"):
			var shot_dir: Vector3 = (end_point - muzzle).normalized()
			_sound_seq += 1
			rt.play_whiz_crack(muzzle, shot_dir * 420.0, p_eye, {
				"seed": (seed_value * 53 + _sound_seq * 31337) & 0x7FFFFFFF,
			})
	if fx != null and not hit:
		fx.spawn_impact(end_point, "mud")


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
			return "Relief handover complete. The line is held."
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


func _refresh_hud() -> void:
	if hud == null or player == null:
		return
	var hd: Dictionary = player.hd_state()
	var lines: Array = []
	var objective_bearings: Array = []
	var objective_ranges: Array = []
	var nearest_obj: Dictionary = {}
	var nearest_dist: float = 1.0e9
	for entry_v in _objectives_cache:
		var entry: Dictionary = entry_v as Dictionary
		var obj: Dictionary = _objective_for_target(str(entry["target_id"]))
		if obj.is_empty():
			continue
		var kind: String = str(entry["kind"])
		var done: bool = state.objective_done(obj)
		var label: String = str(entry["label"])
		var marker: String = "✓" if done else "▸"
		var suffix: String = ""
		if kind == "hold_node":
			var st: String = state.node_status(str(entry["target_id"]))
			if st == "lost":
				marker = "×"
				suffix = " — LOST"
			elif done:
				marker = "●"
				suffix = " — HELD"
			else:
				suffix = " — CONTESTED"
		elif done:
			suffix = " — DONE"
		lines.append("%s %s%s" % [marker, label, suffix])
		var pos: Vector3 = entry["pos_world"] as Vector3
		var dist: float = Vector2(player.position.x - pos.x, player.position.z - pos.z).length()
		if not done or kind == "hold_node":
			if dist < nearest_dist:
				nearest_dist = dist
				nearest_obj = entry
	# Compass shows up to two nearest incomplete objectives (or relief anchor).
	if not nearest_obj.is_empty():
		var pos2: Vector3 = nearest_obj["pos_world"] as Vector3
		objective_bearings.append(_bearing_to(pos2))
		objective_ranges.append(nearest_dist)
	elif state.phase() == "relief":
		var ra: Dictionary = state.relief_anchor()
		var rp: Array = ra.get("pos", [0.0, 0.0]) as Array
		var rw2: Vector2 = _rules_to_world_2(Vector2(float(rp[0]), float(rp[1])))
		var rp3: Vector3 = _ground_pos_2(rw2)
		objective_bearings.append(_bearing_to(rp3))
		objective_ranges.append(Vector2(player.position.x - rp3.x, player.position.z - rp3.z).length())
	var phase_name: String = state.phase()
	var clock_txt: String = "%s  ·  %s  ·  %s left" % [
		str(CLOCK_TEXT_PHASE.get(phase_name, phase_name.to_upper())),
		_format_time(float(state.time)),
		_format_time(state.time_limit_remaining()),
	]
	if phase_name == "relief":
		clock_txt = "RELIEF HANDOVER  ·  %s" % _format_time(state.relief_remaining())
	var wave_text: String = ""
	if phase_name == "barrage":
		wave_text = "BARRAGE LINE  +%d m" % int(round(state.barrage_line_m()))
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
		elif float(hd["stamina"]) < float(hd["max_stamina"]) - 0.5:
			status_parts.append("WINDED %d" % int(round(float(hd["stamina"]))))
	hud.refresh({
		"objectives_text": "\n".join(lines),
		"phase_label": "%s  ·  %s" % [str(mission_raw.get("name", mission_id)).to_upper(), str(SIDE_LABELS.get(player_side, "")).to_upper()],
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
		"objective_bearings": objective_bearings,
		"objective_ranges": objective_ranges,
		"downed": bool(hd["downed"]),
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
			"alert": bool(rec.get("alert", false)),
			"alert_timer": float(rec.get("alert_timer", 0.0)),
			"aim_t": float(rec.get("aim_t", 0.0)),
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
		"was_bayonet_window": _was_bayonet_window,
		"interact_hold_consumed": _interact_hold_consumed,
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
	_was_bayonet_window = bool(extras.get("was_bayonet_window", false))
	_interact_hold_consumed = bool(extras.get("interact_hold_consumed", false))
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
			}
		)
		if not rec.is_empty():
			rec["health"] = clampf(float(spec.get("health", rec["max_health"])), 1.0, float(rec["max_health"]))
			rec["alert"] = bool(spec.get("alert", false))
			rec["alert_timer"] = float(spec.get("alert_timer", 0.0))
			rec["aim_t"] = float(spec.get("aim_t", 0.0))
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
	if hud != null and hud.has_method("hide_result"):
		hud.call("hide_result")
	_last_phase = ""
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
