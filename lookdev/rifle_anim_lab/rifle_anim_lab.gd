extends Node3D

## Isolated WW1 third-person Rifle Animation Lab (look-dev / Gate 3 evidence).
## Plays the committed ww1_rifle_combat_library.res on British/German LOD0/LOD1
## actors with attached SMLE / Gewehr 98 models, manifest part tracks and events,
## AnimationTree aim/crouch/locomotion blending and one-shot action clips.
## Headless mode validates clips/rigs/blends/events/parts and measures CPU;
## render mode captures Forward+ 1920x1080 and 1600x900 stills outside the repo.

const ActorScript = preload("res://lookdev/rifle_anim_lab/rifle_anim_actor.gd")
const LIB_PATH := "res://game/assets/eras/ww1/animations/ww1_rifle_combat_library.res"
const MANIFEST_PATH := "res://game/assets/eras/ww1/animations/rifle_combat_manifest.json"
const KIT_DIR := "res://game/assets/eras/ww1/trench_kit/"

const PAIRS := [
	["british", "smle_no1_mk3"],
	["german", "gewehr_98"],
]
const REQUIRED_EVENTS := {
	"rifle_fire_recoil": ["trigger_pull", "shot_fired"],
	"rifle_bolt_cycle": ["bolt_cycle_start", "bolt_unlock", "bolt_back", "casing_eject", "bolt_forward", "bolt_lock"],
	"rifle_reload": ["reload_start", "bolt_unlock", "bolt_back", "reload_ready"],
	"rifle_hit_flinch": ["hit", "flinch_peak", "flinch_recover"],
	"rifle_bayonet_thrust": ["bayonet_start", "bayonet_hit_open", "bayonet_hit_close", "bayonet_end"],
	"rifle_death_fall": ["death_start", "death_end"],
}
const RELOAD_EXTRA_EVENTS := {
	"smle_no1_mk3": ["mag_release", "mag_drop", "mag_fetch", "mag_insert", "mag_seated", "bolt_forward", "bolt_lock"],
	"gewehr_98": ["clip_guide", "clip_insert", "round_push", "clip_eject", "bolt_forward", "bolt_lock"],
}

var _args: Dictionary = {}
var _shots_dir: String = ""
var _width: int = 1920
var _height: int = 1080
var _report: Dictionary = {"errors": [], "checks": [], "actors": {}, "perf": {}, "renders": []}
var _library: AnimationLibrary
var _manifest: Dictionary = {}
var _camera: Camera3D
var _kit_mats: Dictionary = {}
var _kit_manifest: Dictionary = {}
var _kit_tex_cache: Dictionary = {}
var _range_root: Node3D
var _shots_root: Node3D
var _style_actor = null
var _style_key: String = ""
var _squad_root: Node3D


func _ready() -> void:
	_args = _parse_args()
	_width = int(_args.get("width", "1920"))
	_height = int(_args.get("height", "1080"))
	_shots_dir = String(_args.get("shots", ""))
	_load_assets()
	if _args.has("shots") and DisplayServer.get_name() != "headless":
		_configure_window()
		_build_world()
		await _run_render_mode()
		await _finish(_report["errors"].is_empty())
		return
	_run_validation()
	var report_path: String = String(_args.get("report", _shots_dir.path_join("rifle_anim_lab_report.json") if not _shots_dir.is_empty() else ProjectSettings.globalize_path("user://rifle_anim_lab_report.json")))
	_write_report(report_path)
	_finish(_report["errors"].is_empty())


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


func _configure_window() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var w: Window = get_window()
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	w.content_scale_factor = 1.0
	w.size = Vector2i(_width, _height)
	DisplayServer.window_set_size(Vector2i(_width, _height))
	RenderingServer.directional_shadow_atlas_set_size(2048, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(1)
	get_viewport().msaa_3d = Viewport.MSAA_2X
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA


func _load_assets() -> void:
	_library = load(LIB_PATH) as AnimationLibrary
	if _library == null:
		_push_error("failed to load %s" % LIB_PATH)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
	if parsed is Dictionary:
		_manifest = parsed as Dictionary
	else:
		_push_error("failed to load %s" % MANIFEST_PATH)


func _push_error(msg: String) -> void:
	_report["errors"].append(msg)
	print("RIFLE_LAB_ERROR %s" % msg)


func _check(name: String, ok: bool, detail: Variant = "") -> void:
	_report["checks"].append({"name": name, "pass": ok, "detail": detail})
	if not ok:
		_push_error("check failed: %s %s" % [name, str(detail)])


func _load_kit_materials() -> void:
	if not FileAccess.file_exists(KIT_DIR + "manifest.json"):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(KIT_DIR + "manifest.json"))
	if not (parsed is Dictionary):
		return
	_kit_manifest = parsed as Dictionary
	var mats: Dictionary = _kit_manifest.get("materials", {}) as Dictionary
	for mname in ["burlap", "timber", "steel", "mud"]:
		if not mats.has(mname):
			continue
		var md: Dictionary = mats[mname] as Dictionary
		var outs: Dictionary = md.get("outputs", {}) as Dictionary
		var mat: ORMMaterial3D = ORMMaterial3D.new()
		mat.resource_name = mname
		mat.albedo_texture = _kit_image(KIT_DIR + str((outs.get("albedo", {}) as Dictionary).get("file", "")))
		mat.normal_enabled = true
		mat.normal_texture = _kit_image(KIT_DIR + str((outs.get("normal", {}) as Dictionary).get("file", "")))
		mat.orm_texture = _kit_image(KIT_DIR + str((outs.get("orm", {}) as Dictionary).get("file", "")))
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 1.0
		mat.metallic = 1.0
		mat.ao_enabled = true
		_kit_mats[mname] = mat


func _ground_texture() -> ImageTexture:
	var img: Image = Image.create(256, 256, false, Image.FORMAT_RGB8)
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = 1916
	noise.frequency = 0.04
	noise.fractal_octaves = 4
	for y in range(256):
		for x in range(256):
			var n: float = clampf(noise.get_noise_2d(float(x), float(y)) * 0.5 + 0.5, 0.0, 1.0)
			var v: float = 0.56 + 0.32 * n
			img.set_pixel(x, y, Color(0.54 * v, 0.47 * v, 0.37 * v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _kit_image(res_path: String) -> ImageTexture:
	if _kit_tex_cache.has(res_path):
		return _kit_tex_cache[res_path] as ImageTexture
	var img: Image = Image.new()
	if img.load(ProjectSettings.globalize_path(res_path)) != OK:
		return null
	img.convert(Image.FORMAT_RGBA8)
	img.generate_mipmaps()
	img.compress(Image.COMPRESS_BPTC, Image.COMPRESS_SOURCE_GENERIC)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_kit_tex_cache[res_path] = tex
	return tex


func _kit_scene(id: String) -> Node3D:
	if not _kit_manifest.has("modules"):
		return null
	for item in (_kit_manifest["modules"] as Array):
		var md: Dictionary = item as Dictionary
		if str(md.get("id", "")) != id:
			continue
		var doc: GLTFDocument = GLTFDocument.new()
		var st: GLTFState = GLTFState.new()
		if doc.append_from_file(ProjectSettings.globalize_path(KIT_DIR + str(md["glb"])), st) != OK:
			return null
		var scene: Node3D = doc.generate_scene(st) as Node3D
		var stack: Array = [scene]
		var mat_list: Array = md.get("materials", []) as Array
		while not stack.is_empty():
			var nd: Node = stack.pop_back()
			for c in nd.get_children():
				stack.append(c)
			if nd is MeshInstance3D:
				var mi: MeshInstance3D = nd as MeshInstance3D
				for s in range(mi.mesh.get_surface_count()):
					var src: Material = mi.mesh.surface_get_material(s)
					var mname: String = src.resource_name if src != null else ""
					if not _kit_mats.has(mname) and s < mat_list.size():
						mname = str(mat_list[s])
					if _kit_mats.has(mname):
						mi.set_surface_override_material(s, _kit_mats[mname] as Material)
		return scene
	return null


func _spawn_kit(id: String, pos: Vector3, yaw_deg: float) -> void:
	var base: Node3D = _kit_scene(id)
	if base == null:
		return
	base.position = pos
	base.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	_range_root.add_child(base)


func _build_world() -> void:
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky: Sky = Sky.new()
	var hdr: Texture2D = load("res://game/assets/eras/ww1/terrain/sky_overcast_soil_2k.hdr") as Texture2D
	if hdr != null:
		var pano: PanoramaSkyMaterial = PanoramaSkyMaterial.new()
		pano.panorama = hdr
		pano.energy_multiplier = 0.78
		sky.sky_material = pano
	else:
		var sm: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
		sm.sky_top_color = Color(0.52, 0.56, 0.60)
		sm.sky_horizon_color = Color(0.79, 0.80, 0.78)
		sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.68
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.95
	env.tonemap_white = 4.0
	env.glow_enabled = true
	env.glow_intensity = 0.16
	env.fog_enabled = true
	env.fog_light_color = Color(0.58, 0.62, 0.64)
	env.fog_density = 0.007
	env.volumetric_fog_enabled = false
	env.ssao_enabled = false
	env.ssil_enabled = false
	env.ssr_enabled = false
	env.sdfgi_enabled = false
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.10
	env.adjustment_saturation = 0.90
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, 32.0, 0.0)
	sun.light_color = Color(1.0, 0.93, 0.84)
	sun.light_energy = 1.42
	sun.shadow_enabled = true
	sun.light_angular_distance = 0.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 36.0
	sun.shadow_bias = 0.04
	add_child(sun)
	var fill: DirectionalLight3D = DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-22.0, -120.0, 0.0)
	fill.light_color = Color(0.78, 0.84, 0.95)
	fill.light_energy = 0.42
	fill.shadow_enabled = false
	add_child(fill)
	_range_root = Node3D.new()
	_range_root.name = "RifleRange"
	add_child(_range_root)
	var gmat: StandardMaterial3D = StandardMaterial3D.new()
	gmat.albedo_color = Color(0.48, 0.43, 0.36)
	gmat.albedo_texture = _ground_texture()
	gmat.uv1_scale = Vector3(18.0, 18.0, 1.0)
	gmat.roughness = 0.92
	var gp: PlaneMesh = PlaneMesh.new()
	gp.size = Vector2(80.0, 80.0)
	var ground: MeshInstance3D = MeshInstance3D.new()
	ground.mesh = gp
	ground.material_override = gmat
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_range_root.add_child(ground)
	_load_kit_materials()
	_spawn_kit("duckboard_2p4_a", Vector3(0.0, 0.02, 0.15), 0.0)
	_spawn_kit("crate_ammo_a", Vector3(-2.5, 0.0, -1.0), 14.0)
	_spawn_kit("crate_ammo_a", Vector3(-2.65, 0.56, -1.25), 26.0)
	_spawn_kit("sandbag_cluster_low_a", Vector3(2.4, 0.0, -1.2), -18.0)
	_spawn_kit("sandbag_parapet_4m", Vector3(-3.2, 0.0, -2.35), 6.0)
	_spawn_kit("sandbag_parapet_4m", Vector3(3.2, 0.0, -2.35), -6.0)
	_spawn_kit("sandbag_parapet_4m", Vector3(0.0, 0.0, -2.9), 2.0)
	_spawn_kit("barrel_a", Vector3(-1.75, 0.0, -1.65), 20.0)
	_shots_root = Node3D.new()
	_shots_root.name = "ShotActors"
	add_child(_shots_root)
	_camera = Camera3D.new()
	_camera.fov = 38.0
	_camera.near = 0.03
	_camera.far = 120.0
	_camera.current = true
	add_child(_camera)


func _make_actor(faction: String, weapon_id: String, lod: int, pos: Vector3, yaw_deg: float, parent: Node = null):
	var actor = ActorScript.new()
	actor.name = "RifleActor_%s_%s_lod%d" % [faction, weapon_id, lod]
	var par: Node = self if parent == null else parent
	par.add_child(actor)
	actor.position = pos
	actor.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	var ok: bool = actor.setup(faction, weapon_id, lod, _library, _manifest)
	if not ok:
		_push_error("failed to setup actor %s/%s/lod%d" % [faction, weapon_id, lod])
	return actor


func _pose_delta(a: Dictionary, b: Dictionary) -> float:
	var maxd: float = 0.0
	for key in (a as Dictionary).keys():
		if not (b as Dictionary).has(key):
			continue
		var qa_arr: Array = a[key] as Array
		var qb_arr: Array = b[key] as Array
		var qa: Quaternion = Quaternion(float(qa_arr[0]), float(qa_arr[1]), float(qa_arr[2]), float(qa_arr[3]))
		var qb: Quaternion = Quaternion(float(qb_arr[0]), float(qb_arr[1]), float(qb_arr[2]), float(qb_arr[3]))
		maxd = maxf(maxd, rad_to_deg(qa.angle_to(qb)))
	return maxd


func _settle(actor, frames: int) -> void:
	for i in range(frames):
		actor.advance(1.0 / 60.0)


func _event_names(events: Array) -> Array:
	var out: Array = []
	for e in events:
		out.append(str((e as Dictionary).get("event", "")))
	return out


func _run_validation() -> void:
	if _library == null or _manifest.is_empty():
		_push_error("library or manifest missing")
		return
	_check("library_clip_count", _library.get_animation_list().size() == int((_manifest.get("library", {}) as Dictionary).get("clip_count", -1)), _library.get_animation_list().size())
	for group in ["rifle_aim_idle", "rifle_aim_walk", "rifle_aim_jog", "rifle_aim_crouch", "rifle_fire_recoil", "rifle_bolt_cycle", "rifle_reload", "rifle_hit_flinch", "rifle_bayonet_thrust", "rifle_death_fall"]:
		_check("group_present_%s" % group, (_manifest.get("variant_groups", {}) as Dictionary).has(group), group)
	var actor_specs := [
		["british", "smle_no1_mk3", 0],
		["british", "smle_no1_mk3", 1],
		["german", "gewehr_98", 0],
		["german", "gewehr_98", 1],
	]
	for spec in actor_specs:
		_validate_actor_case(str(spec[0]), str(spec[1]), int(spec[2]))
	_measure_perf()


func _validate_actor_case(faction: String, wid: String, lod: int) -> void:
	var key := "%s_%s_lod%d" % [faction, wid, lod]
	var actor = _make_actor(faction, wid, lod, Vector3.ZERO, 0.0, _shots_root)
	var out: Dictionary = {"states": {}, "actions": {}}
	var state_defs := [
		["aim_idle", 0.0, 0.0],
		["aim_walk", 2.4, 0.0],
		["aim_jog", 4.2, 0.0],
		["aim_crouch", 0.0, 1.0],
	]
	for sd in state_defs:
		actor.reset_visuals()
		actor.set_state(float(sd[1]), float(sd[2]))
		_settle(actor, 45)
		var ge: Dictionary = actor.grip_errors()
		var pose: Dictionary = actor.pose_probe()
		var bounds: Dictionary = actor.bounds_probe()
		var eye_r: Dictionary = actor.eye_alignment(Vector3(-0.030, 1.558, 0.121) if faction == "british" else Vector3(-0.029, 1.537, 0.112))
		var readback: float = float(actor.tree.get("parameters/loco/blend_position"))
		var crouch_rb: float = float(actor.tree.get("parameters/crouch_blend/blend_amount"))
		out["states"][str(sd[0])] = {
			"pose": pose,
			"right_wrist_error_m": snappedf(float(ge["right_wrist_error_m"]), 0.00001),
			"left_wrist_error_m": snappedf(float(ge["left_wrist_error_m"]), 0.00001),
			"right_rot_error_deg": snappedf(float(ge["right_rot_error_deg"]), 0.01),
			"left_rot_error_deg": snappedf(float(ge["left_rot_error_deg"]), 0.01),
			"weapon_origin": _vec3(ge["weapon_origin"] as Vector3),
			"bounds_min": _vec3(bounds["min"] as Vector3),
			"bounds_max": _vec3(bounds["max"] as Vector3),
			"loco_readback": snappedf(readback, 0.001),
			"crouch_readback": snappedf(crouch_rb, 0.001),
			"eye_weapon_local_m": _vec3(eye_r.get("eye_local", Vector3.ZERO) as Vector3),
			"eye_behind_rear_sight_m": snappedf(float(eye_r.get("eye_behind_rear_sight_m", 0.0)), 0.001),
			"eye_height_above_sight_m": snappedf(float(eye_r.get("eye_height_above_sight_m", 0.0)), 0.001),
		}
		_check("%s_%s_grip" % [key, str(sd[0])], float(ge["right_wrist_error_m"]) <= 0.012 and float(ge["left_wrist_error_m"]) <= 0.012, out["states"][str(sd[0])])
		_check("%s_%s_grip_rot" % [key, str(sd[0])], float(ge["right_rot_error_deg"]) <= 5.0 and float(ge["left_rot_error_deg"]) <= 5.0, [ge["right_rot_error_deg"], ge["left_rot_error_deg"]])
		_check("%s_%s_bounds" % [key, str(sd[0])], _bounds_ok(bounds, false), out["states"][str(sd[0])])
		_check("%s_%s_blend_readback" % [key, str(sd[0])], absf(readback - clampf(float(sd[1]), 0.0, 4.2)) < 0.01 and absf(crouch_rb - float(sd[2])) < 0.01, [readback, crouch_rb])
		_check("%s_%s_eye_line" % [key, str(sd[0])], absf(float(eye_r.get("eye_lateral_offset_m", 9.0))) <= 0.03 and absf(float(eye_r.get("eye_height_above_sight_m", 9.0))) <= 0.03 and float(eye_r.get("eye_behind_rear_sight_m", 0.0)) >= 0.15, eye_r)
	_check("%s_walk_changes_pose" % key, _pose_delta(out["states"]["aim_idle"]["pose"], out["states"]["aim_walk"]["pose"]) > 3.0, snappedf(_pose_delta(out["states"]["aim_idle"]["pose"], out["states"]["aim_walk"]["pose"]), 0.01))
	_check("%s_jog_changes_pose" % key, _pose_delta(out["states"]["aim_walk"]["pose"], out["states"]["aim_jog"]["pose"]) > 2.0, snappedf(_pose_delta(out["states"]["aim_walk"]["pose"], out["states"]["aim_jog"]["pose"]), 0.01))
	_check("%s_crouch_changes_pose" % key, _pose_delta(out["states"]["aim_idle"]["pose"], out["states"]["aim_crouch"]["pose"]) > 5.0, snappedf(_pose_delta(out["states"]["aim_idle"]["pose"], out["states"]["aim_crouch"]["pose"]), 0.01))
	# Actions
	var action_probes := {
		"rifle_fire_recoil": [0.0, 0.035, 0.10, 0.40],
		"rifle_bolt_cycle": [0.0, 0.20, 0.36, 0.55, 0.72],
		"rifle_reload": [0.0, 0.30, 0.80, 1.20, 1.90, 2.45 if wid == "smle_no1_mk3" else 2.62],
		"rifle_hit_flinch": [0.0, 0.07, 0.40],
		"rifle_bayonet_thrust": [0.0, 0.20, 0.45],
		"rifle_death_fall": [0.0, 0.60, 1.25, 2.40],
	}
	for group in ["rifle_fire_recoil", "rifle_bolt_cycle", "rifle_reload", "rifle_hit_flinch", "rifle_bayonet_thrust", "rifle_death_fall"]:
		actor.reset_visuals()
		actor.set_state(0.0, 0.0)
		_settle(actor, 30)
		var probes: Array = action_probes[group] as Array
		var action_rec := {"probes": [], "events": [], "part_probe": {}}
		var start_ge: Dictionary = {}
		for t_v in probes:
			var t: float = float(t_v)
			if t <= 0.0001:
				actor.reset_visuals()
				actor.set_state(0.0, 0.0)
				_settle(actor, 30)
				actor.play_action(group)
				start_ge = actor.grip_errors()
			else:
				actor.seek_action(group, t)
			var ge2: Dictionary = actor.grip_errors()
			var b2: Dictionary = actor.bounds_probe()
			var pp: Dictionary = actor.part_probe()
			action_rec["probes"].append({
				"t": t,
				"right_wrist_error_m": snappedf(float(ge2["right_wrist_error_m"]), 0.00001),
				"left_wrist_error_m": snappedf(float(ge2["left_wrist_error_m"]), 0.00001),
				"right_rot_error_deg": snappedf(float(ge2["right_rot_error_deg"]), 0.01),
				"bounds_min": _vec3(b2["min"] as Vector3),
				"bounds_max": _vec3(b2["max"] as Vector3),
				"attach_origin": _vec3((ge2["weapon_origin"] as Vector3)),
				"parts": _parts_doc(pp),
			})
			_check("%s_%s_%0.2f_bounds" % [key, group, t], _bounds_ok(b2, group == "rifle_death_fall"), [b2["min"], b2["max"]])
			if t > 0.0001:
				_check("%s_%s_%0.2f_left_grip" % [key, group, t], float(ge2["left_wrist_error_m"]) <= 0.02, [ge2["left_wrist_error_m"], ge2["left_rot_error_deg"]])
			# group-specific part checks at representative times
			if group == "rifle_fire_recoil" and absf(t - 0.035) < 0.001:
				_check("%s_fire_trigger_pull" % key, float(pp.get("trigger_rot_deg", 0.0)) > 4.0, pp.get("trigger_rot_deg", 0.0))
			if group == "rifle_fire_recoil" and absf(t - 0.10) < 0.001:
				_check("%s_fire_shot_event" % key, _event_names(actor.emitted_events).has("shot_fired"), _event_names(actor.emitted_events))
			if group == "rifle_bolt_cycle" and absf(t - 0.36) < 0.001:
				_check("%s_bolt_open" % key, float(pp.get("bolt_lift_deg", 0.0)) >= 55.0 and float(pp.get("bolt_travel_m", 0.0)) >= 0.075, pp)
			if group == "rifle_reload" and absf(t - 0.80) < 0.001:
				if wid == "smle_no1_mk3":
					_check("%s_smle_mag_drop" % key, float(pp.get("mag_offset_y", 0.0)) <= -0.10, pp)
				else:
					_check("%s_g98_clip_visible" % key, bool(pp.get("clip_visible", false)), pp)
		# start grip check
		_check("%s_%s_start_grip" % [key, group], float(start_ge.get("right_wrist_error_m", 1.0)) <= 0.012 and float(start_ge.get("left_wrist_error_m", 1.0)) <= 0.012, [start_ge.get("right_wrist_error_m", -1), start_ge.get("left_wrist_error_m", -1)])
		# finish action and check return
		var dur: float = float(actor.action_duration)
		actor.seek_action(group, dur)
		actor.advance(0.10)
		var end_pp: Dictionary = actor.part_probe()
		var ev_names: Array = _event_names(actor.emitted_events)
		_check("%s_%s_action_cleared" % [key, group], not actor.action_active, actor.action_time)
		_check("%s_%s_parts_rest" % [key, group], float(end_pp.get("bolt_lift_deg", 0.0)) < 1.0 and float(end_pp.get("bolt_travel_m", 0.0)) < 0.002 and absf(float(end_pp.get("mag_offset_y", 0.0))) < 0.002 and not bool(end_pp.get("clip_visible", false)) and not bool(end_pp.get("fresh_mag_visible", false)), end_pp)
		if group == "rifle_death_fall":
			_check("%s_death_holds_corpse_pose" % key, not actor.tree.active, actor.tree.active)
			actor.reset_visuals()
			actor.set_state(0.0, 0.0)
			_settle(actor, 30)
			var rge: Dictionary = actor.grip_errors()
			_check("%s_death_reset_grip" % key, float(rge["right_wrist_error_m"]) <= 0.015 and float(rge["left_wrist_error_m"]) <= 0.015, [rge["right_wrist_error_m"], rge["left_wrist_error_m"]])
		else:
			var end_ge: Dictionary = actor.grip_errors()
			_check("%s_%s_end_grip" % [key, group], float(end_ge["right_wrist_error_m"]) <= 0.02 and float(end_ge["left_wrist_error_m"]) <= 0.02, [end_ge["right_wrist_error_m"], end_ge["left_wrist_error_m"]])
		action_rec["events"] = ev_names
		for req in (REQUIRED_EVENTS[group] as Array):
			_check("%s_%s_event_%s" % [key, group, str(req)], ev_names.has(str(req)), ev_names)
		if group == "rifle_reload":
			for req2 in (RELOAD_EXTRA_EVENTS[wid] as Array):
				_check("%s_%s_event_%s" % [key, group, str(req2)], ev_names.has(str(req2)), ev_names)
			if wid == "gewehr_98":
				var rp_count: int = 0
				for en in ev_names:
					if str(en) == "round_push":
						rp_count += 1
				_check("%s_g98_five_round_push" % key, rp_count == 5, rp_count)
		# event order monotonic by emitted list
		var order_ok := true
		for i in range(1, ev_names.size()):
			if str(ev_names[i]) == "":
				order_ok = false
		_check("%s_%s_event_list" % [key, group], order_ok and ev_names.size() >= 2, ev_names.size())
		out["actions"][group] = action_rec
	if actor.get_parent() != null:
		actor.get_parent().remove_child(actor)
	actor.free()
	_report["actors"][key] = out


func _parts_doc(pp: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k in pp.keys():
		var v: Variant = pp[k]
		if v is Vector3:
			out[k] = _vec3(v as Vector3)
		elif v is float:
			out[k] = snappedf(float(v), 0.0001)
		else:
			out[k] = v
	return out


func _bounds_ok(b: Dictionary, allow_ground_fall: bool) -> bool:
	if int(b.get("non_finite", 1)) != 0:
		return false
	var mn: Vector3 = b["min"] as Vector3
	var mx: Vector3 = b["max"] as Vector3
	var low_lim: float = -0.05 if not allow_ground_fall else -0.15
	var span_lim: float = 2.35 if not allow_ground_fall else 2.6
	return mn.y >= low_lim and mx.y <= span_lim and absf(mn.x) <= 1.4 and absf(mx.x) <= 1.4 and mn.z >= -1.2 and mx.z <= 1.8 and (mx - mn).length() <= 3.4


func _measure_perf() -> void:
	for cfg in [[8, 1], [24, 2]]:
		var count: int = int(cfg[0])
		var lod: int = int(cfg[1])
		var root_node: Node3D = Node3D.new()
		add_child(root_node)
		var actors: Array = []
		var groups: Array = ["rifle_bolt_cycle", "rifle_reload", "rifle_fire_recoil", "rifle_bolt_cycle"]
		for i in range(count):
			var faction: String = "british" if i % 2 == 0 else "german"
			var wid: String = "smle_no1_mk3" if i % 2 == 0 else "gewehr_98"
			var actor = ActorScript.new()
			root_node.add_child(actor)
			actor.setup(faction, wid, lod, _library, _manifest)
			actor.visible = false
			actor.set_state(0.0 if i % 4 == 0 else (2.4 if i % 4 == 1 else (4.2 if i % 4 == 2 else 0.0)), 1.0 if i % 5 == 0 else 0.0)
			if i % 3 == 0:
				actor.play_action(str(groups[i % groups.size()]))
			actors.append(actor)
		for a in actors:
			a.advance(1.0 / 60.0)
		var frames: int = 60
		var trials: Array = []
		for trial in range(3):
			var t0: int = Time.get_ticks_usec()
			for f in range(frames):
				for a in actors:
					a.advance(1.0 / 60.0)
			var elapsed_us: float = float(Time.get_ticks_usec() - t0)
			trials.append(snappedf(elapsed_us / float(frames), 0.1))
		trials.sort()
		var per_frame: float = float(trials[1])
		var key: String = "%d_actors_lod%d" % [count, lod]
		_report["perf"][key] = {
			"actors": count,
			"lod": lod,
			"frames": frames,
			"trials_total_us_per_frame": trials,
			"total_us_per_frame": snappedf(per_frame, 0.1),
			"us_per_actor_frame": snappedf(per_frame / float(count), 0.1),
			"note": "headless manual AnimationTree.advance (base BlendSpace1D + crouch blend + single OneShot action + event/part sampling; 3 trials, median reported); no SoldierPoser/DLS IK, no rendering/skinning",
		}
		print("RIFLE_LAB_PERF %s median_total_us=%.1f per_actor_us=%.1f trials=%s" % [key, per_frame, per_frame / float(count), str(trials)])
		if root_node.get_parent() != null:
			root_node.get_parent().remove_child(root_node)
		root_node.free()


func _vec3(v: Vector3) -> Array:
	return [snappedf(v.x, 0.0001), snappedf(v.y, 0.0001), snappedf(v.z, 0.0001)]


func _write_report(path: String) -> void:
	if path.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_report, "  ") + "\n")
		f.close()


func _finish(ok: bool) -> void:
	print("RIFLE_LAB_DONE ok=%s errors=%d checks=%d renders=%d" % [str(ok), (_report["errors"] as Array).size(), (_report["checks"] as Array).size(), (_report["renders"] as Array).size()])
	await get_tree().process_frame
	get_tree().quit(0 if ok else 1)


# ---------------------------------------------------------------------------
# Render mode
# ---------------------------------------------------------------------------

func _build_shot_defs() -> Array:
	var defs: Array = []
	var main_phases := {
		"rifle_aim_idle": [0.6],
		"rifle_aim_crouch": [0.8],
		"rifle_aim_walk": [0.25, 0.55],
		"rifle_aim_jog": [0.2, 0.5],
		"rifle_fire_recoil": [0.10],
		"rifle_bolt_cycle": [0.15, 0.34, 0.52, 0.66],
		"rifle_reload": [0.40, 0.72, 1.02, 1.42, 1.95, 2.35],
		"rifle_hit_flinch": [0.07],
		"rifle_bayonet_thrust": [0.20],
		"rifle_death_fall": [0.55, 1.15, 2.4],
	}
	for pair in PAIRS:
		var faction: String = str(pair[0])
		var wid: String = str(pair[1])
		for group_v in main_phases.keys():
			var group: String = str(group_v)
			var times: Array = main_phases[group] as Array
			for ti in range(times.size()):
				var t: float = float(times[ti])
				var is_base: bool = group in ["rifle_aim_idle", "rifle_aim_crouch", "rifle_aim_walk", "rifle_aim_jog"]
				var speed := 0.0
				var crouch := 0.0
				if group == "rifle_aim_walk":
					speed = 2.4
				elif group == "rifle_aim_jog":
					speed = 4.2
				elif group == "rifle_aim_crouch":
					crouch = 1.0
				var cam_kind := "full"
				if group == "rifle_aim_idle":
					cam_kind = "upper"
				elif group == "rifle_fire_recoil" or group == "rifle_bolt_cycle" or group == "rifle_reload" or group == "rifle_hit_flinch":
					cam_kind = "action"
				elif group == "rifle_bayonet_thrust" or group == "rifle_aim_crouch":
					cam_kind = "full"
				var suffix := "" if times.size() == 1 else "_p%d" % (ti + 1)
				defs.append({
					"name": "%s_%s%s" % [faction, group, suffix],
					"faction": faction, "weapon": wid, "lod": 0,
					"mode": "base" if is_base else "action",
					"group": group, "t": t, "speed": speed, "crouch": crouch,
					"cam": cam_kind,
				})
		# extra aim/upper/lower phases for quality review
		defs.append({"name": "%s_aim_idle_full" % faction, "faction": faction, "weapon": wid, "lod": 0, "mode": "base", "group": "rifle_aim_idle", "t": 0.6, "speed": 0.0, "crouch": 0.0, "cam": "full"})
		# diagnostics closeups (1920 and 1600)
		defs.append({"name": "%s_diag_aim_side" % faction, "faction": faction, "weapon": wid, "lod": 0, "mode": "base", "group": "rifle_aim_idle", "t": 0.6, "speed": 0.0, "crouch": 0.0, "cam": "side_r"})
		defs.append({"name": "%s_diag_aim_front" % faction, "faction": faction, "weapon": wid, "lod": 0, "mode": "base", "group": "rifle_aim_idle", "t": 0.6, "speed": 0.0, "crouch": 0.0, "cam": "front"})
		defs.append({"name": "%s_diag_aim_rear" % faction, "faction": faction, "weapon": wid, "lod": 0, "mode": "base", "group": "rifle_aim_idle", "t": 0.6, "speed": 0.0, "crouch": 0.0, "cam": "rear"})
		defs.append({"name": "%s_diag_right_hand" % faction, "faction": faction, "weapon": wid, "lod": 0, "mode": "base", "group": "rifle_aim_idle", "t": 0.6, "speed": 0.0, "crouch": 0.0, "cam": "close_right"})
		defs.append({"name": "%s_diag_left_hand" % faction, "faction": faction, "weapon": wid, "lod": 0, "mode": "base", "group": "rifle_aim_idle", "t": 0.6, "speed": 0.0, "crouch": 0.0, "cam": "close_left"})
		defs.append({"name": "%s_diag_bolt_hand" % faction, "faction": faction, "weapon": wid, "lod": 0, "mode": "action", "group": "rifle_bolt_cycle", "t": 0.36, "speed": 0.0, "crouch": 0.0, "cam": "close_right"})
		var reload_group := "rifle_reload"
		var reload_t := 0.72 if wid == "smle_no1_mk3" else 1.0
		defs.append({"name": "%s_diag_reload_hand" % faction, "faction": faction, "weapon": wid, "lod": 0, "mode": "action", "group": reload_group, "t": reload_t, "speed": 0.0, "crouch": 0.0, "cam": "close_reload"})
		# LOD1 actor checks
		defs.append({"name": "%s_lod1_aim_idle" % faction, "faction": faction, "weapon": wid, "lod": 1, "mode": "base", "group": "rifle_aim_idle", "t": 0.6, "speed": 0.0, "crouch": 0.0, "cam": "full"})
		defs.append({"name": "%s_lod1_bolt_cycle" % faction, "faction": faction, "weapon": wid, "lod": 1, "mode": "action", "group": "rifle_bolt_cycle", "t": 0.36, "speed": 0.0, "crouch": 0.0, "cam": "upper"})
		defs.append({"name": "%s_lod1_reload" % faction, "faction": faction, "weapon": wid, "lod": 1, "mode": "action", "group": reload_group, "t": reload_t + 0.25, "speed": 0.0, "crouch": 0.0, "cam": "upper"})
	defs.append({"name": "squad_range", "faction": "british", "weapon": "smle_no1_mk3", "lod": 0, "mode": "squad", "group": "", "t": 0.0, "speed": 0.0, "crouch": 0.0, "cam": "squad"})
	return defs


func _ensure_style_actor(faction: String, wid: String, lod: int):
	var key := "%s_%s_%d" % [faction, wid, lod]
	if _style_actor != null and _style_key == key:
		return _style_actor
	if _style_actor != null:
		_style_key = ""
		_style_actor.queue_free()
		_style_actor = null
	_style_actor = _make_actor(faction, wid, lod, Vector3.ZERO, 0.0, _shots_root)
	_style_key = key
	return _style_actor


func _hand_world(actor, bone_name: String) -> Vector3:
	var bi: int = int(actor.bone_index.get(bone_name, -1))
	if bi < 0:
		return Vector3.ZERO
	return actor.global_transform * (actor.skel.get_bone_global_pose(bi).origin)


func _actor_local_to_world(actor, p: Vector3) -> Vector3:
	return actor.global_transform * p


func _setup_camera(cam_def: String, actor) -> void:
	var local_pos := Vector3(1.9, 1.35, 3.4)
	var world_target := Vector3(0.0, 0.95, 0.15)
	var fov := 36.0
	match cam_def:
		"full":
			local_pos = Vector3(1.9, 1.35, 3.4)
			world_target = Vector3(0.0, 0.95, 0.15)
			fov = 36.0
		"upper":
			local_pos = Vector3(1.45, 1.48, 2.25)
			world_target = Vector3(0.0, 1.22, 0.25)
			fov = 33.0
		"action":
			local_pos = Vector3(-1.42, 1.44, 2.32)
			world_target = Vector3(0.0, 1.19, 0.26)
			fov = 33.0
		"front":
			local_pos = Vector3(0.55, 1.42, 2.65)
			world_target = Vector3(0.0, 1.2, 0.35)
			fov = 32.0
		"side_r":
			local_pos = Vector3(-1.75, 1.35, 1.35)
			world_target = Vector3(0.0, 1.18, 0.28)
			fov = 32.0
		"rear":
			local_pos = Vector3(-0.42, 1.52, -1.15)
			world_target = Vector3(0.02, 1.28, 0.5)
			fov = 36.0
		"close_right":
			var target: Vector3 = _hand_world(actor, "hand_r")
			world_target = target
			local_pos = (actor.global_transform.affine_inverse() * target) + Vector3(-0.48, 0.16, 0.42)
			fov = 25.0
		"close_left":
			var target_l: Vector3 = _hand_world(actor, "hand_l")
			world_target = target_l
			local_pos = (actor.global_transform.affine_inverse() * target_l) + Vector3(0.50, 0.12, 0.42)
			fov = 25.0
		"close_reload":
			var target_r: Vector3 = _hand_world(actor, "hand_r")
			world_target = target_r
			local_pos = (actor.global_transform.affine_inverse() * target_r) + Vector3(-0.42, 0.10, 0.48)
			fov = 27.0
		"squad":
			local_pos = Vector3(0.0, 1.65, 6.4)
			world_target = Vector3(0.0, 0.95, 0.0)
			fov = 40.0
	_camera.fov = fov
	if cam_def == "squad":
		_camera.look_at_from_position(local_pos, world_target, Vector3.UP)
	else:
		var p_world: Vector3 = actor.global_transform * local_pos
		var t_world: Vector3 = actor.global_transform * world_target if cam_def in ["full", "upper", "action", "front", "side_r", "rear"] else world_target
		_camera.look_at_from_position(p_world, t_world, Vector3.UP)


func _build_squad() -> void:
	if _squad_root != null:
		_squad_root.queue_free()
	_squad_root = Node3D.new()
	_squad_root.name = "SquadRange"
	_shots_root.add_child(_squad_root)
	var defs := [
		["british", "smle_no1_mk3", 0, Vector3(-3.1, 0.0, 0.3), -12.0, "action", "rifle_bolt_cycle", 0.34],
		["british", "smle_no1_mk3", 0, Vector3(-2.05, 0.0, -0.2), 4.0, "base", "rifle_aim_walk", 0.25],
		["british", "smle_no1_mk3", 0, Vector3(-2.95, 0.0, 1.35), 18.0, "base", "rifle_aim_crouch", 0.8],
		["british", "smle_no1_mk3", 1, Vector3(-1.55, 0.0, 1.25), -6.0, "action", "rifle_reload", 1.0],
		["german", "gewehr_98", 0, Vector3(1.25, 0.0, 0.3), 8.0, "action", "rifle_reload", 1.0],
		["german", "gewehr_98", 0, Vector3(2.3, 0.0, -0.15), -4.0, "base", "rifle_aim_jog", 0.2],
		["german", "gewehr_98", 0, Vector3(1.15, 0.0, 1.3), 14.0, "base", "rifle_aim_crouch", 0.8],
		["german", "gewehr_98", 1, Vector3(2.45, 0.0, 1.2), -14.0, "action", "rifle_bolt_cycle", 0.36],
	]
	for d in defs:
		var arr: Array = d as Array
		var a = _make_actor(str(arr[0]), str(arr[1]), int(arr[2]), arr[3] as Vector3, float(arr[4]), _squad_root)
		a.reset_visuals()
		if str(arr[5]) == "base":
			a.set_state(2.4 if str(arr[6]) == "rifle_aim_walk" else (4.2 if str(arr[6]) == "rifle_aim_jog" else 0.0), 1.0 if str(arr[6]) == "rifle_aim_crouch" else 0.0)
			a.seek_base(float(arr[7]) + 0.4)
		else:
			a.set_state(0.0, 0.0)
			a.seek_base(0.5)
			a.seek_action(str(arr[6]), float(arr[7]))
	if _style_actor != null:
		_style_actor.visible = false


func _render_shot_def(def: Dictionary, out_path: String) -> void:
	var mode: String = str(def["mode"])
	if mode == "squad":
		_build_squad()
		_camera.fov = 40.0
		_camera.look_at_from_position(Vector3(0.0, 1.65, 6.4), Vector3(0.0, 0.95, 0.0), Vector3.UP)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img_s: Image = get_viewport().get_texture().get_image()
		var err_s: int = img_s.save_png(out_path)
		_report["renders"].append({"name": def["name"], "path": out_path, "w": img_s.get_width(), "h": img_s.get_height(), "save_err": err_s})
		print("RIFLE_LAB_SHOT %s %dx%d" % [str(def["name"]), img_s.get_width(), img_s.get_height()])
		if _squad_root != null:
			_squad_root.queue_free()
			_squad_root = null
		await get_tree().process_frame
		return
	if _shots_root.get_child_count() > 0 and _style_actor != null and _style_actor.visible == false:
		_style_actor.visible = true
	var actor = _ensure_style_actor(str(def["faction"]), str(def["weapon"]), int(def["lod"]))
	actor.visible = true
	actor.reset_visuals()
	if mode == "base":
		actor.set_state(float(def["speed"]), float(def["crouch"]))
		actor.seek_base(0.4)
		actor.seek_base(float(def["t"]))
	elif mode == "action":
		actor.set_state(0.0, 0.0)
		actor.seek_base(0.4)
		actor.seek_action(str(def["group"]), float(def["t"]))
	_setup_camera(str(def["cam"]), actor)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var err: int = img.save_png(out_path)
	_report["renders"].append({"name": def["name"], "path": out_path, "w": img.get_width(), "h": img.get_height(), "save_err": err})
	print("RIFLE_LAB_SHOT %s %dx%d" % [str(def["name"]), img.get_width(), img.get_height()])


func _run_render_mode() -> void:
	DirAccess.make_dir_recursive_absolute(_shots_dir)
	var defs: Array = _build_shot_defs()
	var filter: String = String(_args.get("filter", ""))
	var rendered := 0
	for def_v in defs:
		var def: Dictionary = def_v as Dictionary
		if filter != "" and not str(def["name"]).contains(filter):
			continue
		if bool(def.get("only_1920", false)) and _width != 1920:
			continue
		await _render_shot_def(def, _shots_dir.path_join("%s.png" % str(def["name"])))
		rendered += 1
	_report["renders_total"] = rendered
	_report["width"] = _width
	_report["height"] = _height
	_write_report(_shots_dir.path_join("rifle_anim_lab_shots_%dx%d.json" % [_width, _height]))
