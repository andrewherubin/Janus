extends Node3D

## Isolated Gate 3 Rifle Feel Lab: heavy-simulation SMLE No.1 MkIII and
## Gewehr 98 first-person handling, weapon-part animation, grip-pose arm IK,
## ADS sight alignment, camera feel stack, event-driven FX/audio hooks,
## Forward+ evidence renders and deterministic headless telemetry.

const TimelineScript = preload("res://game/src/rules/ww1_action_timeline.gd")
const FeelRigScript = preload("res://lookdev/feel_lab/feel_rig.gd")

const GRIP_POSES_PATH := "res://game/assets/ww1/characters/grip_poses.json"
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
	"hip_idle", "ads", "fire_kick", "bolt_unlock", "bolt_back", "bolt_forward_lock",
	"reload_out", "reload_in", "sprint_lowered", "sprint_out_raise", "crouch", "landing",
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
	if _mode != "telemetry":
		_configure_window(width, height)
		_configure_render_server()
		_build_environment()
		_build_lights()
		_build_range()
	_build_camera_stack()
	_build_rigs()
	var active_id: String = String(_args.get("weapon", "smle_no1_mk3"))
	if active_id != "smle_no1_mk3" and active_id != "gewehr_98":
		active_id = "smle_no1_mk3"
	_reset_simulation(active_id)
	if _mode == "telemetry":
		_run_telemetry_and_quit()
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


func _build_environment() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	var sky: Sky = Sky.new()
	var hdr_path: String = "res://game/assets/ww1/terrain/sky_overcast_soil_2k.hdr"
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
	var kit_dir: String = "res://game/assets/ww1/trench_kit/"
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
	var kit_dir: String = "res://game/assets/ww1/trench_kit/"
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
	_last_snapshot = _timeline.current_state()
	var ctx: Dictionary = {
		"crouch_blend": 0.0, "look_yaw": 0.0, "look_pitch": 0.0,
		"view_state": _view_motion_state, "active": true,
	}
	_frame_ctx = ctx
	_rig.apply_snapshot(_last_snapshot, 0.0, ctx)
	_update_camera_nodes({})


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
	_last_snapshot = snap
	_update_camera_nodes(vm_frame)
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
	var rear: Vector3 = _rig.camera_local_socket("sight_rear")
	var front: Vector3 = _rig.camera_local_socket("sight_front")
	var base_rear: Vector3 = _rig.ads_xf * _rig.socket_pos("sight_rear")
	var base_front: Vector3 = _rig.ads_xf * _rig.socket_pos("sight_front")
	var live_err: float = maxf(
		maxf(absf(rear.x), absf(rear.y)),
		maxf(absf(front.x), absf(front.y))
	)
	var base_err: float = maxf(
		maxf(absf(base_rear.x), absf(base_rear.y)),
		maxf(absf(base_front.x), absf(base_front.y))
	)
	return {
		"rear_camera_local": rear,
		"front_camera_local": front,
		"live_align_error_m": snappedf(live_err, 0.000001),
		"base_align_error_m": snappedf(base_err, 0.000001),
		"eye_relief_m": snappedf(-rear.z, 0.0001),
		"base_eye_relief_m": snappedf(-base_rear.z, 0.0001),
		"sight_separation_m": snappedf(rear.z - front.z, 0.0001),
		"front_forward_of_rear": front.z < rear.z - 0.15,
	}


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
		"ads":
			_timeline.request_ads(true)
			_adv_until(func(s: Dictionary) -> bool: return str(s["state"]) == "ads", 60)
			_adv(15)
			meta["note"] = "full ADS sight alignment at 0.20 m eye relief, 48 deg FOV"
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
		if shot_name == "ads":
			meta["ads_alignment"] = _ads_align_json()
	return meta


func _ads_align_json() -> Dictionary:
	var a: Dictionary = measure_ads_alignment()
	return {
		"live_align_error_m": a["live_align_error_m"],
		"base_align_error_m": a["base_align_error_m"],
		"eye_relief_m": a["eye_relief_m"],
		"sight_separation_m": a["sight_separation_m"],
		"front_forward_of_rear": a["front_forward_of_rear"],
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
	get_tree().quit(0 if int(meta["save_err"]) == OK else 1)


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
	get_tree().quit(0 if all_passed else 1)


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
	_check(checks, "ads_live_alignment_tight", float(align["live_align_error_m"]) <= 0.002, align["live_align_error_m"])
	_check(checks, "ads_eye_relief_0_20", absf(float(align["base_eye_relief_m"]) - 0.20) < 0.0005, align["base_eye_relief_m"])
	_check(checks, "ads_front_forward_of_rear", bool(align["front_forward_of_rear"]), align["sight_separation_m"])
	var sl: Dictionary = _sightline_check()
	sections["ads_alignment"] = align
	sections["sightline"] = sl
	_check(checks, "ads_sightline_clear", bool(sl["clear"]), "%d hits / %d tris" % [int(sl["hits"]), int(sl["triangles_tested"])])
	# Fire from ADS
	var fire_req_clock: float = float(_timeline.clock)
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
	var bolt_start_clock: float = float(_timeline.clock)
	_timeline.request_bolt_cycle()
	var bolt_wait: Dictionary = _adv_until(func(s: Dictionary) -> bool:
		return str(s["state"]) == "hip" and bool(s["bolt_ready"]), 90)
	var bolt_events: Array = []
	for i in range(bolt_start_index, _event_log.size()):
		bolt_events.append((_event_log[i] as Dictionary).duplicate(true))
	var bolt_total_s: float = float(_timeline.clock) - bolt_start_clock
	var bolt_names: Array = _events_names(bolt_events)
	sections["bolt_cycle"] = {
		"events": _compact_events(bolt_events),
		"observed_frames": bolt_wait["frames"],
		"max_lift_deg": snappedf(TimelineScript.BOLT_LIFT_DEG, 0.01),
		"max_travel_m": snappedf(TimelineScript.BOLT_TRAVEL_M, 0.0001),
	}
	_check(checks, "bolt_event_order", bolt_names == ["bolt_cycle_start", "bolt_unlock", "bolt_back", "casing_eject", "bolt_forward", "bolt_lock"], str(bolt_names))
	var b_unlock: Dictionary = _find_event_in(bolt_events, "bolt_unlock")
	var b_back: Dictionary = _find_event_in(bolt_events, "bolt_back")
	var b_casing: Dictionary = _find_event_in(bolt_events, "casing_eject")
	var b_forward: Dictionary = _find_event_in(bolt_events, "bolt_forward")
	var b_lock: Dictionary = _find_event_in(bolt_events, "bolt_lock")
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
	var reload_start_clock: float = float(_timeline.clock)
	_timeline.request_reload()
	var max_mag_drop: float = 0.0
	var saw_clip: bool = false
	var max_clip_pushed: int = 0
	var reload_frames: int = 0
	var reload_done: bool = false
	for i in range(240):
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
	var reload_events: Array = []
	for i in range(reload_start_index, _event_log.size()):
		reload_events.append((_event_log[i] as Dictionary).duplicate(true))
	var reload_names: Array = _events_names(reload_events)
	var reload_ready_ev: Dictionary = _find_event_in(reload_events, "reload_ready")
	var reload_total_s: float = float(reload_ready_ev.get("t", 0.0)) - reload_start_clock
	var reload_observed_s: float = float(reload_frames) * FRAME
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
	}
	_check(checks, "reload_event_order", reload_names == expected_reload_events, str(reload_names))
	_check(checks, "reload_rounds_restored", reload_done and int(_last_snapshot["rounds"]) == capacity, int(_last_snapshot["rounds"]))
	_check(checks, "reload_bolt_returns_rest", _rig_rest_ok(), _rig.measure_part_rest_error())
	_check(checks, "reload_restores_fireable", bool(_last_snapshot["can_fire"]) and bool(_last_snapshot["bolt_ready"]), _last_snapshot["can_fire"])
	_check(checks, "reload_ready_event_at_total", absf(reload_total_s - float((spec["reload"] as Dictionary)["duration_s"])) < 0.001, snappedf(reload_total_s, 0.0001))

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
	trigger_landing(9.0)
	_adv(2)
	var land_dip: float = _landing_dip
	var land_rig: Dictionary = _rig.measure_effects()
	_check(checks, "landing_dips_camera", land_dip < -0.01, snappedf(land_dip, 0.0001))
	_check(checks, "landing_moves_weapon", float(land_rig["landing_weapon_y_m"]) < -0.005, land_rig["landing_weapon_y_m"])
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
