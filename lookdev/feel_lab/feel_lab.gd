extends Node3D

## Isolated Gate 3 Rifle Feel Lab: heavy-simulation SMLE No.1 MkIII and
## Gewehr 98 first-person handling, weapon-part animation, grip-pose arm IK,
## ADS sight alignment, camera feel stack, event-driven FX/audio hooks,
## Forward+ evidence renders and deterministic headless telemetry.

const TimelineScript = preload("res://game/src/rules/ww1_action_timeline.gd")
const FeelRigScript = preload("res://lookdev/feel_lab/feel_rig.gd")
const FeelAudioScript = preload("res://lookdev/feel_lab/feel_audio.gd")

const GRIP_POSES_PATH := "res://game/assets/eras/ww1/characters/grip_poses.json"
const FRAME := 1.0 / 60.0
const TELEMETRY_DIR := "res://lookdev/feel_lab/telemetry"
const STAND_EYE_HEIGHT := 1.60
const CROUCH_EYE_HEIGHT := 1.15
const CROUCH_TRANSITION_S := 0.18
const LANDING_PITCH_PER_M := 70.0
const CAMERA_RECOIL_VERTICAL := 1.65
const CAMERA_RECOIL_HORIZONTAL := 0.65
const CAMERA_RECOIL_RECOVERY := 9.0
const WEAPONS := [
	{"id": "smle_no1_mk3", "faction": "british", "arms": "british"},
	{"id": "gewehr_98", "faction": "german", "arms": "german"},
]
const SHOT_STATES := [
	"hip_idle", "hip_walk", "ads", "fire_kick", "bolt_release", "bolt_unlock", "bolt_back",
	"bolt_forward_lock", "bolt_lock", "dry_fire", "reload_out", "reload_release",
	"reload_drop", "reload_fetch", "reload_insert", "reload_seat", "reload_in",
	"reload_bolt_close", "sprint_lowered", "sprint_out_raise", "crouch", "landing",
]

var _args: Dictionary = {}
var _mode: String = ""
var _verbose: bool = false
var _grip_doc: Dictionary = {}
var _rigs: Dictionary = {}
var _viewmodel_roots: Dictionary = {}
var _rig: RefCounted
var _active_weapon: String = "smle_no1_mk3"
var _timeline: RefCounted

var _env: Environment
var _world_env: WorldEnvironment
var _sun: DirectionalLight3D
var _fill: DirectionalLight3D
var _rim: DirectionalLight3D
var _range_root: Node3D

var _camera_pivot: Node3D
var _recoil_pivot: Node3D
var _feel_pivot: Node3D
var _camera: Camera3D
var _viewmodel_root: Node3D
var _view_motion_state: Dictionary = {}
var _last_view_frame: Dictionary = {}
var _last_snapshot: Dictionary = {}
var _frame_ctx: Dictionary = {}
var _crouch_blend: float = 0.0
var _crouch_target: float = 0.0
var _look_yaw: float = 0.0
var _look_pitch: float = 0.0
var _landing_dip: float = 0.0
var _camera_recoil_pitch_deg: float = 0.0
var _camera_recoil_yaw_deg: float = 0.0
var _lab_shot_index: int = 0
var _event_log: Array = []
var _audio_cues: Array = []
var _mouse_captured: bool = false
var _kit_mats: Dictionary = {}
var _kit_manifest: Dictionary = {}
var _kit_tex_cache: Dictionary = {}
var _audio: RefCounted
var _audio_ready: bool = false
var _footstep_accum: float = 0.0
var _footsteps_triggered: int = 0
var _feel_std: Dictionary = {}


func _ready() -> void:
	_args = _parse_args()
	_mode = String(_args.get("mode", ""))
	if _args.has("headless-run") or _args.has("telemetry-out"):
		_mode = "telemetry"
	if _args.has("shots"):
		_mode = "shots"
	elif _args.has("shot"):
		_mode = "shot"
	_verbose = _args.has("verbose")
	var width: int = int(_args.get("width", "1920"))
	var height: int = int(_args.get("height", "1080"))
	_load_grip_poses()
	_load_feel_standards()
	if _mode != "telemetry":
		_configure_window(width, height)
		_configure_render_server()
		_build_environment()
		_build_lights()
		_build_range()
	_build_camera_stack()
	_build_rigs()
	_build_audio()
	var active_id: String = String(_args.get("weapon", "smle_no1_mk3"))
	if active_id != "smle_no1_mk3" and active_id != "gewehr_98":
		active_id = "smle_no1_mk3"
	_reset_simulation(active_id)
	if _args.has("reload-shots"):
		_mode = "reload_sequence"
	if _mode == "reload_sequence":
		await _run_reload_sequence()
		return
	if _mode == "telemetry":
		await _run_telemetry_and_quit()
		return
	if _mode == "shots":
		await _run_shots()
		return
	if _mode == "shot":
		await _run_single_shot()
		return
	_print_banner(width, height)


func _parse_args() -> Dictionary:
	var out: Dictionary = {}
	for raw in OS.get_cmdline_user_args():
		var s: String = String(raw)
		if not s.begins_with("--"):
			continue
		var stripped: String = s.substr(2)
		var idx: int = stripped.find("=")
		if idx >= 0:
			out[stripped.substr(0, idx)] = stripped.substr(idx + 1)
		else:
			out[stripped] = "1"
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


func _configure_render_server() -> void:
	if DisplayServer.get_name() == "headless":
		return
	RenderingServer.directional_shadow_atlas_set_size(2048, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(1)
	get_viewport().msaa_3d = Viewport.MSAA_2X
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	get_viewport().use_taa = false


func _load_grip_poses() -> void:
	if not FileAccess.file_exists(GRIP_POSES_PATH):
		push_error("missing grip poses: %s" % GRIP_POSES_PATH)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(GRIP_POSES_PATH))
	if parsed is Dictionary:
		_grip_doc = parsed as Dictionary
	var poses: Dictionary = _grip_doc.get("poses", {}) as Dictionary
	if not poses.has("rifle_right_grip") or not poses.has("rifle_left_support"):
		push_error("grip_poses.json missing rifle grip presets")


func _load_feel_standards() -> void:
	var path: String = "res://docs/design/ww1_standards.json"
	if not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		var wf: Variant = (parsed as Dictionary).get("weapon_feel", {})
		if wf is Dictionary:
			_feel_std = wf as Dictionary


func _feel_limit(key: String, fallback: float) -> float:
	return float(_feel_std.get(key, fallback))


func _build_environment() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	var sky: Sky = Sky.new()
	var hdr_path: String = "res://game/assets/eras/ww1/terrain/sky_overcast_soil_2k.hdr"
	var hdr_tex: Texture2D = null
	if ResourceLoader.exists(hdr_path):
		hdr_tex = load(hdr_path) as Texture2D
	if hdr_tex != null:
		var pano: PanoramaSkyMaterial = PanoramaSkyMaterial.new()
		pano.panorama = hdr_tex
		pano.energy_multiplier = 0.74
		sky.sky_material = pano
	else:
		var sm: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
		sm.sky_top_color = Color(0.47, 0.51, 0.56)
		sm.sky_horizon_color = Color(0.76, 0.77, 0.76)
		sm.ground_bottom_color = Color(0.20, 0.18, 0.15)
		sm.ground_horizon_color = Color(0.48, 0.48, 0.45)
		sm.sun_angle_max = 65.0
		sm.sun_curve = 0.25
		sm.sky_energy_multiplier = 1.0
		sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_energy = 0.66
	_env.ambient_light_sky_contribution = 1.0
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_exposure = 0.95
	_env.tonemap_white = 4.0
	_env.ssao_enabled = false
	_env.ssr_enabled = false
	_env.ssil_enabled = false
	_env.sdfgi_enabled = false
	_env.glow_enabled = true
	_env.glow_intensity = 0.18
	_env.glow_strength = 0.85
	_env.glow_bloom = 0.03
	_env.glow_hdr_threshold = 1.30
	_env.fog_enabled = true
	_env.fog_light_color = Color(0.58, 0.62, 0.64)
	_env.fog_light_energy = 0.90
	_env.fog_sun_scatter = 0.10
	_env.fog_density = 0.006
	_env.fog_sky_affect = 0.45
	_env.adjustment_enabled = true
	_env.adjustment_brightness = 1.0
	_env.adjustment_contrast = 1.10
	_env.adjustment_saturation = 0.90
	_world_env = WorldEnvironment.new()
	_world_env.name = "WorldEnvironment"
	_world_env.environment = _env
	add_child(_world_env)


func _build_lights() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_sun = DirectionalLight3D.new()
	_sun.name = "Sun"
	_sun.rotation_degrees = Vector3(-42.0, 30.0, 0.0)
	_sun.light_color = Color(1.0, 0.92, 0.82)
	_sun.light_energy = 1.45
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_split_1 = 0.35
	_sun.directional_shadow_max_distance = 40.0
	_sun.directional_shadow_blend_splits = true
	_sun.shadow_bias = 0.04
	_sun.shadow_normal_bias = 1.4
	_sun.shadow_blur = 1.0
	add_child(_sun)
	_fill = DirectionalLight3D.new()
	_fill.name = "SkyFill"
	_fill.rotation_degrees = Vector3(-20.0, -120.0, 0.0)
	_fill.light_color = Color(0.78, 0.84, 0.95)
	_fill.light_energy = 0.42
	_fill.shadow_enabled = false
	add_child(_fill)
	_rim = DirectionalLight3D.new()
	_rim.name = "Rim"
	_rim.rotation_degrees = Vector3(-26.0, -155.0, 0.0)
	_rim.light_color = Color(0.92, 0.95, 1.0)
	_rim.light_energy = 0.48
	_rim.shadow_enabled = false
	add_child(_rim)


func _build_range() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_range_root = Node3D.new()
	_range_root.name = "LabRange"
	add_child(_range_root)
	var ground_mat: StandardMaterial3D = StandardMaterial3D.new()
	ground_mat.albedo_color = Color(0.42, 0.37, 0.30)
	ground_mat.albedo_texture = _build_ground_texture()
	ground_mat.uv1_scale = Vector3(22.0, 22.0, 1.0)
	ground_mat.roughness = 0.9
	ground_mat.metallic = 0.0
	var ground_mesh: PlaneMesh = PlaneMesh.new()
	ground_mesh.size = Vector2(140.0, 140.0)
	ground_mesh.subdivide_width = 1
	ground_mesh.subdivide_depth = 1
	var ground: MeshInstance3D = MeshInstance3D.new()
	ground.name = "MudGround"
	ground.mesh = ground_mesh
	ground.material_override = ground_mat
	ground.position = Vector3(0.0, 0.0, -20.0)
	_range_root.add_child(ground)
	_load_kit_materials()
	_spawn_kit("duckboard_2p4_a", Vector3(0.0, 0.02, -4.6), 0.0, 0.0, 1.15)
	_spawn_kit("duckboard_2p4_a", Vector3(0.15, 0.02, -7.25), 0.0, 0.0, 1.15)
	_spawn_kit("crate_ammo_a", Vector3(-2.05, 0.0, -5.55), 18.0)
	_spawn_kit("crate_ammo_a", Vector3(-2.65, 0.34, -5.82), -12.0)
	_spawn_kit("sandbag_cluster_low_a", Vector3(2.05, 0.0, -5.3), -15.0)
	_spawn_kit("sandbag_cluster_low_a", Vector3(2.95, 0.0, -5.95), 22.0)
	_spawn_kit("sandbag_parapet_4m", Vector3(-5.1, 0.0, -9.6), 10.0)
	_spawn_kit("sandbag_parapet_4m", Vector3(5.4, 0.0, -10.6), -7.0)
	_spawn_kit("sandbag_parapet_4m", Vector3(-3.8, 0.0, -16.5), 22.0)
	_spawn_kit("sandbag_parapet_4m", Vector3(4.9, 0.0, -18.5), -24.0)
	for bx in [-11.0, -6.5, -2.0, 2.5, 7.0, 11.5]:
		_spawn_kit("sandbag_parapet_4m", Vector3(float(bx), 0.0, -31.0 + absf(float(bx)) * 0.25), 0.0)

	var face_tex: ImageTexture = _build_target_texture()
	var face_mat: StandardMaterial3D = StandardMaterial3D.new()
	face_mat.albedo_texture = face_tex
	face_mat.roughness = 0.82
	var wood_mat: StandardMaterial3D = StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.25, 0.19, 0.13)
	wood_mat.roughness = 0.84
	var targets: Array = [
		{"pos": Vector3(0.0, 1.60, -12.0), "size": Vector2(0.72, 0.98), "yaw": 0.0},
		{"pos": Vector3(-2.7, 1.55, -19.0), "size": Vector2(0.60, 0.82), "yaw": 8.0},
		{"pos": Vector3(3.3, 1.55, -24.0), "size": Vector2(0.62, 0.86), "yaw": -7.0},
	]
	for t in targets:
		var td: Dictionary = t as Dictionary
		var holder: Node3D = Node3D.new()
		holder.position = td["pos"] as Vector3
		holder.rotation_degrees = Vector3(0.0, float(td["yaw"]), 0.0)
		_range_root.add_child(holder)
		var size: Vector2 = td["size"] as Vector2
		var quad: QuadMesh = QuadMesh.new()
		quad.size = size
		var face: MeshInstance3D = MeshInstance3D.new()
		face.mesh = quad
		face.material_override = face_mat
		holder.add_child(face)
		var post_mesh: BoxMesh = BoxMesh.new()
		post_mesh.size = Vector3(0.07, 2.4, 0.07)
		var post: MeshInstance3D = MeshInstance3D.new()
		post.mesh = post_mesh
		post.material_override = wood_mat
		post.position = Vector3(0.0, -0.20, -0.045)
		holder.add_child(post)


func _build_ground_texture() -> ImageTexture:
	var img: Image = Image.create(256, 256, false, Image.FORMAT_RGB8)
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = 1916
	noise.frequency = 0.035
	noise.fractal_octaves = 4
	for y in range(256):
		for x in range(256):
			var n: float = clampf(noise.get_noise_2d(float(x), float(y)) * 0.5 + 0.5, 0.0, 1.0)
			var patch: float = clampf(noise.get_noise_2d(float(x) * 0.22 + 40.0, float(y) * 0.22 - 17.0) * 0.5 + 0.5, 0.0, 1.0)
			var v: float = 0.55 + 0.30 * n + 0.15 * patch
			img.set_pixel(x, y, Color(0.52 * v, 0.46 * v, 0.37 * v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _load_kit_image(res_path: String) -> ImageTexture:
	if _kit_tex_cache.has(res_path):
		return _kit_tex_cache[res_path] as ImageTexture
	var img: Image = Image.new()
	var err: int = img.load(ProjectSettings.globalize_path(res_path))
	if err != OK:
		push_error("kit texture load failed %s" % res_path)
		return null
	img.convert(Image.FORMAT_RGBA8)
	img.generate_mipmaps()
	img.compress(Image.COMPRESS_BPTC, Image.COMPRESS_SOURCE_GENERIC)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_kit_tex_cache[res_path] = tex
	return tex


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
		mat.albedo_texture = _load_kit_image(kit_dir + str((outs.get("albedo", {}) as Dictionary).get("file", "")))
		mat.normal_enabled = true
		mat.normal_texture = _load_kit_image(kit_dir + str((outs.get("normal", {}) as Dictionary).get("file", "")))
		mat.orm_texture = _load_kit_image(kit_dir + str((outs.get("orm", {}) as Dictionary).get("file", "")))
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 1.0
		mat.metallic = 1.0
		mat.ao_enabled = true
		_kit_mats[mname] = mat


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
		var err: int = doc.append_from_file(ProjectSettings.globalize_path(kit_dir + str(md["glb"])), st)
		if err != OK:
			push_error("kit GLB load failed %s" % id)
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


func _spawn_kit(id: String, pos: Vector3, yaw_deg: float, tilt_x_deg: float = 0.0, scale: float = 1.0) -> void:
	var base: Node3D = _kit_scene(id)
	if base == null:
		return
	if scale != 1.0:
		base.scale = Vector3(scale, scale, scale)
	base.position = pos
	base.rotation_degrees = Vector3(tilt_x_deg, yaw_deg, 0.0)
	_range_root.add_child(base)


func _build_target_texture() -> ImageTexture:
	var img: Image = Image.create(256, 256, false, Image.FORMAT_RGB8)
	var bg: Color = Color(0.74, 0.70, 0.58)
	var ring_dark: Color = Color(0.16, 0.15, 0.13)
	var ring_mid: Color = Color(0.34, 0.31, 0.25)
	for y in range(256):
		for x in range(256):
			var dx: float = (float(x) + 0.5) / 256.0 - 0.5
			var dy: float = (float(y) + 0.5) / 256.0 - 0.5
			var r: float = sqrt(dx * dx + dy * dy)
			var c: Color = bg
			if r < 0.035:
				c = ring_dark
			elif r < 0.085:
				c = Color(0.66, 0.28, 0.20)
			elif r < 0.150:
				c = ring_dark
			elif r < 0.215:
				c = Color(0.69, 0.65, 0.54)
			elif r < 0.290:
				c = ring_mid
			elif r < 0.370:
				c = Color(0.69, 0.65, 0.54)
			elif r < 0.400:
				c = ring_dark
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _build_camera_stack() -> void:
	_camera_pivot = Node3D.new()
	_camera_pivot.name = "CameraPivot"
	_camera_pivot.position = Vector3(0.0, STAND_EYE_HEIGHT, 0.0)
	add_child(_camera_pivot)
	_recoil_pivot = Node3D.new()
	_recoil_pivot.name = "RecoilPivot"
	_camera_pivot.add_child(_recoil_pivot)
	_feel_pivot = Node3D.new()
	_feel_pivot.name = "FeelPivot"
	_recoil_pivot.add_child(_feel_pivot)
	_camera = Camera3D.new()
	_camera.name = "FPCamera"
	_camera.near = 0.02
	_camera.far = 220.0
	_camera.fov = float(TimelineScript.HIP_FOV_DEG)
	_camera.current = true
	_feel_pivot.add_child(_camera)


func _build_rigs() -> void:
	for item in WEAPONS:
		var w: Dictionary = item as Dictionary
		var wid: String = String(w["id"])
		var faction: String = String(w["arms"])
		var vm_root: Node3D = Node3D.new()
		vm_root.name = "Viewmodel_" + wid
		vm_root.visible = false
		_camera.add_child(vm_root)
		_viewmodel_roots[wid] = vm_root
		var rig: RefCounted = FeelRigScript.new()
		var ok: bool = bool(rig.setup(vm_root, wid, faction, _grip_doc))
		if not ok:
			push_error("failed to build feel rig for %s" % wid)
		_rigs[wid] = rig


func _build_audio() -> void:
	_audio = FeelAudioScript.new()
	_audio_ready = bool(_audio.setup(self, _camera))
	if not _audio_ready:
		push_warning("Feel Lab audio unavailable: %s" % str(_audio.init_error))


func _exit_tree() -> void:
	if _audio != null:
		_audio.shutdown()
		_audio = null
		_audio_ready = false


func _set_active_weapon(wid: String) -> void:
	if not _rigs.has(wid):
		push_error("unknown weapon rig %s" % wid)
		return
	_active_weapon = wid
	for key in _viewmodel_roots.keys():
		var node: Node3D = _viewmodel_roots[key] as Node3D
		node.visible = str(key) == wid
	_rig = _rigs[wid] as RefCounted
	_viewmodel_root = _viewmodel_roots[wid] as Node3D


func _reset_simulation(weapon_id: String, initial_rounds: int = -1) -> void:
	_set_active_weapon(weapon_id)
	_timeline = TimelineScript.new(weapon_id, initial_rounds)
	_rig.set_timeline(_timeline)
	_view_motion_state = ViewMotionRules.initial_state()
	_last_view_frame = {"state": _view_motion_state, "position": Vector3.ZERO, "rotation": Vector3.ZERO}
	_crouch_blend = 0.0
	_crouch_target = 0.0
	_look_yaw = 0.0
	_look_pitch = 0.0
	_landing_dip = 0.0
	_camera_recoil_pitch_deg = 0.0
	_camera_recoil_yaw_deg = 0.0
	_lab_shot_index = 0
	_event_log = []
	_audio_cues = []
	_footstep_accum = 0.0
	_footsteps_triggered = 0
	if _audio != null:
		_audio.reset()
	_last_snapshot = _timeline.current_state()
	var ctx: Dictionary = {
		"crouch_blend": 0.0, "look_yaw": 0.0, "look_pitch": 0.0,
		"view_state": _view_motion_state, "active": true,
	}
	_frame_ctx = ctx
	_rig.apply_snapshot(_last_snapshot, 0.0, ctx)
	_update_camera_nodes({})


func _camera_world_xf() -> Transform3D:
	if _camera.is_inside_tree():
		return _camera.global_transform
	var xf: Transform3D = Transform3D.IDENTITY
	var cur: Node = _camera
	while cur != null:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


func _eye_height() -> float:
	return lerpf(STAND_EYE_HEIGHT, CROUCH_EYE_HEIGHT, MovementRules.smooth_blend(_crouch_blend))


func _update_camera_nodes(vm_frame: Dictionary) -> void:
	_camera_pivot.position = Vector3(0.0, _eye_height(), 0.0)
	_camera_pivot.rotation = Vector3(_look_pitch, _look_yaw, 0.0)
	_recoil_pivot.rotation = Vector3(deg_to_rad(_camera_recoil_pitch_deg), deg_to_rad(_camera_recoil_yaw_deg), 0.0)
	var pos: Vector3 = Vector3.ZERO
	var rot: Vector3 = Vector3.ZERO
	if not vm_frame.is_empty():
		pos = vm_frame.get("position", Vector3.ZERO) as Vector3
		rot = vm_frame.get("rotation", Vector3.ZERO) as Vector3
	_feel_pivot.position = pos + Vector3(0.0, _landing_dip, 0.0)
	_feel_pivot.rotation = rot + Vector3(deg_to_rad(_landing_dip * LANDING_PITCH_PER_M), 0.0, 0.0)
	var fov: float = float(TimelineScript.HIP_FOV_DEG)
	if not _last_snapshot.is_empty():
		fov = float(_last_snapshot.get("fov_deg", TimelineScript.HIP_FOV_DEG))
	_camera.fov = fov


func _apply_camera_recoil(snapshot: Dictionary) -> void:
	var aim: float = clampf(float(snapshot.get("aim_blend", 0.0)), 0.0, 1.0)
	var imp: Dictionary = CombatBallistics.recoil_impulse(
		CAMERA_RECOIL_VERTICAL, CAMERA_RECOIL_HORIZONTAL, 0.0, _lab_shot_index, aim, 0.0, 0.0
	)
	_camera_recoil_pitch_deg += float(imp["vertical"])
	_camera_recoil_yaw_deg += float(imp["horizontal"])
	_lab_shot_index += 1


func advance_frame(dt: float, timeline_input: Dictionary = {}, motion: Dictionary = {}) -> Dictionary:
	if _timeline == null or _rig == null:
		return {}
	if timeline_input.has("crouched"):
		_crouch_target = 1.0 if bool(timeline_input["crouched"]) else 0.0
	if motion.has("crouched"):
		var c: bool = bool(motion["crouched"])
		_crouch_target = 1.0 if c else 0.0
		_timeline.set_crouched(c)
	var snap: Dictionary = _timeline.step(dt, timeline_input)
	var new_events: Array = _timeline.drain_events()
	for item in new_events:
		var ev: Dictionary = item as Dictionary
		_event_log.append(ev)
		var audio: String = str(ev.get("audio", ""))
		if audio != "":
			_audio_cues.append({
				"t": ev.get("t", 0.0),
				"cue": audio,
				"event": ev.get("event", ""),
				"weapon": ev.get("weapon", _active_weapon),
			})
		if str(ev.get("event", "")) == "shot_fired":
			_apply_camera_recoil(snap)
	if dt > 0.0:
		_crouch_blend = move_toward(_crouch_blend, _crouch_target, dt / CROUCH_TRANSITION_S)
		_landing_dip = MovementRules.recover_landing_dip(_landing_dip, dt)
	var active: bool = bool(motion.get("active", true))
	var grounded: bool = bool(motion.get("grounded", true))
	var forward_speed: float = float(motion.get("forward_speed", 0.0))
	var strafe_speed: float = float(motion.get("strafe_speed", 0.0))
	var local_vel: Vector2 = Vector2(strafe_speed, forward_speed)
	var speed: float = local_vel.length()
	var distance: float = speed * dt if active and grounded else 0.0
	var sample: Dictionary = {
		"active": active,
		"grounded": grounded,
		"velocity_local": local_vel,
		"distance": distance,
		"yaw": float(motion.get("yaw", _look_yaw)),
		"crouch_blend": _crouch_blend,
		"aim_blend": float(snap.get("aim_blend", 0.0)),
		"sprinting": bool(motion.get("sprinting", false)),
	}
	var vm_frame: Dictionary = ViewMotionRules.step(_view_motion_state, dt, sample)
	_view_motion_state = vm_frame["state"] as Dictionary
	_last_view_frame = vm_frame
	var rec: Dictionary = CombatBallistics.recover_recoil(
		_camera_recoil_pitch_deg, _camera_recoil_yaw_deg, CAMERA_RECOIL_RECOVERY, dt
	)
	_camera_recoil_pitch_deg = float(rec["pitch"])
	_camera_recoil_yaw_deg = float(rec["yaw"])
	var ctx: Dictionary = {
		"crouch_blend": _crouch_blend,
		"look_yaw": _look_yaw,
		"look_pitch": _look_pitch,
		"view_state": _view_motion_state,
		"active": active,
	}
	_frame_ctx = ctx
	_rig.apply_snapshot(snap, dt, ctx)
	if not new_events.is_empty():
		_rig.handle_events(new_events, snap)
	if _audio != null:
		var muzzle_world: Vector3 = _camera_world_xf() * (
			_rig._last_viewmodel_xf * (_rig._last_weapon_xf * _rig.socket_pos("muzzle"))
		)
		for item in new_events:
			var aev: Dictionary = item as Dictionary
			_audio.dispatch_timeline_event(aev, _active_weapon, muzzle_world, float(_timeline.clock))
	if active and grounded and speed > 0.15 and dt > 0.0:
		var stride: float = 0.78
		if _crouch_blend > 0.5:
			stride = 0.62
		elif speed > 3.2:
			stride = 1.15
		_footstep_accum += distance
		while _footstep_accum >= stride:
			_footstep_accum -= stride
			_footsteps_triggered += 1
			if _audio != null:
				var surface: String = str(motion.get("surface", "mud"))
				var foot_world: Vector3 = _camera_world_xf().origin + Vector3(0.0, -1.2, 0.0)
				_audio.dispatch_footstep(surface, foot_world, _active_weapon, float(_timeline.clock), speed)
	_last_snapshot = snap
	_update_camera_nodes(vm_frame)
	if _audio != null:
		_audio.update_listener()
		_audio.sync_clock(float(_timeline.clock))
	return snap


func _adv(n: int, timeline_input: Dictionary = {}, motion: Dictionary = {}) -> Dictionary:
	var snap: Dictionary = _last_snapshot
	for i in range(n):
		snap = advance_frame(FRAME, timeline_input, motion)
	return snap


func _adv_until(condition: Callable, max_frames: int, timeline_input: Dictionary = {}, motion: Dictionary = {}) -> Dictionary:
	var snap: Dictionary = _last_snapshot
	for i in range(max_frames + 1):
		if bool(condition.call(snap)):
			return {"found": true, "frames": i, "snapshot": snap}
		if i == max_frames:
			break
		snap = advance_frame(FRAME, timeline_input, motion)
	return {"found": false, "frames": max_frames, "snapshot": snap}


func trigger_landing(impact_speed: float) -> void:
	_landing_dip = MovementRules.landing_dip_impulse(impact_speed)
	_rig.trigger_landing(impact_speed)
	_update_camera_nodes(_last_view_frame)
	if _audio != null:
		var foot_pos: Vector3 = _camera_world_xf().origin + Vector3(0.0, -1.2, 0.0)
		var tl_clock: float = _timeline.clock if _timeline != null else 0.0
		_audio.dispatch_landing(impact_speed, _active_weapon, foot_pos, tl_clock)


func measure_camera() -> Dictionary:
	var rec_euler: Vector3 = _recoil_pivot.rotation_degrees
	var feel_euler: Vector3 = _feel_pivot.rotation_degrees
	return {
		"pivot_pos": _camera_pivot.position,
		"pivot_euler_deg": _camera_pivot.rotation_degrees,
		"recoil_euler_deg": rec_euler,
		"feel_pos": _feel_pivot.position,
		"feel_euler_deg": feel_euler,
		"fov_deg": _camera.fov,
		"eye_height_m": _camera_pivot.position.y,
		"crouch_blend": snappedf(_crouch_blend, 0.0001),
		"landing_dip_m": snappedf(_landing_dip, 0.000001),
		"camera_recoil_pitch_deg": snappedf(_camera_recoil_pitch_deg, 0.0001),
		"camera_recoil_yaw_deg": snappedf(_camera_recoil_yaw_deg, 0.0001),
	}


func measure_ads_alignment() -> Dictionary:
	var a: Dictionary = _rig.measure_ads_alignment()
	var rear: Vector3 = a["rear_camera_local"] as Vector3
	var front: Vector3 = a["front_camera_local"] as Vector3
	var fov_deg: float = _camera.fov if _camera != null else float(TimelineScript.ADS_FOV_DEG)
	var aspect: float = 16.0 / 9.0
	if is_inside_tree() and get_viewport() != null:
		var vp: Vector2 = get_viewport().get_visible_rect().size
		if vp.y > 0.0:
			aspect = vp.x / vp.y
	var ndc_rear: Vector2 = _project_ndc(rear, fov_deg, aspect)
	var ndc_front: Vector2 = _project_ndc(front, fov_deg, aspect)
	var pct_rear_x: float = absf(ndc_rear.x) * 50.0
	var pct_rear_y: float = absf(ndc_rear.y) * 50.0
	var pct_front_x: float = absf(ndc_front.x) * 50.0
	var pct_front_y: float = absf(ndc_front.y) * 50.0
	# Same projection across 16:9, 16:10 and 4:3; camera-forward points are
	# aspect-independent, this asserts it numerically for every target size.
	var aspect_max_pct: float = 0.0
	for test_aspect in [16.0 / 9.0, 16.0 / 10.0, 4.0 / 3.0]:
		var nr: Vector2 = _project_ndc(rear, fov_deg, test_aspect)
		var nf: Vector2 = _project_ndc(front, fov_deg, test_aspect)
		aspect_max_pct = maxf(aspect_max_pct, maxf(maxf(absf(nr.x), absf(nr.y)), maxf(absf(nf.x), absf(nf.y))) * 50.0)
	a["ndc_rear"] = ndc_rear
	a["ndc_front"] = ndc_front
	a["rear_offset_pct"] = Vector2(pct_rear_x, pct_rear_y)
	a["front_offset_pct"] = Vector2(pct_front_x, pct_front_y)
	a["max_offset_pct_viewport"] = snappedf(maxf(maxf(pct_rear_x, pct_rear_y), maxf(pct_front_x, pct_front_y)), 0.0001)
	a["aspect_sweep_max_offset_pct"] = snappedf(aspect_max_pct, 0.0001)
	a["fov_deg"] = fov_deg
	a["aspect"] = snappedf(aspect, 0.0001)
	return a


func _project_ndc(camera_local_point: Vector3, fov_deg: float, aspect: float) -> Vector2:
	var depth: float = maxf(-camera_local_point.z, 0.0001)
	var half_h: float = tan(deg_to_rad(fov_deg) * 0.5)
	var half_w: float = half_h * maxf(aspect, 0.1)
	return Vector2(camera_local_point.x / (depth * half_w), camera_local_point.y / (depth * half_h))


func _ray_tri(origin: Vector3, dir: Vector3, v0: Vector3, v1: Vector3, v2: Vector3, max_t: float) -> float:
	var e1: Vector3 = v1 - v0
	var e2: Vector3 = v2 - v0
	var pv: Vector3 = dir.cross(e2)
	var det: float = e1.dot(pv)
	if absf(det) < 1.0e-10:
		return -1.0
	var inv_det: float = 1.0 / det
	var tv: Vector3 = origin - v0
	var u: float = tv.dot(pv) * inv_det
	if u < -1.0e-6 or u > 1.0 + 1.0e-6:
		return -1.0
	var qv: Vector3 = tv.cross(e1)
	var v: float = dir.dot(qv) * inv_det
	if v < -1.0e-6 or u + v > 1.0 + 1.0e-6:
		return -1.0
	var t: float = e2.dot(qv) * inv_det
	if t < 0.0 or t > max_t:
		return -1.0
	return t


func _sightline_check() -> Dictionary:
	var weapon_cam_xf: Transform3D = _viewmodel_root.transform * _rig._last_weapon_xf
	var origin: Vector3 = Vector3.ZERO
	var dir: Vector3 = Vector3(0.0, 0.0, -1.0)
	var max_t: float = 1.5
	var hits: int = 0
	var nearest: float = max_t
	var tri_count: int = 0
	var stack: Array[Node] = [_rig.weapon_scene as Node]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		for c in nd.get_children():
			stack.append(c)
		if nd is MeshInstance3D:
			var mi: MeshInstance3D = nd as MeshInstance3D
			if not mi.is_visible_in_tree():
				continue
			var node_local: Transform3D = _rig._local_xf(mi, _rig.weapon_root as Node3D)
			var to_cam: Transform3D = weapon_cam_xf * node_local
			for s in range(mi.mesh.get_surface_count()):
				var arr: Array = mi.mesh.surface_get_arrays(s)
				var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
				var idxs: PackedInt32Array = arr[Mesh.ARRAY_INDEX] as PackedInt32Array
				if idxs.is_empty():
					continue
				for i in range(0, idxs.size(), 3):
					var a: Vector3 = to_cam * verts[idxs[i]]
					var b: Vector3 = to_cam * verts[idxs[i + 1]]
					var c3: Vector3 = to_cam * verts[idxs[i + 2]]
					tri_count += 1
					var t: float = _ray_tri(origin, dir, a, b, c3, max_t)
					if t >= 0.0:
						hits += 1
						if t < nearest:
							nearest = t
	return {
		"clear": hits == 0,
		"hits": hits,
		"nearest_hit_m": snappedf(nearest, 0.0001),
		"max_ray_m": max_t,
		"triangles_tested": tri_count,
	}


func _image_stats(img: Image) -> Dictionary:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var step: int = maxi(1, int(w / 160))
	var corner: Color = img.get_pixel(2, 2)
	var count: int = 0
	var total: float = 0.0
	var total_sq: float = 0.0
	var fg: int = 0
	var y: int = 0
	while y < h:
		var x: int = 0
		while x < w:
			var c: Color = img.get_pixel(x, y)
			var lum: float = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			total += lum
			total_sq += lum * lum
			count += 1
			var diff: float = absf(c.r - corner.r) + absf(c.g - corner.g) + absf(c.b - corner.b)
			if diff > 0.10:
				fg += 1
			x += step
		y += step
	var mean: float = total / float(maxi(count, 1))
	var var_v: float = maxf(0.0, total_sq / float(maxi(count, 1)) - mean * mean)
	return {
		"w": w,
		"h": h,
		"mean_lum": snappedf(mean, 0.0001),
		"std_lum": snappedf(sqrt(var_v), 0.0001),
		"foreground_fraction": snappedf(float(fg) / float(maxi(count, 1)), 0.0001),
	}


func _prepare_shot_state(weapon_id: String, shot_name: String) -> Dictionary:
	var spec: Dictionary = TimelineScript.timeline_for(weapon_id)
	var capacity: int = int(spec["magazine_capacity"])
	_reset_simulation(weapon_id)
	var meta: Dictionary = {"state": shot_name, "weapon": weapon_id}
	match shot_name:
		"hip_idle":
			_adv(45)
			meta["note"] = "settled hip idle with subtle breathing"
		"hip_walk":
			_adv(20)
			_adv(24, {}, {"forward_speed": TimelineScript.WALK_SPEED_M_S, "active": true, "grounded": true})
			meta["note"] = "hip carry while walking at 2.4 m/s (muzzle forward)"
		"ads":
			_timeline.request_ads(true)
			_adv_until(func(s: Dictionary) -> bool: return str(s["state"]) == "ads", 60)
			_adv(15)
			meta["note"] = "full ADS sight alignment: calibrated rear notch/front post on camera forward at 0.20 m eye relief, 48 deg FOV"
		"fire_kick":
			_adv(20)
			_timeline.request_fire()
			_adv_until(func(s: Dictionary) -> bool: return int(s["rounds"]) < capacity, 30)
			_adv(2)
			meta["note"] = "hip fire: muzzle flash, smoke, camera/weapon recoil 2 frames after shot_fired"
		"bolt_unlock":
			_timeline.request_fire()
			_adv_until(func(s: Dictionary) -> bool: return str(s["state"]) == "hip" and not bool(s["bolt_ready"]), 30)
			_adv(4)
			_timeline.request_bolt_cycle()
			_adv_until(func(_s: Dictionary) -> bool: return _find_event("bolt_unlock") >= 0, 40)
			_adv(1)
			meta["note"] = "bolt lifted +62 deg about local Z at bolt_unlock"
		"bolt_back":
			_timeline.request_fire()
			_adv_until(func(s: Dictionary) -> bool: return str(s["state"]) == "hip" and not bool(s["bolt_ready"]), 30)
			_adv(4)
			_timeline.request_bolt_cycle()
			_adv_until(func(_s: Dictionary) -> bool: return _find_event("casing_eject") >= 0, 60)
			_adv(2)
			meta["note"] = "bolt fully retracted, casing ejected from ejection socket"
		"bolt_forward_lock":
			_timeline.request_fire()
			_adv_until(func(s: Dictionary) -> bool: return str(s["state"]) == "hip" and not bool(s["bolt_ready"]), 30)
			_adv(4)
			_timeline.request_bolt_cycle()
			_adv_until(func(_s: Dictionary) -> bool: return _find_event("bolt_forward") >= 0, 60)
			_adv(3)
			meta["note"] = "bolt pushed forward and rotating down into lock"
		"reload_out":
			_reset_simulation(weapon_id, capacity - 1)
			_timeline.request_reload()
			if weapon_id == "smle_no1_mk3":
				_adv_until(func(s: Dictionary) -> bool:
					return str(s["reload_phase"]) == "mag_fetch" and float(s["reload_phase_progress"]) >= 0.5, 160)
				meta["note"] = "SMLE detachable magazine released and dropped clear"
			else:
				_adv_until(func(s: Dictionary) -> bool:
					return str(s["clip_stage"]) == "clip_eject" and float(s["clip_progress"]) >= 0.35, 200)
				meta["note"] = "G98 empty stripper clip lifted off the clip guide (clip out)"
		"reload_in":
			_reset_simulation(weapon_id, capacity - 1)
			_timeline.request_reload()
			if weapon_id == "smle_no1_mk3":
				_adv_until(func(s: Dictionary) -> bool:
					return str(s["reload_phase"]) == "mag_insert" and float(s["reload_phase_progress"]) >= 0.45, 200)
				meta["note"] = "SMLE fresh 10-round magazine sliding back into the magazine well"
			else:
				_adv_until(func(s: Dictionary) -> bool:
					return str(s["clip_stage"]) == "clip_insert" and float(s["clip_progress"]) >= 0.75, 200)
				meta["note"] = "G98 5-round stripper clip seated on the clip guide (clip in)"
		"bolt_release":
			_timeline.request_fire()
			_adv_until(func(s: Dictionary) -> bool: return str(s["state"]) == "hip" and not bool(s["bolt_ready"]), 30)
			_timeline.request_bolt_cycle()
			_adv_until(func(s: Dictionary) -> bool: return str(s["state"]) == "bolt_cycle" and str(s["bolt_phase"]) == "unlock" and float(s["bolt_phase_progress"]) >= 0.25, 40)
			meta["note"] = "bolt cycle early unlock: right hand releases stock grip and reaches for bolt handle"
		"bolt_lock":
			_timeline.request_fire()
			_adv_until(func(s: Dictionary) -> bool: return str(s["state"]) == "hip" and not bool(s["bolt_ready"]), 30)
			_timeline.request_bolt_cycle()
			_adv_until(func(s: Dictionary) -> bool: return str(s["state"]) == "bolt_cycle" and str(s["bolt_phase"]) == "lock" and float(s["bolt_phase_progress"]) >= 0.5, 90)
			meta["note"] = "bolt handle rotated down into lock before right hand releases back to trigger grip"
		"dry_fire":
			_reset_simulation(weapon_id, 0)
			_adv(10)
			_timeline.request_fire()
			_adv(2)
			meta["note"] = "empty chamber dry-fire click on trigger with no round; audio dry_fire dispatch"
		"reload_release":
			_reset_simulation(weapon_id, capacity - 1)
			_timeline.request_reload()
			if weapon_id == "smle_no1_mk3":
				_adv_until(func(s: Dictionary) -> bool: return str(s["reload_phase"]) == "mag_release" and float(s["reload_phase_progress"]) >= 0.78, 120)
				meta["note"] = "SMLE reload: right hand moves from open bolt to magazine release / body"
			else:
				_adv_until(func(s: Dictionary) -> bool: return str(s["clip_stage"]) == "clip_guide" and float(s["clip_progress"]) >= 0.52, 160)
				meta["note"] = "G98 reload: right hand reaches clip guide while stripper clip descends"
		"reload_drop":
			_reset_simulation(weapon_id, capacity - 1)
			_timeline.request_reload()
			if weapon_id == "smle_no1_mk3":
				_adv_until(func(s: Dictionary) -> bool: return str(s["reload_phase"]) == "mag_drop" and float(s["reload_phase_progress"]) >= 0.55, 160)
				meta["note"] = "SMLE reload: right hand pulls old magazine down out of the well"
			else:
				_adv_until(func(s: Dictionary) -> bool: return str(s["clip_stage"]) == "clip_eject" and float(s["clip_progress"]) >= 0.15, 220)
				meta["note"] = "G98 reload: right hand holds clip through push then clip ejects"
		"reload_fetch":
			_reset_simulation(weapon_id, capacity - 1)
			_timeline.request_reload()
			if weapon_id == "smle_no1_mk3":
				_adv_until(func(s: Dictionary) -> bool: return str(s["reload_phase"]) == "mag_fetch" and float(s["reload_phase_progress"]) >= 0.72, 200)
				meta["note"] = "SMLE reload: fresh 10-round magazine fetched from pouch/kit"
			else:
				_adv_until(func(s: Dictionary) -> bool: return str(s["clip_stage"]) == "clip_insert" and float(s["clip_progress"]) >= 0.52, 220)
				meta["note"] = "G98 reload: right hand seats stripper clip on clip guide"
		"reload_insert":
			_reset_simulation(weapon_id, capacity - 1)
			_timeline.request_reload()
			if weapon_id == "smle_no1_mk3":
				_adv_until(func(s: Dictionary) -> bool: return str(s["reload_phase"]) == "mag_insert" and float(s["reload_phase_progress"]) >= 0.68, 220)
				meta["note"] = "SMLE reload: fresh magazine guided up into magazine well"
			else:
				_adv_until(func(s: Dictionary) -> bool: return str(s["clip_stage"]) == "round_push" and float(s["clip_progress"]) >= 0.45, 220)
				meta["note"] = "G98 reload: right hand thumbs 5 rounds down from stripper clip"
		"reload_seat":
			_reset_simulation(weapon_id, capacity - 1)
			_timeline.request_reload()
			if weapon_id == "smle_no1_mk3":
				_adv_until(func(s: Dictionary) -> bool: return str(s["reload_phase"]) == "mag_seat" and float(s["reload_phase_progress"]) >= 0.58, 240)
				meta["note"] = "SMLE reload: magazine seated, right hand moves to bolt handle for close"
			else:
				_adv_until(func(s: Dictionary) -> bool: return str(s["clip_stage"]) == "clip_eject" and float(s["clip_progress"]) >= 0.90, 260)
				meta["note"] = "G98 reload: empty clip ejected and right hand moves to bolt handle"
		"reload_bolt_close":
			_reset_simulation(weapon_id, capacity - 1)
			_timeline.request_reload()
			_adv_until(func(s: Dictionary) -> bool: return str(s["reload_phase"]) == "bolt_close" and float(s["reload_phase_progress"]) >= 0.5, 260)
			meta["note"] = "reload bolt close: right hand pushes bolt forward and locks it down"
		"sprint_lowered":
			_timeline.request_sprint(true)
			_adv_until(func(s: Dictionary) -> bool: return str(s["state"]) == "sprint", 40)
			var motion: Dictionary = {"forward_speed": TimelineScript.SPRINT_SPEED_M_S, "active": true, "grounded": true, "sprinting": true}
			_adv(22, {}, motion)
			meta["note"] = "heavy-sim sprint carry: lowered/canted rifle, 4.2 m/s spring bob, +4 deg FOV"
		"sprint_out_raise":
			_timeline.request_sprint(true)
			_adv_until(func(s: Dictionary) -> bool: return str(s["state"]) == "sprint", 40)
			_adv(14, {}, {"forward_speed": TimelineScript.SPRINT_SPEED_M_S, "active": true, "grounded": true, "sprinting": true})
			_timeline.request_fire()
			_adv_until(func(s: Dictionary) -> bool:
				return str(s["state"]) == "sprint_out" and float(s["action_progress"]) >= 0.5, 40)
			_adv(1)
			meta["note"] = "sprint-out raise mid-transition with buffered fire queued"
		"crouch":
			_adv(15)
			_adv(30, {"crouched": true})
			meta["note"] = "heavy-sim crouch eye height 1.15 m (from 1.60 m)"
		"landing":
			_adv(20)
			trigger_landing(11.0)
			_adv(1)
			meta["note"] = "heavy landing dip + weapon inertia 1 frame after 11 m/s impact"
	if _rig != null:
		meta["timeline_state"] = _last_snapshot.get("state", "")
		meta["aim_blend"] = snappedf(float(_last_snapshot.get("aim_blend", 0.0)), 0.0001)
		meta["sprint_blend"] = snappedf(float(_last_snapshot.get("sprint_blend", 0.0)), 0.0001)
		meta["reload_phase"] = _last_snapshot.get("reload_phase", "")
		meta["clip_stage"] = _last_snapshot.get("clip_stage", "")
		meta["bolt_phase"] = _last_snapshot.get("bolt_phase", "")
		meta["bolt_lift_deg"] = snappedf(float(_last_snapshot.get("bolt_lift_deg", 0.0)), 0.01)
		meta["bolt_travel_m"] = snappedf(float(_last_snapshot.get("bolt_travel_m", 0.0)), 0.0001)
		meta["mag_drop_m"] = snappedf(float(_last_snapshot.get("mag_drop_m", 0.0)), 0.001)
		meta["fov_deg"] = snappedf(_camera.fov, 0.01)
		meta["eye_height_m"] = snappedf(_camera_pivot.position.y, 0.001)
		meta["effects"] = _rig.measure_effects()
		meta["ik"] = _rig.measure_ik()
		meta["part_rest"] = _rig.measure_part_rest_error()
		meta["manip"] = _manip_json(_rig.measure_manipulation())
		meta["hip_alignment"] = _hip_align_json()
		if shot_name == "ads":
			meta["ads_alignment"] = _ads_align_json()
	return meta


func _manip_json(m: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key in m.keys():
		var v: Variant = m[key]
		if v is Vector3:
			out[key] = _vec_json(v as Vector3)
		else:
			out[key] = v
	return out


func _ads_align_json() -> Dictionary:
	var a: Dictionary = measure_ads_alignment()
	return {
		"live_align_error_m": a["live_align_error_m"],
		"base_align_error_m": a["base_align_error_m"],
		"live_align_angle_deg": a["live_align_angle_deg"],
		"eye_relief_m": a["eye_relief_m"],
		"base_eye_relief_m": a["base_eye_relief_m"],
		"sight_separation_m": a["sight_separation_m"],
		"front_forward_of_rear": a["front_forward_of_rear"],
		"rear_anchor_local": _vec_json(a["rear_anchor_local"] as Vector3),
		"front_anchor_local": _vec_json(a["front_anchor_local"] as Vector3),
		"sight_calibrated": a["sight_calibrated"],
		"rear_offset_pct": [snappedf((a["rear_offset_pct"] as Vector2).x, 0.0001), snappedf((a["rear_offset_pct"] as Vector2).y, 0.0001)],
		"front_offset_pct": [snappedf((a["front_offset_pct"] as Vector2).x, 0.0001), snappedf((a["front_offset_pct"] as Vector2).y, 0.0001)],
		"max_offset_pct_viewport": a["max_offset_pct_viewport"],
		"aspect_sweep_max_offset_pct": a["aspect_sweep_max_offset_pct"],
		"fov_deg": a["fov_deg"],
	}


func _hip_align_json() -> Dictionary:
	var h: Dictionary = _rig.measure_hip_alignment()
	return {
		"live_yaw_deg": h["live_yaw_deg"],
		"live_pitch_deg": h["live_pitch_deg"],
		"live_cant_deg": h["live_cant_deg"],
		"base_yaw_deg": h["base_yaw_deg"],
		"base_pitch_deg": h["base_pitch_deg"],
		"muzzle_yaw_deg": h["muzzle_yaw_deg"],
		"weapon_origin": _vec_json(h["weapon_origin"] as Vector3),
		"muzzle_camera_local": _vec_json(h["muzzle_camera_local"] as Vector3),
	}


func _capture_frame(out_path: String) -> Dictionary:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var err: int = img.save_png(out_path)
	var stats: Dictionary = _image_stats(img)
	var png_bytes: int = 0
	if FileAccess.file_exists(out_path):
		png_bytes = FileAccess.get_file_as_bytes(out_path).size()
	return {
		"path": out_path,
		"save_err": err,
		"bytes": png_bytes,
		"w": stats["w"],
		"h": stats["h"],
		"mean_lum": stats["mean_lum"],
		"std_lum": stats["std_lum"],
		"foreground_fraction": stats["foreground_fraction"],
		"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
	}


func _debug_mesh_tree(node: Node, depth: int) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		print("FEEL_DEBUG_MESH %s%s visible=%s in_tree=%s parent=%s" % [
			"  ".repeat(depth), mi.name, str(mi.visible), str(mi.is_visible_in_tree()), mi.get_parent().name,
		])
	for c in node.get_children():
		_debug_mesh_tree(c, depth + 1)


func _run_single_shot() -> void:
	var out_path: String = String(_args.get("shot"))
	var wid: String = String(_args.get("weapon", "smle_no1_mk3"))
	var state_name: String = String(_args.get("state", "hip_idle"))
	DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
	var meta: Dictionary = _prepare_shot_state(wid, state_name)
	if _verbose:
		_debug_mesh_tree(_rig.weapon_scene as Node, 0)
	var cap: Dictionary = await _capture_frame(out_path)
	meta.merge(cap, true)
	if state_name == "ads":
		meta["sightline"] = _sightline_check()
	print("FEEL_SHOT " + JSON.stringify(meta))
	await _release_audio()
	get_tree().quit(0 if int(meta["save_err"]) == OK else 1)


func _save_reload_frame(out_dir: String, wid: String, index: int, tag: String, meta_state: Dictionary) -> Dictionary:
	var file_name: String = "%s_reload_%02d_%s.png" % [wid, index, tag]
	var file_path: String = out_dir.path_join(file_name)
	for i in range(2):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var save_err: int = img.save_png(file_path)
	return {
		"index": index,
		"file": file_name,
		"path": file_path,
		"save_err": save_err,
		"state": str(meta_state.get("state", "")),
		"reload_elapsed": snappedf(float(meta_state.get("reload_elapsed", 0.0)), 0.001),
		"reload_phase": str(meta_state.get("reload_phase", "")),
		"reload_phase_progress": snappedf(float(meta_state.get("reload_phase_progress", 0.0)), 0.001),
		"rounds": int(meta_state.get("rounds", 0)),
		"reload_pose": snappedf(float(meta_state.get("reload_pose", 0.0)), 0.001),
		"clip_stage": str(meta_state.get("clip_stage", "")),
		"clip_rounds_pushed": int(meta_state.get("clip_rounds_pushed", 0)),
		"mag_drop_m": snappedf(float(meta_state.get("mag_drop_m", 0.0)), 0.001),
		"bolt_lift_deg": snappedf(float(meta_state.get("bolt_lift_deg", 0.0)), 0.01),
		"bolt_travel_m": snappedf(float(meta_state.get("bolt_travel_m", 0.0)), 0.001),
	}


func _run_reload_sequence() -> void:
	var out_dir: String = String(_args.get("reload-shots"))
	DirAccess.make_dir_recursive_absolute(out_dir)
	var width: int = int(_args.get("width", "1920"))
	var height: int = int(_args.get("height", "1080"))
	var report: Dictionary = {
		"schema": "janus-ww1-reload-sequence-v1",
		"size": "%dx%d" % [width, height],
		"weapons": [],
		"sheets": [],
		"ok": true,
	}
	var all_frames: Array = []
	var ratios: Array = [0.045, 0.14, 0.25, 0.38, 0.52, 0.64, 0.74, 0.83, 0.91, 0.975]
	for weapon_idx in range(WEAPONS.size()):
		var item: Dictionary = WEAPONS[weapon_idx] as Dictionary
		var wid: String = str(item["id"])
		var spec: Dictionary = TimelineScript.timeline_for(wid)
		var capacity: int = int(spec["magazine_capacity"])
		var duration: float = float((spec["reload"] as Dictionary)["duration_s"])
		_set_active_weapon(wid)
		_reset_simulation(wid, capacity - 1)
		_adv(24)
		var frames: Array = []
		var rounds_before: int = int(_last_snapshot.get("rounds", 0))
		var rounds_mid_max: int = rounds_before
		var rounds_after: int = rounds_before
		var pre: Dictionary = await _save_reload_frame(out_dir, wid, frames.size(), "pre", _last_snapshot)
		frames.append(pre)
		all_frames.append(pre)
		var phases_seen: Array = []
		var phase_start_frame: Dictionary = {}
		var phase_elapsed: Dictionary = {}
		var phase_duration_obs: Dictionary = {}
		var prev_phase: String = ""
		var reload_frames: int = 0
		var observed_reload_s: float = 0.0
		var completed: bool = false
		var max_weapon_pos_step: float = 0.0
		var max_weapon_rot_step_deg: float = 0.0
		var max_wrist_step: float = 0.0
		var max_contact_err: float = 0.0
		var max_left_err: float = 0.0
		var max_ik_err: float = 0.0
		var max_wrist_step_phase: String = ""
		var max_wrist_step_t: float = 0.0
		var prev_q: Quaternion = _rig._last_weapon_xf.basis.get_rotation_quaternion()
		var reload_started: bool = false
		var guard: int = 0
		while guard < 900:
			guard += 1
			var before_pos: Vector3 = _rig._last_weapon_xf.origin
			var before_q: Quaternion = _rig._last_weapon_xf.basis.get_rotation_quaternion()
			var before_wrist: Vector3 = _rig._last_manip_diag.get("right_wrist_local", Vector3.ZERO) as Vector3
			if not reload_started:
				_timeline.request_reload()
				reload_started = true
			advance_frame(FRAME)
			var now_pos: Vector3 = _rig._last_weapon_xf.origin
			var now_q: Quaternion = _rig._last_weapon_xf.basis.get_rotation_quaternion()
			var now_wrist: Vector3 = _rig._last_manip_diag.get("right_wrist_local", Vector3.ZERO) as Vector3
			max_weapon_pos_step = maxf(max_weapon_pos_step, now_pos.distance_to(before_pos))
			max_weapon_rot_step_deg = maxf(max_weapon_rot_step_deg, rad_to_deg(before_q.angle_to(now_q)))
			var wstep: float = now_wrist.distance_to(before_wrist)
			if wstep > max_wrist_step:
				max_wrist_step = wstep
				max_wrist_step_phase = str(_last_snapshot.get("reload_phase", "")) + "/" + str(_last_snapshot.get("reload_phase_progress", 0.0))
				max_wrist_step_t = float(_last_snapshot.get("reload_elapsed", 0.0))
			prev_q = now_q
			var manip: Dictionary = _rig.measure_manipulation()
			var ik: Dictionary = _rig.measure_ik()
			var ck: String = str(manip.get("contact_kind", "grip"))
			if ck in ["bolt", "mag", "clip"] and bool(manip.get("active", false)):
				max_contact_err = maxf(max_contact_err, float(manip.get("contact_error_m", 0.0)))
			max_left_err = maxf(max_left_err, float(manip.get("left_palm_fore_error_m", 0.0)))
			max_ik_err = maxf(max_ik_err, float(ik.get("ik_error_max_m", 0.0)))
			var st: String = str(_last_snapshot.get("state", ""))
			var el: float = float(_last_snapshot.get("reload_elapsed", 0.0))
			if st == "reload":
				reload_frames += 1
				observed_reload_s = el
				rounds_mid_max = maxi(rounds_mid_max, int(_last_snapshot.get("rounds", 0)))
				var rph: String = str(_last_snapshot.get("reload_phase", ""))
				if rph != prev_phase:
					if prev_phase != "":
						phase_duration_obs[prev_phase] = snappedf(el - float(phase_start_frame.get(prev_phase, 0.0)) * FRAME, 0.001)
					phases_seen.append(rph)
					phase_start_frame[rph] = reload_frames
					prev_phase = rph
				phase_elapsed[rph] = el
				var next_idx: int = frames.size() - 1
				if next_idx < ratios.size() and el >= float(ratios[next_idx]) * duration - 0.0006:
					var fr: Dictionary = await _save_reload_frame(out_dir, wid, frames.size(), "in_%02d" % next_idx, _last_snapshot)
					frames.append(fr)
					all_frames.append(fr)
			else:
				if prev_phase != "":
					phase_duration_obs[prev_phase] = snappedf(observed_reload_s - float(phase_start_frame.get(prev_phase, 0.0)) * FRAME, 0.001)
					prev_phase = ""
				rounds_after = int(_last_snapshot.get("rounds", 0))
				if rounds_after == capacity and st == "hip":
					completed = true
					break
		# settle a few frames and capture the returned hip pose
		for i in range(6):
			advance_frame(FRAME)
		rounds_after = int(_last_snapshot.get("rounds", 0))
		var post: Dictionary = await _save_reload_frame(out_dir, wid, frames.size(), "post", _last_snapshot)
		frames.append(post)
		all_frames.append(post)
		var final_xf: Transform3D = _rig._last_weapon_xf
		var return_err: float = final_xf.origin.distance_to(_rig.hip_xf.origin)
		var return_rot_deg: float = rad_to_deg(final_xf.basis.get_rotation_quaternion().angle_to(_rig.hip_xf.basis.get_rotation_quaternion()))
		var rec: Dictionary = {
			"weapon": wid,
			"frames": frames,
			"phases_seen": phases_seen,
			"phase_start_frame": phase_start_frame,
			"phase_elapsed_s": phase_elapsed,
			"phase_duration_obs_s": phase_duration_obs,
			"reload_duration_s": duration,
			"observed_reload_s": snappedf(observed_reload_s, 0.001),
			"completed": completed,
			"rounds_before": rounds_before,
			"rounds_mid_max": rounds_mid_max,
			"rounds_after": rounds_after,
			"max_weapon_pos_step_m": snappedf(max_weapon_pos_step, 0.0001),
			"max_weapon_rot_step_deg": snappedf(max_weapon_rot_step_deg, 0.01),
			"max_right_wrist_step_m": snappedf(max_wrist_step, 0.0001),
			"max_right_wrist_step_at": max_wrist_step_phase,
			"max_right_wrist_step_t": snappedf(max_wrist_step_t, 0.001),
			"max_contact_error_m": snappedf(max_contact_err, 0.0001),
			"max_left_palm_fore_error_m": snappedf(max_left_err, 0.0001),
			"max_ik_error_m": snappedf(max_ik_err, 0.0001),
			"weapon_return_err_m": snappedf(return_err, 0.0001),
			"weapon_return_rot_deg": snappedf(return_rot_deg, 0.001),
		}
		report["weapons"].append(rec)
		var sheet_items: Array = []
		for fr_v in frames:
			sheet_items.append(str((fr_v as Dictionary)["path"]))
		_make_reload_sheet(out_dir.path_join("%s_reload_sheet_%dx%d.png" % [wid, width, height]), sheet_items, 4, 640, 360, report)
		_adv(8)
	var combined: Array = []
	for fr_v in all_frames:
		combined.append(str((fr_v as Dictionary)["path"]))
	_make_reload_sheet(out_dir.path_join("reload_all_sheet_%dx%d.png" % [width, height]), combined, 4, 640, 360, report)
	var report_path: String = out_dir.path_join("reload_sequence_%dx%d.json" % [width, height])
	var rf: FileAccess = FileAccess.open(report_path, FileAccess.WRITE)
	if rf != null:
		rf.store_string(JSON.stringify(report, "  ") + "\n")
		rf.close()
	await _release_audio()
	print("RELOAD_SEQUENCE_DONE weapons=%d frames=%d report=%s" % [(report["weapons"] as Array).size(), all_frames.size(), report_path])
	get_tree().quit(0)


func _make_reload_sheet(out_path: String, paths: Array, cols: int, tile_w: int, tile_h: int, report: Dictionary) -> void:
	if paths.is_empty():
		return
	var rows: int = int(ceil(float(paths.size()) / float(cols)))
	var sheet: Image = Image.create(cols * tile_w, rows * tile_h, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.02, 0.022, 0.02, 1.0))
	for i in range(paths.size()):
		var img: Image = Image.new()
		if img.load(str(paths[i])) != OK:
			continue
		img.convert(Image.FORMAT_RGBA8)
		img.resize(tile_w, tile_h, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(img, Rect2i(0, 0, tile_w, tile_h), Vector2i((i % cols) * tile_w, (i / cols) * tile_h))
	var err: int = sheet.save_png(out_path)
	(report["sheets"] as Array).append({"path": out_path, "tiles": paths.size(), "cols": cols, "rows": rows, "save_err": err})
	print("RELOAD_SHEET %s tiles=%d err=%d" % [out_path, paths.size(), int(err)])


func _run_shots() -> void:
	var out_dir: String = String(_args.get("shots"))
	DirAccess.make_dir_recursive_absolute(out_dir)
	var width: int = int(_args.get("width", "1920"))
	var height: int = int(_args.get("height", "1080"))
	var weapon_ids: Array[String] = []
	if _args.has("weapon"):
		weapon_ids = [String(_args.get("weapon"))]
	else:
		for item in WEAPONS:
			weapon_ids.append(String((item as Dictionary)["id"]))
	var states: Array[String] = []
	if _args.has("states"):
		for s in String(_args.get("states")).split(",", false):
			states.append(s.strip_edges())
	else:
		for item in SHOT_STATES:
			states.append(String(item))
	var records: Array = []
	var errors: Array = []
	for wid in weapon_ids:
		for state_name in states:
			var meta: Dictionary = _prepare_shot_state(wid, state_name)
			var file_name: String = "%s_%s.png" % [wid, state_name]
			var out_path: String = out_dir.path_join(file_name)
			var cap: Dictionary = await _capture_frame(out_path)
			meta.merge(cap, true)
			if state_name == "ads":
				var sl: Dictionary = _sightline_check()
				meta["sightline"] = sl
				if not bool(sl["clear"]):
					errors.append("%s/%s: ADS sightline blocked (%d hits)" % [wid, state_name, int(sl["hits"])])
			var tag: String = "%s/%s" % [wid, state_name]
			if int(meta["save_err"]) != OK:
				errors.append("%s: png save error %d" % [tag, int(meta["save_err"])])
			if int(meta["w"]) != width or int(meta["h"]) != height:
				errors.append("%s: size %dx%d != %dx%d" % [tag, int(meta["w"]), int(meta["h"]), width, height])
			if int(meta["bytes"]) < 20000:
				errors.append("%s: png too small (%d bytes)" % [tag, int(meta["bytes"])])
			if float(meta["std_lum"]) < 0.02:
				errors.append("%s: near-uniform frame (std %.4f)" % [tag, float(meta["std_lum"])])
			if float(meta["foreground_fraction"]) < 0.02:
				errors.append("%s: missing foreground (fg %.4f)" % [tag, float(meta["foreground_fraction"])])
			records.append(meta)
			print("FEEL_SHOT %s %s %dx%d mean=%.3f std=%.3f fg=%.3f bytes=%d" % [
				tag, str(meta.get("note", "")), int(meta["w"]), int(meta["h"]),
				float(meta["mean_lum"]), float(meta["std_lum"]), float(meta["foreground_fraction"]), int(meta["bytes"]),
			])
	var report: Dictionary = {
		"schema": "janus-ww1-rifle-feel-lab-shots-v1",
		"size": "%dx%d" % [width, height],
		"gpu": RenderingServer.get_video_adapter_name(),
		"renderer": RenderingServer.get_current_rendering_method(),
		"shots": records,
		"errors": errors,
		"ok": errors.is_empty(),
	}
	var report_path: String = out_dir.path_join("feel_lab_shots_%dx%d.json" % [width, height])
	var f: FileAccess = FileAccess.open(report_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "  ") + "\n")
		f.close()
	print("FEEL_SHOTS_DONE %d shots errors=%d report=%s" % [records.size(), errors.size(), report_path])
	await _release_audio()
	get_tree().quit(0 if errors.is_empty() else 1)


func _vec_json(v: Vector3) -> Array:
	return [snappedf(v.x, 0.0001), snappedf(v.y, 0.0001), snappedf(v.z, 0.0001)]


func _check(checks: Array, name: String, condition: bool, detail: Variant = "") -> void:
	checks.append({"name": name, "pass": condition, "detail": detail})


func _find_event(name: String, start_index: int = 0) -> int:
	for i in range(start_index, _event_log.size()):
		if str((_event_log[i] as Dictionary).get("event", "")) == name:
			return i
	return -1


func _find_event_last(name: String) -> Dictionary:
	for i in range(_event_log.size() - 1, -1, -1):
		var ev: Dictionary = _event_log[i] as Dictionary
		if str(ev.get("event", "")) == name:
			return ev
	return {}


func _find_audio_record(event_name: String, kind: String = "timeline", start_index: int = 0) -> Dictionary:
	if _audio == null:
		return {}
	var ledger: Array = _audio.ledger as Array
	for i in range(start_index, ledger.size()):
		var rec: Dictionary = ledger[i] as Dictionary
		if str(rec.get("kind", "")) == kind and str(rec.get("timeline_event", "")) == event_name:
			return rec
	return {}


func _audio_records_between(start_index: int, end_index: int) -> Array:
	var out: Array = []
	if _audio == null:
		return out
	var ledger: Array = _audio.ledger as Array
	var hi: int = mini(end_index, ledger.size())
	for i in range(start_index, hi):
		out.append((ledger[i] as Dictionary).duplicate(true))
	return out


func _audio_record_brief(rec: Dictionary) -> Dictionary:
	if rec.is_empty():
		return {}
	var maps: Array = []
	for m in rec.get("mappings", []):
		var md: Dictionary = m as Dictionary
		var layers: Array = []
		for l in md.get("layers", []):
			var ld: Dictionary = l as Dictionary
			layers.append({
				"event_id": str(ld.get("event_id", "")),
				"played": bool(ld.get("played", false)),
				"mode": str(ld.get("mode", "")),
				"bus": str(ld.get("bus", "")),
				"reason": str(ld.get("reason", "")),
			})
		maps.append({
			"event_id": str(md.get("event_id", "")),
			"requested_kind": str(md.get("requested_kind", "")),
			"mechanical": bool(md.get("mechanical", false)),
			"played": bool(md.get("played", false)),
			"reason": str(md.get("reason", "")),
			"layers": layers,
		})
	return {
		"kind": str(rec.get("kind", "")),
		"timeline_event": str(rec.get("timeline_event", "")),
		"cue": str(rec.get("cue", "")),
		"t": snappedf(float(rec.get("t", 0.0)), 0.0001),
		"played": bool(rec.get("played", false)),
		"reason": str(rec.get("reason", "")),
		"mappings": maps,
	}


func _audio_event_briefs(records: Array) -> Array:
	var out: Array = []
	for r in records:
		var b: Dictionary = _audio_record_brief(r as Dictionary)
		if not b.is_empty():
			out.append(b)
	return out


func _mapping_layers(mapping: Dictionary) -> Array:
	var ids: Array = []
	for l in mapping.get("layers", []):
		ids.append(str((l as Dictionary).get("event_id", "")))
	return ids


func _mapping_all_layers_played(mapping: Dictionary) -> bool:
	var layers: Array = mapping.get("layers", []) as Array
	if layers.is_empty():
		return false
	for l in layers:
		if not bool((l as Dictionary).get("played", false)):
			return false
	return true


func _manip_sample(key: String) -> Dictionary:
	var m: Dictionary = _manip_json(_rig.measure_manipulation())
	m["sample"] = key
	m["timeline_state"] = str(_last_snapshot.get("state", ""))
	m["bolt_phase"] = str(_last_snapshot.get("bolt_phase", ""))
	m["reload_phase"] = str(_last_snapshot.get("reload_phase", ""))
	m["clip_visible"] = bool(_last_snapshot.get("clip_visible", false))
	m["clip_rounds_pushed"] = int(_last_snapshot.get("clip_rounds_pushed", 0))
	m["mag_drop_m"] = snappedf(float(_last_snapshot.get("mag_drop_m", 0.0)), 0.0001)
	return m


func _audio_summary() -> Dictionary:
	if _audio == null:
		return {"initialized": false}
	var snap: Dictionary = _audio.snapshot()
	snap.erase("buses")
	var peak: Dictionary = snap.get("peak", {}) as Dictionary
	if not peak.is_empty():
		var peak_det: Dictionary = {}
		for key in ["bus", "ceiling_db", "within_ceiling", "driver", "mix_rate_hz"]:
			if peak.has(key):
				peak_det[key] = peak[key]
		snap["peak"] = peak_det
	return snap


func _events_names(events: Array) -> Array:
	var out: Array = []
	for item in events:
		out.append(str((item as Dictionary).get("event", "")))
	return out


func _compact_event(item: Dictionary) -> Dictionary:
	return {
		"t": snappedf(float(item.get("t", 0.0)), 0.0001),
		"event": str(item.get("event", "")),
		"fx": str(item.get("fx", "")),
		"audio": str(item.get("audio", "")),
		"state": str(item.get("state", "")),
	}


func _compact_events(events: Array) -> Array:
	var out: Array = []
	for item in events:
		out.append(_compact_event(item as Dictionary))
	return out


func _run_telemetry_and_quit() -> void:
	var out_dir: String = String(_args.get("telemetry-out", TELEMETRY_DIR))
	var abs_dir: String = ProjectSettings.globalize_path(out_dir) if out_dir.begins_with("res://") else out_dir
	DirAccess.make_dir_recursive_absolute(abs_dir)
	var results: Array = []
	var all_passed: bool = true
	for item in WEAPONS:
		var wid: String = String((item as Dictionary)["id"])
		var fixture: Dictionary = _headless_weapon_sequence(wid)
		var passed: bool = bool(fixture["passed"])
		if not passed:
			all_passed = false
		var fpath: String = abs_dir.path_join("%s_sequence.json" % wid)
		var f: FileAccess = FileAccess.open(fpath, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(fixture, "  ") + "\n")
			f.close()
		results.append({
			"weapon": wid,
			"passed": passed,
			"checks": int(fixture["checks_total"]),
			"failed_checks": int(fixture["checks_failed"]),
			"file": "%s_sequence.json" % wid,
			"timings": fixture["timings"],
		})
		print("FEEL_TELEMETRY %s passed=%s checks=%d failed=%d" % [wid, str(passed), int(fixture["checks_total"]), int(fixture["checks_failed"])])
	var summary: Dictionary = {
		"schema": "janus-ww1-rifle-feel-lab-telemetry-v1",
		"frame_dt_s": snappedf(FRAME, 0.0001),
		"standards_ref": "docs/design/ww1_standards.json",
		"rules_ref": "game/src/rules/ww1_action_timeline.gd",
		"weapons": results,
		"passed": all_passed,
	}
	var sf: FileAccess = FileAccess.open(abs_dir.path_join("summary.json"), FileAccess.WRITE)
	if sf != null:
		sf.store_string(JSON.stringify(summary, "  ") + "\n")
		sf.close()
	if _args.has("perf-json"):
		var perf_path: String = String(_args.get("perf-json"))
		var perf: Dictionary = _measure_update_perf()
		var pf: FileAccess = FileAccess.open(perf_path, FileAccess.WRITE)
		if pf != null:
			pf.store_string(JSON.stringify(perf, "  ") + "\n")
			pf.close()
		print("FEEL_PERF " + JSON.stringify(perf))
	print("FEEL_TELEMETRY_DONE passed=%s out=%s" % [str(all_passed), abs_dir])
	await _release_audio()
	get_tree().quit(0 if all_passed else 1)


func _release_audio() -> void:
	if _audio == null:
		return
	_audio.quiesce()
	await get_tree().process_frame
	await get_tree().create_timer(0.08).timeout
	if _audio != null:
		_audio.shutdown()
		_audio = null
		_audio_ready = false


func _measure_update_perf() -> Dictionary:
	_reset_simulation("smle_no1_mk3")
	_adv(20)
	var samples: Array[float] = []
	var frames: int = 300
	for i in range(frames):
		var t0: int = Time.get_ticks_usec()
		advance_frame(FRAME, {}, {"active": true, "grounded": true})
		var elapsed_us: float = float(Time.get_ticks_usec() - t0)
		samples.append(elapsed_us)
	var sorted_samples: Array[float] = samples.duplicate()
	sorted_samples.sort()
	var total: float = 0.0
	for v in samples:
		total += v
	var avg_us: float = total / float(frames)
	var p95_us: float = sorted_samples[int(float(frames - 1) * 0.95)]
	var p99_us: float = sorted_samples[int(float(frames - 1) * 0.99)]
	return {
		"schema": "janus-ww1-rifle-feel-lab-perf-v1",
		"note": "GDScript prototype path: timeline step + ViewMotionRules + per-frame analytic arm IK + part/FX updates; headless, no rendering",
		"weapon": "smle_no1_mk3",
		"state": "hip_idle_active",
		"frames": frames,
		"avg_ms": snappedf(avg_us / 1000.0, 0.0001),
		"p50_ms": snappedf(sorted_samples[int(float(frames - 1) * 0.5)] / 1000.0, 0.0001),
		"p95_ms": snappedf(p95_us / 1000.0, 0.0001),
		"p99_ms": snappedf(p99_us / 1000.0, 0.0001),
		"max_ms": snappedf(sorted_samples[frames - 1] / 1000.0, 0.0001),
	}


func _headless_weapon_sequence(weapon_id: String) -> Dictionary:
	if _audio != null:
		_audio.begin_sequence()
	var spec: Dictionary = TimelineScript.timeline_for(weapon_id)
	var capacity: int = int(spec["magazine_capacity"])
	var checks: Array = []
	var timings: Dictionary = {}
	var sections: Dictionary = {}

	# --- Section A: idle -> ADS -> fire -> settle -> lower -> bolt cycle -> reload
	_reset_simulation(weapon_id)
	_rig.reset_ik_peak()
	_adv(30)
	sections["events_start"] = _compact_events(_event_log)
	var hip_align_idle: Dictionary = _rig.measure_hip_alignment()
	sections["hip_alignment_idle"] = _hip_align_json()
	_check(checks, "hip_forward_yaw_tight", absf(float(hip_align_idle["base_yaw_deg"])) <= _feel_limit("hip_forward_yaw_max_deg", 3.0), hip_align_idle["base_yaw_deg"])
	_check(checks, "hip_forward_pitch_bounded", absf(float(hip_align_idle["base_pitch_deg"])) <= _feel_limit("hip_forward_pitch_max_deg", 6.0), hip_align_idle["base_pitch_deg"])
	_check(checks, "hip_cant_bounded", absf(rad_to_deg(asin(clampf((_rig.hip_xf.basis * Vector3(1.0, 0.0, 0.0)).y, -1.0, 1.0)))) <= _feel_limit("hip_cant_max_deg", 6.0), hip_align_idle["live_cant_deg"])
	# ADS raise
	var raise_start_clock: float = float(_timeline.clock)
	_timeline.request_ads(true)
	var ads_wait: Dictionary = _adv_until(func(s: Dictionary) -> bool: return str(s["state"]) == "ads", 90)
	var ads_observed_s: float = float(ads_wait["frames"]) * FRAME
	var ads_ready_ev: Dictionary = _find_event_last("ads_ready")
	var ads_rule_s: float = float(ads_ready_ev.get("t", 0.0)) - raise_start_clock
	timings["ads_raise_rule_s"] = snappedf(ads_rule_s, 0.0001)
	timings["ads_raise_observed_s"] = snappedf(ads_observed_s, 0.0001)
	_check(checks, "ads_raise_within_standards", ads_rule_s >= 0.30 and ads_rule_s <= 0.42, snappedf(ads_rule_s, 0.0001))
	_check(checks, "ads_raise_matches_timeline", absf(ads_rule_s - TimelineScript.ADS_RAISE_S) < 0.0002, snappedf(TimelineScript.ADS_RAISE_S, 0.0001))
	_check(checks, "ads_raise_observed_within_one_frame", absf(ads_observed_s - ads_rule_s) <= FRAME + 0.001, snappedf(ads_observed_s, 0.0001))
	_check(checks, "ads_fov_48", absf(_camera.fov - 48.0) < 0.001, snappedf(_camera.fov, 0.001))
	var align: Dictionary = measure_ads_alignment()
	_check(checks, "ads_base_alignment_exact", float(align["base_align_error_m"]) <= 0.00001, align["base_align_error_m"])
	_check(checks, "ads_live_alignment_tight", float(align["live_align_error_m"]) <= _feel_limit("ads_live_align_error_max_m", 0.001), align["live_align_error_m"])
	_check(checks, "ads_live_angle_tight", float(align["live_align_angle_deg"]) <= _feel_limit("ads_live_align_angle_max_deg", 0.05), align["live_align_angle_deg"])
	_check(checks, "ads_sight_anchors_calibrated", bool(align["sight_calibrated"]), [align["rear_anchor_local"], align["front_anchor_local"]])
	_check(checks, "ads_screen_offset_within_1pct", float(align["max_offset_pct_viewport"]) <= _feel_limit("ads_screen_offset_max_pct_viewport", 1.0), align["max_offset_pct_viewport"])
	_check(checks, "ads_aspect_sweep_centered", float(align["aspect_sweep_max_offset_pct"]) <= _feel_limit("ads_screen_offset_max_pct_viewport", 1.0), align["aspect_sweep_max_offset_pct"])
	_check(checks, "ads_eye_relief_0_20", absf(float(align["base_eye_relief_m"]) - _feel_limit("ads_eye_relief_m", 0.20)) < 0.0005, align["base_eye_relief_m"])
	_check(checks, "ads_front_forward_of_rear", bool(align["front_forward_of_rear"]), align["sight_separation_m"])
	# ADS must stay locked to the sight line while crouched/moving (regression:
	# previously stance bob and crouch offsets shifted the iron sights off-centre).
	_crouch_target = 1.0
	_crouch_blend = 1.0
	_adv(6, {}, {"active": true, "grounded": true, "forward_speed": 2.4, "strafe_speed": 0.8})
	var ads_moving_align: Dictionary = measure_ads_alignment()
	sections["ads_alignment_crouched_moving"] = {
		"live_align_error_m": ads_moving_align["live_align_error_m"],
		"max_offset_pct_viewport": ads_moving_align["max_offset_pct_viewport"],
		"crouch_blend": snappedf(_crouch_blend, 0.0001),
	}
	_check(checks, "ads_crouched_moving_alignment_tight", float(ads_moving_align["live_align_error_m"]) <= _feel_limit("ads_live_align_error_max_m", 0.001), ads_moving_align["live_align_error_m"])
	_check(checks, "ads_crouched_moving_screen_centered", float(ads_moving_align["max_offset_pct_viewport"]) <= _feel_limit("ads_screen_offset_max_pct_viewport", 1.0), ads_moving_align["max_offset_pct_viewport"])
	_crouch_target = 0.0
	_crouch_blend = 0.0
	_adv(2, {}, {"active": false})
	var sl: Dictionary = _sightline_check()
	sections["ads_alignment"] = align
	sections["sightline"] = sl
	_check(checks, "ads_sightline_clear", bool(sl["clear"]), "%d hits / %d tris" % [int(sl["hits"]), int(sl["triangles_tested"])])
	# Fire from ADS
	var fire_req_clock: float = float(_timeline.clock)
	var fire_audio_start: int = _audio.ledger.size() if _audio != null else 0
	_timeline.request_fire()
	var fire_wait: Dictionary = _adv_until(func(s: Dictionary) -> bool: return int(s["rounds"]) < capacity, 30)
	var shot_ev: Dictionary = _find_event_last("shot_fired")
	var shot_delay_s: float = float(shot_ev.get("t", 0.0)) - fire_req_clock
	timings["shot_delay_s"] = snappedf(shot_delay_s, 0.0001)
	_check(checks, "shot_fired_event_delay", absf(shot_delay_s - TimelineScript.SHOT_FIRED_OFFSET_S) < 0.0002, snappedf(shot_delay_s, 0.0001))
	_check(checks, "shot_decrements_rounds", int(_last_snapshot["rounds"]) == capacity - 1, int(_last_snapshot["rounds"]))
	_adv(1)
	var fx_after: Dictionary = _rig.measure_effects()
	_check(checks, "muzzle_flash_on_shot", bool(fx_after["flash_visible"]), fx_after["flash_count"])
	_check(checks, "camera_recoil_applied", absf(_camera_recoil_pitch_deg) > 0.2, snappedf(_camera_recoil_pitch_deg, 0.0001))
	_check(checks, "weapon_kick_applied", absf(float(fx_after["kick_pitch_deg"])) > 0.1, fx_after["kick_pitch_deg"])
	sections["fire_effects"] = fx_after
	var prefix: String = "smle" if weapon_id == "smle_no1_mk3" else "gew98"
	var shot_audio_rec: Dictionary = _find_audio_record("shot_fired", "timeline", fire_audio_start)
	var shot_audio_brief: Dictionary = _audio_record_brief(shot_audio_rec)
	sections["audio_fire"] = shot_audio_brief
	var shot_maps: Array = shot_audio_rec.get("mappings", []) as Array
	var shot_maps_ok: bool = shot_maps.size() == 1
	var shot_layers_ok: bool = false
	if shot_maps_ok:
		var fm: Dictionary = shot_maps[0] as Dictionary
		var f_layers: Array = _mapping_layers(fm)
		shot_layers_ok = (
			str(fm.get("event_id", "")) == "weapon.%s.fire" % prefix
			and bool(fm.get("played", false))
			and not bool(fm.get("mechanical", false))
			and f_layers == ["weapon.%s.fire.close" % prefix, "weapon.%s.fire.tail" % prefix]
			and _mapping_all_layers_played(fm)
		)
	_check(checks, "audio_fire_logical_near_tail", shot_maps_ok and shot_layers_ok, shot_audio_brief)
	var shot_volume_ok: bool = true
	if shot_maps_ok:
		for l in (shot_maps[0] as Dictionary).get("layers", []):
			var ld0: Dictionary = l as Dictionary
			if bool(ld0.get("played", false)) and float(ld0.get("volume_db", 0.0)) > 0.0:
				shot_volume_ok = false
	_check(checks, "audio_fire_soft_gain", shot_maps_ok and shot_volume_ok, shot_audio_brief)
	_check(checks, "audio_fire_timing_matches_event", absf(float(shot_audio_rec.get("t", -1.0)) - float(shot_ev.get("t", -2.0))) < 0.0002, snappedf(float(shot_audio_rec.get("t", -1.0)), 0.0001))
	_adv_until(func(s: Dictionary) -> bool: return str(s["state"]) == "ads", 30)
	_check(checks, "bolt_ready_false_after_shot", not bool(_last_snapshot["bolt_ready"]), _last_snapshot["bolt_ready"])
	var denied_fire: Dictionary = _timeline.request_fire()
	_check(checks, "fire_gated_until_bolt_cycle", not bool(denied_fire["accepted"]) and str(denied_fire["reason"]) == "needs_bolt_cycle", denied_fire["reason"])
	_check(checks, "no_extra_round_spent", int(_last_snapshot["rounds"]) == capacity - 1, int(_last_snapshot["rounds"]))
	_adv(120)
	var cam_settled: Dictionary = measure_camera()
	_check(checks, "camera_recoil_recovers_to_zero", absf(float(cam_settled["camera_recoil_pitch_deg"])) < 0.0001 and absf(float(cam_settled["camera_recoil_yaw_deg"])) < 0.0001, cam_settled["camera_recoil_pitch_deg"])
	_check(checks, "aim_pivot_undisturbed_by_recoil", _camera_pivot.rotation.length() < 0.000001, _vec_json(_camera_pivot.rotation_degrees))
	_check(checks, "flash_and_smoke_finished", not bool(_rig.measure_effects()["flash_visible"]) and not bool(_rig.measure_effects()["smoke_visible"]), _rig.measure_effects()["flash_count"])
	# ADS lower
	var lower_start_clock: float = float(_timeline.clock)
	_timeline.request_ads(false)
	var lower_wait: Dictionary = _adv_until(func(s: Dictionary) -> bool: return str(s["state"]) == "hip", 60)
	var lower_observed_s: float = float(lower_wait["frames"]) * FRAME
	var lower_rule_s: float = float(_timeline.clock) - lower_start_clock
	timings["ads_lower_s"] = snappedf(lower_rule_s, 0.0001)
	timings["ads_lower_observed_s"] = snappedf(lower_observed_s, 0.0001)
	_check(checks, "ads_lower_within_standards", lower_rule_s >= 0.24 and lower_rule_s <= 0.34, snappedf(lower_rule_s, 0.0001))
	_check(checks, "ads_lower_matches_timeline", absf(lower_rule_s - TimelineScript.ADS_LOWER_S) < 0.02, snappedf(TimelineScript.ADS_LOWER_S, 0.0001))
	_check(checks, "hip_fov_74", absf(_camera.fov - 74.0) < 0.001, snappedf(_camera.fov, 0.001))
	# Bolt cycle from hip
	var bolt_start_index: int = _event_log.size()
	var bolt_audio_start: int = _audio.ledger.size() if _audio != null else 0
	var bolt_start_clock: float = float(_timeline.clock)
	_timeline.request_bolt_cycle()
	var bolt_frames: int = 0
	var bolt_samples: Dictionary = {}
	var bolt_max_ik_err: float = 0.0
	var bolt_max_weapon_pose_err: float = 0.0
	for i in range(120):
		if str(_last_snapshot.get("state", "")) == "hip" and bool(_last_snapshot.get("bolt_ready", false)) and i > 0:
			break
		advance_frame(FRAME)
		bolt_frames += 1
		var bm: Dictionary = _rig.measure_manipulation()
		var bik: Dictionary = _rig.measure_ik()
		bolt_max_ik_err = maxf(bolt_max_ik_err, float(bik["ik_error_max_m"]))
		bolt_max_weapon_pose_err = maxf(bolt_max_weapon_pose_err, _rig._last_weapon_xf.origin.distance_to(_rig.hip_xf.origin))
		if str(_last_snapshot.get("state", "")) == "bolt_cycle":
			var bph: String = str(_last_snapshot.get("bolt_phase", ""))
			var bpp: float = float(_last_snapshot.get("bolt_phase_progress", 0.0))
			if not bolt_samples.has("unlock_early") and bph == "unlock" and bpp >= 0.22:
				bolt_samples["unlock_early"] = _manip_sample("unlock_early")
			elif not bolt_samples.has("unlock_closed") and bph == "unlock" and bpp >= 0.85:
				bolt_samples["unlock_closed"] = _manip_sample("unlock_closed")
			elif not bolt_samples.has("pull_back_mid") and bph == "pull_back" and bpp >= 0.5:
				bolt_samples["pull_back_mid"] = _manip_sample("pull_back_mid")
			elif not bolt_samples.has("push_forward_mid") and bph == "push_forward" and bpp >= 0.5:
				bolt_samples["push_forward_mid"] = _manip_sample("push_forward_mid")
			elif not bolt_samples.has("lock_contact") and bph == "lock" and bpp >= 0.4:
				bolt_samples["lock_contact"] = _manip_sample("lock_contact")
			elif not bolt_samples.has("lock_end") and bph == "lock" and bpp >= 0.97:
				bolt_samples["lock_end"] = _manip_sample("lock_end")
	var post_bolt_manip: Dictionary = _manip_json(_rig.measure_manipulation())
	bolt_samples["post_cycle"] = _manip_sample("post_cycle")
	var bolt_wait: Dictionary = {"frames": bolt_frames, "found": str(_last_snapshot.get("state", "")) == "hip"}
	var bolt_events: Array = []
	for i in range(bolt_start_index, _event_log.size()):
		bolt_events.append((_event_log[i] as Dictionary).duplicate(true))
	var bolt_total_s: float = float(_timeline.clock) - bolt_start_clock
	var bolt_names: Array = _events_names(bolt_events)
	var b_unlock: Dictionary = _find_event_in(bolt_events, "bolt_unlock")
	var b_back: Dictionary = _find_event_in(bolt_events, "bolt_back")
	var b_casing: Dictionary = _find_event_in(bolt_events, "casing_eject")
	var b_forward: Dictionary = _find_event_in(bolt_events, "bolt_forward")
	var b_lock: Dictionary = _find_event_in(bolt_events, "bolt_lock")
	var bolt_audio_recs: Array = _audio_records_between(bolt_audio_start, _audio.ledger.size() if _audio != null else 0)
	sections["bolt_cycle"] = {
		"events": _compact_events(bolt_events),
		"observed_frames": bolt_wait["frames"],
		"max_lift_deg": snappedf(TimelineScript.BOLT_LIFT_DEG, 0.01),
		"max_travel_m": snappedf(TimelineScript.BOLT_TRAVEL_M, 0.0001),
		"manipulation": bolt_samples,
		"max_ik_error_m": snappedf(bolt_max_ik_err, 0.000001),
		"max_weapon_pose_error_m": snappedf(bolt_max_weapon_pose_err, 0.000001),
	}
	sections["audio_bolt"] = _audio_event_briefs(bolt_audio_recs)
	_check(checks, "bolt_event_order", bolt_names == ["bolt_cycle_start", "bolt_unlock", "bolt_back", "casing_eject", "bolt_forward", "bolt_lock"], str(bolt_names))
	var bolt_audio_expected: Array = [
		["bolt_cycle_start", "weapon.%s.bolt.cycle" % prefix, "weapon.%s.bolt.cycle" % prefix],
		["bolt_unlock", "weapon.%s.bolt.cycle" % prefix, "weapon.%s.bolt.cycle" % prefix],
		["bolt_back", "weapon.%s.bolt.cycle" % prefix, "weapon.%s.bolt.cycle" % prefix],
		["casing_eject", "impact.metal", "impact.metal"],
		["bolt_forward", "weapon.%s.bolt.cycle" % prefix, "weapon.%s.bolt.cycle" % prefix],
		["bolt_lock", "weapon.%s.bolt.cycle" % prefix, "weapon.%s.bolt.cycle" % prefix],
	]
	var bolt_audio_ok: bool = bolt_audio_recs.size() == bolt_audio_expected.size()
	var bolt_foley_played: int = 0
	if bolt_audio_ok:
		for i in range(bolt_audio_expected.size()):
			var exp: Array = bolt_audio_expected[i]
			var rec: Dictionary = bolt_audio_recs[i] as Dictionary
			var maps: Array = rec.get("mappings", []) as Array
			var m: Dictionary = maps[0] as Dictionary if maps.size() == 1 else {}
			var is_casing: bool = str(exp[0]) == "casing_eject"
			if str(rec.get("timeline_event", "")) != str(exp[0]) or maps.size() != 1 or str(m.get("event_id", "")) != str(exp[1]):
				bolt_audio_ok = false
				break
			if is_casing:
				if not bool(rec.get("played", false)) or not _mapping_all_layers_played(m) or str(_mapping_layers(m)[0]) != str(exp[2]):
					bolt_audio_ok = false
					break
			elif bool(m.get("played", false)):
				bolt_foley_played += 1
				if not _mapping_all_layers_played(m):
					bolt_audio_ok = false
					break
			elif str(m.get("reason", "")) != "cooldown" or bool(rec.get("played", false)):
				bolt_audio_ok = false
				break
		if bolt_foley_played < 2 or bolt_foley_played >= 5:
			bolt_audio_ok = false
	_check(checks, "audio_bolt_phase_event_order", bolt_audio_ok, {"played_foley": bolt_foley_played, "records": _audio_event_briefs(bolt_audio_recs)})
	_check(checks, "bolt_manip_all_key_samples", bolt_samples.has("unlock_early") and bolt_samples.has("unlock_closed") and bolt_samples.has("pull_back_mid") and bolt_samples.has("push_forward_mid") and bolt_samples.has("lock_contact") and bolt_samples.has("lock_end"), (bolt_samples as Dictionary).keys())
	if bolt_samples.has("unlock_early"):
		var m_early: Dictionary = bolt_samples["unlock_early"] as Dictionary
		_check(checks, "bolt_hand_releases_grip", str(m_early["mode"]) == "bolt" and float(m_early["right_wrist_grip_error_m"]) > 0.04, m_early)
	if bolt_samples.has("unlock_closed"):
		var m_closed: Dictionary = bolt_samples["unlock_closed"] as Dictionary
		_check(checks, "bolt_hand_wraps_handle", str(m_closed["contact_kind"]) == "bolt" and float(m_closed["finger_closed"]) >= 0.95 and float(m_closed["contact_error_m"]) <= 0.035, m_closed)
	if bolt_samples.has("pull_back_mid"):
		var m_pull: Dictionary = bolt_samples["pull_back_mid"] as Dictionary
		_check(checks, "bolt_hand_pulls_back_contact", str(m_pull["contact_kind"]) == "bolt" and float(m_pull["contact_error_m"]) <= 0.035 and float(m_pull["finger_closed"]) >= 0.95, m_pull)
		_check(checks, "left_hand_stays_on_fore_end_bolt", float(m_pull["left_palm_fore_error_m"]) <= 0.02 and float(m_pull["ik_error_l_m"]) <= 0.001, m_pull)
	if bolt_samples.has("push_forward_mid"):
		var m_push: Dictionary = bolt_samples["push_forward_mid"] as Dictionary
		_check(checks, "bolt_hand_pushes_forward_contact", str(m_push["contact_kind"]) == "bolt" and float(m_push["contact_error_m"]) <= 0.035, m_push)
	if bolt_samples.has("lock_contact"):
		var m_lcontact: Dictionary = bolt_samples["lock_contact"] as Dictionary
		_check(checks, "bolt_hand_lock_contact", str(m_lcontact["contact_kind"]) == "bolt" and float(m_lcontact["contact_error_m"]) <= 0.035, m_lcontact)
	if bolt_samples.has("lock_end"):
		var m_lend: Dictionary = bolt_samples["lock_end"] as Dictionary
		_check(checks, "bolt_hand_returns_before_cycle_end", float(m_lend["right_wrist_grip_error_m"]) <= 0.012 and float(m_lend["finger_closed"]) <= 0.08, m_lend)
	var post_bolt_m: Dictionary = _rig.measure_manipulation()
	_check(checks, "bolt_no_stuck_right_hand", str(post_bolt_m["mode"]) == "grip" and not bool(post_bolt_m["active"]) and float(post_bolt_m["right_wrist_grip_error_m"]) <= 0.002 and float(post_bolt_m["finger_closed"]) <= 0.02, post_bolt_manip)
	_check(checks, "bolt_manip_ik_errors_bounded", bolt_max_ik_err <= 0.003, snappedf(bolt_max_ik_err, 0.000001))
	_check(checks, "bolt_weapon_remains_shouldered", bolt_max_weapon_pose_err <= 0.001, snappedf(bolt_max_weapon_pose_err, 0.000001))
	var bt0: float = float(_compact_event(_find_event_in(bolt_events, "bolt_cycle_start"))["t"])
	var unlock_s: float = float(b_unlock.get("t", 0.0)) - bt0
	var back_s: float = float(b_back.get("t", 0.0)) - bt0
	var casing_s: float = float(b_casing.get("t", 0.0)) - bt0
	var forward_s: float = float(b_forward.get("t", 0.0)) - bt0
	var lock_s: float = float(b_lock.get("t", 0.0)) - bt0
	timings["bolt_cycle_s"] = snappedf(lock_s, 0.0001)
	timings["bolt_cycle_observed_s"] = snappedf(bolt_total_s, 0.0001)
	timings["bolt_phases_s"] = {
		"unlock": snappedf(unlock_s, 0.0001),
		"pull_back": snappedf(back_s - unlock_s, 0.0001),
		"push_forward": snappedf(forward_s - back_s, 0.0001),
		"lock": snappedf(lock_s - forward_s, 0.0001),
	}
	_check(checks, "bolt_cycle_within_standards", lock_s >= 0.60 and lock_s <= 0.85, snappedf(lock_s, 0.0001))
	_check(checks, "bolt_cycle_matches_timeline", absf(lock_s - TimelineScript.BOLT_CYCLE_S) < 0.0003, snappedf(TimelineScript.BOLT_CYCLE_S, 0.0001))
	_check(checks, "casing_at_bolt_back", absf(casing_s - back_s) < 0.0001, {"bolt_back": snappedf(back_s, 0.0001), "casing": snappedf(casing_s, 0.0001)})
	_check(checks, "bolt_parts_return_to_rest", _rig_rest_ok(), _rig.measure_part_rest_error())
	_check(checks, "bolt_ready_true_at_lock", bool(_last_snapshot["bolt_ready"]) and bool(_last_snapshot["can_fire"]), _last_snapshot["bolt_ready"])
	_adv(90)
	sections["casing_lifecycle"] = {"active_casings_after_1_5s": int(_rig.measure_effects()["active_casings"])}
	_check(checks, "casing_lifecycle_clears", int(_rig.measure_effects()["active_casings"]) == 0, _rig.measure_effects()["active_casings"])

	# Reload (same timeline, one round spent)
	var reload_start_index: int = _event_log.size()
	var reload_audio_start: int = _audio.ledger.size() if _audio != null else 0
	var reload_start_clock: float = float(_timeline.clock)
	_timeline.request_reload()
	var max_mag_drop: float = 0.0
	var saw_clip: bool = false
	var max_clip_pushed: int = 0
	var reload_frames: int = 0
	var reload_done: bool = false
	var reload_samples: Dictionary = {}
	var reload_max_ik_err: float = 0.0
	var reload_max_left_palm_err: float = 0.0
	for i in range(300):
		var rs: Dictionary = _last_snapshot
		if str(rs["state"]) == "hip" and int(rs["rounds"]) == capacity:
			reload_done = true
			break
		advance_frame(FRAME)
		reload_frames += 1
		max_mag_drop = maxf(max_mag_drop, float(_last_snapshot["mag_drop_m"]))
		if bool(_last_snapshot["clip_visible"]):
			saw_clip = true
		max_clip_pushed = maxi(max_clip_pushed, int(_last_snapshot["clip_rounds_pushed"]))
		var rman: Dictionary = _rig.measure_manipulation()
		var rik: Dictionary = _rig.measure_ik()
		reload_max_ik_err = maxf(reload_max_ik_err, float(rik["ik_error_max_m"]))
		reload_max_left_palm_err = maxf(reload_max_left_palm_err, float(rman["left_palm_fore_error_m"]))
		if str(_last_snapshot.get("state", "")) == "reload":
			var rph: String = str(_last_snapshot.get("reload_phase", ""))
			var rpp: float = float(_last_snapshot.get("reload_phase_progress", 0.0))
			var sample_key: String = ""
			if weapon_id == "smle_no1_mk3":
				if rph == "mag_drop" and rpp >= 0.45 and not reload_samples.has("mag_drop_mid"):
					sample_key = "mag_drop_mid"
				elif rph == "mag_fetch" and rpp >= 0.70 and not reload_samples.has("mag_fetch_late"):
					sample_key = "mag_fetch_late"
				elif rph == "mag_insert" and rpp >= 0.50 and not reload_samples.has("mag_insert_mid"):
					sample_key = "mag_insert_mid"
				elif rph == "mag_insert" and rpp >= 0.92 and not reload_samples.has("mag_insert_late"):
					sample_key = "mag_insert_late"
				elif rph == "mag_seat" and rpp >= 0.85 and not reload_samples.has("mag_seat_late"):
					sample_key = "mag_seat_late"
				elif rph == "bolt_close" and rpp >= 0.50 and not reload_samples.has("bolt_close_mid"):
					sample_key = "bolt_close_mid"
				elif rph == "ready" and rpp >= 0.98 and not reload_samples.has("ready_end"):
					sample_key = "ready_end"
			else:
				if rph == "clip_guide" and rpp >= 0.50 and not reload_samples.has("clip_guide_mid"):
					sample_key = "clip_guide_mid"
				elif rph == "clip_insert" and rpp >= 0.50 and not reload_samples.has("clip_insert_mid"):
					sample_key = "clip_insert_mid"
				elif rph == "round_push" and rpp >= 0.35 and not reload_samples.has("round_push_mid"):
					sample_key = "round_push_mid"
				elif rph == "clip_eject" and rpp >= 0.15 and not reload_samples.has("clip_eject_early"):
					sample_key = "clip_eject_early"
				elif rph == "clip_eject" and rpp >= 0.88 and not reload_samples.has("clip_eject_late"):
					sample_key = "clip_eject_late"
				elif rph == "bolt_close" and rpp >= 0.50 and not reload_samples.has("bolt_close_mid"):
					sample_key = "bolt_close_mid"
				elif rph == "ready" and rpp >= 0.98 and not reload_samples.has("ready_end"):
					sample_key = "ready_end"
			if sample_key != "":
				reload_samples[sample_key] = _manip_sample(sample_key)
	var reload_events: Array = []
	for i in range(reload_start_index, _event_log.size()):
		reload_events.append((_event_log[i] as Dictionary).duplicate(true))
	var reload_names: Array = _events_names(reload_events)
	var reload_ready_ev: Dictionary = _find_event_in(reload_events, "reload_ready")
	var reload_total_s: float = float(reload_ready_ev.get("t", 0.0)) - reload_start_clock
	var reload_observed_s: float = float(reload_frames) * FRAME
	var reload_audio_recs: Array = _audio_records_between(reload_audio_start, _audio.ledger.size() if _audio != null else 0)
	timings["reload_s"] = snappedf(reload_total_s, 0.0001)
	timings["reload_observed_s"] = snappedf(reload_observed_s, 0.0001)
	var expected_reload_events: Array = []
	if weapon_id == "smle_no1_mk3":
		expected_reload_events = [
			"reload_start", "bolt_unlock", "bolt_back", "bolt_open", "mag_release", "mag_drop",
			"mag_fetch", "mag_insert", "mag_seated", "bolt_forward", "bolt_lock", "reload_ready",
		]
		_check(checks, "smle_reload_within_standards", reload_total_s >= 2.0 and reload_total_s <= 2.6, snappedf(reload_total_s, 0.0001))
		_check(checks, "smle_mag_drop_peak", absf(max_mag_drop - TimelineScript.SMLE_MAG_DROP_M) < 0.001, snappedf(max_mag_drop, 0.0001))
		_check(checks, "smle_mag_returns_home", absf(float(_rig.measure_part_rest_error()["magazine_pos_err_m"])) < 0.0001, _rig.measure_part_rest_error()["magazine_pos_err_m"])
	else:
		expected_reload_events = [
			"reload_start", "bolt_unlock", "bolt_back", "bolt_open", "clip_guide", "clip_insert",
			"round_push", "round_push", "round_push", "round_push", "round_push",
			"clip_eject", "bolt_forward", "bolt_lock", "reload_ready",
		]
		_check(checks, "g98_reload_within_standards", reload_total_s >= 2.4 and reload_total_s <= 3.0, snappedf(reload_total_s, 0.0001))
		_check(checks, "g98_clip_stages_visible", saw_clip and max_clip_pushed == 5, {"saw_clip": saw_clip, "rounds_pushed": max_clip_pushed})
		_check(checks, "g98_clip_hidden_at_end", not bool(_rig.measure_part_rest_error()["clip_visible"]), _rig.measure_part_rest_error()["clip_visible"])
	sections["reload"] = {
		"events": _compact_events(reload_events),
		"max_mag_drop_m": snappedf(max_mag_drop, 0.0001),
		"saw_clip": saw_clip,
		"max_clip_rounds_pushed": max_clip_pushed,
		"observed_frames": reload_frames,
		"manipulation": reload_samples,
		"max_ik_error_m": snappedf(reload_max_ik_err, 0.000001),
		"max_left_palm_fore_error_m": snappedf(reload_max_left_palm_err, 0.000001),
	}
	sections["audio_reload"] = _audio_event_briefs(reload_audio_recs)
	_check(checks, "reload_event_order", reload_names == expected_reload_events, str(reload_names))
	_check(checks, "reload_rounds_restored", reload_done and int(_last_snapshot["rounds"]) == capacity, int(_last_snapshot["rounds"]))
	_check(checks, "reload_bolt_returns_rest", _rig_rest_ok(), _rig.measure_part_rest_error())
	_check(checks, "reload_restores_fireable", bool(_last_snapshot["can_fire"]) and bool(_last_snapshot["bolt_ready"]), _last_snapshot["can_fire"])
	_check(checks, "reload_ready_event_at_total", absf(reload_total_s - float((spec["reload"] as Dictionary)["duration_s"])) < 0.001, snappedf(reload_total_s, 0.0001))
	# Audio dispatch coverage for every reload event (round_push x5 on G98);
	# repeated hand/bolt/clip foley is intentionally thinned by runtime cooldowns.
	var reload_audio_names: Array = []
	var reload_audio_any_played: int = 0
	var reload_audio_maps: Dictionary = {}
	for r in reload_audio_recs:
		var rr: Dictionary = r as Dictionary
		if str(rr.get("kind", "")) != "timeline":
			continue
		reload_audio_names.append(str(rr.get("timeline_event", "")))
		if bool(rr.get("played", false)):
			reload_audio_any_played += 1
		for mm in rr.get("mappings", []):
			reload_audio_maps[str(rr.get("timeline_event", ""))] = str((mm as Dictionary).get("event_id", ""))
	var reload_audio_ok: bool = reload_audio_names == expected_reload_events and reload_audio_any_played >= 8
	if reload_audio_ok:
		if weapon_id == "smle_no1_mk3":
			reload_audio_ok = (
				str(reload_audio_maps.get("mag_insert", "")) == "weapon.smle.clip.insert"
				and str(reload_audio_maps.get("mag_seated", "")) == "weapon.smle.clip.insert"
				and str(reload_audio_maps.get("mag_release", "")) == "gear.rattle.sprint"
			)
		else:
			reload_audio_ok = (
				str(reload_audio_maps.get("clip_insert", "")) == "weapon.gew98.clip.insert"
				and str(reload_audio_maps.get("round_push", "")) == "weapon.mg.handling.feed"
				and str(reload_audio_maps.get("clip_guide", "")) == "gear.leather.creak"
			)
	_check(checks, "audio_reload_all_events_dispatched", reload_audio_ok, {"names": reload_audio_names, "maps": reload_audio_maps, "played": reload_audio_any_played})
	_check(checks, "reload_ik_errors_bounded", reload_max_ik_err <= 0.003, snappedf(reload_max_ik_err, 0.000001))
	_check(checks, "reload_left_hand_remains_support", reload_max_left_palm_err <= 0.03, snappedf(reload_max_left_palm_err, 0.000001))
	var post_reload_m: Dictionary = _rig.measure_manipulation()
	_check(checks, "reload_no_stuck_right_hand", str(post_reload_m["mode"]) == "grip" and not bool(post_reload_m["active"]) and float(post_reload_m["right_wrist_grip_error_m"]) <= 0.002 and not bool(post_reload_m["fresh_mag_visible"]), _manip_json(post_reload_m))
	if weapon_id == "smle_no1_mk3":
		var k_ok: bool = reload_samples.has("mag_drop_mid") and reload_samples.has("mag_fetch_late") and reload_samples.has("mag_insert_mid") and reload_samples.has("mag_insert_late") and reload_samples.has("mag_seat_late") and reload_samples.has("bolt_close_mid") and reload_samples.has("ready_end")
		_check(checks, "smle_reload_manip_samples", k_ok, (reload_samples as Dictionary).keys())
		if reload_samples.has("mag_drop_mid"):
			var s_drop: Dictionary = reload_samples["mag_drop_mid"] as Dictionary
			_check(checks, "smle_right_hand_removes_mag", str(s_drop["mode"]) == "mag" and str(s_drop["contact_kind"]) == "mag" and float(s_drop["finger_closed"]) >= 0.95 and float(s_drop["contact_error_m"]) <= 0.04, s_drop)
		if reload_samples.has("mag_fetch_late"):
			var s_fetch: Dictionary = reload_samples["mag_fetch_late"] as Dictionary
			_check(checks, "smle_fresh_mag_fetched", bool(s_fetch["fresh_mag_visible"]) and str(s_fetch["contact_kind"]) == "mag" and float(s_fetch["finger_closed"]) >= 0.95 and float(s_fetch["contact_error_m"]) <= 0.045, s_fetch)
		if reload_samples.has("mag_insert_mid"):
			var s_ins: Dictionary = reload_samples["mag_insert_mid"] as Dictionary
			_check(checks, "smle_fresh_mag_inserted", bool(s_ins["fresh_mag_visible"]) and str(s_ins["contact_kind"]) == "mag" and float(s_ins["contact_error_m"]) <= 0.04, s_ins)
		if reload_samples.has("mag_insert_late"):
			var s_ins2: Dictionary = reload_samples["mag_insert_late"] as Dictionary
			_check(checks, "smle_mag_approaches_well", bool(s_ins2["fresh_mag_visible"]) and float(s_ins2["contact_error_m"]) <= 0.04 and float(s_ins2["mag_drop_m"]) <= 0.02, s_ins2)
		if reload_samples.has("mag_seat_late"):
			var s_seat: Dictionary = reload_samples["mag_seat_late"] as Dictionary
			_check(checks, "smle_hand_moves_to_bolt_close", str(s_seat["mode"]) == "bolt" and str(s_seat["contact_kind"]) == "bolt" and not bool(s_seat["fresh_mag_visible"]) and float(s_seat["contact_error_m"]) <= 0.05, s_seat)
		if reload_samples.has("bolt_close_mid"):
			var s_bc: Dictionary = reload_samples["bolt_close_mid"] as Dictionary
			_check(checks, "smle_bolt_close_contact", str(s_bc["contact_kind"]) == "bolt" and float(s_bc["finger_closed"]) >= 0.95 and float(s_bc["contact_error_m"]) <= 0.035, s_bc)
		if reload_samples.has("ready_end"):
			var s_re: Dictionary = reload_samples["ready_end"] as Dictionary
			_check(checks, "smle_ready_hand_returns_grip", str(s_re["contact_kind"]) == "grip" and float(s_re["right_wrist_grip_error_m"]) <= 0.012 and float(s_re["finger_closed"]) <= 0.08, s_re)
	else:
		var g_ok: bool = reload_samples.has("clip_guide_mid") and reload_samples.has("clip_insert_mid") and reload_samples.has("round_push_mid") and reload_samples.has("clip_eject_early") and reload_samples.has("clip_eject_late") and reload_samples.has("bolt_close_mid") and reload_samples.has("ready_end")
		_check(checks, "g98_reload_manip_samples", g_ok, (reload_samples as Dictionary).keys())
		if reload_samples.has("clip_guide_mid"):
			var c_guide: Dictionary = reload_samples["clip_guide_mid"] as Dictionary
			_check(checks, "g98_right_hand_guides_clip", str(c_guide["mode"]) == "clip" and str(c_guide["contact_kind"]) == "clip" and bool(c_guide["clip_visible"]) and float(c_guide["finger_closed"]) >= 0.95 and float(c_guide["contact_error_m"]) <= 0.04, c_guide)
		if reload_samples.has("clip_insert_mid"):
			var c_ins: Dictionary = reload_samples["clip_insert_mid"] as Dictionary
			_check(checks, "g98_clip_insert_contact", str(c_ins["contact_kind"]) == "clip" and bool(c_ins["clip_visible"]) and float(c_ins["contact_error_m"]) <= 0.04, c_ins)
		if reload_samples.has("round_push_mid"):
			var c_push: Dictionary = reload_samples["round_push_mid"] as Dictionary
			_check(checks, "g98_round_push_contact", str(c_push["contact_kind"]) == "clip" and bool(c_push["clip_visible"]) and float(c_push["contact_error_m"]) <= 0.045 and int(c_push["clip_rounds_pushed"]) >= 1, c_push)
		if reload_samples.has("clip_eject_early"):
			var c_ej: Dictionary = reload_samples["clip_eject_early"] as Dictionary
			_check(checks, "g98_clip_eject_held_then_released", str(c_ej["contact_kind"]) == "clip" and float(c_ej["contact_error_m"]) <= 0.045, c_ej)
		if reload_samples.has("clip_eject_late"):
			var c_ej2: Dictionary = reload_samples["clip_eject_late"] as Dictionary
			_check(checks, "g98_hand_moves_to_bolt_after_clip", str(c_ej2["mode"]) == "bolt" and str(c_ej2["contact_kind"]) == "bolt" and float(c_ej2["contact_error_m"]) <= 0.05, c_ej2)
		if reload_samples.has("bolt_close_mid"):
			var c_bc: Dictionary = reload_samples["bolt_close_mid"] as Dictionary
			_check(checks, "g98_bolt_close_contact", str(c_bc["contact_kind"]) == "bolt" and float(c_bc["finger_closed"]) >= 0.95 and float(c_bc["contact_error_m"]) <= 0.035, c_bc)
		if reload_samples.has("ready_end"):
			var c_re: Dictionary = reload_samples["ready_end"] as Dictionary
			_check(checks, "g98_ready_hand_returns_grip", str(c_re["contact_kind"]) == "grip" and float(c_re["right_wrist_grip_error_m"]) <= 0.012 and float(c_re["finger_closed"]) <= 0.08, c_re)

	# --- Section B: reload interrupt window + cancel + sprint interrupt
	_reset_simulation(weapon_id, capacity - 1)
	var intr_window: float = float((spec["reload"] as Dictionary)["interrupt_window_s"])
	_timeline.request_reload()
	_adv(6)
	_check(checks, "reload_interruptible_early", bool(_last_snapshot["reload_interruptible"]), _last_snapshot["reload_elapsed"])
	var cancel_res: Dictionary = _timeline.request_cancel()
	_adv(1)
	var cancel_ev: Dictionary = _find_event_last("reload_cancelled")
	_check(checks, "reload_cancel_accepted", bool(cancel_res["accepted"]) and str(cancel_ev.get("event", "")) == "reload_cancelled", cancel_res)
	_check(checks, "reload_cancel_preserves_ammo", int(_last_snapshot["rounds"]) == capacity - 1, int(_last_snapshot["rounds"]))
	_check(checks, "reload_cancel_restores_state", str(_last_snapshot["state"]) == "hip" and bool(_last_snapshot["bolt_ready"]), _last_snapshot["state"])
	_check(checks, "reload_cancel_parts_rest", _rig_rest_ok(), _rig.measure_part_rest_error())
	sections["reload_interrupt_cancel"] = {"events": _compact_events(_event_log), "window_s": snappedf(intr_window, 0.0001)}
	_reset_simulation(weapon_id, capacity - 1)
	_timeline.request_reload()
	_adv(18)
	_check(checks, "reload_committed_after_window", not bool(_last_snapshot["reload_interruptible"]), _last_snapshot["reload_elapsed"])
	var late_cancel: Dictionary = _timeline.request_cancel()
	var late_sprint: Dictionary = _timeline.request_sprint(true)
	_check(checks, "reload_late_cancel_denied", not bool(late_cancel["accepted"]) and str(late_cancel["reason"]) == "reload_committed", late_cancel["reason"])
	_check(checks, "reload_committed_sprint_denied", not bool(late_sprint["accepted"]) and str(late_sprint["reason"]) == "reload_committed", late_sprint["reason"])
	_reset_simulation(weapon_id, capacity - 1)
	_timeline.request_reload()
	_adv(6)
	var sprint_int: Dictionary = _timeline.request_sprint(true)
	_adv(1)
	var sprint_cancel_ev: Dictionary = _find_event_last("reload_cancelled")
	_check(checks, "sprint_interrupts_early_reload", bool(sprint_int["accepted"]) and str(sprint_int["reason"]) == "reload_interrupted" and str(_last_snapshot["state"]) == "sprint_enter", sprint_int)
	_check(checks, "sprint_interrupt_source", str((sprint_cancel_ev.get("data", {}) as Dictionary).get("source", "")) == "sprint", sprint_cancel_ev.get("data", {}))
	_check(checks, "sprint_interrupt_preserves_ammo", int(_last_snapshot["rounds"]) == capacity - 1, _last_snapshot["rounds"])

	# --- Section C: sprint enter -> sprint-out -> buffered fire
	_reset_simulation(weapon_id)
	_adv(20)
	var hip_weapon_origin: Vector3 = _rig._last_weapon_xf.origin
	var sprint_start_clock: float = float(_timeline.clock)
	_timeline.request_sprint(true)
	var sprint_wait: Dictionary = _adv_until(func(s: Dictionary) -> bool: return str(s["state"]) == "sprint", 40)
	var sprint_enter_s: float = float(_timeline.clock) - sprint_start_clock
	var sprint_enter_ev: Dictionary = _find_event_last("sprint_entered")
	var sprint_enter_rule_s: float = float(sprint_enter_ev.get("t", 0.0)) - sprint_start_clock
	var sprint_motion: Dictionary = {"forward_speed": TimelineScript.SPRINT_SPEED_M_S, "active": true, "grounded": true, "sprinting": true}
	_adv(20, {}, sprint_motion)
	var sprint_snapshot: Dictionary = _last_snapshot
	var sprint_weapon_origin: Vector3 = _rig._last_weapon_xf.origin
	var sprint_delta: float = sprint_weapon_origin.y - hip_weapon_origin.y
	var sprint_align: Dictionary = _rig.measure_hip_alignment()
	sections["hip_alignment_sprint"] = _hip_align_json()
	_check(checks, "sprint_forward_yaw_bounded", absf(float(sprint_align["live_yaw_deg"])) <= _feel_limit("sprint_forward_yaw_max_deg", 15.0), sprint_align["live_yaw_deg"])
	_check(checks, "sprint_weapon_lowered_pitch", float(sprint_align["live_pitch_deg"]) <= _feel_limit("sprint_forward_pitch_max_deg", -5.0), sprint_align["live_pitch_deg"])
	timings["sprint_enter_rule_s"] = snappedf(sprint_enter_rule_s, 0.0001)
	timings["sprint_enter_observed_s"] = snappedf(sprint_enter_s, 0.0001)
	_check(checks, "sprint_enter_within_0_25", sprint_enter_rule_s <= 0.25, snappedf(sprint_enter_rule_s, 0.0001))
	_check(checks, "sprint_fov_plus_4", absf(_camera.fov - 78.0) < 0.001, snappedf(_camera.fov, 0.001))
	_check(checks, "sprint_weapon_lowered", sprint_delta < -0.02, _vec_json(sprint_weapon_origin))
	_check(checks, "sprint_aim_blend_zero", float(sprint_snapshot["aim_blend"]) == 0.0, sprint_snapshot["aim_blend"])
	var vm_phase: float = float(_view_motion_state.get("phase", 0.0))
	var vm_stride: float = float(_view_motion_state.get("stride", 0.0))
	_check(checks, "sprint_stride_motion_advances", vm_stride > 0.5 and absf(vm_phase) > 0.01, {"stride": snappedf(vm_stride, 0.0001), "phase": snappedf(vm_phase, 0.0001)})
	# Press fire while sprinting: sprint-out + buffered fire, shot <= 0.45 s after press.
	var fire_press_clock: float = float(_timeline.clock)
	var sprint_fire_res: Dictionary = _timeline.request_fire()
	_check(checks, "sprint_fire_buffered", bool(sprint_fire_res["accepted"]) and str(sprint_fire_res["reason"]) == "buffered_sprint_out", sprint_fire_res)
	var sprint_shot_wait: Dictionary = _adv_until(func(s: Dictionary) -> bool: return int(s["rounds"]) < capacity, 80)
	var sprint_shot_ev: Dictionary = _find_event_last("shot_fired")
	var sprint_out_to_shot_s: float = float(sprint_shot_ev.get("t", 0.0)) - fire_press_clock
	timings["sprint_out_to_fire_rule_s"] = snappedf(sprint_out_to_shot_s, 0.0001)
	timings["sprint_out_to_fire_observed_s"] = snappedf(float(sprint_shot_wait["frames"]) * FRAME, 0.0001)
	_check(checks, "sprint_out_to_fire_within_0_45", sprint_out_to_shot_s <= 0.45, snappedf(sprint_out_to_shot_s, 0.0001))
	var sprint_ev_names: Array = _events_names(_event_log)
	var i_exit: int = _first_index_of(sprint_ev_names, "sprint_exit_start")
	var i_ready: int = _first_index_of(sprint_ev_names, "sprint_out_ready")
	var i_trig: int = _first_index_of(sprint_ev_names, "trigger_pull", i_ready)
	var i_shot: int = _first_index_of(sprint_ev_names, "shot_fired", i_trig)
	_check(checks, "sprint_out_event_order", i_exit >= 0 and i_ready > i_exit and i_trig > i_ready and i_shot > i_trig, {"exit": i_exit, "ready": i_ready, "trigger": i_trig, "shot": i_shot})
	var sprint_fire_ev: Dictionary = _find_event_last("shot_fired")
	_check(checks, "sprint_fire_buffered_flag", bool(((sprint_fire_ev.get("data", {}) as Dictionary).get("buffered", false))), sprint_fire_ev.get("data", {}))
	_adv(12, {}, {"active": true})
	_check(checks, "sprint_fire_returns_hip", str(_last_snapshot["state"]) == "hip" and not bool(_last_snapshot["bolt_ready"]), _last_snapshot["state"])
	sections["sprint_fire"] = {
		"events": _compact_events(_event_log),
		"hip_weapon_origin": _vec_json(hip_weapon_origin),
		"sprint_weapon_origin": _vec_json(sprint_weapon_origin),
		"weapon_drop_y_m": snappedf(sprint_delta, 0.0001),
	}

	# --- Section D: crouch, landing and zero drift
	_reset_simulation(weapon_id)
	_adv(15)
	var stand_eye: float = _camera_pivot.position.y
	_adv(30, {"crouched": true})
	var crouch_eye: float = _camera_pivot.position.y
	var crouch_fov: float = _camera.fov
	_check(checks, "crouch_eye_height_lowered", absf(crouch_eye - CROUCH_EYE_HEIGHT) < 0.005 and stand_eye > 1.59, {"stand": snappedf(stand_eye, 0.001), "crouch": snappedf(crouch_eye, 0.001)})
	var crouch_sprint: Dictionary = _timeline.request_sprint(true)
	_check(checks, "sprint_denied_crouched", not bool(crouch_sprint["accepted"]) and str(crouch_sprint["reason"]) == "crouched", crouch_sprint["reason"])
	_check(checks, "crouch_fov_unchanged", absf(crouch_fov - 74.0) < 0.001, snappedf(crouch_fov, 0.001))
	_adv(30, {"crouched": false})
	var stand_again: float = _camera_pivot.position.y
	_check(checks, "crouch_stand_restores_eye", absf(stand_again - STAND_EYE_HEIGHT) < 0.002, snappedf(stand_again, 0.001))
	_adv(10)
	var land_audio_start: int = _audio.ledger.size() if _audio != null else 0
	trigger_landing(9.0)
	_adv(2)
	var land_dip: float = _landing_dip
	var land_rig: Dictionary = _rig.measure_effects()
	_check(checks, "landing_dips_camera", land_dip < -0.01, snappedf(land_dip, 0.0001))
	_check(checks, "landing_moves_weapon", float(land_rig["landing_weapon_y_m"]) < -0.005, land_rig["landing_weapon_y_m"])
	var land_audio_rec: Dictionary = _find_audio_record("landing", "landing", land_audio_start)
	var land_maps: Array = land_audio_rec.get("mappings", []) as Array
	var land_audio_ok: bool = land_maps.size() == 2 and bool(land_audio_rec.get("played", false))
	if land_audio_ok:
		land_audio_ok = (
			str((land_maps[0] as Dictionary).get("event_id", "")) == "impact.mud"
			and bool((land_maps[0] as Dictionary).get("played", false))
			and str((land_maps[1] as Dictionary).get("event_id", "")) == "gear.rattle.sprint"
			and bool((land_maps[1] as Dictionary).get("played", false))
		)
	sections["audio_landing"] = _audio_record_brief(land_audio_rec)
	_check(checks, "audio_landing_dispatched", land_audio_ok, _audio_record_brief(land_audio_rec))
	_adv(90)
	var land_settled: Dictionary = measure_camera()
	_check(checks, "landing_recovers", absf(float(land_settled["landing_dip_m"])) < 0.0001 and absf(float(_rig.measure_effects()["landing_weapon_y_m"])) < 0.0005, land_settled["landing_dip_m"])
	_adv(120, {}, {"active": false, "grounded": true})
	var settle_motion: Dictionary = _view_motion_state
	var cam_final: Dictionary = measure_camera()
	var feel_pos: Vector3 = _feel_pivot.position
	var recoil_deg: float = _recoil_pivot.rotation_degrees.length()
	var vm_origin: Vector3 = _rig._last_viewmodel_xf.origin
	var vm_euler: Vector3 = _rig._last_viewmodel_xf.basis.get_euler()
	var zero_drift: Dictionary = {
		"camera_pivot_pos": _vec_json(_camera_pivot.position),
		"camera_pivot_euler_deg": _vec_json(_camera_pivot.rotation_degrees),
		"recoil_euler_deg": _vec_json(_recoil_pivot.rotation_degrees),
		"feel_pos": _vec_json(feel_pos),
		"feel_euler_deg": _vec_json(_feel_pivot.rotation_degrees),
		"viewmodel_origin": _vec_json(vm_origin),
		"viewmodel_euler_deg": [snappedf(rad_to_deg(vm_euler.x), 0.0001), snappedf(rad_to_deg(vm_euler.y), 0.0001), snappedf(rad_to_deg(vm_euler.z), 0.0001)],
		"aim_blend": snappedf(float(_last_snapshot["aim_blend"]), 0.0001),
		"sprint_blend": snappedf(float(_last_snapshot["sprint_blend"]), 0.0001),
		"fov_deg": snappedf(_camera.fov, 0.001),
	}
	sections["crouch_landing"] = {
		"stand_eye_m": snappedf(stand_eye, 0.001),
		"crouch_eye_m": snappedf(crouch_eye, 0.001),
		"stand_restored_m": snappedf(stand_again, 0.001),
		"landing_dip_peak_m": snappedf(land_dip, 0.0001),
		"zero_drift": zero_drift,
	}
	var drift_ok: bool = (
		absf(_camera_pivot.position.y - STAND_EYE_HEIGHT) < 0.0005
		and _camera_pivot.rotation.length() < 0.000001
		and recoil_deg < 0.001
		and feel_pos.length() < 0.0006
		and _feel_pivot.rotation_degrees.length() < 0.01
		and vm_origin.length() < 0.0001
		and rad_to_deg(vm_euler.length()) < 0.001
		and absf(_camera.fov - 74.0) < 0.001
		and float(_last_snapshot["aim_blend"]) == 0.0
		and float(_last_snapshot["sprint_blend"]) == 0.0
		and absf(float(settle_motion.get("active_amount", 0.0))) < 0.0001
	)
	_check(checks, "zero_camera_and_weapon_drift", drift_ok, zero_drift)
	_check(checks, "hip_pose_exact_after_settle", _rig._last_weapon_xf.is_equal_approx(_rig.hip_xf), _vec_json(_rig._last_weapon_xf.origin))
	_adv(10, {}, {"active": false})
	var final_parts: Dictionary = _rig.measure_part_rest_error()
	_check(checks, "weapon_parts_at_rest", _rig_rest_ok(), final_parts)
	_check(checks, "sling_hidden_in_fp", not bool(final_parts["sling_visible"]), final_parts["sling_visible"])
	_check(checks, "finger_grip_poses_loaded", _grip_doc.get("poses", {}).has("rifle_right_grip") and _grip_doc.get("poses", {}).has("rifle_left_support"), _grip_doc.get("schema", ""))

	# --- Section E: dry-fire, footsteps, audio bus/limiter/ledger summary
	_reset_simulation(weapon_id, 0)
	_adv(2)
	var dry_audio_start: int = _audio.ledger.size() if _audio != null else 0
	var dry_res: Dictionary = _timeline.request_fire()
	_adv(1)
	var dry_rec: Dictionary = _find_audio_record("dry_click", "timeline", dry_audio_start)
	var dry_maps: Array = dry_rec.get("mappings", []) as Array
	var dry_map_ok: bool = dry_maps.size() == 1
	if dry_map_ok:
		var dm: Dictionary = dry_maps[0] as Dictionary
		dry_map_ok = str(dm.get("event_id", "")) == "weapon.%s.dry_fire" % prefix and bool(dm.get("played", false)) and _mapping_all_layers_played(dm)
	_check(checks, "dry_click_denied_and_audio", not bool(dry_res.get("accepted", true)) and str(dry_res.get("reason", "")) == "empty" and dry_map_ok, {"result": dry_res, "audio": _audio_record_brief(dry_rec)})
	sections["audio_dry_click"] = _audio_record_brief(dry_rec)
	_reset_simulation(weapon_id)
	_adv(2)
	var step_audio_start: int = _audio.ledger.size() if _audio != null else 0
	_adv(90, {}, {"forward_speed": TimelineScript.WALK_SPEED_M_S, "active": true, "grounded": true, "surface": "mud"})
	var steps_mud_count: int = 0
	var mud_ok: bool = true
	_adv(45, {}, {"forward_speed": TimelineScript.WALK_SPEED_M_S, "active": true, "grounded": true, "surface": "duckboard"})
	var steps_duck_count: int = 0
	var duck_ok: bool = true
	var step_recs: Array = _audio_records_between(step_audio_start, _audio.ledger.size() if _audio != null else 0)
	for item in step_recs:
		var sr: Dictionary = item as Dictionary
		if str(sr.get("kind", "")) != "footstep":
			continue
		var surface: String = str(sr.get("surface", ""))
		var smaps: Array = sr.get("mappings", []) as Array
		var sm: Dictionary = smaps[0] as Dictionary if smaps.size() == 1 else {}
		var expected_id: String = "footstep.%s.walk" % surface
		var ok: bool = bool(sr.get("played", false)) and str(sm.get("event_id", "")) == expected_id and _mapping_all_layers_played(sm)
		if surface == "mud":
			steps_mud_count += 1
			mud_ok = mud_ok and ok
		elif surface == "duckboard":
			steps_duck_count += 1
			duck_ok = duck_ok and ok
	sections["audio_footsteps"] = {
		"mud_count": steps_mud_count,
		"duckboard_count": steps_duck_count,
		"footsteps_triggered_counter": _footsteps_triggered,
		"records": _audio_event_briefs(step_recs),
	}
	_check(checks, "footsteps_emit_mud_audio", steps_mud_count >= 3 and mud_ok, {"mud": steps_mud_count, "duck": steps_duck_count})
	_check(checks, "footsteps_emit_duckboard_audio", steps_duck_count >= 2 and duck_ok, {"mud": steps_mud_count, "duck": steps_duck_count})
	var audio_snap: Dictionary = _audio_summary()
	if _audio != null:
		audio_snap["ledger"] = _audio.compact_ledger(500)
	sections["audio"] = audio_snap
	var audio_ready: bool = _audio != null and bool(audio_snap.get("initialized", false))
	_check(checks, "audio_runtime_initialized", audio_ready, audio_snap.get("init_error", ""))
	if audio_ready:
		var pre: Dictionary = audio_snap.get("preload", {}) as Dictionary
		_check(checks, "audio_manifest_assets_preloaded", int(pre.get("loaded", 0)) == 213 and int(pre.get("total", 0)) == 213 and (pre.get("failures", []) as Array).is_empty(), pre)
		_check(checks, "audio_no_missing_assets_or_errors", (audio_snap.get("missing_assets", []) as Array).is_empty() and (audio_snap.get("manifest_errors", []) as Array).is_empty() and (audio_snap.get("bus_errors", []) as Array).is_empty(), {"missing": audio_snap.get("missing_assets", []), "manifest_errors": audio_snap.get("manifest_errors", []), "bus_errors": audio_snap.get("bus_errors", [])})
		var lim: Dictionary = audio_snap.get("limiter", {}) as Dictionary
		_check(checks, "audio_bus_limiter_configured", bool(lim.get("present", false)) and bool(lim.get("hard_cap_ok", false)) and absf(float(lim.get("ceiling_db", 0.0)) + 1.0) < 0.001, lim)
		var astats: Dictionary = audio_snap.get("stats", {}) as Dictionary
		_check(checks, "audio_real_streams_played", int(astats.get("played_2d", 0)) + int(astats.get("played_3d", 0)) > 25 and int(astats.get("dropped_missing", 0)) == 0 and int(astats.get("dropped_unknown", 0)) == 0, {"played_2d": astats.get("played_2d", 0), "played_3d": astats.get("played_3d", 0), "dropped_missing": astats.get("dropped_missing", 0), "dropped_unknown": astats.get("dropped_unknown", 0)})
		var counts: Dictionary = audio_snap.get("ledger_counts", {}) as Dictionary
		_check(checks, "audio_ledger_complete", int(counts.get("timeline_records", 0)) >= 35 and int(counts.get("landing_records", 0)) >= 1 and int(counts.get("footstep_records", 0)) >= 5 and int(counts.get("played_layers", 0)) >= 30, counts)
		_check(checks, "audio_listener_attached", bool(audio_snap.get("listener_attached", false)) and int(audio_snap.get("listener_updates", 0)) > 10, {"updates": audio_snap.get("listener_updates", 0)})
		var mix_buses: Dictionary = {}
		for b in (_audio.runtime as Node).describe_buses():
			var bd: Dictionary = b as Dictionary
			mix_buses[str(bd.get("name", ""))] = bd
		var mix_ok: bool = (
			float((mix_buses.get("Master", {}) as Dictionary).get("volume_db", 0.0)) <= -4.0
			and float((mix_buses.get("SFX", {}) as Dictionary).get("volume_db", 0.0)) <= -5.0
			and float((mix_buses.get("UI", {}) as Dictionary).get("volume_db", 0.0)) <= -13.0
			and float((mix_buses.get("Ambient", {}) as Dictionary).get("volume_db", 0.0)) <= -19.0
			and float((mix_buses.get("Music", {}) as Dictionary).get("volume_db", 0.0)) <= -20.0
			and float((mix_buses.get("SFX.Weapons", {}) as Dictionary).get("volume_db", 0.0)) <= -2.5
			and float((mix_buses.get("SFX.Explosions", {}) as Dictionary).get("volume_db", 0.0)) <= -3.5
			and float((mix_buses.get("SFX.Foley", {}) as Dictionary).get("volume_db", 0.0)) <= -4.0
			and float((mix_buses.get("SFX.Impacts", {}) as Dictionary).get("volume_db", 0.0)) <= -4.5
			and float((mix_buses.get("SFX.DistantBattle", {}) as Dictionary).get("volume_db", 0.0)) <= -3.0
			and float((mix_buses.get("Occluded", {}) as Dictionary).get("volume_db", 0.0)) <= -12.0
		)
		_check(checks, "audio_mix_bus_trims_soft", mix_ok, mix_buses)
		var distant_fx: Array = (mix_buses.get("SFX.DistantBattle", {}) as Dictionary).get("effects", []) as Array
		_check(checks, "audio_mix_distant_battle_lowpassed", distant_fx.has("AudioEffectLowPassFilter"), distant_fx)
		_check(checks, "audio_mix_no_constant_beds", (_audio.runtime as Node).active_bed_events().is_empty() and (_audio.runtime as Node).active_bed_player_count() == 0, (_audio.runtime as Node).active_bed_events())
		sections["mix_buses"] = mix_buses

	# IK wrist errors across recorded states (sample worst from log)
	var max_ik_err: float = 0.0
	# Sample IK error at hip
	_reset_simulation(weapon_id)
	_adv(5)
	var ik_hip: Dictionary = _rig.measure_ik()
	max_ik_err = maxf(max_ik_err, float(ik_hip["ik_error_max_m"]))
	_timeline.request_ads(true)
	_adv(30)
	var ik_ads: Dictionary = _rig.measure_ik()
	max_ik_err = maxf(max_ik_err, float(ik_ads["ik_error_max_m"]))
	var ik_peak: float = float((_rig.measure_ik() as Dictionary)["peak_since_reset_m"])
	max_ik_err = maxf(max_ik_err, ik_peak)
	_check(checks, "hand_ik_reaches_grips", max_ik_err < 0.003, {"hip": ik_hip, "ads": ik_ads, "peak_since_reset_m": ik_peak})
	_adv(120, {}, {"active": false, "grounded": true})

	var failed: int = 0
	for item in checks:
		if not bool((item as Dictionary)["pass"]):
			failed += 1
	var timings_out: Dictionary = {}
	for k in timings.keys():
		timings_out[k] = timings[k]
	return {
		"schema": "janus-ww1-rifle-feel-lab-telemetry-v1",
		"weapon_id": weapon_id,
		"frame_dt_s": snappedf(FRAME, 0.0001),
		"standards": {
			"ads_raise_s_range": [0.30, 0.42],
			"ads_lower_s_range": [0.24, 0.34],
			"sprint_enter_max_s": 0.25,
			"sprint_out_to_fire_max_s": 0.45,
			"bolt_cycle_s_range": [0.60, 0.85],
			"smle_reload_s_range": [2.0, 2.6],
			"g98_reload_s_range": [2.4, 3.0],
			"movement_speeds_m_s": {"walk": 2.4, "crouch": 1.4, "sprint": 4.2},
		},
		"spec": {
			"magazine_capacity": capacity,
			"reload_type": spec["reload_type"],
			"bolt_cycle_s": spec["bolt_cycle_s"],
			"reload_s": (spec["reload"] as Dictionary)["duration_s"],
			"ads_raise_s": spec["ads_raise_s"],
			"ads_lower_s": spec["ads_lower_s"],
			"sprint_enter_s": spec["sprint_enter_s"],
			"sprint_out_s": spec["sprint_out_s"],
			"sprint_out_to_fire_s": spec["sprint_out_to_fire_s"],
		},
		"timings": timings_out,
		"sections": sections,
		"checks": checks,
		"checks_total": checks.size(),
		"checks_failed": failed,
		"passed": failed == 0,
	}


func _find_event_in(events: Array, name: String) -> Dictionary:
	for item in events:
		var ev: Dictionary = item as Dictionary
		if str(ev.get("event", "")) == name:
			return ev
	return {}


func _first_index_of(names: Array, target: String, start_index: int = 0) -> int:
	for i in range(start_index, names.size()):
		if str(names[i]) == target:
			return i
	return -1


func _rig_rest_ok() -> bool:
	var err: Dictionary = _rig.measure_part_rest_error()
	return (
		float(err["bolt_pos_err_m"]) < 0.0001
		and float(err["bolt_rot_err_deg"]) < 0.01
		and float(err["trigger_rot_err_deg"]) < 0.01
		and float(err["magazine_pos_err_m"]) < 0.0001
	)


func _print_banner(width: int, height: int) -> void:
	print("FEEL_LAB weapon=%s mode=%s size=%dx%d renderer=%s gpu=%s" % [
		_active_weapon,
		_mode if _mode != "" else "interactive",
		width, height,
		RenderingServer.get_current_rendering_method(),
		RenderingServer.get_video_adapter_name(),
	])


func _process(delta: float) -> void:
	if _mode != "":
		return
	advance_frame(minf(delta, 0.05), {}, {"active": true, "grounded": true})


func _input(event: InputEvent) -> void:
	if _mode != "":
		return
	if event is InputEventMouseMotion and _mouse_captured:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		_look_yaw = wrapf(_look_yaw - mm.relative.x * 0.0022, -PI, PI)
		_look_pitch = clampf(_look_pitch - mm.relative.y * 0.0022, deg_to_rad(-70.0), deg_to_rad(70.0))
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			if not _mouse_captured:
				_mouse_captured = true
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			elif _timeline != null:
				_timeline.request_fire()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and _timeline != null:
			_timeline.request_ads(mb.pressed)
	elif event is InputEventKey:
		var key: InputEventKey = event as InputEventKey
		if not key.pressed or key.echo:
			return
		match key.keycode:
			KEY_ESCAPE:
				Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
				_mouse_captured = false
				get_tree().quit(0)
			KEY_R:
				_timeline.request_reload()
			KEY_B:
				_timeline.request_bolt_cycle()
			KEY_C:
				_timeline.request_cancel()
			KEY_V:
				_timeline.request_bayonet()
			KEY_G:
				_timeline.request_grenade()
			KEY_F:
				_timeline.request_fire()
			KEY_E:
				_timeline.request_ads(not bool(_last_snapshot.get("aim_requested", false)))
			KEY_Q:
				_timeline.request_sprint(true)
			KEY_X:
				_timeline.request_sprint(false)
			KEY_Z:
				var crouched_now: bool = not bool(_last_snapshot.get("crouched", false))
				_timeline.set_crouched(crouched_now)
				_crouch_target = 1.0 if crouched_now else 0.0
			KEY_1:
				_reset_simulation("smle_no1_mk3")
			KEY_2:
				_reset_simulation("gewehr_98")
			KEY_L:
				trigger_landing(8.0)
