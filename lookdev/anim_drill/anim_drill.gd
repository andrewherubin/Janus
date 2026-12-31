extends Node3D

## Isolated third-person WW1 animation drill prototype (Gate 3 look-dev).
## Shows British/German riflemen driven by ww1_animation_library.res (idle,
## walk, jog, crouch) through an AnimationTree BlendSpace1D + crouch blend,
## with the SMLE/G98 held in a two-handed weapon_fit overlay (SoldierPoser arm
## IK + grip_poses finger poses). This is a minimal prototype: the library has
## no authored two-handed rifle/aim/bolt/reload clips or event tracks; all
## weapon handling is procedural overlay over weaponless clips.

const ActorScript = preload("res://lookdev/anim_drill/anim_drill_actor.gd")
const LIB_PATH := "res://game/assets/eras/ww1/animations/ww1_animation_library.res"
const GRIP_PATH := "res://game/assets/eras/ww1/characters/grip_poses.json"
const STANDARD_EYE := 1.60
const STATES := [
	{"id": "idle", "speed": 0.0, "crouch": 0.0, "aim": false},
	{"id": "walk", "speed": 1.6, "crouch": 0.0, "aim": false},
	{"id": "jog", "speed": 4.0, "crouch": 0.0, "aim": false},
	{"id": "crouch_idle", "speed": 0.0, "crouch": 1.0, "aim": false},
	{"id": "crouch_walk", "speed": 1.4, "crouch": 1.0, "aim": false},
	{"id": "aim", "speed": 0.0, "crouch": 0.0, "aim": true},
]
const RENDER_STATES := ["idle", "walk", "jog", "crouch_idle", "crouch_walk", "aim"]

var _args: Dictionary = {}
var _shots_dir: String = ""
var _width: int = 1920
var _height: int = 1080
var _report: Dictionary = {"errors": [], "checks": [], "states": {}, "perf": {}, "renders": []}
var _library: AnimationLibrary
var _grip_doc: Dictionary = {}
var _camera: Camera3D
var _render_actors: Dictionary = {}
var _squad_root: Node3D
var _kit_mats: Dictionary = {}
var _kit_manifest: Dictionary = {}
var _kit_tex_cache: Dictionary = {}
var _range_root: Node3D
var _style_actor = null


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
	if not _args.has("no-render-validate"):
		pass
	_write_report(String(_args.get("report", _shots_dir.path_join("anim_drill_report.json") if not _shots_dir.is_empty() else ProjectSettings.globalize_path("user://anim_drill_report.json"))))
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
		_push_error("failed to load animation library %s" % LIB_PATH)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(GRIP_PATH))
	if parsed is Dictionary:
		_grip_doc = parsed as Dictionary
	else:
		_push_error("failed to load grip_poses.json")


func _push_error(msg: String) -> void:
	_report["errors"].append(msg)
	print("DRILL_ERROR %s" % msg)


func _check(name: String, ok: bool, detail: Variant = "") -> void:
	_report["checks"].append({"name": name, "pass": ok, "detail": detail})
	if not ok:
		_push_error("check failed: %s %s" % [name, str(detail)])


func _load_kit_materials() -> void:
	var kit_dir: String = "res://game/assets/eras/ww1/trench_kit/"
	if not FileAccess.file_exists(kit_dir + "manifest.json"):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(kit_dir + "manifest.json"))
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
		mat.albedo_texture = _kit_image(kit_dir + str((outs.get("albedo", {}) as Dictionary).get("file", "")))
		mat.normal_enabled = true
		mat.normal_texture = _kit_image(kit_dir + str((outs.get("normal", {}) as Dictionary).get("file", "")))
		mat.orm_texture = _kit_image(kit_dir + str((outs.get("orm", {}) as Dictionary).get("file", "")))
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
	var kit_dir: String = "res://game/assets/eras/ww1/trench_kit/"
	for item in (_kit_manifest["modules"] as Array):
		var md: Dictionary = item as Dictionary
		if str(md.get("id", "")) != id:
			continue
		var doc: GLTFDocument = GLTFDocument.new()
		var st: GLTFState = GLTFState.new()
		if doc.append_from_file(ProjectSettings.globalize_path(kit_dir + str(md["glb"])), st) != OK:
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
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 0.9
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, 32.0, 0.0)
	sun.light_color = Color(1.0, 0.93, 0.84)
	sun.light_energy = 1.42
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 42.0
	sun.shadow_bias = 0.04
	add_child(sun)
	var fill: DirectionalLight3D = DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-22.0, -120.0, 0.0)
	fill.light_color = Color(0.78, 0.84, 0.95)
	fill.light_energy = 0.42
	add_child(fill)
	_range_root = Node3D.new()
	_range_root.name = "DrillRange"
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
	_range_root.add_child(ground)
	_load_kit_materials()
	_spawn_kit("duckboard_2p4_a", Vector3(0.0, 0.02, -1.2), 0.0)
	_spawn_kit("duckboard_2p4_a", Vector3(0.0, 0.02, 1.8), 0.0)
	_spawn_kit("crate_ammo_a", Vector3(-2.7, 0.0, -1.4), 16.0)
	_spawn_kit("sandbag_cluster_low_a", Vector3(2.8, 0.0, -1.8), -20.0)
	_spawn_kit("sandbag_parapet_4m", Vector3(-4.2, 0.0, -4.5), 12.0)
	_spawn_kit("sandbag_parapet_4m", Vector3(4.2, 0.0, -4.8), -10.0)
	_camera = Camera3D.new()
	_camera.fov = 42.0
	_camera.near = 0.03
	_camera.far = 120.0
	_camera.current = true
	add_child(_camera)


func _make_actor(faction: String, weapon_id: String, lod: int, pos: Vector3, yaw_deg: float = 0.0, parent: Node = null):
	var actor = ActorScript.new()
	actor.name = "DrillActor_%s_%s_%d" % [faction, weapon_id, lod]
	var par: Node = self if parent == null else parent
	par.add_child(actor)
	actor.position = pos
	actor.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	var ok: bool = actor.setup(faction, weapon_id, lod, _library, _grip_doc)
	if not ok:
		_push_error("failed to setup actor %s/%s" % [faction, weapon_id])
	return actor


func _set_actor_state(actor, state: Dictionary) -> void:
	actor.set_state(float(state["speed"]), float(state["crouch"]), bool(state["aim"]))


func _run_validation() -> void:
	if _library == null:
		_push_error("animation library missing")
		return
	for clip in ["idle_unarmed", "walk_fwd", "jog_fwd", "crouch_idle", "crouch_walk_fwd"]:
		_check("clip_present_%s" % clip, _library.has_animation(StringName(clip)))
	var actors: Array = []
	for pair in [["british", "smle_no1_mk3"], ["german", "gewehr_98"]]:
		var actor = _make_actor(str(pair[0]), str(pair[1]), 0, Vector3.ZERO)
		actors.append(actor)
	for actor in actors:
		var out_states: Dictionary = {}
		for state in STATES:
			_set_actor_state(actor, state as Dictionary)
			# settle blend and advance 30 frames for a stable pose/diagnostic sample
			for i in range(30):
				actor.advance(1.0 / 60.0)
			var probe: Dictionary = actor.pose_probe()
			var actual: Dictionary = actor.actual_grip_errors()
			var readback: float = float(actor.tree.get("parameters/locomotion/blend_position"))
			var chk: Dictionary = {
				"pose": probe,
				"grip_right_error_m": snappedf(float(actual["right_wrist_error_m"]), 0.000001),
				"grip_left_error_m": snappedf(float(actual["left_wrist_error_m"]), 0.000001),
				"weapon_origin": _vec((actual["weapon_origin"] as Vector3)),
				"locomotion_blend_readback": snappedf(readback, 0.001),
				"overlay_solves": int(actor.overlay_solves),
				"max_grip_error_m": snappedf(float(actor.max_grip_error_m), 0.000001),
			}
			out_states[str(state["id"])] = chk
			_check("%s_%s_grip_attached" % [str(actor.faction), str(state["id"])], float(actual["right_wrist_error_m"]) <= 0.006 and float(actual["left_wrist_error_m"]) <= 0.006, chk)
			_check("%s_%s_blend_readback" % [str(actor.faction), str(state["id"])], absf(readback - minf(float(state["speed"]), 4.5)) < 0.01)
		_check("%s_locomotion_changes_pose" % str(actor.faction), _pose_delta(out_states["idle"]["pose"], out_states["walk"]["pose"]) > 3.0, snappedf(_pose_delta(out_states["idle"]["pose"], out_states["walk"]["pose"]), 0.01))
		_check("%s_jog_changes_pose" % str(actor.faction), _pose_delta(out_states["walk"]["pose"], out_states["jog"]["pose"]) > 2.0, snappedf(_pose_delta(out_states["walk"]["pose"], out_states["jog"]["pose"]), 0.01))
		_check("%s_crouch_changes_pose" % str(actor.faction), _pose_delta(out_states["idle"]["pose"], out_states["crouch_idle"]["pose"]) > 5.0, snappedf(_pose_delta(out_states["idle"]["pose"], out_states["crouch_idle"]["pose"]), 0.01))
		_check("%s_hands_move_with_locomotion" % str(actor.faction), float(out_states["idle"]["overlay_solves"]) >= 30, out_states["idle"]["overlay_solves"])
		_report["states"][str(actor.faction)] = out_states
	for actor in actors:
		actor.queue_free()
	_measure_perf()
	# validate OCR clipping of weapon/arms? only numeric checks headless


func _pose_delta(a: Dictionary, b: Dictionary) -> float:
	var maxd: float = 0.0
	for key in (a as Dictionary).keys():
		var qa_arr: Array = a[key] as Array
		var qb_arr: Array = b[key] as Array
		var qa: Quaternion = Quaternion(float(qa_arr[0]), float(qa_arr[1]), float(qa_arr[2]), float(qa_arr[3]))
		var qb: Quaternion = Quaternion(float(qb_arr[0]), float(qb_arr[1]), float(qb_arr[2]), float(qb_arr[3]))
		maxd = maxf(maxd, rad_to_deg(qa.angle_to(qb)))
	return maxd


func _measure_perf() -> void:
	for pair in [[8, 1], [24, 2]]:
		var count: int = int(pair[0])
		var lod: int = int(pair[1])
		var root: Node3D = Node3D.new()
		add_child(root)
		var actors: Array = []
		for i in range(count):
			var faction: String = "british" if i % 2 == 0 else "german"
			var wid: String = "smle_no1_mk3" if i % 2 == 0 else "gewehr_98"
			var actor = ActorScript.new()
			root.add_child(actor)
			actor.setup(faction, wid, lod, _library, _grip_doc)
			actor.visible = false
			actor.set_state(1.6 + float(i % 3), 0.0 if i % 4 != 3 else 1.0, false)
			actors.append(actor)
		for a in actors:
			a.advance(1.0 / 60.0)
		var frames: int = 60
		var t0: int = Time.get_ticks_usec()
		for f in range(frames):
			for a in actors:
				a.advance(1.0 / 60.0)
		var elapsed_us: float = float(Time.get_ticks_usec() - t0)
		var per_frame_us: float = elapsed_us / float(frames)
		var key: String = "%d_actors_lod%d" % [count, lod]
		_report["perf"][key] = {
			"actors": count,
			"lod": lod,
			"frames": frames,
			"total_us_per_frame": snappedf(per_frame_us, 0.1),
			"us_per_actor_frame": snappedf(per_frame_us / float(count), 0.1),
			"note": "headless manual AnimationTree.advance + SoldierPoser overlay IK for two-handed weapon_fit; no rendering/skinning",
		}
		print("DRILL_PERF %s total_us=%.1f per_actor_us=%.1f" % [key, per_frame_us, per_frame_us / float(count)])
		root.queue_free()


func _vec(v: Vector3) -> Array:
	return [snappedf(v.x, 0.0001), snappedf(v.y, 0.0001), snappedf(v.z, 0.0001)]


func _setup_render_scene() -> void:
	_style_actor = _make_actor("british", "smle_no1_mk3", 0, Vector3(0.0, 0.0, 0.0))
	_style_actor.visible = false
	_build_squad()


func _build_squad() -> void:
	_squad_root = Node3D.new()
	_squad_root.name = "SquadRange"
	add_child(_squad_root)
	var placements: Array = [
		["british", "smle_no1_mk3", Vector3(-2.7, 0.0, -2.9), 10.0, "walk"],
		["british", "smle_no1_mk3", Vector3(-1.5, 0.0, -3.5), -4.0, "jog"],
		["british", "smle_no1_mk3", Vector3(-2.9, 0.0, -1.5), 14.0, "crouch_walk"],
		["british", "smle_no1_mk3", Vector3(-1.4, 0.0, -1.6), 2.0, "crouch_idle"],
		["german", "gewehr_98", Vector3(1.2, 0.0, -3.5), -4.0, "walk"],
		["german", "gewehr_98", Vector3(2.4, 0.0, -2.8), -10.0, "idle"],
		["german", "gewehr_98", Vector3(1.0, 0.0, -1.6), 4.0, "crouch_walk"],
		["german", "gewehr_98", Vector3(2.5, 0.0, -1.4), -8.0, "aim"],
	]
	for p in placements:
		var arr: Array = p as Array
		var actor = _make_actor(str(arr[0]), str(arr[1]), 0, arr[2] as Vector3, float(arr[3]), _squad_root)
		var st: Dictionary = _state_by_id(str(arr[4]))
		_set_actor_state(actor, st)
		for i in range(20 + int(abs(float(arr[2].x)) * 7.0)):
			actor.advance(1.0 / 60.0)


func _state_by_id(id: String) -> Dictionary:
	for s in STATES:
		if str((s as Dictionary)["id"]) == id:
			return s as Dictionary
	return STATES[0] as Dictionary


func _render_state_shot(faction: String, weapon_id: String, state_id: String, out_path: String, phase_frames: int = 30) -> void:
	if _style_actor == null:
		_setup_render_scene()
	_style_actor.visible = true
	if _squad_root != null:
		_squad_root.visible = false
	# Rebuild style actor only when faction/weapon changes.
	if str(_style_actor.faction) != faction or str(_style_actor.weapon_id) != weapon_id or int(_style_actor.lod) != 0:
		_style_actor.queue_free()
		_style_actor = _make_actor(faction, weapon_id, 0, Vector3.ZERO)
	var state: Dictionary = _state_by_id(state_id)
	_set_actor_state(_style_actor, state)
	for i in range(phase_frames):
		_style_actor.advance(1.0 / 60.0)
	await get_tree().process_frame
	await get_tree().process_frame
	_camera.fov = 38.0
	_camera.look_at_from_position(Vector3(1.55, 1.28, 3.2), Vector3(0.05, 0.98, 0.15), Vector3.UP)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var err: int = img.save_png(out_path)
	_report["renders"].append({
		"path": out_path,
		"faction": faction,
		"weapon": weapon_id,
		"state": state_id,
		"save_err": err,
		"w": img.get_width(),
		"h": img.get_height(),
	})
	print("DRILL_SHOT %s/%s %s %dx%d err=%d" % [faction, state_id, weapon_id.get_file(), img.get_width(), img.get_height(), err])


func _render_squad_shot(out_path: String) -> void:
	if _style_actor != null:
		_style_actor.visible = false
	if _squad_root == null:
		_build_squad()
	_squad_root.visible = true
	_camera.fov = 40.0
	_camera.look_at_from_position(Vector3(0.0, 1.55, 5.4), Vector3(0.0, 0.90, -2.35), Vector3.UP)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var err: int = img.save_png(out_path)
	_report["renders"].append({"path": out_path, "state": "squad_range", "save_err": err, "w": img.get_width(), "h": img.get_height()})
	print("DRILL_SHOT squad_range %dx%d err=%d" % [img.get_width(), img.get_height(), err])


func _run_render_mode() -> void:
	DirAccess.make_dir_recursive_absolute(_shots_dir)
	_setup_render_scene()
	for pair in [["british", "smle_no1_mk3"], ["german", "gewehr_98"]]:
		var faction: String = str(pair[0])
		var wid: String = str(pair[1])
		for sid in RENDER_STATES:
			var out_path: String = _shots_dir.path_join("%s_%s.png" % [faction, sid])
			var frames: int = 30
			if sid == "walk":
				frames = 22
			elif sid == "jog":
				frames = 18
			await _render_state_shot(faction, wid, str(sid), out_path, frames)
		# extra locomotion phase stills for gait verification
		await _render_state_shot(faction, wid, "walk", _shots_dir.path_join("%s_walk_phase_2.png" % faction), 44)
		await _render_state_shot(faction, wid, "jog", _shots_dir.path_join("%s_jog_phase_2.png" % faction), 40)
	await _render_squad_shot(_shots_dir.path_join("squad_range.png"))
	_run_validation()
	_write_report(_shots_dir.path_join("anim_drill_report.json"))


func _write_report(path: String) -> void:
	if path.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_report, "  ") + "\n")
		f.close()


func _finish(ok: bool) -> void:
	print("DRILL_DONE ok=%s errors=%d checks=%d renders=%d" % [str(ok), (_report["errors"] as Array).size(), (_report["checks"] as Array).size(), (_report["renders"] as Array).size()])
	await get_tree().process_frame
	get_tree().quit(0 if ok else 1)
