extends Node3D

## First-person WW1 heavy-simulation player for the trench mission runtime.
## Uses WW1MovementRules (walk 2.4 / crouch 1.4 / sprint 4.2 + stamina),
## WW1ActionTimeline (ADS, fire, bolt, reload, melee, grenade timings),
## the shared Feel Lab rig (SMLE/G98 GLB, FP arms, grip IK, weapon parts,
## manipulation, FX), FeelAudio bridge over WW1AudioRuntime, ViewMotionRules
## camera motion and WW1TerrainField grounding/capsule collision.

signal shot_fired(muzzle_world: Vector3, aim_dir: Vector3, snapshot: Dictionary)
signal grenade_released(origin: Vector3, aim_dir: Vector3, snapshot: Dictionary)
signal player_damaged(result: Dictionary)
signal player_downed(result: Dictionary)

const TimelineScript = preload("res://game/src/rules/ww1_action_timeline.gd")
const FeelRigScript = preload("res://lookdev/feel_lab/feel_rig.gd")
const FeelAudioScript = preload("res://lookdev/feel_lab/feel_audio.gd")
const Rules = preload("res://game/src/rules/ww1_trench_mission_rules.gd")
const LeanRules = preload("res://game/src/rules/ww1_lean_rules.gd")

const STAND_EYE_HEIGHT := 1.60
const CROUCH_EYE_HEIGHT := 1.15
const LOOK_SENSITIVITY := 0.0022
const MAX_LOOK_PITCH_DEG := 80.0
const LANDING_PITCH_PER_M := 70.0
const LANDING_SPEED_TRIGGER := 0.28
const LANDING_RECOVER_PER_S := 7.5
const JUMP_TAKEOFF_KICK := 0.012
const JUMP_TAKEOFF_PITCH_DEG := -0.55
const FOOTSTEP_STRIDE_WALK := 0.82
const FOOTSTEP_STRIDE_CROUCH := 0.64
const FOOTSTEP_STRIDE_SPRINT := 1.18
const FOOTSTEP_STRIDE_EXHAUSTED := 0.94
const BLOOM_PER_SHOT := 0.55
const BLOOM_MAX := 3.0
const BLOOM_RECOVERY_PER_S := 4.0
const GRENADE_THROW_SPEED := 13.5
const MUZZLE_FLASH_LIFE_S := 0.055
const MUZZLE_FLASH_QUAD_SIZE := Vector2(0.092, 0.072)
const MUZZLE_FLASH_COLOR := Color(1.0, 0.76, 0.36, 0.92)
const VIEWMODEL_METALLIC_SCALE := 0.30
const VIEWMODEL_SPECULAR_SCALE := 0.20
const LADDER_MOUNT_S := 0.35
const LADDER_DISMOUNT_S := 0.40
const LADDER_LOOK_UP_DEG := 8.0
const LADDER_LOOK_DOWN_DEG := -10.0
const LADDER_BODY_OFFSET_M := 0.28
const VAULT_ARC_M := 0.30
const MOVE_SUBSTEP_M := 0.20
const AIR_STEP_MARGIN_M := 0.06
const LANDING_IMPACT_MIN := 2.2
const SUPPORT_RADIUS_M := 0.24
const LEAN_CLEAR_RADIUS_M := 0.14

var field: WW1TerrainField
var side: String = Rules.SIDE_BRITISH
var weapon_id: String = "smle_no1_mk3"
var faction_folder: String = "british"
var profile: Dictionary = {}
var movement: RefCounted
var vitals: RefCounted
var timeline: RefCounted
var rig: RefCounted
var audio_bridge: RefCounted
var camera: Camera3D
var camera_pivot: Node3D
var recoil_pivot: Node3D
var feel_pivot: Node3D
var viewmodel_root: Node3D
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var interaction_check: Callable
var interactive: bool = true
var enabled: bool = true
var debug_invulnerable: bool = false
var spawn_world: Vector3 = Vector3.ZERO
var spawn_yaw_deg: float = 0.0

var reserve_ammo: int = 0
var grenades_left: int = Rules.GRENADE_COUNT
var rounds_before_reload: int = 0
var reload_in_progress: bool = false
var yaw: float = 0.0
var pitch: float = 0.0
var _look_sensitivity: float = LOOK_SENSITIVITY
var _invert_y: bool = false
var _base_fov_deg: float = float(TimelineScript.HIP_FOV_DEG)
var _reduced_motion: bool = false
var crouch_blend: float = 0.0
var crouch_blend_vel: float = 0.0
var lean_amount: float = 0.0
var landing_dip: float = 0.0
var landing_dip_target: float = 0.0
var takeoff_lift: float = 0.0
var takeoff_pitch_deg: float = 0.0
var sprint_fov_nudge: float = 0.0
var exhausted_breath_t: float = 0.0
var exhausted_breath_amount: float = 0.0
var sprint_readiness: float = 1.0
var camera_recoil_pitch_deg: float = 0.0
var camera_recoil_yaw_deg: float = 0.0
var bloom: float = 0.0
var shot_index: int = 0
var footstep_accum: float = 0.0
var footsteps_triggered: int = 0
var shots_fired_total: int = 0
var last_moved_distance: float = 0.0
var last_speed_mps: float = 0.0
var last_snapshot: Dictionary = {}
var last_events: Array = []
var _view_motion_state: Dictionary = {}
var _last_view_frame: Dictionary = {}
var _frame_ctx: Dictionary = {}
var _last_step_dt: float = 0.016
var _look_pixels: Vector2 = Vector2.ZERO
var _edge_fire: bool = false
var _edge_reload: bool = false
var _edge_grenade: bool = false
var _edge_melee: bool = false
var _edge_jump: bool = false
var _crouch_key_down: bool = false
var _prev_jump_down: bool = false
var kit_colliders: RefCounted = null
var vertical_velocity: float = 0.0
var grounded: bool = true
var fall_peak_y: float = 0.0
var last_fall_height: float = 0.0
var last_fall_damage: float = 0.0
var jump_buffer_timer: float = 0.0
var coyote_timer: float = 0.0
var _timeline_aim_input: bool = false
var _traversal_active_prev: bool = false
var _traversal_start: Vector3 = Vector3.ZERO
var _traversal_target: Vector3 = Vector3.ZERO
var _traversal_base: Vector3 = Vector3.ZERO
var _traversal_top: Vector3 = Vector3.ZERO
var _traversal_has_ladder_hint: bool = false
var _traversal_kind: String = ""
var _traversal_start_time: float = 0.0
var _traversal_start_yaw: float = 0.0
var _traversal_start_pitch: float = 0.0
var _traversal_face_yaw: float = 0.0
var _traversal_up: bool = true
var _traversal_ladder_blend: float = 0.0
var _traversal_ladder_phase: float = 0.0
var _audio_ready: bool = false
var _last_ground_y: float = 0.0
var _initialized: bool = false
var _prompt_block_reason: String = ""
var _muzzle_flash_root: Node3D
var _muzzle_flash_quads: Array[MeshInstance3D] = []
var _muzzle_flash_mat: StandardMaterial3D
var _muzzle_light: OmniLight3D
var _muzzle_flash_t: float = 0.0
var _muzzle_flash_tex: ImageTexture


func setup(
	p_field: WW1TerrainField,
	p_side: String,
	p_weapon_id: String,
	p_faction_folder: String,
	p_grip_doc: Dictionary,
	p_audio_host: Node,
	p_spawn_feet: Vector3,
	p_yaw_deg: float,
	p_seed: int
) -> bool:
	field = p_field
	side = p_side
	weapon_id = p_weapon_id
	faction_folder = p_faction_folder
	profile = Rules.weapon_profile(weapon_id)
	rng.seed = p_seed
	spawn_world = p_spawn_feet
	spawn_yaw_deg = p_yaw_deg
	vitals = Rules.PlayerVitals.create(Rules.PLAYER_MAX_HEALTH, Rules.PLAYER_BLEEDOUT_SECONDS)
	reserve_ammo = Rules.weapon_reserve(weapon_id)
	grenades_left = Rules.GRENADE_COUNT
	movement = WW1MovementRules.state_from_options({"stance": "stand", "x": spawn_world.x, "z": spawn_world.z})
	_load_player_settings()
	_build_camera_stack()
	_build_rig(p_grip_doc)
	setup_audio(p_audio_host)
	teleport_spawn()
	_reset_weapon_state(Rules.weapon_capacity(weapon_id))
	_initialized = true
	return true


func _load_player_settings() -> void:
	if is_inside_tree():
		var gs: Node = get_node_or_null("/root/GameState")
		if gs != null and gs.has_method("runtime_settings"):
			apply_settings(gs.call("runtime_settings") as Dictionary)


## Apply persisted player settings (sensitivity, invert-Y, FOV, reduced motion).
## Defaults preserve the exact previous behaviour when settings are unsaved.
func apply_settings(settings: Dictionary) -> void:
	var sens: float = clampf(float(settings.get("mouse_sensitivity", 1.0)), 0.05, 2.0)
	_look_sensitivity = LOOK_SENSITIVITY * sens
	_invert_y = bool(settings.get("invert_y", false))
	_base_fov_deg = clampf(float(settings.get("fov", TimelineScript.HIP_FOV_DEG)), 65.0, 100.0)
	_reduced_motion = bool(settings.get("reduced_motion", false))


func _look_delta(pixels: Vector2) -> Vector2:
	var y_sign: float = 1.0 if _invert_y else -1.0
	return Vector2(pixels.x * _look_sensitivity, pixels.y * y_sign * _look_sensitivity)


func _build_camera_stack() -> void:
	camera_pivot = Node3D.new()
	camera_pivot.name = "CameraPivot"
	camera_pivot.position = Vector3(0.0, STAND_EYE_HEIGHT, 0.0)
	add_child(camera_pivot)
	recoil_pivot = Node3D.new()
	recoil_pivot.name = "RecoilPivot"
	camera_pivot.add_child(recoil_pivot)
	feel_pivot = Node3D.new()
	feel_pivot.name = "FeelPivot"
	recoil_pivot.add_child(feel_pivot)
	camera = Camera3D.new()
	camera.name = "FPCamera"
	camera.near = 0.02
	camera.far = 620.0
	camera.fov = _base_fov_deg
	camera.current = true
	feel_pivot.add_child(camera)
	viewmodel_root = Node3D.new()
	viewmodel_root.name = "Viewmodel"
	camera.add_child(viewmodel_root)


func _build_rig(p_grip_doc: Dictionary) -> void:
	rig = FeelRigScript.new()
	var ok: bool = bool(rig.setup(viewmodel_root, weapon_id, faction_folder, p_grip_doc))
	if not ok:
		push_error("trench player: failed to build FP rig for %s/%s" % [faction_folder, weapon_id])
		return
	_tone_viewmodel_materials(rig.weapon_root)
	_tone_viewmodel_materials(rig.arms_root)
	if rig.fresh_mag_root != null:
		_tone_viewmodel_materials(rig.fresh_mag_root)
	if rig.clip_root != null:
		_tone_viewmodel_materials(rig.clip_root)
	if rig.flash_root != null:
		rig.flash_root.scale = Vector3(0.0001, 0.0001, 0.0001)
	if rig.smoke_root != null:
		rig.smoke_root.scale = Vector3(0.0001, 0.0001, 0.0001)
	if rig.flash_light != null:
		rig.flash_light.visible = false
	_build_muzzle_flash()


func _tone_viewmodel_materials(root: Node) -> void:
	if root == null:
		return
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
						dup.metallic = clampf(dup.metallic, 0.0, VIEWMODEL_METALLIC_SCALE)
					dup.metallic_specular = clampf(dup.metallic_specular, 0.0, VIEWMODEL_SPECULAR_SCALE)
					dup.roughness = maxf(dup.roughness, 0.86)
					dup.rim_enabled = false
					if dup.metallic_texture != null:
						dup.albedo_color = dup.albedo_color.darkened(0.14)
					mi.mesh.surface_set_material(s, dup)
				elif mat is ORMMaterial3D:
					var dup_o: ORMMaterial3D = (mat as ORMMaterial3D).duplicate() as ORMMaterial3D
					dup_o.metallic = clampf(dup_o.metallic, 0.0, VIEWMODEL_METALLIC_SCALE)
					dup_o.metallic_specular = clampf(dup_o.metallic_specular, 0.0, VIEWMODEL_SPECULAR_SCALE)
					dup_o.roughness = maxf(dup_o.roughness, 0.86)
					dup_o.rim_enabled = false
					dup_o.albedo_color = dup_o.albedo_color.darkened(0.14)
					mi.mesh.surface_set_material(s, dup_o)


func _build_star_texture() -> ImageTexture:
	var size: int = 64
	var img: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half: float = float(size - 1) * 0.5
	for y in range(size):
		for x in range(size):
			var px: float = (float(x) - half) / half
			var py: float = (float(y) - half) / half
			var r: float = sqrt(px * px + py * py)
			if r >= 1.0:
				img.set_pixel(x, y, Color(1.0, 0.82, 0.5, 0.0))
				continue
			var ang: float = atan2(py, px)
			var core: float = pow(clampf(1.0 - r / 0.34, 0.0, 1.0), 2.0) * 0.95
			var spikes: float = pow(maxf(0.0, absf(cos(ang * 3.0))), 10.0) * pow(1.0 - r, 1.8) * 0.9
			var sub: float = pow(maxf(0.0, absf(cos(ang * 3.0 + 1.5707963))), 22.0) * pow(1.0 - r, 2.4) * 0.45
			var a: float = clampf(core + spikes + sub, 0.0, 1.0)
			var hot: float = clampf(core * 1.25 + spikes * 0.35, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 0.80 + 0.16 * hot, 0.44 + 0.40 * hot, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _build_muzzle_flash() -> void:
	if rig == null or rig.weapon_root == null:
		return
	_muzzle_flash_root = Node3D.new()
	_muzzle_flash_root.name = "TrenchMuzzleFlash"
	_muzzle_flash_root.position = rig.socket_pos("muzzle") + Vector3(-0.012, 0.008, -0.055)
	_muzzle_flash_root.visible = false
	rig.weapon_root.add_child(_muzzle_flash_root)
	_muzzle_flash_tex = _build_star_texture()
	_muzzle_flash_mat = StandardMaterial3D.new()
	_muzzle_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_muzzle_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_muzzle_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	_muzzle_flash_mat.albedo_texture = _muzzle_flash_tex
	_muzzle_flash_mat.albedo_color = MUZZLE_FLASH_COLOR
	_muzzle_flash_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_muzzle_flash_mat.disable_receive_shadows = true
	_muzzle_flash_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_muzzle_flash_mat.no_depth_test = false
	var quad: QuadMesh = QuadMesh.new()
	quad.size = MUZZLE_FLASH_QUAD_SIZE
	for i in range(3):
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = "FlashQuad_%d" % i
		mi.mesh = quad
		mi.material_override = _muzzle_flash_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.rotation = Vector3(0.0, 0.0, float(i) * PI / 3.0)
		mi.position = Vector3(0.0, 0.0, -0.012 * float(i))
		_muzzle_flash_root.add_child(mi)
		_muzzle_flash_quads.append(mi)
	_muzzle_light = OmniLight3D.new()
	_muzzle_light.name = "TrenchMuzzleLight"
	_muzzle_light.light_color = Color(1.0, 0.72, 0.38)
	_muzzle_light.light_energy = 0.0
	_muzzle_light.omni_range = 1.35
	_muzzle_light.omni_attenuation = 2.0
	_muzzle_light.shadow_enabled = false
	_muzzle_light.position = Vector3(0.0, 0.03, -0.22)
	_muzzle_flash_root.add_child(_muzzle_light)
	_muzzle_flash_mat.albedo_color = Color(MUZZLE_FLASH_COLOR.r, MUZZLE_FLASH_COLOR.g, MUZZLE_FLASH_COLOR.b, 0.0)


func trigger_player_muzzle_flash() -> void:
	_muzzle_flash_t = MUZZLE_FLASH_LIFE_S
	if _muzzle_flash_root == null:
		return
	_muzzle_flash_root.rotation = Vector3(0.0, 0.0, rng.randf_range(0.0, TAU))
	_muzzle_flash_root.scale = Vector3.ONE * rng.randf_range(0.88, 1.12)


func _update_muzzle_flash(delta: float) -> void:
	if _muzzle_flash_root == null:
		return
	if _muzzle_flash_t > 0.0:
		_muzzle_flash_t = maxf(0.0, _muzzle_flash_t - delta)
	var on: bool = _muzzle_flash_t > 0.0
	_muzzle_flash_root.visible = on
	if not on:
		_muzzle_light.light_energy = 0.0
		return
	var k: float = clampf(_muzzle_flash_t / MUZZLE_FLASH_LIFE_S, 0.0, 1.0)
	_muzzle_flash_mat.albedo_color = Color(
		MUZZLE_FLASH_COLOR.r, MUZZLE_FLASH_COLOR.g, MUZZLE_FLASH_COLOR.b,
		MUZZLE_FLASH_COLOR.a * clampf(k * 1.35, 0.0, 1.0)
	)
	_muzzle_light.light_energy = 0.20 * k * k
	_muzzle_flash_root.scale = Vector3.ONE * (0.78 + 0.34 * k)


func setup_audio(p_host: Node) -> void:
	audio_bridge = FeelAudioScript.new()
	_audio_ready = bool(audio_bridge.setup(p_host, camera))
	if not _audio_ready:
		push_warning("trench player: audio unavailable: %s" % str(audio_bridge.init_error))


func teleport_spawn() -> void:
	teleport_to(spawn_world, spawn_yaw_deg)


func teleport_to(feet: Vector3, p_yaw_deg: float) -> void:
	position = feet
	_last_ground_y = feet.y
	vertical_velocity = 0.0
	grounded = true
	fall_peak_y = feet.y
	last_fall_height = 0.0
	last_fall_damage = 0.0
	jump_buffer_timer = 0.0
	coyote_timer = 0.0
	_prev_jump_down = false
	_traversal_kind = ""
	_traversal_ladder_blend = 0.0
	_traversal_ladder_phase = 0.0
	_last_step_dt = 0.016
	yaw = deg_to_rad(p_yaw_deg)
	pitch = 0.0
	if movement != null:
		movement.x = feet.x
		movement.z = feet.z
	if rig != null:
		rig.reset_visual_state()
	_view_motion_state = ViewMotionRules.initial_state()
	_last_view_frame = {"state": _view_motion_state, "position": Vector3.ZERO, "rotation": Vector3.ZERO}
	crouch_blend = 0.0
	lean_amount = 0.0
	landing_dip = 0.0
	landing_dip_target = 0.0
	takeoff_lift = 0.0
	takeoff_pitch_deg = 0.0
	sprint_fov_nudge = 0.0
	exhausted_breath_t = 0.0
	exhausted_breath_amount = 0.0
	sprint_readiness = 1.0
	camera_recoil_pitch_deg = 0.0
	camera_recoil_yaw_deg = 0.0
	bloom = 0.0
	footstep_accum = 0.0
	_timeline_aim_input = false
	_muzzle_flash_t = 0.0
	if _muzzle_flash_root != null:
		_muzzle_flash_root.visible = false
	if _muzzle_light != null:
		_muzzle_light.light_energy = 0.0
	_update_camera_nodes()


func _reset_weapon_state(initial_rounds: int) -> void:
	timeline = TimelineScript.new(weapon_id, initial_rounds)
	if rig != null:
		rig.set_timeline(timeline)
	reload_in_progress = false
	rounds_before_reload = 0
	last_snapshot = timeline.current_state()
	var ctx: Dictionary = {
		"crouch_blend": 0.0, "look_yaw": yaw, "look_pitch": pitch,
		"view_state": _view_motion_state, "active": true,
	}
	_frame_ctx = ctx
	if rig != null:
		rig.apply_snapshot(last_snapshot, 0.0, ctx)
	_update_camera_nodes()


func restore_from_snapshot(data: Dictionary) -> void:
	if typeof(data.get("position", null)) == TYPE_ARRAY:
		var pos_arr: Array = data["position"] as Array
		spawn_world = Vector3(float(pos_arr[0]), float(pos_arr[1]), float(pos_arr[2]))
	else:
		spawn_world = global_position
	spawn_yaw_deg = float(data.get("yaw_deg", 0.0))
	pitch = deg_to_rad(float(data.get("pitch_deg", 0.0)))
	reserve_ammo = int(data.get("reserve_ammo", Rules.weapon_reserve(weapon_id)))
	grenades_left = int(data.get("grenades_left", Rules.GRENADE_COUNT))
	var prof: Dictionary = Rules.weapon_profile(weapon_id)
	var rounds: int = clampi(int(data.get("rounds", int(prof["capacity"]))), 0, int(prof["capacity"]))
	var vitals_value: Variant = Rules.PlayerVitals.from_snapshot((data.get("vitals", {}) as Dictionary))
	if vitals_value is RefCounted:
		vitals = vitals_value as RefCounted
	var movement_value: Variant = WW1MovementRules.state_from_snapshot((data.get("movement", {}) as Dictionary))
	if movement_value is RefCounted:
		movement = movement_value as RefCounted
	var tl: Dictionary = data.get("timeline", {}) as Dictionary
	rounds_before_reload = int(data.get("rounds_before_reload", 0))
	reload_in_progress = bool(data.get("reload_in_progress", false))
	bloom = clampf(float(data.get("bloom", 0.0)), 0.0, BLOOM_MAX)
	shot_index = maxi(0, int(data.get("shot_index", 0)))
	camera_recoil_pitch_deg = float(data.get("camera_recoil_pitch_deg", 0.0))
	camera_recoil_yaw_deg = float(data.get("camera_recoil_yaw_deg", 0.0))
	shots_fired_total = maxi(0, int(data.get("shots_fired", 0)))
	lean_amount = clampf(float(data.get("lean_amount", 0.0)), -1.0, 1.0)
	rng.state = int(data.get("rng_state", rng.state))
	teleport_to(spawn_world, spawn_yaw_deg)
	vertical_velocity = float(data.get("vertical_velocity", 0.0))
	grounded = bool(data.get("grounded", true))
	fall_peak_y = float(data.get("fall_peak_y", spawn_world.y))
	jump_buffer_timer = float(data.get("jump_buffer_timer", 0.0))
	coyote_timer = float(data.get("coyote_timer", 0.0))
	_prev_jump_down = false
	footstep_accum = float(data.get("footstep_accum", 0.0))
	footsteps_triggered = maxi(0, int(data.get("footsteps", 0)))
	pitch = deg_to_rad(float(data.get("pitch_deg", 0.0)))
	_reset_weapon_state(rounds)
	if timeline != null:
		timeline._rounds = rounds
		timeline._bolt_ready = bool(data.get("bolt_ready", true))
		timeline.clock = float(tl.get("clock", 0.0))
		timeline.aim_blend = clampf(float(tl.get("aim_blend", 0.0)), 0.0, 1.0)
		timeline.sprint_blend = clampf(float(tl.get("sprint_blend", 0.0)), 0.0, 1.0)
		timeline.crouched = bool(tl.get("crouched", false))
		timeline._aim_requested = bool(tl.get("aim_requested", timeline.aim_blend >= 0.5))
		timeline._sprint_requested = false
		timeline._pending_reload = false
		timeline._pending_sprint = false
		timeline._pending_fire = false
		timeline._buffered_active = false
		timeline._schedule = []
		timeline._cursor = 0
		timeline._events.clear()
		timeline.state = "ads" if timeline.aim_blend >= 0.999 else "hip"
		timeline.state_t = 0.0
		timeline.state_duration = INF
		_timeline_aim_input = timeline._aim_requested
		last_snapshot = timeline.current_state()
		if rig != null:
			rig.set_timeline(timeline)
			var ctx: Dictionary = {
				"crouch_blend": crouch_blend, "look_yaw": yaw, "look_pitch": pitch,
				"view_state": _view_motion_state, "active": true,
			}
			_frame_ctx = ctx
			rig.apply_snapshot(last_snapshot, 0.0, ctx)
	_update_camera_nodes()


func get_player_snapshot() -> Dictionary:
	var snap: Dictionary = last_snapshot if not last_snapshot.is_empty() else timeline.current_state()
	return {
		"vitals_schema": Rules.VITALS_SNAPSHOT_SCHEMA,
		"vitals": vitals.snapshot(),
		"position": [position.x, position.y, position.z],
		"yaw_deg": rad_to_deg(yaw),
		"pitch_deg": rad_to_deg(pitch),
		"reserve_ammo": reserve_ammo,
		"grenades_left": grenades_left,
		"rounds": int(snap.get("rounds", 0)),
		"bolt_ready": bool(snap.get("bolt_ready", true)),
		"rounds_before_reload": rounds_before_reload,
		"reload_in_progress": reload_in_progress,
		"bloom": bloom,
		"shot_index": shot_index,
		"camera_recoil_pitch_deg": camera_recoil_pitch_deg,
		"camera_recoil_yaw_deg": camera_recoil_yaw_deg,
		"rng_state": rng.state,
		"footstep_accum": footstep_accum,
		"vertical_velocity": vertical_velocity,
		"grounded": grounded,
		"fall_peak_y": fall_peak_y,
		"jump_buffer_timer": jump_buffer_timer,
		"coyote_timer": coyote_timer,
		"movement": movement.snapshot(),
		"timeline": {
			"clock": timeline.clock,
			"aim_blend": timeline.aim_blend,
			"sprint_blend": timeline.sprint_blend,
			"crouched": timeline.crouched,
			"aim_requested": timeline._aim_requested,
		},
		"weapon_id": weapon_id,
		"side": side,
		"shots_fired": shots_fired_total,
		"footsteps": footsteps_triggered,
		"lean_amount": lean_amount,
	}


func aim_direction() -> Vector3:
	var cp: float = cos(pitch)
	return Vector3(-sin(yaw) * cp, sin(pitch), -cos(yaw) * cp).normalized()


static func mouse_look_delta(pixels: Vector2) -> Vector2:
	## Positive mouse-X moves the view right (yaw decreases in Godot); positive
	## mouse-Y looks down (pitch decreases), matching classic non-inverted Y.
	return Vector2(pixels.x * LOOK_SENSITIVITY, -pixels.y * LOOK_SENSITIVITY)


static func apply_look_input(
	yaw_value: float,
	pitch_value: float,
	look: Vector2,
	max_pitch_deg: float = MAX_LOOK_PITCH_DEG
) -> Vector2:
	var next_yaw: float = yaw_value - look.x
	var next_pitch: float = clampf(
		pitch_value + look.y,
		deg_to_rad(-max_pitch_deg),
		deg_to_rad(max_pitch_deg)
	)
	return Vector2(next_yaw, next_pitch)


func set_aim_yaw_pitch(p_yaw_deg: float, p_pitch_deg: float) -> void:
	yaw = deg_to_rad(p_yaw_deg)
	pitch = deg_to_rad(clampf(p_pitch_deg, -MAX_LOOK_PITCH_DEG, MAX_LOOK_PITCH_DEG))


func look_at_world_point(point: Vector3) -> void:
	var eye: Vector3 = camera_pivot.global_position if camera_pivot.is_inside_tree() else position + Vector3(0.0, STAND_EYE_HEIGHT, 0.0)
	var d: Vector3 = point - eye
	if d.length() < 0.001:
		return
	yaw = atan2(-d.x, -d.z)
	pitch = clampf(atan2(d.y, Vector2(d.x, d.z).length()), deg_to_rad(-MAX_LOOK_PITCH_DEG), deg_to_rad(MAX_LOOK_PITCH_DEG))


func eye_world() -> Vector3:
	return position + _eye_local_offset() + lean_world_offset()


func lean_world_offset() -> Vector3:
	## Horizontal world-space eye/weapon shift from the current lean amount.
	if absf(lean_amount) < 1e-5:
		return Vector3.ZERO
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	return right * LeanRules.offset_m(lean_amount)


func is_leaning() -> bool:
	## True while the smoothed lean amount passes the leaning threshold. This is
	## the field the mission AI / opposing garrison should read to treat a
	## horizontally-leaning player as (partially) exposed around cover.
	return LeanRules.is_leaning(lean_amount)


func _eye_height() -> float:
	return lerpf(STAND_EYE_HEIGHT, CROUCH_EYE_HEIGHT, MovementRules.smooth_blend(crouch_blend))


func _eye_local_offset() -> Vector3:
	var eye: float = _eye_height()
	return Vector3(0.0, eye, 0.0)


func _camera_world_xf() -> Transform3D:
	if camera != null and camera.is_inside_tree():
		return camera.global_transform
	if camera == null:
		return Transform3D(Basis.IDENTITY, position)
	var xf: Transform3D = Transform3D.IDENTITY
	var cur: Node = camera
	while cur != null:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return Transform3D(Basis.from_euler(Vector3(0.0, yaw, 0.0)), position) * xf


func muzzle_world() -> Vector3:
	if rig != null:
		return _camera_world_xf() * (rig._last_viewmodel_xf * (rig._last_weapon_xf * rig.socket_pos("muzzle")))
	return eye_world() + aim_direction() * 0.5


func _project_camera_point_ndc(point_camera_local: Vector3) -> Vector2:
	var fov_deg: float = camera.fov if camera != null else float(TimelineScript.HIP_FOV_DEG)
	var aspect: float = 16.0 / 9.0
	if is_inside_tree() and get_viewport() != null:
		var vp: Vector2 = get_viewport().get_visible_rect().size
		if vp.y > 0.0:
			aspect = vp.x / vp.y
	var depth: float = maxf(-point_camera_local.z, 0.0001)
	var half_h: float = tan(deg_to_rad(fov_deg) * 0.5)
	var half_w: float = half_h * maxf(aspect, 0.1)
	return Vector2(point_camera_local.x / (depth * half_w), point_camera_local.y / (depth * half_h))


func measure_sight_alignment() -> Dictionary:
	if rig == null:
		return {}
	var rear: Vector3 = rig.camera_local_point(rig.calibrated_sight_rear())
	var front: Vector3 = rig.camera_local_point(rig.calibrated_sight_front())
	var ndc_rear: Vector2 = _project_camera_point_ndc(rear)
	var ndc_front: Vector2 = _project_camera_point_ndc(front)
	var max_pct: float = maxf(
		maxf(absf(ndc_rear.x), absf(ndc_rear.y)),
		maxf(absf(ndc_front.x), absf(ndc_front.y))
	) * 50.0
	var live_err: float = maxf(
		maxf(absf(rear.x), absf(rear.y)),
		maxf(absf(front.x), absf(front.y))
	)
	return {
		"aim_blend": clampf(float(last_snapshot.get("aim_blend", 0.0)), 0.0, 1.0),
		"rear_camera_local": rear,
		"front_camera_local": front,
		"live_align_error_m": snappedf(live_err, 0.000001),
		"max_offset_pct_viewport": snappedf(max_pct, 0.0001),
		"eye_relief_m": snappedf(-rear.z, 0.0001),
		"sight_calibrated": bool(rig.sight_calibrated),
		"fov_deg": snappedf(camera.fov if camera != null else float(TimelineScript.HIP_FOV_DEG), 0.01),
	}


func measure_hip_alignment() -> Dictionary:
	if rig == null:
		return {}
	var h: Dictionary = rig.measure_hip_alignment()
	var out: Dictionary = h.duplicate(true)
	out["weapon_state"] = str(last_snapshot.get("state", "hip"))
	out["aim_blend"] = snappedf(float(last_snapshot.get("aim_blend", 0.0)), 0.0001)
	return out


func _update_camera_nodes() -> void:
	if camera_pivot == null:
		return
	camera_pivot.position = _eye_local_offset()
	camera_pivot.rotation = Vector3(pitch, yaw, deg_to_rad(LeanRules.roll_deg(lean_amount)))
	recoil_pivot.rotation = Vector3(deg_to_rad(camera_recoil_pitch_deg), deg_to_rad(camera_recoil_yaw_deg), 0.0)
	recoil_pivot.position = Vector3(LeanRules.offset_m(lean_amount), 0.0, 0.0)
	var vm_pos: Vector3 = Vector3.ZERO
	var vm_rot: Vector3 = Vector3.ZERO
	if not _last_view_frame.is_empty():
		vm_pos = _last_view_frame.get("position", Vector3.ZERO) as Vector3
		vm_rot = _last_view_frame.get("rotation", Vector3.ZERO) as Vector3
	# Exhaustion breath adds a subtle readable weight cue (presentation only).
	var breath: float = exhausted_breath_amount
	var breath_pitch: float = sin(exhausted_breath_t * 2.4) * deg_to_rad(0.18 * breath)
	var breath_roll: float = sin(exhausted_breath_t * 1.2 + 0.4) * deg_to_rad(0.10 * breath)
	var breath_y: float = sin(exhausted_breath_t * 2.4) * (0.0015 * breath)
	feel_pivot.position = vm_pos + Vector3(0.0, landing_dip + takeoff_lift + breath_y, 0.0)
	feel_pivot.rotation = vm_rot + Vector3(
		deg_to_rad(landing_dip * LANDING_PITCH_PER_M + takeoff_pitch_deg) + breath_pitch,
		0.0,
		breath_roll
	)
	var fov: float = float(TimelineScript.HIP_FOV_DEG)
	if not last_snapshot.is_empty():
		fov = float(last_snapshot.get("fov_deg", TimelineScript.HIP_FOV_DEG))
	# Scale hip/ADS FOV proportionally from the persisted FOV setting; the
	# sprint/readiness nudge is a motion cue suppressed under reduced motion.
	var fov_scale: float = _base_fov_deg / maxf(1.0, float(TimelineScript.HIP_FOV_DEG))
	var nudge: float = 0.0 if _reduced_motion else sprint_fov_nudge
	fov = clampf(fov * fov_scale + nudge, 35.0, 100.0)
	var fov_dt: float = _last_step_dt if _last_step_dt > 0.0 else 0.016
	camera.fov = lerpf(camera.fov, fov, clampf(1.0 - exp(-10.0 * fov_dt), 0.0, 1.0))


func _unhandled_input(event: InputEvent) -> void:
	if not interactive or not enabled:
		return
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_look_pixels += (event as InputEventMouseMotion).relative
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if DisplayServer.get_name() != "headless" and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				get_viewport().set_input_as_handled()
				return
			_edge_fire = true
		return
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		var key: int = key_event.physical_keycode
		if key == KEY_C or key == KEY_CTRL:
			_crouch_key_down = key_event.pressed
			return
		if key_event.pressed and not key_event.echo:
			if key == KEY_R:
				_edge_reload = true
			elif key == KEY_G:
				_edge_grenade = true
			elif key == KEY_V:
				_edge_melee = true
			elif key == KEY_SPACE:
				_edge_jump = true


func _hardware_input() -> Dictionary:
	var move := Vector2(
		Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
		Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
	)
	if move.length() > 1.0:
		move = move.normalized()
	var look := _look_delta(_look_pixels)
	_look_pixels = Vector2.ZERO
	var crouch_held: bool = (
		_crouch_key_down
		or Input.is_key_pressed(KEY_C)
		or Input.is_key_pressed(KEY_CTRL)
		or Input.is_action_pressed("crouch")
	)
	var out := {
		"move": move,
		"look": look,
		"sprint": Input.is_action_pressed("sprint"),
		"ads": Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT),
		"fire": _edge_fire,
		"reload": _edge_reload,
		"grenade": _edge_grenade,
		"melee": _edge_melee,
		"crouch_held": crouch_held,
		"jump": _edge_jump,
		"lean_left": Input.is_action_pressed("lean_left"),
		"lean_right": Input.is_action_pressed("lean_right"),
	}
	_edge_fire = false
	_edge_reload = false
	_edge_grenade = false
	_edge_melee = false
	_edge_jump = false
	return out


func _normalize_input(virt: Dictionary) -> Dictionary:
	if virt.is_empty() and interactive:
		return _hardware_input()
	return {
		"move": virt.get("move", Vector2.ZERO) as Vector2,
		"look": virt.get("look", Vector2.ZERO) as Vector2,
		"sprint": bool(virt.get("sprint", false)),
		"ads": bool(virt.get("ads", false)),
		"fire": bool(virt.get("fire", false)),
		"reload": bool(virt.get("reload", false)),
		"grenade": bool(virt.get("grenade", false)),
		"melee": bool(virt.get("melee", false)),
		"crouch_held": bool(virt.get("crouch_held", virt.get("crouch_toggle", false))),
		"jump": bool(virt.get("jump", false)),
		"lean_left": bool(virt.get("lean_left", false)),
		"lean_right": bool(virt.get("lean_right", false)),
	}


func is_alive() -> bool:
	return vitals != null and not bool(vitals.downed) and not bool(vitals.dead)


func take_damage(amount: float, attacker_side: String) -> Dictionary:
	if debug_invulnerable:
		return {"applied": false, "reason": "invulnerable", "downed": false, "health": vitals.health}
	var result: Dictionary = vitals.apply_damage(amount, attacker_side, side)
	if not bool(result.get("applied", false)):
		return result
	camera_recoil_pitch_deg += 2.2
	camera_recoil_yaw_deg += rng.randf_range(-1.4, 1.4)
	bloom = minf(BLOOM_MAX, bloom + 0.35)
	if _audio_ready and audio_bridge != null:
		audio_bridge.runtime.play_event("impact.mud", {"gain_db": -3.0, "seed": rng.randi() & 0x7FFFFFFF})
	player_damaged.emit(result)
	if bool(result.get("newly_downed", false)):
		enabled = false
		player_downed.emit(result)
	return result


func request_traversal(kind: String, params: Dictionary, target_feet: Vector3) -> Dictionary:
	if movement == null:
		return {"ok": false, "reason": "no_movement"}
	if not is_alive():
		return {"ok": false, "reason": "downed"}
	if not grounded:
		return {"ok": false, "reason": "airborne"}
	if movement.traversal != null:
		return {"ok": false, "reason": "busy"}
	var res: Dictionary = movement.request_traversal(kind, params)
	if not bool(res.get("ok", false)):
		return res
	if timeline != null:
		timeline.request_ads(false)
		timeline.request_sprint(false)
		timeline._aim_requested = false
	_timeline_aim_input = false
	_traversal_active_prev = true
	_traversal_start = position
	_traversal_kind = kind
	_traversal_start_time = float(movement.time)
	_traversal_start_yaw = yaw
	_traversal_start_pitch = pitch
	_traversal_up = target_feet.y >= position.y - 0.05
	var resolved_target: Vector3 = target_feet
	var support_top: float = _support_at(
		target_feet.x,
		target_feet.z,
		target_feet.y + WW1MovementRules.STEP_HEIGHT_M,
		true
	)
	if support_top > resolved_target.y and support_top <= resolved_target.y + WW1MovementRules.STEP_HEIGHT_M + 0.05:
		resolved_target.y = support_top
	_traversal_target = resolved_target
	_traversal_has_ladder_hint = false
	var base_hint: Variant = params.get("ladder_base", null)
	var top_hint: Variant = params.get("ladder_top", null)
	if typeof(base_hint) == TYPE_ARRAY and typeof(top_hint) == TYPE_ARRAY:
		var ba: Array = base_hint as Array
		var ta: Array = top_hint as Array
		if ba.size() >= 3 and ta.size() >= 3:
			_traversal_base = Vector3(float(ba[0]), float(ba[1]), float(ba[2]))
			_traversal_top = Vector3(float(ta[0]), float(ta[1]), float(ta[2]))
			_traversal_has_ladder_hint = kind == "ladder"
	var face_x: float = 0.0
	var face_z: float = 0.0
	if kind == "ladder" and _traversal_has_ladder_hint:
		var lean: Vector2 = Vector2(
			_traversal_top.x - _traversal_base.x,
			_traversal_top.z - _traversal_base.z
		)
		if lean.length() > 0.05:
			lean = lean.normalized()
			# Climbing up faces the outward-leaning ladder; descending faces
			# back into the trench/ladder so the camera looks down the rungs.
			var facing: Vector2 = lean if _traversal_up else -lean
			face_x = facing.x
			face_z = facing.y
	if absf(face_x) + absf(face_z) < 0.01:
		var flat: Vector2 = Vector2(target_feet.x - position.x, target_feet.z - position.z)
		if kind == "ladder" and not _traversal_up:
			flat = -flat
		if flat.length() > 0.01:
			flat = flat.normalized()
			face_x = flat.x
			face_z = flat.y
	if absf(face_x) + absf(face_z) < 0.01:
		face_x = -sin(yaw)
		face_z = -cos(yaw)
	_traversal_face_yaw = atan2(-face_x, -face_z)
	_traversal_ladder_blend = 0.0
	_traversal_ladder_phase = 0.0
	vertical_velocity = 0.0
	jump_buffer_timer = 0.0
	coyote_timer = 0.0
	grounded = true
	return res


func refresh_prompt_block(reason: String) -> void:
	_prompt_block_reason = reason


func step(dt: float, virt_input: Dictionary = {}) -> Dictionary:
	var delta: float = clampf(dt, 0.0, 0.1)
	if delta > 0.0:
		_last_step_dt = delta
	if not _initialized:
		return last_snapshot
	if not enabled or not is_alive():
		_update_camera_nodes()
		return last_snapshot
	var input: Dictionary = _normalize_input(virt_input)
	var move: Vector2 = input["move"] as Vector2
	var look: Vector2 = input["look"] as Vector2
	var in_traversal: bool = movement.traversal != null
	if not in_traversal:
		var angles: Vector2 = apply_look_input(yaw, pitch, look)
		yaw = angles.x
		pitch = angles.y
	var jump_down: bool = bool(input["jump"])
	var jump_pressed: bool = jump_down and not _prev_jump_down
	_prev_jump_down = jump_down
	jump_buffer_timer = maxf(0.0, jump_buffer_timer - delta)
	coyote_timer = maxf(0.0, coyote_timer - delta)
	if jump_pressed:
		jump_buffer_timer = WW1MovementRules.JUMP_BUFFER_S
	if grounded:
		coyote_timer = WW1MovementRules.JUMP_COYOTE_S

	var aiming: bool = false
	if not in_traversal:
		var crouch_held: bool = bool(input["crouch_held"])
		var want_crouch: bool = crouch_held
		var is_crouched: bool = str(movement.stance) == "crouch"
		if want_crouch and not is_crouched:
			var cr: Dictionary = movement.request_crouch(true)
			if bool(cr.get("ok", false)):
				timeline.set_crouched(true)
		elif not want_crouch and is_crouched and _stand_clearance_available():
			var cr2: Dictionary = movement.request_crouch(false)
			if bool(cr2.get("ok", false)):
				timeline.set_crouched(false)

		aiming = bool(input["ads"])
		if aiming:
			movement.request_aim(true)
		else:
			movement.request_aim(false)
		if aiming != _timeline_aim_input:
			timeline.request_ads(aiming)
			_timeline_aim_input = aiming

		var wants_sprint: bool = (
			bool(input["sprint"]) and not aiming
			and move.y > 0.35 and move.length() > 0.1
			and str(movement.stance) == "stand"
		)
		if wants_sprint:
			if not bool(movement.sprinting):
				var ts: Dictionary = timeline.request_sprint(true)
				if bool(ts.get("accepted", false)):
					var ms: Dictionary = movement.request_sprint(true)
					if not bool(ms.get("ok", false)):
						timeline.request_sprint(false)
			elif str(timeline.current_state().get("state", "")) not in ["sprint", "sprint_enter"]:
				var ts2: Dictionary = timeline.request_sprint(true)
				if not bool(ts2.get("accepted", false)):
					movement.request_sprint(false)
		else:
			if bool(movement.sprinting):
				movement.request_sprint(false)
			var t_state: String = str(timeline.current_state().get("state", ""))
			if t_state == "sprint" or t_state == "sprint_enter":
				timeline.request_sprint(false)

		_try_jump(in_traversal)

		if bool(input["reload"]):
			_try_reload()
		if bool(input["grenade"]) and grenades_left > 0:
			var gr: Dictionary = timeline.request_grenade()
			if bool(gr.get("accepted", false)):
				grenades_left -= 1
		if bool(input["melee"]):
			timeline.request_bayonet()
		if bool(input["fire"]):
			var fr: Dictionary = timeline.request_fire()
			if not bool(fr.get("accepted", false)) and str(fr.get("reason", "")) == "needs_bolt_cycle":
				timeline.request_bolt_cycle()
	else:
		aiming = false
		if bool(movement.sprinting):
			movement.request_sprint(false)

	# Re-check traversal state: _try_jump never starts a traversal.
	in_traversal = movement.traversal != null
	var forward: Vector3 = Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right: Vector3 = Vector3(cos(yaw), 0.0, -sin(yaw))
	var world_dir: Vector3 = right * move.x + forward * move.y
	var mv_res: Variant = movement.step(delta, world_dir.x, world_dir.z)
	var dx: float = 0.0
	var dz: float = 0.0
	var traversal_completed: String = ""
	var sprint_exhausted: bool = false
	if mv_res is Dictionary and not (mv_res as Dictionary).has("error"):
		var mr: Dictionary = mv_res as Dictionary
		dx = float(mr.get("dx", 0.0))
		dz = float(mr.get("dz", 0.0))
		traversal_completed = str(mr.get("traversal_completed", ""))
		sprint_exhausted = bool(mr.get("sprint_exhausted", false))
	var before_x: float = position.x
	var before_z: float = position.z
	if in_traversal or traversal_completed != "":
		var dur: float = 1.0
		if movement.traversal != null:
			dur = float((movement.traversal as Dictionary)["plan"]["duration"])
		else:
			dur = maxf(0.1, float(movement.time) - _traversal_start_time)
		var t: float = clampf((float(movement.time) - _traversal_start_time) / maxf(0.01, dur), 0.0, 1.0)
		var tr_sample: Dictionary = _sample_traversal(t, dur)
		position = tr_sample["position"] as Vector3
		yaw = float(tr_sample["yaw"])
		pitch = float(tr_sample["pitch"])
		_traversal_ladder_blend = float(tr_sample["ladder_blend"])
		_traversal_ladder_phase = float(tr_sample["ladder_phase"])
		vertical_velocity = 0.0
		grounded = true
		if traversal_completed != "" or movement.traversal == null:
			position = _traversal_target
			_traversal_kind = ""
			_traversal_ladder_blend = 0.0
		fall_peak_y = position.y
		movement.x = position.x
		movement.z = position.z
		_last_ground_y = position.y
	else:
		var total_dist: float = sqrt(dx * dx + dz * dz)
		var substeps: int = maxi(1, int(ceil(total_dist / MOVE_SUBSTEP_M)))
		if total_dist > 0.0:
			var sub_dx: float = dx / float(substeps)
			var sub_dz: float = dz / float(substeps)
			for _i in range(substeps):
				var moved: Vector2 = _resolve_horizontal_move(
					position.x, position.z, position.x + sub_dx, position.z + sub_dz, position.y
				)
				if moved.x == position.x and moved.y == position.z and substeps > 1:
					break
				position.x = moved.x
				position.z = moved.y
		movement.x = position.x
		movement.z = position.z
		var landed_impact: float = 0.0
		var landed_fall_height: float = 0.0
		if grounded:
			var support: float = _support_at(position.x, position.z, position.y, true)
			var steep_drop: bool = (
				field.slope_deg(position.x, position.z) > WW1TerrainField.MAX_FLOOR_ANGLE_DEG + 0.05
				and support < position.y - 0.02
			)
			if support < position.y - WW1MovementRules.STEP_HEIGHT_M or steep_drop:
				grounded = false
				vertical_velocity = 0.0
				fall_peak_y = position.y
			else:
				position.y = support
				vertical_velocity = 0.0
				fall_peak_y = position.y
				_slide_on_steep_slope(delta)
		else:
			fall_peak_y = maxf(fall_peak_y, position.y)
			vertical_velocity -= WW1MovementRules.JUMP_GRAVITY_MPS2 * delta
			var next_y: float = position.y + vertical_velocity * delta
			var support_air: float = _support_at(
				position.x, position.z, maxf(position.y, next_y) + AIR_STEP_MARGIN_M, false
			)
			if vertical_velocity <= 0.0 and next_y <= support_air:
				var on_terrain_wall: bool = (
					field.slope_deg(position.x, position.z) > WW1TerrainField.MAX_FLOOR_ANGLE_DEG + 0.05
					and support_air <= field.ground_height(position.x, position.z) + 0.05
				)
				if on_terrain_wall:
					# Trench wall faces are not landable: slide down the wall while
					# falling so the eventual landing measures the full drop.
					position.y = support_air
					_drift_downhill_air(delta)
					fall_peak_y = maxf(fall_peak_y, position.y)
				else:
					landed_impact = absf(vertical_velocity)
					landed_fall_height = maxf(0.0, fall_peak_y - support_air)
					position.y = support_air
					vertical_velocity = 0.0
					grounded = true
					fall_peak_y = position.y
			else:
				position.y = next_y
		if grounded:
			_try_jump(false)
		_last_ground_y = position.y
		if landed_fall_height > 0.0:
			_apply_fall_impact(landed_fall_height)
		if landed_impact > LANDING_IMPACT_MIN:
			# Smooth landing: blend toward an impact-scaled dip target (no snap).
			var impact_dip: float = MovementRules.landing_dip_impulse(landed_impact)
			landing_dip_target = minf(landing_dip_target, impact_dip)
			landing_dip = lerpf(landing_dip, impact_dip, 0.65)
			takeoff_lift = 0.0
			takeoff_pitch_deg = 0.0
			if rig != null:
				rig.trigger_landing(landed_impact)
			if _audio_ready and audio_bridge != null and audio_bridge.has_method("dispatch_landing"):
				audio_bridge.dispatch_landing(landed_impact, weapon_id, position, float(timeline.clock))
	if sprint_exhausted:
		timeline.request_sprint(false)

	# Automatic bolt cycling after each shot / empty bolt so the next shot is
	# gated by the pure 0.72 s bolt-cycle action.
	var pre_state: String = str(timeline.current_state().get("state", ""))
	var pre_rounds: int = int(timeline.current_state().get("rounds", 0))
	if (pre_state == "hip" or pre_state == "ads") and not bool(timeline.current_state().get("bolt_ready", true)) and pre_rounds > 0:
		timeline.request_bolt_cycle()

	var snap: Dictionary = timeline.step(delta, {})
	var new_events: Array = timeline.drain_events()
	last_events = new_events
	_process_timeline_events(new_events, snap)

	if delta > 0.0:
		var target_blend: float = 1.0 if str(movement.stance) == "crouch" else 0.0
		var crouch_spring := ViewMotionRules.step_spring(
			crouch_blend, crouch_blend_vel, target_blend,
			ViewMotionRules.CROUCH_SPRING_STIFFNESS,
			ViewMotionRules.CROUCH_SPRING_DAMPING,
			delta
		)
		crouch_blend = crouch_spring.x
		crouch_blend_vel = crouch_spring.y
		# Smooth landing recovery (exponential) to avoid janky linear snap-back.
		landing_dip_target = lerpf(landing_dip_target, 0.0, 1.0 - exp(-LANDING_RECOVER_PER_S * delta))
		landing_dip = lerpf(landing_dip, landing_dip_target, 1.0 - exp(-LANDING_RECOVER_PER_S * delta))
		if absf(landing_dip) < 0.0005:
			landing_dip = 0.0
			landing_dip_target = 0.0
		# Takeoff cue decays smoothly.
		takeoff_lift = lerpf(takeoff_lift, 0.0, 1.0 - exp(-9.0 * delta))
		takeoff_pitch_deg = lerpf(takeoff_pitch_deg, 0.0, 1.0 - exp(-10.0 * delta))
		if absf(takeoff_lift) < 0.0002:
			takeoff_lift = 0.0
		if absf(takeoff_pitch_deg) < 0.01:
			takeoff_pitch_deg = 0.0
		bloom = maxf(0.0, bloom - BLOOM_RECOVERY_PER_S * delta)

	var rec: Dictionary = CombatBallistics.recover_recoil(camera_recoil_pitch_deg, camera_recoil_yaw_deg, float(profile.get("recoil_recovery", 8.5)), delta)
	camera_recoil_pitch_deg = float(rec["pitch"])
	camera_recoil_yaw_deg = float(rec["yaw"])

	var fwd_speed: float = world_dir.normalized().dot(forward) * minf(world_dir.length(), 1.0) * float(movement.current_speed())
	var strafe_speed: float = world_dir.normalized().dot(right) * minf(world_dir.length(), 1.0) * float(movement.current_speed())
	if in_traversal or traversal_completed != "":
		fwd_speed = 0.0
		strafe_speed = 0.0
	var local_vel := Vector2(strafe_speed, fwd_speed)
	var speed: float = local_vel.length()
	var moved_dist: float = 0.0
	if not in_traversal and traversal_completed == "":
		moved_dist = Vector2(position.x - before_x, position.z - before_z).length()
	# If collision blocked movement, clear footstep distance so we do not play
	# footsteps against walls or in mid-air.
	var actual_dist: float = minf(moved_dist, speed * delta) if delta > 0.0 else 0.0
	if not grounded:
		actual_dist = 0.0
	last_moved_distance = actual_dist
	last_speed_mps = speed

	# Presentation-only exertion/readiness cues (no rule/balance changes).
	var stamina_val: float = float(movement.stamina) if movement != null else 180.0
	var stamina_max: float = float(movement.max_stamina) if movement != null and "max_stamina" in movement else 180.0
	var stamina_ratio: float = clampf(stamina_val / maxf(stamina_max, 1.0), 0.0, 1.0)
	var cooldown: float = float(movement.sprint_cooldown) if movement != null else 0.0
	var exhausted: bool = sprint_exhausted or cooldown > 0.0 or stamina_ratio <= 0.08
	var sprinting_now: bool = bool(movement.sprinting) if movement != null else false
	var target_breath: float = 0.0
	if exhausted:
		target_breath = 1.0
	elif sprinting_now:
		target_breath = clampf(0.25 + (1.0 - stamina_ratio) * 0.55, 0.2, 0.75)
	elif stamina_ratio < 0.45:
		target_breath = clampf((0.45 - stamina_ratio) / 0.45 * 0.35, 0.0, 0.35)
	exhausted_breath_amount = lerpf(exhausted_breath_amount, target_breath, 1.0 - exp(-3.5 * delta))
	exhausted_breath_t += delta * lerpf(0.9, 1.35, exhausted_breath_amount)
	# Sprint/readiness FOV and weapon inertia cues.
	var sprint_blend_now: float = float(snap.get("sprint_blend", 0.0))
	var aim_blend_now: float = float(snap.get("aim_blend", 0.0))
	var target_fov_nudge: float = 0.0
	if sprinting_now and speed > 0.5:
		target_fov_nudge = lerpf(1.2, 2.8, clampf(speed / 4.2, 0.0, 1.0))
	elif exhausted and speed > 0.2:
		target_fov_nudge = -0.6
	sprint_fov_nudge = lerpf(sprint_fov_nudge, target_fov_nudge, 1.0 - exp(-4.0 * delta))
	var readiness_target: float = 1.0 - clampf(sprint_blend_now * 0.85 + (1.0 if sprinting_now else 0.0) * 0.1, 0.0, 1.0)
	if exhausted:
		readiness_target = minf(readiness_target, 0.82)
	# ADS transition feel: slight settle when aiming in/out.
	readiness_target *= lerpf(1.0, 0.96, clampf(absf(aim_blend_now - 0.5) * 0.15, 0.0, 0.08))
	sprint_readiness = lerpf(sprint_readiness, readiness_target, 1.0 - exp(-6.0 * delta))
	# Horizontal Q/E lean: a continuous -1..1 shoulder shift from the rebindable
	# lean_left/lean_right actions, smoothed and clamped so the offset eye/
	# muzzle never clips solid cover. Held off during ladder traversal/reload
	# where a sideways shift would read broken, and independent of the removed
	# vertical peek (it never raises the eye).
	var lean_want: float = LeanRules.lean_target(
		bool(input.get("lean_left", false)),
		bool(input.get("lean_right", false))
	)
	if in_traversal or reload_in_progress:
		lean_want = 0.0
	lean_amount = LeanRules.blend(lean_amount, lean_want, delta)
	lean_amount = _clamp_lean_to_clearance(lean_amount)
	var sample: Dictionary = {
		"active": enabled,
		"grounded": grounded,
		"velocity_local": local_vel,
		"distance": actual_dist,
		"yaw": yaw,
		"crouch_blend": crouch_blend,
		"aim_blend": float(snap.get("aim_blend", 0.0)),
		"sprinting": bool(movement.sprinting),
	}
	var vm_frame: Dictionary = ViewMotionRules.step(_view_motion_state, delta, sample)
	_view_motion_state = vm_frame["state"] as Dictionary
	var feel_frame: Dictionary = vm_frame.duplicate(true)
	# Presentation-only: exhaustion / sprint-readiness adds readable weight and weapon sway.
	var sway_scale: float = 1.0 + exhausted_breath_amount * 0.35 + (1.0 - sprint_readiness) * 0.20
	if absf(sway_scale - 1.0) > 0.001:
		var fp: Vector3 = feel_frame.get("position", Vector3.ZERO) as Vector3
		var fr: Vector3 = feel_frame.get("rotation", Vector3.ZERO) as Vector3
		feel_frame["position"] = Vector3(fp.x * sway_scale, fp.y * (1.0 + exhausted_breath_amount * 0.20), fp.z)
		feel_frame["rotation"] = Vector3(fr.x * sway_scale, fr.y * sway_scale, fr.z * (1.0 + exhausted_breath_amount * 0.25))
	# Subtle ADS settle cue: tiny dip when aim blend is mid-transition (no gameplay effect).
	var aim_blend_now2: float = float(snap.get("aim_blend", 0.0))
	var ads_settle: float = (1.0 - absf(aim_blend_now2 * 2.0 - 1.0)) * 0.0012
	if ads_settle > 0.0:
		var fp2: Vector3 = feel_frame.get("position", Vector3.ZERO) as Vector3
		feel_frame["position"] = fp2 + Vector3(0.0, -ads_settle, 0.0)
	_last_view_frame = feel_frame
	var ctx: Dictionary = {
		"crouch_blend": crouch_blend,
		"look_yaw": yaw,
		"look_pitch": pitch,
		"view_state": _view_motion_state,
		"active": enabled,
		"grounded": grounded,
		"vertical_velocity": vertical_velocity,
		"traversal_kind": _traversal_kind,
		"ladder_blend": _traversal_ladder_blend,
		"ladder_phase": _traversal_ladder_phase,
	}
	_frame_ctx = ctx
	if rig != null:
		rig.apply_snapshot(snap, delta, ctx)
		if not new_events.is_empty():
			rig.handle_events(new_events, snap)
	_update_muzzle_flash(delta)
	if _audio_ready and audio_bridge != null:
		audio_bridge.update_listener()
		audio_bridge.sync_clock(float(timeline.clock))
	if actual_dist > 0.0 and delta > 0.0 and speed > 0.15 and grounded:
		var stride: float = FOOTSTEP_STRIDE_WALK
		var exhausted_stride: bool = exhausted_breath_amount > 0.55 and not sprinting_now and crouch_blend <= 0.5
		if crouch_blend > 0.5:
			stride = FOOTSTEP_STRIDE_CROUCH
		elif speed > 3.2:
			stride = FOOTSTEP_STRIDE_SPRINT
		elif exhausted_stride:
			stride = FOOTSTEP_STRIDE_EXHAUSTED
		# Slightly shorten stride as exhaustion rises for a heavier, labored cadence.
		if exhausted_breath_amount > 0.2 and crouch_blend <= 0.5 and speed <= 3.2:
			stride = lerpf(stride, FOOTSTEP_STRIDE_EXHAUSTED, clampf((exhausted_breath_amount - 0.2) / 0.8, 0.0, 0.45))
		footstep_accum += actual_dist
		while footstep_accum >= stride:
			footstep_accum -= stride
			footsteps_triggered += 1
			if _audio_ready and audio_bridge != null and audio_bridge.has_method("dispatch_footstep"):
				var surface: String = _surface_at(position.x, position.z)
				# Pass effective speed so bridge volume scaling reflects sprint/crouch/exhaustion.
				var audio_speed: float = speed
				if crouch_blend > 0.5:
					audio_speed = minf(audio_speed, 1.4)
				elif exhausted_breath_amount > 0.55 and not sprinting_now:
					audio_speed = maxf(1.6, audio_speed - 0.35)
				elif sprinting_now:
					audio_speed = maxf(audio_speed, 3.8)
				audio_bridge.dispatch_footstep(surface, position, weapon_id, float(timeline.clock), audio_speed)
	last_snapshot = snap
	_update_camera_nodes()
	return snap


func _surface_at(x: float, z: float) -> String:
	if field != null and field.ground_source(x, z) == "strip":
		return "duckboard"
	var fl: Dictionary = field.floor_info(x, z) if field != null else {}
	if float(fl.get("angle_deg", 0.0)) > 12.0:
		return "rubble"
	return "mud"


func _try_reload() -> void:
	if reload_in_progress:
		return
	if reserve_ammo <= 0:
		refresh_prompt_block("NO RESERVE AMMUNITION")
		return
	var snap: Dictionary = timeline.current_state()
	var cap: int = int(snap.get("magazine_capacity", int(profile["capacity"])))
	if int(snap.get("rounds", 0)) >= cap:
		return
	var res: Dictionary = timeline.request_reload()
	if bool(res.get("accepted", false)):
		rounds_before_reload = int(snap.get("rounds", 0))
		reload_in_progress = true


func _process_timeline_events(events: Array, snap: Dictionary) -> void:
	var muzzle_world_pos: Vector3 = muzzle_world()
	var dir: Vector3 = aim_direction()
	for item in events:
		var ev: Dictionary = item as Dictionary
		var name: String = str(ev.get("event", ""))
		if _audio_ready and audio_bridge != null:
			audio_bridge.dispatch_timeline_event(ev, weapon_id, muzzle_world_pos, float(ev.get("t", timeline.clock)))
		match name:
			"shot_fired":
				shots_fired_total += 1
				bloom = minf(BLOOM_MAX, bloom + BLOOM_PER_SHOT)
				trigger_player_muzzle_flash()
				var imp: Dictionary = CombatBallistics.recoil_impulse(
					float(profile["recoil_vertical"]),
					float(profile["recoil_horizontal"]),
					0.08,
					shot_index,
					float(snap.get("aim_blend", 0.0)),
					rng.randf_range(-1.0, 1.0),
					0.0
				)
				camera_recoil_pitch_deg += float(imp["vertical"])
				camera_recoil_yaw_deg += float(imp["horizontal"])
				shot_index += 1
				shot_fired.emit(muzzle_world(), dir, snap)
			"reload_ready":
				if reload_in_progress:
					var cap: int = int(profile["capacity"])
					var plan: Dictionary = Rules.reload_reserve_plan(reserve_ammo, rounds_before_reload, cap)
					reserve_ammo = int(plan["reserve_after"])
					timeline._rounds = int(plan["rounds_after"])
					rounds_before_reload = 0
					reload_in_progress = false
			"reload_cancelled":
				rounds_before_reload = 0
				reload_in_progress = false
			"grenade_release":
				grenade_released.emit(eye_world() + dir * 0.35 + Vector3(0.0, 0.05, 0.0), dir, snap)
			"dry_click":
				refresh_prompt_block("EMPTY - PRESS R TO RELOAD" if reserve_ammo > 0 else "OUT OF AMMUNITION")


func _try_jump(in_traversal: bool) -> bool:
	if in_traversal or movement == null or movement.traversal != null:
		return false
	if jump_buffer_timer <= 0.0:
		return false
	if not grounded and coyote_timer <= 0.0:
		return false
	if vertical_velocity > 0.05:
		return false
	var res: Dictionary = movement.request_jump()
	if not bool(res.get("ok", false)):
		return false
	vertical_velocity = WW1MovementRules.JUMP_VELOCITY_MPS
	grounded = false
	jump_buffer_timer = 0.0
	coyote_timer = 0.0
	# Subtle takeoff cue: brief lift and upward pitch nudge (presentation only).
	takeoff_lift = maxf(takeoff_lift, JUMP_TAKEOFF_KICK)
	takeoff_pitch_deg = minf(takeoff_pitch_deg, JUMP_TAKEOFF_PITCH_DEG)
	if rig != null and rig.has_method("trigger_landing"):
		rig.trigger_landing(1.8)
	if _audio_ready and audio_bridge != null and audio_bridge.has_method("dispatch_footstep"):
		# Use a takeoff surface stomp that reads a bit heavier than a normal step.
		if audio_bridge.has_method("dispatch_footstep"):
			audio_bridge.dispatch_footstep(_surface_at(position.x, position.z), position, weapon_id, float(timeline.clock), 2.8)
	return true


func _sample_traversal(t: float, dur: float) -> Dictionary:
	var tt: float = clampf(t, 0.0, 1.0)
	var mount_frac: float = clampf(LADDER_MOUNT_S / maxf(dur, 0.1), 0.03, 0.3)
	var dismount_frac: float = clampf(maxf(LADDER_DISMOUNT_S, 0.75) / maxf(dur, 0.1), 0.05, 0.35)
	if _traversal_kind != "ladder":
		var e_v: float = tt * tt * (3.0 - 2.0 * tt)
		var pos_v: Vector3 = _traversal_start.lerp(_traversal_target, e_v)
		pos_v.y += sin(PI * e_v) * VAULT_ARC_M
		var yaw_u: float = clampf(tt / 0.35, 0.0, 1.0)
		var yaw_v: float = lerp_angle(
			_traversal_start_yaw, _traversal_face_yaw, yaw_u * yaw_u * (3.0 - 2.0 * yaw_u)
		)
		var pitch_v: float = lerpf(_traversal_start_pitch, 0.0, e_v)
		return {
			"position": pos_v,
			"yaw": yaw_v,
			"pitch": pitch_v,
			"ladder_blend": 0.0,
			"ladder_phase": 0.0,
		}
	var base: Vector3 = _traversal_base
	var top: Vector3 = _traversal_top
	if not _traversal_has_ladder_hint:
		if _traversal_up:
			base = _traversal_start
			top = _traversal_target
		else:
			top = _traversal_start
			base = _traversal_target
	var behind: Vector3 = Vector3(sin(_traversal_face_yaw), 0.0, cos(_traversal_face_yaw)) * LADDER_BODY_OFFSET_M
	if _traversal_has_ladder_hint:
		var trench_side: Vector2 = Vector2(_traversal_base.x - _traversal_top.x, _traversal_base.z - _traversal_top.z)
		if trench_side.length() > 0.001:
			trench_side = trench_side.normalized() * LADDER_BODY_OFFSET_M
			behind = Vector3(trench_side.x, 0.0, trench_side.y)
	var entry: Vector3 = base + behind if _traversal_up else top + behind
	var exit: Vector3 = top + behind if _traversal_up else base + behind
	if _traversal_up and _traversal_start.distance_to(Vector3(base.x, _traversal_start.y, base.z)) <= 1.2:
		entry.y = maxf(entry.y, _traversal_start.y)
	if not _traversal_up and _traversal_target.y >= base.y - 0.05:
		exit.y = maxf(exit.y, _traversal_target.y)
	var climb_pitch: float = deg_to_rad(LADDER_LOOK_UP_DEG if _traversal_up else LADDER_LOOK_DOWN_DEG)
	var climb_dist: float = entry.distance_to(exit)
	var cycles: float = maxf(1.0, climb_dist / 0.54)
	var climb_end: float = 1.0 - dismount_frac
	var pos: Vector3 = _traversal_start
	var ladder_blend: float = 0.0
	var ladder_phase: float = 0.0
	var pitch_out: float = _traversal_start_pitch
	var yaw_out: float = _traversal_start_yaw
	if tt < mount_frac:
		var u: float = tt / maxf(mount_frac, 0.0001)
		var e: float = u * u * (3.0 - 2.0 * u)
		pos = _traversal_start.lerp(entry, e)
		ladder_blend = e
		ladder_phase = 0.0
		yaw_out = lerp_angle(_traversal_start_yaw, _traversal_face_yaw, e)
		pitch_out = lerpf(_traversal_start_pitch, climb_pitch, e)
	elif tt < climb_end:
		var u2: float = (tt - mount_frac) / maxf(climb_end - mount_frac, 0.0001)
		var e2: float = u2 * u2 * (3.0 - 2.0 * u2)
		pos = entry.lerp(exit, e2)
		var fade_u: float = clampf((u2 - 0.34) / 0.30, 0.0, 1.0)
		ladder_blend = 1.0 - fade_u * fade_u * (3.0 - 2.0 * fade_u)
		ladder_phase = u2 * cycles * TAU
		yaw_out = _traversal_face_yaw
		var level_u: float = clampf((u2 - 0.12) / 0.35, 0.0, 1.0)
		pitch_out = lerpf(climb_pitch, 0.0, level_u * level_u * (3.0 - 2.0 * level_u))
	else:
		var u3: float = clampf((tt - climb_end) / maxf(dismount_frac, 0.0001), 0.0, 1.0)
		var e3: float = u3 * u3 * (3.0 - 2.0 * u3)
		pos = exit.lerp(_traversal_target, e3)
		ladder_blend = 0.0
		ladder_phase = cycles * TAU + u3 * 0.5 * TAU
		yaw_out = _traversal_face_yaw
		pitch_out = lerpf(0.0, 0.0, e3)
	return {
		"position": pos,
		"yaw": yaw_out,
		"pitch": pitch_out,
		"ladder_blend": ladder_blend,
		"ladder_phase": ladder_phase,
	}


func _support_at(x: float, z: float, feet_y: float, allow_step: bool) -> float:
	var best: float = field.ground_height(x, z)
	if kit_colliders != null:
		var max_top: float = feet_y + (
			WW1MovementRules.STEP_HEIGHT_M if allow_step else AIR_STEP_MARGIN_M
		)
		var kit_top: float = float(kit_colliders.call("support_height", x, z, max_top, SUPPORT_RADIUS_M))
		if kit_top > best:
			best = kit_top
	return best


func _can_occupy(x: float, z: float, current_y: float, sliding: bool = false, ignore_kit: bool = false) -> bool:
	if x < Rules.ARENA_MIN_X or x > Rules.ARENA_MAX_X or z < Rules.ARENA_MIN_Z or z > Rules.ARENA_MAX_Z:
		return false
	var g: float = field.ground_height(x, z)
	var climb_cap: float = AIR_STEP_MARGIN_M if not grounded else WW1MovementRules.STEP_HEIGHT_M
	if not sliding and g - current_y > climb_cap + 0.0001:
		return false
	var is_drop: bool = g < current_y - 0.02
	if not sliding and not is_drop and field.slope_deg(x, z) > WW1TerrainField.MAX_FLOOR_ANGLE_DEG + 0.05:
		return false
	# Asymmetric capsule wall test: a ring sample rising above step height blocks
	# (trench wall/parapet), while overhanging a drop/ledge is allowed so the
	# player can stand on the lip and step/fall off into the trench. Airborne
	# movement only tests the centre so a falling player is not trapped by the
	# wall behind them.
	if grounded and not sliding and not field.capsule_clear_of_rise(
		x, z, WW1TerrainField.CAPSULE_RADIUS_M, current_y, climb_cap
	):
		return false
	if kit_colliders != null and not ignore_kit:
		var support: float = _support_at(x, z, current_y, grounded)
		var capsule_h: float = MovementRules.capsule_height(crouch_blend)
		var step_ignore_top: float = current_y + (
			WW1MovementRules.STEP_HEIGHT_M + 0.05 if grounded else AIR_STEP_MARGIN_M
		)
		if bool(kit_colliders.call(
			"overlaps_capsule",
			x,
			z,
			support + 0.04,
			maxf(0.1, capsule_h - 0.04),
			WW1TerrainField.CAPSULE_RADIUS_M,
			step_ignore_top + 0.001
		)):
			return false
	return true


func _slide_on_steep_slope(delta: float) -> void:
	if field == null or delta <= 0.0:
		return
	if field.slope_deg(position.x, position.z) <= WW1TerrainField.MAX_FLOOR_ANGLE_DEG + 0.05:
		return
	var n: Vector3 = field.normal_at(position.x, position.z)
	var downhill := Vector2(n.x, n.z)
	if downhill.length() < 0.001:
		return
	downhill = downhill.normalized()
	var step_d: float = 3.2 * delta
	var nx: float = position.x + downhill.x * step_d
	var nz: float = position.z + downhill.y * step_d
	if _can_occupy(nx, nz, position.y, true, true):
		position.x = nx
		position.z = nz
		var sup: float = _support_at(position.x, position.z, position.y, true)
		if sup <= position.y + WW1MovementRules.STEP_HEIGHT_M:
			position.y = sup
		movement.x = position.x
		movement.z = position.z
		fall_peak_y = position.y


func _drift_downhill_air(delta: float) -> void:
	if field == null or delta <= 0.0:
		return
	var n: Vector3 = field.normal_at(position.x, position.z)
	var downhill := Vector2(n.x, n.z)
	if downhill.length() < 0.001:
		return
	downhill = downhill.normalized()
	var step_d: float = 3.0 * delta
	for deg in [0.0, 15.0, -15.0, 30.0, -30.0]:
		var a: float = deg_to_rad(deg)
		var ca: float = cos(a)
		var sa: float = sin(a)
		var dx: float = downhill.x * ca - downhill.y * sa
		var dz: float = downhill.x * sa + downhill.y * ca
		var nx: float = position.x + dx * step_d
		var nz: float = position.z + dz * step_d
		if _can_occupy(nx, nz, position.y, true, true):
			position.x = nx
			position.z = nz
			movement.x = position.x
			movement.z = position.z
			return


func _apply_fall_impact(fall_height: float) -> void:
	last_fall_height = fall_height
	last_fall_damage = 0.0
	if fall_height <= WW1MovementRules.FALL_SAFE_HEIGHT_M:
		return
	var dmg_v: Variant = WW1MovementRules.fall_damage(fall_height)
	if typeof(dmg_v) == TYPE_DICTIONARY:
		return
	var raw: float = float(dmg_v)
	if raw <= 0.0:
		return
	var cur: float = float(vitals.health)
	var allowed: float = maxf(0.0, cur - WW1MovementRules.FALL_DAMAGE_MIN_HEALTH)
	var applied: float = minf(raw, allowed)
	if applied <= 0.0:
		return
	var res: Dictionary = take_damage(applied, "environment_fall")
	if bool(res.get("applied", false)):
		last_fall_damage = float(res.get("amount", applied))


func _resolve_horizontal_move(old_x: float, old_z: float, new_x: float, new_z: float, current_y: float) -> Vector2:
	var dx: float = new_x - old_x
	var dz: float = new_z - old_z
	var dist: float = sqrt(dx * dx + dz * dz)
	if dist <= 0.00001:
		return Vector2(old_x, old_z)
	var extra_ok: bool = true
	if interaction_check.is_valid():
		extra_ok = bool(interaction_check.call(old_x, old_z, new_x, new_z))
	if extra_ok and _can_occupy(new_x, new_z, current_y):
		return Vector2(new_x, new_z)
	# Progressive angular wall glide around terrain doglegs/trench corners, but
	# not around tall kit props (crates/barrels stay solid blocking obstacles).
	var blocked_by_terrain: bool = not _can_occupy(new_x, new_z, current_y, false, true)
	if extra_ok and blocked_by_terrain:
		for deg in [18.0, -18.0, 32.0, -32.0, 48.0, -48.0, 64.0, -64.0, 80.0, -80.0, 90.0, -90.0]:
			var a: float = deg_to_rad(deg)
			var ca: float = cos(a)
			var sa: float = sin(a)
			var rx: float = (dx * ca - dz * sa)
			var rz: float = (dx * sa + dz * ca)
			var cx: float = old_x + rx
			var cz: float = old_z + rz
			if interaction_check.is_valid() and not bool(interaction_check.call(old_x, old_z, cx, cz)):
				continue
			if _can_occupy(cx, cz, current_y):
				return Vector2(cx, cz)
	if extra_ok:
		if _can_occupy(new_x, old_z, current_y):
			return Vector2(new_x, old_z)
		if _can_occupy(old_x, new_z, current_y):
			return Vector2(old_x, new_z)
	return Vector2(old_x, old_z)


func shutdown() -> void:
	if audio_bridge != null:
		audio_bridge.shutdown()
		audio_bridge = null
		_audio_ready = false


func hd_state() -> Dictionary:
	var snap: Dictionary = last_snapshot if not last_snapshot.is_empty() else timeline.current_state()
	return {
		"weapon_id": weapon_id,
		"rounds": int(snap.get("rounds", 0)),
		"capacity": int(snap.get("magazine_capacity", int(profile.get("capacity", 0)))),
		"reserve_ammo": reserve_ammo,
		"grenades": grenades_left,
		"stamina": float(movement.stamina) if movement != null else 0.0,
		"max_stamina": WW1MovementRules.MAX_STAMINA,
		"stance": str(movement.stance) if movement != null else "stand",
		"sprinting": bool(movement.sprinting) if movement != null else false,
		"sprint_block": str(movement.sprint_block_reason()) if movement != null else "",
		"weapon_state": str(snap.get("state", "hip")),
		"aim_blend": float(snap.get("aim_blend", 0.0)),
		"bolt_ready": bool(snap.get("bolt_ready", true)),
		"reload_phase": str(snap.get("reload_phase", "")),
		"health": float(vitals.health),
		"max_health": float(vitals.max_health),
		"downed": bool(vitals.downed),
		"dead": bool(vitals.dead),
		"bleed_timer": float(vitals.bleed_timer),
		"moving": last_moved_distance > 0.0005,
		"speed_mps": last_speed_mps,
		"fov": camera.fov if camera != null else 74.0,
		"prompt_block": _prompt_block_reason,
		"traversing": movement != null and movement.traversal != null,
		"traversal_kind": _traversal_kind,
		"ladder_blend": _traversal_ladder_blend,
		"ladder_phase": _traversal_ladder_phase,
		"grounded": grounded,
		"vertical_velocity": vertical_velocity,
		"fall_height_last": last_fall_height,
		"fall_damage_last": last_fall_damage,
		"lean_amount": lean_amount,
		"is_leaning": is_leaning(),
	}


func _stand_clearance_available() -> bool:
	if kit_colliders == null:
		return true
	var from_y: float = position.y + CROUCH_EYE_HEIGHT + 0.10
	var span: float = maxf(0.05, STAND_EYE_HEIGHT - CROUCH_EYE_HEIGHT - 0.10 + 0.08)
	return not bool(kit_colliders.call(
		"overlaps_capsule",
		position.x,
		position.z,
		from_y,
		span,
		0.14,
		-1.0e18
	))


func _clamp_lean_to_clearance(amount: float) -> float:
	## Clamp the desired lean so the shifted eye/muzzle stays on the clear side
	## of solid cover (delegates to the pure WW1LeanRules sweep).
	if absf(amount) < 1e-5 or field == null:
		return clampf(amount, -1.0, 1.0)
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var base := position + _eye_local_offset()
	return LeanRules.clamp_lean(amount, base, right, _lean_probe_clear)


func _lean_probe_clear(probe: Vector3) -> bool:
	## True when the eye/muzzle at `probe` is not driven into solid cover. Kit
	## colliders (sandbag parapets, crates, barrels) are swept with the same
	## deterministic segment query the weapon hitscan uses; a steep terrain wall
	## face rising to eye height is also treated as solid.
	if kit_colliders != null:
		var base: Vector3 = position + _eye_local_offset()
		var blocked: float = float(kit_colliders.call("segment_blocked_t", base, probe, LEAN_CLEAR_RADIUS_M))
		if blocked >= 0.0:
			return false
	if field != null:
		var ang: float = field.slope_deg(probe.x, probe.z)
		if ang > WW1TerrainField.MAX_FLOOR_ANGLE_DEG + 6.0:
			var wall_h: float = field.ground_height(probe.x, probe.z)
			if wall_h > probe.y - 0.6:
				return false
	return true
