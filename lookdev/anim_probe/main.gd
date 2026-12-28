extends Node3D

## Isolated WW1 animation library probe (Godot 4.8 Forward+).
##
## Loads the committed shared AnimationLibrary on British/German LOD0/LOD1
## GLBs, validates clip metadata/track paths/pose application, smoke-tests an
## AnimationTree BlendSpace1D, measures CPU advance cost, and renders a set of
## playback snapshots at 1920x1080 and 1600x900 outside the repo.

const LIB_PATH := "res://anim/ww1_animation_library.res"
const MANIFEST_PATH := "res://anim/manifest.json"
const TRACK_PREFIX := "Armature/Skeleton3D"
const REQUIRED_CLIPS: Array[String] = [
	"idle_unarmed", "walk_fwd", "jog_fwd", "sprint_fwd", "crouch_idle", "crouch_walk_fwd",
	"aim_pistol", "shoot_pistol", "reload_pistol", "death_front", "hit_chest", "hit_head",
	"climb_up_1m", "overhand_throw", "jump_start", "jump_air", "jump_land", "melee_hook",
]
const RIGS: Array[Dictionary] = [
	{"id": "british_lod0", "glb": "res://assets/british_rifleman_lod0.glb", "expected_bones": 53},
	{"id": "british_lod1", "glb": "res://assets/british_rifleman_lod1.glb", "expected_bones": 53},
	{"id": "german_lod0", "glb": "res://assets/german_rifleman_lod0.glb", "expected_bones": 53},
	{"id": "german_lod1", "glb": "res://assets/german_rifleman_lod1.glb", "expected_bones": 53},
]
const MONITOR_BONES: Array[String] = ["pelvis", "spine_01", "head", "upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r", "thigh_l", "thigh_r", "calf_l", "calf_r", "foot_l", "foot_r"]
const SHOTS: Array[Dictionary] = [
	{"name": "british_idle_unarmed_t000", "rig": "british_lod0", "clip": "idle_unarmed", "phase": 0.0, "cam": "full"},
	{"name": "british_idle_unarmed_t50", "rig": "british_lod0", "clip": "idle_unarmed", "phase": 0.5, "cam": "full"},
	{"name": "british_walk_fwd_25", "rig": "british_lod0", "clip": "walk_fwd", "phase": 0.25, "cam": "full"},
	{"name": "british_walk_fwd_50", "rig": "british_lod0", "clip": "walk_fwd", "phase": 0.5, "cam": "full"},
	{"name": "british_jog_fwd_25", "rig": "british_lod0", "clip": "jog_fwd", "phase": 0.25, "cam": "full"},
	{"name": "british_jog_fwd_50", "rig": "british_lod0", "clip": "jog_fwd", "phase": 0.5, "cam": "full"},
	{"name": "british_sprint_fwd_25", "rig": "british_lod0", "clip": "sprint_fwd", "phase": 0.25, "cam": "full"},
	{"name": "british_walk_carry_fwd_50", "rig": "british_lod0", "clip": "walk_carry_fwd", "phase": 0.5, "cam": "full"},
	{"name": "british_crouch_idle_50", "rig": "british_lod0", "clip": "crouch_idle", "phase": 0.5, "cam": "full"},
	{"name": "british_crouch_walk_fwd_50", "rig": "british_lod0", "clip": "crouch_walk_fwd", "phase": 0.5, "cam": "full"},
	{"name": "british_jump_start_launch", "rig": "british_lod0", "clip": "jump_start", "phase": 0.55, "cam": "full"},
	{"name": "british_jump_air_50", "rig": "british_lod0", "clip": "jump_air", "phase": 0.5, "cam": "full"},
	{"name": "british_jump_land_35", "rig": "british_lod0", "clip": "jump_land", "phase": 0.35, "cam": "full"},
	{"name": "british_climb_up_1m_50", "rig": "british_lod0", "clip": "climb_up_1m", "phase": 0.5, "cam": "full"},
	{"name": "british_idle_pistol_50", "rig": "british_lod0", "clip": "idle_pistol", "phase": 0.5, "cam": "upper"},
	{"name": "british_aim_pistol", "rig": "british_lod0", "clip": "aim_pistol", "phase": 0.9, "cam": "upper"},
	{"name": "british_shoot_pistol_20", "rig": "british_lod0", "clip": "shoot_pistol", "phase": 0.2, "cam": "upper"},
	{"name": "british_reload_pistol_50", "rig": "british_lod0", "clip": "reload_pistol", "phase": 0.5, "cam": "upper"},
	{"name": "british_hit_chest_35", "rig": "british_lod0", "clip": "hit_chest", "phase": 0.35, "cam": "upper"},
	{"name": "british_hit_head_35", "rig": "british_lod0", "clip": "hit_head", "phase": 0.35, "cam": "upper"},
	{"name": "british_hit_knockback_35", "rig": "british_lod0", "clip": "hit_knockback", "phase": 0.35, "cam": "full"},
	{"name": "british_death_front_55", "rig": "british_lod0", "clip": "death_front", "phase": 0.55, "cam": "low"},
	{"name": "british_death_front_end", "rig": "british_lod0", "clip": "death_front", "phase": 1.0, "cam": "low"},
	{"name": "british_melee_hook_35", "rig": "british_lod0", "clip": "melee_hook", "phase": 0.35, "cam": "full"},
	{"name": "british_overhand_throw_22", "rig": "british_lod0", "clip": "overhand_throw", "phase": 0.22, "cam": "full"},
	{"name": "british_interact_50", "rig": "british_lod0", "clip": "interact", "phase": 0.5, "cam": "full"},
	{"name": "german_idle_unarmed_t000", "rig": "german_lod0", "clip": "idle_unarmed", "phase": 0.0, "cam": "full"},
	{"name": "german_walk_fwd_50", "rig": "german_lod0", "clip": "walk_fwd", "phase": 0.5, "cam": "full"},
	{"name": "german_jog_fwd_25", "rig": "german_lod0", "clip": "jog_fwd", "phase": 0.25, "cam": "full"},
	{"name": "german_crouch_idle_50", "rig": "german_lod0", "clip": "crouch_idle", "phase": 0.5, "cam": "full"},
	{"name": "german_aim_pistol", "rig": "german_lod0", "clip": "aim_pistol", "phase": 0.9, "cam": "upper"},
	{"name": "german_death_front_55", "rig": "german_lod0", "clip": "death_front", "phase": 0.55, "cam": "low"},
	{"name": "british_lod1_walk_fwd_50", "rig": "british_lod1", "clip": "walk_fwd", "phase": 0.5, "cam": "full"},
	{"name": "british_lod1_aim_pistol", "rig": "british_lod1", "clip": "aim_pistol", "phase": 0.9, "cam": "upper"},
	{"name": "german_lod1_walk_fwd_50", "rig": "german_lod1", "clip": "walk_fwd", "phase": 0.5, "cam": "full"},
]

var env: Environment
var sun: DirectionalLight3D
var fill: DirectionalLight3D
var camera: Camera3D
var ground: MeshInstance3D
var models_root: Node3D
var stage_root: Node3D
var library: AnimationLibrary
var manifest: Dictionary
var shot_dir := ""
var out_w := 1920
var out_h := 1080
var skip_render := false
var results: Dictionary = {
	"errors": [],
	"library": {},
	"rigs": {},
	"animation_tree": {},
	"perf": {},
	"shots": {},
	"timings": {},
}
var scene_cache: Dictionary = {}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	for i in range(args.size()):
		if args[i] == "--shots" and i + 1 < args.size():
			shot_dir = args[i + 1]
		elif args[i] == "--width" and i + 1 < args.size():
			out_w = int(args[i + 1])
		elif args[i] == "--height" and i + 1 < args.size():
			out_h = int(args[i + 1])
		elif args[i] == "--skip-render":
			skip_render = true
	if shot_dir.is_empty():
		shot_dir = ProjectSettings.globalize_path("user://shots")
	DirAccess.make_dir_recursive_absolute(shot_dir)
	DisplayServer.window_set_size(Vector2i(out_w, out_h))
	get_window().size = Vector2i(out_w, out_h)
	await get_tree().process_frame
	await get_tree().process_frame
	_setup_world()
	models_root = Node3D.new()
	models_root.name = "Models"
	add_child(models_root)
	stage_root = Node3D.new()
	stage_root.name = "ValidationRigs"
	add_child(stage_root)
	stage_root.visible = false
	_load_library()
	_validate_library()
	await _validate_all_rigs()
	await _test_animation_tree()
	await _measure_cpu()
	if not skip_render:
		await _render_all()
	_cleanup()
	_write_results()
	print("PROBE_DONE errors=", results["errors"].size())
	get_tree().quit(0 if results["errors"].is_empty() else 1)


func _setup_world() -> void:
	RenderingServer.directional_shadow_atlas_set_size(2048, true)
	get_viewport().msaa_3d = Viewport.MSAA_2X
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	get_viewport().use_taa = false

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.60, 0.63, 0.66)
	sm.sky_horizon_color = Color(0.86, 0.86, 0.82)
	sm.sky_curve = 0.11
	sm.ground_bottom_color = Color(0.16, 0.14, 0.12)
	sm.ground_horizon_color = Color(0.50, 0.49, 0.45)
	sm.ground_curve = 0.06
	sm.sun_angle_max = 28.0
	sm.sun_curve = 0.10
	sm.sky_energy_multiplier = 1.02
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.72, 0.75, 0.78)
	env.ambient_light_sky_contribution = 0.92
	env.ambient_light_energy = 0.95
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.88
	env.tonemap_white = 6.0
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.15
	env.adjustment_saturation = 0.90
	env.glow_enabled = true
	env.glow_intensity = 0.20
	env.glow_strength = 0.9
	env.ssao_enabled = false
	env.ssil_enabled = false
	env.ssr_enabled = false
	env.sdfgi_enabled = false
	env.volumetric_fog_enabled = false
	env.fog_enabled = true
	env.fog_light_color = Color(0.62, 0.64, 0.64)
	env.fog_light_energy = 0.85
	env.fog_density = 0.0065
	env.fog_sky_affect = 0.35
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.95, 0.88)
	sun.light_energy = 1.52
	sun.rotation_degrees = Vector3(-47.0, 36.0, 0.0)
	sun.shadow_enabled = true
	sun.light_angular_distance = 0.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 60.0
	sun.directional_shadow_split_1 = 0.32
	sun.directional_shadow_fade_start = 0.85
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.6
	sun.shadow_blur = 0.0
	add_child(sun)

	fill = DirectionalLight3D.new()
	fill.light_color = Color(0.74, 0.81, 0.95)
	fill.light_energy = 0.42
	fill.rotation_degrees = Vector3(-28.0, -150.0, 0.0)
	fill.shadow_enabled = false
	add_child(fill)

	var pm := PlaneMesh.new()
	pm.size = Vector2(140.0, 140.0)
	pm.subdivide_width = 160
	pm.subdivide_depth = 160
	ground = MeshInstance3D.new()
	ground.mesh = pm
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var gm := ShaderMaterial.new()
	gm.shader = load("res://mud_ground.gdshader")
	ground.material_override = gm
	add_child(ground)

	camera = Camera3D.new()
	camera.fov = 40.0
	camera.near = 0.03
	camera.far = 400.0
	camera.current = true
	add_child(camera)


func _fail(msg: String) -> void:
	results["errors"].append(msg)
	print("PROBE_ERROR ", msg)


func _load_library() -> void:
	var res: Resource = load(LIB_PATH)
	if res is AnimationLibrary:
		library = res as AnimationLibrary
	else:
		_fail("failed to load AnimationLibrary at %s" % LIB_PATH)
		library = AnimationLibrary.new()
	var mf := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	if mf == null:
		_fail("missing manifest %s" % MANIFEST_PATH)
		manifest = {}
	else:
		var parsed: Variant = JSON.parse_string(mf.get_as_text())
		if parsed is Dictionary:
			manifest = parsed as Dictionary
		else:
			_fail("manifest JSON parse failed")
			manifest = {}


func _validate_library() -> void:
	var summary := {"clips": {}, "errors": 0}
	if manifest.is_empty():
		summary["errors"] = 1
		results["library"] = summary
		return
	var lib_info: Dictionary = manifest.get("library", {})
	var manifest_clips: Dictionary = manifest.get("clips", {})
	var bone_names: Array = manifest.get("target_rig", {}).get("bone_names", [])
	var bone_set: Dictionary = {}
	for b in bone_names:
		bone_set[str(b)] = true
	var names: Array = []
	for n in library.get_animation_list():
		names.append(str(n))
	names.sort()
	for required in REQUIRED_CLIPS:
		if not names.has(required):
			_fail("library missing required clip %s" % required)
			summary["errors"] = int(summary["errors"]) + 1
	if names.size() != int(lib_info.get("clip_count", -1)):
		_fail("clip count %d != manifest %s" % [names.size(), lib_info.get("clip_count")])
		summary["errors"] = int(summary["errors"]) + 1
	var total_keys := 0
	var max_tracks := 0
	for name in names:
		var anim: Animation = library.get_animation(StringName(name))
		if anim == null:
			_fail("missing Animation resource for %s" % name)
			continue
		var clip_meta: Dictionary = manifest_clips.get(name, {})
		var info := {"length": anim.length, "loop_mode": anim.loop_mode, "track_count": anim.get_track_count(), "keys": 0}
		if absf(anim.length - float(clip_meta.get("duration_s", -1.0))) > 0.005:
			_fail("%s length %.4f != manifest %.4f" % [name, anim.length, float(clip_meta.get("duration_s", -1.0))])
		var expected_loop := 1 if bool(clip_meta.get("loop", false)) else 0
		if anim.loop_mode != expected_loop:
			_fail("%s loop_mode %d != expected %d" % [name, anim.loop_mode, expected_loop])
		if anim.get_track_count() > 100:
			_fail("%s track count %d > 100" % [name, anim.get_track_count()])
		if anim.get_track_count() != int(clip_meta.get("track_count", -1)):
			_fail("%s track count %d != manifest %s" % [name, anim.get_track_count(), clip_meta.get("track_count")])
		max_tracks = maxi(max_tracks, anim.get_track_count())
		var rotation_tracks := 0
		var position_tracks := 0
		for ti in range(anim.get_track_count()):
			var ttype: int = anim.track_get_type(ti)
			if ttype == Animation.TYPE_ROTATION_3D:
				rotation_tracks += 1
			elif ttype == Animation.TYPE_POSITION_3D:
				position_tracks += 1
			else:
				_fail("%s track %d unexpected type %d" % [name, ti, ttype])
			var path: NodePath = anim.track_get_path(ti)
			var path_text: String = str(path)
			if not path_text.begins_with(TRACK_PREFIX + ":"):
				_fail("%s track %d bad node path %s" % [name, ti, path_text])
				continue
			var bone: String = path_text.substr(TRACK_PREFIX.length() + 1)
			if not bone_set.has(bone):
				_fail("%s track %d unknown bone %s" % [name, ti, bone])
			var kc: int = anim.track_get_key_count(ti)
			if kc < 2:
				_fail("%s track %d has %d keys" % [name, ti, kc])
			var prev_t := -1.0
			for ki in range(kc):
				var kt: float = anim.track_get_key_time(ti, ki)
				if kt < -0.0001 or kt > anim.length + 0.001:
					_fail("%s track %d key %d time %.4f out of range" % [name, ti, ki, kt])
				if kt <= prev_t and absf(kt - prev_t) > 0.00001:
					_fail("%s track %d keys not sorted at %d" % [name, ti, ki])
				prev_t = kt
				if ttype == Animation.TYPE_ROTATION_3D:
					var q: Quaternion = anim.rotation_track_interpolate(ti, kt)
					if not _quat_finite(q):
						_fail("%s track %d key %d non-finite quat" % [name, ti, ki])
					if absf(q.length() - 1.0) > 0.001:
						_fail("%s track %d key %d non-unit quat len %.4f" % [name, ti, ki, q.length()])
				elif ttype == Animation.TYPE_POSITION_3D:
					var p: Vector3 = anim.position_track_interpolate(ti, kt)
					if not p.is_finite():
						_fail("%s track %d key %d non-finite position" % [name, ti, ki])
			info["keys"] = int(info["keys"]) + kc
			total_keys += kc
			if bool(clip_meta.get("loop", false)):
				if ttype == Animation.TYPE_ROTATION_3D:
					var q0: Quaternion = anim.rotation_track_interpolate(ti, 0.0)
					var qn: Quaternion = anim.rotation_track_interpolate(ti, anim.length)
					if absf(q0.normalized().dot(qn.normalized())) < 0.9999:
						_fail("%s loop seam mismatch on track %d (%s)" % [name, ti, path_text])
				elif ttype == Animation.TYPE_POSITION_3D:
					var p0: Vector3 = anim.position_track_interpolate(ti, 0.0)
					var pn: Vector3 = anim.position_track_interpolate(ti, anim.length)
					if p0.distance_to(pn) > 0.0005:
						_fail("%s loop seam mismatch on position track %d" % [name, ti])
		if rotation_tracks != 53:
			_fail("%s rotation tracks %d != 53" % [name, rotation_tracks])
		if position_tracks != 1:
			_fail("%s position tracks %d != 1" % [name, position_tracks])
		info["rotation_tracks"] = rotation_tracks
		info["position_tracks"] = position_tracks
		summary["clips"][name] = info
	summary["clip_count"] = names.size()
	summary["max_tracks_per_clip"] = max_tracks
	summary["total_keys"] = total_keys
	summary["library_bytes"] = FileAccess.get_file_as_bytes(LIB_PATH).size()
	library.set_meta("clip_names", names)
	results["library"] = summary
	print("PROBE_LIBRARY clips=%d max_tracks=%d keys=%d bytes=%d" % [names.size(), max_tracks, total_keys, int(summary["library_bytes"])])


func _quat_finite(q: Quaternion) -> bool:
	return is_finite(q.x) and is_finite(q.y) and is_finite(q.z) and is_finite(q.w)


func _spawn(glb: String, parent: Node) -> Dictionary:
	if not scene_cache.has(glb):
		scene_cache[glb] = load(glb)
	var packed: PackedScene = scene_cache[glb]
	var inst: Node3D = packed.instantiate() as Node3D
	parent.add_child(inst)
	var skel: Skeleton3D = null
	var mesh_inst: MeshInstance3D = null
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is Skeleton3D and skel == null:
			skel = n as Skeleton3D
		if n is MeshInstance3D and mesh_inst == null:
			mesh_inst = n as MeshInstance3D
	var player := AnimationPlayer.new()
	player.name = "ProbeAnimationPlayer"
	inst.add_child(player)
	player.root_node = NodePath("..")
	player.add_animation_library("", library)
	return {"root": inst, "skel": skel, "mesh": mesh_inst, "player": player}


func _reset_player(player: AnimationPlayer) -> void:
	player.stop()
	player.play("idle_unarmed", 0.0)
	player.seek(0.0, true)
	player.pause()


func _validate_all_rigs() -> void:
	for rig_def in RIGS:
		var rig_id: String = str(rig_def["id"])
		var glb_path: String = str(rig_def["glb"])
		if not ResourceLoader.exists(glb_path):
			_fail("missing GLB %s" % glb_path)
			continue
		var spawned: Dictionary = _spawn(glb_path, stage_root)
		await get_tree().process_frame
		var root: Node3D = spawned["root"] as Node3D
		var skel: Skeleton3D = spawned["skel"] as Skeleton3D
		var player: AnimationPlayer = spawned["player"] as AnimationPlayer
		var rig_result := {
			"ok": true, "glb": glb_path.get_file(), "bone_count": 0, "finger_bones": 0,
			"node_path_ok": false, "clips": {}, "mesh_aabb": [],
		}
		if skel == null:
			_fail("%s: no Skeleton3D found" % rig_id)
			root.queue_free()
			continue
		rig_result["bone_count"] = skel.get_bone_count()
		if skel.get_bone_count() != int(rig_def["expected_bones"]):
			_fail("%s: bone count %d != %d" % [rig_id, skel.get_bone_count(), int(rig_def["expected_bones"])])
		var finger_count := 0
		for i in range(skel.get_bone_count()):
			var bn: String = skel.get_bone_name(i)
			if bn.begins_with("thumb_") or bn.begins_with("index_") or bn.begins_with("middle_") or bn.begins_with("ring_") or bn.begins_with("pinky_"):
				finger_count += 1
		rig_result["finger_bones"] = finger_count
		if finger_count != 30:
			_fail("%s: finger bone count %d != 30" % [rig_id, finger_count])
		var resolved: Node = root.get_node_or_null(TRACK_PREFIX)
		var path_ok: bool = resolved == skel and str(skel.get_path()).ends_with(TRACK_PREFIX)
		rig_result["node_path_ok"] = path_ok
		if not path_ok:
			_fail("%s: track node path %s does not resolve to Skeleton3D (%s)" % [rig_id, TRACK_PREFIX, root.get_path_to(skel)])
		var mesh_inst: MeshInstance3D = spawned["mesh"] as MeshInstance3D
		if mesh_inst != null:
			var mb: AABB = mesh_inst.get_aabb()
			rig_result["mesh_aabb"] = [mb.position.x, mb.position.y, mb.position.z, mb.size.x, mb.size.y, mb.size.z]
		# Rest rotation per bone for delta measurement.
		var rest_rot: Array[Quaternion] = []
		for i in range(skel.get_bone_count()):
			rest_rot.append(skel.get_bone_rest(i).basis.get_rotation_quaternion().normalized())
		var clip_names: Array = library.get_meta("clip_names", [])
		for clip_name_v in clip_names:
			var clip_name: String = str(clip_name_v)
			var anim: Animation = library.get_animation(StringName(clip_name))
			if anim == null:
				continue
			# Track paths must resolve to actual bones on this rig.
			for ti in range(anim.get_track_count()):
				var ptxt: String = str(anim.track_get_path(ti))
				if not ptxt.begins_with(TRACK_PREFIX + ":"):
					_fail("%s/%s: bad path %s" % [rig_id, clip_name, ptxt])
					continue
				var bone_name: String = ptxt.substr(TRACK_PREFIX.length() + 1)
				if skel.find_bone(bone_name) < 0:
					_fail("%s/%s: bone %s missing on rig" % [rig_id, clip_name, bone_name])
			var max_angle_by_bone: Dictionary = {}
			var bounds_min := Vector3(1e9, 1e9, 1e9)
			var bounds_max := Vector3(-1e9, -1e9, -1e9)
			var nonfinite := 0
			var scale_bad := 0
			var loop_first_sample: Array[Quaternion] = []
			var loop_last_sample: Array[Quaternion] = []
			var phases: Array[float] = [0.0, 0.25, 0.5, 0.75]
			if anim.loop_mode != Animation.LOOP_NONE:
				phases.append(1.0)
			for phase in phases:
				player.stop()
				player.play(clip_name, 0.0)
				player.seek(clampf(phase * anim.length, 0.0, anim.length), true)
				player.pause()
				await get_tree().process_frame
				var pose_snapshot: Array[Quaternion] = []
				for bi in range(skel.get_bone_count()):
					var bname: String = skel.get_bone_name(bi)
					var cur_q: Quaternion = skel.get_bone_pose_rotation(bi)
					var delta_deg: float = rad_to_deg(rest_rot[bi].angle_to(cur_q))
					max_angle_by_bone[bname] = maxf(float(max_angle_by_bone.get(bname, 0.0)), delta_deg)
					var g: Transform3D = skel.get_bone_global_pose(bi)
					if not g.origin.is_finite() or not _quat_finite(g.basis.get_rotation_quaternion()) or not g.basis.x.is_finite():
						nonfinite += 1
					var sx: float = g.basis.x.length()
					var sy: float = g.basis.y.length()
					var sz: float = g.basis.z.length()
					if absf(sx - 1.0) > 0.002 or absf(sy - 1.0) > 0.002 or absf(sz - 1.0) > 0.002:
						scale_bad += 1
					if g.basis.determinant() < 0.99:
						scale_bad += 1
					bounds_min = bounds_min.min(g.origin)
					bounds_max = bounds_max.max(g.origin)
					pose_snapshot.append(cur_q)
				if phase == 0.0:
					loop_first_sample = pose_snapshot
				elif phase == 1.0:
					loop_last_sample = pose_snapshot
			var animated_bones := 0
			var max_angle_all := 0.0
			for bname in max_angle_by_bone.keys():
				var ang: float = float(max_angle_by_bone[bname])
				max_angle_all = maxf(max_angle_all, ang)
				if ang > 0.5:
					animated_bones += 1
			var loop_seam_deg := 0.0
			if anim.loop_mode != Animation.LOOP_NONE and loop_first_sample.size() == loop_last_sample.size():
				for bi in range(loop_first_sample.size()):
					loop_seam_deg = maxf(loop_seam_deg, rad_to_deg(loop_first_sample[bi].angle_to(loop_last_sample[bi])))
			var bounds_ok: bool = bounds_min.x > -2.5 and bounds_max.x < 2.5 and bounds_min.y > -0.8 and bounds_max.y < 3.2 and bounds_min.z > -3.0 and bounds_max.z < 3.0
			var ok: bool = animated_bones >= 5 and nonfinite == 0 and scale_bad == 0 and bounds_ok and loop_seam_deg < 0.2
			if not ok:
				_fail("%s/%s: animated_bones=%d nonfinite=%d scale_bad=%d bounds_ok=%s loop_seam=%.3f" % [rig_id, clip_name, animated_bones, nonfinite, scale_bad, str(bounds_ok), loop_seam_deg])
			rig_result["clips"][clip_name] = {
				"animated_bones": animated_bones,
				"max_angle_deg": snappedf(max_angle_all, 0.01),
				"loop_seam_deg": snappedf(loop_seam_deg, 0.001),
				"nonfinite": nonfinite,
				"scale_bad": scale_bad,
				"bounds_min": [snappedf(bounds_min.x, 0.001), snappedf(bounds_min.y, 0.001), snappedf(bounds_min.z, 0.001)],
				"bounds_max": [snappedf(bounds_max.x, 0.001), snappedf(bounds_max.y, 0.001), snappedf(bounds_max.z, 0.001)],
				"bounds_ok": bounds_ok,
				"ok": ok,
			}
			rig_result["ok"] = bool(rig_result["ok"]) and ok
		results["rigs"][rig_id] = rig_result
		print("PROBE_RIG %s bones=%d fingers=%d path_ok=%s clips=%d ok=%s" % [rig_id, skel.get_bone_count(), finger_count, str(path_ok), rig_result["clips"].size(), str(rig_result["ok"])])
		root.queue_free()
		await get_tree().process_frame


func _test_animation_tree() -> void:
	var glb := "res://assets/british_rifleman_lod0.glb"
	var spawned: Dictionary = _spawn(glb, stage_root)
	var root: Node3D = spawned["root"] as Node3D
	var skel: Skeleton3D = spawned["skel"] as Skeleton3D
	var player: AnimationPlayer = spawned["player"] as AnimationPlayer
	var tree := AnimationTree.new()
	tree.name = "ProbeAnimationTree"
	root.add_child(tree)
	tree.root_node = NodePath("..")
	tree.anim_player = NodePath("../ProbeAnimationPlayer")
	var bs := AnimationNodeBlendSpace1D.new()
	bs.min_space = 0.0
	bs.max_space = 6.0
	var points: Array = [["idle_unarmed", 0.0], ["walk_fwd", 1.6], ["jog_fwd", 4.0], ["sprint_fwd", 6.0]]
	for item in points:
		var an := AnimationNodeAnimation.new()
		an.animation = StringName(str(item[0]))
		bs.add_blend_point(an, float(item[1]), -1, StringName("pt_" + str(item[0])))
	tree.tree_root = bs
	tree.active = true
	player.play("idle_unarmed", 0.0)
	await get_tree().process_frame
	var probe_bone: int = skel.find_bone("thigh_l")
	var poses := {}
	var positions: Array = [0.0, 1.6, 2.8, 4.0, 6.0]
	var max_pose_delta := 0.0
	var prev_q := Quaternion.IDENTITY
	for pos in positions:
		tree.set("parameters/blend_position", pos)
		for i in range(12):
			await get_tree().process_frame
		var q: Quaternion = skel.get_bone_pose_rotation(probe_bone)
		var readback: float = float(tree.get("parameters/blend_position"))
		poses[str(pos)] = [snappedf(q.x, 0.0001), snappedf(q.y, 0.0001), snappedf(q.z, 0.0001), snappedf(q.w, 0.0001)]
		if pos > 0.0:
			max_pose_delta = maxf(max_pose_delta, rad_to_deg(prev_q.angle_to(q)))
		prev_q = q
		if absf(readback - pos) > 0.001:
			_fail("AnimationTree blend_position readback %.3f != %.3f" % [readback, pos])
	var ok: bool = max_pose_delta > 1.0
	if not ok:
		_fail("AnimationTree blend space did not change pose (max delta %.3f deg)" % max_pose_delta)
	results["animation_tree"] = {
		"ok": ok, "root_type": "AnimationNodeBlendSpace1D", "blend_points": points,
		"probe_bone": "thigh_l", "max_pose_delta_deg": snappedf(max_pose_delta, 0.01),
		"pose_by_blend_position": poses,
	}
	print("PROBE_TREE ok=%s max_pose_delta_deg=%.2f" % [str(ok), max_pose_delta])
	tree.queue_free()
	root.queue_free()
	await get_tree().process_frame


func _measure_cpu() -> void:
	var glb := "res://assets/british_rifleman_lod2.glb"
	if not ResourceLoader.exists(glb):
		results["perf"] = {"ok": false, "reason": "missing %s" % glb}
		return
	var perf_root := Node3D.new()
	perf_root.name = "PerfRoot"
	add_child(perf_root)
	var clips: Array[String] = ["idle_unarmed", "walk_fwd", "jog_fwd", "sprint_fwd"]
	var direct := _build_perf_actors(glb, perf_root, 24, clips, false)
	await get_tree().process_frame
	for p in direct:
		(p as AnimationPlayer).advance(1.0 / 60.0)
	var frames := 600
	var t0: int = Time.get_ticks_usec()
	for f in range(frames):
		for p in direct:
			(p as AnimationPlayer).advance(1.0 / 60.0)
	var dt_direct: float = float(Time.get_ticks_usec() - t0) / float(frames)
	for n in perf_root.get_children():
		n.queue_free()
	await get_tree().process_frame
	var tree_mixers := _build_perf_actors(glb, perf_root, 24, clips, true)
	await get_tree().process_frame
	for m in tree_mixers:
		(m as AnimationTree).advance(1.0 / 60.0)
	t0 = Time.get_ticks_usec()
	for f in range(frames):
		for m in tree_mixers:
			(m as AnimationTree).advance(1.0 / 60.0)
	var dt_tree: float = float(Time.get_ticks_usec() - t0) / float(frames)
	perf_root.queue_free()
	await get_tree().process_frame
	results["perf"] = {
		"ok": true,
		"actors": 24,
		"frames": frames,
		"glb": glb.get_file(),
		"direct_player_us_per_frame": snappedf(dt_direct, 0.1),
		"direct_player_us_per_actor_frame": snappedf(dt_direct / 24.0, 0.1),
		"animation_tree_blend_us_per_frame": snappedf(dt_tree, 0.1),
		"animation_tree_blend_us_per_actor_frame": snappedf(dt_tree / 24.0, 0.1),
		"budget_animation_cpu_ms_max": 1.0,
		"note": "Measured in headless scratch project with 24 LOD2 actors advancing manually; wall-clock on this machine, not a GPU frame time.",
	}
	print("PROBE_PERF direct_us_frame=%.1f tree_us_frame=%.1f actors=24" % [dt_direct, dt_tree])


func _build_perf_actors(glb: String, parent: Node3D, count: int, clips: Array[String], use_tree: bool) -> Array:
	var out: Array = []
	var packed: PackedScene = load(glb)
	for i in range(count):
		var inst: Node3D = packed.instantiate() as Node3D
		inst.visible = false
		parent.add_child(inst)
		var player := AnimationPlayer.new()
		player.name = "PerfPlayer"
		inst.add_child(player)
		player.root_node = NodePath("..")
		player.add_animation_library("", library)
		player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		var clip: String = clips[i % clips.size()]
		player.play(clip, 0.0)
		if not use_tree:
			out.append(player)
			continue
		var tree := AnimationTree.new()
		tree.name = "PerfTree"
		inst.add_child(tree)
		tree.root_node = NodePath("..")
		tree.anim_player = NodePath("../PerfPlayer")
		var bs := AnimationNodeBlendSpace1D.new()
		bs.min_space = 0.0
		bs.max_space = 6.0
		for pair in [["idle_unarmed", 0.0], ["walk_fwd", 1.6], ["jog_fwd", 4.0], ["sprint_fwd", 6.0]]:
			var an := AnimationNodeAnimation.new()
			an.animation = StringName(str(pair[0]))
			bs.add_blend_point(an, float(pair[1]), -1, StringName("pt_" + str(pair[0])))
		tree.tree_root = bs
		tree.active = true
		tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		tree.set("parameters/blend_position", [0.0, 1.6, 4.0, 6.0][i % 4])
		out.append(tree)
	return out


func _clear_models() -> void:
	for c in models_root.get_children():
		c.queue_free()
	await get_tree().process_frame


func _place_rig(glb_path: String) -> Dictionary:
	var spawned: Dictionary = _spawn(glb_path, models_root)
	return spawned


func _rig_glb(rig_id: String) -> String:
	for rig_def in RIGS:
		if str(rig_def["id"]) == rig_id:
			return str(rig_def["glb"])
	return ""


func _camera_for(cam_kind: String) -> void:
	if cam_kind == "upper":
		camera.fov = 38.0
		camera.look_at_from_position(Vector3(0.85, 1.42, 2.05), Vector3(0.0, 1.24, 0.05), Vector3.UP)
	elif cam_kind == "low":
		camera.fov = 40.0
		camera.look_at_from_position(Vector3(1.35, 1.05, 3.35), Vector3(0.0, 0.55, -0.25), Vector3.UP)
	else:
		camera.fov = 40.0
		camera.look_at_from_position(Vector3(1.15, 1.25, 3.5), Vector3(0.0, 0.95, 0.0), Vector3.UP)


func _image_stats(img: Image) -> Dictionary:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var step_x: int = maxi(1, int(w / 96))
	var step_y: int = maxi(1, int(h / 54))
	var total := 0.0
	var total_sq := 0.0
	var count := 0
	for y in range(0, h, step_y):
		for x in range(0, w, step_x):
			var c: Color = img.get_pixel(x, y)
			var lum: float = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			total += lum
			total_sq += lum * lum
			count += 1
	var mean: float = total / float(maxi(1, count))
	var variance: float = maxf(0.0, total_sq / float(maxi(1, count)) - mean * mean)
	return {"mean_lum": snappedf(mean, 0.0001), "std_lum": snappedf(sqrt(variance), 0.0001)}


func _render_all() -> void:
	var sizes: Array[Vector2i] = [Vector2i(1920, 1080), Vector2i(1600, 900)]
	for size in sizes:
		out_w = size.x
		out_h = size.y
		DisplayServer.window_set_size(Vector2i(out_w, out_h))
		get_window().size = Vector2i(out_w, out_h)
		await get_tree().process_frame
		await get_tree().process_frame
		var res_dir := shot_dir.path_join("%dx%d" % [out_w, out_h])
		DirAccess.make_dir_recursive_absolute(res_dir)
		await _render_shot_set(res_dir)


func _render_shot_set(res_dir: String) -> void:
	var current_rig := ""
	var current_spawn: Dictionary = {}
	var shot_entries: Array = []
	for shot in SHOTS:
		var rig_id: String = str(shot["rig"])
		if rig_id != current_rig:
			await _clear_models()
			current_spawn = _place_rig(_rig_glb(rig_id))
			current_rig = rig_id
		var player: AnimationPlayer = current_spawn["player"] as AnimationPlayer
		var clip: String = str(shot["clip"])
		var anim: Animation = library.get_animation(StringName(clip))
		var phase: float = float(shot["phase"])
		player.stop()
		player.play(clip, 0.0)
		player.seek(clampf(phase * anim.length, 0.0, anim.length), true)
		player.pause()
		_camera_for(str(shot["cam"]))
		await get_tree().process_frame
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img: Image = get_viewport().get_texture().get_image()
		var fname: String = "%s.png" % str(shot["name"])
		var fpath: String = res_dir.path_join(fname)
		img.save_png(fpath)
		var stats: Dictionary = _image_stats(img)
		var entry := {
			"file": fname, "rig": rig_id, "clip": clip, "phase": phase, "time_s": snappedf(phase * anim.length, 0.001),
			"cam": str(shot["cam"]), "w": img.get_width(), "h": img.get_height(),
			"bytes": FileAccess.get_file_as_bytes(fpath).size(),
			"sha256": FileAccess.get_sha256(fpath),
			"mean_lum": stats["mean_lum"], "std_lum": stats["std_lum"],
		}
		if int(entry["w"]) != out_w or int(entry["h"]) != out_h:
			_fail("shot %s size %dx%d != %dx%d" % [fname, int(entry["w"]), int(entry["h"]), out_w, out_h])
		if float(entry["std_lum"]) < 0.02:
			_fail("shot %s appears blank (std %.4f)" % [fname, float(entry["std_lum"])])
		if int(entry["bytes"]) < 20000:
			_fail("shot %s suspiciously small (%d bytes)" % [fname, int(entry["bytes"])])
		shot_entries.append(entry)
		print("PROBE_SHOT %dx%d %s %s t=%.2f bytes=%d std=%.4f" % [out_w, out_h, fname, rig_id, float(entry["time_s"]), int(entry["bytes"]), float(entry["std_lum"])])
	var key := "%dx%d" % [out_w, out_h]
	results["shots"][key] = shot_entries


func _cleanup() -> void:
	for c in models_root.get_children():
		c.queue_free()
	for c in stage_root.get_children():
		c.queue_free()


func _write_results() -> void:
	var out_path := shot_dir.path_join("probe_results.json")
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(results, "  "))
		f.close()
	print("PROBE_RESULTS ", out_path)
