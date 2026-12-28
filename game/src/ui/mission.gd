extends Node3D

## Playable 3D mission skeleton: move, shoot, complete objectives in order, extract.

const MissionHudScript = preload("res://game/src/ui/mission_hud.gd")
const WorldAssetLibraryScript = preload("res://game/src/ui/world_asset_library.gd")
const BattlefieldRuntimeScript = preload("res://game/src/ui/battlefield_runtime.gd")
const OnboardingOverlayScript = preload("res://game/src/ui/onboarding_overlay.gd")
const MapLivelinessBuilderScript = preload("res://game/src/ui/map_liveliness_builder.gd")
const LivelinessRules = preload("res://game/src/rules/map_liveliness_rules.gd")

const MOVE_SPEED := MovementRules.RUN_SPEED
const GRAVITY := 18.0
const GUNFIRE_ALERT_RADIUS := 42.0
const ENEMY_ALERT_SECONDS := 9.0
const GARRISON_DEFAULT_LEASH := 58.0
const ENEMY_GROUND_OFFSET := 0.70
const ENEMY_GUNFIRE_MEMORY := 0.55
const SQUAD_CALLOUT_RANGE := 58.0
const SQUAD_CALLOUT_COOLDOWN := 5.0
const ENEMY_MAX_TURN_RATE := 3.4
const DEFENSE_ACCEPT_HOLD := 1.2
const DEFENSE_WAVE_LEASH := 76.0
const DEFENSE_PROGRESS_INDEX := 997
var _mouse_sensitivity := 0.002
var _invert_y := false
var _base_fov := 75.0
var _reduced_motion := false
var _audio_state_timer := 0.0
var _combat_audio_timer := 0.0
var _footstep_variant := 0
var _low_ammo_warned := false
var _assault_radio_played := false
var _objective_radio_played := false
var _revive_radio_pending := false
const SHOOT_RANGE := 80.0
const CONTACT_DAMAGE_COOLDOWN := 0.75
const MAX_ACTIVE_PROJECTILES := 96
const PROJECTILE_FALLBACK_GROUND_Y := 0.0
const PROJECTILE_EPSILON := 1.0e-6
const HOST_MAX_SPREAD_DEGREES := 20.0
const HOST_FIRE_ORIGIN_RADIUS := 2.5
const HOST_FACING_MIN_DOT := 0.25
const HOST_SHOT_ID_MEMORY := 256

# Shared 2 km x 2 km battlefield bounds (also defined in game/data/maps.json).
const MAP_HALF_EXTENT := 1024.0
const MAP_GROUND_SIZE := 2052.0

const TEXTURE_DIR := "res://game/assets/textures/"
const GROUND_TILE_M := 4.0
const POST_PROCESS_SHADER_PATH := "res://game/shaders/post_process.gdshader"
const SKY_SHADER_PATH := "res://game/shaders/overcast_sky.gdshader"
const TERRAIN_SHADER_PATH := "res://game/shaders/terrain_ground.gdshader"
const GROUND_PATCH_SHADER_PATH := "res://game/shaders/ground_patch.gdshader"
const WATER_SHADER_PATH := "res://game/shaders/water_surface.gdshader"
const OUTER_TERRAIN_EXTENT := 1536.0
const OUTER_TERRAIN_STEP := 24.0
const MAX_CROP_INSTANCES := 2050
const MAX_BOUNDARY_INSTANCES := 560
const MAX_DISTANT_TREES := 360
const MAX_TREELINE_INSTANCES := 520
const MAX_GRASS_INSTANCES := 1400
const MAX_ROCK_INSTANCES := 260
const MAX_BUSH_INSTANCES := 300
const MAX_ENV_TREES := 260
const MAX_ENV_FERNS := 300
const MAX_ENV_NETTLES := 230
const MAX_ENV_GRASS := 600
const MAX_ENV_MOSS := 280
const MAX_ENV_SHRUBS := 320
const MAX_ENV_ROCKS := 185
const MAX_ENV_ROCK_ANGLES := 80
const MAX_ENV_BOULDERS := 24
const MAX_ENV_DEADWOOD := 24
const MAX_ENV_BRANCHES := 70
const MAX_ENV_CRATES := 32
const MAX_ENV_CRATES_LONG := 28
const MAX_ENV_BARRELS := 30
const MAX_ENV_AMMO_BOXES := 24
const MAX_ENV_LADDERS := 8
const MAX_ENV_LANTERNS := 6
const ENV_TREE_VISIBILITY := 215.0
const ENV_SCATTER_VISIBILITY := 150.0
const STRUCTURE_VISIBILITY_RANGE := 420.0
const PROP_VISIBILITY_RANGE := 230.0
const LAMP_VISIBILITY_RANGE := 200.0
const SITE_VISIBLE_RADIUS := 630.0
const LIGHT_CULL_MIN_RADIUS := 55.0
const ENV_BUILDING_DOOR_WIDTH := 1.45
const ENV_BUILDING_DOOR_HEIGHT := 2.25
const ENV_BUILDING_WALL_THICKNESS := 0.22
const MAX_POND_REEDS := 160
const MAX_HORIZON_CRATERS := 28
const MAX_ROAD_PUDDLES := 120
const MAX_RURAL_BOCAGE := 150
const MAX_RURAL_TREELINES := 70
const MAX_RURAL_STONE_WALLS := 50
const MAX_RURAL_FENCES := 45
const MAX_RURAL_TELEGRAPH_POLES := 48
const MAX_RURAL_ORCHARD_BUSHES := 45
const ROAD_BASE_OFFSET := 0.036
const ROAD_JUNCTION_OFFSET := 0.040
const ROAD_RUT_OFFSET := 0.052
const ROAD_PUDDLE_OFFSET := 0.062
const ROAD_SHOULDER_WIDTH := 1.9
const ROAD_JUNCTION_FEATHER := 1.8
const BASE_CAMERA_FOV := 75.0
const CAMERA_NEAR_PLANE := 0.08
const ADS_SENSITIVITY_SCALE := 0.62
const SCOPED_VIEW_HIDE_BLEND := 0.84
const ADS_SIGHT_CLEARANCE_BLEND := 0.8
const HIT_MARKER_TIME := 0.22
const HIT_MARKER_HEADSHOT_TIME := 0.25
const SPRINT_FIRE_DELAY := 0.18
const MAX_IMPACT_DECALS := 24
const MAX_TRANSIENT_FX := 48
const AMBIENT_FX_CAP := 8
const MAX_FOG_BANKS := 6
const AMBIENT_BATTLE_EVENT_COUNT := 24
const SITE_STREAM_RADIUS := 560.0
const WEATHER_MISSION_PRESETS := {
	"wwii_patrol": "overcast_dawn",
	"wwii_strongpoint": "mud_rain",
	"wwii_supply_raid": "dusk_ember",
	"wwii_woodland_ambush": "misty_dawn",
}
const WEATHER_ERA_FALLBACKS := {
	"wwii": "overcast_dawn",
	"cold_war": "mud_rain",
	"modern": "dusk_ember",
}

var _player: CharacterBody3D
var _camera_pivot: Node3D
var _camera: Camera3D
var _players_by_peer: Dictionary = {}
var _player_visual_by_peer: Dictionary = {}
var _player_hp_by_peer: Dictionary = {}
var _player_state_by_peer: Dictionary = {}
var _player_bleedout_by_peer: Dictionary = {}
var _player_class_by_peer: Dictionary = {}
var _player_max_hp_by_peer: Dictionary = {}
var _net_sync_timer := 0.0
var _sync_snapshot_timer := 2.0
const PLAYER_BLEEDOUT_SECONDS := 30.0
const PLAYER_HIT_INVULN := 0.35
const PLAYER_REVIVE_RANGE := 2.5
var _hud
var _hud_hidden_by_player := false
var _hud_status: Label
var _hud_prompt: Label
var _hud_waypoint: Label
var _waypoint_layer: Control
var _waypoint_labels: Dictionary = {}
var _damage_dir_label: Label
var _damage_dir_timer := 0.0
var _last_damage_source := Vector3.ZERO
var _interact_progress: ProgressBar
var _banner_label: Label
var _banner_timer := 0.0
var _objective_areas: Array[Area3D] = []
var _objective_markers: Array[Node3D] = []
var _extraction_area: Area3D
var _extraction_marker: Node3D
var _extraction_mat: StandardMaterial3D
var _extraction_label: Label3D
var _extraction_light: OmniLight3D
var _near_objective_index := -1
var _near_extraction := false
var _enemies: Array[Dictionary] = []
var _enemy_squads: Dictionary = {}
var _squad_sequence := 0
var _last_player_shot_timer := 0.0
var _last_player_shot_origin := Vector3.ZERO
var _projectiles: Array[Dictionary] = []
var _projectile_visual_pool: Array[MeshInstance3D] = []
var _projectile_mesh: BoxMesh
var _projectile_materials: Dictionary = {}
var _next_shot_sequence := 0
var _host_clock := 0.0
var _peer_ammo_in_mag: Dictionary = {}
var _peer_reserve_ammo: Dictionary = {}
var _peer_fire_mode: Dictionary = {}
var _peer_reload_until: Dictionary = {}
var _peer_fire_ready_at: Dictionary = {}
var _peer_last_shot_seq: Dictionary = {}
var _peer_shot_ids: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _content := ContentService.new()
var _mission_def: Dictionary = {}
var _layout: Dictionary = {}
var _map_half_extent := MAP_HALF_EXTENT
var _map_ground_size := MAP_GROUND_SIZE
var _map_outer_extent := OUTER_TERRAIN_EXTENT
var _map_outer_step := OUTER_TERRAIN_STEP
var _terrain: TerrainHeight = null
var _terrain_sig_cache := ""
var _remote_site_roots: Dictionary = {}
var _remote_sites_built: Dictionary = {}
var _site_visual_nodes: Dictionary = {}
var _site_visibility_state: Dictionary = {}
var _enterable_buildings: Array[Dictionary] = []
var _env_scatter_colliders: Array[Dictionary] = []
var _rural_layer_transforms: Dictionary = {}
var _liveliness_root: Node3D = null
var _liveliness_clusters: Array[Dictionary] = []
var _liveliness_zones: Array = []
var _liveliness_sentries: Array[Dictionary] = []
var _liveliness_patrols: Array[Dictionary] = []
var _liveliness_flags: Array[Dictionary] = []
var _liveliness_lights: Array[Dictionary] = []
var _liveliness_fire_glows: Array[Dictionary] = []
var _liveliness_smokes: Array[Dictionary] = []
var _liveliness_bird_flocks: Array[Dictionary] = []
var _liveliness_ready := false
var _actor_spawn_clearance_zones: Array = []
var _building_sequence := 0
var _bridge_sequence := 0
var _stream_timer := 0.0
var _weather_dust: CPUParticles3D
var _site_prop_guard_enabled := true
var _contact_damage_timer := 0.0
var _player_hit_invuln := 0.0
var _weapon_id := ""
var _weapon_name := "Weapon"
var _weapon_params: Dictionary = {}
var _weapon_automatic := false
var _weapon_fire_modes: Array[String] = []
var _weapon_modes_id := ""
var _fire_mode := ""
var _fire_mode_index := 0
var _burst_rounds := 3
var _burst_remaining := 0
var _reserve_ammo := 0
var _reserve_ammo_max := 0
var _reserve_initialised := false
var _suppression_feedback_timer := 0.0
var _suppression_events := 0
var _trigger_held := false
var _fire_rate := 0.25
var _magazine_size := 8
var _reload_time := 1.5
var _ammo_in_mag := 8
var _fire_cooldown := 0.0
var _reload_remaining := 0.0
var _sprint_fire_delay := 0.0
var _queued_shot := false
var _recoil_pivot: Node3D
var _recoil_pitch := 0.0
var _recoil_yaw := 0.0
var _recoil_shot_index := 0
var _recoil_reset_timer := 0.0
var _spread_bloom := 0.0
var _hit_marker_headshot := false
var _last_hit_zone := ""
var _last_hit_damage := 0
var _hit_feedback := ""
var _fail_requested := false
var _objective_progress := 0.0
var _objective_progress_target := 0.0
var _objective_progress_index := -1
var _reinforcement_wave_spawned := false
var _battlefield = null
var _garrison_enemy_indices: Array[int] = []
var _objective_enemy_indices: Array = []
var _defend_progress: Dictionary = {}
var _defense_initialized := false
var _defense_phase := "none"
var _defense_waves: Array = []
var _defense_wave_index := 0
var _defense_wave_enemies: Array[int] = []
var _defense_wave_delay := 0.0
var _defense_bonus_percent := 0.0
var _defense_completed := false
var _defense_bonus_earned := false
var _defense_offer_notified := false
var _near_assault := false
var _damage_flash := 0.0
var _damage_flash_rect: ColorRect
var _crosshair_label: Label
var _hit_marker_timer := 0.0
var _briefing_active := false
var _briefing_layer: CanvasLayer
var _pause_active := false
var _pause_layer: CanvasLayer
var _pause_help = null
var _seen_hints: Dictionary = {}
var _hint_check_timer := 0.0
var _mission_clock := 0.0
var _window_focused := true
var _leaving := false
var _weapon_mesh: MeshInstance3D
var _weapon_holder: Node3D
var _viewmodel_rig: ViewmodelRig = null
var _viewmodel_fallback_arms: Node3D = null
var _weapon_mag: MeshInstance3D
var _ads_hide_material: StandardMaterial3D
var _ads_hide_active := false
var _muzzle_flash: MeshInstance3D
var _muzzle_light: OmniLight3D
var _muzzle_flash_timer := 0.0
var _weapon_recoil := 0.0
var _weapon_base_pos := Vector3(0.28, -0.22, -0.55)
var _weapon_base_rot := Vector3.ZERO
var _bob_time := 0.0
var _bob_amount := 0.0
var _player_shape: CollisionShape3D
var _crouch_blend := 0.0
var _crouch_target := 0.0
var _sprinting := false
var _jump_buffer := 0.0
var _coyote_timer := 0.0
var _jump_held := false
var _jump_lockout := false
var _view_motion: Dictionary = ViewMotionRules.initial_state()
var _view_prev_position := Vector3.ZERO
var _view_prev_position_valid := false
var _landing_dip := 0.0
var _last_fall_speed := 0.0
var _was_on_floor := true
var _headroom_space: PhysicsDirectSpaceState3D
var _world_anim_t := 0.0
var _animated_props: Array[Dictionary] = []
var _light_visibility_timer := 0.0
var _light_visibility_pos := Vector3(999999.0, 0.0, 999999.0)
var _hud_refresh_timer := 0.0
var _material_cache: Dictionary = {}
var _texture_cache: Dictionary = {}
var _shader_cache: Dictionary = {}
var _prepared_mesh_cache: Dictionary = {}
var _scatter_proxy_cache: Dictionary = {}
var _merc_style_materials: Array = []
var _world_palette: Dictionary = {}
var _sky_material: ShaderMaterial
var _active_weather: Dictionary = {}
var _weather_rain: CPUParticles3D
var _weather_mist: CPUParticles3D
var _weather_leaves: CPUParticles3D
var _fog_banks: Array[FogVolume] = []
var _flicker_lights: Array[Dictionary] = []
var _post_layer: CanvasLayer
var _post_rect: ColorRect
var _post_material: ShaderMaterial
var _aiming := false
var _aim_blend := 0.0
var _mouse_sway := Vector2.ZERO
var _weapon_pose: Dictionary = {}
var _muzzle_smoke: CPUParticles3D
var _transient_fx: Array[Dictionary] = []
var _impact_decals: Array[Decal] = []
var _decal_texture_cache: Dictionary = {}
var _ambient_battle_plan: Array = []
var _ambient_battle_index := 0
var _ambient_battle_time := 0.0
var _ambient_battle_cycle := 40.0
var _ambient_fx: Array[Dictionary] = []
var _ambient_events_fired := 0


func _ready() -> void:
	_rng.randomize()
	if not GameState.mission_started or GameState.objectives.is_empty():
		GameState.ensure_starter_roster()
		GameState.start_mission(ContractData.new("debug_contract", "ww1", false, "ww1_over_the_top", "british_commonwealth"))
	_setup_mission_def()
	_setup_weapon()
	_apply_runtime_settings()
	_build_world()
	_build_players()
	_build_weapon_view()
	_build_objectives()
	_build_extraction()
	_build_enemies()
	_build_hud()
	_build_battlefield()
	if not SessionNet.session_error.is_connected(_on_session_error):
		SessionNet.session_error.connect(_on_session_error)
	if _is_net_mode():
		if not multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
			multiplayer.peer_disconnected.connect(_on_peer_disconnected)
		if multiplayer.is_server():
			if not multiplayer.peer_connected.is_connected(_on_peer_connected):
				multiplayer.peer_connected.connect(_on_peer_connected)
		else:
			_send_merc_registration()
			rpc_id(1, "_request_snapshot")
	_hit_feedback = "Briefing: move out from the forward camp and complete the objective chain before extraction."
	_build_briefing_overlay()
	_setup_audio()
	_apply_mouse_mode()
	_refresh_hud()


func _process(delta: float) -> void:
	if _layout.is_empty() or _player == null:
		return
	_stream_timer -= delta
	if _stream_timer > 0.0:
		return
	_stream_timer = 0.5
	_update_world_streaming()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		_on_window_focus_changed(true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_on_window_focus_changed(false)


func _on_window_focus_changed(focused: bool) -> void:
	_window_focused = focused
	var audio_manager := _audio()
	if audio_manager != null and audio_manager.has_method("set_window_focused"):
		audio_manager.call("set_window_focused", focused)
	_apply_mouse_mode()


func _apply_mouse_mode() -> void:
	var state := MissionInput.current_state(_briefing_active, _pause_active, _leaving)
	MissionInput.apply_mouse_mode(state, _window_focused)


func _gameplay_mouse_active() -> bool:
	var state := MissionInput.current_state(_briefing_active, _pause_active, _leaving)
	return MissionInput.should_capture_mouse(state, _window_focused)


func _ensure_mouse_capture() -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_apply_mouse_mode()


func _mark_input_handled() -> void:
	if is_inside_tree():
		get_viewport().set_input_as_handled()


func _mark_leaving() -> void:
	_leaving = true
	_aiming = false
	_trigger_held = false
	_queued_shot = false
	_sprint_fire_delay = 0.0
	_clear_jump_timers()
	_stop_mission_audio()
	_apply_mouse_mode()


func _input(event: InputEvent) -> void:
	if _leaving:
		return
	if _briefing_active:
		_handle_briefing_input(event)
		return
	if _pause_active:
		if event.is_action_pressed("ui_cancel"):
			if _pause_help != null and _pause_help.visible:
				_pause_help.dismiss()
			else:
				_toggle_pause_menu()
			_mark_input_handled()
		return
	if event is InputEventMouseMotion:
		if _gameplay_mouse_active():
			_ensure_mouse_capture()
			_apply_mouse_look((event as InputEventMouseMotion).relative)
			_mark_input_handled()
		return
	if event.is_action_pressed("ui_cancel"):
		_toggle_pause_menu()
		_mark_input_handled()
		return
	if event.is_action_pressed("interact"):
		if not _is_local_player_dead():
			var revive_target := _near_downed_peer()
			if revive_target != -1:
				_request_revive(revive_target)
			# objective interaction hold is handled in _physics_process
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_H:
			_toggle_hud_visibility()
			_mark_input_handled()
			return
		if key.pressed and not key.echo and key.keycode == KEY_B and not _is_local_player_dead():
			_cycle_fire_mode()
			_mark_input_handled()
			return
		if key.pressed and not key.echo and key.keycode == KEY_R and not _is_local_player_dead():
			_start_reload()
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			if _gameplay_mouse_active():
				if mb.pressed:
					_ensure_mouse_capture()
				var was_aiming := _aiming
				_aiming = mb.pressed and not _is_local_player_dead()
				if _aiming and not was_aiming:
					_play_audio("ads_in")
				_mark_input_handled()
			else:
				_aiming = false
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if not _is_local_player_dead() and _gameplay_mouse_active():
					_ensure_mouse_capture()
					_trigger_held = true
					if _sprinting or _sprint_fire_delay > 0.0:
						_sprinting = false
						_sprint_fire_delay = SPRINT_FIRE_DELAY
						_queued_shot = true
					else:
						_shoot()
					_mark_input_handled()
			else:
				_trigger_held = false
			return
		return


func _handle_briefing_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not (event as InputEventKey).echo:
		var k := (event as InputEventKey).keycode
		if k == KEY_ENTER or k == KEY_SPACE:
			if k == KEY_SPACE:
				_jump_lockout = true
			_dismiss_briefing()
			_mark_input_handled()
			return
		if k == KEY_ESCAPE:
			_dismiss_briefing()
			_toggle_pause_menu()
			_mark_input_handled()
			return
	elif event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_dismiss_briefing()
		_mark_input_handled()


func _apply_mouse_look(relative: Vector2) -> void:
	if _player == null or _camera_pivot == null:
		return
	var sens := _mouse_sensitivity * lerpf(1.0, ADS_SENSITIVITY_SCALE, clampf(_aim_blend, 0.0, 1.0))
	_player.rotate_y(-relative.x * sens)
	var vertical_sign := -1.0 if _invert_y else 1.0
	var pitch := _camera_pivot.rotation.x - relative.y * sens * vertical_sign
	_camera_pivot.rotation.x = clamp(pitch, deg_to_rad(-75), deg_to_rad(75))
	_mouse_sway = Vector2(
		clampf(_mouse_sway.x + relative.x, -26.0, 26.0),
		clampf(_mouse_sway.y + relative.y, -26.0, 26.0)
	)


func _is_local_player_dead() -> bool:
	var peer_id := 1
	if is_inside_tree() and multiplayer != null:
		peer_id = multiplayer.get_unique_id()
	var st := str(_player_state_by_peer.get(peer_id, "alive"))
	return st == "dead" or st == "downed"


func _tick_bleedouts(delta: float) -> void:
	var changed := false
	for key in _player_state_by_peer.keys():
		var pid := int(key)
		if str(_player_state_by_peer[key]) != "downed":
			continue
		var remaining := maxf(0.0, float(_player_bleedout_by_peer.get(pid, 0.0)) - delta)
		_player_bleedout_by_peer[pid] = remaining
		changed = true
		if remaining <= 0.0:
			_player_state_by_peer[pid] = "dead"
			_player_hp_by_peer[pid] = 0
			rpc("_apply_player_state", pid, 0, "dead", 0.0)
			_apply_player_state(pid, 0, "dead", 0.0)
	if changed:
		_refresh_hud()
		if _all_players_down_or_dead():
			_host_request_fail()


func _tick_bleedout_display(delta: float) -> void:
	# Clients show the host-authored bleed-out countdown locally; the host remains
	# authoritative for the downed -> dead transition and broadcasts it.
	var changed := false
	for key in _player_state_by_peer.keys():
		var pid := int(key)
		if str(_player_state_by_peer[key]) != "downed":
			continue
		var remaining := maxf(0.0, float(_player_bleedout_by_peer.get(pid, 0.0)) - delta)
		_player_bleedout_by_peer[pid] = remaining
		changed = true
	if changed:
		_refresh_hud()


func _physics_process(delta: float) -> void:
	if _player == null:
		return
	_audio_state_timer += delta
	if _audio_state_timer >= 0.25:
		_update_mission_audio(_audio_state_timer)
		_audio_state_timer = 0.0
	_mission_clock += delta
	_tick_contextual_hints(delta)
	var jump_edge := _update_jump_edge(Input.is_action_pressed("jump"))
	if _briefing_active:
		_clear_jump_timers()
		_update_feedback_fx(delta)
		_update_camera_motion(delta)
		_tick_hud_refresh(delta)
		return
	if _pause_active and not _is_net_mode():
		_clear_jump_timers()
		_update_camera_motion(delta)
		_tick_hud_refresh(delta)
		return
	_update_projectiles(delta)
	_last_player_shot_timer = maxf(0.0, _last_player_shot_timer - delta)
	if _is_net_mode() and multiplayer.is_server():
		_tick_bleedouts(delta)
	elif _is_net_mode():
		_tick_bleedout_display(delta)
	if _is_local_player_dead():
		# Dead/downed players cannot move or jump.
		_clear_jump_timers()
		_update_stance(delta, false, true)
		var dead_on_floor := _player.is_on_floor()
		var vv := MovementRules.accelerate_velocity(_player.velocity, Vector3.ZERO, delta, dead_on_floor)
		vv.y = MovementRules.apply_gravity(_player.velocity.y, delta, dead_on_floor)
		_player.floor_snap_length = MovementRules.floor_snap_length(dead_on_floor)
		_player.velocity = vv
		_player.move_and_slide()
		_update_battlefield(delta)
		_update_defense(delta)
		_update_feedback_fx(delta)
		_update_camera_motion(delta)
		_tick_hud_refresh(delta)
		return
	if _is_local_player_dead():
		_tick_hud_refresh(delta)
		return
	_fire_cooldown = maxf(0.0, _fire_cooldown - delta)
	_tick_fire_control(delta)
	_update_auto_fire()
	_player_hit_invuln = maxf(0.0, _player_hit_invuln - delta)
	if _reload_remaining > 0.0:
		_reload_remaining = maxf(0.0, _reload_remaining - delta)
		if _reload_remaining <= 0.0:
			_finish_reload()
			_low_ammo_warned = false
			_play_audio("bolt_cycle")
			_notify_feedback("Reloaded.", MissionHudScript.COLOR_MUTED)
	_update_objective_interaction(delta)
	_update_defend_objectives(delta)
	_update_feedback_fx(delta)
	var controls_enabled := not _pause_active
	var on_floor := _player.is_on_floor()
	var jump_launched := _step_jump(delta, jump_edge, on_floor)
	_update_stance(delta, controls_enabled, false, jump_launched)
	var local_input := Vector2.ZERO
	if controls_enabled:
		if Input.is_action_pressed("move_forward"):
			local_input.y += 1.0
		if Input.is_action_pressed("move_back"):
			local_input.y -= 1.0
		if Input.is_action_pressed("move_right"):
			local_input.x += 1.0
		if Input.is_action_pressed("move_left"):
			local_input.x -= 1.0
		if local_input.length() > 1.0:
			local_input = local_input.normalized()
	_sprinting = MovementRules.wants_sprint(
		local_input,
		Input.is_action_pressed("sprint"),
		_crouch_target > 0.5 or _crouch_blend > 0.5,
		_aiming
	) and not _trigger_held and _sprint_fire_delay <= 0.0
	var move_speed := MovementRules.speed_for(_sprinting, _crouch_blend)
	var target_velocity := MovementRules.desired_ground_velocity(local_input, _player.global_transform.basis, move_speed)
	var move_on_floor := on_floor and not jump_launched
	_last_fall_speed = maxf(0.0, -_player.velocity.y) if not move_on_floor else 0.0
	var velocity := MovementRules.accelerate_velocity(_player.velocity, target_velocity, delta, move_on_floor)
	if jump_launched:
		velocity = MovementRules.launch_velocity(velocity)
		_jump_buffer = 0.0
		_coyote_timer = 0.0
	else:
		velocity.y = MovementRules.apply_gravity(_player.velocity.y, delta, move_on_floor)
	_player.floor_snap_length = MovementRules.floor_snap_length(on_floor, jump_launched)
	_player.velocity = velocity
	_player.move_and_slide()
	_update_camera_motion(delta)
	_sync_network_transform(delta)
	_update_enemies(delta)
	_update_defense(delta)
	_update_battlefield(delta)
	_update_proximity()
	_tick_hud_refresh(delta)


func _tick_hud_refresh(delta: float) -> void:
	_hud_refresh_timer = maxf(0.0, _hud_refresh_timer - maxf(0.0, delta))
	if _hud_refresh_timer > 0.0:
		return
	_hud_refresh_timer = 0.05
	_refresh_hud()


func _update_jump_edge(jump_pressed: bool) -> bool:
	if _jump_lockout:
		_jump_held = jump_pressed
		if not jump_pressed:
			_jump_lockout = false
		return false
	var edge := MovementRules.jump_pressed_edge(jump_pressed, _jump_held)
	_jump_held = jump_pressed
	return edge


func _clear_jump_timers() -> void:
	_jump_buffer = 0.0
	_coyote_timer = 0.0


func _step_jump(delta: float, jump_edge: bool, on_floor: bool) -> bool:
	if _pause_active or _briefing_active or _leaving or _is_local_player_dead():
		_clear_jump_timers()
		return false
	var timers := MovementRules.update_jump_timers(_jump_buffer, _coyote_timer, on_floor, jump_edge, delta)
	_jump_buffer = timers.x
	_coyote_timer = timers.y
	var crouched := _crouch_target > 0.5 or _crouch_blend > 0.01
	var can_stand := true
	if crouched and _jump_buffer > 0.0 and (on_floor or _coyote_timer > 0.0):
		can_stand = _can_stand_up()
	var launched := MovementRules.can_launch_jump(
		_jump_buffer,
		_coyote_timer,
		on_floor,
		crouched,
		can_stand,
		true,
		true
	)
	if launched:
		_jump_buffer = 0.0
		_coyote_timer = 0.0
		_play_audio("jump_gear")
	return launched


func _update_stance(delta: float, can_crouch: bool, force_stand: bool = false, jump_launching: bool = false) -> void:
	if can_crouch and not jump_launching:
		_crouch_target = 1.0 if Input.is_action_pressed("crouch") else 0.0
	elif force_stand or jump_launching:
		_crouch_target = 0.0
	if _crouch_target < 0.5 and _crouch_blend > 0.0:
		if not jump_launching and not _can_stand_up():
			_crouch_target = 1.0
	_crouch_blend = MovementRules.blend_crouch(_crouch_blend, _crouch_target, delta)
	_apply_stance_visuals()


func _apply_stance_visuals() -> void:
	if _camera_pivot != null:
		_camera_pivot.position.y = MovementRules.camera_pivot_y(_crouch_blend)
	if _player_shape != null and _player_shape.shape is CapsuleShape3D:
		var capsule := _player_shape.shape as CapsuleShape3D
		capsule.height = MovementRules.capsule_height(_crouch_blend)
		_player_shape.position.y = MovementRules.capsule_center_offset(_crouch_blend)


func _can_stand_up() -> bool:
	if _player == null:
		return true
	var space := _headroom_space
	if space == null:
		if not _player.is_inside_tree() or _player.get_world_3d() == null:
			return true
		space = _player.get_world_3d().direct_space_state
	if space == null:
		return true
	return _can_stand_up_in_space(space)


func _can_stand_up_in_space(space: PhysicsDirectSpaceState3D) -> bool:
	if _player == null or space == null:
		return true
	var probe := CapsuleShape3D.new()
	probe.radius = MovementRules.PLAYER_RADIUS - MovementRules.STAND_PROBE_RADIUS_SHRINK
	probe.height = MovementRules.STAND_CAPSULE_HEIGHT - MovementRules.STAND_PROBE_BOTTOM_CLEARANCE
	var player_origin := _player.global_position if _player.is_inside_tree() else _player.position
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = probe
	params.transform = Transform3D(
		Basis.IDENTITY,
		player_origin + Vector3(0.0, MovementRules.STAND_PROBE_BOTTOM_CLEARANCE * 0.5, 0.0)
	)
	params.collision_mask = _player.collision_mask
	var exclude_rids: Array[RID] = []
	if _player.is_inside_tree():
		exclude_rids.append(_player.get_rid())
	params.exclude = exclude_rids
	params.collide_with_bodies = true
	params.collide_with_areas = false
	params.margin = MovementRules.STAND_PROBE_MARGIN
	return space.intersect_shape(params, 1).is_empty()


func _update_camera_motion(delta: float) -> void:
	var on_floor := _player != null and _player.is_on_floor()
	if _player != null and on_floor and not _was_on_floor:
		_landing_dip = minf(_landing_dip, MovementRules.landing_dip_impulse(_last_fall_speed))
		if _last_fall_speed > 0.5:
			_play_audio("land_thud")
	_landing_dip = MovementRules.recover_landing_dip(_landing_dip, delta)
	_was_on_floor = on_floor
	var active := not _pause_active and not _briefing_active and not _is_local_player_dead()
	var sample := {
		"active": active,
		"grounded": _player != null and on_floor,
		"distance": 0.0,
		"velocity_local": Vector2.ZERO,
		"yaw": 0.0,
		"crouch_blend": _crouch_blend,
		"aim_blend": _aim_blend,
		"sprinting": _sprinting,
	}
	if _player != null:
		var in_tree := _player.is_inside_tree()
		var player_pos := _player.global_position if in_tree else _player.position
		var player_basis := _player.global_transform.basis if in_tree else _player.transform.basis
		var horizontal_velocity := _player.velocity
		horizontal_velocity.y = 0.0
		sample["velocity_local"] = Vector2(
			horizontal_velocity.dot(player_basis.x),
			-horizontal_velocity.dot(player_basis.z)
		)
		sample["yaw"] = _player.rotation.y
		if active and on_floor and _view_prev_position_valid:
			var moved := player_pos - _view_prev_position
			moved.y = 0.0
			if moved.length() < 4.0:
				sample["distance"] = moved.length()
		_view_prev_position = player_pos
		_view_prev_position_valid = true
	else:
		_view_prev_position_valid = false
	var prev_phase := float(_view_motion.get("phase", 0.0))
	var frame := ViewMotionRules.step(_view_motion, delta, sample)
	_view_motion = frame.get("state", _view_motion)
	var new_phase := float(_view_motion.get("phase", 0.0))
	if active and on_floor and new_phase != prev_phase and floorf(prev_phase / PI) != floorf(new_phase / PI):
		_play_footstep_audio()
	var motion_scale := 0.35 if _reduced_motion else 1.0
	var offset: Vector3 = (frame.get("position", Vector3.ZERO) as Vector3) * motion_scale
	var view_rotation: Vector3 = (frame.get("rotation", Vector3.ZERO) as Vector3) * motion_scale
	_bob_time = float(_view_motion.get("phase", 0.0)) * 2.0
	_bob_amount = float(frame.get("stride_amplitude", 0.0)) * motion_scale
	if _camera != null:
		_camera.position = Vector3(offset.x, offset.y + _landing_dip, offset.z)
		_camera.rotation = view_rotation


func _build_world() -> void:
	var layout := _ensure_layout()
	var era := "wwii"
	if GameState.active_contract != null:
		era = str(GameState.active_contract.era)
	_active_weather = _weather_preset()
	var palette := _apply_weather_to_palette(_environment_palette(era), _active_weather)
	_world_palette = palette
	_build_environment(palette)
	_build_ground_and_fields(palette, layout)
	_build_water_feature(palette, layout)
	_build_terrain_relief(palette, layout)
	_build_roads(palette, layout)
	_build_bridges(layout, palette)
	_build_field_puddles(palette, layout)
	_build_crossroads(palette, layout)
	_build_hamlets(palette, layout)
	_build_rural_props(palette, layout)
	_enterable_buildings.clear()
	_env_scatter_colliders.clear()
	_actor_spawn_clearance_zones.clear()
	_building_sequence = 0
	_build_sites(palette, layout)
	_build_living_world(palette, layout)
	_build_horizon_vista(era, palette, layout)
	_build_tree_lines(layout)
	_build_field_boundaries_and_crops(palette, layout)
	_build_ground_scatter(palette, layout)
	_build_environment_scatter(palette, layout)
	_build_rural_density(palette, layout)
	_build_map_liveliness(palette, layout)
	_build_atmosphere_particles(palette)
	_build_fog_banks(palette, _active_weather, layout)
	_build_post_process(palette)
	_build_ambient_battle_plan()


func _ensure_layout(force: bool = false) -> Dictionary:
	if not _layout.is_empty() and not force:
		return _layout
	var era := "wwii"
	var mission_id := str(_mission_def.get("id", ""))
	var contract_id := ""
	if GameState.active_contract != null:
		era = str(GameState.active_contract.era)
		if mission_id == "":
			mission_id = str(GameState.active_contract.mission_id)
		if mission_id == "":
			mission_id = str(GameState.active_contract.id)
		contract_id = str(GameState.active_contract.id)
	var source_def: Dictionary = _mission_def
	if str(source_def.get("map_id", "")) == "" or str(source_def.get("site_id", "")) == "":
		var content_id := str(source_def.get("id", mission_id))
		var resolved := _content.get_mission_for_contract(content_id, contract_id, era)
		if not resolved.is_empty():
			source_def = resolved.duplicate(true)
			if mission_id == "":
				mission_id = str(source_def.get("id", ""))
	var map_id := str(source_def.get("map_id", ""))
	var site_id := str(source_def.get("site_id", ""))
	var map_def := _content.get_map(map_id)
	if map_def.is_empty():
		map_def = _content.get_default_map()
	if map_def.is_empty():
		_layout = MissionLayout.fallback_legacy(source_def, era, contract_id)
	else:
		if site_id == "" or _content.get_map_site(str(map_def.get("id", map_id)), site_id).is_empty():
			var default_site := _content.get_default_site_for_map(map_def)
			if not default_site.is_empty():
				site_id = str(default_site.get("id", ""))
		_layout = MissionLayout.from_defs(map_def, site_id, source_def, era, contract_id)
	_map_half_extent = float(_layout.get("half_extent", MAP_HALF_EXTENT))
	_map_ground_size = float(_layout.get("ground_size", MAP_GROUND_SIZE))
	_map_outer_extent = float(_layout.get("outer_terrain_extent", OUTER_TERRAIN_EXTENT))
	_map_outer_step = float(_layout.get("outer_terrain_step", OUTER_TERRAIN_STEP))
	_terrain = null
	_terrain_sig_cache = ""
	return _layout


func _ensure_terrain() -> TerrainHeight:
	if _terrain == null:
		var layout := _ensure_layout()
		_terrain = TerrainHeight.new(layout)
	return _terrain


func _terrain_height(x: float, z: float) -> float:
	return _ensure_terrain().height_at(x, z)


func _terrain_normal(x: float, z: float, sample: float = 1.5) -> Vector3:
	var t := _ensure_terrain()
	var e := maxf(0.05, sample)
	var hx := t.height_at(x + e, z) - t.height_at(x - e, z)
	var hz := t.height_at(x, z + e) - t.height_at(x, z - e)
	return Vector3(-hx, 2.0 * e, -hz).normalized()


func _grounded(x: float, y_offset: float, z: float) -> Vector3:
	return Vector3(x, _terrain_height(x, z) + y_offset, z)


func _ground_point(p: Vector3) -> Vector3:
	return _grounded(p.x, p.y, p.z)


func _node_world_pos(node: Node3D) -> Vector3:
	if node == null:
		return Vector3.ZERO
	return node.global_position if node.is_inside_tree() else node.position


func _node_world_basis(node: Node3D) -> Basis:
	if node == null:
		return Basis.IDENTITY
	return node.global_transform.basis if node.is_inside_tree() else node.transform.basis


func _terrain_signature() -> String:
	var elev: Variant = _layout.get("elevation", {})
	return "%s|%.2f|%s" % [str(_layout.get("id", "")), float(_layout.get("half_extent", _map_half_extent)), JSON.stringify(elev)]


func _terrain_cache_sig() -> String:
	if _terrain_sig_cache == "":
		if _layout.is_empty():
			_ensure_layout()
		_terrain_sig_cache = _terrain_signature()
	return _terrain_sig_cache


func _weather_preset_defs() -> Dictionary:
	return {
		"overcast_dawn": {
			"label": "Overcast Dawn",
			"wetness": 0.28,
			"rain_amount": 0,
			"fog_density_scale": 1.0,
			"fog_color": Color(0.56, 0.57, 0.54, 1.0),
			"sun_tint": Color(1.0, 0.98, 0.94, 1.0),
			"sun_energy_scale": 1.0,
			"ambient_scale": 1.0,
			"volumetric_density": 0.00055,
			"volumetric_albedo": Color(0.78, 0.80, 0.80, 1.0),
			"mist_density": 0.045,
			"dust_color": Color(0.84, 0.81, 0.73, 1.0),
			"wind": Vector3(0.3, 0.03, 0.15),
			"vignette": 0.26,
			"grain": 0.03,
			"desaturate": 0.06,
			"contrast": 1.04,
		},
		"mud_rain": {
			"label": "Mud & Rain",
			"wetness": 0.9,
			"rain_amount": 360,
			"fog_density_scale": 1.35,
			"fog_color": Color(0.48, 0.51, 0.52, 1.0),
			"sun_tint": Color(0.88, 0.92, 0.96, 1.0),
			"sun_energy_scale": 0.72,
			"ambient_scale": 1.05,
			"volumetric_density": 0.0009,
			"volumetric_albedo": Color(0.70, 0.74, 0.76, 1.0),
			"mist_density": 0.060,
			"dust_color": Color(0.68, 0.72, 0.75, 1.0),
			"wind": Vector3(0.9, 0.0, 0.35),
			"vignette": 0.30,
			"grain": 0.038,
			"desaturate": 0.10,
			"contrast": 1.05,
		},
		"dusk_ember": {
			"label": "Dusk Ember",
			"wetness": 0.18,
			"rain_amount": 0,
			"fog_density_scale": 1.15,
			"fog_color": Color(0.52, 0.50, 0.46, 1.0),
			"sun_tint": Color(1.0, 0.86, 0.72, 1.0),
			"sun_energy_scale": 0.86,
			"ambient_scale": 0.94,
			"volumetric_density": 0.0007,
			"volumetric_albedo": Color(0.78, 0.74, 0.68, 1.0),
			"mist_density": 0.050,
			"dust_color": Color(0.80, 0.75, 0.66, 1.0),
			"wind": Vector3(0.25, 0.05, 0.1),
			"vignette": 0.30,
			"grain": 0.035,
			"desaturate": 0.08,
			"contrast": 1.05,
		},
		"misty_dawn": {
			"label": "Misty Dawn",
			"wetness": 0.55,
			"rain_amount": 0,
			"fog_density_scale": 1.40,
			"fog_color": Color(0.55, 0.59, 0.60, 1.0),
			"sun_tint": Color(0.90, 0.94, 0.97, 1.0),
			"sun_energy_scale": 0.78,
			"ambient_scale": 1.0,
			"volumetric_density": 0.00085,
			"volumetric_albedo": Color(0.74, 0.78, 0.80, 1.0),
			"mist_density": 0.070,
			"dust_color": Color(0.74, 0.78, 0.78, 1.0),
			"wind": Vector3(0.18, 0.02, 0.12),
			"vignette": 0.28,
			"grain": 0.032,
			"desaturate": 0.09,
			"contrast": 1.04,
		},
	}


func _weather_preset_for_mission(mission_id: String, era: String = "wwii") -> Dictionary:
	var defs := _weather_preset_defs()
	var explicit := ""
	if not _mission_def.is_empty():
		explicit = str(_mission_def.get("weather", ""))
		if explicit == "":
			explicit = str(_mission_def.get("atmosphere", ""))
	if explicit == "" and not _layout.is_empty():
		explicit = str(_layout.get("weather", ""))
	var preset_id := ""
	if explicit != "" and defs.has(explicit):
		preset_id = explicit
	elif WEATHER_MISSION_PRESETS.has(mission_id):
		preset_id = str(WEATHER_MISSION_PRESETS[mission_id])
	elif WEATHER_ERA_FALLBACKS.has(era):
		preset_id = str(WEATHER_ERA_FALLBACKS[era])
	else:
		preset_id = "overcast_dawn"
	var preset: Dictionary = (defs[preset_id] as Dictionary).duplicate(true)
	preset["id"] = preset_id
	return preset


func _weather_preset() -> Dictionary:
	var mission_id := str(_mission_def.get("id", ""))
	var era := "wwii"
	if GameState.active_contract != null:
		era = str(GameState.active_contract.era)
		if mission_id == "":
			mission_id = str(GameState.active_contract.mission_id)
		if mission_id == "":
			mission_id = str(GameState.active_contract.id)
	return _weather_preset_for_mission(mission_id, era)


func _current_weather() -> Dictionary:
	if _active_weather.is_empty():
		_active_weather = _weather_preset()
	return _active_weather


func _weather_wetness() -> float:
	return clampf(float(_current_weather().get("wetness", 0.25)), 0.0, 1.0)


func _tint_color(base: Color, tint: Color) -> Color:
	return Color(
		clampf(base.r * tint.r, 0.0, 1.0),
		clampf(base.g * tint.g, 0.0, 1.0),
		clampf(base.b * tint.b, 0.0, 1.0),
		base.a
	)


func _apply_weather_to_palette(base: Dictionary, preset: Dictionary) -> Dictionary:
	var palette := base.duplicate(true)
	var fog_scale := float(preset.get("fog_density_scale", 1.0))
	palette["fog_density"] = clampf(float(palette["fog_density"]) * fog_scale, 0.0003, 0.002)
	var base_fog: Color = palette["fog_color"]
	var preset_fog: Color = preset.get("fog_color", base_fog)
	palette["fog_color"] = base_fog.lerp(preset_fog, 0.55)
	var sun_tint: Color = preset.get("sun_tint", Color(1.0, 1.0, 1.0, 1.0))
	palette["sun_color"] = _tint_color(palette["sun_color"], sun_tint)
	palette["sun_energy"] = clampf(float(palette["sun_energy"]) * float(preset.get("sun_energy_scale", 1.0)), 0.55, 1.3)
	palette["ambient_energy"] = clampf(float(palette["ambient_energy"]) * float(preset.get("ambient_scale", 1.0)), 0.45, 0.85)
	palette["fog_aerial"] = maxf(0.45, float(palette["fog_aerial"]))
	palette["saturation"] = minf(0.9, float(palette["saturation"]))
	palette["weather_id"] = str(preset.get("id", "overcast_dawn"))
	return palette


func _environment_palette(era: String) -> Dictionary:
	if era == "cold_war":
		return {
			"sky_top": Color(0.27, 0.33, 0.39, 1.0),
			"sky_horizon": Color(0.60, 0.63, 0.62, 1.0),
			"ground_bottom": Color(0.17, 0.19, 0.18, 1.0),
			"ground_horizon": Color(0.46, 0.48, 0.46, 1.0),
			"sun_color": Color(0.88, 0.90, 0.92, 1.0),
			"sun_energy": 0.92,
			"ambient_energy": 0.78,
			"fog_color": Color(0.56, 0.60, 0.61, 1.0),
			"fog_density": 0.00058,
			"fog_aerial": 0.52,
			"fog_sky": 0.55,
			"fog_sun_scatter": 0.10,
			"tonemap_exposure": 1.0,
			"tonemap_white": 1.18,
			"saturation": 0.80,
			"contrast": 1.08,
			"brightness": 0.98,
			"sun_rotation": Vector3(-32.0, 128.0, 0.0),
			"sun_angular": 1.4,
			"sky_rotation_deg": 290.0,
			"ground_color": Color(0.33, 0.34, 0.30, 1.0),
			"outer_ground": Color(0.25, 0.27, 0.24, 1.0),
			"wall_color": Color(0.39, 0.40, 0.39, 1.0),
			"field_olive": Color(0.35, 0.36, 0.29, 1.0),
			"field_dry": Color(0.44, 0.41, 0.33, 1.0),
			"field_green": Color(0.30, 0.35, 0.28, 1.0),
			"dirt": Color(0.41, 0.38, 0.32, 1.0),
			"mud": Color(0.25, 0.24, 0.21, 1.0),
			"soil_dark": Color(0.19, 0.18, 0.16, 1.0),
			"puddle": Color(0.19, 0.22, 0.24, 1.0),
		}
	if era == "modern":
		return {
			"sky_top": Color(0.33, 0.40, 0.48, 1.0),
			"sky_horizon": Color(0.72, 0.65, 0.54, 1.0),
			"ground_bottom": Color(0.22, 0.21, 0.17, 1.0),
			"ground_horizon": Color(0.56, 0.51, 0.42, 1.0),
			"sun_color": Color(1.0, 0.91, 0.78, 1.0),
			"sun_energy": 1.22,
			"ambient_energy": 0.68,
			"fog_color": Color(0.64, 0.60, 0.50, 1.0),
			"fog_density": 0.00042,
			"fog_aerial": 0.50,
			"fog_sky": 0.45,
			"fog_sun_scatter": 0.20,
			"tonemap_exposure": 1.02,
			"tonemap_white": 1.20,
			"saturation": 0.84,
			"contrast": 1.07,
			"brightness": 0.99,
			"sun_rotation": Vector3(-30.0, -42.0, 0.0),
			"sun_angular": 1.2,
			"sky_rotation_deg": 210.0,
			"ground_color": Color(0.37, 0.34, 0.26, 1.0),
			"outer_ground": Color(0.30, 0.28, 0.22, 1.0),
			"wall_color": Color(0.41, 0.38, 0.32, 1.0),
			"field_olive": Color(0.40, 0.37, 0.28, 1.0),
			"field_dry": Color(0.48, 0.42, 0.30, 1.0),
			"field_green": Color(0.35, 0.37, 0.27, 1.0),
			"dirt": Color(0.46, 0.39, 0.28, 1.0),
			"mud": Color(0.29, 0.25, 0.18, 1.0),
			"soil_dark": Color(0.21, 0.18, 0.13, 1.0),
			"puddle": Color(0.20, 0.21, 0.20, 1.0),
		}
	return {
		"sky_top": Color(0.26, 0.31, 0.35, 1.0),
		"sky_horizon": Color(0.59, 0.57, 0.51, 1.0),
		"ground_bottom": Color(0.17, 0.17, 0.15, 1.0),
		"ground_horizon": Color(0.45, 0.43, 0.37, 1.0),
		"sun_color": Color(0.94, 0.86, 0.74, 1.0),
		"sun_energy": 1.08,
		"ambient_energy": 0.72,
		"fog_color": Color(0.53, 0.54, 0.51, 1.0),
		"fog_density": 0.00050,
		"fog_aerial": 0.55,
		"fog_sky": 0.46,
		"fog_sun_scatter": 0.14,
		"tonemap_exposure": 1.05,
		"tonemap_white": 1.18,
		"saturation": 0.82,
		"contrast": 1.06,
		"brightness": 0.99,
		"sun_rotation": Vector3(-27.0, -54.0, 0.0),
		"sun_angular": 1.2,
		"sky_rotation_deg": 165.0,
		"ground_color": Color(0.41, 0.42, 0.32, 1.0),
		"outer_ground": Color(0.34, 0.35, 0.27, 1.0),
		"wall_color": Color(0.42, 0.41, 0.36, 1.0),
		"field_olive": Color(0.42, 0.43, 0.31, 1.0),
		"field_dry": Color(0.49, 0.44, 0.32, 1.0),
		"field_green": Color(0.36, 0.40, 0.29, 1.0),
		"dirt": Color(0.47, 0.41, 0.31, 1.0),
		"mud": Color(0.30, 0.27, 0.21, 1.0),
		"soil_dark": Color(0.25, 0.22, 0.16, 1.0),
		"puddle": Color(0.18, 0.20, 0.21, 1.0),
	}


func _build_environment(palette: Dictionary) -> void:
	var weather := _current_weather()
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = palette.get("sun_rotation", Vector3(-27.0, -54.0, 0.0))
	sun.light_color = palette["sun_color"]
	sun.light_energy = float(palette["sun_energy"])
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.13
	sun.directional_shadow_max_distance = 130.0
	sun.directional_shadow_fade_start = 0.85
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 2.0
	sun.light_angular_distance = float(palette.get("sun_angular", 1.2))
	sun.light_volumetric_fog_energy = 1.5
	add_child(sun)

	# Cool overcast fill from the opposite side keeps shaded walls readable.
	var fill := DirectionalLight3D.new()
	fill.name = "SkyFill"
	fill.rotation_degrees = Vector3(-24.0, 142.0, 0.0)
	fill.light_color = Color(0.58, 0.67, 0.78, 1.0)
	fill.light_energy = clampf(0.16 * float(weather.get("ambient_scale", 1.0)), 0.0, 0.22)
	fill.shadow_enabled = false
	fill.light_volumetric_fog_energy = 0.25
	add_child(fill)

	var sky := Sky.new()
	sky.sky_material = _build_sky_material(palette, weather)
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL

	var env := WorldEnvironment.new()
	env.name = "WorldEnvironment"
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.sky_rotation = Vector3(0.0, deg_to_rad(float(palette.get("sky_rotation_deg", 0.0))), 0.0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_sky_contribution = 0.78
	environment.ambient_light_energy = float(palette["ambient_energy"])
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = float(palette.get("tonemap_exposure", 1.04))
	environment.tonemap_white = float(palette.get("tonemap_white", 1.18))
	environment.fog_enabled = true
	environment.fog_light_color = palette["fog_color"]
	environment.fog_light_energy = 0.85
	environment.fog_density = float(palette["fog_density"])
	environment.fog_sky_affect = float(palette.get("fog_sky", 0.48))
	environment.fog_aerial_perspective = float(palette.get("fog_aerial", 0.55))
	environment.fog_sun_scatter = float(palette.get("fog_sun_scatter", 0.16))
	environment.fog_height = 8.0
	environment.fog_height_density = 0.006
	# Forward+ grounded lighting: contact shading in the trenches and around
	# cover, restrained HDR glow for lamps/embers/muzzle flashes and low-density
	# volumetric haze so the sun reads through the overcast air. SSR/SSIL/SDFGI
	# stay off on the reference GPU budget.
	environment.ssao_enabled = false
	environment.ssao_radius = 1.4
	environment.ssao_intensity = 2.2
	environment.ssao_power = 1.5
	environment.ssao_detail = 0.5
	environment.ssao_horizon = 0.06
	environment.ssao_sharpness = 0.98
	environment.ssao_light_affect = 0.25
	environment.ssao_ao_channel_affect = 0.0
	environment.ssil_enabled = false
	environment.ssr_enabled = false
	environment.sdfgi_enabled = false
	environment.glow_enabled = true
	environment.glow_normalized = false
	environment.glow_intensity = 0.45
	environment.glow_strength = 0.9
	environment.glow_bloom = 0.06
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	environment.glow_hdr_threshold = 1.05
	environment.glow_hdr_scale = 2.0
	environment.set_glow_level(0, 0.0)
	environment.set_glow_level(1, 0.3)
	environment.set_glow_level(2, 0.6)
	environment.set_glow_level(3, 0.45)
	environment.set_glow_level(4, 0.25)
	environment.set_glow_level(5, 0.1)
	environment.set_glow_level(6, 0.0)
	environment.volumetric_fog_enabled = true
	environment.volumetric_fog_density = float(weather.get("volumetric_density", 0.0011))
	environment.volumetric_fog_albedo = weather.get("volumetric_albedo", Color(0.78, 0.80, 0.80, 1.0))
	environment.volumetric_fog_emission = Color(0.0, 0.0, 0.0, 1.0)
	environment.volumetric_fog_emission_energy = 0.0
	environment.volumetric_fog_anisotropy = 0.55
	environment.volumetric_fog_length = 1600.0
	environment.volumetric_fog_detail_spread = 1.6
	environment.volumetric_fog_gi_inject = 0.1
	environment.volumetric_fog_ambient_inject = 0.2
	environment.volumetric_fog_sky_affect = 0.35
	environment.volumetric_fog_temporal_reprojection_enabled = true
	environment.volumetric_fog_temporal_reprojection_amount = 0.9
	environment.adjustment_enabled = true
	environment.adjustment_brightness = float(palette.get("brightness", 0.99))
	environment.adjustment_contrast = float(palette.get("contrast", 1.07))
	environment.adjustment_saturation = float(palette.get("saturation", 0.86))
	env.environment = environment
	add_child(env)


func _load_shader(path: String) -> Shader:
	if path == "":
		return null
	if _shader_cache.has(path):
		return _shader_cache[path] as Shader
	var shader: Shader = null
	if ResourceLoader.exists(path):
		var res = load(path)
		if res is Shader:
			shader = res as Shader
	_shader_cache[path] = shader
	return shader


func _scale_color(c: Color, factor: float) -> Color:
	if factor >= 1.0:
		return c.lightened(clampf(factor - 1.0, 0.0, 1.0))
	return c.darkened(clampf(1.0 - factor, 0.0, 1.0))


func _weather_sky_params(preset_id: String) -> Dictionary:
	match preset_id:
		"mud_rain":
			return {
				"cloud_coverage": 0.94,
				"cloud_speed": 0.017,
				"cloud_scale": 2.8,
				"horizon_break": 0.20,
				"sun_glow": 0.24,
				"haze": 0.84,
				"fire_glow": 0.12,
				"fire_azimuth": 206.0,
				"cloud_dark_mul": 0.56,
				"cloud_light_mul": 0.90,
			}
		"dusk_ember":
			return {
				"cloud_coverage": 0.85,
				"cloud_speed": 0.011,
				"cloud_scale": 2.6,
				"horizon_break": 0.46,
				"sun_glow": 0.44,
				"haze": 0.64,
				"fire_glow": 0.52,
				"fire_azimuth": 154.0,
				"cloud_dark_mul": 0.62,
				"cloud_light_mul": 1.02,
			}
		"misty_dawn":
			return {
				"cloud_coverage": 0.90,
				"cloud_speed": 0.007,
				"cloud_scale": 2.7,
				"horizon_break": 0.30,
				"sun_glow": 0.32,
				"haze": 0.90,
				"fire_glow": 0.16,
				"fire_azimuth": 222.0,
				"cloud_dark_mul": 0.64,
				"cloud_light_mul": 0.94,
			}
		_:
			return {
				"cloud_coverage": 0.80,
				"cloud_speed": 0.009,
				"cloud_scale": 2.4,
				"horizon_break": 0.46,
				"sun_glow": 0.50,
				"haze": 0.62,
				"fire_glow": 0.24,
				"fire_azimuth": 198.0,
				"cloud_dark_mul": 0.68,
				"cloud_light_mul": 0.98,
			}


func _build_sky_material(palette: Dictionary, weather: Dictionary) -> Material:
	var shader := _load_shader(SKY_SHADER_PATH)
	if shader != null:
		var preset_id := str(weather.get("id", palette.get("weather_id", "overcast_dawn")))
		var params := _weather_sky_params(preset_id)
		var sky_top: Color = palette.get("sky_top", Color(0.27, 0.33, 0.39, 1.0))
		var sky_horizon: Color = palette.get("sky_horizon", Color(0.64, 0.61, 0.54, 1.0))
		var fog_color: Color = palette.get("fog_color", Color(0.56, 0.57, 0.54, 1.0))
		var sun_color: Color = palette.get("sun_color", Color(0.96, 0.88, 0.76, 1.0))
		var cloud_dark := _scale_color(sky_top.lerp(fog_color, 0.18), float(params.get("cloud_dark_mul", 0.7)))
		var cloud_light := _scale_color(sky_horizon.lightened(0.20).lerp(sun_color, 0.15), float(params.get("cloud_light_mul", 1.0)))
		var break_col := sky_horizon.lerp(sun_color, 0.44).lightened(0.10)
		var fire_col := sun_color.lerp(Color(0.88, 0.34, 0.16, 1.0), 0.72).darkened(0.04)
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("sky_top_color", sky_top)
		mat.set_shader_parameter("sky_horizon_color", sky_horizon)
		mat.set_shader_parameter("ground_bottom_color", palette.get("ground_bottom", Color(0.20, 0.20, 0.18, 1.0)))
		mat.set_shader_parameter("ground_horizon_color", palette.get("ground_horizon", Color(0.50, 0.48, 0.42, 1.0)))
		mat.set_shader_parameter("cloud_dark_color", cloud_dark)
		mat.set_shader_parameter("cloud_light_color", cloud_light)
		mat.set_shader_parameter("horizon_break_color", break_col)
		mat.set_shader_parameter("fire_glow_color", fire_col)
		mat.set_shader_parameter("cloud_coverage", float(params.get("cloud_coverage", 0.78)))
		mat.set_shader_parameter("cloud_speed", float(params.get("cloud_speed", 0.011)))
		mat.set_shader_parameter("cloud_scale", float(params.get("cloud_scale", 2.3)))
		mat.set_shader_parameter("horizon_break", float(params.get("horizon_break", 0.45)))
		mat.set_shader_parameter("sun_glow", float(params.get("sun_glow", 0.55)))
		mat.set_shader_parameter("haze_amount", float(params.get("haze", 0.55)))
		mat.set_shader_parameter("fire_glow_strength", float(params.get("fire_glow", 0.28)))
		mat.set_shader_parameter("fire_azimuth_deg", float(params.get("fire_azimuth", 198.0)))
		_sky_material = mat
		return mat
	# Graceful fallback if the sky shader is unavailable: panorama texture first,
	# then the procedural palette sky.
	var sky_tex := _load_texture("sky_overcast")
	if sky_tex != null:
		var panorama := PanoramaSkyMaterial.new()
		panorama.panorama = sky_tex
		panorama.energy_multiplier = 1.0
		return panorama
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = palette["sky_top"]
	sky_mat.sky_horizon_color = palette["sky_horizon"]
	sky_mat.sky_curve = 0.12
	sky_mat.ground_bottom_color = palette["ground_bottom"]
	sky_mat.ground_horizon_color = palette["ground_horizon"]
	sky_mat.ground_curve = 0.08
	sky_mat.sun_angle_max = 14.0
	sky_mat.sun_curve = 0.14
	return sky_mat


func _forest_amount_for_site() -> float:
	var profile := str(_layout.get("site_profile", ""))
	match profile:
		"farmstead":
			return 0.62
		"village":
			return 0.26
		"strongpoint":
			return 0.10
		"depot":
			return 0.08
		_:
			return 0.22


func _env_terrain_tint(color: Color, strength: float = 0.86) -> Color:
	return color.lerp(Color(0.94, 0.99, 0.88, 1.0), clampf(strength, 0.0, 1.0))


func _terrain_material(grass_tint: Color, mud_tint: Color, dirt_tint: Color, rock_tint: Color, distance_tint: Color, wetness: float, mud_amount: float = 0.34, puddle_amount: float = 0.10, outer_grass: float = 0.0, detail_scale: float = 0.25, normal_strength: float = 0.9, forest_amount: float = -1.0, env_dim: float = 1.0, overlay_mode: float = 0.0, overlay_layer: float = 1.0) -> Material:
	var shader := _load_shader(TERRAIN_SHADER_PATH)
	if shader == null:
		return _textured_material("ground_grass", grass_tint, Vector2(1.0, 1.0), 0.94, 0.0, normal_strength)
	var wet := clampf(wetness, 0.0, 1.0)
	var effective_forest := _forest_amount_for_site() if forest_amount < 0.0 else clampf(forest_amount, 0.0, 1.0)
	var dim := clampf(env_dim, 0.3, 1.2)
	var key := "terrain|%s|%s|%s|%s|%s|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f|%.1f|%.1f" % [
		grass_tint.to_html(true), mud_tint.to_html(true), dirt_tint.to_html(true),
		rock_tint.to_html(true), distance_tint.to_html(true), wet, mud_amount,
		puddle_amount, outer_grass, detail_scale, normal_strength, effective_forest, dim,
		overlay_mode, overlay_layer,
	]
	if _material_cache.has(key):
		return _material_cache[key] as Material
	var mat := ShaderMaterial.new()
	mat.shader = shader
	_apply_terrain_shader_params(
		mat, grass_tint, mud_tint, dirt_tint, rock_tint, distance_tint, wet,
		mud_amount, puddle_amount, outer_grass, detail_scale, normal_strength,
		effective_forest, dim
	)
	mat.set_shader_parameter("overlay_mode", overlay_mode)
	mat.set_shader_parameter("overlay_layer", overlay_layer)
	_material_cache[key] = mat
	return mat


func _apply_terrain_shader_params(mat: ShaderMaterial, grass_tint: Color, mud_tint: Color, dirt_tint: Color, rock_tint: Color, distance_tint: Color, wetness: float, mud_amount: float, puddle_amount: float, outer_grass: float, detail_scale: float, normal_strength: float, effective_forest: float, dim: float, tint_lift: float = 0.86) -> void:
	var wet := clampf(wetness, 0.0, 1.0)
	var grass_set: Dictionary = WorldAssetLibraryScript.map_set_for_role("grass")
	var mud_set: Dictionary = WorldAssetLibraryScript.map_set_for_role("mud")
	var dirt_set: Dictionary = WorldAssetLibraryScript.map_set_for_role("dirt")
	var rock_set: Dictionary = WorldAssetLibraryScript.map_set_for_role("rock")
	var forest_set: Dictionary = WorldAssetLibraryScript.map_set_for_role("forest_floor")
	var has_env := bool(grass_set.get("complete", false)) and bool(mud_set.get("complete", false)) and bool(dirt_set.get("complete", false))
	var has_rock := bool(rock_set.get("complete", false))
	var has_forest := bool(forest_set.get("complete", false))
	mat.set_shader_parameter("grass_tint", _scale_color(_env_terrain_tint(grass_tint, tint_lift), dim) if has_env else grass_tint)
	mat.set_shader_parameter("mud_tint", _scale_color(_env_terrain_tint(mud_tint, tint_lift), dim) if has_env else mud_tint)
	mat.set_shader_parameter("dirt_tint", _scale_color(_env_terrain_tint(dirt_tint, tint_lift), dim) if has_env else dirt_tint)
	mat.set_shader_parameter("rock_tint", _scale_color(_env_terrain_tint(rock_tint, tint_lift), dim) if has_env else rock_tint)
	mat.set_shader_parameter("forest_tint", _scale_color(_env_terrain_tint(Color(0.34, 0.31, 0.24, 1.0), tint_lift), dim) if has_env else Color(0.34, 0.31, 0.24, 1.0))
	mat.set_shader_parameter("distance_tint", distance_tint)
	var rain := 1.0 if int(_current_weather().get("rain_amount", 0)) > 0 else 0.0
	mat.set_shader_parameter("detail_scale", detail_scale)
	mat.set_shader_parameter("macro_scale", 0.041)
	mat.set_shader_parameter("macro_contrast", 0.16)
	mat.set_shader_parameter("mud_amount", clampf(mud_amount, 0.0, 1.0))
	mat.set_shader_parameter("puddle_amount", clampf(puddle_amount + wet * 0.10, 0.0, 0.6))
	mat.set_shader_parameter("wetness", wet)
	mat.set_shader_parameter("rain_exposure", rain)
	mat.set_shader_parameter("normal_strength", normal_strength)
	mat.set_shader_parameter("outer_grass", clampf(outer_grass, 0.0, 1.0))
	mat.set_shader_parameter("forest_amount", effective_forest)
	mat.set_shader_parameter("env_maps", 1.0 if has_env else 0.0)
	mat.set_shader_parameter("has_rock", 1.0 if has_rock else 0.0)
	if has_env:
		mat.set_shader_parameter("has_textures", 1.0)
		mat.set_shader_parameter("grass_albedo", grass_set["albedo"])
		mat.set_shader_parameter("mud_albedo", mud_set["albedo"])
		mat.set_shader_parameter("dirt_albedo", dirt_set["albedo"])
		mat.set_shader_parameter("has_normals", 1.0)
		mat.set_shader_parameter("grass_normal", grass_set["normal"])
		mat.set_shader_parameter("mud_normal", mud_set["normal"])
		mat.set_shader_parameter("dirt_normal", dirt_set["normal"])
		mat.set_shader_parameter("has_roughness", 1.0)
		mat.set_shader_parameter("grass_roughness", grass_set["roughness"])
		mat.set_shader_parameter("mud_roughness", mud_set["roughness"])
		mat.set_shader_parameter("dirt_roughness", dirt_set["roughness"])
		mat.set_shader_parameter("has_ao", 1.0)
		mat.set_shader_parameter("grass_ao", grass_set["ao"])
		mat.set_shader_parameter("mud_ao", mud_set["ao"])
		mat.set_shader_parameter("dirt_ao", dirt_set["ao"])
	else:
		var grass_tex := _load_texture("ground_grass")
		var mud_tex := _load_texture("ground_mud")
		var dirt_tex := _load_texture("ground_dirt")
		var has_tex := grass_tex != null and mud_tex != null and dirt_tex != null
		mat.set_shader_parameter("has_textures", 1.0 if has_tex else 0.0)
		if has_tex:
			mat.set_shader_parameter("grass_albedo", grass_tex)
			mat.set_shader_parameter("mud_albedo", mud_tex)
			mat.set_shader_parameter("dirt_albedo", dirt_tex)
		var grass_n := _load_texture("ground_grass_n")
		var mud_n := _load_texture("ground_mud_n")
		var dirt_n := _load_texture("ground_dirt_n")
		var has_normals := grass_n != null and mud_n != null and dirt_n != null
		mat.set_shader_parameter("has_normals", 1.0 if has_normals else 0.0)
		if has_normals:
			mat.set_shader_parameter("grass_normal", grass_n)
			mat.set_shader_parameter("mud_normal", mud_n)
			mat.set_shader_parameter("dirt_normal", dirt_n)
		var grass_r := _load_texture("ground_grass_r")
		var mud_r := _load_texture("ground_mud_r")
		var dirt_r := _load_texture("ground_dirt_r")
		var has_roughness := grass_r != null and mud_r != null and dirt_r != null
		mat.set_shader_parameter("has_roughness", 1.0 if has_roughness else 0.0)
		if has_roughness:
			mat.set_shader_parameter("grass_roughness", grass_r)
			mat.set_shader_parameter("mud_roughness", mud_r)
			mat.set_shader_parameter("dirt_roughness", dirt_r)
		var grass_ao := _load_texture("ground_grass_ao")
		var mud_ao := _load_texture("ground_mud_ao")
		var dirt_ao := _load_texture("ground_dirt_ao")
		var has_ao := grass_ao != null and mud_ao != null and dirt_ao != null
		mat.set_shader_parameter("has_ao", 1.0 if has_ao else 0.0)
		if has_ao:
			mat.set_shader_parameter("grass_ao", grass_ao)
			mat.set_shader_parameter("mud_ao", mud_ao)
			mat.set_shader_parameter("dirt_ao", dirt_ao)
	mat.set_shader_parameter("has_forest", 1.0 if has_forest else 0.0)
	if has_forest:
		mat.set_shader_parameter("forest_albedo", forest_set["albedo"])
		mat.set_shader_parameter("forest_normal", forest_set["normal"])
		mat.set_shader_parameter("forest_roughness", forest_set["roughness"])
		mat.set_shader_parameter("forest_ao", forest_set["ao"])
	if has_rock:
		mat.set_shader_parameter("rock_albedo", rock_set["albedo"])
		mat.set_shader_parameter("rock_normal", rock_set["normal"])
		mat.set_shader_parameter("rock_roughness", rock_set["roughness"])
		mat.set_shader_parameter("rock_ao", rock_set["ao"])


func _ground_patch_material(kind: String, color: Color) -> Material:
	var palette: Dictionary = _world_palette
	if palette.is_empty():
		palette = _environment_palette("wwii")
	var wet := _weather_wetness()
	var mud: Color = palette.get("mud", Color(0.27, 0.24, 0.19, 1.0))
	var dirt: Color = palette.get("dirt", Color(0.45, 0.38, 0.29, 1.0))
	var wall: Color = palette.get("wall_color", Color(0.40, 0.39, 0.35, 1.0))
	var fog: Color = palette.get("fog_color", Color(0.56, 0.57, 0.54, 1.0))
	var shader := _load_shader(GROUND_PATCH_SHADER_PATH)
	var single_kind := kind == "ground_gravel" or kind == "ground_cobble" or kind == "gravel" or kind == "cobble"
	var grass_tint := color
	var mud_tint := mud
	var dirt_tint := dirt
	var mud_amount := 0.30
	var puddle_amount := 0.10
	var effective_forest := _forest_amount_for_site()
	var dim := 1.0
	var single_tint := color
	var single_role := ""
	var tint_lift := 0.64
	if single_kind:
		single_role = "cobble" if (kind == "ground_cobble" or kind == "cobble") else "gravel"
		single_tint = color.lerp(Color(0.94, 0.92, 0.86, 1.0), 0.42)
	elif kind == "ground_mud":
		grass_tint = color
		mud_tint = color.darkened(0.06)
		mud_amount = 0.92
		puddle_amount = 0.16
		effective_forest = 0.0
		dim = 0.84
		tint_lift = 0.56
	elif kind == "ground_grass":
		grass_tint = color
		mud_amount = 0.30
		effective_forest = _forest_amount_for_site() * 0.5
		tint_lift = 0.68
	elif kind == "ground_dirt":
		grass_tint = color
		mud_tint = mud
		dirt_tint = color
		mud_amount = 0.56
		effective_forest = 0.0
		dim = 0.78
		tint_lift = 0.54
	elif kind == "ground_road":
		grass_tint = color.lerp(mud, 0.16)
		mud_tint = color.darkened(0.20)
		dirt_tint = color
		mud_amount = 0.84
		puddle_amount = 0.12
		effective_forest = 0.0
		dim = 1.0
		tint_lift = 0.26
	else:
		effective_forest = 0.06
		dim = 0.88
	var key := "patch|%s|%s|%s|%s|%s|%s|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f|%s|%s" % [
		kind, grass_tint.to_html(true), mud_tint.to_html(true), dirt_tint.to_html(true),
		wall.to_html(true), fog.to_html(true), wet, mud_amount, puddle_amount, 0.0,
		0.25, 0.9, effective_forest, dim, single_role, single_tint.to_html(true),
	]
	if _material_cache.has(key):
		return _material_cache[key] as Material
	var mat := ShaderMaterial.new()
	if shader == null:
		mat.shader = _load_shader(TERRAIN_SHADER_PATH)
	else:
		mat.shader = shader
	_apply_terrain_shader_params(
		mat, grass_tint, mud_tint, dirt_tint, wall, fog, wet,
		mud_amount, puddle_amount, 0.0, 0.25, 0.9, effective_forest, dim, tint_lift
	)
	if shader != null:
		mat.set_shader_parameter("patch_opacity", 1.0)
		mat.set_shader_parameter("edge_noise_scale", 0.37)
		mat.set_shader_parameter("single_mode", 1.0 if single_kind else 0.0)
		mat.set_shader_parameter("single_tint", single_tint)
		mat.set_shader_parameter("single_scale", 0.34 if single_role == "cobble" else 0.30)
		mat.set_shader_parameter("single_roughness_scale", 0.95 if single_role == "cobble" else 1.0)
		var has_single := false
		if single_kind:
			var single_maps: Dictionary = WorldAssetLibraryScript.map_set_for_role(single_role)
			if bool(single_maps.get("complete", false)):
				has_single = true
				mat.set_shader_parameter("single_albedo", single_maps["albedo"])
				mat.set_shader_parameter("single_normal", single_maps["normal"])
				mat.set_shader_parameter("single_roughness", single_maps["roughness"])
				mat.set_shader_parameter("single_ao", single_maps["ao"])
		mat.set_shader_parameter("has_single", 1.0 if has_single else 0.0)
	mat.render_priority = -1
	_material_cache[key] = mat
	return mat


func _water_material(tint: Color, murk: float = 0.35, opacity: float = 0.82, ripple_strength: float = 0.45, detail_scale: float = 0.35, flow_x: float = 0.045, flow_z: float = 0.02) -> Material:
	var shader := _load_shader(WATER_SHADER_PATH)
	if shader == null:
		var fallback_scale := maxf(0.5, detail_scale * 4.0)
		return _textured_material("water", tint, Vector2(fallback_scale, fallback_scale), 0.09, 0.07)
	var wet := _weather_wetness()
	var rain := 1.0 if int(_current_weather().get("rain_amount", 0)) > 0 else 0.0
	var palette: Dictionary = _world_palette
	if palette.is_empty():
		palette = _environment_palette("wwii")
	var key := "water|%s|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f" % [
		tint.to_html(true), murk, opacity, ripple_strength, detail_scale,
		flow_x, flow_z, wet, float(rain), 0.75,
	]
	if _material_cache.has(key):
		return _material_cache[key] as Material
	var mat := ShaderMaterial.new()
	mat.shader = shader
	var fog: Color = palette.get("fog_color", Color(0.56, 0.57, 0.54, 1.0))
	var sky_top: Color = palette.get("sky_top", Color(0.27, 0.33, 0.39, 1.0))
	var mud: Color = palette.get("mud", Color(0.27, 0.24, 0.19, 1.0))
	mat.set_shader_parameter("shallow_color", tint.lerp(fog, 0.30).lightened(0.06))
	mat.set_shader_parameter("deep_color", mud.darkened(0.34).lerp(tint.darkened(0.20), 0.48))
	mat.set_shader_parameter("sky_reflection_tint", sky_top.lerp(fog, 0.42).lightened(0.05))
	mat.set_shader_parameter("mud_tint", mud.lightened(0.08))
	mat.set_shader_parameter("detail_scale", detail_scale)
	mat.set_shader_parameter("opacity", clampf(opacity, 0.3, 1.0))
	mat.set_shader_parameter("ripple_strength", clampf(ripple_strength, 0.0, 1.0))
	mat.set_shader_parameter("ripple_speed", 0.18)
	mat.set_shader_parameter("normal_strength", 0.24)
	mat.render_priority = 1
	mat.set_shader_parameter("wetness", wet)
	mat.set_shader_parameter("rain_ripples", rain)
	mat.set_shader_parameter("flow_x", flow_x)
	mat.set_shader_parameter("flow_z", flow_z)
	mat.set_shader_parameter("murk", clampf(murk, 0.0, 1.0))
	var alb_tex := _load_texture("water")
	var norm_tex := _load_texture("water_n")
	mat.set_shader_parameter("has_textures", 1.0 if alb_tex != null else 0.0)
	mat.set_shader_parameter("has_normals", 1.0 if norm_tex != null else 0.0)
	if alb_tex != null:
		mat.set_shader_parameter("water_albedo", alb_tex)
	if norm_tex != null:
		mat.set_shader_parameter("water_normal", norm_tex)
	var rough_tex := _load_texture("water_r")
	mat.set_shader_parameter("has_roughness", 1.0 if rough_tex != null else 0.0)
	if rough_tex != null:
		mat.set_shader_parameter("water_roughness", rough_tex)
	_material_cache[key] = mat
	return mat


static var _outer_terrain_mesh_cache: Dictionary = {}
static var _playable_terrain_mesh_cache: Dictionary = {}
static var _playable_terrain_shape_cache: Dictionary = {}
static var _conform_rect_cache: Dictionary = {}
static var _conform_ellipse_cache: Dictionary = {}
static var _conform_ribbon_cache: Dictionary = {}


func _outer_relative_relief(x: float, z: float) -> float:
	var inner := maxf(absf(x), absf(z))
	var flat := _map_half_extent + 8.0
	var outer := maxf(_map_outer_extent, flat + 24.0)
	var rolling := sin(x * 0.011 + 1.3) * cos(z * 0.009 - 0.4) * 3.0 + sin((x + z) * 0.007 + 2.1) * 1.8 + sin(x * 0.023 - z * 0.017 + 0.8) * 0.6
	var low := smoothstep(flat, flat + 40.0, inner) * (2.0 + rolling * 0.55)
	var mid := smoothstep(flat + 30.0, flat + 130.0, inner) * (5.5 + rolling * 0.95)
	var high := smoothstep(flat + 120.0, outer - 8.0, inner) * (14.0 + sin(x * 0.008 + z * 0.006) * 4.0 + rolling * 1.6)
	var north := (1.0 - smoothstep(-outer, -outer + 140.0, z)) * (9.0 + sin(x * 0.009 + 0.7) * 3.0)
	var south := smoothstep(outer - 160.0, outer - 8.0, z) * (4.0 + sin(x * 0.008) * 1.5)
	return maxf(0.0, low + mid + high + north + south)


func _outer_terrain_height(x: float, z: float) -> float:
	var half := _map_half_extent
	var inner := maxf(absf(x), absf(z))
	if inner <= half:
		# Slight skirt under the detailed playable heightfield avoids z-fighting
		# while staying exact at the +-512 m seam.
		var drop := 0.25 * (1.0 - smoothstep(half - 16.0, half, inner))
		return _terrain_height(x, z) - drop
	var qx := clampf(x, -half, half)
	var qz := clampf(z, -half, half)
	var edge := _terrain_height(qx, qz)
	return edge + _outer_relative_relief(x, z)


func _build_outer_terrain(palette: Dictionary) -> MeshInstance3D:
	var existing := get_node_or_null("OuterTerrain") as MeshInstance3D
	if existing != null:
		return existing
	if _layout.is_empty():
		_ensure_layout()
	var extent := _map_outer_extent
	var step := _map_outer_step
	var cache_key := "%.2f|%.2f|%s" % [extent, step, _terrain_signature()]
	var mesh: ArrayMesh = null
	if _outer_terrain_mesh_cache.has(cache_key):
		mesh = _outer_terrain_mesh_cache[cache_key] as ArrayMesh
	else:
		var steps := maxi(4, int(round(extent * 2.0 / step)))
		var heights: Array = []
		for iz in range(steps + 1):
			var z := -extent + float(iz) * step
			for ix in range(steps + 1):
				var x := -extent + float(ix) * step
				heights.append(_outer_terrain_height(x, z))
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for iz in range(steps + 1):
			var z2 := -extent + float(iz) * step
			for ix in range(steps + 1):
				var x2 := -extent + float(ix) * step
				var idx := iz * (steps + 1) + ix
				var ix0 := maxi(0, ix - 1)
				var ix1 := mini(steps, ix + 1)
				var iz0 := maxi(0, iz - 1)
				var iz1 := mini(steps, iz + 1)
				var span_x := float(ix1 - ix0) * step
				var span_z := float(iz1 - iz0) * step
				var slope_x := (float(heights[iz * (steps + 1) + ix0]) - float(heights[iz * (steps + 1) + ix1])) / maxf(0.001, span_x)
				var slope_z := (float(heights[iz0 * (steps + 1) + ix]) - float(heights[iz1 * (steps + 1) + ix])) / maxf(0.001, span_z)
				st.set_normal(Vector3(slope_x, 1.0, slope_z).normalized())
				st.set_uv(Vector2(x2, z2) / 8.0)
				st.add_vertex(Vector3(x2, float(heights[idx]), z2))
		var half_playable := float(_layout.get("half_extent", _map_half_extent)) if not _layout.is_empty() else _map_half_extent
		for iz in range(steps):
			var cz0 := -extent + float(iz) * step
			var cz1 := cz0 + step
			for ix in range(steps):
				var cx0 := -extent + float(ix) * step
				var cx1 := cx0 + step
				if cx0 >= -half_playable - 0.01 and cx1 <= half_playable + 0.01 and cz0 >= -half_playable - 0.01 and cz1 <= half_playable + 0.01:
					continue
				var i0 := iz * (steps + 1) + ix
				var i1 := i0 + 1
				var i2 := i0 + (steps + 1)
				var i3 := i2 + 1
				st.add_index(i0)
				st.add_index(i1)
				st.add_index(i2)
				st.add_index(i1)
				st.add_index(i3)
				st.add_index(i2)
		st.generate_tangents()
		mesh = st.commit()
		_outer_terrain_mesh_cache[cache_key] = mesh
	var outer_mat := _terrain_material(
		palette["outer_ground"], palette["mud"], palette["dirt"], palette["wall_color"],
		palette["fog_color"], _weather_wetness(), 0.24, 0.10, 0.85, 0.25, 0.8
	)
	var mi := MeshInstance3D.new()
	mi.name = "OuterTerrain"
	mi.mesh = mesh
	mi.material_override = outer_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var body := StaticBody3D.new()
	body.name = "OuterTerrainBody"
	var col := CollisionShape3D.new()
	col.shape = mesh.create_trimesh_shape()
	body.add_child(col)
	add_child(body)
	return mi


func _load_texture(tex_name: String) -> Texture2D:
	if tex_name == "":
		return null
	if _texture_cache.has(tex_name):
		return _texture_cache[tex_name] as Texture2D
	var tex: Texture2D = null
	var path := TEXTURE_DIR + tex_name + ".png"
	if ResourceLoader.exists(path):
		var res = load(path)
		if res is Texture2D:
			tex = res as Texture2D
	_texture_cache[tex_name] = tex
	return tex


func _bind_pbr_companion_maps(mat: StandardMaterial3D, tex_key: String) -> void:
	if mat == null or tex_key == "":
		return
	var rough_tex := _load_texture(tex_key + "_r")
	if rough_tex != null:
		mat.roughness_texture = rough_tex
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	var ao_tex := _load_texture(tex_key + "_ao")
	if ao_tex != null:
		mat.ao_enabled = true
		mat.ao_texture = ao_tex
		mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		mat.ao_light_affect = 0.32
	var metal_tex := _load_texture(tex_key + "_m")
	if metal_tex != null:
		mat.metallic_texture = metal_tex
		mat.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED


func _material_recipe(mat_name: String) -> Dictionary:
	match mat_name:
		"wood", "wood_light", "wood_dark", "wood_red", "plank", "bark":
			return {"tex": "wood", "rough": 0.87, "metal": 0.0, "normal": 0.85, "uv": 1.0, "wet": 0.10}
		"steel", "steel_dark", "steel_light", "chrome", "brass", "copper", "barrel_green", "metal_rust":
			var rust := "rust" in mat_name
			return {
				"tex": "metal",
				"rough": 0.74 if rust else 0.56,
				"metal": 0.16 if rust else 0.42,
				"normal": 0.8,
				"uv": 1.0,
				"wet": 0.06,
			}
		"plaster", "plaster_dark":
			return {"tex": "plaster", "rough": 0.93, "metal": 0.0, "normal": 0.9, "uv": 1.0, "wet": 0.12}
		"brick", "brick_dark":
			return {"tex": "brick", "rough": 0.94, "metal": 0.0, "normal": 1.0, "uv": 1.0, "wet": 0.12}
		"concrete", "concrete_dark":
			return {"tex": "concrete", "rough": 0.90, "metal": 0.0, "normal": 0.9, "uv": 1.0, "wet": 0.12}
		"roof", "roof_dark":
			return {"tex": "roof", "rough": 0.78, "metal": 0.08, "normal": 1.0, "uv": 1.25, "wet": 0.10}
		"rock", "rock_dark", "stone", "stone_dark":
			return {"tex": "rock", "rough": 0.93, "metal": 0.0, "normal": 1.0, "uv": 1.0, "wet": 0.12}
		"pine", "pine_dark", "moss", "grass":
			return {"tex": "foliage", "rough": 0.92, "metal": 0.0, "normal": 0.8, "uv": 1.15, "wet": 0.05}
		"straw", "straw_dark":
			return {"tex": "fabric", "rough": 0.95, "metal": 0.0, "normal": 0.55, "uv": 1.5, "wet": 0.05}
		"uniform_ally", "uniform_ally_dark", "uniform_enemy", "uniform_enemy_dark", "uniform_officer", "sleeve_ally", "sleeve_enemy":
			return {"tex": "char_wool", "rough": 0.92, "metal": 0.0, "normal": 0.85, "uv": 3.6, "wet": 0.10}
		"cloth_olive", "cloth_red":
			return {"tex": "char_wool", "rough": 0.93, "metal": 0.0, "normal": 0.70, "uv": 4.4, "wet": 0.08}
		"helmet_ally", "helmet_enemy", "helmet_rim":
			return {"tex": "char_helmet_paint", "rough": 0.78, "metal": 0.35, "normal": 0.75, "uv": 3.2, "wet": 0.10}
		"skin", "skin_dark":
			return {"tex": "char_skin", "rough": 0.72, "metal": 0.0, "normal": 0.55, "uv": 3.0, "wet": 0.0}
		"leather", "leather_dark", "glove", "glove_enemy":
			return {"tex": "char_leather", "rough": 0.74, "metal": 0.0, "normal": 0.9, "uv": 4.0, "wet": 0.06}
		"sandbag", "sandbag_dark":
			return {"tex": "fabric", "rough": 0.90, "metal": 0.0, "normal": 0.55, "uv": 1.0, "wet": 0.05}
		"canvas", "canvas_dark", "gear", "gear_dark":
			return {"tex": "char_canvas", "rough": 0.94, "metal": 0.0, "normal": 0.9, "uv": 4.0, "wet": 0.08}
		"cloth_white":
			return {"tex": "", "rough": 0.48, "metal": 0.0, "normal": 0.0, "uv": 1.0, "wet": 0.0}
		"earth", "earth_dark":
			return {"tex": "ground_mud", "rough": 0.95, "metal": 0.0, "normal": 0.85, "uv": 1.0, "wet": 0.14}
		"charred":
			return {"tex": "ground_dirt", "rough": 0.96, "metal": 0.0, "normal": 0.8, "uv": 1.0, "wet": 0.05}
		"lamp_green", "lamp_red", "ember":
			return {"tex": "", "rough": 0.34, "metal": 0.0, "normal": 0.0, "uv": 1.0, "wet": 0.0, "emission": 0.55}
		"glass_dark", "lens_amber":
			return {"tex": "", "rough": 0.18, "metal": 0.18, "normal": 0.0, "uv": 1.0, "wet": 0.0}
		_:
			return {}


func _env_role_for_kind(kind: String) -> String:
	match kind:
		"ground_grass":
			return "grass"
		"ground_mud":
			return "mud"
		"ground_dirt":
			return "dirt"
		"ground_gravel":
			return "gravel"
		"ground_cobble":
			return "cobble"
		"cobble":
			return "cobble"
		"gravel":
			return "gravel"
		"water":
			return ""
	return WorldAssetLibraryScript.role_for_world_texture(kind)


func _bind_environment_pbr_maps(mat: StandardMaterial3D, role: String, tint_color: Color, normal_scale: float, tint_strength: float = 0.86) -> bool:
	if mat == null or role == "":
		return false
	var maps: Dictionary = WorldAssetLibraryScript.map_set_for_role(role)
	if not bool(maps.get("complete", false)):
		return false
	var near_white := Color(0.97, 0.96, 0.92, 1.0)
	mat.albedo_color = tint_color.lerp(near_white, clampf(tint_strength, 0.0, 1.0))
	mat.albedo_texture = maps["albedo"] as Texture2D
	mat.normal_enabled = true
	mat.normal_texture = maps["normal"] as Texture2D
	mat.normal_scale = normal_scale
	mat.roughness_texture = maps["roughness"] as Texture2D
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.ao_enabled = true
	mat.ao_texture = maps["ao"] as Texture2D
	mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.ao_light_affect = 0.32
	var metal_map: Variant = maps.get("metallic", null)
	if metal_map is Texture2D:
		mat.metallic_texture = metal_map as Texture2D
		mat.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return true


func _env_role_grade(role: String) -> Color:
	match role:
		"dirt", "gravel":
			return Color(0.84, 0.82, 0.78, 1.0)
		"mud":
			return Color(0.80, 0.79, 0.76, 1.0)
		"brick":
			return Color(0.82, 0.86, 0.84, 1.0)
		"roof":
			return Color(0.92, 0.92, 0.92, 1.0)
		"metal":
			return Color(0.88, 0.90, 0.90, 1.0)
		"concrete":
			return Color(0.90, 0.89, 0.86, 1.0)
		"wood":
			return Color(0.90, 0.88, 0.84, 1.0)
		"foliage", "forest_floor":
			return Color(0.90, 0.92, 0.86, 1.0)
		_:
			return Color(1.0, 1.0, 1.0, 1.0)


func _triplanar_environment_material(kind: String, tint: Color, world_scale: float = 0.45, roughness: float = 0.94, metallic: float = 0.0, normal_scale: float = 0.9, tint_strength: float = 0.86) -> StandardMaterial3D:
	var role := _env_role_for_kind(kind)
	if role == "":
		role = kind
	var wet := _weather_wetness()
	var key := "tri|%s|%s|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f" % [role, tint.to_html(true), world_scale, roughness, metallic, normal_scale, wet, tint_strength]
	if _material_cache.has(key):
		return _material_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = clampf(roughness - wet * 0.10, 0.05, 1.0)
	mat.metallic = metallic
	mat.metallic_specular = 0.42 + wet * 0.06
	if not _bind_environment_pbr_maps(mat, role, tint, normal_scale, tint_strength):
		# Graceful fallback to the procedural world material if env maps vanish.
		mat.albedo_texture = _load_texture(kind)
		if mat.albedo_texture != null:
			mat.normal_enabled = true
			mat.normal_texture = _load_texture(kind + "_n")
			_bind_pbr_companion_maps(mat, kind)
	else:
		var grade := _env_role_grade(role)
		mat.albedo_color = Color(mat.albedo_color.r * grade.r, mat.albedo_color.g * grade.g, mat.albedo_color.b * grade.b, mat.albedo_color.a)
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3(world_scale, world_scale, world_scale)
	mat.uv1_triplanar_sharpness = 2.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material_cache[key] = mat
	return mat


func _world_material(source: StandardMaterial3D) -> StandardMaterial3D:
	if source == null:
		return null
	var mat_name := str(source.resource_name)
	var wet := _weather_wetness()
	var cache_key := "world|%s|%.2f" % [mat_name, wet]
	if _material_cache.has(cache_key):
		return _material_cache[cache_key] as StandardMaterial3D
	var recipe := _material_recipe(mat_name)
	if recipe.is_empty():
		return source
	var mat := StandardMaterial3D.new()
	mat.resource_name = mat_name
	var wet_sens := float(recipe.get("wet", 0.10))
	mat.albedo_color = source.albedo_color.darkened(wet * wet_sens * 0.55)
	mat.roughness = clampf(float(recipe.get("rough", 0.9)) - wet * wet_sens, 0.05, 1.0)
	mat.metallic = float(recipe.get("metal", 0.0))
	mat.metallic_specular = 0.42 + wet * wet_sens * 0.8
	var tex_key := str(recipe.get("tex", ""))
	if tex_key != "":
		var env_role: String = WorldAssetLibraryScript.role_for_world_texture(tex_key)
		var uv_factor := float(recipe.get("uv", 1.0))
		var bound_env := _bind_environment_pbr_maps(mat, env_role, mat.albedo_color, float(recipe.get("normal", 0.8)), 0.84)
		if bound_env:
			mat.uv1_scale = Vector3(uv_factor, uv_factor, 1.0)
		else:
			var tex := _load_texture(tex_key)
			if tex != null:
				mat.albedo_texture = tex
				mat.uv1_scale = Vector3(uv_factor, uv_factor, 1.0)
				mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				var normal_tex := _load_texture(tex_key + "_n")
				if normal_tex != null:
					mat.normal_enabled = true
					mat.normal_texture = normal_tex
					mat.normal_scale = float(recipe.get("normal", 0.8))
				_bind_pbr_companion_maps(mat, tex_key)
	if recipe.has("emission"):
		mat.emission_enabled = true
		mat.emission = source.albedo_color
		mat.emission_energy_multiplier = float(recipe["emission"])
	_material_cache[cache_key] = mat
	return mat


func _prepared_scatter_proxy(model_name: String, style: String = "hedge") -> Mesh:
	var cache_key := "%s|%s" % [model_name, style]
	if _scatter_proxy_cache.has(cache_key):
		return _scatter_proxy_cache[cache_key] as Mesh
	var base := _prepared_model_mesh(model_name) as ArrayMesh
	var proxy: Mesh = WorldAssetLibraryScript.proxy_mesh_for_base(base, style)
	if proxy == null:
		proxy = base
	_scatter_proxy_cache[cache_key] = proxy
	return proxy


func _prepared_model_mesh(model_name: String) -> Mesh:
	if _prepared_mesh_cache.has(model_name):
		return _prepared_mesh_cache[model_name] as Mesh
	var base := _model_mesh(model_name)
	if base == null:
		_prepared_mesh_cache[model_name] = null
		return null
	var prepared := base
	var duplicated := base.duplicate() as Mesh
	if duplicated != null:
		prepared = duplicated
		for i in range(prepared.get_surface_count()):
			var embedded = prepared.surface_get_material(i)
			if embedded is StandardMaterial3D:
				var src_mat := embedded as StandardMaterial3D
				var world_mat: StandardMaterial3D
				if CharacterMaterialLibrary.is_character_model(model_name):
					world_mat = CharacterMaterialLibrary.material_from_source(src_mat, _weather_wetness())
				else:
					world_mat = _world_material(src_mat)
				if world_mat != null:
					prepared.surface_set_material(i, world_mat)
	_prepared_mesh_cache[model_name] = prepared
	return prepared


func _textured_material(kind: String, tint: Color, uv_scale: Vector2, roughness: float = 0.95, metallic: float = 0.0, normal_scale: float = 0.9) -> StandardMaterial3D:
	var wet := _weather_wetness()
	var key := "tex|%s|%s|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f" % [kind, tint.to_html(true), uv_scale.x, uv_scale.y, roughness, metallic, normal_scale, wet]
	if _material_cache.has(key):
		return _material_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	var damp_tint := tint if kind == "water" else tint.darkened(wet * 0.07)
	mat.albedo_color = damp_tint
	mat.roughness = clampf(roughness - wet * 0.13, 0.04, 1.0)
	mat.metallic = metallic + (wet * 0.05 if metallic > 0.0 or kind == "water" else 0.0)
	mat.metallic_specular = 0.42 + wet * 0.12
	var env_role := _env_role_for_kind(kind)
	var env_strength := 0.86
	if env_role in ["dirt", "gravel", "mud", "brick"]:
		env_strength = 0.66
	if env_role != "" and _bind_environment_pbr_maps(mat, env_role, damp_tint, normal_scale, env_strength):
		var grade := _env_role_grade(env_role)
		mat.albedo_color = Color(mat.albedo_color.r * grade.r, mat.albedo_color.g * grade.g, mat.albedo_color.b * grade.b, mat.albedo_color.a)
		mat.uv1_scale = Vector3(uv_scale.x, uv_scale.y, 1.0)
		_material_cache[key] = mat
		return mat
	var tex := _load_texture(kind)
	if tex != null:
		mat.albedo_texture = tex
		mat.uv1_scale = Vector3(uv_scale.x, uv_scale.y, 1.0)
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		var normal_tex := _load_texture(kind + "_n")
		if normal_tex != null:
			mat.normal_enabled = true
			mat.normal_texture = normal_tex
			mat.normal_scale = normal_scale
		_bind_pbr_companion_maps(mat, kind)
	_material_cache[key] = mat
	return mat


func _shared_material(color: Color, roughness: float = 0.95) -> StandardMaterial3D:
	var key := "%s|%.2f" % [color.to_html(true), roughness]
	if _material_cache.has(key):
		return _material_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = 0.0
	_material_cache[key] = mat
	return mat


func _add_up_tri(st: SurfaceTool, positions: Array, ia: int, ib: int, ic: int) -> void:
	var a: Vector3 = positions[ia]
	var b: Vector3 = positions[ib]
	var c: Vector3 = positions[ic]
	var cross_y := (b - a).cross(c - a).y
	if cross_y > 0.0:
		st.add_index(ia)
		st.add_index(ic)
		st.add_index(ib)
	else:
		st.add_index(ia)
		st.add_index(ib)
		st.add_index(ic)


func _conform_rect_mesh(center: Vector3, size: Vector2, yaw_deg: float, y_offset: float, step_m: float = 5.0) -> ArrayMesh:
	var cache_key := "%s|R|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f" % [_terrain_cache_sig(), center.x, center.z, size.x, size.y, yaw_deg, y_offset, step_m]
	if _conform_rect_cache.has(cache_key):
		return _conform_rect_cache[cache_key] as ArrayMesh
	var margin := clampf(minf(size.x, size.y) * 0.22, 2.0, 12.0)
	var out_margin := margin * 0.5
	var half_x := size.x * 0.5 + out_margin
	var half_z := size.y * 0.5 + out_margin
	var total_x := size.x + margin
	var total_z := size.y + margin
	var nx := clampi(int(ceil(total_x / maxf(1.0, step_m))), 2, 40)
	var nz := clampi(int(ceil(total_z / maxf(1.0, step_m))), 2, 40)
	var yaw := deg_to_rad(yaw_deg)
	var cy := cos(yaw)
	var sy := sin(yaw)
	var positions: Array = []
	var alphas: Array = []
	for iz in range(nz + 1):
		var lz := -half_z + total_z * float(iz) / float(nz)
		for ix in range(nx + 1):
			var lx := -half_x + total_x * float(ix) / float(nx)
			var wx := lx * cy + lz * sy
			var wz := -lx * sy + lz * cy
			positions.append(Vector3(wx, _terrain_height(center.x + wx, center.z + wz) + y_offset, wz))
			var nxr := lx / maxf(0.1, size.x * 0.5)
			var nzr := lz / maxf(0.1, size.y * 0.5)
			var super_d := sqrt(nxr * nxr * nxr * nxr + nzr * nzr * nzr * nzr)
			var t := clampf((1.0 - super_d) / 0.72, 0.0, 1.0)
			alphas.append(t * t * (3.0 - 2.0 * t))
	var normals: Array = []
	for iz in range(nz + 1):
		for ix in range(nx + 1):
			var ix0 := maxi(0, ix - 1)
			var ix1 := mini(nx, ix + 1)
			var iz0 := maxi(0, iz - 1)
			var iz1 := mini(nz, iz + 1)
			var dxv: Vector3 = positions[iz * (nx + 1) + ix1] - positions[iz * (nx + 1) + ix0]
			var dzv: Vector3 = positions[iz1 * (nx + 1) + ix] - positions[iz0 * (nx + 1) + ix]
			var n := dxv.cross(dzv)
			if n.y < 0.0:
				n = -n
			normals.append(n.normalized())
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in range(nz + 1):
		for ix in range(nx + 1):
			var idx := iz * (nx + 1) + ix
			st.set_normal(normals[idx])
			st.set_color(Color(1.0, 1.0, 1.0, float(alphas[idx])))
			st.set_uv(Vector2(float(ix) / float(nx), float(iz) / float(nz)))
			st.add_vertex(positions[idx])
	for iz in range(nz):
		for ix in range(nx):
			var i0 := iz * (nx + 1) + ix
			var i1 := i0 + 1
			var i2 := i0 + (nx + 1)
			var i3 := i2 + 1
			_add_up_tri(st, positions, i0, i1, i2)
			_add_up_tri(st, positions, i1, i3, i2)
	st.generate_tangents()
	var mesh := st.commit()
	_conform_rect_cache[cache_key] = mesh
	return mesh


func _conform_ellipse_mesh(center: Vector3, radii: Vector2, yaw_deg: float, y_offset: float, segments: int = 20, rings: int = 2) -> ArrayMesh:
	var cache_key := "%s|E|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f|%d|%d" % [_terrain_cache_sig(), center.x, center.z, radii.x, radii.y, yaw_deg, y_offset, segments, rings]
	if _conform_ellipse_cache.has(cache_key):
		return _conform_ellipse_cache[cache_key] as ArrayMesh
	var seg := maxi(6, segments)
	seg = maxi(seg, clampi(int(ceil(maxf(radii.x, radii.y) * 0.6)), 12, 64))
	var ring_count := maxi(1, rings)
	ring_count = maxi(ring_count, clampi(int(ceil(minf(radii.x, radii.y) / 18.0)), 2, 6))
	var min_r := maxf(0.05, minf(radii.x, radii.y))
	var margin := clampf(min_r * 0.22, 1.5, 10.0)
	var outer_scale := 1.0 + (margin * 0.5) / min_r
	var inner_scale := maxf(0.35, 1.0 - (margin * 0.5) / min_r)
	var ring_rows := ring_count + 1
	var ring_scales: Array = []
	for row in range(1, ring_count + 1):
		ring_scales.append(inner_scale * float(row) / float(ring_count))
	ring_scales.append(outer_scale)
	var yaw := deg_to_rad(yaw_deg)
	var cy := cos(yaw)
	var sy := sin(yaw)
	var positions: Array = []
	var alphas: Array = []
	positions.append(Vector3(0.0, _terrain_height(center.x, center.z) + y_offset, 0.0))
	alphas.append(1.0)
	for row_idx in range(ring_rows):
		var frac := float(ring_scales[row_idx])
		for j in range(seg):
			var ang := TAU * float(j) / float(seg)
			var lx := cos(ang) * radii.x * frac
			var lz := sin(ang) * radii.y * frac
			var wx := lx * cy + lz * sy
			var wz := -lx * sy + lz * cy
			positions.append(Vector3(wx, _terrain_height(center.x + wx, center.z + wz) + y_offset, wz))
			if row_idx < ring_rows - 1:
				var t := clampf((1.0 - frac) / 0.55, 0.0, 1.0)
				alphas.append(t * t * (3.0 - 2.0 * t))
			else:
				alphas.append(0.0)
	var normals: Array = [Vector3.UP]
	for row_idx in range(ring_rows):
		for j in range(seg):
			var idx := 1 + row_idx * seg + j
			var inner_idx := 0 if row_idx == 0 else idx - seg
			var outer_idx := idx + seg if row_idx < ring_rows - 1 else idx
			var radial: Vector3 = positions[outer_idx] - positions[inner_idx]
			var jn := (j + 1) % seg
			var jp := (j - 1 + seg) % seg
			var tang: Vector3 = positions[1 + row_idx * seg + jn] - positions[1 + row_idx * seg + jp]
			var n := radial.cross(tang)
			if n.y < 0.0:
				n = -n
			normals.append(n.normalized())
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	st.set_color(Color(1.0, 1.0, 1.0, 1.0))
	st.set_uv(Vector2(0.5, 0.5))
	st.add_vertex(positions[0])
	for row_idx in range(ring_rows):
		var frac2 := float(ring_scales[row_idx])
		for j in range(seg):
			var idx2 := 1 + row_idx * seg + j
			var ang2 := TAU * float(j) / float(seg)
			st.set_normal(normals[idx2])
			st.set_color(Color(1.0, 1.0, 1.0, float(alphas[idx2])))
			st.set_uv(Vector2(0.5 + 0.5 * cos(ang2) * frac2, 0.5 + 0.5 * sin(ang2) * frac2))
			st.add_vertex(positions[idx2])
	for j in range(seg):
		var jn2 := (j + 1) % seg
		_add_up_tri(st, positions, 0, 1 + j, 1 + jn2)
	for row_idx in range(ring_rows - 1):
		var base_a := 1 + row_idx * seg
		var base_b := base_a + seg
		for j in range(seg):
			var jn3 := (j + 1) % seg
			var a0 := base_a + j
			var a1 := base_a + jn3
			var b0 := base_b + j
			var b1 := base_b + jn3
			_add_up_tri(st, positions, a0, b0, a1)
			_add_up_tri(st, positions, a1, b0, b1)
	st.generate_tangents()
	var mesh := st.commit()
	_conform_ellipse_cache[cache_key] = mesh
	return mesh


func _conform_ribbon_mesh(a: Vector2, b: Vector2, width: float, y_offset: float, step_m: float = 4.0, uv_tile: float = 4.0) -> ArrayMesh:
	var cache_key := "%s|B|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f" % [_terrain_cache_sig(), a.x, a.y, b.x, b.y, width, y_offset, step_m, uv_tile]
	if _conform_ribbon_cache.has(cache_key):
		return _conform_ribbon_cache[cache_key] as ArrayMesh
	var flat := b - a
	var length := flat.length()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if length <= 0.001:
		var empty := st.commit()
		_conform_ribbon_cache[cache_key] = empty
		return empty
	var dir := flat / length
	var across := Vector2(dir.y, -dir.x)
	var steps := maxi(1, int(ceil(length / step_m)))
	var positions: Array = []
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var c := a + flat * t
		for side in [-0.5, 0.5]:
			var p := c + across * (width * float(side))
			positions.append(Vector3(p.x, _terrain_height(p.x, p.y) + y_offset, p.y))
	var normals: Array = []
	for i in range(steps + 1):
		var prev_i := maxi(0, i - 1)
		var next_i := mini(steps, i + 1)
		for side_i in range(2):
			var idx := i * 2 + side_i
			var along: Vector3 = positions[next_i * 2 + side_i] - positions[prev_i * 2 + side_i]
			var other: Vector3 = positions[i * 2 + (1 - side_i)] - positions[idx]
			var n := along.cross(other)
			if n.y < 0.0:
				n = -n
			normals.append(n.normalized())
	for i in range(steps + 1):
		var t2 := float(i) / float(steps)
		for side_i in range(2):
			var idx2 := i * 2 + side_i
			var width_frac := 0.25 + 0.5 * float(side_i)
			st.set_normal(normals[idx2])
			st.set_uv(Vector2(width * width_frac / uv_tile, length * t2 / uv_tile))
			st.add_vertex(positions[idx2])
	for i in range(steps):
		var i0 := i * 2
		var i1 := i0 + 1
		var i2 := i0 + 2
		var i3 := i0 + 3
		_add_up_tri(st, positions, i0, i1, i2)
		_add_up_tri(st, positions, i1, i3, i2)
	st.generate_tangents()
	var mesh := st.commit()
	_conform_ribbon_cache[cache_key] = mesh
	return mesh


func _add_ground_patch(center: Vector3, size: Vector2, yaw_deg: float, color: Color, center_y: float = 0.014, kind: String = "", roughness: float = 0.96, metallic: float = 0.0) -> MeshInstance3D:
	var patch := MeshInstance3D.new()
	patch.mesh = _conform_rect_mesh(center, size, yaw_deg, center_y)
	var patch_color := color
	if (kind == "ground_grass" or kind == "ground_mud" or kind == "ground_dirt") and not _world_palette.is_empty() and _world_palette.has("ground_color"):
		patch_color = color.lerp(_world_palette["ground_color"] as Color, 0.24)
	if kind in ["ground_grass", "ground_mud", "ground_dirt", "ground_gravel", "ground_cobble"]:
		patch.material_override = _ground_patch_material(kind, patch_color)
	elif kind == "water":
		patch.material_override = _water_material(patch_color)
	elif kind != "":
		patch.material_override = _textured_material(kind, patch_color, Vector2(size.x / GROUND_TILE_M, size.y / GROUND_TILE_M), roughness, metallic)
	else:
		patch.material_override = _shared_material(patch_color, roughness)
	patch.position = Vector3(center.x, 0.0, center.z)
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(patch)
	return patch


func _add_ground_ellipse(center: Vector3, radii: Vector2, yaw_deg: float, color: Color, center_y: float = 0.016, kind: String = "ground_mud", roughness: float = 0.9, metallic: float = 0.0) -> MeshInstance3D:
	var patch := MeshInstance3D.new()
	patch.mesh = _conform_ellipse_mesh(center, radii, yaw_deg, center_y)
	var patch_color := color
	if (kind == "ground_grass" or kind == "ground_mud" or kind == "ground_dirt") and not _world_palette.is_empty() and _world_palette.has("ground_color"):
		patch_color = color.lerp(_world_palette["ground_color"] as Color, 0.26)
	if kind == "water":
		patch.material_override = _water_material(patch_color, 0.35, 0.80, 0.35, 0.35)
	elif kind in ["ground_grass", "ground_mud", "ground_dirt", "ground_gravel", "ground_cobble"]:
		patch.material_override = _ground_patch_material(kind, patch_color)
	else:
		patch.material_override = _textured_material(kind, patch_color, Vector2(radii.x * 2.0 / GROUND_TILE_M, radii.y * 2.0 / GROUND_TILE_M), roughness, metallic)
	patch.position = Vector3(center.x, 0.0, center.z)
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(patch)
	return patch


func _add_decal_box(parent: Node3D, local_pos: Vector3, size: Vector3, color: Color, roughness: float = 0.98, kind: String = "", metallic: float = 0.0) -> MeshInstance3D:
	var decal := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	decal.mesh = box
	if kind != "":
		var uv_scale := Vector2(maxf(0.5, size.x / 3.0), maxf(0.5, size.z / 3.0))
		decal.material_override = _textured_material(kind, color, uv_scale, roughness, metallic)
	else:
		decal.material_override = _shared_material(color, roughness)
	decal.position = local_pos
	decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(decal)
	return decal


func _add_ribbon_node(parent: Node3D, a: Vector2, b: Vector2, width: float, y_offset: float, mat: Material, uv_tile: float = 4.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _conform_ribbon_mesh(a, b, width, y_offset, 4.0, uv_tile)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _add_road_segment(a: Vector3, b: Vector3, width: float, color: Color, palette: Dictionary = {}) -> void:
	var flat := Vector2(b.x - a.x, b.z - a.z)
	var length := flat.length()
	if length < 0.5:
		return
	var root := Node3D.new()
	add_child(root)
	var a2 := Vector2(a.x, a.z)
	var b2 := Vector2(b.x, b.z)
	var base_mat := _textured_material("ground_dirt", color, Vector2.ONE, 0.97)
	_add_ribbon_node(root, a2, b2, width, 0.026, base_mat)
	var dir := flat / length
	var across := Vector2(dir.y, -dir.x)
	var wet_mud: Color = (palette.get("mud", color.darkened(0.25)) as Color).darkened(0.06)
	var rut_col := color.darkened(0.20)
	var rut_mat := _textured_material("ground_mud", rut_col, Vector2.ONE, 0.62, 0.02)
	for offset in [-width * 0.25, width * 0.25]:
		var shift: Vector2 = across * float(offset)
		_add_ribbon_node(root, a2 + shift, b2 + shift, 0.72, 0.050, rut_mat)
	# Irregular muddy shoulders and standing water in the wheel ruts.
	var puddle_mat := _water_material(palette.get("puddle", Color(0.19, 0.21, 0.22, 1.0)), 0.5, 0.78, 0.28, 0.4, 0.02, 0.015)
	var steps := clampi(int(length / 70.0), 1, 2)
	for i in range(steps):
		var t := (float(i) + 0.5) / float(steps)
		var side_sign := 1.0 if i % 2 == 0 else -1.0
		var puddle_center := a2.lerp(b2, t) + across * (side_sign * width * 0.24)
		var puddle := MeshInstance3D.new()
		var radii := Vector2(0.85 + 0.22 * float(i % 3), 1.7 + 0.45 * float((i + 1) % 3))
		puddle.mesh = _conform_ellipse_mesh(Vector3(puddle_center.x, 0.0, puddle_center.y), radii, float(i) * 63.0, 0.060, 12, 1)
		puddle.material_override = puddle_mat
		puddle.position = Vector3(puddle_center.x, 0.0, puddle_center.y)
		puddle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(puddle)


func _add_crater(pos: Vector3, radius: float, palette: Dictionary) -> void:
	var mud: Color = palette["mud"]
	var soil: Color = palette["soil_dark"]
	var center := Vector3(pos.x, 0.0, pos.z)
	var rim := MeshInstance3D.new()
	rim.mesh = _conform_ellipse_mesh(center, Vector2(radius * 1.32, radius * 1.32), 0.0, 0.030, 18, 2)
	rim.material_override = _textured_material("ground_mud", (soil as Color).lightened(0.05), Vector2(radius * 0.7, radius * 0.7), 0.95, 0.0)
	rim.position = center
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rim)
	var pit := MeshInstance3D.new()
	pit.mesh = _conform_ellipse_mesh(center, Vector2(radius * 0.86, radius * 0.86), 0.0, 0.052, 18, 2)
	pit.material_override = _textured_material("ground_mud", (mud as Color).darkened(0.12), Vector2(radius * 0.6, radius * 0.6), 0.82, 0.0)
	pit.position = center
	pit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pit)
	if radius >= 1.15:
		var water := MeshInstance3D.new()
		water.mesh = _conform_ellipse_mesh(center, Vector2(radius * 0.48, radius * 0.48), 0.0, 0.069, 16, 2)
		water.material_override = _water_material(palette.get("puddle", Color(0.19, 0.21, 0.22, 1.0)), 0.6, 0.82, 0.3, 0.45)
		water.position = center
		water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(water)


func _add_lamp_post(pos: Vector3, light_color: Color, energy: float = 1.15, light_range: float = 9.0) -> void:
	# Rustic timber pole with an iron lantern bracket for practical warm pools of light.
	var base_y := _terrain_height(pos.x, pos.z) + pos.y
	var pole := MeshInstance3D.new()
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.085
	pole_mesh.bottom_radius = 0.115
	pole_mesh.height = 2.95
	pole_mesh.radial_segments = 8
	pole.mesh = pole_mesh
	pole.material_override = _textured_material("wood", Color(0.30, 0.24, 0.18, 1.0), Vector2(1.2, 2.0), 0.9)
	pole.position = Vector3(pos.x, base_y + 1.48, pos.z)
	pole.visibility_range_end = LAMP_VISIBILITY_RANGE
	add_child(pole)
	var base := MeshInstance3D.new()
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = 0.17
	base_mesh.bottom_radius = 0.24
	base_mesh.height = 0.24
	base_mesh.radial_segments = 8
	base.mesh = base_mesh
	base.material_override = _textured_material("rock", Color(0.32, 0.31, 0.28, 1.0), Vector2(0.8, 0.8), 0.94)
	base.position = Vector3(pos.x, base_y + 0.12, pos.z)
	base.visibility_range_end = LAMP_VISIBILITY_RANGE
	add_child(base)
	var arm := MeshInstance3D.new()
	var arm_mesh := BoxMesh.new()
	arm_mesh.size = Vector3(0.62, 0.075, 0.075)
	arm.mesh = arm_mesh
	arm.material_override = _shared_material(Color(0.16, 0.15, 0.14, 1.0), 0.7)
	arm.position = Vector3(pos.x + 0.24, base_y + 2.86, pos.z)
	arm.visibility_range_end = LAMP_VISIBILITY_RANGE
	add_child(arm)
	var bracket := MeshInstance3D.new()
	var bracket_mesh := BoxMesh.new()
	bracket_mesh.size = Vector3(0.055, 0.055, 0.055)
	bracket.mesh = bracket_mesh
	bracket.material_override = arm.material_override
	bracket.position = Vector3(pos.x + 0.34, base_y + 2.72, pos.z)
	bracket.rotation_degrees = Vector3(0.0, 0.0, 42.0)
	bracket.scale = Vector3(1.0, 5.4, 1.0)
	bracket.visibility_range_end = LAMP_VISIBILITY_RANGE
	add_child(bracket)
	var lamp := MeshInstance3D.new()
	var lamp_mesh := BoxMesh.new()
	lamp_mesh.size = Vector3(0.24, 0.34, 0.24)
	lamp.mesh = lamp_mesh
	var lamp_mat := StandardMaterial3D.new()
	lamp_mat.albedo_color = light_color.darkened(0.15)
	lamp_mat.emission_enabled = true
	lamp_mat.emission = light_color
	lamp_mat.emission_energy_multiplier = 0.85
	lamp_mat.roughness = 0.45
	lamp.material_override = lamp_mat
	lamp.position = Vector3(pos.x + 0.48, base_y + 2.60, pos.z)
	lamp.visibility_range_end = LAMP_VISIBILITY_RANGE
	add_child(lamp)
	var cap := MeshInstance3D.new()
	var cap_mesh := CylinderMesh.new()
	cap_mesh.top_radius = 0.05
	cap_mesh.bottom_radius = 0.24
	cap_mesh.height = 0.14
	cap_mesh.radial_segments = 4
	cap.mesh = cap_mesh
	cap.material_override = _shared_material(Color(0.14, 0.14, 0.13, 1.0), 0.75)
	cap.position = Vector3(pos.x + 0.48, base_y + 2.84, pos.z)
	cap.rotation_degrees = Vector3(0.0, 45.0, 0.0)
	cap.visibility_range_end = LAMP_VISIBILITY_RANGE
	add_child(cap)
	var light := OmniLight3D.new()
	light.light_color = light_color
	light.light_energy = energy * 0.62
	light.omni_range = clampf(light_range * 0.85, 5.0, 9.5)
	light.omni_attenuation = 1.7
	light.shadow_enabled = false
	light.light_volumetric_fog_energy = 1.1
	light.position = Vector3(pos.x + 0.48, base_y + 2.52, pos.z)
	add_child(light)
	_flicker_lights.append({
		"light": light,
		"base_energy": energy * 0.62,
		"phase": float(_flicker_lights.size()) * 1.71,
		"speed": 8.5 + float(_flicker_lights.size() % 3) * 0.9,
		"range": light.omni_range,
	})


func _add_world_flag(pole_pos: Vector3, yaw_deg: float = 0.0, override_mat: Material = null) -> void:
	var base_y := _terrain_height(pole_pos.x, pole_pos.z) + pole_pos.y
	_add_prop("flagpole", Vector3(pole_pos.x, pole_pos.y, pole_pos.z), Vector3(0.45, 3.1, 0.45), yaw_deg, Color(0.45, 0.42, 0.38, 1.0), true, Vector3(0.95, 0.97, 0.95))
	var flag_pos := Vector3(pole_pos.x, base_y + 2.48, pole_pos.z)
	var flag := _add_model_instance(self, "flag", flag_pos, Vector3(0.0, yaw_deg, 0.0), Vector3(1.05, 1.0, 1.0))
	if flag == null:
		flag = MeshInstance3D.new()
		var flag_mesh := BoxMesh.new()
		flag_mesh.size = Vector3(0.9, 0.45, 0.04)
		flag.mesh = flag_mesh
		flag.material_override = _shared_material(Color(0.62, 0.58, 0.42, 1.0), 0.9)
		flag.position = flag_pos + Vector3(0.45, 0.0, 0.0)
		add_child(flag)
	elif override_mat != null:
		flag.material_override = override_mat
	_animated_props.append({"node": flag, "kind": "flag", "base_pos": flag.position, "phase": 0.0})


func _particle_quad_mesh(size: float, color: Color = Color(1.0, 1.0, 1.0, 1.0), use_vertex_color: bool = true) -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	var tex := _load_texture("smoke_puff")
	if tex != null:
		mat.albedo_texture = tex
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = use_vertex_color
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	quad.material = mat
	return quad


func _smoke_particle_mesh(size: float, tint: Color, alpha: float = 1.0) -> QuadMesh:
	return _particle_quad_mesh(size, Color(tint.r, tint.g, tint.b, alpha), false)


func _streak_quad_mesh(size: Vector2, color: Color) -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	quad.material = mat
	return quad


func _make_smoke_gradient(near: Color, mid: Color, far: Color) -> Gradient:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.12, 0.62, 1.0])
	ramp.colors = PackedColorArray([
		Color(near.r, near.g, near.b, 0.0),
		near,
		mid,
		Color(far.r, far.g, far.b, 0.0),
	])
	return ramp


func _add_smoke_column(base_pos: Vector3, count: int = 5, scale_v: float = 1.0) -> void:
	var particles := CPUParticles3D.new()
	particles.name = "SmokeColumn"
	particles.amount = maxi(14, count * 5)
	particles.lifetime = 6.5 * scale_v
	particles.preprocess = 5.0
	particles.local_coords = false
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	particles.emission_sphere_radius = 0.42 * scale_v
	particles.direction = Vector3(0.28, 1.0, 0.10)
	particles.spread = 16.0
	particles.gravity = Vector3(0.26, 0.32, 0.10)
	particles.initial_velocity_min = 0.32 * scale_v
	particles.initial_velocity_max = 0.9 * scale_v
	particles.scale_amount_min = 0.9 * scale_v
	particles.scale_amount_max = 2.4 * scale_v
	particles.angle_min = -180.0
	particles.angle_max = 180.0
	particles.color = Color(1.0, 1.0, 1.0, 1.0)
	particles.color_ramp = _make_smoke_gradient(
		Color(0.34, 0.31, 0.29, 0.58),
		Color(0.55, 0.53, 0.51, 0.36),
		Color(0.66, 0.65, 0.63, 0.0)
	)
	particles.mesh = _particle_quad_mesh(1.0)
	particles.position = base_pos
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(particles)


func _add_ember_particles(base_pos: Vector3, scale_v: float = 1.0) -> void:
	var particles := CPUParticles3D.new()
	particles.name = "Embers"
	particles.amount = 14
	particles.lifetime = 2.4
	particles.preprocess = 2.0
	particles.local_coords = false
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	particles.emission_sphere_radius = 0.32 * scale_v
	particles.direction = Vector3(0.15, 1.0, 0.05)
	particles.spread = 24.0
	particles.gravity = Vector3(0.10, 0.28, 0.04)
	particles.initial_velocity_min = 0.25 * scale_v
	particles.initial_velocity_max = 0.75 * scale_v
	particles.scale_amount_min = 0.05 * scale_v
	particles.scale_amount_max = 0.13 * scale_v
	particles.color = Color(1.0, 1.0, 1.0, 1.0)
	particles.color_ramp = _make_smoke_gradient(
		Color(0.88, 0.42, 0.16, 0.9),
		Color(0.62, 0.22, 0.09, 0.55),
		Color(0.20, 0.17, 0.15, 0.0)
	)
	particles.mesh = _particle_quad_mesh(1.0)
	particles.position = base_pos
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(particles)


func _add_box_textured(pos: Vector3, size: Vector3, color: Color, with_collision: bool, kind: String, tile_m: float = 3.0, roughness: float = 0.95, metallic: float = 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	add_child(body)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var uv_scale := Vector2(size.x / tile_m, maxf(size.y, size.z) / tile_m)
	mi.material_override = _textured_material(kind, color, uv_scale, roughness, metallic)
	body.add_child(mi)
	if with_collision:
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		body.add_child(col)
	return body


func _boundary_ground_height(x: float, z: float, half: float) -> float:
	return _terrain_height(clampf(x, -half, half), clampf(z, -half, half))


func _build_playable_terrain(palette: Dictionary, layout: Dictionary) -> MeshInstance3D:
	var existing := get_node_or_null("PlayableTerrain") as MeshInstance3D
	if existing != null:
		return existing
	var half := float(layout.get("half_extent", _map_half_extent))
	var terrain := _ensure_terrain()
	var step := terrain.cell_size if terrain.has_elevation else 8.0
	var steps := maxi(4, int(round(half * 2.0 / step)))
	var cache_key := "%.2f|%.2f|%s" % [half, step, _terrain_signature()]
	var mesh: ArrayMesh = null
	var shape: ConcavePolygonShape3D = null
	if _playable_terrain_mesh_cache.has(cache_key):
		mesh = _playable_terrain_mesh_cache[cache_key] as ArrayMesh
		shape = _playable_terrain_shape_cache.get(cache_key, null) as ConcavePolygonShape3D
	if mesh == null:
		var heights: Array = []
		for iz in range(steps + 1):
			var z := -half + float(iz) * step
			for ix in range(steps + 1):
				var x := -half + float(ix) * step
				heights.append(_terrain_height(x, z))
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for iz in range(steps + 1):
			var z2 := -half + float(iz) * step
			for ix in range(steps + 1):
				var x2 := -half + float(ix) * step
				var idx := iz * (steps + 1) + ix
				var ix0 := maxi(0, ix - 1)
				var ix1 := mini(steps, ix + 1)
				var iz0 := maxi(0, iz - 1)
				var iz1 := mini(steps, iz + 1)
				var span_x := float(ix1 - ix0) * step
				var span_z := float(iz1 - iz0) * step
				var slope_x := (float(heights[iz * (steps + 1) + ix0]) - float(heights[iz * (steps + 1) + ix1])) / maxf(0.001, span_x)
				var slope_z := (float(heights[iz0 * (steps + 1) + ix]) - float(heights[iz1 * (steps + 1) + ix])) / maxf(0.001, span_z)
				st.set_normal(Vector3(slope_x, 1.0, slope_z).normalized())
				st.set_uv(Vector2(x2, z2) / 8.0)
				st.add_vertex(Vector3(x2, float(heights[idx]), z2))
		for iz in range(steps):
			for ix in range(steps):
				var i0 := iz * (steps + 1) + ix
				var i1 := i0 + 1
				var i2 := i0 + (steps + 1)
				var i3 := i2 + 1
				st.add_index(i0)
				st.add_index(i1)
				st.add_index(i2)
				st.add_index(i1)
				st.add_index(i3)
				st.add_index(i2)
		st.generate_tangents()
		mesh = st.commit()
		shape = mesh.create_trimesh_shape() as ConcavePolygonShape3D
		_playable_terrain_mesh_cache[cache_key] = mesh
		_playable_terrain_shape_cache[cache_key] = shape
	var mat := _terrain_material(
		palette["ground_color"], palette["mud"], palette["dirt"], palette["wall_color"],
		palette["fog_color"], _weather_wetness(), 0.30, 0.10, 0.0, 0.25, 0.9
	)
	var mi := MeshInstance3D.new()
	mi.name = "PlayableTerrain"
	mi.mesh = mesh
	mi.material_override = mat
	add_child(mi)
	var body := StaticBody3D.new()
	body.name = "PlayableTerrainBody"
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	add_child(body)
	return mi


func _build_boundary_wall(palette: Dictionary, layout: Dictionary) -> void:
	var half := float(layout.get("half_extent", _map_half_extent))
	var wall_h := 2.7
	var wall_color: Color = palette["wall_color"]
	var coping: Color = wall_color.lightened(0.10)
	var wall_mat := _textured_material("rock", wall_color, Vector2(2.0, 1.0), 0.95, 0.0)
	var coping_mat := _textured_material("rock", coping, Vector2(2.0, 0.4), 0.95, 0.0)
	var segments := 8
	var edge := half + 0.5
	var sides := [
		[Vector3(-edge, 0.0, -edge), Vector3(edge, 0.0, -edge)],
		[Vector3(edge, 0.0, -edge), Vector3(edge, 0.0, edge)],
		[Vector3(edge, 0.0, edge), Vector3(-edge, 0.0, edge)],
		[Vector3(-edge, 0.0, edge), Vector3(-edge, 0.0, -edge)],
	]
	for side_idx in range(4):
		var a: Vector3 = sides[side_idx][0]
		var b: Vector3 = sides[side_idx][1]
		for i in range(segments):
			var t0 := float(i) / float(segments)
			var t1 := float(i + 1) / float(segments)
			var p0 := a.lerp(b, t0)
			var p1 := a.lerp(b, t1)
			p0.y = _boundary_ground_height(p0.x, p0.z, half)
			p1.y = _boundary_ground_height(p1.x, p1.z, half)
			var mid := (p0 + p1) * 0.5
			var seg_len := p0.distance_to(p1)
			var forward := (p1 - p0).normalized()
			var right := Vector3.UP.cross(forward).normalized()
			if right.length() < 0.01:
				right = Vector3.RIGHT
			var up := forward.cross(right).normalized()
			var basis := Basis(right, up, forward)
			var body := StaticBody3D.new()
			body.name = "BoundaryWall_%d_%d" % [side_idx, i]
			body.transform = Transform3D(basis, mid + up * (wall_h * 0.5 - 0.20))
			add_child(body)
			var wall_size := Vector3(1.0, wall_h, seg_len + 0.35)
			var mi := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = wall_size
			mi.mesh = box
			mi.material_override = wall_mat
			body.add_child(mi)
			var col := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = wall_size
			col.shape = shape
			body.add_child(col)
			var cap := MeshInstance3D.new()
			var cap_box := BoxMesh.new()
			cap_box.size = Vector3(1.3, 0.16, seg_len + 0.35)
			cap.mesh = cap_box
			cap.material_override = coping_mat
			cap.position = Vector3(0.0, wall_h * 0.5 + 0.06, 0.0)
			cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			body.add_child(cap)


func _build_ground_and_fields(palette: Dictionary, layout: Dictionary) -> void:
	# Detailed playable 1 km heightfield plus a lower-detail outer battlefield
	# that blends seamlessly from the playable boundary out into ridges.
	_build_outer_terrain(palette)
	_build_playable_terrain(palette, layout)
	_build_boundary_wall(palette, layout)
	var half := float(layout.get("half_extent", _map_half_extent))
	var base_ground: Color = palette["ground_color"]
	var fields: Array = layout.get("fields", [])
	for i in range(fields.size()):
		var field: Dictionary = fields[i]
		var field_color: Color = palette[str(field.get("kind", "field_olive"))]
		var fpos: Vector3 = field.get("center", Vector3.ZERO)
		var fsize: Vector2 = field.get("size", Vector2(20.0, 20.0))
		var fyaw := float(field.get("yaw", 0.0))
		var field_tint: Color = base_ground.lerp(field_color, 0.15)
		var soil_tint: Color = base_ground.lerp(palette["soil_dark"].lightened(0.14), 0.12)
		_add_ground_patch(fpos, fsize, fyaw, field_tint, 0.016, "ground_grass", 0.97)
		_add_ground_patch(fpos + Vector3(-fsize.x * 0.16, 0.0, fsize.y * 0.14), Vector2(fsize.x * 0.40, fsize.y * 0.32), fyaw + 3.0, soil_tint, 0.022, "ground_dirt", 0.98)
		_add_ground_patch(fpos + Vector3(fsize.x * 0.26, 0.0, -fsize.y * 0.20), Vector2(fsize.x * 0.28, fsize.y * 0.30), fyaw - 4.0, field_tint.darkened(0.04), 0.024, "ground_grass", 0.97)

	var mud: Color = palette["mud"]
	var puddle: Color = palette["puddle"]
	var mud_patches: Array = layout.get("mud_patches", [])
	for i in range(mud_patches.size()):
		var mp: Dictionary = mud_patches[i]
		var mpos: Vector3 = mp.get("center", Vector3.ZERO)
		var mrad: Vector2 = mp.get("size", Vector2(4.0, 3.0))
		var myaw := float(mp.get("yaw", 0.0))
		_add_ground_ellipse(mpos, mrad, myaw, mud, 0.021, "ground_mud", 0.60, 0.02)
		_add_ground_ellipse(mpos + Vector3(mrad.x * 0.07, 0.0, -mrad.y * 0.05), Vector2(mrad.x * 0.11, mrad.y * 0.085), myaw + 34.0, mud.darkened(0.05), 0.023, "ground_mud", 0.58, 0.03)
		_add_ground_ellipse(mpos + Vector3(mrad.x * 0.04, 0.0, -mrad.y * 0.03), Vector2(mrad.x * 0.06, mrad.y * 0.045), myaw - 12.0, puddle, 0.029, "water", 0.08, 0.08)

	var craters: Array = layout.get("craters", [])
	var crater_avoid := _base_avoid_zones(layout)
	crater_avoid.append_array(_water_avoid_zones(layout))
	for crater in craters:
		var crater_def: Dictionary = crater
		var cpos: Vector3 = crater_def.get("center", Vector3.ZERO)
		_add_crater(cpos, float(crater_def.get("radius", 1.2)), palette)
		crater_avoid.append([Vector3(cpos.x, 0.0, cpos.z), 2.8])
	var crater_rng := RandomNumberGenerator.new()
	crater_rng.seed = 78123
	var extra_crater_positions := _scatter_positions(78211, MAX_HORIZON_CRATERS, half - 10.0, 2.4, crater_avoid, layout)
	for i in range(extra_crater_positions.size()):
		var extra_pos := extra_crater_positions[i]
		_add_crater(extra_pos, crater_rng.randf_range(0.9, 2.1), palette)


func _road_cross_2d(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> Vector2:
	var r := b - a
	var s := d - c
	var denom := r.x * s.y - r.y * s.x
	if absf(denom) < 0.000001:
		return Vector2(-1.0, -1.0)
	var ca := c - a
	var t := (ca.x * s.y - ca.y * s.x) / denom
	var u := (ca.x * r.y - ca.y * r.x) / denom
	if t < -0.0001 or t > 1.0001 or u < -0.0001 or u > 1.0001:
		return Vector2(-1.0, -1.0)
	return Vector2(clampf(t, 0.0, 1.0), clampf(u, 0.0, 1.0))


func _road_node_index(nodes: Array, lookup: Dictionary, pos: Vector2) -> int:
	var key := Vector2i(int(round(pos.x * 20.0)), int(round(pos.y * 20.0)))
	if lookup.has(key):
		return int(lookup[key])
	var idx := nodes.size()
	lookup[key] = idx
	nodes.append({"pos": pos, "edges": []})
	return idx


func _append_ground_vertex(positions: Array, normals: Array, alphas: Array, uvs: Array, x: float, z: float, y_offset: float, alpha: float) -> int:
	positions.append(Vector3(x, _terrain_height(x, z) + y_offset, z))
	normals.append(_terrain_normal(x, z, 1.2))
	alphas.append(alpha)
	uvs.append(Vector2(x, z) / 4.0)
	return positions.size() - 1


func _commit_ground_mesh(positions: Array, normals: Array, alphas: Array, uvs: Array, tris: Array, node_name: String, mat: Material, parent: Node3D) -> MeshInstance3D:
	if positions.is_empty() or tris.is_empty():
		return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(positions.size()):
		var normal: Vector3 = normals[i] if i < normals.size() else Vector3.UP
		var alpha := float(alphas[i]) if i < alphas.size() else 1.0
		var uv := Vector2.ZERO
		if i < uvs.size():
			uv = uvs[i]
		st.set_normal(normal)
		st.set_color(Color(1.0, 1.0, 1.0, alpha))
		st.set_uv(uv)
		st.add_vertex(positions[i])
	for raw_tri in tris:
		var tri: Vector3i = raw_tri
		_add_up_tri(st, positions, tri.x, tri.y, tri.z)
	st.generate_tangents()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _trimmed_road_chain(chain: Dictionary, extra_start: float, extra_end: float, nodes: Array, is_junction: Array) -> Dictionary:
	var pts: Array = (chain.get("points", []) as Array).duplicate()
	var widths: Array = (chain.get("widths", []) as Array).duplicate()
	if pts.size() < 2:
		return {"points": pts, "widths": widths}
	var start_node := int(chain.get("start_node", -1))
	var end_node := int(chain.get("end_node", -1))
	var trim_start := extra_start
	var trim_end := extra_end
	if start_node >= 0 and start_node < is_junction.size() and bool(is_junction[start_node]):
		trim_start += maxf(0.0, float(nodes[start_node].get("junction_radius", 0.0)) - 0.35)
	if end_node >= 0 and end_node < is_junction.size() and bool(is_junction[end_node]):
		trim_end += maxf(0.0, float(nodes[end_node].get("junction_radius", 0.0)) - 0.35)
	if pts.size() == 2:
		var p0: Vector2 = pts[0]
		var p1: Vector2 = pts[1]
		var seg_len := p0.distance_to(p1)
		if seg_len <= 0.01:
			return {"points": [], "widths": widths}
		var dir := (p1 - p0) / seg_len
		var actual_start := minf(trim_start, seg_len * 0.45)
		var actual_end := minf(trim_end, seg_len * 0.45)
		if seg_len - actual_start - actual_end < 0.8:
			return {"points": [], "widths": widths}
		pts[0] = p0 + dir * actual_start
		pts[1] = p1 - dir * actual_end
		return {"points": pts, "widths": widths}
	var first_dir := ((pts[1] as Vector2) - (pts[0] as Vector2)).normalized()
	var first_len := (pts[1] as Vector2).distance_to(pts[0] as Vector2)
	if trim_start > 0.0 and first_len > 0.01:
		pts[0] = (pts[0] as Vector2) + first_dir * minf(trim_start, first_len * 0.8)
	var last_i := pts.size() - 1
	var last_dir := ((pts[last_i - 1] as Vector2) - (pts[last_i] as Vector2)).normalized()
	var last_len := (pts[last_i] as Vector2).distance_to(pts[last_i - 1] as Vector2)
	if trim_end > 0.0 and last_len > 0.01:
		pts[last_i] = (pts[last_i] as Vector2) + last_dir * minf(trim_end, last_len * 0.8)
	return {"points": pts, "widths": widths}


func _resample_road_chain(pts: Array, widths: Array, step: float) -> Dictionary:
	var out_pts: Array[Vector2] = []
	var out_w: Array[float] = []
	if pts.size() < 2:
		return {"points": out_pts, "widths": out_w}
	out_pts.append(pts[0])
	out_w.append(float(widths[0]) if not widths.is_empty() else 5.0)
	for i in range(1, pts.size()):
		var a: Vector2 = pts[i - 1]
		var b: Vector2 = pts[i]
		var seg_len := a.distance_to(b)
		if seg_len < 0.01:
			continue
		var wa := float(widths[i - 1]) if i - 1 < widths.size() else 5.0
		var wb := float(widths[i]) if i < widths.size() else wa
		var n := maxi(1, int(ceil(seg_len / maxf(0.5, step))))
		for k in range(1, n + 1):
			var t := float(k) / float(n)
			out_pts.append(a.lerp(b, t))
			out_w.append(lerpf(wa, wb, t))
	return {"points": out_pts, "widths": out_w}


func _append_chain_ribbon_arrays(positions: Array, normals: Array, alphas: Array, uvs: Array, tris: Array, pts: Array, widths: Array, half_extra: float, y_offset: float, feather: bool) -> void:
	if pts.size() < 2:
		return
	var base_index := positions.size()
	var columns := 3 if not feather else 4
	var col_offsets: Array[float] = []
	var col_alphas: Array[float] = []
	if feather:
		col_offsets = [-1.0, -1.0, 1.0, 1.0]
		col_alphas = [0.0, 1.0, 1.0, 0.0]
	else:
		col_offsets = [-1.0, 0.0, 1.0]
		col_alphas = [0.0, 1.0, 0.0]
	for i in range(pts.size()):
		var p: Vector2 = pts[i]
		var tangent := Vector2(1.0, 0.0)
		if i == 0:
			tangent = ((pts[1] as Vector2) - p).normalized()
		elif i == pts.size() - 1:
			tangent = (p - (pts[pts.size() - 2] as Vector2)).normalized()
		else:
			var d0 := (p - (pts[i - 1] as Vector2)).normalized()
			var d1 := ((pts[i + 1] as Vector2) - p).normalized()
			var avg := d0 + d1
			tangent = avg.normalized() if avg.length_squared() > 0.0001 else d1
		var perp := Vector2(-tangent.y, tangent.x)
		var width := float(widths[i]) if i < widths.size() else float(widths[widths.size() - 1])
		var half_w := width * 0.5
		for c in range(columns):
			var offset := 0.0
			var alpha := 1.0
			if feather:
				if c == 0:
					offset = -(half_w + half_extra)
					alpha = 0.0
				elif c == 1:
					offset = -half_w
					alpha = 1.0
				elif c == 2:
					offset = half_w
					alpha = 1.0
				else:
					offset = half_w + half_extra
					alpha = 0.0
			else:
				if c == 0:
					offset = -half_extra
					alpha = 0.0
				elif c == 1:
					offset = 0.0
					alpha = 1.0
				else:
					offset = half_extra
					alpha = 0.0
			var wp := p + perp * offset
			_append_ground_vertex(positions, normals, alphas, uvs, wp.x, wp.y, y_offset, alpha)
	for i in range(pts.size() - 1):
		for c in range(columns - 1):
			var a := base_index + i * columns + c
			var b := a + 1
			var d := base_index + (i + 1) * columns + c
			var e := d + 1
			tris.append(Vector3i(a, b, d))
			tris.append(Vector3i(b, e, d))


func _append_junction_disk_arrays(positions: Array, normals: Array, alphas: Array, uvs: Array, tris: Array, node: Dictionary, junction_index: int) -> void:
	var center: Vector2 = node.get("pos", Vector2.ZERO)
	var radius := maxf(2.0, float(node.get("junction_radius", 4.0)))
	var phase := float(junction_index) * 1.73
	var seg := 24
	var base_index := positions.size()
	var center_idx := _append_ground_vertex(positions, normals, alphas, uvs, center.x, center.y, ROAD_JUNCTION_OFFSET, 1.0)
	var ring_radii := [radius * 0.55, radius, radius + ROAD_JUNCTION_FEATHER]
	var ring_alphas := [1.0, 1.0, 0.0]
	for r_i in range(ring_radii.size()):
		var base_rad := float(ring_radii[r_i])
		for j in range(seg):
			var ang := TAU * float(j) / float(seg)
			var wobble := 1.0 + 0.05 * sin(ang * 3.0 + phase) + 0.03 * sin(ang * 5.0 + phase * 1.7)
			var r := base_rad * wobble
			var wx := center.x + cos(ang) * r
			var wz := center.y + sin(ang) * r
			_append_ground_vertex(positions, normals, alphas, uvs, wx, wz, ROAD_JUNCTION_OFFSET, float(ring_alphas[r_i]))
	for j in range(seg):
		var jn := (j + 1) % seg
		tris.append(Vector3i(center_idx, base_index + 1 + j, base_index + 1 + jn))
	for r_i in range(ring_radii.size() - 1):
		var row_a := base_index + 1 + r_i * seg
		var row_b := row_a + seg
		for j in range(seg):
			var jn2 := (j + 1) % seg
			var a0 := row_a + j
			var a1 := row_a + jn2
			var b0 := row_b + j
			var b1 := row_b + jn2
			tris.append(Vector3i(a0, b0, a1))
			tris.append(Vector3i(a1, b0, b1))


func _append_conform_ellipse_world(positions: Array, normals: Array, alphas: Array, uvs: Array, tris: Array, center: Vector2, radii: Vector2, yaw_rad: float, y_offset: float, segments: int, feather_ratio: float = 0.35) -> void:
	var seg := maxi(6, segments)
	var min_r := maxf(0.05, minf(radii.x, radii.y))
	var margin := clampf(min_r * feather_ratio, 0.25, 1.2)
	var outer_scale := 1.0 + (margin * 0.5) / min_r
	var inner_scale := maxf(0.40, 1.0 - (margin * 0.5) / min_r)
	var cy := cos(yaw_rad)
	var sy := sin(yaw_rad)
	var base_index := positions.size()
	var center_idx := _append_ground_vertex(positions, normals, alphas, uvs, center.x, center.y, y_offset, 1.0)
	var scales := [inner_scale, outer_scale]
	var ring_alphas := [1.0, 0.0]
	for r_i in range(scales.size()):
		var frac := float(scales[r_i])
		for j in range(seg):
			var ang := TAU * float(j) / float(seg)
			var lx := cos(ang) * radii.x * frac
			var lz := sin(ang) * radii.y * frac
			var wx := center.x + lx * cy + lz * sy
			var wz := center.y - lx * sy + lz * cy
			_append_ground_vertex(positions, normals, alphas, uvs, wx, wz, y_offset, float(ring_alphas[r_i]))
	for j in range(seg):
		var jn := (j + 1) % seg
		tris.append(Vector3i(center_idx, base_index + 1 + j, base_index + 1 + jn))
	var row_a := base_index + 1
	var row_b := row_a + seg
	for j in range(seg):
		var jn2 := (j + 1) % seg
		var a0 := row_a + j
		var a1 := row_a + jn2
		var b0 := row_b + j
		var b1 := row_b + jn2
		tris.append(Vector3i(a0, b0, a1))
		tris.append(Vector3i(a1, b0, b1))


func _build_roads(palette: Dictionary, layout: Dictionary) -> void:
	var raw_roads: Array = layout.get("roads", [])
	if raw_roads.is_empty():
		return
	var segments: Array = []
	for raw in raw_roads:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var road: Dictionary = raw
		var a3: Vector3 = road.get("a", Vector3.ZERO)
		var b3: Vector3 = road.get("b", Vector3.ZERO)
		var a := Vector2(a3.x, a3.z)
		var b := Vector2(b3.x, b3.z)
		if a.distance_to(b) < 0.5:
			continue
		segments.append({"a": a, "b": b, "width": maxf(1.0, float(road.get("width", 4.0))), "ts": [0.0, 1.0]})
	for i in range(segments.size()):
		var si: Dictionary = segments[i]
		for j in range(i + 1, segments.size()):
			var sj: Dictionary = segments[j]
			var hit := _road_cross_2d(si["a"], si["b"], sj["a"], sj["b"])
			if hit.x < 0.0:
				continue
			if hit.x > 0.0005 and hit.x < 0.9995:
				(si["ts"] as Array).append(hit.x)
			if hit.y > 0.0005 and hit.y < 0.9995:
				(sj["ts"] as Array).append(hit.y)
	var subsegments: Array = []
	for raw_si in segments:
		var seg: Dictionary = raw_si
		var ts: Array = seg["ts"]
		ts.sort()
		var unique_ts: Array = []
		for t in ts:
			if unique_ts.is_empty() or absf(float(t) - float(unique_ts[unique_ts.size() - 1])) > 0.0002:
				unique_ts.append(float(t))
		var a: Vector2 = seg["a"]
		var b: Vector2 = seg["b"]
		for k in range(unique_ts.size() - 1):
			var t0 := float(unique_ts[k])
			var t1 := float(unique_ts[k + 1])
			var p0 := a.lerp(b, t0)
			var p1 := a.lerp(b, t1)
			if p0.distance_to(p1) < 0.25:
				continue
			subsegments.append({"a": p0, "b": p1, "width": float(seg["width"])})
	var nodes: Array = []
	var node_lookup: Dictionary = {}
	var edges: Array = []
	for raw_sub in subsegments:
		var sub: Dictionary = raw_sub
		var n0 := _road_node_index(nodes, node_lookup, sub["a"])
		var n1 := _road_node_index(nodes, node_lookup, sub["b"])
		if n0 == n1:
			continue
		var eid := edges.size()
		edges.append({"a": sub["a"], "b": sub["b"], "width": float(sub["width"]), "n0": n0, "n1": n1, "visited": false})
		(nodes[n0]["edges"] as Array).append(eid)
		(nodes[n1]["edges"] as Array).append(eid)
	if edges.is_empty():
		return
	var is_junction: Array = []
	for node in nodes:
		var incident: Array = node["edges"]
		var is_j := incident.size() >= 3
		is_junction.append(is_j)
		if is_j:
			var max_half := 0.0
			for raw_eid in incident:
				max_half = maxf(max_half, float(edges[int(raw_eid)]["width"]) * 0.5)
			node["junction_radius"] = max_half * 1.55 + 1.1
		else:
			node["junction_radius"] = 0.0
	var chains: Array = []
	for raw_eid in range(edges.size()):
		var eid := int(raw_eid)
		if bool(edges[eid]["visited"]):
			continue
		var edge0: Dictionary = edges[eid]
		var start_node := int(edge0["n0"])
		var deg0 := (nodes[start_node]["edges"] as Array).size()
		var n1 := int(edge0["n1"])
		var deg1 := (nodes[n1]["edges"] as Array).size()
		if not (bool(is_junction[start_node]) or deg0 == 1):
			if bool(is_junction[n1]) or deg1 == 1:
				start_node = n1
		var points: Array[Vector2] = []
		var widths: Array[float] = []
		var cur_edge := eid
		var cur_from := start_node
		var end_node := start_node
		var steps := 0
		while steps <= edges.size() + 1:
			steps += 1
			var edge: Dictionary = edges[cur_edge]
			edge["visited"] = true
			var to_node := int(edge["n1"]) if int(edge["n0"]) == cur_from else int(edge["n0"])
			if points.is_empty():
				points.append(nodes[cur_from]["pos"])
				widths.append(float(edge["width"]))
			points.append(nodes[to_node]["pos"])
			widths.append(float(edge["width"]))
			end_node = to_node
			if bool(is_junction[to_node]):
				break
			var next_edge := -1
			for raw_cand in nodes[to_node]["edges"]:
				var cand := int(raw_cand)
				if cand != cur_edge and not bool(edges[cand]["visited"]):
					next_edge = cand
					break
			if next_edge < 0:
				break
			cur_edge = next_edge
			cur_from = to_node
		if points.size() >= 2:
			chains.append({
				"points": points,
				"widths": widths,
				"start_node": start_node,
				"end_node": end_node,
			})
	var base_positions: Array = []
	var base_normals: Array = []
	var base_alphas: Array = []
	var base_uvs: Array = []
	var base_tris: Array = []
	var rut_positions: Array = []
	var rut_normals: Array = []
	var rut_alphas: Array = []
	var rut_uvs: Array = []
	var rut_tris: Array = []
	for raw_chain in chains:
		var chain: Dictionary = raw_chain
		var trimmed := _trimmed_road_chain(chain, 0.0, 0.0, nodes, is_junction)
		var pts: Array = trimmed["points"]
		var base_resampled := _resample_road_chain(pts, trimmed["widths"], 3.2)
		if (base_resampled["points"] as Array).size() >= 2:
			_append_chain_ribbon_arrays(base_positions, base_normals, base_alphas, base_uvs, base_tris, base_resampled["points"], base_resampled["widths"], ROAD_SHOULDER_WIDTH, ROAD_BASE_OFFSET, true)
		var rut_chain := _trimmed_road_chain(chain, 2.6, 2.6, nodes, is_junction)
		var rpts: Array = rut_chain["points"]
		var rwidths: Array = rut_chain["widths"]
		if rpts.size() < 2:
			continue
		var rut_resampled := _resample_road_chain(rpts, rwidths, 3.2)
		var rpts_fine: Array = rut_resampled["points"]
		var rwidths_fine: Array = rut_resampled["widths"]
		if rpts_fine.size() < 2:
			continue
		for side in [-1.0, 1.0]:
			var side_pts: Array[Vector2] = []
			for i in range(rpts_fine.size()):
				var p: Vector2 = rpts_fine[i]
				var tangent := Vector2(1.0, 0.0)
				if i == 0:
					tangent = ((rpts_fine[1] as Vector2) - p).normalized()
				elif i == rpts_fine.size() - 1:
					tangent = (p - (rpts_fine[rpts_fine.size() - 2] as Vector2)).normalized()
				else:
					var d0 := (p - (rpts_fine[i - 1] as Vector2)).normalized()
					var d1 := ((rpts_fine[i + 1] as Vector2) - p).normalized()
					var avg := d0 + d1
					tangent = avg.normalized() if avg.length_squared() > 0.0001 else d1
				var perp := Vector2(-tangent.y, tangent.x)
				var width := float(rwidths_fine[i]) if i < rwidths_fine.size() else 5.0
				side_pts.append(p + perp * (float(side) * width * 0.24))
			_append_chain_ribbon_arrays(rut_positions, rut_normals, rut_alphas, rut_uvs, rut_tris, side_pts, rwidths_fine, 0.48, ROAD_RUT_OFFSET, false)
	var junction_index := 0
	for node_i in range(nodes.size()):
		if bool(is_junction[node_i]):
			_append_junction_disk_arrays(base_positions, base_normals, base_alphas, base_uvs, base_tris, nodes[node_i], junction_index)
			junction_index += 1
	var road_root := Node3D.new()
	road_root.name = "RoadNetwork"
	add_child(road_root)
	var dirt: Color = palette.get("dirt", Color(0.45, 0.38, 0.29, 1.0))
	var base_color := dirt.lerp(Color(0.62, 0.50, 0.34, 1.0), 0.42)
	var base_mat := _ground_patch_material("ground_road", base_color)
	_commit_ground_mesh(base_positions, base_normals, base_alphas, base_uvs, base_tris, "RoadSurfaces", base_mat, road_root)
	var rut_color := dirt.darkened(0.24)
	var rut_mat := _ground_patch_material("ground_mud", rut_color)
	_commit_ground_mesh(rut_positions, rut_normals, rut_alphas, rut_uvs, rut_tris, "RoadRuts", rut_mat, road_root)
	# Standing water in wheel ruts along the road network.
	var puddle_positions: Array = []
	var puddle_normals: Array = []
	var puddle_alphas: Array = []
	var puddle_uvs: Array = []
	var puddle_tris: Array = []
	var puddle_count := 0
	for chain_i in range(chains.size()):
		if puddle_count >= MAX_ROAD_PUDDLES:
			break
		var chain2: Dictionary = chains[chain_i]
		var pts2: Array = chain2["points"]
		var widths2: Array = chain2["widths"]
		if pts2.size() < 2:
			continue
		var cum: Array[float] = [0.0]
		var total_len := 0.0
		for i in range(1, pts2.size()):
			total_len += (pts2[i] as Vector2).distance_to(pts2[i - 1] as Vector2)
			cum.append(total_len)
		if total_len < 26.0:
			continue
		var start_node2 := int(chain2["start_node"])
		var end_node2 := int(chain2["end_node"])
		var margin_start := 4.0
		var margin_end := 4.0
		if start_node2 >= 0 and bool(is_junction[start_node2]):
			margin_start += float(nodes[start_node2]["junction_radius"]) + 2.5
		if end_node2 >= 0 and bool(is_junction[end_node2]):
			margin_end += float(nodes[end_node2]["junction_radius"]) + 2.5
		var rng := RandomNumberGenerator.new()
		rng.seed = 88171 + chain_i * 977
		var s := margin_start + rng.randf_range(4.0, 18.0)
		while s < total_len - margin_end and puddle_count < MAX_ROAD_PUDDLES:
			var seg_i := 0
			for k in range(cum.size() - 1):
				if s >= cum[k] and s <= cum[k + 1]:
					seg_i = k
					break
			var a2: Vector2 = pts2[seg_i]
			var b2: Vector2 = pts2[seg_i + 1]
			var seg_len := maxf(0.01, a2.distance_to(b2))
			var t := clampf((s - cum[seg_i]) / seg_len, 0.0, 1.0)
			var dir := (b2 - a2) / seg_len
			var perp2 := Vector2(-dir.y, dir.x)
			var width2 := float(widths2[seg_i]) if seg_i < widths2.size() else 5.0
			var side := 1.0 if (puddle_count % 2 == 0) else -1.0
			var center := a2.lerp(b2, t) + perp2 * (side * width2 * 0.24 + rng.randf_range(-0.12, 0.12))
			if not _inside_pond(center.x, center.y, 0.8, layout) and _creek_distance(center.x, center.y, layout) > 4.0:
				var yaw_rad := atan2(-dir.y, dir.x)
				var radii := Vector2(rng.randf_range(1.05, 1.75), rng.randf_range(0.48, 0.74))
				_append_conform_ellipse_world(puddle_positions, puddle_normals, puddle_alphas, puddle_uvs, puddle_tris, center, radii, yaw_rad, ROAD_PUDDLE_OFFSET, 12, 0.38)
				puddle_count += 1
			s += rng.randf_range(22.0, 40.0)
	if puddle_count > 0:
		var puddle_mat := _water_material(palette.get("puddle", Color(0.19, 0.21, 0.22, 1.0)).lightened(0.05), 0.48, 0.76, 0.28, 0.4, 0.02, 0.015)
		_commit_ground_mesh(puddle_positions, puddle_normals, puddle_alphas, puddle_uvs, puddle_tris, "RoadPuddles", puddle_mat, road_root)


func _build_terrain_relief(palette: Dictionary, layout: Dictionary) -> void:
	var root := Node3D.new()
	root.name = "TerrainRelief"
	add_child(root)
	var half := float(layout.get("half_extent", _map_half_extent))
	var grass_tint: Color = (palette["field_olive"] as Color).darkened(0.12)
	var soil_tint: Color = (palette["soil_dark"] as Color).lightened(0.04)
	var mound_mesh := SphereMesh.new()
	mound_mesh.radius = 1.0
	mound_mesh.height = 1.0
	mound_mesh.radial_segments = 16
	mound_mesh.rings = 8
	var edge := half - 6.0
	var berms := [
		[Vector3(-edge, -0.18, 0.0), Vector3(6.0, 1.1, half * 0.62), 4.0, "ground_grass", grass_tint],
		[Vector3(edge, -0.20, 0.0), Vector3(6.0, 1.1, half * 0.62), -6.0, "ground_grass", grass_tint],
		[Vector3(0.0, -0.22, -edge), Vector3(half * 0.56, 1.0, 6.0), 2.0, "ground_grass", grass_tint],
		[Vector3(0.0, -0.20, edge), Vector3(half * 0.52, 1.05, 6.0), -3.0, "ground_dirt", soil_tint],
		[Vector3(-edge * 0.82, -0.16, -edge * 0.78), Vector3(46.0, 0.95, 32.0), 24.0, "ground_grass", grass_tint],
		[Vector3(edge * 0.80, -0.16, edge * 0.78), Vector3(48.0, 0.95, 34.0), -18.0, "ground_grass", grass_tint],
		[Vector3(-edge * 0.86, -0.18, edge * 0.84), Vector3(42.0, 1.0, 36.0), 12.0, "ground_dirt", soil_tint],
		[Vector3(edge * 0.86, -0.18, -edge * 0.82), Vector3(44.0, 1.0, 34.0), -22.0, "ground_grass", grass_tint],
	]
	for i in range(berms.size()):
		var b: Array = berms[i]
		var mound := MeshInstance3D.new()
		mound.name = "FieldBerm_%d" % i
		mound.mesh = mound_mesh
		var base_pos: Vector3 = b[0]
		mound.position = Vector3(base_pos.x, _terrain_height(base_pos.x, base_pos.z) + base_pos.y, base_pos.z)
		mound.rotation_degrees = Vector3(0.0, float(b[2]), 0.0)
		mound.scale = b[1]
		mound.material_override = _ground_patch_material(str(b[3]), b[4])
		mound.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mound)
	_build_embankments(palette, layout)


func _build_embankments(palette: Dictionary, layout: Dictionary) -> void:
	var root := Node3D.new()
	root.name = "Embankments"
	add_child(root)
	var bank_mesh := SphereMesh.new()
	bank_mesh.radius = 1.0
	bank_mesh.height = 1.0
	bank_mesh.radial_segments = 12
	bank_mesh.rings = 6
	var grass_tint: Color = (palette["field_olive"] as Color).darkened(0.14)
	var soil_tint: Color = (palette["soil_dark"] as Color).lightened(0.05)
	var grass_mat := _ground_patch_material("ground_grass", grass_tint)
	var soil_mat := _ground_patch_material("ground_dirt", soil_tint)
	var sites: Array = layout.get("sites", [])
	var hill_center := Vector3(-70.0, 0.0, -340.0)
	if sites.size() > 1:
		var hill_site: Dictionary = sites[1]
		hill_center = hill_site.get("center", hill_center)
	var lane_center := hill_center + Vector3(-64.0, 0.0, 44.0)
	var lane_mud: Color = (palette["mud"] as Color).darkened(0.10)
	_add_ground_patch(Vector3(lane_center.x, 0.0, lane_center.z), Vector2(4.2, 46.0), 90.0, lane_mud, 0.026, "ground_dirt", 0.86)
	_add_ground_patch(Vector3(lane_center.x, 0.0, lane_center.z), Vector2(1.8, 44.0), 90.0, (palette["soil_dark"] as Color).darkened(0.08), 0.040, "ground_mud", 0.78)
	var lane_water_mat := _water_material(palette.get("puddle", Color(0.19, 0.21, 0.22, 1.0)), 0.55, 0.76, 0.25, 0.5, 0.015, 0.01)
	for i in range(7):
		var local_z := -18.0 + float(i) * 6.0
		var local_x := 0.4 if i % 2 == 0 else -0.34
		var puddle_center := Vector3(lane_center.x + local_z, 0.0, lane_center.z - local_x)
		var puddle := MeshInstance3D.new()
		puddle.name = "LanePuddle_%d" % i
		var radii := Vector2(0.85 + float(i % 3) * 0.18, 1.6 + float(i % 2) * 0.45)
		puddle.mesh = _conform_ellipse_mesh(puddle_center, radii, rad_to_deg(float(i) * 1.3), 0.048, 14, 2)
		puddle.material_override = lane_water_mat
		puddle.position = puddle_center
		puddle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(puddle)
	for i in range(11):
		var lane_z := -23.0 + float(i) * 4.6
		for side in [-1.0, 1.0]:
			var wx := lane_center.x + lane_z
			var wz := lane_center.z - float(side) * 3.6
			var bank := MeshInstance3D.new()
			bank.name = "LaneBank_%d_%s" % [i, "N" if side < 0.0 else "S"]
			bank.mesh = bank_mesh
			bank.position = Vector3(wx, _terrain_height(wx, wz) + 0.06, wz)
			bank.rotation_degrees = Vector3(0.0, float(i % 3 - 1) * 4.0, 0.0)
			bank.scale = Vector3(2.9, 0.78 + 0.08 * float(i % 2), 2.1)
			bank.material_override = grass_mat if (i + (1 if side > 0.0 else 0)) % 3 != 0 else soil_mat
			bank.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(bank)
	var shoulder_banks := [
		[hill_center + Vector3(-38.0, 0.05, 24.0), 12.0, "ground_mud"],
		[hill_center + Vector3(46.0, 0.05, 26.0), -14.0, "ground_mud"],
		[hill_center + Vector3(-74.0, 0.05, -6.0), 72.0, "ground_grass"],
		[hill_center + Vector3(92.0, 0.05, 88.0), 8.0, "ground_grass"],
	]
	for i in range(shoulder_banks.size()):
		var sb: Array = shoulder_banks[i]
		var mound := MeshInstance3D.new()
		mound.name = "ShoulderBank_%d" % i
		mound.mesh = bank_mesh
		var bank_pos: Vector3 = sb[0]
		mound.position = Vector3(bank_pos.x, _terrain_height(bank_pos.x, bank_pos.z) + bank_pos.y, bank_pos.z)
		mound.rotation_degrees = Vector3(0.0, float(sb[1]), 0.0)
		mound.scale = Vector3(4.6, 0.68, 2.6)
		mound.material_override = soil_mat if str(sb[2]) == "ground_mud" else grass_mat
		mound.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mound)


func _layout_or_resolve(layout: Dictionary = {}) -> Dictionary:
	if not layout.is_empty():
		return layout
	return _ensure_layout()


func _inside_pond(x: float, z: float, margin: float = 0.0, layout: Dictionary = {}) -> bool:
	var resolved := _layout_or_resolve(layout)
	var pond: Dictionary = resolved.get("pond", {})
	var center: Vector3 = pond.get("center", Vector3.ZERO)
	var radii: Vector2 = pond.get("radii", Vector2(5.4, 3.5))
	var dx := (x - center.x) / (radii.x + margin)
	var dz := (z - center.z) / (radii.y + margin)
	return dx * dx + dz * dz <= 1.0


func _creek_distance(x: float, z: float, layout: Dictionary = {}) -> float:
	var resolved := _layout_or_resolve(layout)
	var creek: Array = resolved.get("creek", [])
	if creek.size() < 2:
		return 1000000000.0
	var point2d := Vector2(x, z)
	var best := 1000000000.0
	for i in range(creek.size() - 1):
		var a: Vector3 = creek[i]
		var b: Vector3 = creek[i + 1]
		var edge := _point_segment_distance_2d(point2d, Vector2(a.x, a.z), Vector2(b.x, b.z))
		if edge < best:
			best = edge
	return best


func _water_avoid_zones(layout: Dictionary = {}) -> Array:
	var resolved := _layout_or_resolve(layout)
	var zones: Array = []
	var pond: Dictionary = resolved.get("pond", {})
	var pcenter: Vector3 = pond.get("center", Vector3.ZERO)
	var radii: Vector2 = pond.get("radii", Vector2(5.4, 3.5))
	zones.append([Vector3(pcenter.x, 0.0, pcenter.z), maxf(radii.x, radii.y) + 2.4])
	var creek: Array = resolved.get("creek", [])
	for i in range(creek.size()):
		var p: Vector3 = creek[i]
		zones.append([Vector3(p.x, 0.0, p.z), 4.6])
		if i + 1 < creek.size():
			var q: Vector3 = creek[i + 1]
			var mid := p.lerp(q, 0.5)
			zones.append([Vector3(mid.x, 0.0, mid.z), 4.0])
	return zones


func _pond_water_mesh(center_x: float, center_z: float, radii: Vector2, yaw_deg: float, water_y: float, segments: int = 56, rings: int = 12) -> ArrayMesh:
	var seg := maxi(16, segments)
	var ring_count := maxi(4, rings)
	var yaw := deg_to_rad(yaw_deg)
	var cy := cos(yaw)
	var sy := sin(yaw)
	var outer_scale := 1.18
	var positions: Array = []
	var alphas: Array = []
	var uvs: Array = []
	var center_h := _terrain_height(center_x, center_z)
	var center_depth := water_y - center_h
	var center_t := clampf((center_depth - 0.02) / 0.55, 0.0, 1.0)
	positions.append(Vector3.ZERO)
	alphas.append(center_t * center_t * (3.0 - 2.0 * center_t))
	uvs.append(Vector2(0.5, 0.5))
	for ring_idx in range(1, ring_count + 1):
		var base_frac := outer_scale * float(ring_idx) / float(ring_count)
		for j in range(seg):
			var ang := TAU * float(j) / float(seg)
			var wobble := 1.0 + 0.045 * sin(ang * 3.0 + 0.7) + 0.028 * sin(ang * 7.0 + 1.9)
			var frac := base_frac * (0.35 + 0.65 * wobble)
			var lx_raw := cos(ang) * radii.x * frac
			var lz_raw := sin(ang) * radii.y * frac
			var lx := lx_raw * cy + lz_raw * sy
			var lz := -lx_raw * sy + lz_raw * cy
			var wx := center_x + lx
			var wz := center_z + lz
			var depth := water_y - _terrain_height(wx, wz)
			var t := clampf((depth - 0.02) / 0.55, 0.0, 1.0)
			positions.append(Vector3(lx, 0.0, lz))
			alphas.append(t * t * (3.0 - 2.0 * t))
			uvs.append(Vector2(0.5 + 0.5 * cos(ang) * frac, 0.5 + 0.5 * sin(ang) * frac))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for idx in range(positions.size()):
		st.set_normal(Vector3.UP)
		st.set_color(Color(1.0, 1.0, 1.0, float(alphas[idx])))
		st.set_uv(uvs[idx])
		st.add_vertex(positions[idx])
	for j in range(seg):
		var jn := (j + 1) % seg
		_add_up_tri(st, positions, 0, 1 + j, 1 + jn)
	for ring_idx in range(1, ring_count):
		var base_a := 1 + (ring_idx - 1) * seg
		var base_b := base_a + seg
		for j in range(seg):
			var jn2 := (j + 1) % seg
			var a0 := base_a + j
			var a1 := base_a + jn2
			var b0 := base_b + j
			var b1 := base_b + jn2
			_add_up_tri(st, positions, a0, b0, a1)
			_add_up_tri(st, positions, a1, b0, b1)
	st.generate_tangents()
	return st.commit()


func _build_water_ribbon(parent: Node3D, node_name: String, points: Array, width: float, y: float, mat: Material) -> MeshInstance3D:
	var center: Array[Vector3] = []
	for i in range(points.size() - 1):
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		for s in range(3):
			var t := float(s) / 3.0
			center.append(a.lerp(b, t))
	center.append(points[points.size() - 1])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dist := 0.0
	for i in range(center.size()):
		var p := center[i]
		var prev := center[maxi(0, i - 1)]
		var nxt := center[mini(center.size() - 1, i + 1)]
		var tangent := Vector3(nxt.x - prev.x, 0.0, nxt.z - prev.z)
		if tangent.length_squared() < 0.0001:
			tangent = Vector3(1.0, 0.0, 0.0)
		tangent = tangent.normalized()
		var perp := Vector3(-tangent.z, 0.0, tangent.x)
		var half_w := width * 0.5 * (0.82 + 0.18 * sin(float(i) * 0.9 + 0.4))
		if i > 0:
			dist += p.distance_to(center[i - 1])
		for side in [-1.0, 1.0]:
			var v: Vector3 = p + perp * (half_w * float(side))
			st.set_normal(_terrain_normal(v.x, v.z))
			st.set_uv(Vector2(0.0 if side < 0.0 else 1.0, dist / 3.2))
			st.add_vertex(Vector3(v.x, _terrain_height(v.x, v.z) + y, v.z))
	for i in range(center.size() - 1):
		var i0 := i * 2
		var i1 := i * 2 + 1
		var i2 := i0 + 2
		var i3 := i0 + 3
		st.add_index(i0)
		st.add_index(i2)
		st.add_index(i1)
		st.add_index(i1)
		st.add_index(i2)
		st.add_index(i3)
	st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _build_water_feature(palette: Dictionary, layout: Dictionary = {}) -> void:
	var resolved := _layout_or_resolve(layout)
	var terrain_model := _ensure_terrain()
	var root := Node3D.new()
	root.name = "WaterFeature"
	add_child(root)
	var puddle_tint: Color = palette.get("puddle", Color(0.19, 0.21, 0.22, 1.0))
	var mud: Color = palette["mud"]
	var pond: Dictionary = resolved.get("pond", {})
	var pond_center: Vector3 = pond.get("center", Vector3.ZERO)
	var pond_radii: Vector2 = pond.get("radii", Vector2(5.4, 3.5))
	var creek: Array = resolved.get("creek", [])
	if creek.size() < 2:
		creek = [Vector3(pond_center.x + pond_radii.x, 0, pond_center.z), Vector3(pond_center.x, 0, pond_center.z)]
	var pond_water_y := terrain_model.pond_water_level() if terrain_model.has_elevation else 0.038
	var creek_water_offset := terrain_model.creek_depth() * 0.5 if terrain_model.has_elevation else 0.038
	_add_ground_ellipse(Vector3(pond_center.x, 0.0, pond_center.z), Vector2(pond_radii.x + 2.2, pond_radii.y + 1.8), 14.0, mud, 0.022, "ground_mud", 0.66)
	_add_ground_ellipse(Vector3(pond_center.x + pond_radii.x * 0.32, 0.0, pond_center.z - pond_radii.y * 0.30), Vector2(pond_radii.x * 0.55 + 1.6, pond_radii.y * 0.6 + 1.4), 38.0, mud.darkened(0.05), 0.024, "ground_mud", 0.62)
	var pond_mat := _water_material(puddle_tint.lerp(Color(0.32, 0.37, 0.31, 1.0), 0.58), 0.48, 0.84, 0.55, 0.14, 0.03, 0.01)
	var pond_water := MeshInstance3D.new()
	pond_water.name = "PondWater"
	pond_water.mesh = _pond_water_mesh(pond_center.x, pond_center.z, pond_radii, 14.0, pond_water_y)
	pond_water.material_override = pond_mat
	pond_water.position = Vector3(pond_center.x, pond_water_y, pond_center.z)
	pond_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pond_water)
	var lobe_center_x := pond_center.x + pond_radii.x * 0.30
	var lobe_center_z := pond_center.z - pond_radii.y * 0.26
	var lobe := MeshInstance3D.new()
	lobe.name = "PondWaterLobe"
	lobe.mesh = _pond_water_mesh(lobe_center_x, lobe_center_z, Vector2(pond_radii.x * 0.56, pond_radii.y * 0.60), 38.0, pond_water_y - 0.004)
	lobe.material_override = pond_mat
	lobe.position = Vector3(lobe_center_x, pond_water_y - 0.004, lobe_center_z)
	lobe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(lobe)
	var bank_mat := _ground_patch_material("ground_mud", mud)
	_build_water_ribbon(root, "CreekBanks", creek, 8.6, 0.018, bank_mat)
	var creek_mat := _water_material(puddle_tint.lerp(Color(0.33, 0.38, 0.34, 1.0), 0.48), 0.28, 0.76, 0.62, 0.14, 0.07, 0.02)
	_build_water_ribbon(root, "CreekWater", creek, 4.6, creek_water_offset, creek_mat)
	var reed_mesh := _prepared_model_mesh("grass_tuft")
	if reed_mesh != null:
		var rng := RandomNumberGenerator.new()
		rng.seed = 88013
		var transforms: Array[Transform3D] = []
		var reed_count := mini(MAX_POND_REEDS, maxi(38, int(pond_radii.x * 3.2)))
		for i in range(reed_count):
			var ang := float(i) * TAU / float(reed_count) + rng.randf_range(-0.07, 0.07)
			var rad := 1.02 + rng.randf_range(0.0, 0.16)
			var px := pond_center.x + cos(ang) * pond_radii.x * rad
			var pz := pond_center.z + sin(ang) * pond_radii.y * rad
			var sc := rng.randf_range(1.2, 2.2)
			var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc * 0.85, sc * 1.1, sc * 0.85))
			transforms.append(Transform3D(basis, Vector3(px, _terrain_height(px, pz), pz)))
		_spawn_multimesh(reed_mesh, transforms, "PondReeds", false)


func _build_field_puddles(palette: Dictionary, layout: Dictionary = {}) -> void:
	var resolved := _layout_or_resolve(layout)
	var root := Node3D.new()
	root.name = "FieldPuddles"
	add_child(root)
	var puddle_tint: Color = palette.get("puddle", Color(0.19, 0.21, 0.22, 1.0))
	var mat := _water_material(puddle_tint, 0.4, 0.80, 0.30, 0.35)
	var defs: Array = resolved.get("puddles", [])
	for i in range(defs.size()):
		var d: Dictionary = defs[i]
		var pos: Vector3 = d.get("center", Vector3.ZERO)
		if _inside_pond(pos.x, pos.z, 0.4, resolved):
			continue
		if _creek_distance(pos.x, pos.z, resolved) < 3.0:
			continue
		var puddle := MeshInstance3D.new()
		puddle.name = "FieldPuddle_%d" % i
		var size_v: Vector2 = d.get("size", Vector2(1.4, 0.9))
		puddle.mesh = _conform_ellipse_mesh(pos, size_v, float(d.get("yaw", 0.0)), 0.028 + float(i % 3) * 0.001, 16, 2)
		puddle.material_override = mat
		puddle.position = Vector3(pos.x, 0.0, pos.z)
		puddle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(puddle)


func _add_horizon_landmark(parent: Node3D, model_name: String, pos: Vector3, yaw_deg: float, scale_v: Vector3) -> MeshInstance3D:
	var mesh := _prepared_model_mesh(model_name)
	if mesh == null:
		return null
	var inst := MeshInstance3D.new()
	inst.name = "Horizon_%s" % model_name
	inst.mesh = mesh
	inst.position = pos
	inst.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	inst.scale = scale_v
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	return inst


func _build_horizon_vista(_era: String, palette: Dictionary, layout: Dictionary = {}) -> void:
	var resolved := _layout_or_resolve(layout)
	var outer := float(resolved.get("outer_terrain_extent", _map_outer_extent))
	var half := float(resolved.get("half_extent", _map_half_extent))
	var hills := Node3D.new()
	hills.name = "HorizonHills"
	add_child(hills)
	var hill_mesh := SphereMesh.new()
	hill_mesh.radius = 1.0
	hill_mesh.height = 1.0
	hill_mesh.radial_segments = 20
	hill_mesh.rings = 10
	var hill_col: Color = (palette["outer_ground"] as Color).darkened(0.20)
	var hill_mat := _terrain_material(hill_col, palette["mud"], palette["dirt"], palette["wall_color"], palette["fog_color"], _weather_wetness(), 0.22, 0.06, 0.9, 0.08, 0.7)
	var hill_defs := [
		[Vector3(-outer * 0.74, 0.0, -outer * 0.36), Vector3(outer * 0.28, 78.0, outer * 0.32)],
		[Vector3(outer * 0.74, 0.0, outer * 0.34), Vector3(outer * 0.30, 82.0, outer * 0.28)],
		[Vector3(outer * 0.06, 0.0, -outer * 0.84), Vector3(outer * 0.40, 78.0, outer * 0.20)],
		[Vector3(-outer * 0.10, 0.0, outer * 0.84), Vector3(outer * 0.38, 72.0, outer * 0.20)],
		[Vector3(-outer * 0.84, 0.0, outer * 0.52), Vector3(outer * 0.30, 68.0, outer * 0.24)],
		[Vector3(outer * 0.82, 0.0, -outer * 0.50), Vector3(outer * 0.28, 74.0, outer * 0.24)],
	]
	for i in range(hill_defs.size()):
		var hill := MeshInstance3D.new()
		hill.name = "Ridge_%d" % i
		hill.mesh = hill_mesh
		var hp: Vector3 = hill_defs[i][0]
		var hs: Vector3 = hill_defs[i][1]
		hp.y = _outer_terrain_height(hp.x, hp.z) - hs.y * 0.34
		hill.position = hp
		hill.scale = hs
		hill.rotation_degrees = Vector3(0.0, float(i) * 37.0, 0.0)
		hill.material_override = hill_mat
		hill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hills.add_child(hill)

	var landmarks := Node3D.new()
	landmarks.name = "HorizonLandmarks"
	add_child(landmarks)
	var edge := maxf(half + 90.0, outer * 0.82)
	var landmark_defs := [
		["chapel", Vector3(-edge - 20.0, 0.0, -half * 0.72), 28.0, Vector3(3.6, 3.4, 3.6)],
		["village_house", Vector3(-edge - 40.0, 0.0, 18.0), 8.0, Vector3(3.0, 2.9, 3.0)],
		["village_house", Vector3(-edge - 24.0, 0.0, half * 0.5), -22.0, Vector3(2.9, 2.8, 2.9)],
		["barn", Vector3(-edge + 12.0, 0.0, half * 0.25), -12.0, Vector3(3.1, 3.0, 3.1)],
		["barn", Vector3(edge - 8.0, 0.0, half * 0.42), 16.0, Vector3(3.2, 3.1, 3.2)],
		["village_house", Vector3(edge + 6.0, 0.0, -half * 0.5), -30.0, Vector3(3.1, 3.0, 3.1)],
		["chapel", Vector3(half * 0.58, 0.0, -edge - 8.0), -18.0, Vector3(3.4, 3.3, 3.4)],
		["telegraph_pole", Vector3(-half * 0.46, 0.0, edge - 10.0), 12.0, Vector3(2.2, 1.8, 2.2)],
		["telegraph_pole", Vector3(half * 0.48, 0.0, edge - 4.0), -6.0, Vector3(2.2, 1.8, 2.2)],
	]
	for i in range(landmark_defs.size()):
		var ld: Array = landmark_defs[i]
		var lm_pos: Vector3 = ld[1]
		lm_pos.y = _outer_terrain_height(lm_pos.x, lm_pos.z) - 0.04
		_add_horizon_landmark(landmarks, str(ld[0]), lm_pos, float(ld[2]), ld[3])
	var smoke_defs := [
		[Vector3(-edge + 16.0, 0.0, -half * 0.62), 4, 2.4],
		[Vector3(edge - 12.0, 0.0, -half * 0.1), 3, 2.2],
		[Vector3(-half * 0.12, 0.0, -edge + 8.0), 4, 2.3],
		[Vector3(-edge + 30.0, 0.0, half * 0.58), 5, 2.6],
		[Vector3(half * 0.4, 0.0, edge - 18.0), 4, 2.4],
	]
	for sd in smoke_defs:
		var sp: Vector3 = sd[0]
		sp.y = _outer_terrain_height(sp.x, sp.z) + 0.9
		_add_smoke_column(sp, int(sd[1]), float(sd[2]))


func _build_fog_banks(palette: Dictionary, weather: Dictionary, layout: Dictionary = {}) -> void:
	if not _fog_banks.is_empty():
		return
	var resolved := _layout_or_resolve(layout)
	var base_density := float(weather.get("mist_density", 0.045))
	var fog_color: Color = (palette.get("fog_color", Color(0.56, 0.57, 0.54, 1.0)) as Color).lightened(0.08)
	var defs: Array = []
	var sites: Array = resolved.get("sites", [])
	for site in sites:
		var sc: Vector3 = (site as Dictionary).get("center", Vector3.ZERO)
		defs.append([Vector3(sc.x, _terrain_height(sc.x, sc.z) + 5.0, sc.z), Vector3(190.0, 26.0, 150.0)])
	var hub: Vector3 = (resolved.get("crossroads", {}) as Dictionary).get("center", Vector3.ZERO)
	defs.append([Vector3(hub.x - 60.0, _terrain_height(hub.x - 60.0, hub.z + 40.0) + 4.5, hub.z + 40.0), Vector3(220.0, 22.0, 170.0)])
	var pond: Dictionary = resolved.get("pond", {})
	var pc: Vector3 = pond.get("center", Vector3.ZERO)
	defs.append([Vector3(pc.x, _terrain_height(pc.x, pc.z) + 4.0, pc.z), Vector3(180.0, 20.0, 150.0)])
	var count := mini(defs.size(), MAX_FOG_BANKS)
	for i in range(count):
		var volume := FogVolume.new()
		volume.name = "GroundMist_%d" % i
		volume.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
		volume.size = defs[i][1]
		volume.position = defs[i][0]
		var fog_mat := FogMaterial.new()
		fog_mat.density = clampf(base_density * 0.32 * (0.85 + 0.06 * float(i % 3)), 0.008, 0.035)
		fog_mat.albedo = fog_color
		fog_mat.edge_fade = 0.55
		fog_mat.height_falloff = 0.35
		volume.material = fog_mat
		add_child(volume)
		_fog_banks.append(volume)


func _build_post_process(_palette: Dictionary) -> void:
	if _post_layer != null and is_instance_valid(_post_layer):
		return
	if not ResourceLoader.exists(POST_PROCESS_SHADER_PATH):
		return
	var shader_res = load(POST_PROCESS_SHADER_PATH)
	if not (shader_res is Shader):
		return
	var weather := _current_weather()
	_post_layer = CanvasLayer.new()
	_post_layer.name = "PostProcessLayer"
	_post_layer.layer = 1
	add_child(_post_layer)
	_post_rect = ColorRect.new()
	_post_rect.name = "PostProcess"
	_post_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_post_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_post_material = ShaderMaterial.new()
	_post_material.shader = shader_res as Shader
	_post_material.set_shader_parameter("vignette_strength", float(weather.get("vignette", 0.26)))
	_post_material.set_shader_parameter("grain_strength", float(weather.get("grain", 0.03)))
	_post_material.set_shader_parameter("desaturate", float(weather.get("desaturate", 0.06)))
	_post_material.set_shader_parameter("contrast", float(weather.get("contrast", 1.04)))
	_post_rect.material = _post_material
	_post_layer.add_child(_post_rect)


func _mission_avoid_zones(obj_margin: float, camp_margin: float, enemy_margin: float = 2.5, layout: Dictionary = {}) -> Array:
	var zones: Array = []
	if layout.is_empty() and _layout.is_empty():
		return zones
	var resolved := _layout_or_resolve(layout)
	var camp_center: Vector3 = resolved.get("camp_center", Vector3.ZERO)
	zones.append([Vector3(camp_center.x, 0.0, camp_center.z), float(resolved.get("camp_radius", 22.0)) + camp_margin])
	for raw_meta in resolved.get("mission_objectives", []):
		if typeof(raw_meta) != TYPE_DICTIONARY:
			continue
		var meta: Dictionary = raw_meta
		if str(meta.get("kind", "")) == "extract":
			continue
		var pos: Vector3 = meta.get("position", Vector3.ZERO)
		zones.append([Vector3(pos.x, 0.0, pos.z), float(meta.get("radius", 10.0)) + obj_margin])
		for raw_enemy in meta.get("enemy_positions", []):
			var ep: Vector3 = raw_enemy
			zones.append([Vector3(ep.x, 0.0, ep.z), 2.0 + enemy_margin])
	return zones


func _site_key_zones(site: Dictionary) -> Array:
	var zones: Array = []
	var staging: Vector3 = site.get("staging_center", Vector3.ZERO)
	zones.append([Vector3(staging.x, 0.0, staging.z), 4.0])
	for raw_pos in site.get("insertion", []):
		var p: Vector3 = raw_pos
		zones.append([Vector3(p.x, 0.0, p.z), 1.4])
	for raw_pos in site.get("objectives", []):
		var p2: Vector3 = raw_pos
		zones.append([Vector3(p2.x, 0.0, p2.z), 3.2])
	var ext: Vector3 = site.get("extraction", Vector3.ZERO)
	zones.append([Vector3(ext.x, 0.0, ext.z), 3.2])
	for raw_pos in site.get("enemy_spawns", []):
		var p3: Vector3 = raw_pos
		zones.append([Vector3(p3.x, 0.0, p3.z), 1.2])
	for raw_pos in site.get("reinforcement_spawns", []):
		var p4: Vector3 = raw_pos
		zones.append([Vector3(p4.x, 0.0, p4.z), 1.2])
	if not _layout.is_empty() and str(site.get("id", "")) == str(_layout.get("site_id", "")):
		zones.append_array(_mission_avoid_zones(3.0, 2.0, 2.0))
	return zones


func _in_depot_rail_corridor(site: Dictionary, pos: Vector3) -> bool:
	if str(site.get("profile", "")) != "depot":
		return false
	var center: Vector3 = site.get("center", Vector3.ZERO)
	return pos.x > center.x + 4.0 and pos.x < center.x + 84.0 and pos.z > center.z - 205.0 and pos.z < center.z + 205.0


func _site_prop_allowed(site: Dictionary, layout: Dictionary, pos: Vector3, footprint: float, check_rail: bool = true) -> bool:
	if _road_clearance(pos, layout) < footprint + 1.6:
		return false
	if check_rail and _in_depot_rail_corridor(site, pos):
		return false
	if _inside_pond(pos.x, pos.z, footprint + 1.0, layout):
		return false
	if _creek_distance(pos.x, pos.z, layout) < footprint + 2.2:
		return false
	for zone in _site_key_zones(site):
		var zpos: Vector3 = zone[0]
		if Vector2(pos.x - zpos.x, pos.z - zpos.z).length() < float(zone[1]) + footprint:
			return false
	for raw_col in _env_scatter_colliders:
		var record: Dictionary = raw_col as Dictionary
		var cpos: Vector3 = record.get("position", Vector3.ZERO)
		var shape_info: Dictionary = record.get("shape", {})
		var cradius := float(shape_info.get("radius", 0.4))
		if shape_info.has("size"):
			var csize: Vector3 = shape_info["size"]
			cradius = Vector2(csize.x, csize.z).length() * 0.5
		if Vector2(pos.x - cpos.x, pos.z - cpos.z).length() < footprint + cradius + 0.35:
			return false
	return true


func _add_site_prop_at(site: Dictionary, layout: Dictionary, model_name: String, pos: Vector3, size: Vector3, yaw_deg: float = 0.0, color: Color = Color(0.38, 0.34, 0.28, 1.0), with_collision: bool = true, scale_v: Vector3 = Vector3.ONE) -> StaticBody3D:
	var footprint := maxf(size.x, maxf(size.z, 0.4)) * 0.5
	if _site_prop_guard_enabled and not _site_prop_allowed(site, layout, pos, footprint):
		return null
	return _add_prop(model_name, Vector3(pos.x, pos.y, pos.z), size, yaw_deg, color, with_collision, scale_v)


func _add_site_prop_rel(site: Dictionary, layout: Dictionary, model_name: String, offset: Vector3, size: Vector3, yaw_deg: float = 0.0, color: Color = Color(0.38, 0.34, 0.28, 1.0), with_collision: bool = true, scale_v: Vector3 = Vector3.ONE) -> StaticBody3D:
	var center: Vector3 = site.get("center", Vector3.ZERO)
	return _add_site_prop_at(site, layout, model_name, Vector3(center.x + offset.x, offset.y, center.z + offset.z), size, yaw_deg, color, with_collision, scale_v)


func _add_site_prop_anchor(site: Dictionary, layout: Dictionary, anchor: Vector3, model_name: String, offset: Vector3, size: Vector3, yaw_deg: float = 0.0, color: Color = Color(0.38, 0.34, 0.28, 1.0), with_collision: bool = true, scale_v: Vector3 = Vector3.ONE) -> StaticBody3D:
	return _add_site_prop_at(site, layout, model_name, Vector3(anchor.x + offset.x, offset.y, anchor.z + offset.z), size, yaw_deg, color, with_collision, scale_v)


func _add_site_patch(anchor: Vector3, size: Vector2, yaw_deg: float, color: Color, center_y: float, kind: String, roughness: float = 0.97) -> void:
	var patch_color := color
	if not _world_palette.is_empty() and _world_palette.has("ground_color"):
		patch_color = (_world_palette["ground_color"] as Color).lerp(color, 0.48)
	_add_ground_patch(Vector3(anchor.x, 0.0, anchor.z), size, yaw_deg, patch_color, center_y, kind, roughness)


func _append_box_piece(body: StaticBody3D, pos: Vector3, size: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, with_collision: bool = true, cast_shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = STRUCTURE_VISIBILITY_RANGE
	body.add_child(mi)
	if with_collision:
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		col.position = pos
		col.rotation_degrees = rot_deg
		body.add_child(col)
	return mi


func _append_cyl_piece(body: StaticBody3D, pos: Vector3, radius: float, height: float, mat: Material, rot_deg: Vector3 = Vector3.ZERO, with_collision: bool = true, cast_shadow: bool = true, segments: int = 12) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 2
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = STRUCTURE_VISIBILITY_RANGE
	body.add_child(mi)
	if with_collision:
		var col := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = radius
		shape.height = height
		col.shape = shape
		col.position = pos
		col.rotation_degrees = rot_deg
		body.add_child(col)
	return mi


func _add_structure_group(node_name: String, site: Dictionary, layout: Dictionary, anchor: Vector3, yaw_deg: float, pieces: Array, check_guard: bool = true, check_rail: bool = true) -> StaticBody3D:
	var yaw := deg_to_rad(yaw_deg)
	if check_guard and not site.is_empty():
		for raw_piece in pieces:
			if typeof(raw_piece) != TYPE_DICTIONARY:
				continue
			var piece: Dictionary = raw_piece
			var local_pos: Vector3 = piece.get("pos", Vector3.ZERO)
			var size: Vector3 = piece.get("size", Vector3.ONE)
			var world := _yaw_local_to_world(Vector3(anchor.x, 0.0, anchor.z), yaw, local_pos.x, local_pos.z)
			var footprint := Vector2(size.x, size.z).length() * 0.5
			if not _site_prop_allowed(site, layout, world, footprint, check_rail):
				return null
	var ground_y := _terrain_height(anchor.x, anchor.z)
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = Vector3(anchor.x, ground_y, anchor.z)
	body.rotation.y = yaw
	body.collision_layer = 1
	body.collision_mask = 1
	add_child(body)
	for raw_piece in pieces:
		if typeof(raw_piece) != TYPE_DICTIONARY:
			continue
		var piece: Dictionary = raw_piece
		var pos: Vector3 = piece.get("pos", Vector3.ZERO)
		var size: Vector3 = piece.get("size", Vector3.ONE)
		var kind := str(piece.get("kind", "concrete"))
		var tint: Color = piece.get("tint", Color(0.7, 0.68, 0.62, 1.0))
		var metallic := 0.14 if kind == "metal" else 0.0
		var mat := _triplanar_environment_material(kind, tint, float(piece.get("uv", 0.5)), 0.9, metallic)
		var rot: Vector3 = piece.get("rot", Vector3.ZERO)
		var collide := bool(piece.get("collision", true))
		var shadow := bool(piece.get("shadow", true))
		if str(piece.get("shape", "box")) == "cyl":
			_append_cyl_piece(body, pos, float(piece.get("radius", maxf(size.x, size.z) * 0.5)), float(piece.get("height", size.y)), mat, rot, collide, shadow, int(piece.get("segments", 12)))
		else:
			_append_box_piece(body, pos, size, mat, rot, collide, shadow)
	return body


func _layout_key_anchor_zones(layout: Dictionary, skip_point: Vector3 = Vector3(99999.0, 0.0, 99999.0), skip_radius: float = 12.0) -> Array:
	var zones: Array = []
	zones.append_array(_rail_corridor_zones(layout))
	for raw_site in layout.get("sites", []):
		if typeof(raw_site) != TYPE_DICTIONARY:
			continue
		zones.append_array(_site_key_zones(raw_site as Dictionary))
	for raw_hamlet in layout.get("hamlets", []):
		if typeof(raw_hamlet) != TYPE_DICTIONARY:
			continue
		var hc: Vector3 = (raw_hamlet as Dictionary).get("center", Vector3.ZERO)
		if Vector2(hc.x - skip_point.x, hc.z - skip_point.z).length() > skip_radius:
			zones.append([Vector3(hc.x, 0.0, hc.z), 20.0])
	var cross: Dictionary = layout.get("crossroads", {})
	if typeof(cross) == TYPE_DICTIONARY and not (cross as Dictionary).is_empty():
		var hub: Vector3 = (cross as Dictionary).get("center", Vector3.ZERO)
		if Vector2(hub.x - skip_point.x, hub.z - skip_point.z).length() > skip_radius:
			zones.append([Vector3(hub.x, 0.0, hub.z), 30.0])
	return zones


func _world_guard_allows(layout: Dictionary, zones: Array, pos: Vector3, footprint: float) -> bool:
	if _road_clearance(pos, layout) < footprint + 1.35:
		return false
	if _inside_pond(pos.x, pos.z, footprint + 1.6, layout):
		return false
	if _creek_distance(pos.x, pos.z, layout) < footprint + 2.4:
		return false
	if _placement_blocked(pos, zones, footprint + 0.35):
		return false
	return true


func _add_guarded_prop(layout: Dictionary, zones: Array, model_name: String, pos: Vector3, size: Vector3, yaw_deg: float, color: Color, scale_v: Vector3 = Vector3.ONE, with_collision: bool = true) -> StaticBody3D:
	var footprint := maxf(size.x, maxf(size.z, 0.35)) * 0.5
	if not _world_guard_allows(layout, zones, pos, footprint):
		return null
	var body := _add_prop(model_name, Vector3(pos.x, 0.0, pos.z), size, yaw_deg, color, with_collision, scale_v)
	zones.append([Vector3(pos.x, 0.0, pos.z), footprint])
	return body


func _add_wall_line(layout: Dictionary, zones: Array, a: Vector2, b: Vector2, model_name: String, size: Vector3, spacing: float, color: Color, scale_v: Vector3 = Vector3.ONE) -> int:
	var flat := b - a
	var length := flat.length()
	if length < 0.5:
		return 0
	var dir := flat / length
	var yaw := rad_to_deg(atan2(-dir.y, dir.x))
	var count := maxi(1, int(round(length / maxf(1.0, spacing))))
	var placed := 0
	for i in range(count):
		var t := (float(i) + 0.5) / float(count)
		var p := a.lerp(b, t)
		if _add_guarded_prop(layout, zones, model_name, Vector3(p.x, 0.0, p.y), size, yaw, color, scale_v, true) != null:
			placed += 1
	return placed


func _hamlet_local(center: Vector3, yaw: float, lx: float, lz: float) -> Vector3:
	return Vector3(center.x + lx * cos(yaw) + lz * sin(yaw), 0.0, center.z - lx * sin(yaw) + lz * cos(yaw))


func _build_hamlets(palette: Dictionary, layout: Dictionary) -> void:
	var hamlets: Array = layout.get("hamlets", [])
	if hamlets.is_empty():
		return
	var dirt: Color = palette["dirt"]
	var h_index := 0
	for raw_hamlet in hamlets:
		if typeof(raw_hamlet) != TYPE_DICTIONARY:
			continue
		var hamlet: Dictionary = raw_hamlet
		var center: Vector3 = hamlet.get("center", Vector3.ZERO)
		var yaw_deg := float(hamlet.get("yaw", 0.0))
		var yaw := deg_to_rad(yaw_deg)
		var mirror := -1.0 if h_index % 2 == 1 else 1.0
		_add_ground_patch(Vector3(center.x, 0.0, center.z), Vector2(30.0, 24.0), yaw_deg, (dirt as Color).darkened(0.06), 0.016, "ground_dirt", 0.97)
		var zones := _layout_key_anchor_zones(layout, Vector3(center.x, 0.0, center.z), 10.0)
		zones.append([Vector3(center.x, 0.0, center.z), 4.0])
		var defs := [
			["village_house", Vector3(-13.0 * mirror, 0.0, -8.0), Vector3(5.4, 5.0, 4.6), 12.0, Color(0.50, 0.46, 0.38, 1.0), Vector3(1.02, 1.0, 1.02)],
			["village_house", Vector3(13.0 * mirror, 0.0, 8.5), Vector3(5.0, 4.7, 4.2), -14.0, Color(0.48, 0.44, 0.36, 1.0), Vector3(0.96, 0.94, 0.98)],
			["barn", Vector3(12.0 * mirror, 0.0, -9.0), Vector3(7.0, 5.6, 5.5), -18.0, Color(0.34, 0.26, 0.18, 1.0), Vector3.ONE],
			["hut", Vector3(-12.5 * mirror, 0.0, 9.5), Vector3(3.1, 3.0, 2.9), 28.0, Color(0.32, 0.30, 0.25, 1.0), Vector3(1.05, 1.08, 1.05)],
			["well", Vector3(-2.5 * mirror, 0.0, 5.8), Vector3(2.0, 2.5, 2.0), 0.0, Color(0.36, 0.35, 0.32, 1.0), Vector3.ONE],
			["haystack", Vector3(18.5 * mirror, 0.0, 2.5), Vector3(2.5, 2.9, 2.5), 10.0, Color(0.44, 0.37, 0.24, 1.0), Vector3.ONE],
			["haystack", Vector3(4.5 * mirror, 0.0, -13.8), Vector3(2.4, 2.7, 2.4), -20.0, Color(0.44, 0.37, 0.24, 1.0), Vector3.ONE],
			["cart", Vector3(-6.5 * mirror, 0.0, 11.0), Vector3(2.0, 1.9, 3.0), -35.0, Color(0.32, 0.23, 0.15, 1.0), Vector3.ONE],
			["telegraph_pole", Vector3(-17.0 * mirror, 0.0, 6.5), Vector3(0.5, 7.2, 0.5), 8.0, Color(0.30, 0.24, 0.18, 1.0), Vector3(0.95, 0.92, 0.95)],
			["fence", Vector3(5.0 * mirror, 0.0, 14.0), Vector3(3.3, 1.2, 0.32), 4.0, Color(0.36, 0.28, 0.18, 1.0), Vector3.ONE],
			["fence", Vector3(8.6 * mirror, 0.0, 14.2), Vector3(3.3, 1.2, 0.32), -2.0, Color(0.36, 0.28, 0.18, 1.0), Vector3.ONE],
			["stone_wall", Vector3(-17.5 * mirror, 0.0, -2.0), Vector3(3.8, 1.15, 0.7), 80.0, Color(0.38, 0.37, 0.34, 1.0), Vector3.ONE],
			["hedgerow", Vector3(15.5 * mirror, 0.0, 13.0), Vector3(4.0, 1.65, 1.3), 15.0, Color(0.18, 0.24, 0.16, 1.0), Vector3.ONE],
			["hedgerow", Vector3(-1.0, 0.0, -15.5), Vector3(4.0, 1.65, 1.3), 3.0, Color(0.18, 0.24, 0.16, 1.0), Vector3.ONE],
		]
		for raw_def in defs:
			var d: Array = raw_def
			var off: Vector3 = d[1]
			var wp := _hamlet_local(center, yaw, off.x, off.z)
			_add_guarded_prop(layout, zones, str(d[0]), wp, d[2], yaw_deg + float(d[3]), d[4], d[5], true)
		for oi in range(3):
			for oj in range(2):
				var ox := (18.5 + float(oi) * 5.6) * mirror
				var oz := -14.0 + float(oj) * 4.8
				var tree_pos := _hamlet_local(center, yaw, ox, oz)
				_add_guarded_prop(layout, zones, "pine_tree", tree_pos, Vector3(0.62, 4.1, 0.62), 20.0 + float(oi * 17 + oj * 29), Color(0.24, 0.29, 0.20, 1.0), Vector3(1.3, 1.32, 1.3), true)
		var a2 := _hamlet_local(center, yaw, -20.0 * mirror, 12.0)
		var b2 := _hamlet_local(center, yaw, -4.0 * mirror, 15.0)
		_add_wall_line(layout, zones, Vector2(a2.x, a2.z), Vector2(b2.x, b2.z), "stone_wall", Vector3(3.8, 1.15, 0.7), 3.8, Color(0.38, 0.37, 0.34, 1.0))
		h_index += 1


func _add_roadside_prop(layout: Dictionary, zones: Array, a: Vector2, b: Vector2, t: float, side: float, offset: float, model_name: String, size: Vector3, yaw_offset: float, color: Color, scale_v: Vector3 = Vector3.ONE) -> StaticBody3D:
	var flat := b - a
	var length := flat.length()
	if length < 1.0:
		return null
	var dir := flat / length
	var normal := Vector2(-dir.y, dir.x) * side
	var p := a + flat * t + normal * offset
	var yaw := rad_to_deg(atan2(-dir.y, dir.x)) + yaw_offset
	return _add_guarded_prop(layout, zones, model_name, Vector3(p.x, 0.0, p.y), size, yaw, color, scale_v, true)


func _build_rural_props(palette: Dictionary, layout: Dictionary) -> void:
	var zones := _layout_key_anchor_zones(layout, Vector3.ZERO, 0.0)
	var pole_size := Vector3(0.5, 7.2, 0.5)
	var pole_col := Color(0.30, 0.24, 0.18, 1.0)
	var pole_scale := Vector3(0.95, 0.92, 0.95)
	var main_ns := Vector2(0.0, 1010.0)
	var main_ns_b := Vector2(0.0, -1010.0)
	for item in [[0.32, 1.0], [0.42, -1.0], [0.62, 1.0], [0.71, -1.0], [0.84, 1.0], [0.18, -1.0]]:
		_add_roadside_prop(layout, zones, main_ns, main_ns_b, float(item[0]), float(item[1]), 7.6, "telegraph_pole", pole_size, 0.0, pole_col, pole_scale)
	var main_ew := Vector2(-1010.0, 0.0)
	var main_ew_b := Vector2(1010.0, 0.0)
	for item in [[0.24, 1.0], [0.36, -1.0], [0.58, 1.0], [0.68, -1.0], [0.82, 1.0], [0.16, -1.0]]:
		_add_roadside_prop(layout, zones, main_ew, main_ew_b, float(item[0]), float(item[1]), 7.6, "telegraph_pole", pole_size, 0.0, pole_col, pole_scale)
	var wreck_size := Vector3(2.4, 2.1, 5.4)
	var wreck_col := Color(0.24, 0.21, 0.18, 1.0)
	var wrecks := [
		[Vector2(-180.0, 150.0), Vector2(-340.0, 300.0), 0.45, 1.0, 12.0],
		[Vector2(-160.0, -140.0), Vector2(-320.0, -300.0), 0.55, -1.0, 13.0],
		[Vector2(180.0, -160.0), Vector2(360.0, -330.0), 0.6, 1.0, 12.5],
		[Vector2(220.0, 220.0), Vector2(400.0, 380.0), 0.5, -1.0, 12.5],
		[Vector2(0.0, 0.0), Vector2(180.0, -160.0), 0.28, 1.0, 12.0],
	]
	for raw_w in wrecks:
		var w: Array = raw_w
		_add_roadside_prop(layout, zones, w[0], w[1], float(w[2]), float(w[3]), float(w[4]), "wrecked_truck", wreck_size, 24.0, wreck_col, Vector3.ONE)
	var extras := [
		["haystack", Vector3(-260.0, 0.0, 330.0), Vector3(2.5, 2.9, 2.5), 12.0, Color(0.44, 0.37, 0.24, 1.0)],
		["haystack", Vector3(520.0, 0.0, 140.0), Vector3(2.4, 2.7, 2.4), -22.0, Color(0.44, 0.37, 0.24, 1.0)],
		["cart", Vector3(-520.0, 0.0, -80.0), Vector3(2.0, 1.9, 3.0), 32.0, Color(0.32, 0.23, 0.15, 1.0)],
		["cart", Vector3(170.0, 0.0, 660.0), Vector3(2.0, 1.9, 3.0), -18.0, Color(0.32, 0.23, 0.15, 1.0)],
		["wrecked_truck", Vector3(-70.0, 0.0, -410.0), Vector3(2.4, 2.1, 5.4), 68.0, Color(0.24, 0.21, 0.18, 1.0)],
		["well", Vector3(640.0, 0.0, 260.0), Vector3(2.0, 2.5, 2.0), 0.0, Color(0.36, 0.35, 0.32, 1.0)],
	]
	for raw_e in extras:
		var e: Array = raw_e
		var ep: Vector3 = e[1]
		_add_guarded_prop(layout, zones, str(e[0]), ep, e[2], float(e[3]), e[4], Vector3.ONE, true)


func _creek_road_crossings(layout: Dictionary) -> Array:
	var crossings: Array = []
	var creek: Array = layout.get("creek", [])
	if creek.size() < 2:
		return crossings
	for raw_road in layout.get("roads", []):
		if typeof(raw_road) != TYPE_DICTIONARY:
			continue
		var road: Dictionary = raw_road
		var a: Vector3 = road.get("a", Vector3.ZERO)
		var b: Vector3 = road.get("b", Vector3.ZERO)
		var rx := b.x - a.x
		var rz := b.z - a.z
		for i in range(creek.size() - 1):
			var p: Vector3 = creek[i]
			var q: Vector3 = creek[i + 1]
			var sx := q.x - p.x
			var sz := q.z - p.z
			var denom := rx * sz - rz * sx
			if absf(denom) < 0.0001:
				continue
			var t := ((p.x - a.x) * sz - (p.z - a.z) * sx) / denom
			var u := ((p.x - a.x) * rz - (p.z - a.z) * rx) / denom
			if t <= 0.001 or t >= 0.999 or u <= 0.001 or u >= 0.999:
				continue
			var pos := Vector3(a.x + rx * t, 0.0, a.z + rz * t)
			var duplicate := false
			for raw_existing in crossings:
				var existing: Dictionary = raw_existing
				var ep: Vector3 = existing.get("pos", Vector3.ZERO)
				if Vector2(pos.x - ep.x, pos.z - ep.z).length() < 6.0:
					duplicate = true
					break
			if duplicate:
				continue
			var dir := Vector3(rx, 0.0, rz).normalized()
			crossings.append({"pos": pos, "dir": dir, "road": str(road.get("id", "")), "width": float(road.get("width", 5.0))})
	crossings.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		var px: Vector3 = x.get("pos", Vector3.ZERO)
		var py: Vector3 = y.get("pos", Vector3.ZERO)
		if absf(px.x - py.x) > 0.01:
			return px.x < py.x
		return px.z < py.z
	)
	return crossings


func _add_stone_bridge(crossing: Dictionary, _palette: Dictionary) -> StaticBody3D:
	var pos: Vector3 = crossing.get("pos", Vector3.ZERO)
	var dir: Vector3 = crossing.get("dir", Vector3(0.0, 0.0, 1.0))
	if dir.length_squared() < 0.001:
		dir = Vector3(0.0, 0.0, 1.0)
	dir = dir.normalized()
	var road_width := maxf(5.2, float(crossing.get("width", 5.2)) + 0.8)
	var yaw := atan2(dir.x, dir.z)
	var ground_y := _terrain_height(pos.x, pos.z)
	var body := StaticBody3D.new()
	body.name = "Bridge_%s_%d" % [str(crossing.get("road", "creek")), _bridge_sequence]
	_bridge_sequence += 1
	body.position = Vector3(pos.x, ground_y, pos.z)
	body.rotation.y = yaw
	body.collision_layer = 1
	body.collision_mask = 1
	add_child(body)
	var stone_mat := _triplanar_environment_material("rock", Color(0.72, 0.70, 0.64, 1.0), 0.5, 0.94)
	var deck_mat := _triplanar_environment_material("cobble", Color(0.70, 0.68, 0.62, 1.0), 0.55, 0.94)
	var span := 14.0
	var half_span := span * 0.5
	var end_a := _terrain_height(pos.x + dir.x * half_span, pos.z + dir.z * half_span)
	var end_b := _terrain_height(pos.x - dir.x * half_span, pos.z - dir.z * half_span)
	var deck_y := maxf(end_a, end_b) + 0.24
	var local_deck_y := deck_y - ground_y
	_append_box_piece(body, Vector3(0.0, local_deck_y - 0.21, 0.0), Vector3(road_width, 0.42, span + 1.6), deck_mat, Vector3.ZERO, true, true)
	for side in [-1.0, 1.0]:
		_append_box_piece(body, Vector3(float(side) * (road_width * 0.5 - 0.28), local_deck_y + 0.46, 0.0), Vector3(0.56, 0.92, span + 1.8), stone_mat, Vector3.ZERO, true, true)
	for pier_z in [-half_span * 0.36, half_span * 0.36]:
		var pier_h := local_deck_y + 3.8
		_append_box_piece(body, Vector3(0.0, local_deck_y - 0.42 - pier_h * 0.5, float(pier_z)), Vector3(road_width - 1.0, pier_h, 1.6), stone_mat, Vector3.ZERO, true, false)
	var ramp_len := 4.4
	var ramp_start := half_span + 0.8
	for end_sign in [1.0, -1.0]:
		var sign_v := float(end_sign)
		var end_xz := Vector3(pos.x + dir.x * ramp_start * sign_v, 0.0, pos.z + dir.z * ramp_start * sign_v)
		var far_xz := Vector3(pos.x + dir.x * (ramp_start + ramp_len) * sign_v, 0.0, pos.z + dir.z * (ramp_start + ramp_len) * sign_v)
		var near_ground := _terrain_height(end_xz.x, end_xz.z)
		var far_ground := _terrain_height(far_xz.x, far_xz.z)
		var start_y := deck_y
		var drop := maxf(0.12, start_y - far_ground)
		var angle := atan2(drop, ramp_len)
		var center_local_z := sign_v * (ramp_start + ramp_len * 0.5)
		var center_local_y := (start_y + far_ground) * 0.5 - ground_y - 0.14
		var ramp_len_3d := sqrt(ramp_len * ramp_len + drop * drop) + 0.25
		_append_box_piece(body, Vector3(0.0, center_local_y, center_local_z), Vector3(road_width - 0.32, 0.3, ramp_len_3d), deck_mat, Vector3(angle * sign_v, 0.0, 0.0), true, true)
		if near_ground > far_ground + 1.2:
			_append_box_piece(body, Vector3(0.0, (near_ground + far_ground) * 0.5 - ground_y - 0.95, center_local_z), Vector3(road_width - 1.2, maxf(0.5, near_ground - far_ground + 0.6), ramp_len * 0.7), stone_mat, Vector3.ZERO, true, false)
	return body


func _build_bridges(layout: Dictionary, palette: Dictionary) -> void:
	for raw_crossing in _creek_road_crossings(layout):
		_add_stone_bridge(raw_crossing as Dictionary, palette)


func _build_crossroads(palette: Dictionary, layout: Dictionary) -> void:
	var site: Dictionary = layout.get("site", {})
	if site.is_empty():
		return
	var cross: Dictionary = layout.get("crossroads", {})
	var hub: Vector3 = cross.get("center", Vector3.ZERO)
	var dirt: Color = palette["dirt"]
	var cross_zones := _layout_key_anchor_zones(layout, Vector3(hub.x, 0.0, hub.z), 10.0)
	cross_zones.append([Vector3(hub.x, 0.0, hub.z), 7.0])
	_add_ground_patch(Vector3(hub.x, 0.0, hub.z), Vector2(42.0, 38.0), 0.0, Color(0.48, 0.46, 0.41, 1.0), 0.025, "ground_cobble", 0.95)
	_add_ground_patch(Vector3(hub.x, 0.0, hub.z), Vector2(24.0, 22.0), 6.0, (dirt as Color).darkened(0.02), 0.030, "ground_dirt", 0.97)
	var sign_angle := deg_to_rad(22.0)
	var sign_pos := Vector3(hub.x + cos(sign_angle) * 22.0, 0.0, hub.z + sin(sign_angle) * 22.0)
	_add_guarded_prop(layout, cross_zones, "telegraph_pole", sign_pos, Vector3(0.5, 7.2, 0.5), 18.0, Color(0.30, 0.24, 0.18, 1.0), Vector3(0.95, 0.92, 0.95), true)
	var lines: Array[String] = ["COTENTIN CROSSROADS"]
	for raw_site in layout.get("sites", []):
		var s: Dictionary = raw_site
		var sc: Vector3 = s.get("center", Vector3.ZERO)
		lines.append("%s  (%dm)" % [str(s.get("name", "")), int(round(Vector2(sc.x - hub.x, sc.z - hub.z).length()))])
	var sign := Label3D.new()
	sign.name = "CrossroadsSign"
	sign.text = "\n".join(lines)
	sign.position = Vector3(sign_pos.x, _terrain_height(sign_pos.x, sign_pos.z) + 3.1, sign_pos.z)
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.modulate = Color(0.92, 0.89, 0.76, 1.0)
	add_child(sign)

	# Market stalls tucked into the road wedges around the square.
	for stall_idx in range(4):
		var ang := deg_to_rad([22.0, 112.0, 202.0, 292.0][stall_idx] + 4.0)
		var r := 25.5
		var stall_pos := Vector3(hub.x + cos(ang) * r, 0.0, hub.z + sin(ang) * r)
		var wood := Color(0.44, 0.35, 0.24, 1.0)
		var canvas := Color(0.60, 0.57, 0.46, 1.0)
		var pieces := [
			{"pos": Vector3(-1.4, 1.15, -0.9), "size": Vector3(0.13, 2.3, 0.13), "kind": "wood", "tint": wood},
			{"pos": Vector3(1.4, 1.15, -0.9), "size": Vector3(0.13, 2.3, 0.13), "kind": "wood", "tint": wood},
			{"pos": Vector3(-1.4, 1.15, 0.9), "size": Vector3(0.13, 2.3, 0.13), "kind": "wood", "tint": wood},
			{"pos": Vector3(1.4, 1.15, 0.9), "size": Vector3(0.13, 2.3, 0.13), "kind": "wood", "tint": wood},
			{"pos": Vector3(0.0, 0.48, 0.55), "size": Vector3(2.9, 0.95, 0.72), "kind": "wood", "tint": Color(0.40, 0.31, 0.21, 1.0)},
			{"pos": Vector3(0.0, 2.42, 0.0), "size": Vector3(3.4, 0.10, 2.5), "kind": "fabric", "tint": canvas, "rot": Vector3(4.0, 0.0, 0.0), "collision": false},
		]
		var stall := _add_structure_group("MarketStall_%d" % stall_idx, site, layout, stall_pos, rad_to_deg(ang) + 90.0, pieces, true, true)
		if stall != null:
			cross_zones.append([Vector3(stall_pos.x, 0.0, stall_pos.z), 2.2])
			var crate_pos := stall_pos + Vector3(cos(ang + 1.2) * 2.8, 0.0, sin(ang + 1.2) * 2.8)
			_add_guarded_prop(layout, cross_zones, "crate", crate_pos, Vector3(1.3, 1.1, 1.0), rad_to_deg(ang) + 18.0, Color(0.38, 0.34, 0.28, 1.0), Vector3(1.08, 1.05, 1.05), true)
			var barrel_pos := stall_pos + Vector3(cos(ang - 1.4) * 2.6, 0.0, sin(ang - 1.4) * 2.6)
			_add_guarded_prop(layout, cross_zones, "barrel", barrel_pos, Vector3(0.68, 1.0, 0.68), 0.0, Color(0.25, 0.28, 0.22, 1.0), Vector3.ONE, true)

	# Walled crossroads hamlet: houses, barns and huts in the road wedges.
	var wedge_angles := [22.0, 67.0, 112.0, 160.0, 200.0, 250.0, 295.0, 338.0]
	var hamlet_rng := RandomNumberGenerator.new()
	hamlet_rng.seed = 46013
	for wi in range(wedge_angles.size()):
		var ang2 := deg_to_rad(float(wedge_angles[wi]) + hamlet_rng.randf_range(-3.0, 3.0))
		var rad2 := 42.0 + float(wi % 2) * 4.0 + hamlet_rng.randf_range(-2.0, 2.0)
		var hp := Vector3(hub.x + cos(ang2) * rad2, 0.0, hub.z + sin(ang2) * rad2)
		var h_model := "village_house"
		var h_size := Vector3(5.4, 5.0, 4.6)
		var h_scale := Vector3(1.02, 1.0, 1.02)
		if wi % 4 == 1:
			h_model = "hut"
			h_size = Vector3(3.1, 3.0, 2.9)
			h_scale = Vector3(1.08, 1.1, 1.08)
		elif wi % 4 == 3:
			h_model = "barn"
			h_size = Vector3(7.0, 5.6, 5.5)
			h_scale = Vector3(0.95, 0.94, 0.95)
		var h_yaw := rad_to_deg(ang2) + 90.0 + hamlet_rng.randf_range(-12.0, 12.0)
		if _add_guarded_prop(layout, cross_zones, h_model, hp, h_size, h_yaw, Color(0.50, 0.46, 0.38, 1.0), h_scale, true) != null:
			continue
		# Retry on an outer ring if the inner wedge was blocked by a road shoulder.
		var rad3 := 64.0 + float(wi % 2) * 8.0
		var hp2 := Vector3(hub.x + cos(ang2) * rad3, 0.0, hub.z + sin(ang2) * rad3)
		_add_guarded_prop(layout, cross_zones, h_model, hp2, h_size, h_yaw + 14.0, Color(0.50, 0.46, 0.38, 1.0), h_scale, true)

	var cross_extras := [
		["well", Vector3(0.0, 0.0, 0.0), 0.0, 22.0],
		["sandbag", Vector3(0.0, 0.0, 0.0), 0.0, 67.0],
		["sandbag", Vector3(0.0, 0.0, 0.0), 70.0, 112.0],
		["crate", Vector3(0.0, 0.0, 0.0), 0.0, 160.0],
		["barrel", Vector3(0.0, 0.0, 0.0), 0.0, 160.0],
		["crate", Vector3(0.0, 0.0, 0.0), 0.0, 250.0],
		["stone_wall", Vector3(0.0, 0.0, 0.0), 0.0, 292.0],
		["hedgerow", Vector3(0.0, 0.0, 0.0), 0.0, 338.0],
		["rubble_pile", Vector3(0.0, 0.0, 0.0), 0.0, 295.0],
	]
	for raw_item in cross_extras:
		var it: Array = raw_item
		var ia := deg_to_rad(float(it[3]))
		var ir := 20.5 if float(it[2]) == 0.0 else float(it[2])
		var ip := Vector3(hub.x + cos(ia) * ir, 0.0, hub.z + sin(ia) * ir)
		var imodel := str(it[0])
		var isize := Vector3(1.2, 1.0, 1.0)
		var iscale := Vector3.ONE
		if imodel == "well":
			isize = Vector3(2.0, 2.5, 2.0)
		elif imodel == "sandbag":
			isize = Vector3(2.4, 0.95, 0.9)
		elif imodel == "stone_wall":
			isize = Vector3(3.8, 1.15, 0.7)
		elif imodel == "hedgerow":
			isize = Vector3(4.0, 1.65, 1.3)
		elif imodel == "rubble_pile":
			isize = Vector3(2.4, 0.8, 1.6)
		_add_guarded_prop(layout, cross_zones, imodel, ip, isize, rad_to_deg(ia) + 90.0, Color(0.38, 0.36, 0.31, 1.0), iscale, true)

	# Fuel dump and aid-post cluster on the outer hamlet ring.
	for dump_i in range(3):
		var da := deg_to_rad(67.0 + float(dump_i) * 4.0)
		var dp := Vector3(hub.x + cos(da) * (88.0 + float(dump_i) * 2.0), 0.0, hub.z + sin(da) * (88.0 + float(dump_i) * 2.0))
		if dump_i == 0:
			_add_guarded_prop(layout, cross_zones, "hut", dp, Vector3(3.1, 3.0, 2.9), 24.0, Color(0.32, 0.30, 0.25, 1.0), Vector3(1.05, 1.08, 1.05), true)
		elif dump_i == 1:
			_add_guarded_prop(layout, cross_zones, "barrel", dp, Vector3(0.68, 1.0, 0.68), 0.0, Color(0.25, 0.28, 0.22, 1.0), Vector3.ONE, true)
		else:
			_add_guarded_prop(layout, cross_zones, "crate", dp, Vector3(1.3, 1.1, 1.0), 16.0, Color(0.38, 0.34, 0.28, 1.0), Vector3(1.08, 1.05, 1.05), true)

	_add_lamp_post(Vector3(hub.x + 8.2, 0.0, hub.z + 19.3), Color(1.0, 0.74, 0.44, 1.0), 1.0, 9.5)
	_add_lamp_post(Vector3(hub.x - 8.2, 0.0, hub.z - 19.3), Color(1.0, 0.74, 0.44, 1.0), 0.9, 9.0)
	_add_lamp_post(Vector3(hub.x - 19.0, 0.0, hub.z + 8.6), Color(1.0, 0.74, 0.44, 1.0), 0.9, 9.0)


func _build_sites(palette: Dictionary, layout: Dictionary) -> void:
	var active_id := str(layout.get("site_id", ""))
	_remote_site_roots.clear()
	_remote_sites_built.clear()
	_site_visual_nodes.clear()
	_site_visibility_state.clear()
	_remote_sites_built[active_id] = true
	for raw_site in layout.get("sites", []):
		var site: Dictionary = raw_site
		var site_id := str(site.get("id", ""))
		if site_id == active_id:
			var before: Dictionary = {}
			for child in get_children():
				before[child.get_instance_id()] = true
			_build_site_full(site, palette, layout)
			_record_site_visual_nodes(site_id, before)
			_site_visibility_state[site_id] = true
		else:
			_build_site_sparse(site, palette, layout)


func _record_site_visual_nodes(site_id: String, before: Dictionary) -> void:
	var nodes: Array = []
	for child in get_children():
		if not before.has(child.get_instance_id()) and child is Node3D:
			nodes.append(child)
	_site_visual_nodes[site_id] = nodes


func _refresh_site_visibility(player_pos: Vector3, active_id: String) -> void:
	for raw_site in _layout.get("sites", []):
		var site: Dictionary = raw_site
		var site_id := str(site.get("id", ""))
		if not _site_visual_nodes.has(site_id):
			continue
		var center: Vector3 = site.get("center", Vector3.ZERO)
		var dist := Vector2(player_pos.x - center.x, player_pos.z - center.z).length()
		var was_visible := bool(_site_visibility_state.get(site_id, true))
		var limit := SITE_VISIBLE_RADIUS if was_visible else SITE_STREAM_RADIUS
		var show := dist <= limit
		if show == was_visible:
			continue
		_site_visibility_state[site_id] = show
		for node in _site_visual_nodes[site_id]:
			var node3d := node as Node3D
			if node3d == null or not is_instance_valid(node3d):
				continue
			node3d.visible = show
			_disable_site_colliders(node3d, not show)


func _disable_site_colliders(root: Node, disabled: bool) -> void:
	if root is CollisionShape3D:
		(root as CollisionShape3D).disabled = disabled
	for child in root.get_children():
		_disable_site_colliders(child, disabled)


func _build_site_full(site: Dictionary, palette: Dictionary, layout: Dictionary) -> void:
	_build_staging_cluster(site, palette, layout)
	var profile := str(site.get("profile", "village"))
	match profile:
		"strongpoint":
			_build_site_strongpoint(site, palette, layout)
		"depot":
			_build_site_depot(site, palette, layout)
		"farmstead":
			_build_site_farmstead(site, palette, layout)
		_:
			_build_site_village(site, palette, layout)
	_build_extraction_cluster(site, palette, layout)
	_build_sector_buildings(site, palette, layout)


func _build_site_sparse(site: Dictionary, palette: Dictionary, layout: Dictionary) -> void:
	var site_id := str(site.get("id", ""))
	var root := Node3D.new()
	root.name = "RemoteSite_%s" % site_id
	add_child(root)
	var center: Vector3 = site.get("center", Vector3.ZERO)
	var profile := str(site.get("profile", "village"))
	match profile:
		"strongpoint":
			_add_model_instance(root, "bunker", _ground_point(Vector3(center.x - 4.0, 0.0, center.z - 12.0)), Vector3(0.0, 10.0, 0.0), Vector3(1.5, 1.45, 1.5))
			_add_model_instance(root, "watchtower", _ground_point(Vector3(center.x - 24.0, 0.0, center.z - 6.0)), Vector3(0.0, 24.0, 0.0), Vector3(1.5, 1.5, 1.5))
			_add_model_instance(root, "barbed_wire", _ground_point(Vector3(center.x + 12.0, 0.0, center.z + 18.0)), Vector3(0.0, 30.0, 0.0), Vector3(1.4, 1.4, 1.4))
		"depot":
			_add_model_instance(root, "barn", _ground_point(Vector3(center.x - 16.0, 0.0, center.z - 10.0)), Vector3(0.0, 18.0, 0.0), Vector3(1.6, 1.55, 1.6))
			_add_model_instance(root, "hut", _ground_point(Vector3(center.x + 14.0, 0.0, center.z + 12.0)), Vector3(0.0, -32.0, 0.0), Vector3(1.5, 1.5, 1.5))
			_add_model_instance(root, "telegraph_pole", _ground_point(Vector3(center.x + 20.0, 0.0, center.z - 18.0)), Vector3(0.0, 22.0, 0.0), Vector3(1.3, 1.25, 1.3))
		"farmstead":
			_add_model_instance(root, "barn", _ground_point(Vector3(center.x - 12.0, 0.0, center.z - 8.0)), Vector3(0.0, 18.0, 0.0), Vector3(1.55, 1.5, 1.55))
			_add_model_instance(root, "village_house", _ground_point(Vector3(center.x + 10.0, 0.0, center.z + 8.0)), Vector3(0.0, -12.0, 0.0), Vector3(1.45, 1.4, 1.45))
			_add_model_instance(root, "cart", _ground_point(Vector3(center.x + 2.0, 0.0, center.z + 16.0)), Vector3(0.0, 40.0, 0.0), Vector3(1.3, 1.25, 1.3))
		_:
			_add_model_instance(root, "chapel", _ground_point(Vector3(center.x - 10.0, 0.0, center.z)), Vector3(0.0, 90.0, 0.0), Vector3(1.5, 1.45, 1.5))
			_add_model_instance(root, "village_house", _ground_point(Vector3(center.x + 12.0, 0.0, center.z + 10.0)), Vector3(0.0, 14.0, 0.0), Vector3(1.45, 1.4, 1.45))
			_add_model_instance(root, "barn", _ground_point(Vector3(center.x + 18.0, 0.0, center.z - 14.0)), Vector3(0.0, 20.0, 0.0), Vector3(1.45, 1.4, 1.45))
	var staging: Vector3 = site.get("staging_center", center)
	var pole := _add_model_instance(root, "flagpole", _ground_point(Vector3(staging.x + 4.0, 0.0, staging.z + 4.0)), Vector3.ZERO, Vector3(1.2, 1.3, 1.2))
	if pole != null:
		pole.name = "RemoteStagingFlag_%s" % site_id
	var label := Label3D.new()
	label.name = "RemoteSiteLabel_%s" % site_id
	label.text = "%s\n%s" % [str(site.get("name", site_id)), str(site.get("landmark", ""))]
	label.position = Vector3(staging.x, _terrain_height(staging.x, staging.z) + 4.2, staging.z)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color(0.90, 0.87, 0.78, 0.85)
	root.add_child(label)
	_remote_site_roots[site_id] = root


func _update_world_streaming() -> void:
	if _layout.is_empty() or _player == null:
		return
	var layout := _layout
	var active_id := str(layout.get("site_id", ""))
	var player_pos := _player.global_position if _player.is_inside_tree() else _player.position
	var palette := _world_palette
	var built_any := false
	for raw_site in layout.get("sites", []):
		var site: Dictionary = raw_site
		var site_id := str(site.get("id", ""))
		if site_id == active_id or bool(_remote_sites_built.get(site_id, false)):
			continue
		var center: Vector3 = site.get("center", Vector3.ZERO)
		if Vector2(player_pos.x - center.x, player_pos.z - center.z).length() <= SITE_STREAM_RADIUS:
			_remote_sites_built[site_id] = true
			var sparse_root := _remote_site_roots.get(site_id, null) as Node3D
			if sparse_root != null and is_instance_valid(sparse_root):
				sparse_root.queue_free()
			_remote_site_roots.erase(site_id)
			var before: Dictionary = {}
			for child in get_children():
				before[child.get_instance_id()] = true
			_build_site_full(site, palette, layout)
			_record_site_visual_nodes(site_id, before)
			_site_visibility_state[site_id] = true
			_actor_spawn_clearance_zones.clear()
			built_any = true
	if built_any or not _site_visibility_state.is_empty():
		_refresh_site_visibility(player_pos, active_id)


func _camp_local_point(anchor: Vector3, forward: Vector2, right: Vector2, lateral: float, depth: float) -> Vector3:
	return Vector3(
		anchor.x + right.x * lateral + forward.x * depth,
		0.0,
		anchor.z + right.y * lateral + forward.y * depth
	)


func _camp_point_allowed(layout: Dictionary, anchor: Vector3, pos: Vector3, footprint: float, placed: Array) -> bool:
	if not is_finite(pos.x) or not is_finite(pos.z):
		return false
	if absf(pos.x) > _map_half_extent - 4.0 or absf(pos.z) > _map_half_extent - 4.0:
		return false
	if _road_clearance(pos, layout) < footprint + 1.0:
		return false
	if _inside_pond(pos.x, pos.z, footprint + 1.6, layout):
		return false
	if _creek_distance(pos.x, pos.z, layout) < footprint + 2.2:
		return false
	if _flat_distance_2d(pos, anchor) < footprint + 8.4:
		return false
	for raw_item in placed:
		var item: Dictionary = raw_item
		var other: Vector3 = item.get("pos", Vector3.ZERO)
		if _flat_distance_2d(pos, other) < footprint + float(item.get("footprint", 1.0)) + 0.45:
			return false
	return true


func _camp_reserve(placed: Array, pos: Vector3, footprint: float) -> void:
	placed.append({"pos": pos, "footprint": footprint})


func _add_camp_prop_item(
	site: Dictionary, layout: Dictionary, anchor: Vector3, forward: Vector2, right: Vector2,
	placed: Array, model_name: String, lateral: float, depth: float, size: Vector3,
	yaw_offset: float, color: Color, scale_v: Vector3 = Vector3.ONE
) -> StaticBody3D:
	var pos := _camp_local_point(anchor, forward, right, lateral, depth)
	var footprint := maxf(size.x, maxf(size.z, 0.4)) * 0.5
	if not _camp_point_allowed(layout, anchor, pos, footprint, placed):
		return null
	var camp_yaw := rad_to_deg(atan2(forward.x, forward.y))
	var body := _add_prop(model_name, Vector3(pos.x, 0.0, pos.z), size, camp_yaw + yaw_offset, color, true, scale_v)
	if body != null:
		body.name = "CampProp_%s_%d" % [model_name, placed.size()]
	_camp_reserve(placed, pos, footprint)
	return body


func _camp_structure_allowed(layout: Dictionary, anchor: Vector3, forward: Vector2, right: Vector2, placed: Array, lateral: float, depth: float, footprint: float) -> Vector3:
	var pos := _camp_local_point(anchor, forward, right, lateral, depth)
	if not _camp_point_allowed(layout, anchor, pos, footprint, placed):
		return Vector3(1.0e9, 1.0e9, 1.0e9)
	return pos


func _camp_tent(
	node_name: String, pos: Vector3, yaw_deg: float, size: Vector3, canvas_color: Color, with_medical_cross: bool = false
) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = Vector3(pos.x, _terrain_height(pos.x, pos.z), pos.z)
	body.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	add_child(body)
	var canvas := _triplanar_environment_material("fabric", canvas_color, 0.95, 0.94)
	var canvas_dark := _triplanar_environment_material("fabric", canvas_color.darkened(0.18), 0.95, 0.95)
	var wood := _triplanar_environment_material("wood", Color(0.30, 0.23, 0.15, 1.0), 0.8, 0.9)
	var white := _triplanar_environment_material("fabric", Color(0.82, 0.80, 0.72, 1.0), 1.0, 0.92)
	var w := size.x
	var d := size.z
	var h := size.y
	var slope := sqrt(pow(w * 0.5, 2.0) + pow(h * 0.56, 2.0))
	var angle := rad_to_deg(atan2(h * 0.56, w * 0.5))
	_append_box_piece(body, Vector3(-w * 0.24, h * 0.70, 0.0), Vector3(slope, 0.11, d), canvas, Vector3(0.0, 0.0, angle), true, true)
	_append_box_piece(body, Vector3(w * 0.24, h * 0.70, 0.0), Vector3(slope, 0.11, d), canvas, Vector3(0.0, 0.0, -angle), true, true)
	_append_box_piece(body, Vector3(-w * 0.47, h * 0.25, 0.0), Vector3(0.08, h * 0.50, d * 0.92), canvas_dark, Vector3.ZERO, false, true)
	_append_box_piece(body, Vector3(w * 0.47, h * 0.25, 0.0), Vector3(0.08, h * 0.50, d * 0.92), canvas_dark, Vector3.ZERO, false, true)
	_append_box_piece(body, Vector3(0.0, h * 0.30, -d * 0.48), Vector3(w * 0.86, h * 0.60, 0.08), canvas_dark, Vector3.ZERO, true, true)
	_append_box_piece(body, Vector3(-w * 0.32, h * 0.28, d * 0.48), Vector3(w * 0.32, h * 0.56, 0.07), canvas_dark, Vector3(0.0, 24.0, 0.0), false, true)
	_append_box_piece(body, Vector3(w * 0.32, h * 0.28, d * 0.48), Vector3(w * 0.32, h * 0.56, 0.07), canvas_dark, Vector3(0.0, -24.0, 0.0), false, true)
	_append_box_piece(body, Vector3(0.0, h * 0.28, d * 0.47), Vector3(w * 0.30, h * 0.56, 0.05), _shared_material(Color(0.10, 0.11, 0.09, 1.0), 0.96), Vector3.ZERO, false, false)
	_append_cyl_piece(body, Vector3(0.0, h * 0.93, 0.0), 0.055, d + 0.5, wood, Vector3(90.0, 0.0, 0.0), false, true, 8)
	_append_cyl_piece(body, Vector3(0.0, h * 0.50, d * 0.52), 0.05, h * 1.02, wood, Vector3.ZERO, false, true, 8)
	_append_cyl_piece(body, Vector3(0.0, h * 0.50, -d * 0.52), 0.05, h * 1.02, wood, Vector3.ZERO, false, true, 8)
	if with_medical_cross:
		var c1 := _append_box_piece(body, Vector3(w * 0.50, h * 0.48, 0.0), Vector3(0.05, 0.55, 0.18), white, Vector3.ZERO, false, false)
		c1.name = "MedicalCrossVertical"
		var c2 := _append_box_piece(body, Vector3(w * 0.50, h * 0.48, 0.0), Vector3(0.05, 0.18, 0.55), white, Vector3.ZERO, false, false)
		c2.name = "MedicalCrossHorizontal"
	return body


func _camp_vehicle(node_name: String, pos: Vector3, yaw_deg: float, jeep: bool = false) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = Vector3(pos.x, _terrain_height(pos.x, pos.z), pos.z)
	body.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	add_child(body)
	var olive := _triplanar_environment_material("metal", Color(0.27, 0.31, 0.22, 1.0), 0.8, 0.82, 0.28)
	var canvas := _triplanar_environment_material("fabric", Color(0.33, 0.35, 0.25, 1.0), 0.95, 0.93)
	var dark := _triplanar_environment_material("metal", Color(0.15, 0.15, 0.14, 1.0), 0.9, 0.86, 0.2)
	var length := 3.4 if jeep else 4.7
	var width := 1.85 if jeep else 2.25
	_append_box_piece(body, Vector3(0.0, 0.82, 0.0), Vector3(width, 0.52, length), olive, Vector3.ZERO, true, true)
	_append_box_piece(body, Vector3(0.0, 1.40, length * 0.20), Vector3(width * 0.88, 0.72, length * 0.34), olive, Vector3.ZERO, true, true)
	_append_box_piece(body, Vector3(0.0, 1.32, length * 0.42), Vector3(width * 0.82, 0.42, length * 0.20), olive, Vector3.ZERO, true, true)
	if not jeep:
		_append_box_piece(body, Vector3(0.0, 1.78, -length * 0.20), Vector3(width * 0.94, 1.24, length * 0.48), canvas, Vector3.ZERO, true, true)
	else:
		_append_box_piece(body, Vector3(0.0, 1.58, -length * 0.18), Vector3(width * 0.88, 0.08, length * 0.38), canvas, Vector3.ZERO, false, true)
		_append_box_piece(body, Vector3(-width * 0.42, 1.55, -length * 0.18), Vector3(0.07, 0.42, length * 0.38), olive, Vector3.ZERO, false, true)
		_append_box_piece(body, Vector3(width * 0.42, 1.55, -length * 0.18), Vector3(0.07, 0.42, length * 0.38), olive, Vector3.ZERO, false, true)
	for wz in [-length * 0.31, length * 0.31]:
		for wx in [-width * 0.52, width * 0.52]:
			_append_cyl_piece(body, Vector3(wx, 0.48, wz), 0.45, 0.30, dark, Vector3(0.0, 0.0, 90.0), false, true, 12)
	return body


func _camp_mortar(node_name: String, pos: Vector3, yaw_deg: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = Vector3(pos.x, _terrain_height(pos.x, pos.z), pos.z)
	body.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	add_child(body)
	var metal := _triplanar_environment_material("metal", Color(0.22, 0.23, 0.21, 1.0), 0.9, 0.8, 0.35)
	var wood := _triplanar_environment_material("wood", Color(0.31, 0.24, 0.16, 1.0), 0.8, 0.9)
	_append_cyl_piece(body, Vector3(0.0, 0.10, 0.0), 0.48, 0.16, metal, Vector3.ZERO, true, true, 14)
	_append_cyl_piece(body, Vector3(0.0, 0.76, 0.14), 0.085, 1.45, metal, Vector3(-42.0, 0.0, 0.0), true, true, 10)
	_append_cyl_piece(body, Vector3(-0.34, 0.55, 0.16), 0.035, 1.05, metal, Vector3(0.0, 0.0, 26.0), false, true, 8)
	_append_cyl_piece(body, Vector3(0.34, 0.55, 0.16), 0.035, 1.05, metal, Vector3(0.0, 0.0, -26.0), false, true, 8)
	_append_box_piece(body, Vector3(0.0, 0.22, -0.34), Vector3(0.32, 0.16, 0.38), wood, Vector3.ZERO, false, true)
	_append_box_piece(body, Vector3(0.0, 0.20, 0.38), Vector3(0.32, 0.16, 0.38), wood, Vector3.ZERO, false, true)
	return body


func _camp_weapons_rack(node_name: String, pos: Vector3, yaw_deg: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = Vector3(pos.x, _terrain_height(pos.x, pos.z), pos.z)
	body.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	add_child(body)
	var wood := _triplanar_environment_material("wood", Color(0.30, 0.23, 0.15, 1.0), 0.8, 0.9)
	_append_box_piece(body, Vector3(-1.25, 0.76, 0.0), Vector3(0.10, 1.52, 0.10), wood, Vector3.ZERO, true, true)
	_append_box_piece(body, Vector3(1.25, 0.76, 0.0), Vector3(0.10, 1.52, 0.10), wood, Vector3.ZERO, true, true)
	_append_box_piece(body, Vector3(0.0, 0.48, 0.0), Vector3(2.65, 0.09, 0.36), wood, Vector3.ZERO, true, true)
	_append_box_piece(body, Vector3(0.0, 1.42, 0.0), Vector3(2.65, 0.08, 0.12), wood, Vector3.ZERO, true, true)
	for i in range(3):
		_add_model_instance(body, "rifle_m24", Vector3(-0.72 + float(i) * 0.72, 0.92, -0.16), Vector3(-72.0, 0.0, 5.0 - float(i) * 4.0), Vector3(0.86, 0.86, 0.86))
	return body


func _add_camp_npc(index: int, pos: Vector3, yaw_deg: float, gun_id: String) -> Node3D:
	var node := Node3D.new()
	node.name = "CampAlly_%d" % index
	node.position = Vector3(pos.x, _terrain_height(pos.x, pos.z) + 0.82, pos.z)
	node.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	add_child(node)
	var visual := _build_character_visual(node, "ally", gun_id, false, Vector3(0.95, 0.95, 0.95), 0.0, null, "", true)
	if not bool(visual.get("use_models", false)):
		var mesh := _prepared_model_mesh("soldier_ally")
		if mesh != null:
			var fallback := MeshInstance3D.new()
			fallback.mesh = mesh
			fallback.position = Vector3(0.0, -0.82, 0.0)
			fallback.scale = Vector3(0.95, 0.95, 0.95)
			node.add_child(fallback)
	return node


func _build_staging_cluster(site: Dictionary, palette: Dictionary, layout: Dictionary) -> void:
	var anchor: Vector3 = layout.get("camp_center", site.get("staging_center", Vector3.ZERO))
	var site_center: Vector3 = site.get("center", anchor + Vector3(0.0, 0.0, 1.0))
	var forward := Vector2(site_center.x - anchor.x, site_center.z - anchor.z)
	if forward.length() < 1.0:
		forward = Vector2(0.0, 1.0)
	forward = forward.normalized()
	var right := Vector2(-forward.y, forward.x)
	var camp_yaw := rad_to_deg(atan2(forward.x, forward.y))
	var camp_radius := float(layout.get("camp_radius", 22.0))
	var camp_label := str(layout.get("camp_label", site.get("staging_label", "ALLIED FORWARD CAMP")))
	var dirt: Color = palette["dirt"]
	_add_site_patch(anchor, Vector2(camp_radius * 2.0 + 2.0, camp_radius * 1.7 + 2.0), 0.0, (dirt as Color).darkened(0.06), 0.017, "ground_dirt")
	_add_site_patch(anchor, Vector2(camp_radius * 1.35, camp_radius * 1.15), 0.0, (dirt as Color).darkened(0.02), 0.019, "ground_dirt")
	var placed: Array = []

	# Canvas tents: command, medical, two squad tents.
	var tent_specs := [
		["CampTent_Command", -13.5, 5.5, Vector3(4.8, 2.35, 4.4), Color(0.33, 0.35, 0.26, 1.0), false],
		["CampTent_Medical", -13.8, -6.0, Vector3(4.5, 2.25, 4.1), Color(0.54, 0.53, 0.44, 1.0), true],
		["CampTent_SquadA", 13.5, 5.5, Vector3(4.6, 2.25, 4.2), Color(0.34, 0.36, 0.26, 1.0), false],
		["CampTent_SquadB", 14.0, -5.0, Vector3(4.4, 2.20, 4.0), Color(0.31, 0.33, 0.25, 1.0), false],
	]
	for raw_tent in tent_specs:
		var spec: Array = raw_tent
		var footprint := Vector2(float((spec[3] as Vector3).x), float((spec[3] as Vector3).z)).length() * 0.5
		var tent_pos := _camp_structure_allowed(layout, anchor, forward, right, placed, float(spec[1]), float(spec[2]), footprint)
		if tent_pos == Vector3(1.0e9, 1.0e9, 1.0e9):
			continue
		var tent_yaw := camp_yaw + (90.0 if (spec[0] as String) == "CampTent_Command" else (-90.0 if (spec[0] as String) == "CampTent_Medical" else 0.0))
		_camp_tent(str(spec[0]), tent_pos, tent_yaw, spec[3], spec[4], bool(spec[5]))
		_camp_reserve(placed, tent_pos, footprint)
		if bool(spec[5]):
			var aid_label := Label3D.new()
			aid_label.name = "AidStationLabel"
			aid_label.text = "AID STATION"
			aid_label.position = Vector3(tent_pos.x, _terrain_height(tent_pos.x, tent_pos.z) + 3.1, tent_pos.z)
			aid_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			aid_label.modulate = Color(0.92, 0.90, 0.80, 0.95)
			add_child(aid_label)

	# Parked vehicle (truck or jeep) beside the rear of the camp.
	var profile := str(site.get("profile", "village"))
	var vehicle_candidates := [[6.5, -15.5], [-7.0, -15.5], [15.5, -10.0], [-15.5, 10.0]]
	var vehicle_pos := Vector3(1.0e9, 1.0e9, 1.0e9)
	var vehicle_jeep := profile == "village" or profile == "farmstead"
	var vehicle_footprint := 2.2 if vehicle_jeep else 2.8
	for raw_candidate in vehicle_candidates:
		var cand: Array = raw_candidate
		var p := _camp_structure_allowed(layout, anchor, forward, right, placed, float(cand[0]), float(cand[1]), vehicle_footprint)
		if p != Vector3(1.0e9, 1.0e9, 1.0e9):
			vehicle_pos = p
			break
	if vehicle_pos != Vector3(1.0e9, 1.0e9, 1.0e9):
		_camp_vehicle("CampVehicle", vehicle_pos, camp_yaw, vehicle_jeep)
		_camp_reserve(placed, vehicle_pos, vehicle_footprint)

	# Mortar pit on a flank with sandbag cover.
	var mortar_candidates := [[16.8, 10.8], [-17.0, 10.5], [17.0, -10.5], [-16.5, -11.0]]
	var mortar_pos := Vector3(1.0e9, 1.0e9, 1.0e9)
	for raw_candidate in mortar_candidates:
		var cand: Array = raw_candidate
		var p := _camp_structure_allowed(layout, anchor, forward, right, placed, float(cand[0]), float(cand[1]), 2.1)
		if p != Vector3(1.0e9, 1.0e9, 1.0e9):
			mortar_pos = p
			break
	if mortar_pos != Vector3(1.0e9, 1.0e9, 1.0e9):
		_camp_mortar("CampMortar", mortar_pos, camp_yaw + 30.0)
		_camp_reserve(placed, mortar_pos, 2.0)
		_add_camp_prop_item(site, layout, anchor, forward, right, placed, "sandbag", 14.8, 13.2, Vector3(2.3, 0.95, 0.9), 15.0, Color(0.36, 0.35, 0.29, 1.0))
		_add_camp_prop_item(site, layout, anchor, forward, right, placed, "ammo_box", 18.0, 8.6, Vector3(0.8, 0.45, 0.55), 12.0, Color(0.30, 0.32, 0.23, 1.0))

	# Weapons rack near the squad tents.
	var rack_candidates := [[10.6, 9.8], [-11.0, 10.5], [9.5, -10.5]]
	for raw_candidate in rack_candidates:
		var cand: Array = raw_candidate
		var p := _camp_structure_allowed(layout, anchor, forward, right, placed, float(cand[0]), float(cand[1]), 1.5)
		if p != Vector3(1.0e9, 1.0e9, 1.0e9):
			_camp_weapons_rack("CampWeaponsRack", p, camp_yaw)
			_camp_reserve(placed, p, 1.5)
			break

	# Flagpole and route signpost at the camp exit.
	var flag_pos := _camp_local_point(anchor, forward, right, -8.4, 10.8)
	if _camp_point_allowed(layout, anchor, flag_pos, 0.8, placed):
		_add_world_flag(Vector3(flag_pos.x, 0.0, flag_pos.z), camp_yaw)
		_camp_reserve(placed, flag_pos, 0.8)
	var sign_pos := Vector3(1.0e9, 1.0e9, 1.0e9)
	for raw_sign_candidate in [[8.2, 11.2], [-7.8, 11.4], [10.8, 8.8], [-10.8, 8.6], [0.0, 12.6]]:
		var sign_candidate: Array = raw_sign_candidate
		var candidate_pos := _camp_structure_allowed(layout, anchor, forward, right, placed, float(sign_candidate[0]), float(sign_candidate[1]), 0.6)
		if candidate_pos != Vector3(1.0e9, 1.0e9, 1.0e9):
			sign_pos = candidate_pos
			break
	var sign_has_ground := sign_pos != Vector3(1.0e9, 1.0e9, 1.0e9)
	if not sign_has_ground:
		sign_pos = _camp_local_point(anchor, forward, right, 8.2, 11.2)
	if sign_has_ground:
		var post := _add_prop("telegraph_pole", Vector3(sign_pos.x, 0.0, sign_pos.z), Vector3(0.24, 3.1, 0.24), camp_yaw, Color(0.30, 0.22, 0.14, 1.0), true, Vector3(0.48, 0.43, 0.48))
		if post != null:
			post.name = "CampSign"
		_camp_reserve(placed, sign_pos, 0.6)
	var first_label := ""
	var first_distance := 0
	var meta_list: Array = layout.get("mission_objectives", [])
	if not meta_list.is_empty() and typeof(meta_list[0]) == TYPE_DICTIONARY:
		var first_meta: Dictionary = meta_list[0]
		first_label = str(first_meta.get("label", first_meta.get("description", "")))
		var first_pos: Vector3 = first_meta.get("position", anchor)
		first_distance = int(round(_flat_distance_2d(anchor, first_pos)))
	var sign := Label3D.new()
	sign.name = "StagingSign"
	var route_line := "TO OBJ 1: %s (%dm)" % [first_label, first_distance] if first_label != "" else ""
	sign.text = "%s\n%s\n%s" % [camp_label.to_upper(), str(site.get("name", "")), route_line]
	sign.font_size = 32
	sign.pixel_size = 0.0026
	sign.outline_size = 5
	sign.position = Vector3(sign_pos.x, _terrain_height(sign_pos.x, sign_pos.z) + 3.35, sign_pos.z)
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.modulate = Color(0.92, 0.89, 0.75, 1.0)
	add_child(sign)

	# Radio mast and set, supply dump, medical stores, fuel barrels and campfire.
	_add_camp_prop_item(site, layout, anchor, forward, right, placed, "telegraph_pole", -17.5, -1.0, Vector3(0.5, 7.2, 0.5), 12.0, Color(0.30, 0.24, 0.18, 1.0), Vector3(0.95, 0.92, 0.95))
	_add_camp_prop_item(site, layout, anchor, forward, right, placed, "radio", -16.0, -2.2, Vector3(1.05, 1.35, 0.75), 18.0, Color(0.30, 0.34, 0.26, 1.0))
	_add_camp_prop_item(site, layout, anchor, forward, right, placed, "crate", -17.9, -2.6, Vector3(1.25, 1.0, 1.05), 12.0, Color(0.38, 0.34, 0.28, 1.0))
	_add_camp_prop_item(site, layout, anchor, forward, right, placed, "crate", -9.2, -15.2, Vector3(1.45, 1.15, 1.1), 18.0, Color(0.38, 0.34, 0.28, 1.0), Vector3(1.15, 1.1, 1.12))
	_add_camp_prop_item(site, layout, anchor, forward, right, placed, "crate", -10.7, -15.5, Vector3(1.05, 0.80, 0.85), -22.0, Color(0.36, 0.31, 0.23, 1.0), Vector3(0.85, 0.82, 0.88))
	_add_camp_prop_item(site, layout, anchor, forward, right, placed, "ammo_box", -8.5, -13.5, Vector3(0.8, 0.45, 0.55), 8.0, Color(0.30, 0.32, 0.23, 1.0))
	_add_camp_prop_item(site, layout, anchor, forward, right, placed, "ammo_box", -11.8, -13.3, Vector3(0.8, 0.45, 0.55), -16.0, Color(0.30, 0.32, 0.23, 1.0))
	_add_camp_prop_item(site, layout, anchor, forward, right, placed, "barrel", 8.5, -14.8, Vector3(0.68, 1.0, 0.68), 10.0, Color(0.25, 0.28, 0.22, 1.0))
	_add_camp_prop_item(site, layout, anchor, forward, right, placed, "barrel", 9.3, -15.6, Vector3(0.68, 1.0, 0.68), -24.0, Color(0.25, 0.28, 0.22, 1.0))
	_add_camp_prop_item(site, layout, anchor, forward, right, placed, "crate", 8.8, -12.7, Vector3(1.15, 0.9, 0.95), 14.0, Color(0.38, 0.34, 0.28, 1.0))
	_add_camp_prop_item(site, layout, anchor, forward, right, placed, "haystack", 15.0, 0.8, Vector3(2.4, 2.7, 2.4), 12.0, Color(0.44, 0.37, 0.24, 1.0))
	_add_camp_prop_item(site, layout, anchor, forward, right, placed, "crate", -12.3, -9.8, Vector3(1.05, 0.82, 0.88), 15.0, Color(0.38, 0.34, 0.28, 1.0))
	_add_camp_prop_item(site, layout, anchor, forward, right, placed, "barrel", -18.4, -8.2, Vector3(0.68, 1.0, 0.68), 12.0, Color(0.25, 0.28, 0.22, 1.0))
	_add_camp_prop_item(site, layout, anchor, forward, right, placed, "barrel", -19.1, -9.0, Vector3(0.68, 1.0, 0.68), -30.0, Color(0.25, 0.28, 0.22, 1.0))

	# Sandbag perimeter arcs on the flanks and rear.
	var sandbag_defs := [
		[-20.5, 6.5, 94.0], [-20.8, -1.5, 90.0], [20.5, 6.0, 86.0], [20.8, -1.8, 94.0],
		[-12.0, -19.0, 4.0], [12.0, -19.2, -4.0], [-5.0, 19.2, 92.0], [5.5, 19.4, 88.0],
	]
	for raw_bag in sandbag_defs:
		var bag: Array = raw_bag
		_add_camp_prop_item(site, layout, anchor, forward, right, placed, "sandbag", float(bag[0]), float(bag[1]), Vector3(2.3, 0.95, 0.9), float(bag[2]), Color(0.36, 0.35, 0.29, 1.0), Vector3(1.06, 1.0, 1.0))

	# Profile-specific camp dressing.
	match profile:
		"strongpoint":
			_add_camp_prop_item(site, layout, anchor, forward, right, placed, "tank_trap", 9.0, 16.8, Vector3(2.0, 1.3, 1.5), 15.0, Color(0.28, 0.27, 0.25, 1.0))
			_add_camp_prop_item(site, layout, anchor, forward, right, placed, "barbed_wire", -9.5, 16.8, Vector3(3.8, 1.35, 0.7), 8.0, Color(0.30, 0.26, 0.20, 1.0))
		"depot":
			_add_camp_prop_item(site, layout, anchor, forward, right, placed, "crate", -18.0, 5.0, Vector3(1.25, 1.0, 1.05), 16.0, Color(0.38, 0.34, 0.28, 1.0))
			_add_camp_prop_item(site, layout, anchor, forward, right, placed, "ammo_box", -18.6, 3.4, Vector3(0.8, 0.45, 0.55), -12.0, Color(0.30, 0.32, 0.23, 1.0))
		"farmstead":
			_add_camp_prop_item(site, layout, anchor, forward, right, placed, "cart", -9.5, 16.5, Vector3(2.0, 1.9, 3.0), -28.0, Color(0.32, 0.23, 0.15, 1.0))
			_add_camp_prop_item(site, layout, anchor, forward, right, placed, "haystack", 18.8, 4.2, Vector3(2.4, 2.7, 2.4), 8.0, Color(0.44, 0.37, 0.24, 1.0))
		_:
			_add_camp_prop_item(site, layout, anchor, forward, right, placed, "cart", 18.8, 4.2, Vector3(2.0, 1.9, 3.0), 24.0, Color(0.32, 0.23, 0.15, 1.0))
			_add_camp_prop_item(site, layout, anchor, forward, right, placed, "fence", 11.0, 15.8, Vector3(3.3, 1.2, 0.32), 2.0, Color(0.36, 0.28, 0.18, 1.0))

	# Campfire with smoke, embers and log seats.
	var fire_pos := _camp_local_point(anchor, forward, right, 4.6, -9.8)
	if _camp_point_allowed(layout, anchor, fire_pos, 1.2, placed):
		_add_smoke_column(_grounded(fire_pos.x, 1.0, fire_pos.z), 3, 0.55)
		_add_ember_particles(_grounded(fire_pos.x, 0.7, fire_pos.z), 0.9)
		_add_ground_fire(Vector3(fire_pos.x, 0.0, fire_pos.z), 0.72)
		_camp_reserve(placed, fire_pos, 1.2)
		for seat in [[2.2, -10.6], [7.0, -10.2]]:
			var s: Array = seat
			_add_camp_prop_item(site, layout, anchor, forward, right, placed, "crate", float(s[0]), float(s[1]), Vector3(1.05, 0.65, 0.85), 12.0, Color(0.30, 0.24, 0.17, 1.0), Vector3(0.85, 0.75, 0.9))

	# Warm practical lights.
	for lamp_local in [[-10.2, 3.2], [10.2, 3.0], [1.8, -8.6]]:
		var lp: Array = lamp_local
		var lamp_pos := _camp_local_point(anchor, forward, right, float(lp[0]), float(lp[1]))
		if _road_clearance(lamp_pos, layout) > 1.8 and not _inside_pond(lamp_pos.x, lamp_pos.z, 1.5, layout) and _flat_distance_2d(lamp_pos, anchor) > 8.6:
			_add_lamp_post(Vector3(lamp_pos.x, 0.0, lamp_pos.z), Color(1.0, 0.74, 0.44, 1.0), 1.0, 9.5)

	# Allied NPC presence (visual/ambient only, outside enemies/objectives).
	var npc_defs := [
		[-9.2, 5.0, 135.0, "rifle_m24"], [10.4, 5.2, 225.0, "rifle_m24"],
		[10.6, -3.6, 260.0, "rifle_30cal"], [-4.2, -8.4, 65.0, "rifle_m24"],
		[-9.5, -5.0, 120.0, "pistol_1911"], [4.8, 11.2, 180.0, "rifle_m24"],
	]
	var npc_index := 0
	for raw_npc in npc_defs:
		var nd: Array = raw_npc
		var npc_pos := _camp_local_point(anchor, forward, right, float(nd[0]), float(nd[1]))
		if _inside_pond(npc_pos.x, npc_pos.z, 1.0, layout):
			continue
		_add_camp_npc(npc_index, npc_pos, camp_yaw + float(nd[2]), str(nd[3]))
		npc_index += 1


func _build_extraction_cluster(site: Dictionary, palette: Dictionary, layout: Dictionary) -> void:
	var anchor: Vector3 = site.get("extraction", Vector3.ZERO)
	var dirt: Color = palette["dirt"]
	_add_site_patch(anchor, Vector2(32.0, 30.0), 0.0, (dirt as Color).darkened(0.05), 0.017, "ground_dirt")
	var items := [
		["sandbag", Vector3(-5.2, 0, -3.8), Vector3(2.4, 0.95, 0.9), 12.0, Color(0.37, 0.36, 0.29, 1.0), Vector3(1.05, 1.0, 1.0)],
		["sandbag", Vector3(5.0, 0, -4.2), Vector3(2.4, 0.95, 0.9), -15.0, Color(0.37, 0.36, 0.29, 1.0), Vector3(1.05, 1.0, 1.0)],
		["crate", Vector3(-4.8, 0, 4.4), Vector3(1.35, 1.1, 1.05), 20.0, Color(0.38, 0.34, 0.28, 1.0), Vector3(1.15, 1.1, 1.1)],
		["crate", Vector3(-3.7, 0, 5.2), Vector3(0.94, 0.76, 0.82), -18.0, Color(0.36, 0.31, 0.23, 1.0), Vector3(0.8, 0.78, 0.88)],
		["barrel", Vector3(4.8, 0, 4.2), Vector3(0.68, 1.0, 0.68), 16.0, Color(0.25, 0.28, 0.22, 1.0), Vector3.ONE],
		["barrel", Vector3(5.6, 0, 4.9), Vector3(0.68, 1.0, 0.68), -28.0, Color(0.25, 0.28, 0.22, 1.0), Vector3.ONE],
		["ruin_wall", Vector3(6.0, 0, 6.5), Vector3(4.6, 2.9, 0.9), 24.0, Color(0.44, 0.25, 0.18, 1.0), Vector3.ONE],
		["hut", Vector3(9.0, 0, -5.5), Vector3(3.1, 3.3, 2.9), -35.0, Color(0.32, 0.30, 0.25, 1.0), Vector3(1.1, 1.12, 1.1)],
		["fence", Vector3(-7.0, 0, 7.0), Vector3(3.3, 1.2, 0.32), 5.0, Color(0.36, 0.28, 0.18, 1.0), Vector3.ONE],
		["fence", Vector3(-3.6, 0, 7.2), Vector3(3.3, 1.2, 0.32), -4.0, Color(0.36, 0.28, 0.18, 1.0), Vector3.ONE],
		["stone_wall", Vector3(-9.0, 0, -6.5), Vector3(3.8, 1.15, 0.7), 15.0, Color(0.38, 0.37, 0.34, 1.0), Vector3.ONE],
		["hedgerow", Vector3(2.2, 0, -11.0), Vector3(4.0, 1.65, 1.3), 4.0, Color(0.18, 0.24, 0.16, 1.0), Vector3.ONE],
		["telegraph_pole", Vector3(6.6, 0, -10.4), Vector3(0.5, 7.2, 0.5), 26.0, Color(0.30, 0.24, 0.18, 1.0), Vector3(0.95, 0.92, 0.95)],
		["haystack", Vector3(-7.2, 0, 3.6), Vector3(2.5, 2.8, 2.5), 10.0, Color(0.44, 0.37, 0.24, 1.0), Vector3.ONE],
		["cart", Vector3(4.2, 0, 10.2), Vector3(2.0, 1.9, 3.0), -115.0, Color(0.32, 0.23, 0.15, 1.0), Vector3.ONE],
		["rubble_pile", Vector3(7.8, 0, 8.4), Vector3(2.4, 0.8, 1.6), 10.0, Color(0.38, 0.30, 0.23, 1.0), Vector3.ONE],
		["pine_tree", Vector3(11.5, 0, 12.0), Vector3(0.65, 4.2, 0.65), 25.0, Color(0.24, 0.29, 0.20, 1.0), Vector3(1.32, 1.35, 1.32)],
		["pine_tree", Vector3(15.0, 0, 4.5), Vector3(0.62, 4.0, 0.62), 68.0, Color(0.24, 0.29, 0.20, 1.0), Vector3(1.25, 1.22, 1.25)],
	]
	for item in items:
		_add_site_prop_anchor(site, layout, anchor, str(item[0]), item[1], item[2], float(item[3]), item[4], true, item[5])
	_add_world_flag(Vector3(anchor.x + 6.0, 0.0, anchor.z + 0.8), 0.0)
	_add_lamp_post(Vector3(anchor.x - 4.0, 0, anchor.z + 3.2), Color(1.0, 0.76, 0.46, 1.0), 0.85, 9.0)
	_add_lamp_post(Vector3(anchor.x + 2.8, 0, anchor.z + 3.6), Color(1.0, 0.76, 0.46, 1.0), 0.75, 8.0)


func _yaw_for_dir_2d(dir: Vector2) -> float:
	if dir.length_squared() < 0.0001:
		return 0.0
	return rad_to_deg(atan2(-dir.y, dir.x))


func _add_bocage_ring(site: Dictionary, layout: Dictionary, center: Vector3, sr: float, frac: float, count: int, seed_value: int, tree_every: int = 4) -> int:
	var ring_r := clampf(sr * frac, 40.0, sr - 12.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var placed := 0
	for i in range(count):
		var ang := TAU * (float(i) + rng.randf_range(-0.18, 0.18)) / float(count)
		var r := ring_r + rng.randf_range(-7.0, 7.0)
		var p := Vector3(center.x + cos(ang) * r, 0.0, center.z + sin(ang) * r)
		var tangent := Vector2(-sin(ang), cos(ang))
		var yaw := _yaw_for_dir_2d(tangent) + rng.randf_range(-12.0, 12.0)
		if tree_every > 0 and i % tree_every == tree_every - 1:
			var tree := _add_site_prop_at(site, layout, "pine_tree", p, Vector3(0.62, 4.0, 0.62), yaw + 90.0, Color(0.24, 0.29, 0.20, 1.0), true, Vector3(rng.randf_range(1.2, 1.55), 1.35, rng.randf_range(1.2, 1.55)))
			if tree != null:
				placed += 1
		else:
			var hedge := _add_site_prop_at(site, layout, "hedgerow", p, Vector3(4.0, 1.65, 1.3), yaw, Color(0.18, 0.24, 0.16, 1.0), true, Vector3(rng.randf_range(0.95, 1.25), 1.0, 1.0))
			if hedge != null:
				placed += 1
	return placed


func _add_orchard_rows(site: Dictionary, layout: Dictionary, anchor: Vector3, rows: int, cols: int, sx: float, sz: float, yaw_deg: float, seed_value: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var yaw := deg_to_rad(yaw_deg)
	var placed := 0
	for r in range(rows):
		for c in range(cols):
			var lx := (float(c) - float(cols - 1) * 0.5) * sx + rng.randf_range(-1.1, 1.1)
			var lz := (float(r) - float(rows - 1) * 0.5) * sz + rng.randf_range(-1.1, 1.1)
			var wp := _yaw_local_to_world(anchor, yaw, lx, lz)
			if (r + c) % 3 == 0:
				var sc := rng.randf_range(0.78, 0.98)
				_add_site_prop_at(site, layout, "pine_tree", wp, Vector3(0.62, 4.0, 0.62), rng.randf_range(0.0, 360.0), Color(0.26, 0.31, 0.21, 1.0), true, Vector3(sc * 1.2, sc, sc * 1.2))
			else:
				var bs := rng.randf_range(1.25, 1.75)
				_add_site_prop_at(site, layout, "bush", wp, Vector3(1.2, 1.1, 1.2), rng.randf_range(0.0, 360.0), Color(0.22, 0.29, 0.19, 1.0), true, Vector3(bs * 0.75, bs * 0.68, bs * 0.75))
			placed += 1
	return placed


func _add_rail_track_visuals(root: Node3D, center: Vector3, offset_x: float, z_start: float, z_end: float, rail_mat: Material, sleeper_transforms: Array[Transform3D]) -> void:
	for side in [-0.72, 0.72]:
		var rail := MeshInstance3D.new()
		rail.name = "Rail_%s_%s" % [str(offset_x), str(side)]
		rail.mesh = _conform_ribbon_mesh(Vector2(center.x + offset_x + float(side), center.z + z_start), Vector2(center.x + offset_x + float(side), center.z + z_end), 0.10, 0.09, 4.0, 4.0)
		rail.material_override = rail_mat
		rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(rail)
	var z := z_start + 1.0
	while z < z_end - 0.6:
		var wx := center.x + offset_x
		var wz := center.z + z
		var slope := atan((_terrain_height(wx, wz + 0.5) - _terrain_height(wx, wz - 0.5)) / 1.0)
		var basis := Basis(Vector3.RIGHT, slope)
		sleeper_transforms.append(Transform3D(basis, Vector3(wx, _terrain_height(wx, wz) + 0.045, wz)))
		z += 2.2


func _add_rail_siding(root: Node3D, center: Vector3, length: float) -> void:
	var ballast := Color(0.24, 0.23, 0.21, 1.0)
	_add_ground_patch(Vector3(center.x, 0.0, center.z), Vector2(8.4, length), 0.0, ballast, 0.020, "ground_dirt", 0.98)
	var rail_mat := _textured_material("metal", Color(0.22, 0.22, 0.21, 1.0), Vector2.ONE, 0.55, 0.35)
	var sleeper_transforms: Array[Transform3D] = []
	_add_rail_track_visuals(root, center, 0.0, -length * 0.5, length * 0.5, rail_mat, sleeper_transforms)
	if sleeper_transforms.is_empty():
		return
	var sleeper_mesh := BoxMesh.new()
	sleeper_mesh.size = Vector3(2.6, 0.07, 0.28)
	sleeper_mesh.material = _textured_material("wood", Color(0.25, 0.19, 0.13, 1.0), Vector2.ONE, 0.92, 0.0)
	_spawn_multimesh(sleeper_mesh, sleeper_transforms, "RailSleepers", false)


func _build_rail_yard(site: Dictionary, layout: Dictionary, center: Vector3, _palette: Dictionary) -> void:
	var ballast := Color(0.23, 0.22, 0.20, 1.0)
	_add_ground_patch(Vector3(center.x + 48.0, 0.0, center.z), Vector2(52.0, 242.0), 0.0, ballast, 0.019, "ground_gravel", 0.98)
	_add_ground_patch(Vector3(center.x + 66.0, 0.0, center.z + 15.0), Vector2(16.0, 148.0), 0.0, ballast, 0.020, "ground_gravel", 0.98)
	_add_ground_patch(Vector3(center.x + 15.0, 0.0, center.z - 12.0), Vector2(7.0, 126.0), 0.0, Color(0.34, 0.32, 0.28, 1.0), 0.021, "ground_cobble", 0.95)
	var rail_root := Node3D.new()
	rail_root.name = "RailYardTracks"
	add_child(rail_root)
	var rail_mat := _textured_material("metal", Color(0.22, 0.22, 0.21, 1.0), Vector2.ONE, 0.55, 0.35)
	var sleeper_transforms: Array[Transform3D] = []
	var tracks := [[30.0, -118.0, 118.0], [42.0, -118.0, 118.0], [54.0, -118.0, 118.0], [66.0, -55.0, 85.0]]
	for raw_track in tracks:
		var track: Array = raw_track
		_add_rail_track_visuals(rail_root, center, float(track[0]), float(track[1]), float(track[2]), rail_mat, sleeper_transforms)
	if not sleeper_transforms.is_empty():
		var sleeper_mesh := BoxMesh.new()
		sleeper_mesh.size = Vector3(2.6, 0.07, 0.28)
		sleeper_mesh.material = _textured_material("wood", Color(0.25, 0.19, 0.13, 1.0), Vector2.ONE, 0.92, 0.0)
		_spawn_multimesh(sleeper_mesh, sleeper_transforms, "RailSleepers", false)

	var concrete := Color(0.74, 0.73, 0.68, 1.0)
	var platform_pieces := [
		{"pos": Vector3(15.0, 0.28, -12.0), "size": Vector3(4.8, 0.56, 122.0), "kind": "concrete", "tint": concrete},
		{"pos": Vector3(13.6, 2.02, -46.0), "size": Vector3(0.2, 2.9, 0.2), "kind": "wood", "tint": Color(0.36, 0.30, 0.22, 1.0)},
		{"pos": Vector3(13.6, 2.02, -12.0), "size": Vector3(0.2, 2.9, 0.2), "kind": "wood", "tint": Color(0.36, 0.30, 0.22, 1.0)},
		{"pos": Vector3(13.6, 2.02, 22.0), "size": Vector3(0.2, 2.9, 0.2), "kind": "wood", "tint": Color(0.36, 0.30, 0.22, 1.0)},
		{"pos": Vector3(15.2, 3.52, -12.0), "size": Vector3(4.6, 0.16, 124.0), "kind": "wood", "tint": Color(0.34, 0.29, 0.22, 1.0), "collision": false},
		{"pos": Vector3(15.0, 1.04, -42.0), "size": Vector3(1.3, 1.05, 1.0), "kind": "wood", "tint": Color(0.50, 0.45, 0.37, 1.0)},
		{"pos": Vector3(14.6, 1.02, -24.0), "size": Vector3(1.1, 0.9, 0.9), "kind": "wood", "tint": Color(0.48, 0.42, 0.32, 1.0)},
		{"pos": Vector3(15.6, 1.04, -6.0), "size": Vector3(0.72, 0.96, 0.72), "kind": "metal", "tint": Color(0.40, 0.42, 0.35, 1.0), "shape": "cyl", "radius": 0.36, "height": 0.96},
		{"pos": Vector3(15.0, 1.04, 8.0), "size": Vector3(1.3, 1.05, 1.0), "kind": "wood", "tint": Color(0.50, 0.45, 0.37, 1.0)},
		{"pos": Vector3(14.8, 1.04, 24.0), "size": Vector3(0.72, 0.96, 0.72), "kind": "metal", "tint": Color(0.40, 0.42, 0.35, 1.0), "shape": "cyl", "radius": 0.36, "height": 0.96},
	]
	_add_structure_group("RailPlatform", site, layout, center, 0.0, platform_pieces, false, false)

	var water_tower_anchor := Vector3(center.x + 22.0, 0.0, center.z + 128.0)
	var tower_pieces := [
		{"pos": Vector3(-1.7, 2.1, -1.7), "size": Vector3(0.3, 4.2, 0.3), "kind": "wood", "tint": Color(0.33, 0.27, 0.20, 1.0)},
		{"pos": Vector3(1.7, 2.1, -1.7), "size": Vector3(0.3, 4.2, 0.3), "kind": "wood", "tint": Color(0.33, 0.27, 0.20, 1.0)},
		{"pos": Vector3(-1.7, 2.1, 1.7), "size": Vector3(0.3, 4.2, 0.3), "kind": "wood", "tint": Color(0.33, 0.27, 0.20, 1.0)},
		{"pos": Vector3(1.7, 2.1, 1.7), "size": Vector3(0.3, 4.2, 0.3), "kind": "wood", "tint": Color(0.33, 0.27, 0.20, 1.0)},
		{"pos": Vector3(0.0, 4.35, 0.0), "size": Vector3(4.3, 0.32, 4.3), "kind": "wood", "tint": Color(0.31, 0.25, 0.19, 1.0)},
		{"pos": Vector3(0.0, 6.05, 0.0), "size": Vector3(5.0, 3.3, 5.0), "kind": "metal", "tint": Color(0.44, 0.43, 0.40, 1.0), "shape": "cyl", "radius": 2.5, "height": 3.3},
		{"pos": Vector3(0.0, 8.02, 0.0), "size": Vector3(5.4, 0.6, 5.4), "kind": "metal", "tint": Color(0.36, 0.35, 0.32, 1.0), "shape": "cyl", "radius": 2.7, "height": 0.6},
	]
	_add_structure_group("RailWaterTower", site, layout, water_tower_anchor, 0.0, tower_pieces, false, false)

	var loco_anchor := Vector3(center.x + 42.0, 0.0, center.z - 58.0)
	var loco_pieces := [
		{"pos": Vector3(0.0, 0.72, 0.0), "size": Vector3(2.4, 0.5, 7.6), "kind": "metal", "tint": Color(0.20, 0.19, 0.18, 1.0)},
		{"pos": Vector3(0.0, 1.62, -0.8), "size": Vector3(2.0, 5.0, 2.0), "kind": "metal", "tint": Color(0.22, 0.21, 0.20, 1.0), "shape": "cyl", "radius": 1.0, "height": 5.0, "rot": Vector3(90.0, 0.0, 0.0)},
		{"pos": Vector3(0.0, 1.78, 2.55), "size": Vector3(2.4, 2.4, 2.3), "kind": "metal", "tint": Color(0.24, 0.22, 0.20, 1.0)},
		{"pos": Vector3(0.0, 2.9, -2.75), "size": Vector3(0.8, 1.2, 0.8), "kind": "metal", "tint": Color(0.18, 0.17, 0.16, 1.0), "shape": "cyl", "radius": 0.28, "height": 1.2},
	]
	_add_structure_group("RailLocomotiveHulk", site, layout, loco_anchor, 0.0, loco_pieces, false, false)

	for wagon_i in range(3):
		var wx := 54.0 if wagon_i < 2 else 66.0
		var wz := (42.0 + float(wagon_i % 2) * 42.0) if wagon_i < 2 else 18.0
		var wagon_anchor := Vector3(center.x + wx, 0.0, center.z + wz)
		var tilt := 9.0 if wagon_i == 2 else 0.0
		var wagon_pieces := [
			{"pos": Vector3(0.0, 0.82, 0.0), "size": Vector3(2.4, 0.36, 6.4), "kind": "metal", "tint": Color(0.26, 0.22, 0.18, 1.0)},
			{"pos": Vector3(0.0, 1.72, 0.0), "size": Vector3(2.3, 1.45, 6.0), "kind": "wood", "tint": Color(0.36, 0.29, 0.21, 1.0), "rot": Vector3(0.0, 0.0, tilt)},
		]
		_add_structure_group("RailWagonHulk_%d" % wagon_i, site, layout, wagon_anchor, 0.0, wagon_pieces, false, false)

	for sig_i in range(4):
		var sig_anchor := Vector3(center.x + 23.0, 0.0, center.z - 92.0 + float(sig_i) * 58.0)
		var sig_pieces := [
			{"pos": Vector3(0.0, 2.2, 0.0), "size": Vector3(0.16, 4.4, 0.16), "kind": "wood", "tint": Color(0.30, 0.25, 0.19, 1.0)},
			{"pos": Vector3(0.0, 4.0, 0.45), "size": Vector3(0.9, 0.14, 0.14), "kind": "metal", "tint": Color(0.34, 0.30, 0.24, 1.0)},
			{"pos": Vector3(0.4, 3.55, 0.45), "size": Vector3(0.3, 0.42, 0.06), "kind": "metal", "tint": Color(0.46, 0.25, 0.20, 1.0), "collision": false},
		]
		_add_structure_group("RailSignal_%d" % sig_i, site, layout, sig_anchor, 0.0, sig_pieces, false, false)

	# (Platform cargo is part of the RailPlatform structure group above.)


func _build_site_village(site: Dictionary, palette: Dictionary, layout: Dictionary) -> void:
	var center: Vector3 = site.get("center", Vector3.ZERO)
	var sr := maxf(180.0, float(site.get("radius", 300.0)))
	var dirt: Color = palette["dirt"]
	_add_ground_patch(Vector3(center.x, 0.0, center.z), Vector2(82.0, 66.0), 0.0, Color(0.42, 0.40, 0.35, 1.0), 0.018, "ground_cobble", 0.94)
	_add_site_patch(center, Vector2(48.0, 40.0), 0.0, Color(0.31, 0.27, 0.20, 1.0), 0.021, "ground_dirt")
	_add_site_patch(center + Vector3(2.0, 0.0, 1.0), Vector2(28.0, 22.0), 12.0, (dirt as Color).lightened(0.06), 0.024, "ground_dirt")
	var fountain_pos := Vector3(center.x - 14.0, 0.0, center.z + 2.0)
	var stone_mat_tint := Color(0.66, 0.64, 0.58, 1.0)
	var fountain_pieces := [
		{"pos": Vector3(0.0, 0.45, 0.0), "size": Vector3(4.0, 0.9, 4.0), "kind": "rock", "tint": stone_mat_tint, "shape": "cyl", "radius": 2.0, "height": 0.9},
		{"pos": Vector3(0.0, 1.55, 0.0), "size": Vector3(0.8, 1.4, 0.8), "kind": "rock", "tint": stone_mat_tint},
		{"pos": Vector3(0.0, 2.45, 0.0), "size": Vector3(2.4, 0.26, 0.3), "kind": "rock", "tint": stone_mat_tint},
		{"pos": Vector3(0.0, 3.05, 0.0), "size": Vector3(0.3, 1.4, 0.3), "kind": "rock", "tint": stone_mat_tint},
	]
	_add_structure_group("TownFountain", site, layout, fountain_pos, 0.0, fountain_pieces, true, true)

	var items := [
		["village_house", Vector3(-54.0, 0, -36.0), Vector3(5.4, 5.0, 4.6), 16.0, Color(0.5, 0.46, 0.38, 1.0), Vector3(1.04, 1.0, 1.04)],
		["village_house", Vector3(48.0, 0, -44.0), Vector3(5.2, 4.8, 4.4), -14.0, Color(0.5, 0.46, 0.38, 1.0), Vector3(1.0, 0.96, 1.0)],
		["village_house", Vector3(-58.0, 0, 38.0), Vector3(5.0, 4.7, 4.2), 10.0, Color(0.48, 0.44, 0.36, 1.0), Vector3(0.96, 0.94, 0.98)],
		["village_house", Vector3(60.0, 0, 44.0), Vector3(5.1, 4.8, 4.3), -8.0, Color(0.48, 0.44, 0.36, 1.0), Vector3(0.98, 0.96, 1.0)],
		["village_house", Vector3(-88.0, 0, 10.0), Vector3(5.3, 4.9, 4.5), 86.0, Color(0.5, 0.46, 0.38, 1.0), Vector3(1.0, 0.96, 1.0)],
		["village_house", Vector3(86.0, 0, -12.0), Vector3(5.2, 4.8, 4.4), -72.0, Color(0.5, 0.46, 0.38, 1.0), Vector3(0.98, 0.94, 1.0)],
		["village_house", Vector3(-24.0, 0, -66.0), Vector3(5.1, 4.7, 4.3), 4.0, Color(0.48, 0.44, 0.36, 1.0), Vector3(0.98, 0.95, 0.98)],
		["village_house", Vector3(26.0, 0, 68.0), Vector3(5.0, 4.7, 4.2), -12.0, Color(0.48, 0.44, 0.36, 1.0), Vector3(0.96, 0.94, 0.98)],
		["village_house", Vector3(-94.0, 0, -58.0), Vector3(5.2, 4.8, 4.4), 24.0, Color(0.5, 0.46, 0.38, 1.0), Vector3(1.0, 0.96, 1.0)],
		["village_house", Vector3(88.0, 0, 64.0), Vector3(5.3, 4.9, 4.5), -22.0, Color(0.5, 0.46, 0.38, 1.0), Vector3(1.0, 0.96, 1.0)],
		["village_house", Vector3(-122.0, 0, 78.0), Vector3(5.2, 4.8, 4.4), 14.0, Color(0.48, 0.44, 0.36, 1.0), Vector3(0.98, 0.95, 0.98)],
		["village_house", Vector3(128.0, 0, -72.0), Vector3(5.1, 4.7, 4.3), -18.0, Color(0.48, 0.44, 0.36, 1.0), Vector3(0.98, 0.95, 0.98)],
		["barn", Vector3(70.0, 0, 78.0), Vector3(7.2, 5.7, 5.6), 18.0, Color(0.34, 0.26, 0.18, 1.0), Vector3.ONE],
		["barn", Vector3(-108.0, 0, -86.0), Vector3(7.0, 5.5, 5.4), -12.0, Color(0.34, 0.26, 0.18, 1.0), Vector3.ONE],
		["hut", Vector3(3.5, 0, 14.5), Vector3(3.0, 2.9, 2.8), 30.0, Color(0.32, 0.30, 0.25, 1.0), Vector3(1.05, 1.1, 1.05)],
		["hut", Vector3(-32.0, 0, 48.0), Vector3(3.0, 2.9, 2.8), -24.0, Color(0.32, 0.30, 0.25, 1.0), Vector3(1.05, 1.1, 1.05)],
		["ruin_wall", Vector3(6.5, 0, 5.5), Vector3(4.6, 2.9, 0.9), 12.0, Color(0.44, 0.25, 0.18, 1.0), Vector3.ONE],
		["ruin_wall", Vector3(5.5, 0, -6.5), Vector3(4.6, 2.9, 0.9), 78.0, Color(0.44, 0.25, 0.18, 1.0), Vector3.ONE],
		["ruin_wall", Vector3(-1.5, 0, 12.4), Vector3(4.6, 2.9, 0.9), -8.0, Color(0.44, 0.25, 0.18, 1.0), Vector3.ONE],
		["ruin_wall", Vector3(-36.0, 0, -26.0), Vector3(4.6, 2.9, 0.9), 24.0, Color(0.44, 0.25, 0.18, 1.0), Vector3.ONE],
		["ruin_wall", Vector3(38.0, 0, 22.0), Vector3(4.6, 2.9, 0.9), -54.0, Color(0.44, 0.25, 0.18, 1.0), Vector3.ONE],
		["ruin_wall", Vector3(-24.0, 0, 62.0), Vector3(4.6, 2.9, 0.9), 62.0, Color(0.44, 0.25, 0.18, 1.0), Vector3.ONE],
		["ruin_wall", Vector3(62.0, 0, -14.0), Vector3(4.6, 2.9, 0.9), 84.0, Color(0.44, 0.25, 0.18, 1.0), Vector3.ONE],
		["well", Vector3(11.0, 0, 15.0), Vector3(2.2, 2.7, 2.2), 15.0, Color(0.36, 0.35, 0.32, 1.0), Vector3.ONE],
		["haystack", Vector3(83.0, 0, 90.0), Vector3(2.5, 2.9, 2.5), 10.0, Color(0.44, 0.37, 0.24, 1.0), Vector3.ONE],
		["haystack", Vector3(58.0, 0, 86.0), Vector3(2.4, 2.7, 2.4), -25.0, Color(0.44, 0.37, 0.24, 1.0), Vector3.ONE],
		["haystack", Vector3(-98.0, 0, -70.0), Vector3(2.4, 2.8, 2.4), 18.0, Color(0.44, 0.37, 0.24, 1.0), Vector3.ONE],
		["cart", Vector3(74.0, 0, 68.0), Vector3(2.0, 1.9, 3.0), -35.0, Color(0.32, 0.23, 0.15, 1.0), Vector3.ONE],
		["cart", Vector3(-46.0, 0, 32.0), Vector3(2.0, 1.9, 3.0), 42.0, Color(0.32, 0.23, 0.15, 1.0), Vector3.ONE],
		["telegraph_pole", Vector3(-18.0, 0, 30.0), Vector3(0.5, 7.2, 0.5), 8.0, Color(0.30, 0.24, 0.18, 1.0), Vector3(0.95, 0.92, 0.95)],
		["telegraph_pole", Vector3(34.0, 0, -34.0), Vector3(0.5, 7.2, 0.5), 12.0, Color(0.30, 0.24, 0.18, 1.0), Vector3(0.95, 0.92, 0.95)],
		["telegraph_pole", Vector3(64.0, 0, 18.0), Vector3(0.5, 7.2, 0.5), -6.0, Color(0.30, 0.24, 0.18, 1.0), Vector3(0.95, 0.92, 0.95)],
		["fence", Vector3(3.0, 0, -13.5), Vector3(3.3, 1.2, 0.32), 4.0, Color(0.36, 0.28, 0.18, 1.0), Vector3.ONE],
		["fence", Vector3(-0.6, 0, -13.8), Vector3(3.3, 1.2, 0.32), -4.0, Color(0.36, 0.28, 0.18, 1.0), Vector3.ONE],
		["fence", Vector3(38.0, 0, 28.0), Vector3(3.3, 1.2, 0.32), 82.0, Color(0.36, 0.28, 0.18, 1.0), Vector3.ONE],
		["fence", Vector3(-40.0, 0, 22.0), Vector3(3.3, 1.2, 0.32), 10.0, Color(0.36, 0.28, 0.18, 1.0), Vector3.ONE],
		["fence", Vector3(20.0, 0, 46.0), Vector3(3.3, 1.2, 0.32), -6.0, Color(0.36, 0.28, 0.18, 1.0), Vector3.ONE],
		["fence", Vector3(-68.0, 0, 48.0), Vector3(3.3, 1.2, 0.32), 68.0, Color(0.36, 0.28, 0.18, 1.0), Vector3.ONE],
		["stone_wall", Vector3(0.5, 0, -17.5), Vector3(3.8, 1.15, 0.7), 85.0, Color(0.38, 0.37, 0.34, 1.0), Vector3.ONE],
		["stone_wall", Vector3(7.0, 0, -18.5), Vector3(3.8, 1.15, 0.7), 92.0, Color(0.38, 0.37, 0.34, 1.0), Vector3.ONE],
		["stone_wall", Vector3(-14.5, 0, 3.0), Vector3(3.8, 1.15, 0.7), 6.0, Color(0.38, 0.37, 0.34, 1.0), Vector3.ONE],
		["stone_wall", Vector3(28.0, 0, -42.0), Vector3(3.8, 1.15, 0.7), 22.0, Color(0.38, 0.37, 0.34, 1.0), Vector3.ONE],
		["stone_wall", Vector3(-42.0, 0, -4.0), Vector3(3.8, 1.15, 0.7), 78.0, Color(0.38, 0.37, 0.34, 1.0), Vector3.ONE],
		["stone_wall", Vector3(44.0, 0, 8.0), Vector3(3.8, 1.15, 0.7), 88.0, Color(0.38, 0.37, 0.34, 1.0), Vector3.ONE],
		["hedgerow", Vector3(22.0, 0, 5.0), Vector3(4.0, 1.65, 1.3), 6.0, Color(0.18, 0.24, 0.16, 1.0), Vector3.ONE],
		["hedgerow", Vector3(-52.0, 0, -16.0), Vector3(4.0, 1.65, 1.3), 80.0, Color(0.18, 0.24, 0.16, 1.0), Vector3.ONE],
		["hedgerow", Vector3(32.0, 0, 56.0), Vector3(4.0, 1.65, 1.3), 12.0, Color(0.18, 0.24, 0.16, 1.0), Vector3.ONE],
		["hedgerow", Vector3(-78.0, 0, 34.0), Vector3(4.0, 1.65, 1.3), 44.0, Color(0.18, 0.24, 0.16, 1.0), Vector3.ONE],
		["sandbag", Vector3(-3.5, 0, -3.5), Vector3(2.4, 0.95, 0.9), 42.0, Color(0.37, 0.36, 0.29, 1.0), Vector3(1.05, 1.0, 1.0)],
		["sandbag", Vector3(2.0, 0, 5.5), Vector3(2.4, 0.95, 0.9), -30.0, Color(0.37, 0.36, 0.29, 1.0), Vector3(1.05, 1.0, 1.0)],
		["sandbag", Vector3(24.0, 0, -22.0), Vector3(2.4, 0.95, 0.9), 60.0, Color(0.37, 0.36, 0.29, 1.0), Vector3(1.05, 1.0, 1.0)],
		["sandbag", Vector3(-30.0, 0, 20.0), Vector3(2.4, 0.95, 0.9), -18.0, Color(0.37, 0.36, 0.29, 1.0), Vector3(1.05, 1.0, 1.0)],
		["crate", Vector3(7.0, 0, -5.2), Vector3(1.1, 0.9, 0.9), 20.0, Color(0.38, 0.34, 0.28, 1.0), Vector3(0.92, 0.9, 0.96)],
		["crate", Vector3(-6.2, 0, -5.6), Vector3(1.1, 0.9, 0.9), -15.0, Color(0.38, 0.34, 0.28, 1.0), Vector3(0.92, 0.9, 0.96)],
		["crate", Vector3(18.0, 0, 12.0), Vector3(1.2, 0.95, 0.95), 28.0, Color(0.38, 0.34, 0.28, 1.0), Vector3(1.0, 0.96, 1.0)],
		["crate", Vector3(-22.0, 0, -14.0), Vector3(1.2, 0.95, 0.95), -22.0, Color(0.38, 0.34, 0.28, 1.0), Vector3(1.0, 0.96, 1.0)],
		["barrel", Vector3(4.5, 0, -4.2), Vector3(0.66, 0.95, 0.66), 18.0, Color(0.25, 0.28, 0.22, 1.0), Vector3.ONE],
		["barrel", Vector3(-5.0, 0, 6.0), Vector3(0.66, 0.95, 0.66), -22.0, Color(0.25, 0.28, 0.22, 1.0), Vector3.ONE],
		["barrel", Vector3(25.0, 0, 16.0), Vector3(0.68, 1.0, 0.68), 12.0, Color(0.25, 0.28, 0.22, 1.0), Vector3.ONE],
		["barrel", Vector3(-28.0, 0, -10.0), Vector3(0.68, 1.0, 0.68), -28.0, Color(0.25, 0.28, 0.22, 1.0), Vector3.ONE],
		["rubble_pile", Vector3(5.5, 0, 7.2), Vector3(2.4, 0.8, 1.7), 25.0, Color(0.38, 0.30, 0.23, 1.0), Vector3.ONE],
		["rubble_pile", Vector3(-48.0, 0, -30.0), Vector3(2.4, 0.8, 1.7), -12.0, Color(0.38, 0.30, 0.23, 1.0), Vector3.ONE],
		["rubble_pile", Vector3(46.0, 0, 26.0), Vector3(2.4, 0.8, 1.7), 38.0, Color(0.38, 0.30, 0.23, 1.0), Vector3.ONE],
		["wrecked_truck", Vector3(-34.0, 0, 50.0), Vector3(2.4, 2.1, 5.4), 58.0, Color(0.24, 0.21, 0.18, 1.0), Vector3.ONE],
		["dead_tree", Vector3(-6.5, 0, 5.0), Vector3(0.9, 3.4, 0.9), 34.0, Color(0.15, 0.14, 0.12, 1.0), Vector3.ONE],
		["dead_tree", Vector3(52.0, 0, -22.0), Vector3(0.9, 3.5, 0.9), 110.0, Color(0.15, 0.14, 0.12, 1.0), Vector3.ONE],
		["pine_tree", Vector3(-70.0, 0, 18.0), Vector3(0.62, 4.0, 0.62), 20.0, Color(0.24, 0.29, 0.20, 1.0), Vector3(1.3, 1.32, 1.3)],
		["pine_tree", Vector3(66.0, 0, -44.0), Vector3(0.62, 4.0, 0.62), 55.0, Color(0.24, 0.29, 0.20, 1.0), Vector3(1.3, 1.32, 1.3)],
	]
	for item in items:
		_add_site_prop_rel(site, layout, str(item[0]), item[1], item[2], float(item[3]), item[4], true, item[5])
	var objectives: Array = site.get("objectives", [])
	if objectives.size() > 1:
		var farm_anchor: Vector3 = objectives[1]
		_add_site_patch(farm_anchor, Vector2(34.0, 26.0), 12.0, (dirt as Color).darkened(0.04), 0.017, "ground_dirt")
		var farm_items := [
			["barn", Vector3(9.0, 0, 8.0), Vector3(7.2, 5.7, 5.6), 18.0, Color(0.34, 0.26, 0.18, 1.0)],
			["haystack", Vector3(-7.5, 0, 8.0), Vector3(2.5, 2.9, 2.5), 10.0, Color(0.44, 0.37, 0.24, 1.0)],
			["haystack", Vector3(8.0, 0, -7.5), Vector3(2.4, 2.7, 2.4), -25.0, Color(0.44, 0.37, 0.24, 1.0)],
			["cart", Vector3(-8.0, 0, -7.0), Vector3(2.0, 1.9, 3.0), -35.0, Color(0.32, 0.23, 0.15, 1.0)],
			["fence", Vector3(-5.0, 0, -6.5), Vector3(3.3, 1.2, 0.32), 65.0, Color(0.36, 0.28, 0.18, 1.0)],
			["telegraph_pole", Vector3(2.0, 0, 9.0), Vector3(0.5, 7.2, 0.5), 8.0, Color(0.30, 0.24, 0.18, 1.0)],
			["sandbag", Vector3(4.5, 0, -4.5), Vector3(2.4, 0.95, 0.9), 20.0, Color(0.37, 0.36, 0.29, 1.0)],
			["crate", Vector3(-4.5, 0, -5.0), Vector3(1.1, 0.9, 0.9), 20.0, Color(0.38, 0.34, 0.28, 1.0)],
			["barrel", Vector3(5.0, 0, 5.5), Vector3(0.66, 0.95, 0.66), -15.0, Color(0.25, 0.28, 0.22, 1.0)],
			["hedgerow", Vector3(-10.0, 0, 2.0), Vector3(4.0, 1.65, 1.3), 72.0, Color(0.18, 0.24, 0.16, 1.0)],
		]
		for item in farm_items:
			_add_site_prop_anchor(site, layout, farm_anchor, str(item[0]), item[1], item[2], float(item[3]), item[4], true)
	_add_orchard_rows(site, layout, center + Vector3(74.0, 0.0, 46.0), 4, 5, 7.5, 7.0, -22.0, 51021)
	_add_orchard_rows(site, layout, center + Vector3(-84.0, 0.0, -42.0), 3, 5, 7.5, 7.0, 16.0, 51022)
	_add_bocage_ring(site, layout, center, sr, 0.82, 22, 51031, 4)
	_add_lamp_post(Vector3(center.x - 6.3, 0.0, center.z + 17.9), Color(1.0, 0.74, 0.44, 1.0), 1.05, 9.5)
	_add_lamp_post(Vector3(center.x - 18.7, 0.0, center.z - 3.3), Color(1.0, 0.74, 0.44, 1.0), 0.95, 9.0)
	_add_lamp_post(Vector3(center.x + 3.3, 0.0, center.z - 18.7), Color(1.0, 0.74, 0.44, 1.0), 0.9, 9.0)
	_add_smoke_column(_grounded(center.x - 2.0, 1.0, center.z + 13.0), 4, 0.8)
	_add_ground_fire(Vector3(center.x - 2.0, 0.0, center.z + 13.0), 0.78)


func _build_site_strongpoint(site: Dictionary, palette: Dictionary, layout: Dictionary) -> void:
	var center: Vector3 = site.get("center", Vector3.ZERO)
	var sr := maxf(180.0, float(site.get("radius", 300.0)))
	_add_ground_patch(Vector3(center.x, 0.0, center.z), Vector2(176.0, 132.0), 0.0, (palette["mud"] as Color).darkened(0.06), 0.018, "ground_dirt")
	_add_site_patch(center + Vector3(0.0, 0.0, -3.0), Vector2(96.0, 68.0), 5.0, (palette["soil_dark"] as Color).lightened(0.04), 0.021, "ground_mud", 0.72)
	var items := [
		["bunker", Vector3(0.0, 0, -18.5), Vector3(5.0, 2.8, 4.3), 0.0, Color(0.42, 0.42, 0.39, 1.0), Vector3(1.08, 1.08, 1.08)],
		["bunker", Vector3(-16.0, 0, -58.0), Vector3(5.0, 2.8, 4.3), 12.0, Color(0.42, 0.42, 0.39, 1.0), Vector3(1.1, 1.08, 1.1)],
		["bunker", Vector3(46.0, 0, -38.0), Vector3(5.0, 2.8, 4.3), -22.0, Color(0.42, 0.42, 0.39, 1.0), Vector3(1.08, 1.06, 1.08)],
		["watchtower", Vector3(-10.5, 0, -5.0), Vector3(2.4, 4.0, 2.4), 12.0, Color(0.34, 0.32, 0.28, 1.0), Vector3(1.12, 1.15, 1.12)],
		["watchtower", Vector3(38.0, 0, 42.0), Vector3(2.4, 4.0, 2.4), -18.0, Color(0.34, 0.32, 0.28, 1.0), Vector3(1.12, 1.15, 1.12)],
		["artillery", Vector3(7.5, 0, -0.5), Vector3(2.8, 1.7, 4.0), -28.0, Color(0.30, 0.30, 0.28, 1.0), Vector3.ONE],
		["artillery", Vector3(-28.0, 0, 18.0), Vector3(2.8, 1.7, 4.0), 24.0, Color(0.30, 0.30, 0.28, 1.0), Vector3.ONE],
		["artillery", Vector3(-44.0, 0, -24.0), Vector3(2.8, 1.7, 4.0), -52.0, Color(0.30, 0.30, 0.28, 1.0), Vector3.ONE],
		["artillery", Vector3(34.0, 0, -20.0), Vector3(2.8, 1.7, 4.0), 14.0, Color(0.30, 0.30, 0.28, 1.0), Vector3.ONE],
		["wrecked_truck", Vector3(-20.5, 0, 7.5), Vector3(2.4, 2.1, 5.4), 32.0, Color(0.24, 0.21, 0.18, 1.0), Vector3.ONE],
		["wrecked_truck", Vector3(58.0, 0, 8.0), Vector3(2.4, 2.1, 5.4), -48.0, Color(0.24, 0.21, 0.18, 1.0), Vector3.ONE],
		["trench", Vector3(-10.2, 0, 9.0), Vector3(4.3, 1.2, 1.6), -8.0, Color(0.31, 0.25, 0.17, 1.0), Vector3.ONE],
		["trench", Vector3(10.2, 0, 8.5), Vector3(4.3, 1.2, 1.6), 12.0, Color(0.31, 0.25, 0.17, 1.0), Vector3.ONE],
		["trench", Vector3(-28.0, 0, 0.0), Vector3(4.3, 1.2, 1.6), 72.0, Color(0.31, 0.25, 0.17, 1.0), Vector3.ONE],
		["trench", Vector3(28.0, 0, 2.0), Vector3(4.3, 1.2, 1.6), 58.0, Color(0.31, 0.25, 0.17, 1.0), Vector3.ONE],
		["trench", Vector3(-4.0, 0, 26.0), Vector3(4.3, 1.2, 1.6), 84.0, Color(0.31, 0.25, 0.17, 1.0), Vector3.ONE],
		["trench", Vector3(-38.0, 0, 34.0), Vector3(4.3, 1.2, 1.6), 18.0, Color(0.31, 0.25, 0.17, 1.0), Vector3.ONE],
		["trench", Vector3(40.0, 0, 24.0), Vector3(4.3, 1.2, 1.6), -22.0, Color(0.31, 0.25, 0.17, 1.0), Vector3.ONE],
		["trench", Vector3(-6.0, 0, -44.0), Vector3(4.3, 1.2, 1.6), 6.0, Color(0.31, 0.25, 0.17, 1.0), Vector3.ONE],
		["trench", Vector3(22.0, 0, -54.0), Vector3(4.3, 1.2, 1.6), -34.0, Color(0.31, 0.25, 0.17, 1.0), Vector3.ONE],
		["sandbag", Vector3(-6.0, 0, 5.5), Vector3(2.4, 0.95, 0.9), 8.0, Color(0.37, 0.36, 0.29, 1.0), Vector3(1.1, 1.0, 1.0)],
		["sandbag", Vector3(5.5, 0, 5.5), Vector3(2.4, 0.95, 0.9), -10.0, Color(0.37, 0.36, 0.29, 1.0), Vector3(1.1, 1.0, 1.0)],
		["sandbag", Vector3(-3.4, 0, 2.0), Vector3(2.4, 0.95, 0.9), 4.0, Color(0.37, 0.36, 0.29, 1.0), Vector3(1.05, 1.0, 1.0)],
		["sandbag", Vector3(-18.0, 0, 22.0), Vector3(2.4, 0.95, 0.9), 24.0, Color(0.37, 0.36, 0.29, 1.0), Vector3(1.05, 1.0, 1.0)],
		["sandbag", Vector3(20.0, 0, 18.0), Vector3(2.4, 0.95, 0.9), -26.0, Color(0.37, 0.36, 0.29, 1.0), Vector3(1.05, 1.0, 1.0)],
		["sandbag", Vector3(52.0, 0, 22.0), Vector3(2.4, 0.95, 0.9), 68.0, Color(0.37, 0.36, 0.29, 1.0), Vector3(1.05, 1.0, 1.0)],
		["sandbag", Vector3(-52.0, 0, -12.0), Vector3(2.4, 0.95, 0.9), 32.0, Color(0.37, 0.36, 0.29, 1.0), Vector3(1.05, 1.0, 1.0)],
		["tank_trap", Vector3(-5.8, 0, 11.5), Vector3(2.0, 1.3, 1.5), 15.0, Color(0.28, 0.27, 0.25, 1.0), Vector3.ONE],
		["tank_trap", Vector3(4.8, 0, 12.5), Vector3(2.0, 1.3, 1.5), 40.0, Color(0.28, 0.27, 0.25, 1.0), Vector3.ONE],
		["tank_trap", Vector3(-28.0, 0, 42.0), Vector3(2.0, 1.3, 1.5), 28.0, Color(0.28, 0.27, 0.25, 1.0), Vector3.ONE],
		["tank_trap", Vector3(-20.0, 0, 44.0), Vector3(2.0, 1.3, 1.5), 50.0, Color(0.28, 0.27, 0.25, 1.0), Vector3.ONE],
		["tank_trap", Vector3(12.0, 0, 36.0), Vector3(2.0, 1.3, 1.5), -12.0, Color(0.28, 0.27, 0.25, 1.0), Vector3.ONE],
		["tank_trap", Vector3(30.0, 0, 34.0), Vector3(2.0, 1.3, 1.5), 18.0, Color(0.28, 0.27, 0.25, 1.0), Vector3.ONE],
		["tank_trap", Vector3(48.0, 0, 36.0), Vector3(2.0, 1.3, 1.5), 42.0, Color(0.28, 0.27, 0.25, 1.0), Vector3.ONE],
		["barbed_wire", Vector3(-14.0, 0, 13.0), Vector3(3.8, 1.35, 0.7), 18.0, Color(0.30, 0.26, 0.20, 1.0), Vector3.ONE],
		["barbed_wire", Vector3(12.5, 0, 10.5), Vector3(3.8, 1.35, 0.7), -12.0, Color(0.30, 0.26, 0.20, 1.0), Vector3.ONE],
		["barbed_wire", Vector3(-15.5, 0, 5.0), Vector3(3.8, 1.35, 0.7), 78.0, Color(0.30, 0.26, 0.20, 1.0), Vector3.ONE],
		["barbed_wire", Vector3(-36.0, 0, 46.0), Vector3(3.8, 1.35, 0.7), 8.0, Color(0.30, 0.26, 0.20, 1.0), Vector3.ONE],
		["barbed_wire", Vector3(-14.0, 0, 50.0), Vector3(3.8, 1.35, 0.7), 74.0, Color(0.30, 0.26, 0.20, 1.0), Vector3.ONE],
		["barbed_wire", Vector3(6.0, 0, 44.0), Vector3(3.8, 1.35, 0.7), 4.0, Color(0.30, 0.26, 0.20, 1.0), Vector3.ONE],
		["barbed_wire", Vector3(42.0, 0, 44.0), Vector3(3.8, 1.35, 0.7), -18.0, Color(0.30, 0.26, 0.20, 1.0), Vector3.ONE],
		["barbed_wire", Vector3(-60.0, 0, 10.0), Vector3(3.8, 1.35, 0.7), 82.0, Color(0.30, 0.26, 0.20, 1.0), Vector3.ONE],
		["crate", Vector3(-5.0, 0, -1.5), Vector3(1.25, 1.0, 1.0), 14.0, Color(0.38, 0.34, 0.28, 1.0), Vector3(1.05, 1.0, 1.1)],
		["crate", Vector3(6.6, 0, -2.8), Vector3(1.15, 0.92, 0.95), -18.0, Color(0.38, 0.34, 0.28, 1.0), Vector3(0.98, 0.92, 1.0)],
		["crate", Vector3(-34.0, 0, -8.0), Vector3(1.25, 1.0, 1.0), 22.0, Color(0.38, 0.34, 0.28, 1.0), Vector3(1.05, 1.0, 1.1)],
		["crate", Vector3(18.0, 0, -14.0), Vector3(1.15, 0.92, 0.95), -8.0, Color(0.38, 0.34, 0.28, 1.0), Vector3(0.98, 0.92, 1.0)],
		["ammo_box", Vector3(-24.0, 0, 12.0), Vector3(0.8, 0.45, 0.55), 16.0, Color(0.30, 0.32, 0.23, 1.0), Vector3.ONE],
		["ammo_box", Vector3(16.0, 0, 24.0), Vector3(0.8, 0.45, 0.55), -24.0, Color(0.30, 0.32, 0.23, 1.0), Vector3.ONE],
		["ammo_box", Vector3(36.0, 0, -28.0), Vector3(0.8, 0.45, 0.55), 32.0, Color(0.30, 0.32, 0.23, 1.0), Vector3.ONE],
		["barrel", Vector3(-3.6, 0, -3.2), Vector3(0.68, 1.0, 0.68), 22.0, Color(0.25, 0.28, 0.22, 1.0), Vector3.ONE],
		["barrel", Vector3(7.4, 0, -4.0), Vector3(0.68, 1.0, 0.68), -12.0, Color(0.25, 0.28, 0.22, 1.0), Vector3.ONE],
		["barrel", Vector3(28.0, 0, 10.0), Vector3(0.68, 1.0, 0.68), 18.0, Color(0.25, 0.28, 0.22, 1.0), Vector3.ONE],
		["rock_cluster", Vector3(10.5, 0, -2.5), Vector3(2.8, 1.2, 2.2), 40.0, Color(0.36, 0.35, 0.32, 1.0), Vector3(1.08, 1.05, 1.1)],
		["rock_cluster", Vector3(-17.5, 0, 2.0), Vector3(2.6, 1.2, 2.0), -25.0, Color(0.36, 0.35, 0.32, 1.0), Vector3.ONE],
		["rock_cluster", Vector3(-46.0, 0, 28.0), Vector3(2.8, 1.2, 2.2), 22.0, Color(0.36, 0.35, 0.32, 1.0), Vector3.ONE],
		["rock_cluster", Vector3(50.0, 0, -54.0), Vector3(2.8, 1.2, 2.2), -38.0, Color(0.36, 0.35, 0.32, 1.0), Vector3.ONE],
		["fence", Vector3(-16.5, 0, 6.5), Vector3(3.3, 1.2, 0.32), 68.0, Color(0.36, 0.28, 0.18, 1.0), Vector3.ONE],
		["fence", Vector3(16.5, 0, 3.0), Vector3(3.3, 1.2, 0.32), 78.0, Color(0.36, 0.28, 0.18, 1.0), Vector3.ONE],
		["stone_wall", Vector3(17.5, 0, 1.0), Vector3(3.8, 1.15, 0.7), 82.0, Color(0.38, 0.37, 0.34, 1.0), Vector3.ONE],
		["stone_wall", Vector3(-52.0, 0, -34.0), Vector3(3.8, 1.15, 0.7), 14.0, Color(0.38, 0.37, 0.34, 1.0), Vector3.ONE],
		["hedgerow", Vector3(-20.5, 0, -9.5), Vector3(4.0, 1.65, 1.3), 8.0, Color(0.18, 0.24, 0.16, 1.0), Vector3.ONE],
		["hedgerow", Vector3(28.0, 0, 62.0), Vector3(4.0, 1.65, 1.3), 18.0, Color(0.18, 0.24, 0.16, 1.0), Vector3.ONE],
		["rubble_pile", Vector3(5.4, 0, -6.4), Vector3(2.4, 0.8, 1.6), 60.0, Color(0.34, 0.32, 0.29, 1.0), Vector3.ONE],
		["rubble_pile", Vector3(-30.0, 0, -36.0), Vector3(2.4, 0.8, 1.6), 12.0, Color(0.34, 0.32, 0.29, 1.0), Vector3.ONE],
		["telegraph_pole", Vector3(-7.2, 0, 17.5), Vector3(0.5, 7.2, 0.5), 2.0, Color(0.30, 0.24, 0.18, 1.0), Vector3(0.95, 0.92, 0.95)],
		["telegraph_pole", Vector3(44.0, 0, 58.0), Vector3(0.5, 7.2, 0.5), 14.0, Color(0.30, 0.24, 0.18, 1.0), Vector3(0.95, 0.92, 0.95)],
		["dead_tree", Vector3(-18.5, 0, -4.5), Vector3(0.9, 3.5, 0.9), 110.0, Color(0.15, 0.14, 0.12, 1.0), Vector3.ONE],
		["dead_tree", Vector3(36.0, 0, -58.0), Vector3(0.9, 3.5, 0.9), 40.0, Color(0.15, 0.14, 0.12, 1.0), Vector3.ONE],
		["pine_tree", Vector3(-64.0, 0, 36.0), Vector3(0.62, 4.0, 0.62), 20.0, Color(0.24, 0.29, 0.20, 1.0), Vector3(1.25, 1.28, 1.25)],
		["pine_tree", Vector3(62.0, 0, -30.0), Vector3(0.62, 4.0, 0.62), 70.0, Color(0.24, 0.29, 0.20, 1.0), Vector3(1.25, 1.28, 1.25)],
	]
	for item in items:
		_add_site_prop_rel(site, layout, str(item[0]), item[1], item[2], float(item[3]), item[4], true, item[5])
	var objectives: Array = site.get("objectives", [])
	if objectives.size() > 2:
		var obs_anchor: Vector3 = objectives[2]
		var obs_pos := Vector3(obs_anchor.x + 7.0, 0.0, obs_anchor.z - 6.0)
		var conc := Color(0.74, 0.74, 0.69, 1.0)
		var obs_pieces := [
			{"pos": Vector3(0.0, 2.6, 0.0), "size": Vector3(3.4, 5.2, 3.4), "kind": "concrete", "tint": conc},
			{"pos": Vector3(0.0, 6.5, 0.0), "size": Vector3(4.4, 2.6, 4.4), "kind": "concrete", "tint": conc},
			{"pos": Vector3(0.0, 7.95, 0.0), "size": Vector3(5.0, 0.3, 5.0), "kind": "concrete", "tint": Color(0.68, 0.68, 0.64, 1.0)},
			{"pos": Vector3(0.0, 9.6, 0.0), "size": Vector3(0.18, 3.2, 0.18), "kind": "metal", "tint": Color(0.26, 0.25, 0.23, 1.0), "collision": false},
			{"pos": Vector3(0.0, 6.6, 2.24), "size": Vector3(2.8, 0.42, 0.08), "kind": "metal", "tint": Color(0.10, 0.10, 0.10, 1.0), "collision": false},
			{"pos": Vector3(0.0, 2.5, 1.74), "size": Vector3(1.9, 0.55, 0.08), "kind": "metal", "tint": Color(0.10, 0.10, 0.10, 1.0), "collision": false},
		]
		_add_structure_group("ObservationPost", site, layout, obs_pos, 20.0, obs_pieces, true, true)
	if objectives.size() > 1:
		var battery_anchor: Vector3 = objectives[1]
		var battery_items := [
			["artillery", Vector3(6.0, 0, 5.0), Vector3(2.8, 1.7, 4.0), -28.0, Color(0.30, 0.30, 0.28, 1.0)],
			["artillery", Vector3(-8.0, 0, -5.0), Vector3(2.8, 1.7, 4.0), 24.0, Color(0.30, 0.30, 0.28, 1.0)],
			["bunker", Vector3(-10.0, 0, 8.0), Vector3(5.0, 2.8, 4.3), 12.0, Color(0.42, 0.42, 0.39, 1.0)],
			["sandbag", Vector3(-5.0, 0, 5.0), Vector3(2.4, 0.95, 0.9), 12.0, Color(0.37, 0.36, 0.29, 1.0)],
			["ammo_box", Vector3(4.0, 0, 2.0), Vector3(0.8, 0.45, 0.55), 15.0, Color(0.30, 0.32, 0.23, 1.0)],
			["crate", Vector3(9.0, 0, -2.0), Vector3(1.2, 0.95, 0.95), -15.0, Color(0.38, 0.34, 0.28, 1.0)],
			["trench", Vector3(-7.0, 0, -8.0), Vector3(4.3, 1.2, 1.6), 10.0, Color(0.31, 0.25, 0.17, 1.0)],
			["barbed_wire", Vector3(8.0, 0, 9.0), Vector3(3.8, 1.35, 0.7), 18.0, Color(0.30, 0.26, 0.20, 1.0)],
			["tank_trap", Vector3(-2.0, 0, -9.0), Vector3(2.0, 1.3, 1.5), 20.0, Color(0.28, 0.27, 0.25, 1.0)],
		]
		for item in battery_items:
			_add_site_prop_anchor(site, layout, battery_anchor, str(item[0]), item[1], item[2], float(item[3]), item[4], true)
	var outpost_anchor: Vector3 = objectives[0] if not objectives.is_empty() else center
	_add_site_patch(outpost_anchor, Vector2(28.0, 24.0), 4.0, (palette["mud"] as Color).darkened(0.05), 0.019, "ground_mud", 0.72)
	_add_bocage_ring(site, layout, center, sr, 0.80, 20, 52041, 3)
	_add_smoke_column(_grounded(center.x - 10.5, 5.4, center.z - 5.0), 5, 1.0)
	_add_smoke_column(_grounded(center.x - 20.5, 1.4, center.z + 7.5), 3, 0.6)
	_add_ember_particles(_grounded(center.x - 20.5, 0.9, center.z + 7.5), 1.0)
	_add_ground_fire(Vector3(center.x - 20.5, 0.0, center.z + 7.5), 0.85)
	_add_lamp_post(Vector3(center.x - 6.6, 0.0, center.z - 3.0), Color(1.0, 0.72, 0.42, 1.0), 1.15, 10.0)
	_add_lamp_post(Vector3(center.x + 7.8, 0.0, center.z + 3.0), Color(1.0, 0.72, 0.42, 1.0), 0.9, 8.5)
	if objectives.size() > 2:
		var obs_anchor2: Vector3 = objectives[2]
		_add_lamp_post(Vector3(obs_anchor2.x + 3.0, 0.0, obs_anchor2.z + 4.0), Color(1.0, 0.72, 0.42, 1.0), 0.85, 8.5)


func _build_site_depot(site: Dictionary, palette: Dictionary, layout: Dictionary) -> void:
	var center: Vector3 = site.get("center", Vector3.ZERO)
	var sr := maxf(180.0, float(site.get("radius", 300.0)))
	_add_ground_patch(Vector3(center.x, 0.0, center.z), Vector2(126.0, 156.0), 0.0, (palette["dirt"] as Color).darkened(0.08), 0.018, "ground_dirt")
	_add_site_patch(center + Vector3(-34.0, 0.0, -18.0), Vector2(68.0, 54.0), 6.0, (palette["mud"] as Color).darkened(0.04), 0.021, "ground_mud", 0.76)
	_build_rail_yard(site, layout, center, palette)
	var sign := Label3D.new()
	sign.name = "RailSidingLabel"
	sign.text = "VIRE RAIL MARSHALLING YARD"
	sign.position = Vector3(center.x + 15.0, _terrain_height(center.x + 15.0, center.z - 92.0) + 3.2, center.z - 92.0)
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.modulate = Color(0.90, 0.87, 0.76, 0.9)
	add_child(sign)
	var items := [
		["barn", Vector3(-62.0, 0, -38.0), Vector3(7.2, 5.7, 5.6), 8.0, Color(0.34, 0.26, 0.18, 1.0), Vector3.ONE],
		["barn", Vector3(-48.0, 0, 42.0), Vector3(7.0, 5.5, 5.4), -12.0, Color(0.34, 0.26, 0.18, 1.0), Vector3.ONE],
		["barn", Vector3(-18.0, 0, -112.0), Vector3(7.0, 5.5, 5.4), 76.0, Color(0.34, 0.26, 0.18, 1.0), Vector3.ONE],
		["hut", Vector3(-88.0, 0, 8.0), Vector3(3.2, 3.2, 2.9), -24.0, Color(0.32, 0.30, 0.25, 1.0), Vector3(1.1, 1.12, 1.1)],
		["hut", Vector3(-72.0, 0, 84.0), Vector3(3.1, 3.1, 2.9), 16.0, Color(0.32, 0.30, 0.25, 1.0), Vector3(1.08, 1.1, 1.08)],
		["wrecked_truck", Vector3(-20.0, 0, -2.0), Vector3(2.4, 2.1, 5.4), 64.0, Color(0.24, 0.21, 0.18, 1.0), Vector3.ONE],
		["wrecked_truck", Vector3(-38.0, 0, 78.0), Vector3(2.4, 2.1, 5.4), -28.0, Color(0.24, 0.21, 0.18, 1.0), Vector3.ONE],
		["crate", Vector3(-8.0, 0, 4.0), Vector3(1.4, 1.15, 1.1), 16.0, Color(0.38, 0.34, 0.28, 1.0), Vector3(1.2, 1.15, 1.15)],
		["crate", Vector3(-6.8, 0, 5.2), Vector3(1.2, 0.95, 0.95), -22.0, Color(0.36, 0.31, 0.23, 1.0), Vector3.ONE],
		["crate", Vector3(-30.0, 0, 22.0), Vector3(1.4, 1.15, 1.1), 12.0, Color(0.38, 0.34, 0.28, 1.0), Vector3(1.2, 1.15, 1.15)],
		["crate", Vector3(-44.0, 0, 32.0), Vector3(1.2, 0.95, 0.95), -32.0, Color(0.36, 0.31, 0.23, 1.0), Vector3.ONE],
		["crate", Vector3(-56.0, 0, -22.0), Vector3(1.4, 1.15, 1.1), 28.0, Color(0.38, 0.34, 0.28, 1.0), Vector3(1.2, 1.15, 1.15)],
		["crate", Vector3(-22.0, 0, -86.0), Vector3(1.25, 1.0, 1.0), -10.0, Color(0.38, 0.34, 0.28, 1.0), Vector3(1.1, 1.05, 1.08)],
		["barrel", Vector3(-5.0, 0, 2.5), Vector3(0.68, 1.0, 0.68), 12.0, Color(0.25, 0.28, 0.22, 1.0), Vector3.ONE],
		["barrel", Vector3(-4.2, 0, 3.3), Vector3(0.68, 1.0, 0.68), -30.0, Color(0.25, 0.28, 0.22, 1.0), Vector3.ONE],
		["barrel", Vector3(-34.0, 0, 26.0), Vector3(0.68, 1.0, 0.68), 22.0, Color(0.25, 0.28, 0.22, 1.0), Vector3.ONE],
		["barrel", Vector3(-36.0, 0, 24.5), Vector3(0.68, 1.0, 0.68), -16.0, Color(0.25, 0.28, 0.22, 1.0), Vector3.ONE],
		["ammo_box", Vector3(-26.0, 0, 20.0), Vector3(0.8, 0.45, 0.55), 18.0, Color(0.30, 0.32, 0.23, 1.0), Vector3.ONE],
		["ammo_box", Vector3(-52.0, 0, 38.0), Vector3(0.8, 0.45, 0.55), -14.0, Color(0.30, 0.32, 0.23, 1.0), Vector3.ONE],
		["telegraph_pole", Vector3(-14.0, 0, -62.0), Vector3(0.5, 7.2, 0.5), 12.0, Color(0.30, 0.24, 0.18, 1.0), Vector3(0.95, 0.92, 0.95)],
		["telegraph_pole", Vector3(-78.0, 0, 40.0), Vector3(0.5, 7.2, 0.5), -6.0, Color(0.30, 0.24, 0.18, 1.0), Vector3(0.95, 0.92, 0.95)],
		["telegraph_pole", Vector3(-58.0, 0, 116.0), Vector3(0.5, 7.2, 0.5), 30.0, Color(0.30, 0.24, 0.18, 1.0), Vector3(0.95, 0.92, 0.95)],
		["fence", Vector3(-70.0, 0, -56.0), Vector3(3.3, 1.2, 0.32), 82.0, Color(0.36, 0.28, 0.18, 1.0), Vector3.ONE],
		["fence", Vector3(-70.0, 0, -52.8), Vector3(3.3, 1.2, 0.32), 80.0, Color(0.36, 0.28, 0.18, 1.0), Vector3.ONE],
		["fence", Vector3(-46.0, 0, 58.0), Vector3(3.3, 1.2, 0.32), 4.0, Color(0.36, 0.28, 0.18, 1.0), Vector3.ONE],
		["fence", Vector3(-42.4, 0, 58.2), Vector3(3.3, 1.2, 0.32), -2.0, Color(0.36, 0.28, 0.18, 1.0), Vector3.ONE],
		["stone_wall", Vector3(-66.0, 0, 14.0), Vector3(3.8, 1.15, 0.7), 84.0, Color(0.38, 0.37, 0.34, 1.0), Vector3.ONE],
		["stone_wall", Vector3(-64.0, 0, 17.0), Vector3(3.8, 1.15, 0.7), 80.0, Color(0.38, 0.37, 0.34, 1.0), Vector3.ONE],
		["stone_wall", Vector3(-8.0, 0, -118.0), Vector3(3.8, 1.15, 0.7), 70.0, Color(0.38, 0.37, 0.34, 1.0), Vector3.ONE],
		["hedgerow", Vector3(-84.0, 0, -20.0), Vector3(4.0, 1.65, 1.3), 8.0, Color(0.18, 0.24, 0.16, 1.0), Vector3.ONE],
		["hedgerow", Vector3(-60.0, 0, 72.0), Vector3(4.0, 1.65, 1.3), 34.0, Color(0.18, 0.24, 0.16, 1.0), Vector3.ONE],
		["hedgerow", Vector3(-26.0, 0, -106.0), Vector3(4.0, 1.65, 1.3), 62.0, Color(0.18, 0.24, 0.16, 1.0), Vector3.ONE],
		["hedgerow", Vector3(-70.0, 0, 68.0), Vector3(4.0, 1.65, 1.3), 14.0, Color(0.18, 0.24, 0.16, 1.0), Vector3.ONE],
		["rubble_pile", Vector3(-24.0, 0, -40.0), Vector3(2.4, 0.8, 1.6), 30.0, Color(0.38, 0.30, 0.23, 1.0), Vector3.ONE],
		["rubble_pile", Vector3(-40.0, 0, 6.0), Vector3(2.4, 0.8, 1.6), -14.0, Color(0.38, 0.30, 0.23, 1.0), Vector3.ONE],
		["dead_tree", Vector3(-18.0, 0, -14.0), Vector3(0.9, 3.5, 0.9), 80.0, Color(0.15, 0.14, 0.12, 1.0), Vector3.ONE],
		["dead_tree", Vector3(-56.0, 0, 92.0), Vector3(0.9, 3.5, 0.9), 24.0, Color(0.15, 0.14, 0.12, 1.0), Vector3.ONE],
		["pine_tree", Vector3(-92.0, 0, -48.0), Vector3(0.62, 4.0, 0.62), 18.0, Color(0.24, 0.29, 0.20, 1.0), Vector3(1.28, 1.3, 1.28)],
		["pine_tree", Vector3(-80.0, 0, 96.0), Vector3(0.62, 4.0, 0.62), 62.0, Color(0.24, 0.29, 0.20, 1.0), Vector3(1.28, 1.3, 1.28)],
		["pine_tree", Vector3(-30.0, 0, -132.0), Vector3(0.62, 4.0, 0.62), 40.0, Color(0.24, 0.29, 0.20, 1.0), Vector3(1.28, 1.3, 1.28)],
	]
	for item in items:
		_add_site_prop_rel(site, layout, str(item[0]), item[1], item[2], float(item[3]), item[4], true, item[5])
	var objectives: Array = site.get("objectives", [])
	if objectives.size() > 1:
		var park: Vector3 = objectives[1]
		_add_site_patch(park, Vector2(34.0, 28.0), -6.0, (palette["mud"] as Color).darkened(0.06), 0.019, "ground_mud", 0.74)
		var park_items := [
			["artillery", Vector3(8.0, 0, 5.0), Vector3(2.8, 1.7, 4.0), -28.0, Color(0.30, 0.30, 0.28, 1.0)],
			["artillery", Vector3(-8.0, 0, 7.0), Vector3(2.8, 1.7, 4.0), 24.0, Color(0.30, 0.30, 0.28, 1.0)],
			["artillery", Vector3(2.0, 0, -8.0), Vector3(2.8, 1.7, 4.0), 68.0, Color(0.30, 0.30, 0.28, 1.0)],
			["crate", Vector3(-8.0, 0, -6.0), Vector3(1.4, 1.15, 1.1), 16.0, Color(0.38, 0.34, 0.28, 1.0)],
			["crate", Vector3(-6.8, 0, -7.0), Vector3(1.1, 0.9, 0.9), -18.0, Color(0.36, 0.31, 0.23, 1.0)],
			["barrel", Vector3(8.0, 0, -6.0), Vector3(0.68, 1.0, 0.68), -12.0, Color(0.25, 0.28, 0.22, 1.0)],
			["barrel", Vector3(9.0, 0, -5.4), Vector3(0.68, 1.0, 0.68), 25.0, Color(0.25, 0.28, 0.22, 1.0)],
			["wrecked_truck", Vector3(0.0, 0, -12.0), Vector3(2.4, 2.1, 5.4), 32.0, Color(0.24, 0.21, 0.18, 1.0)],
			["sandbag", Vector3(-4.5, 0, 3.8), Vector3(2.4, 0.95, 0.9), 10.0, Color(0.37, 0.36, 0.29, 1.0)],
			["barbed_wire", Vector3(5.0, 0, -3.5), Vector3(3.8, 1.35, 0.7), 18.0, Color(0.30, 0.26, 0.20, 1.0)],
		]
		for item in park_items:
			_add_site_prop_anchor(site, layout, park, str(item[0]), item[1], item[2], float(item[3]), item[4], true)
		_add_lamp_post(Vector3(park.x - 6.0, 0.0, park.z + 4.0), Color(1.0, 0.76, 0.46, 1.0), 0.85, 8.5)
		_add_smoke_column(_grounded(park.x, 1.5, park.z - 12.0), 3, 0.55)
		_add_ground_fire(Vector3(park.x, 0.0, park.z - 12.0), 0.8)
	if objectives.size() > 2:
		var park2: Vector3 = objectives[2]
		_add_site_patch(park2, Vector2(26.0, 22.0), 8.0, (palette["dirt"] as Color).darkened(0.05), 0.019, "ground_dirt")
		var park2_items := [
			["hut", Vector3(7.0, 0, 5.0), Vector3(3.1, 3.2, 2.9), -30.0, Color(0.32, 0.30, 0.25, 1.0)],
			["sandbag", Vector3(-4.8, 0, 4.2), Vector3(2.4, 0.95, 0.9), 12.0, Color(0.37, 0.36, 0.29, 1.0)],
			["crate", Vector3(4.5, 0, -4.5), Vector3(1.3, 1.05, 1.0), 18.0, Color(0.38, 0.34, 0.28, 1.0)],
			["crate", Vector3(5.8, 0, -5.2), Vector3(1.0, 0.8, 0.86), -15.0, Color(0.36, 0.31, 0.23, 1.0)],
			["barrel", Vector3(-4.2, 0, -4.6), Vector3(0.68, 1.0, 0.68), 20.0, Color(0.25, 0.28, 0.22, 1.0)],
			["fence", Vector3(-8.0, 0, -5.0), Vector3(3.3, 1.2, 0.32), 82.0, Color(0.36, 0.28, 0.18, 1.0)],
			["telegraph_pole", Vector3(-6.0, 0, 7.5), Vector3(0.5, 7.2, 0.5), 18.0, Color(0.30, 0.24, 0.18, 1.0)],
		]
		for item in park2_items:
			_add_site_prop_anchor(site, layout, park2, str(item[0]), item[1], item[2], float(item[3]), item[4], true)
		_add_lamp_post(Vector3(park2.x - 5.0, 0.0, park2.z - 3.5), Color(1.0, 0.76, 0.46, 1.0), 0.9, 9.0)
	_add_bocage_ring(site, layout, center, sr, 0.82, 20, 53119, 3)
	_add_smoke_column(_grounded(center.x - 12.0, 5.8, center.z - 10.0), 4, 0.9)
	_add_smoke_column(_grounded(center.x - 20.0, 1.5, center.z - 2.0), 3, 0.55)
	_add_ground_fire(Vector3(center.x - 20.0, 0.0, center.z - 2.0), 0.85)
	_add_lamp_post(Vector3(center.x - 17.5, 0.0, center.z - 11.0), Color(1.0, 0.76, 0.46, 1.0), 1.05, 9.5)
	_add_lamp_post(Vector3(center.x + 19.5, 0.0, center.z + 6.0), Color(1.0, 0.76, 0.46, 1.0), 0.95, 9.0)


func _build_site_farmstead(site: Dictionary, palette: Dictionary, layout: Dictionary) -> void:
	var center: Vector3 = site.get("center", Vector3.ZERO)
	var sr := maxf(180.0, float(site.get("radius", 300.0)))
	var dirt: Color = palette["dirt"]
	_add_site_patch(center, Vector2(70.0, 56.0), 0.0, (dirt as Color).darkened(0.05), 0.018, "ground_dirt")
	_add_site_patch(center + Vector3(1.0, 0.0, 0.5), Vector2(36.0, 30.0), 10.0, (dirt as Color).lightened(0.05), 0.021, "ground_dirt")
	var items := [
		["barn", Vector3(-26.0, 0, -22.0), Vector3(7.2, 5.7, 5.6), 18.0, Color(0.34, 0.26, 0.18, 1.0), Vector3.ONE],
		["barn", Vector3(28.0, 0, -24.0), Vector3(7.0, 5.5, 5.4), -24.0, Color(0.34, 0.26, 0.18, 1.0), Vector3.ONE],
		["village_house", Vector3(24.0, 0, 26.0), Vector3(5.0, 4.7, 4.2), -14.0, Color(0.48, 0.44, 0.36, 1.0), Vector3(0.95, 0.94, 0.98)],
		["village_house", Vector3(-28.0, 0, 24.0), Vector3(5.0, 4.7, 4.2), 24.0, Color(0.48, 0.44, 0.36, 1.0), Vector3(0.95, 0.94, 0.98)],
		["hut", Vector3(-3.0, 0, 12.0), Vector3(3.0, 2.9, 2.8), 24.0, Color(0.32, 0.30, 0.25, 1.0), Vector3(1.05, 1.1, 1.05)],
		["hut", Vector3(46.0, 0, 8.0), Vector3(3.0, 2.9, 2.8), -12.0, Color(0.32, 0.30, 0.25, 1.0), Vector3(1.05, 1.1, 1.05)],
		["well", Vector3(4.5, 0, -3.5), Vector3(2.2, 2.7, 2.2), 15.0, Color(0.36, 0.35, 0.32, 1.0), Vector3.ONE],
		["well", Vector3(-12.0, 0, 34.0), Vector3(2.0, 2.5, 2.0), 0.0, Color(0.36, 0.35, 0.32, 1.0), Vector3.ONE],
		["haystack", Vector3(9.0, 0, -8.0), Vector3(2.5, 2.9, 2.5), 10.0, Color(0.44, 0.37, 0.24, 1.0), Vector3.ONE],
		["haystack", Vector3(-8.0, 0, 8.5), Vector3(2.4, 2.7, 2.4), -25.0, Color(0.44, 0.37, 0.24, 1.0), Vector3.ONE],
		["haystack", Vector3(42.0, 0, -16.0), Vector3(2.5, 2.9, 2.5), -16.0, Color(0.44, 0.37, 0.24, 1.0), Vector3.ONE],
		["haystack", Vector3(-46.0, 0, 12.0), Vector3(2.4, 2.7, 2.4), 32.0, Color(0.44, 0.37, 0.24, 1.0), Vector3.ONE],
		["haystack", Vector3(52.0, 0, 52.0), Vector3(2.4, 2.8, 2.4), 14.0, Color(0.44, 0.37, 0.24, 1.0), Vector3.ONE],
		["cart", Vector3(8.0, 0, 2.0), Vector3(2.0, 1.9, 3.0), -35.0, Color(0.32, 0.23, 0.15, 1.0), Vector3.ONE],
		["cart", Vector3(-34.0, 0, -8.0), Vector3(2.0, 1.9, 3.0), 28.0, Color(0.32, 0.23, 0.15, 1.0), Vector3.ONE],
		["cart", Vector3(36.0, 0, 42.0), Vector3(2.0, 1.9, 3.0), 64.0, Color(0.32, 0.23, 0.15, 1.0), Vector3.ONE],
		["telegraph_pole", Vector3(-4.0, 0, -14.0), Vector3(0.5, 7.2, 0.5), 8.0, Color(0.30, 0.24, 0.18, 1.0), Vector3(0.95, 0.92, 0.95)],
		["telegraph_pole", Vector3(42.0, 0, 34.0), Vector3(0.5, 7.2, 0.5), 20.0, Color(0.30, 0.24, 0.18, 1.0), Vector3(0.95, 0.92, 0.95)],
		["telegraph_pole", Vector3(-44.0, 0, -42.0), Vector3(0.5, 7.2, 0.5), -8.0, Color(0.30, 0.24, 0.18, 1.0), Vector3(0.95, 0.92, 0.95)],
		["fence", Vector3(-2.0, 0, 11.5), Vector3(3.3, 1.2, 0.32), 5.0, Color(0.36, 0.28, 0.18, 1.0), Vector3.ONE],
		["fence", Vector3(1.5, 0, 11.8), Vector3(3.3, 1.2, 0.32), -4.0, Color(0.36, 0.28, 0.18, 1.0), Vector3.ONE],
		["fence", Vector3(24.0, 0, -10.0), Vector3(3.3, 1.2, 0.32), 86.0, Color(0.36, 0.28, 0.18, 1.0), Vector3.ONE],
		["fence", Vector3(-28.0, 0, 6.0), Vector3(3.3, 1.2, 0.32), 80.0, Color(0.36, 0.28, 0.18, 1.0), Vector3.ONE],
		["fence", Vector3(-26.0, 0, 40.0), Vector3(3.3, 1.2, 0.32), 8.0, Color(0.36, 0.28, 0.18, 1.0), Vector3.ONE],
		["stone_wall", Vector3(-14.0, 0, 4.0), Vector3(3.8, 1.15, 0.7), 78.0, Color(0.38, 0.37, 0.34, 1.0), Vector3.ONE],
		["stone_wall", Vector3(-14.0, 0, 7.0), Vector3(3.8, 1.15, 0.7), 78.0, Color(0.38, 0.37, 0.34, 1.0), Vector3.ONE],
		["stone_wall", Vector3(32.0, 0, 4.0), Vector3(3.8, 1.15, 0.7), 88.0, Color(0.38, 0.37, 0.34, 1.0), Vector3.ONE],
		["stone_wall", Vector3(-36.0, 0, -34.0), Vector3(3.8, 1.15, 0.7), 22.0, Color(0.38, 0.37, 0.34, 1.0), Vector3.ONE],
		["stone_wall", Vector3(-10.0, 0, 46.0), Vector3(3.8, 1.15, 0.7), 12.0, Color(0.38, 0.37, 0.34, 1.0), Vector3.ONE],
		["hedgerow", Vector3(15.0, 0, -4.0), Vector3(4.0, 1.65, 1.3), 6.0, Color(0.18, 0.24, 0.16, 1.0), Vector3.ONE],
		["hedgerow", Vector3(-44.0, 0, 22.0), Vector3(4.0, 1.65, 1.3), 84.0, Color(0.18, 0.24, 0.16, 1.0), Vector3.ONE],
		["hedgerow", Vector3(58.0, 0, -20.0), Vector3(4.0, 1.65, 1.3), 46.0, Color(0.18, 0.24, 0.16, 1.0), Vector3.ONE],
		["hedgerow", Vector3(30.0, 0, 58.0), Vector3(4.0, 1.65, 1.3), 10.0, Color(0.18, 0.24, 0.16, 1.0), Vector3.ONE],
		["dead_tree", Vector3(-8.5, 0, 3.0), Vector3(0.9, 3.4, 0.9), 34.0, Color(0.15, 0.14, 0.12, 1.0), Vector3.ONE],
		["dead_tree", Vector3(-52.0, 0, -44.0), Vector3(0.9, 3.5, 0.9), 78.0, Color(0.15, 0.14, 0.12, 1.0), Vector3.ONE],
		["crate", Vector3(4.5, 0, 5.5), Vector3(1.1, 0.9, 0.9), 20.0, Color(0.38, 0.34, 0.28, 1.0), Vector3(0.92, 0.9, 0.96)],
		["crate", Vector3(-6.0, 0, -8.0), Vector3(1.2, 0.95, 0.95), -12.0, Color(0.38, 0.34, 0.28, 1.0), Vector3(1.0, 0.96, 1.0)],
		["barrel", Vector3(5.5, 0, 4.5), Vector3(0.66, 0.95, 0.66), -22.0, Color(0.25, 0.28, 0.22, 1.0), Vector3.ONE],
		["barrel", Vector3(20.0, 0, -14.0), Vector3(0.68, 1.0, 0.68), 18.0, Color(0.25, 0.28, 0.22, 1.0), Vector3.ONE],
		["barrel", Vector3(-18.0, 0, 10.0), Vector3(0.68, 1.0, 0.68), -30.0, Color(0.25, 0.28, 0.22, 1.0), Vector3.ONE],
		["ammo_box", Vector3(36.0, 0, 6.0), Vector3(0.8, 0.45, 0.55), 16.0, Color(0.30, 0.32, 0.23, 1.0), Vector3.ONE],
		["sandbag", Vector3(4.8, 0, 4.2), Vector3(2.4, 0.95, 0.9), 20.0, Color(0.37, 0.36, 0.29, 1.0), Vector3.ONE],
		["sandbag", Vector3(-34.0, 0, 30.0), Vector3(2.4, 0.95, 0.9), -14.0, Color(0.37, 0.36, 0.29, 1.0), Vector3.ONE],
		["wrecked_truck", Vector3(54.0, 0, 26.0), Vector3(2.4, 2.1, 5.4), 52.0, Color(0.24, 0.21, 0.18, 1.0), Vector3.ONE],
		["wrecked_truck", Vector3(-56.0, 0, -16.0), Vector3(2.4, 2.1, 5.4), -18.0, Color(0.24, 0.21, 0.18, 1.0), Vector3.ONE],
		["rubble_pile", Vector3(-8.0, 0, -1.0), Vector3(2.4, 0.8, 1.6), 20.0, Color(0.34, 0.30, 0.24, 1.0), Vector3.ONE],
		["rubble_pile", Vector3(34.0, 0, -40.0), Vector3(2.4, 0.8, 1.6), -12.0, Color(0.34, 0.30, 0.24, 1.0), Vector3.ONE],
		["barbed_wire", Vector3(-4.0, 0, -4.5), Vector3(3.8, 1.35, 0.7), 20.0, Color(0.30, 0.26, 0.20, 1.0), Vector3.ONE],
		["barbed_wire", Vector3(22.0, 0, 4.0), Vector3(3.8, 1.35, 0.7), 72.0, Color(0.30, 0.26, 0.20, 1.0), Vector3.ONE],
		["pine_tree", Vector3(-40.0, 0, -36.0), Vector3(0.62, 4.0, 0.62), 20.0, Color(0.24, 0.29, 0.20, 1.0), Vector3(1.38, 1.4, 1.38)],
		["pine_tree", Vector3(44.0, 0, -36.0), Vector3(0.62, 4.0, 0.62), 66.0, Color(0.24, 0.29, 0.20, 1.0), Vector3(1.38, 1.4, 1.38)],
		["pine_tree", Vector3(-50.0, 0, 44.0), Vector3(0.62, 4.0, 0.62), 112.0, Color(0.24, 0.29, 0.20, 1.0), Vector3(1.38, 1.4, 1.38)],
		["pine_tree", Vector3(62.0, 0, 40.0), Vector3(0.62, 4.0, 0.62), 34.0, Color(0.24, 0.29, 0.20, 1.0), Vector3(1.38, 1.4, 1.38)],
	]
	for item in items:
		_add_site_prop_rel(site, layout, str(item[0]), item[1], item[2], float(item[3]), item[4], true, item[5])
	var objectives: Array = site.get("objectives", [])
	if objectives.size() > 1:
		var woods: Vector3 = objectives[1]
		_add_site_patch(woods, Vector2(38.0, 30.0), 0.0, (palette["soil_dark"] as Color).darkened(0.12), 0.018, "ground_mud", 0.86)
		_add_orchard_rows(site, layout, woods + Vector3(-14.0, 0.0, 26.0), 4, 6, 7.0, 6.5, -26.0, 54123)
		_add_orchard_rows(site, layout, woods + Vector3(-28.0, 0.0, 48.0), 3, 5, 7.2, 6.6, 8.0, 54124)
		var wood_items := [
			["pine_tree", Vector3(-10.0, 0, 6.0), Vector3(0.62, 4.2, 0.62), 25.0, Color(0.24, 0.29, 0.20, 1.0)],
			["pine_tree", Vector3(-12.0, 0, -5.0), Vector3(0.60, 4.0, 0.60), 68.0, Color(0.24, 0.29, 0.20, 1.0)],
			["pine_tree", Vector3(-7.5, 0, 10.0), Vector3(0.58, 3.8, 0.58), 12.0, Color(0.24, 0.29, 0.20, 1.0)],
			["pine_tree", Vector3(10.5, 0, 7.5), Vector3(0.64, 4.3, 0.64), 42.0, Color(0.24, 0.29, 0.20, 1.0)],
			["pine_tree", Vector3(12.0, 0, -4.0), Vector3(0.58, 4.0, 0.58), 88.0, Color(0.24, 0.29, 0.20, 1.0)],
			["pine_tree", Vector3(8.0, 0, -10.5), Vector3(0.62, 4.1, 0.62), 15.0, Color(0.24, 0.29, 0.20, 1.0)],
			["dead_tree", Vector3(-6.0, 0, -8.5), Vector3(0.95, 3.5, 0.95), 110.0, Color(0.15, 0.14, 0.12, 1.0)],
			["bush", Vector3(-5.5, 0, 5.5), Vector3(1.7, 1.3, 1.6), 40.0, Color(0.18, 0.24, 0.16, 1.0)],
			["bush", Vector3(6.0, 0, 9.5), Vector3(1.8, 1.35, 1.7), 120.0, Color(0.18, 0.24, 0.16, 1.0)],
			["bush", Vector3(7.5, 0, -7.0), Vector3(1.6, 1.25, 1.5), 210.0, Color(0.18, 0.24, 0.16, 1.0)],
			["rubble_pile", Vector3(-8.0, 0, -1.0), Vector3(2.4, 0.8, 1.6), 20.0, Color(0.34, 0.30, 0.24, 1.0)],
			["sandbag", Vector3(4.8, 0, 4.2), Vector3(2.4, 0.95, 0.9), 20.0, Color(0.37, 0.36, 0.29, 1.0)],
			["barbed_wire", Vector3(-4.0, 0, -4.5), Vector3(3.8, 1.35, 0.7), 20.0, Color(0.30, 0.26, 0.20, 1.0)],
			["crate", Vector3(4.5, 0, -4.5), Vector3(1.1, 0.9, 0.9), -15.0, Color(0.38, 0.34, 0.28, 1.0)],
		]
		for item in wood_items:
			_add_site_prop_anchor(site, layout, woods, str(item[0]), item[1], item[2], float(item[3]), item[4], true)
	if objectives.size() > 2:
		var causeway: Vector3 = objectives[2]
		_add_site_patch(causeway, Vector2(26.0, 20.0), 26.0, (dirt as Color).darkened(0.04), 0.019, "ground_dirt")
		var causeway_dir := Vector2(causeway.x - center.x, causeway.z - center.z)
		if causeway_dir.length() < 1.0:
			causeway_dir = Vector2(1.0, 1.0)
		causeway_dir = causeway_dir.normalized()
		var side_vec := Vector2(-causeway_dir.y, causeway_dir.x)
		var zones := _layout_key_anchor_zones(layout, Vector3(center.x, 0.0, center.z), 10.0)
		zones.append([Vector3(center.x, 0.0, center.z), 4.0])
		for side in [-1.0, 1.0]:
			var wa := Vector2(center.x, center.z) + causeway_dir * 22.0 + side_vec * (float(side) * 6.8)
			var wb := Vector2(center.x, center.z) + causeway_dir * 96.0 + side_vec * (float(side) * 6.8)
			_add_wall_line(layout, zones, wa, wb, "stone_wall", Vector3(3.8, 1.15, 0.7), 3.8, Color(0.38, 0.37, 0.34, 1.0))
			var fc := Vector2(center.x, center.z) + causeway_dir * 98.0 + side_vec * (float(side) * 7.0)
			var fd := Vector2(center.x, center.z) + causeway_dir * 136.0 + side_vec * (float(side) * 7.0)
			_add_wall_line(layout, zones, fc, fd, "fence", Vector3(3.3, 1.2, 0.32), 3.3, Color(0.36, 0.28, 0.18, 1.0))
		_add_bocage_ring(site, layout, center, sr, 0.84, 24, 54131, 3)
		_add_bocage_ring(site, layout, center, sr, 0.62, 18, 54132, 2)
		_add_lamp_post(Vector3(center.x - 9.0, 0.0, center.z + 9.0), Color(1.0, 0.74, 0.44, 1.0), 1.05, 9.5)
		_add_lamp_post(Vector3(center.x + 2.0, 0.0, center.z - 13.0), Color(1.0, 0.74, 0.44, 1.0), 0.9, 8.5)
	_add_smoke_column(_grounded(center.x - 3.0, 1.0, center.z + 12.0), 4, 0.8)
	_add_ground_fire(Vector3(center.x - 3.0, 0.0, center.z + 12.0), 0.74)


func _add_fire_glow(parent: Node3D, pos: Vector3, size: float, color: Color, alpha: float = 0.5) -> MeshInstance3D:
	var quad := MeshInstance3D.new()
	quad.name = "FireGlow"
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size * 0.82)
	quad.mesh = qm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = _load_texture("smoke_puff")
	mat.albedo_color = Color(color.r, color.g, color.b, clampf(alpha, 0.05, 0.85))
	quad.material_override = mat
	quad.position = pos
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(quad)
	_animated_props.append({
		"node": quad,
		"kind": "fire_glow",
		"material": mat,
		"color": color,
		"base_alpha": mat.albedo_color.a,
		"phase": float(_animated_props.size()) * 1.37,
	})
	return quad


func _add_ground_fire(pos: Vector3, scale_v: float, color: Color = Color(1.0, 0.56, 0.25, 1.0)) -> void:
	var base_y := _terrain_height(pos.x, pos.z) + pos.y
	_add_fire_glow(self, Vector3(pos.x, base_y + 0.55 * scale_v, pos.z), 2.3 * scale_v, color, 0.62)
	_add_ember_particles(Vector3(pos.x, base_y + 0.2, pos.z), 0.8 * scale_v)
	var light := OmniLight3D.new()
	light.name = "GroundFireLight_%d" % _flicker_lights.size()
	light.light_color = color
	light.light_energy = 1.15 * scale_v
	light.omni_range = 8.5 * scale_v
	light.omni_attenuation = 1.8
	light.shadow_enabled = false
	light.light_volumetric_fog_energy = 1.6
	light.position = Vector3(pos.x, base_y + 0.85 * scale_v, pos.z)
	add_child(light)
	_flicker_lights.append({
		"light": light,
		"base_energy": 1.15 * scale_v,
		"phase": float(_flicker_lights.size()) * 1.71,
		"speed": 11.0 + float(_flicker_lights.size() % 3) * 1.3,
		"range": light.omni_range,
	})


func _add_distant_fire(pos: Vector3, scale_v: float) -> void:
	var ground_y := _outer_terrain_height(pos.x, pos.z)
	var p := Vector3(pos.x, ground_y + 2.0 + 1.1 * scale_v, pos.z)
	var color := Color(1.0, 0.50, 0.22, 1.0)
	_add_fire_glow(self, p, 8.0 * scale_v, color, 0.36)
	var light := OmniLight3D.new()
	light.name = "DistantFireLight_%d" % _flicker_lights.size()
	light.light_color = color
	light.light_energy = 1.15 * scale_v
	light.omni_range = 22.0 * scale_v
	light.omni_attenuation = 1.5
	light.shadow_enabled = false
	light.light_volumetric_fog_energy = 2.4
	light.position = p
	add_child(light)
	_flicker_lights.append({
		"light": light,
		"base_energy": 1.15 * scale_v,
		"phase": float(_flicker_lights.size()) * 1.31,
		"speed": 7.2 + float(_flicker_lights.size() % 3) * 0.8,
		"range": light.omni_range,
	})


func _add_searchlight(pos: Vector3, yaw_deg: float, tilt_deg: float) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = "SearchlightBeam_%d" % _animated_props.size()
	pivot.position = Vector3(pos.x, _outer_terrain_height(pos.x, pos.z) + 1.2, pos.z)
	pivot.rotation_degrees = Vector3(tilt_deg, yaw_deg, 0.0)
	add_child(pivot)
	var beam := MeshInstance3D.new()
	beam.name = "Beam"
	var cone := CylinderMesh.new()
	cone.top_radius = 0.32
	cone.bottom_radius = 6.5
	cone.height = 92.0
	cone.radial_segments = 12
	cone.rings = 1
	beam.mesh = cone
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(0.58, 0.66, 0.74, 0.050)
	mat.disable_receive_shadows = true
	beam.material_override = mat
	beam.position = Vector3(0.0, 46.0, 0.0)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(beam)
	_animated_props.append({
		"node": pivot,
		"kind": "searchlight",
		"base_rot": pivot.rotation_degrees,
		"phase": float(_animated_props.size()) * 0.83,
	})
	return pivot


func _build_bird_mesh() -> ArrayMesh:
	var verts := PackedVector3Array([
		Vector3(0.0, 0.0, -0.22), Vector3(-0.62, 0.14, 0.04), Vector3(-0.12, 0.0, 0.16),
		Vector3(0.0, 0.0, -0.22), Vector3(0.12, 0.0, 0.16), Vector3(0.62, 0.14, 0.04),
	])
	var normals := PackedVector3Array([
		Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP,
	])
	var indices := PackedInt32Array([0, 1, 2, 3, 4, 5])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _build_bird_flock() -> void:
	var flock := Node3D.new()
	flock.name = "BirdsFlock"
	var center := Vector3(0.0, 52.0, -40.0)
	flock.position = center
	add_child(flock)
	var bird_mesh := _build_bird_mesh()
	var bird_mat := StandardMaterial3D.new()
	bird_mat.albedo_color = Color(0.10, 0.10, 0.11, 1.0)
	bird_mat.roughness = 1.0
	bird_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rng := RandomNumberGenerator.new()
	rng.seed = 64021
	var children: Array[MeshInstance3D] = []
	for i in range(9):
		var bird := MeshInstance3D.new()
		bird.name = "Bird_%d" % i
		bird.mesh = bird_mesh
		bird.material_override = bird_mat
		bird.position = Vector3(rng.randf_range(-16.0, 16.0), rng.randf_range(-3.0, 3.0), rng.randf_range(-12.0, 12.0))
		bird.rotation_degrees = Vector3(rng.randf_range(-8.0, 8.0), rng.randf_range(0.0, 360.0), rng.randf_range(-12.0, 12.0))
		bird.scale = Vector3.ONE * rng.randf_range(1.0, 1.6)
		bird.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flock.add_child(bird)
		children.append(bird)
	_animated_props.append({
		"node": flock,
		"kind": "birds",
		"base_pos": center,
		"phase": 0.4,
		"children": children,
	})


func _add_haze_banks(palette: Dictionary) -> void:
	var root := Node3D.new()
	root.name = "HorizonHaze"
	add_child(root)
	var fog_col: Color = (palette["fog_color"] as Color).lightened(0.08)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = _load_texture("smoke_puff")
	mat.albedo_color = Color(fog_col.r, fog_col.g, fog_col.b, 0.15)
	mat.disable_receive_shadows = true
	var quad := QuadMesh.new()
	var outer := maxf(_map_outer_extent, _map_half_extent + 32.0)
	quad.size = Vector2(outer * 0.78, outer * 0.085)
	for i in range(7):
		var ang := TAU * float(i) / 7.0 + 0.35
		var dist := outer * 0.93 + float(i % 3) * outer * 0.025
		var bank := MeshInstance3D.new()
		bank.name = "HazeBank_%d" % i
		bank.mesh = quad
		bank.material_override = mat
		bank.position = Vector3(cos(ang) * dist, 18.0 + float(i % 2) * 8.0, sin(ang) * dist)
		bank.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(bank)


func _add_distant_patrol() -> void:
	var mesh := _prepared_model_mesh("soldier_ally")
	if mesh == null:
		return
	var root := Node3D.new()
	root.name = "DistantPatrol"
	add_child(root)
	var outer := _map_outer_extent
	var ridge_z := -outer * 0.90
	var defs := [
		[Vector3(-outer * 0.28, 0.0, ridge_z), 190.0],
		[Vector3(-outer * 0.255, 0.0, ridge_z + 5.0), 176.0],
		[Vector3(-outer * 0.305, 0.0, ridge_z - 4.0), 200.0],
		[Vector3(outer * 0.22, 0.0, ridge_z - 2.0), 168.0],
		[Vector3(outer * 0.25, 0.0, ridge_z + 6.0), 184.0],
	]
	for i in range(defs.size()):
		var d: Array = defs[i]
		var p: Vector3 = d[0]
		var fig := MeshInstance3D.new()
		fig.name = "PatrolSilhouette_%d" % i
		fig.mesh = mesh
		fig.position = Vector3(p.x, _outer_terrain_height(p.x, p.z) - 0.04, p.z)
		fig.rotation_degrees = Vector3(0.0, float(d[1]), 0.0)
		fig.scale = Vector3.ONE * 2.4
		fig.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(fig)


func _build_living_world(palette: Dictionary, layout: Dictionary = {}) -> void:
	var resolved := _layout_or_resolve(layout)
	_build_bird_flock()
	_add_haze_banks(palette)
	var outer := float(resolved.get("outer_terrain_extent", _map_outer_extent))
	_add_searchlight(Vector3(-outer * 0.86, 0.0, -outer * 0.44), 20.0, -14.0)
	_add_searchlight(Vector3(outer * 0.82, 0.0, -outer * 0.58), -32.0, -10.0)
	_add_searchlight(Vector3(outer * 0.18, 0.0, outer * 0.88), 16.0, -12.0)
	_add_distant_fire(Vector3(-outer * 0.78, 0.0, -outer * 0.52), 3.2)
	_add_distant_fire(Vector3(outer * 0.74, 0.0, -outer * 0.62), 3.6)
	_add_distant_fire(Vector3(-outer * 0.58, 0.0, outer * 0.68), 2.9)
	_add_distant_patrol()


func _build_tree_lines(layout: Dictionary = {}) -> void:
	var resolved := _layout_or_resolve(layout)
	var half := float(resolved.get("half_extent", _map_half_extent))
	var tree_mesh := _prepared_model_mesh("pine_tree")
	if tree_mesh == null:
		var fallback := CylinderMesh.new()
		fallback.top_radius = 0.08
		fallback.bottom_radius = 1.1
		fallback.height = 4.3
		fallback.radial_segments = 8
		fallback.rings = 2
		var fmat := StandardMaterial3D.new()
		fmat.albedo_color = Color(0.15, 0.24, 0.14, 1.0)
		fmat.roughness = 0.95
		fallback.material = fmat
		tree_mesh = fallback
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261226
	var transforms: Array[Transform3D] = []
	for layer in range(3):
		var dist := half + 10.0 + float(layer) * 10.0
		var count := 150 + layer * 14
		for i in range(count):
			if transforms.size() >= MAX_TREELINE_INSTANCES:
				break
			var t := (float(i) + rng.randf_range(-0.28, 0.28)) / float(count)
			var perimeter := t * 4.0
			var px := 0.0
			var pz := 0.0
			if perimeter < 1.0:
				px = lerpf(-dist, dist, perimeter)
				pz = -dist
			elif perimeter < 2.0:
				px = dist
				pz = lerpf(-dist, dist, perimeter - 1.0)
			elif perimeter < 3.0:
				px = lerpf(dist, -dist, perimeter - 2.0)
				pz = dist
			else:
				px = -dist
				pz = lerpf(dist, -dist, perimeter - 3.0)
			px += rng.randf_range(-1.8, 1.8)
			pz += rng.randf_range(-1.8, 1.8)
			var sc := rng.randf_range(2.2, 3.2)
			var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc * rng.randf_range(0.9, 1.2), sc))
			transforms.append(Transform3D(basis, Vector3(px, _outer_terrain_height(px, pz) - 0.06, pz)))
	for i in range(28):
		if transforms.size() >= MAX_TREELINE_INSTANCES:
			break
		var px2 := -half + 24.0 + float(i) * (half * 2.0 - 48.0) / 27.0 + rng.randf_range(-4.0, 4.0)
		var pz2 := -half - 20.0 + rng.randf_range(-4.0, 3.0)
		var sc2 := rng.randf_range(2.3, 3.3)
		var b2 := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc2, sc2 * rng.randf_range(0.92, 1.15), sc2))
		transforms.append(Transform3D(b2, Vector3(px2, _outer_terrain_height(px2, pz2) - 0.06, pz2)))
	_spawn_multimesh(tree_mesh, transforms, "PerimeterTreeline", false)


func _point_blocked_by_zones(p: Vector3, zones: Array) -> bool:
	for zone in zones:
		var zpos: Vector3 = zone[0]
		var dx := p.x - zpos.x
		var dz := p.z - zpos.z
		var radius := float(zone[1])
		if dx * dx + dz * dz < radius * radius:
			return true
	return false


func _field_local_to_world(center: Vector3, yaw: float, lx: float, lz: float) -> Vector3:
	var cos_y := cos(yaw)
	var sin_y := sin(yaw)
	return Vector3(center.x + lx * cos_y - lz * sin_y, 0.0, center.z + lx * sin_y + lz * cos_y)


func _field_scatter_avoid_zones(layout: Dictionary = {}) -> Array:
	var resolved := _layout_or_resolve(layout)
	var avoid: Array = _base_avoid_zones(resolved)
	avoid.append_array(_water_avoid_zones(resolved))
	avoid.append_array(LivelinessRules.landmark_footprint_zones(resolved))
	return avoid


func _build_crop_transforms(avoid: Array, layout: Dictionary = {}) -> Array[Transform3D]:
	var resolved := _layout_or_resolve(layout)
	var crop_transforms: Array[Transform3D] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 90211
	var fields: Array = resolved.get("fields", [])
	if fields.is_empty():
		return crop_transforms
	var per_field := maxi(8, int(MAX_CROP_INSTANCES / fields.size()))
	for fi in range(fields.size()):
		if crop_transforms.size() >= MAX_CROP_INSTANCES:
			break
		var field: Dictionary = fields[fi]
		var center: Vector3 = field.get("center", Vector3.ZERO)
		var size_v: Vector2 = field.get("size", Vector2(20.0, 20.0))
		var yaw := deg_to_rad(float(field.get("yaw", 0.0)))
		var aspect := size_v.x / maxf(0.1, size_v.y)
		var cols := maxi(1, int(round(sqrt(float(per_field) * aspect))))
		var rows := maxi(1, int(ceil(float(per_field) / float(cols))))
		var cell_w := size_v.x / float(cols)
		var cell_d := size_v.y / float(rows)
		for r in range(rows):
			if crop_transforms.size() >= MAX_CROP_INSTANCES:
				break
			for c in range(cols):
				if crop_transforms.size() >= MAX_CROP_INSTANCES:
					break
				var lx := -size_v.x * 0.5 + (float(c) + 0.5) * cell_w + rng.randf_range(-0.3, 0.3) * cell_w
				var lz := -size_v.y * 0.5 + (float(r) + 0.5) * cell_d + rng.randf_range(-0.3, 0.3) * cell_d
				var wp := _field_local_to_world(center, yaw, lx, lz)
				if _road_clearance(wp, resolved) < 1.4:
					continue
				if _point_blocked_by_zones(wp, avoid):
					continue
				var sc := rng.randf_range(1.3, 2.1)
				var basis := Basis(Vector3.UP, yaw + rng.randf_range(-0.22, 0.22)).scaled(Vector3(sc * 0.62, sc * rng.randf_range(1.7, 2.3), sc * 0.62))
				crop_transforms.append(Transform3D(basis, Vector3(wp.x, _terrain_height(wp.x, wp.z) - 0.01, wp.z)))
	return crop_transforms


func _build_field_boundary_transforms(avoid: Array, layout: Dictionary = {}) -> Array[Transform3D]:
	var resolved := _layout_or_resolve(layout)
	var boundary_transforms: Array[Transform3D] = []
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 91137
	for fi in range(resolved.get("fields", []).size()):
		if boundary_transforms.size() >= MAX_BOUNDARY_INSTANCES:
			break
		var field2: Dictionary = resolved["fields"][fi]
		var center2: Vector3 = field2.get("center", Vector3.ZERO)
		var size2: Vector2 = field2.get("size", Vector2(20.0, 20.0))
		var yaw2 := deg_to_rad(float(field2.get("yaw", 0.0)))
		var edge_count := maxi(1, int(size2.x / 14.0))
		for side in [-1.0, 1.0]:
			for e in range(edge_count):
				if boundary_transforms.size() >= MAX_BOUNDARY_INSTANCES:
					break
				var lx2 := -size2.x * 0.5 + (float(e) + 0.5) * (size2.x / float(edge_count))
				var lz2: float = float(side) * size2.y * 0.49
				var wp2 := _field_local_to_world(center2, yaw2, lx2, lz2)
				if _road_clearance(wp2, resolved) < 2.2:
					continue
				if _point_blocked_by_zones(wp2, avoid):
					continue
				var sc2 := rng2.randf_range(1.25, 1.8)
				var b2 := Basis(Vector3.UP, yaw2 + (0.0 if side < 0.0 else PI) + rng2.randf_range(-0.07, 0.07)).scaled(Vector3(sc2, sc2 * rng2.randf_range(0.9, 1.15), sc2))
				boundary_transforms.append(Transform3D(b2, Vector3(wp2.x, _terrain_height(wp2.x, wp2.z) - 0.04, wp2.z)))
	return boundary_transforms


func _build_distant_forest_transforms(layout: Dictionary = {}) -> Array[Transform3D]:
	var resolved := _layout_or_resolve(layout)
	var half := float(resolved.get("half_extent", _map_half_extent))
	var outer := float(resolved.get("outer_terrain_extent", _map_outer_extent))
	var distant_transforms: Array[Transform3D] = []
	var rng3 := RandomNumberGenerator.new()
	rng3.seed = 92251
	var forest_count := MAX_DISTANT_TREES
	for i in range(forest_count):
		var ang := TAU * (float(i) + rng3.randf_range(-0.3, 0.3)) / float(forest_count)
		var norm := maxf(0.001, maxf(absf(cos(ang)), absf(sin(ang))))
		var rad := rng3.randf_range(half + 58.0, maxf(half + 64.0, outer - 18.0))
		var px := cos(ang) / norm * rad
		var pz := sin(ang) / norm * rad
		var sc3 := rng3.randf_range(3.0, 4.4)
		var b3 := Basis(Vector3.UP, rng3.randf_range(0.0, TAU)).scaled(Vector3(sc3, sc3 * rng3.randf_range(1.1, 1.5), sc3))
		distant_transforms.append(Transform3D(b3, Vector3(px, _outer_terrain_height(px, pz) - 0.12, pz)))
	return distant_transforms


func _build_field_boundaries_and_crops(palette: Dictionary, layout: Dictionary = {}) -> void:
	var resolved := _layout_or_resolve(layout)
	var avoid: Array = _field_scatter_avoid_zones(resolved)
	var crop_mesh := _prepared_model_mesh("grass_tuft")
	if crop_mesh != null:
		var crop_transforms := _build_crop_transforms(avoid, resolved)
		if not crop_transforms.is_empty():
			_spawn_multimesh(crop_mesh, crop_transforms, "CropRows", false)
	var hedge_mesh := _prepared_scatter_proxy("hedgerow", "hedge")
	if hedge_mesh != null:
		var boundary_transforms := _build_field_boundary_transforms(avoid, resolved)
		if not boundary_transforms.is_empty():
			_spawn_multimesh(hedge_mesh, boundary_transforms, "FieldBoundaries", false)
	var distant_mesh := _prepared_model_mesh("pine_tree")
	if distant_mesh != null:
		var distant_transforms := _build_distant_forest_transforms(resolved)
		if not distant_transforms.is_empty():
			_spawn_multimesh(distant_mesh, distant_transforms, "DistantForest", false)


func _base_avoid_zones(layout: Dictionary = {}) -> Array:
	var resolved := _layout_or_resolve(layout)
	var zones: Array = []
	var hub: Vector3 = (resolved.get("crossroads", {}) as Dictionary).get("center", Vector3.ZERO)
	if resolved.has("crossroads"):
		zones.append([Vector3(hub.x, 0.0, hub.z), 30.0])
	for raw_hamlet in resolved.get("hamlets", []):
		if typeof(raw_hamlet) != TYPE_DICTIONARY:
			continue
		var hamlet_center: Vector3 = (raw_hamlet as Dictionary).get("center", Vector3.ZERO)
		zones.append([Vector3(hamlet_center.x, 0.0, hamlet_center.z), 14.0])
	zones.append_array(_rail_corridor_zones(resolved))
	for raw_site in resolved.get("sites", []):
		var site: Dictionary = raw_site
		var center: Vector3 = site.get("center", Vector3.ZERO)
		zones.append([Vector3(center.x, 0.0, center.z), 22.0])
		var staging: Vector3 = site.get("staging_center", center)
		zones.append([Vector3(staging.x, 0.0, staging.z), 13.0])
		for raw_pos in site.get("insertion", []):
			var p: Vector3 = raw_pos
			zones.append([Vector3(p.x, 0.0, p.z), 3.4])
		for raw_pos in site.get("objectives", []):
			var p2: Vector3 = raw_pos
			zones.append([Vector3(p2.x, 0.0, p2.z), 4.2])
		var ext: Vector3 = site.get("extraction", Vector3.ZERO)
		zones.append([Vector3(ext.x, 0.0, ext.z), 4.0])
		for raw_pos in site.get("enemy_spawns", []):
			var p3: Vector3 = raw_pos
			zones.append([Vector3(p3.x, 0.0, p3.z), 1.8])
		for raw_pos in site.get("reinforcement_spawns", []):
			var p4: Vector3 = raw_pos
			zones.append([Vector3(p4.x, 0.0, p4.z), 1.8])
	for raw_garrison in resolved.get("garrison_positions", []):
		var gp: Vector3 = raw_garrison
		zones.append([Vector3(gp.x, 0.0, gp.z), 4.0])
	for raw_zone in _mission_avoid_zones(6.0, 4.5, 2.5, resolved):
		zones.append(raw_zone)
	return zones


func _rail_corridor_zones(layout: Dictionary) -> Array:
	var zones: Array = []
	for raw_site in layout.get("sites", []):
		if typeof(raw_site) != TYPE_DICTIONARY:
			continue
		var site: Dictionary = raw_site
		if str(site.get("profile", "")) != "depot":
			continue
		var center: Vector3 = site.get("center", Vector3.ZERO)
		for step in range(11):
			var z := center.z - 150.0 + float(step) * 30.0
			zones.append([Vector3(center.x + 42.0, 0.0, z), 44.0])
		break
	return zones


func _point_segment_distance_2d(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var denom := ab.length_squared()
	if denom <= 0.0001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / denom, 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _road_clearance(p: Vector3, layout: Dictionary = {}) -> float:
	var resolved := _layout_or_resolve(layout)
	var point2d := Vector2(p.x, p.z)
	var best := 1000000000.0
	for raw_road in resolved.get("roads", []):
		var road: Dictionary = raw_road
		var a: Vector3 = road.get("a", Vector3.ZERO)
		var b: Vector3 = road.get("b", Vector3.ZERO)
		var width := float(road.get("width", 4.0))
		var half_w := width * 0.5
		var dx_box := 0.0
		if p.x < minf(a.x, b.x):
			dx_box = minf(a.x, b.x) - p.x
		elif p.x > maxf(a.x, b.x):
			dx_box = p.x - maxf(a.x, b.x)
		var dz_box := 0.0
		if p.z < minf(a.z, b.z):
			dz_box = minf(a.z, b.z) - p.z
		elif p.z > maxf(a.z, b.z):
			dz_box = p.z - maxf(a.z, b.z)
		var limit := best + half_w
		if dx_box * dx_box + dz_box * dz_box > limit * limit:
			continue
		var edge := _point_segment_distance_2d(point2d, Vector2(a.x, a.z), Vector2(b.x, b.z)) - half_w
		if edge < best:
			best = edge
	return best


func _scatter_positions(seed_value: int, count: int, extent: float, road_clearance: float, extra_avoid: Array, layout: Dictionary = {}, focus_center: Vector3 = Vector3.ZERO) -> Array[Vector3]:
	var resolved := _layout_or_resolve(layout)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var result: Array[Vector3] = []
	var cell := 32.0
	var grid: Dictionary = {}
	for zone in extra_avoid:
		if typeof(zone) != TYPE_ARRAY or (zone as Array).size() < 2:
			continue
		var zpos: Vector3 = zone[0]
		var zr := float(zone[1])
		var cx0 := int(floor((zpos.x - zr) / cell))
		var cx1 := int(floor((zpos.x + zr) / cell))
		var cz0 := int(floor((zpos.z - zr) / cell))
		var cz1 := int(floor((zpos.z + zr) / cell))
		for cx in range(cx0, cx1 + 1):
			for cz in range(cz0, cz1 + 1):
				var key := Vector2i(cx, cz)
				if not grid.has(key):
					grid[key] = []
				(grid[key] as Array).append(zone)
	var attempts := 0
	while result.size() < count and attempts < count * 10:
		attempts += 1
		var x := focus_center.x + rng.randf_range(-extent, extent)
		var z := focus_center.z + rng.randf_range(-extent, extent)
		var p := Vector3(x, 0.0, z)
		if _road_clearance(p, resolved) < road_clearance:
			continue
		var cell_list: Variant = grid.get(Vector2i(int(floor(x / cell)), int(floor(z / cell))), null)
		var blocked := false
		if cell_list != null:
			for zone in cell_list:
				var zpos2: Vector3 = zone[0]
				var dx := x - zpos2.x
				var dz := z - zpos2.z
				var radius := float(zone[1])
				if dx * dx + dz * dz < radius * radius:
					blocked = true
					break
		if blocked:
			continue
		result.append(p)
	return result


func _build_ground_scatter(palette: Dictionary, layout: Dictionary = {}) -> void:
	var resolved := _layout_or_resolve(layout)
	var avoid: Array = _base_avoid_zones(resolved)
	avoid.append_array(_water_avoid_zones(resolved))
	avoid.append_array(LivelinessRules.landmark_footprint_zones(resolved))
	var active_center: Vector3 = resolved.get("site_center", Vector3.ZERO)
	var half := float(resolved.get("half_extent", _map_half_extent))
	var local_extent := minf(280.0, maxf(170.0, float(resolved.get("site_radius", 180.0)) * 0.65))
	local_extent = minf(local_extent, half - 8.0)
	var global_extent := half - 8.0
	var grass_local := int(MAX_GRASS_INSTANCES * 0.6)
	var grass_positions := _scatter_positions(71031, grass_local, local_extent, 0.35, avoid, resolved, active_center)
	grass_positions.append_array(_scatter_positions(71137, MAX_GRASS_INSTANCES - grass_local, global_extent, 0.35, avoid, resolved))
	var grass_mesh := _prepared_model_mesh("grass_tuft")
	if grass_mesh != null:
		var rng := RandomNumberGenerator.new()
		rng.seed = 72017
		var transforms: Array[Transform3D] = []
		for p in grass_positions:
			var sc := rng.randf_range(0.9, 1.9)
			var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc * rng.randf_range(0.85, 1.25), sc))
			transforms.append(Transform3D(basis, Vector3(p.x, _terrain_height(p.x, p.z) - 0.02, p.z)))
		_spawn_multimesh(grass_mesh, transforms, "GrassScatter", false)
	var rock_local := int(MAX_ROCK_INSTANCES * 0.6)
	var rock_positions := _scatter_positions(73091, rock_local, local_extent, 0.9, avoid, resolved, active_center)
	rock_positions.append_array(_scatter_positions(73187, MAX_ROCK_INSTANCES - rock_local, global_extent, 0.9, avoid, resolved))
	var rock_mesh := _prepared_model_mesh("rock_cluster")
	if rock_mesh != null:
		var rng2 := RandomNumberGenerator.new()
		rng2.seed = 74029
		var transforms2: Array[Transform3D] = []
		for p in rock_positions:
			var sc2 := rng2.randf_range(0.18, 0.42)
			var basis2 := Basis(Vector3.UP, rng2.randf_range(0.0, TAU)).scaled(Vector3(sc2, sc2 * rng2.randf_range(0.7, 1.05), sc2))
			transforms2.append(Transform3D(basis2, Vector3(p.x, _terrain_height(p.x, p.z) - 0.02, p.z)))
		_spawn_multimesh(rock_mesh, transforms2, "RockScatter", false)
	var bush_local := int(MAX_BUSH_INSTANCES * 0.6)
	var bush_positions := _scatter_positions(75013, bush_local, local_extent, 1.6, avoid, resolved, active_center)
	bush_positions.append_array(_scatter_positions(75137, MAX_BUSH_INSTANCES - bush_local, global_extent, 1.6, avoid, resolved))
	var bush_mesh := _prepared_model_mesh("bush")
	if bush_mesh != null:
		var rng3 := RandomNumberGenerator.new()
		rng3.seed = 76037
		var transforms3: Array[Transform3D] = []
		for p in bush_positions:
			var sc3 := rng3.randf_range(0.9, 1.75)
			var basis3 := Basis(Vector3.UP, rng3.randf_range(0.0, TAU)).scaled(Vector3(sc3, sc3 * rng3.randf_range(0.85, 1.2), sc3))
			transforms3.append(Transform3D(basis3, Vector3(p.x, _terrain_height(p.x, p.z) - 0.04, p.z)))
		_spawn_multimesh(bush_mesh, transforms3, "BushScatter", false)


func _build_atmosphere_particles(_palette: Dictionary) -> void:
	var weather := _current_weather()
	var wind: Vector3 = weather.get("wind", Vector3(0.3, 0.03, 0.15))
	var dust_color: Color = weather.get("dust_color", Color(0.84, 0.81, 0.73, 1.0))
	var rain_amount := int(weather.get("rain_amount", 0))
	var fog_color: Color = weather.get("fog_color", Color(0.56, 0.57, 0.54, 1.0))
	# Slow drifting dust and ash motes fill the air across the battlefield.
	var dust := CPUParticles3D.new()
	dust.name = "DustMotes"
	dust.amount = 70 if rain_amount > 0 else 110
	dust.lifetime = 18.0
	dust.preprocess = 18.0
	dust.local_coords = false
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(72.0, 6.0, 72.0)
	dust.direction = Vector3(wind.x, 0.03, wind.z)
	dust.spread = 180.0
	dust.gravity = Vector3(wind.x * 0.04, -0.008, wind.z * 0.04)
	dust.initial_velocity_min = 0.04
	dust.initial_velocity_max = 0.22
	dust.scale_amount_min = 0.04
	dust.scale_amount_max = 0.11
	dust.color = Color(1.0, 1.0, 1.0, 1.0)
	dust.color_ramp = _make_smoke_gradient(
		Color(dust_color.r, dust_color.g, dust_color.b, 0.26),
		Color(dust_color.r * 0.95, dust_color.g * 0.95, dust_color.b * 0.95, 0.18),
		Color(dust_color.r * 0.9, dust_color.g * 0.9, dust_color.b * 0.9, 0.0)
	)
	dust.mesh = _particle_quad_mesh(1.0)
	dust.position = Vector3(0.0, 5.0, 0.0)
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dust)
	_weather_dust = dust

	# Low drifting ground mist sheets sit under the smoke columns and fog banks.
	_weather_mist = CPUParticles3D.new()
	_weather_mist.name = "GroundMist"
	_weather_mist.amount = 18
	_weather_mist.lifetime = 22.0
	_weather_mist.preprocess = 12.0
	_weather_mist.local_coords = false
	_weather_mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_weather_mist.emission_box_extents = Vector3(46.0, 0.4, 46.0)
	_weather_mist.direction = Vector3(wind.x, 0.06, wind.z)
	_weather_mist.spread = 60.0
	_weather_mist.gravity = Vector3(wind.x * 0.02, 0.004, wind.z * 0.02)
	_weather_mist.initial_velocity_min = 0.12
	_weather_mist.initial_velocity_max = 0.42
	_weather_mist.scale_amount_min = 3.2
	_weather_mist.scale_amount_max = 6.4
	_weather_mist.color = Color(1.0, 1.0, 1.0, 1.0)
	_weather_mist.color_ramp = _make_smoke_gradient(
		Color(fog_color.r, fog_color.g, fog_color.b, 0.10),
		Color(fog_color.r, fog_color.g, fog_color.b, 0.16),
		Color(fog_color.r, fog_color.g, fog_color.b, 0.0)
	)
	_weather_mist.mesh = _particle_quad_mesh(1.0)
	_weather_mist.position = Vector3(0.0, 0.8, 0.0)
	_weather_mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_weather_mist)

	# Rain curtains follow the camera so the wet-weather preset reads around the
	# player without simulating the whole 120m map.
	_weather_rain = null
	if rain_amount > 0:
		var rain := CPUParticles3D.new()
		rain.name = "WeatherRain"
		rain.amount = clampi(rain_amount, 60, 480)
		rain.lifetime = 0.7
		rain.preprocess = 0.7
		rain.local_coords = false
		rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		rain.emission_box_extents = Vector3(13.0, 7.0, 13.0)
		rain.direction = Vector3(wind.x * 0.28, -1.0, wind.z * 0.28)
		rain.spread = 2.5
		rain.gravity = Vector3(wind.x * 2.0, -18.0, wind.z * 2.0)
		rain.initial_velocity_min = 14.0
		rain.initial_velocity_max = 19.0
		rain.scale_amount_min = 0.75
		rain.scale_amount_max = 1.35
		rain.color = Color(1.0, 1.0, 1.0, 1.0)
		rain.color_ramp = _make_smoke_gradient(
			Color(0.72, 0.78, 0.84, 0.30),
			Color(0.70, 0.76, 0.82, 0.22),
			Color(0.68, 0.74, 0.80, 0.0)
		)
		rain.mesh = _streak_quad_mesh(Vector2(0.022, 0.55), Color(1.0, 1.0, 1.0, 1.0))
		rain.position = Vector3(0.0, 6.0, 0.0)
		rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(rain)
		_weather_rain = rain

	# Wind-blown leaves/ash flakes tumble through the lane and follow the player.
	var leaves := CPUParticles3D.new()
	leaves.name = "WindLeaves"
	leaves.amount = 26 if rain_amount > 0 else 38
	leaves.lifetime = 8.5
	leaves.preprocess = 6.0
	leaves.local_coords = false
	leaves.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	leaves.emission_box_extents = Vector3(20.0, 3.2, 20.0)
	leaves.direction = Vector3(wind.x, 0.06, wind.z)
	leaves.spread = 70.0
	leaves.gravity = Vector3(wind.x * 0.55, -0.85, wind.z * 0.55)
	leaves.initial_velocity_min = 0.75
	leaves.initial_velocity_max = 2.2
	leaves.angular_velocity_min = -220.0
	leaves.angular_velocity_max = 220.0
	leaves.angle_min = -180.0
	leaves.angle_max = 180.0
	leaves.scale_amount_min = 0.75
	leaves.scale_amount_max = 1.35
	leaves.color = Color(1.0, 1.0, 1.0, 1.0)
	leaves.color_ramp = _make_smoke_gradient(
		Color(0.34, 0.27, 0.16, 0.78),
		Color(0.40, 0.33, 0.21, 0.62),
		Color(0.30, 0.26, 0.20, 0.0)
	)
	leaves.mesh = _particle_quad_mesh(0.15)
	leaves.position = Vector3(0.0, 2.8, 0.0)
	leaves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(leaves)
	_weather_leaves = leaves


func _spawn_multimesh(mesh: Mesh, transforms: Array[Transform3D], node_name: String, cast_shadow: bool = true, _visibility_end: float = 0.0) -> MultiMeshInstance3D:
	if mesh == null or transforms.is_empty():
		return null
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for i in range(transforms.size()):
		multimesh.set_instance_transform(i, transforms[i])
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multimesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance


func _environment_scatter_model_key(category: String) -> String:
	match category:
		"shrub":
			return "shrub"
		"ground_cover":
			return "moss"
		_:
			return category


const ENV_SCATTER_PROFILES := {
	"tree": {"village": 24, "strongpoint": 14, "depot": 12, "farmstead": 42, "global": 205, "node": "EnvTrees", "extent": 185.0, "road_clear": 2.6, "model": "fir_sapling", "shadow": true, "visibility": ENV_TREE_VISIBILITY, "scale_min": 0.72, "scale_max": 1.12, "height_jitter": 0.10, "sink": 0.06},
	"fern": {"village": 40, "strongpoint": 16, "depot": 18, "farmstead": 100, "global": 156, "node": "EnvFerns", "extent": 170.0, "road_clear": 0.8, "model": "fern_02", "shadow": false, "visibility": ENV_SCATTER_VISIBILITY, "scale_min": 0.72, "scale_max": 1.25, "height_jitter": 0.12, "sink": 0.02},
	"nettle": {"village": 32, "strongpoint": 14, "depot": 16, "farmstead": 64, "global": 100, "node": "EnvNettles", "extent": 165.0, "road_clear": 0.7, "model": "nettle_plant", "shadow": false, "visibility": ENV_SCATTER_VISIBILITY, "scale_min": 0.70, "scale_max": 1.15, "height_jitter": 0.15, "sink": 0.02},
	"grass_clump": {"village": 95, "strongpoint": 55, "depot": 42, "farmstead": 120, "global": 340, "node": "EnvGrassClumps", "extent": 185.0, "road_clear": 0.45, "model": "grass_bermuda_01", "shadow": false, "visibility": ENV_SCATTER_VISIBILITY, "scale_min": 0.75, "scale_max": 1.35, "height_jitter": 0.18, "sink": 0.01},
	"moss": {"village": 38, "strongpoint": 20, "depot": 24, "farmstead": 78, "global": 130, "node": "EnvMoss", "extent": 168.0, "road_clear": 0.5, "model": "moss_01", "shadow": false, "visibility": ENV_SCATTER_VISIBILITY, "scale_min": 0.80, "scale_max": 1.50, "height_jitter": 0.10, "sink": 0.01},
	"shrub_02": {"village": 28, "strongpoint": 18, "depot": 16, "farmstead": 42, "global": 78, "node": "EnvShrubs", "extent": 175.0, "road_clear": 1.1, "model": "shrub_02", "shadow": true, "visibility": ENV_SCATTER_VISIBILITY, "scale_min": 0.65, "scale_max": 1.05, "height_jitter": 0.10, "sink": 0.03},
	"shrub_04": {"village": 34, "strongpoint": 22, "depot": 22, "farmstead": 42, "global": 68, "node": "EnvUndergrowth", "extent": 170.0, "road_clear": 0.8, "model": "shrub_04", "shadow": false, "visibility": ENV_SCATTER_VISIBILITY, "scale_min": 0.70, "scale_max": 1.20, "height_jitter": 0.12, "sink": 0.02},
	"rock_07": {"village": 10, "strongpoint": 26, "depot": 14, "farmstead": 16, "global": 42, "node": "EnvRocks", "extent": 178.0, "road_clear": 1.6, "model": "rock_07", "shadow": true, "visibility": ENV_SCATTER_VISIBILITY, "scale_min": 0.65, "scale_max": 1.35, "height_jitter": 0.08, "sink": 0.05},
	"rock_09": {"village": 6, "strongpoint": 20, "depot": 12, "farmstead": 12, "global": 34, "node": "EnvRockAngles", "extent": 178.0, "road_clear": 1.5, "model": "rock_09", "shadow": true, "visibility": ENV_SCATTER_VISIBILITY, "scale_min": 0.70, "scale_max": 1.40, "height_jitter": 0.08, "sink": 0.05},
	"boulder": {"village": 2, "strongpoint": 6, "depot": 3, "farmstead": 3, "global": 10, "node": "EnvBoulders", "extent": 182.0, "road_clear": 2.4, "model": "boulder_01", "shadow": true, "visibility": ENV_SCATTER_VISIBILITY, "scale_min": 0.75, "scale_max": 1.25, "height_jitter": 0.08, "sink": 0.06},
	"deadwood": {"village": 3, "strongpoint": 4, "depot": 3, "farmstead": 7, "global": 9, "node": "EnvDeadwood", "extent": 175.0, "road_clear": 2.0, "model": "dead_tree_trunk_02", "shadow": true, "visibility": ENV_SCATTER_VISIBILITY, "scale_min": 0.80, "scale_max": 1.15, "height_jitter": 0.06, "sink": 0.05},
	"branches": {"village": 10, "strongpoint": 10, "depot": 8, "farmstead": 22, "global": 36, "node": "EnvBranches", "extent": 170.0, "road_clear": 0.8, "model": "dry_branches_medium_01", "shadow": false, "visibility": ENV_SCATTER_VISIBILITY, "scale_min": 0.80, "scale_max": 1.30, "height_jitter": 0.08, "sink": 0.02},
	"crate_pair": {"village": 3, "strongpoint": 6, "depot": 14, "farmstead": 3, "global": 9, "node": "EnvCrates", "extent": 170.0, "road_clear": 1.8, "model": "old_military_crate", "shadow": true, "visibility": ENV_SCATTER_VISIBILITY, "scale_min": 0.85, "scale_max": 1.15, "height_jitter": 0.04, "sink": 0.02},
	"crate_long": {"village": 3, "strongpoint": 4, "depot": 12, "farmstead": 3, "global": 7, "node": "EnvCratesLong", "extent": 170.0, "road_clear": 1.8, "model": "wooden_crate_02", "shadow": true, "visibility": ENV_SCATTER_VISIBILITY, "scale_min": 0.80, "scale_max": 1.15, "height_jitter": 0.04, "sink": 0.02},
	"barrel": {"village": 4, "strongpoint": 3, "depot": 14, "farmstead": 3, "global": 8, "node": "EnvBarrels", "extent": 168.0, "road_clear": 1.7, "model": "wine_barrel_01", "shadow": true, "visibility": ENV_SCATTER_VISIBILITY, "scale_min": 0.85, "scale_max": 1.10, "height_jitter": 0.04, "sink": 0.02},
	"ammo_box": {"village": 2, "strongpoint": 8, "depot": 8, "farmstead": 2, "global": 5, "node": "EnvAmmoBoxes", "extent": 168.0, "road_clear": 1.5, "model": "ammo_box", "shadow": true, "visibility": ENV_SCATTER_VISIBILITY, "scale_min": 0.85, "scale_max": 1.15, "height_jitter": 0.04, "sink": 0.02},
	"ladder": {"village": 1, "strongpoint": 2, "depot": 3, "farmstead": 1, "global": 0, "node": "EnvLadders", "extent": 168.0, "road_clear": 1.8, "model": "wooden_ladder", "shadow": true, "visibility": ENV_SCATTER_VISIBILITY, "scale_min": 0.85, "scale_max": 1.05, "height_jitter": 0.0, "sink": 0.01},
	"lantern": {"village": 1, "strongpoint": 1, "depot": 1, "farmstead": 1, "global": 0, "node": "EnvLanterns", "extent": 168.0, "road_clear": 1.4, "model": "Lantern_01", "shadow": false, "visibility": ENV_SCATTER_VISIBILITY, "scale_min": 0.80, "scale_max": 1.10, "height_jitter": 0.0, "sink": 0.0},
}
const ENV_SCATTER_PROFILE_KEYS: Array[String] = [
	"tree", "fern", "nettle", "grass_clump", "moss", "shrub_02", "shrub_04",
	"rock_07", "rock_09", "boulder", "deadwood", "branches",
	"crate_pair", "crate_long", "barrel", "ammo_box", "ladder", "lantern",
]


func _existing_static_body_zones() -> Array:
	var zones: Array = []
	for child in get_children():
		if not (child is StaticBody3D):
			continue
		var body := child as StaticBody3D
		var body_name := str(body.name)
		if body_name == "PlayableTerrainBody" or body_name == "OuterTerrainBody" or body_name.begins_with("BoundaryWall_") or body_name.begins_with("EnvSolid_"):
			continue
		var best_radius := 0.0
		for sub in body.get_children():
			if not (sub is CollisionShape3D):
				continue
			var col := sub as CollisionShape3D
			if col.shape == null:
				continue
			var fp := _shape_footprint_radius(col.shape)
			if fp.is_empty():
				continue
			var wc := body.transform * col.position
			var dx := wc.x - body.position.x
			var dz := wc.z - body.position.z
			best_radius = maxf(best_radius, sqrt(dx * dx + dz * dz) + float(fp["radius"]))
		if best_radius <= 0.0:
			continue
		var margin := 2.8 if body_name.begins_with("EnvBuilding_") else 0.9
		zones.append([Vector3(body.position.x, 0.0, body.position.z), best_radius + margin])
	return zones


func _environment_avoid_zones(layout: Dictionary, include_obstacles: bool = true, include_landmarks: bool = true) -> Array:
	var zones: Array = []
	zones.append_array(_water_avoid_zones(layout))
	if include_landmarks:
		zones.append_array(LivelinessRules.landmark_footprint_zones(layout))
	var hub: Vector3 = (layout.get("crossroads", {}) as Dictionary).get("center", Vector3.ZERO)
	if layout.has("crossroads"):
		zones.append([Vector3(hub.x, 0.0, hub.z), 34.0])
	for raw_hamlet in layout.get("hamlets", []):
		if typeof(raw_hamlet) != TYPE_DICTIONARY:
			continue
		var hamlet_center: Vector3 = (raw_hamlet as Dictionary).get("center", Vector3.ZERO)
		zones.append([Vector3(hamlet_center.x, 0.0, hamlet_center.z), 22.0])
	zones.append_array(_rail_corridor_zones(layout))
	for raw_site in layout.get("sites", []):
		var site: Dictionary = raw_site
		var center: Vector3 = site.get("center", Vector3.ZERO)
		zones.append([Vector3(center.x, 0.0, center.z), 30.0])
		var staging: Vector3 = site.get("staging_center", center)
		zones.append([Vector3(staging.x, 0.0, staging.z), 15.0])
		for raw_pos in site.get("insertion", []):
			var p: Vector3 = raw_pos
			zones.append([Vector3(p.x, 0.0, p.z), 4.0])
		for raw_pos in site.get("objectives", []):
			var p2: Vector3 = raw_pos
			zones.append([Vector3(p2.x, 0.0, p2.z), 12.0])
		var ext: Vector3 = site.get("extraction", Vector3.ZERO)
		zones.append([Vector3(ext.x, 0.0, ext.z), 11.0])
		for raw_pos in site.get("enemy_spawns", []):
			var p3: Vector3 = raw_pos
			zones.append([Vector3(p3.x, 0.0, p3.z), 3.0])
		for raw_pos in site.get("reinforcement_spawns", []):
			var p4: Vector3 = raw_pos
			zones.append([Vector3(p4.x, 0.0, p4.z), 3.0])
	for raw_garrison in layout.get("garrison_positions", []):
		var gp: Vector3 = raw_garrison
		zones.append([Vector3(gp.x, 0.0, gp.z), 5.0])
	for raw_spawn in layout.get("player_spawns", []):
		var sp: Vector3 = raw_spawn
		zones.append([Vector3(sp.x, 0.0, sp.z), 4.0])
	for raw_zone in _mission_avoid_zones(8.0, 4.0, 3.0, layout):
		zones.append(raw_zone)
	if include_obstacles:
		zones.append_array(_existing_static_body_zones())
	return zones


func _shape_footprint_radius(shape: Shape3D) -> Dictionary:
	if shape is BoxShape3D:
		var size := (shape as BoxShape3D).size
		if maxf(size.x, size.z) > 24.0:
			return {}
		return {"radius": Vector2(size.x, size.z).length() * 0.5}
	if shape is CylinderShape3D:
		return {"radius": (shape as CylinderShape3D).radius}
	if shape is CapsuleShape3D:
		return {"radius": (shape as CapsuleShape3D).radius}
	if shape is SphereShape3D:
		return {"radius": (shape as SphereShape3D).radius}
	return {}


func _existing_static_obstacle_zones(_layout: Dictionary = {}, include_env_solids: bool = false) -> Array:
	var zones: Array = []
	for child in get_children():
		if not (child is StaticBody3D):
			continue
		var body := child as StaticBody3D
		var body_name := str(body.name)
		if body_name == "PlayableTerrainBody" or body_name == "OuterTerrainBody" or body_name.begins_with("BoundaryWall_"):
			continue
		if not include_env_solids and body_name.begins_with("EnvSolid_"):
			continue
		for sub in body.get_children():
			if not (sub is CollisionShape3D):
				continue
			var col := sub as CollisionShape3D
			if col.shape == null:
				continue
			var fp := _shape_footprint_radius(col.shape)
			if fp.is_empty():
				continue
			var world_center := body.transform * col.position
			zones.append([Vector3(world_center.x, 0.0, world_center.z), float(fp["radius"]) + 0.75])
	return zones


func _placement_blocked(pos: Vector3, zones: Array, radius: float) -> bool:
	for zone in zones:
		var zpos: Vector3 = zone[0]
		var limit := float(zone[1]) + radius
		var dx := pos.x - zpos.x
		var dz := pos.z - zpos.z
		if dx * dx + dz * dz < limit * limit:
			return true
	return false


func _actor_spawn_zones() -> Array:
	if _actor_spawn_clearance_zones.is_empty():
		_actor_spawn_clearance_zones = _existing_static_obstacle_zones(_layout, true)
		_actor_spawn_clearance_zones.append_array(_liveliness_zones)
	return _actor_spawn_clearance_zones


func find_clear_actor_spawn(pos: Vector3, member_id: int = 0, radius: float = 0.62) -> Vector3:
	var origin := Vector3(pos.x, 0.0, pos.z)
	var zones := _actor_spawn_zones()
	if zones.is_empty():
		return origin
	if not _placement_blocked(origin, zones, radius):
		return origin
	var base_angle := float(member_id) * 0.73
	for attempt in range(40):
		var ring := 0.9 + 0.4 * float(attempt)
		var angle := base_angle + float(attempt) * 2.399963
		var candidate := Vector3(pos.x + cos(angle) * ring, 0.0, pos.z + sin(angle) * ring)
		if not _placement_blocked(candidate, zones, radius):
			return candidate
	return origin


func _env_collider_shape_for(model_id: String, aabb: AABB, scale_v: Vector3) -> Dictionary:
	var collider_type: String = WorldAssetLibraryScript.model_collider_type(model_id)
	if collider_type == "none":
		return {}
	if model_id == "fir_sapling":
		return {"type": "cylinder", "radius": 0.34 * scale_v.x, "height": 3.25 * scale_v.y}
	if collider_type == "cylinder":
		var radius := maxf(0.18, maxf(aabb.size.x, aabb.size.z) * 0.5 * 0.92 * scale_v.x)
		var height := maxf(0.25, aabb.size.y * 0.92 * scale_v.y)
		return {"type": "cylinder", "radius": radius, "height": height}
	var box_size := Vector3(
		maxf(0.16, aabb.size.x * 0.86 * scale_v.x),
		maxf(0.16, aabb.size.y * 0.92 * scale_v.y),
		maxf(0.16, aabb.size.z * 0.86 * scale_v.z)
	)
	return {"type": "box", "size": box_size}


func _add_env_solid_collider(model_id: String, transform: Transform3D, aabb: AABB, collider_shape: Dictionary, node_name: String) -> StaticBody3D:
	if collider_shape.is_empty():
		return null
	var ground_x := transform.origin.x
	var ground_z := transform.origin.z
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = Vector3(ground_x, _terrain_height(ground_x, ground_z), ground_z)
	body.collision_layer = 1
	body.collision_mask = 1
	add_child(body)
	var local_base_y := transform.origin.y - body.position.y
	var col := CollisionShape3D.new()
	if str(collider_shape.get("type", "box")) == "cylinder":
		var cyl := CylinderShape3D.new()
		cyl.radius = float(collider_shape.get("radius", 0.3))
		cyl.height = float(collider_shape.get("height", 1.0))
		col.shape = cyl
		col.position = Vector3(0.0, local_base_y + cyl.height * 0.5, 0.0)
	else:
		var box := BoxShape3D.new()
		var size: Vector3 = collider_shape.get("size", Vector3(0.5, 0.5, 0.5))
		box.size = size
		col.shape = box
		col.position = Vector3(0.0, local_base_y + size.y * 0.5, 0.0)
	body.add_child(col)
	_env_scatter_colliders.append({
		"model": model_id,
		"node": body,
		"position": body.position,
		"shape": collider_shape,
	})
	return body


func _build_environment_scatter(palette: Dictionary, layout: Dictionary = {}) -> void:
	var resolved := _layout_or_resolve(layout)
	if not WorldAssetLibraryScript.manifest_loaded():
		return
	var avoid: Array = _environment_avoid_zones(resolved)
	var solid_avoid: Array = avoid.duplicate()
	var half := float(resolved.get("half_extent", _map_half_extent))
	var sites: Array = resolved.get("sites", [])
	var site_index := 0
	for key in ENV_SCATTER_PROFILE_KEYS:
		var def: Dictionary = ENV_SCATTER_PROFILES[key]
		var model_id := str(def["model"])
		var mesh: ArrayMesh = WorldAssetLibraryScript.scatter_mesh(model_id)
		if mesh == null:
			continue
		var aabb := mesh.get_aabb()
		var is_solid := WorldAssetLibraryScript.model_collider_type(model_id) != "none"
		var spacing := maxf(0.55, maxf(aabb.size.x, aabb.size.z) * 0.62) if is_solid else maxf(0.32, maxf(aabb.size.x, aabb.size.z) * 0.28)
		var placements: Array = []
		var rng := RandomNumberGenerator.new()
		rng.seed = 910001 + site_index * 7919 + absi(hash(key)) % 100000
		var extent := float(def["extent"])
		var road_clear := float(def["road_clear"])
		var model_seed_base := 880001 + absi(hash(key)) % 100000
		var profile_attempt := 0
		for raw_site in sites:
			var site: Dictionary = raw_site
			var profile := str(site.get("profile", "village"))
			var count := int(def.get(profile, 0))
			if count <= 0:
				continue
			var center: Vector3 = site.get("center", Vector3.ZERO)
			profile_attempt += 1
			var positions := _scatter_positions(model_seed_base + profile_attempt * 101, count, extent, road_clear, solid_avoid if is_solid else avoid, resolved, center)
			for raw_pos in positions:
				placements.append(raw_pos)
		var global_count := int(def.get("global", 0))
		if global_count > 0:
			var global_positions := _scatter_positions(model_seed_base + 9901, global_count, half - 12.0, road_clear, solid_avoid if is_solid else avoid, resolved)
			for raw_pos in global_positions:
				placements.append(raw_pos)
		var transforms: Array[Transform3D] = []
		var cell := maxf(spacing, 0.5)
		var grid: Dictionary = {}
		for raw_pos in placements:
			var p: Vector3 = raw_pos
			var cx := int(floor(p.x / cell))
			var cz := int(floor(p.z / cell))
			var too_close := false
			for gx in range(cx - 1, cx + 2):
				if too_close:
					break
				for gz in range(cz - 1, cz + 2):
					var bucket: Variant = grid.get(Vector2i(gx, gz), null)
					if bucket == null:
						continue
					for raw_other in bucket:
						var other: Vector2 = raw_other
						if other.distance_to(Vector2(p.x, p.z)) < spacing:
							too_close = true
							break
					if too_close:
						break
			if too_close:
				continue
			var bucket_key := Vector2i(cx, cz)
			if not grid.has(bucket_key):
				grid[bucket_key] = []
			(grid[bucket_key] as Array).append(Vector2(p.x, p.z))
			var scale_xz := rng.randf_range(float(def["scale_min"]), float(def["scale_max"]))
			var scale_y := scale_xz * rng.randf_range(1.0 - float(def["height_jitter"]), 1.0 + float(def["height_jitter"]))
			var yaw := rng.randf_range(0.0, TAU)
			var basis := Basis(Vector3.UP, yaw).scaled(Vector3(scale_xz, scale_y, scale_xz))
			var origin := Vector3(p.x, _terrain_height(p.x, p.z) - float(def["sink"]), p.z)
			var xf := Transform3D(basis, origin)
			transforms.append(xf)
			if is_solid:
				var collider_shape := _env_collider_shape_for(model_id, aabb, Vector3(scale_xz, scale_y, scale_xz))
				if not collider_shape.is_empty():
					_add_env_solid_collider(model_id, xf, aabb, collider_shape, "EnvSolid_%s_%d" % [model_id, _env_scatter_colliders.size()])
					solid_avoid.append([Vector3(p.x, 0.0, p.z), maxf(0.7, spacing * 0.58)])
		if transforms.is_empty():
			continue
		_spawn_multimesh(mesh, transforms, str(def["node"]), bool(def.get("shadow", true)), float(def.get("visibility", ENV_SCATTER_VISIBILITY)))
		site_index += 1


func _rural_zone_grid(zones: Array, cell: float = 64.0) -> Dictionary:
	var grid: Dictionary = {}
	for raw_zone in zones:
		if typeof(raw_zone) != TYPE_ARRAY or (raw_zone as Array).size() < 2:
			continue
		var zone: Array = raw_zone
		var zpos: Vector3 = zone[0]
		var zr := float(zone[1]) + 4.5
		var x0 := int(floor((zpos.x - zr) / cell))
		var x1 := int(floor((zpos.x + zr) / cell))
		var z0 := int(floor((zpos.z - zr) / cell))
		var z1 := int(floor((zpos.z + zr) / cell))
		for cx in range(x0, x1 + 1):
			for cz in range(z0, z1 + 1):
				var key := Vector2i(cx, cz)
				if not grid.has(key):
					grid[key] = []
				(grid[key] as Array).append(zone)
	return grid


func _rural_point_blocked(x: float, z: float, radius: float, zone_grid: Dictionary, cell: float = 64.0) -> bool:
	var bucket: Variant = zone_grid.get(Vector2i(int(floor(x / cell)), int(floor(z / cell))), null)
	if bucket == null:
		return false
	for raw_zone in bucket:
		var zone: Array = raw_zone
		var zpos: Vector3 = zone[0]
		var limit := float(zone[1]) + radius
		var dx := x - zpos.x
		var dz := z - zpos.z
		if dx * dx + dz * dz < limit * limit:
			return true
	return false


func _rural_grid_free(used: Dictionary, x: float, z: float, radius: float, cell: float = 2.5) -> bool:
	var cx := int(floor(x / cell))
	var cz := int(floor(z / cell))
	var p := Vector2(x, z)
	for gx in range(cx - 1, cx + 2):
		for gz in range(cz - 1, cz + 2):
			var bucket: Variant = used.get(Vector2i(gx, gz), null)
			if bucket == null:
				continue
			for raw_item in bucket:
				var item: Array = raw_item
				var ip: Vector2 = item[0]
				var ir := float(item[1])
				if ip.distance_to(p) < ir + radius + 0.2:
					return false
	return true


func _rural_grid_add(used: Dictionary, x: float, z: float, radius: float, cell: float = 2.5) -> void:
	var key := Vector2i(int(floor(x / cell)), int(floor(z / cell)))
	if not used.has(key):
		used[key] = []
	(used[key] as Array).append([Vector2(x, z), radius])


func _rural_can_place(layout: Dictionary, zone_grid: Dictionary, used: Dictionary, terrain: TerrainHeight, x: float, z: float, footprint: float, road_min: float, slope_max: float = 25.0, water_margin: float = 0.0) -> bool:
	var half := float(layout.get("half_extent", _map_half_extent))
	if absf(x) > half - 10.0 or absf(z) > half - 10.0:
		return false
	if terrain.slope_degrees_at(x, z, 1.5) > slope_max:
		return false
	if _road_clearance(Vector3(x, 0.0, z), layout) < road_min:
		return false
	if _inside_pond(x, z, footprint + 0.8 + water_margin, layout):
		return false
	if _creek_distance(x, z, layout) < footprint + 2.4 + water_margin:
		return false
	if _rural_point_blocked(x, z, footprint + 0.35, zone_grid):
		return false
	if not _rural_grid_free(used, x, z, footprint):
		return false
	_rural_grid_add(used, x, z, footprint)
	return true


func _rural_cluster_defs(kind: int) -> Array:
	var sandbag := Color(0.37, 0.36, 0.29, 1.0)
	var crate := Color(0.38, 0.34, 0.28, 1.0)
	var barrel := Color(0.25, 0.28, 0.22, 1.0)
	var ammo := Color(0.30, 0.32, 0.23, 1.0)
	match kind % 4:
		0:
			return [
				["sandbag", Vector3(-1.7, 0.0, 0.4), Vector3(2.4, 0.95, 0.9), 8.0, sandbag, Vector3.ONE],
				["sandbag", Vector3(1.6, 0.0, -0.5), Vector3(2.4, 0.95, 0.9), -14.0, sandbag, Vector3.ONE],
				["crate", Vector3(0.4, 0.0, 1.5), Vector3(1.25, 1.0, 1.0), 18.0, crate, Vector3(1.06, 1.0, 1.1)],
				["barrel", Vector3(1.9, 0.0, 1.3), Vector3(0.68, 1.0, 0.68), 0.0, barrel, Vector3.ONE],
				["ammo_box", Vector3(-0.6, 0.0, 1.9), Vector3(0.78, 0.44, 0.52), 12.0, ammo, Vector3.ONE],
				["tank_trap", Vector3(-2.9, 0.0, -1.5), Vector3(1.9, 1.25, 1.4), 24.0, Color(0.28, 0.27, 0.25, 1.0), Vector3.ONE],
			]
		1:
			return [
				["cart", Vector3(0.0, 0.0, 0.0), Vector3(2.0, 1.9, 3.0), -24.0, Color(0.32, 0.23, 0.15, 1.0), Vector3.ONE],
				["haystack", Vector3(-2.4, 0.0, 1.4), Vector3(2.4, 2.7, 2.4), 12.0, Color(0.44, 0.37, 0.24, 1.0), Vector3.ONE],
				["crate", Vector3(1.8, 0.0, 1.6), Vector3(1.1, 0.9, 0.9), 20.0, crate, Vector3(0.92, 0.9, 0.96)],
				["barrel", Vector3(1.1, 0.0, -1.7), Vector3(0.66, 0.95, 0.66), -12.0, barrel, Vector3.ONE],
				["fence", Vector3(2.8, 0.0, 0.0), Vector3(3.3, 1.2, 0.32), 76.0, Color(0.36, 0.28, 0.18, 1.0), Vector3.ONE],
				["rubble_pile", Vector3(-2.6, 0.0, -1.6), Vector3(2.4, 0.8, 1.6), 28.0, Color(0.36, 0.30, 0.24, 1.0), Vector3.ONE],
			]
		2:
			return [
				["ruin_wall", Vector3(0.0, 0.0, 0.0), Vector3(4.4, 2.7, 0.85), 10.0, Color(0.44, 0.25, 0.18, 1.0), Vector3.ONE],
				["rubble_pile", Vector3(1.9, 0.0, 1.2), Vector3(2.4, 0.8, 1.6), -18.0, Color(0.36, 0.30, 0.24, 1.0), Vector3.ONE],
				["rubble_pile", Vector3(-1.7, 0.0, 1.5), Vector3(2.0, 0.7, 1.4), 34.0, Color(0.34, 0.30, 0.25, 1.0), Vector3.ONE],
				["stone_wall", Vector3(-2.6, 0.0, -1.6), Vector3(3.8, 1.15, 0.7), 18.0, Color(0.38, 0.37, 0.34, 1.0), Vector3.ONE],
				["dead_tree", Vector3(2.7, 0.0, -1.2), Vector3(0.9, 3.4, 0.9), 44.0, Color(0.15, 0.14, 0.12, 1.0), Vector3.ONE],
			]
		_:
			return [
				["wrecked_truck", Vector3(0.0, 0.0, 0.0), Vector3(2.4, 2.1, 5.4), 28.0, Color(0.24, 0.21, 0.18, 1.0), Vector3.ONE],
				["crate", Vector3(2.2, 0.0, 1.0), Vector3(1.25, 1.0, 1.0), 16.0, crate, Vector3(1.04, 1.0, 1.08)],
				["barrel", Vector3(-1.8, 0.0, -1.4), Vector3(0.68, 1.0, 0.68), 22.0, barrel, Vector3.ONE],
				["barrel", Vector3(-2.5, 0.0, -0.8), Vector3(0.66, 0.95, 0.66), -24.0, barrel, Vector3.ONE],
				["sandbag", Vector3(1.5, 0.0, -2.0), Vector3(2.4, 0.95, 0.9), 52.0, sandbag, Vector3.ONE],
				["ammo_box", Vector3(-0.8, 0.0, 2.4), Vector3(0.76, 0.43, 0.52), -12.0, ammo, Vector3.ONE],
			]
	return []


func _add_rural_clusters(layout: Dictionary, zones: Array) -> void:
	var roads: Array = layout.get("roads", [])
	var placed_clusters := 0
	var placed_props := 0
	for i in range(roads.size()):
		if placed_clusters >= 10 or placed_props >= 38:
			break
		if i % 3 != 1:
			continue
		var road: Dictionary = roads[i]
		var a: Vector3 = road.get("a", Vector3.ZERO)
		var b: Vector3 = road.get("b", Vector3.ZERO)
		var flat := Vector2(b.x - a.x, b.z - a.z)
		var length := flat.length()
		if length < 55.0:
			continue
		var dir := flat / length
		var perp := Vector2(-dir.y, dir.x)
		var side := 1.0 if i % 2 == 0 else -1.0
		var t := 0.32 + 0.36 * float((i * 7) % 5) / 4.0
		var offset := float(road.get("width", 4.0)) * 0.5 + 8.4 + float(i % 3) * 0.8
		var center2 := Vector2(a.x, a.z) + flat * t + perp * (side * offset)
		var anchor := Vector3(center2.x, 0.0, center2.y)
		var base_yaw := _yaw_for_dir_2d(dir)
		var defs := _rural_cluster_defs(placed_clusters)
		var cluster_placed := 0
		for raw_def in defs:
			if placed_props >= 38:
				break
			var def: Array = raw_def
			var off: Vector3 = def[1]
			var wx := anchor.x + dir.x * off.z + perp.x * off.x
			var wz := anchor.z + dir.y * off.z + perp.y * off.x
			var body := _add_guarded_prop(
				layout, zones, str(def[0]), Vector3(wx, 0.0, wz), def[2],
				base_yaw + float(def[3]), def[4], def[5], true
			)
			if body != null:
				cluster_placed += 1
				placed_props += 1
		if cluster_placed >= 2:
			placed_clusters += 1


func _build_rural_density(palette: Dictionary, layout: Dictionary) -> void:
	var resolved := _layout_or_resolve(layout)
	_rural_layer_transforms.clear()
	if not WorldAssetLibraryScript.manifest_loaded():
		return
	var terrain := _ensure_terrain()
	var zones: Array = _environment_avoid_zones(resolved, true)
	zones.append_array(_layout_key_anchor_zones(resolved))
	zones.append_array(_existing_static_obstacle_zones(resolved, true))
	_add_rural_clusters(resolved, zones)
	var zone_grid := _rural_zone_grid(zones)
	var used: Dictionary = {}
	var fields: Array = resolved.get("fields", [])
	var hamlets: Array = resolved.get("hamlets", [])
	var rng := RandomNumberGenerator.new()
	rng.seed = 93017
	var bocage_transforms: Array[Transform3D] = []
	var tree_transforms: Array[Transform3D] = []
	var bush_transforms: Array[Transform3D] = []
	for fi in range(fields.size()):
		var field: Dictionary = fields[fi]
		var center3: Vector3 = field.get("center", Vector3.ZERO)
		var fsize: Vector2 = field.get("size", Vector2(20.0, 20.0))
		var fyaw := deg_to_rad(float(field.get("yaw", 0.0)))
		var tangent := Vector2(-sin(fyaw), cos(fyaw))
		var side_yaw := _yaw_for_dir_2d(tangent)
		for side in [-1.0, 1.0]:
			var lx := float(side) * fsize.x * 0.5
			var edge_count := maxi(1, int(ceil(fsize.y / 12.5)))
			for e in range(edge_count):
				var lz := -fsize.y * 0.5 + (float(e) + 0.5) * fsize.y / float(edge_count)
				var wp := _field_local_to_world(center3, fyaw, lx, lz)
				var jitter_x := rng.randf_range(-0.5, 0.5)
				var jitter_z := rng.randf_range(-0.5, 0.5)
				if bocage_transforms.size() < MAX_RURAL_BOCAGE:
					var sc := rng.randf_range(1.02, 1.42)
					var bx := wp.x + jitter_x
					var bz := wp.z + jitter_z
					if _rural_can_place(resolved, zone_grid, used, terrain, bx, bz, 1.5, 2.15, 25.0):
						var byaw := deg_to_rad(side_yaw + rng.randf_range(-8.0, 8.0))
						var basis := Basis(Vector3.UP, byaw).scaled(Vector3(sc, sc * rng.randf_range(0.9, 1.14), sc))
						bocage_transforms.append(Transform3D(basis, Vector3(bx, terrain.height_at(bx, bz) - 0.04, bz)))
				if e % 3 == 1 and tree_transforms.size() < MAX_RURAL_TREELINES:
					var sc2 := rng.randf_range(1.05, 1.55)
					var tx := wp.x - jitter_x
					var tz := wp.z - jitter_z
					if _rural_can_place(resolved, zone_grid, used, terrain, tx, tz, 1.25, 2.5, 25.0):
						var tyaw := rng.randf_range(0.0, TAU)
						var basis2 := Basis(Vector3.UP, tyaw).scaled(Vector3(sc2, sc2 * rng.randf_range(1.0, 1.15), sc2))
						tree_transforms.append(Transform3D(basis2, Vector3(tx, terrain.height_at(tx, tz) - 0.04, tz)))
	for hi in range(hamlets.size()):
		var hamlet: Dictionary = hamlets[hi]
		var hcenter: Vector3 = hamlet.get("center", Vector3.ZERO)
		var hyaw := deg_to_rad(float(hamlet.get("yaw", 0.0)))
		var hsign := 1.0 if hi % 2 == 0 else -1.0
		var hy := Vector2(sin(hyaw), -cos(hyaw))
		var hx := Vector2(cos(hyaw), sin(hyaw))
		for oi in range(3):
			for oj in range(2):
				var ox := hsign * (31.0 + float(oi) * 6.0)
				var oz := -6.0 + float(oj) * 5.5 + float(hi % 3) * 3.0
				var hw2 := Vector2(hcenter.x, hcenter.z) + hx * ox + hy * oz
				if (oi + oj) % 2 == 0 and tree_transforms.size() < MAX_RURAL_TREELINES:
					var sc3 := rng.randf_range(1.1, 1.55)
					if _rural_can_place(resolved, zone_grid, used, terrain, hw2.x, hw2.y, 1.3, 1.8, 25.0):
						var basis3 := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc3, sc3 * rng.randf_range(1.0, 1.14), sc3))
						tree_transforms.append(Transform3D(basis3, Vector3(hw2.x, terrain.height_at(hw2.x, hw2.y) - 0.04, hw2.y)))
				elif bush_transforms.size() < MAX_RURAL_ORCHARD_BUSHES:
					var sc4 := rng.randf_range(1.0, 1.65)
					if _rural_can_place(resolved, zone_grid, used, terrain, hw2.x, hw2.y, 1.15, 1.8, 25.0):
						var basis4 := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc4, sc4 * rng.randf_range(0.85, 1.1), sc4))
						bush_transforms.append(Transform3D(basis4, Vector3(hw2.x, terrain.height_at(hw2.x, hw2.y) - 0.04, hw2.y)))
	var wall_transforms: Array[Transform3D] = []
	var fence_transforms: Array[Transform3D] = []
	var pole_transforms: Array[Transform3D] = []
	var roads: Array = resolved.get("roads", [])
	for ri in range(roads.size()):
		var road: Dictionary = roads[ri]
		var a: Vector3 = road.get("a", Vector3.ZERO)
		var b: Vector3 = road.get("b", Vector3.ZERO)
		var flat := Vector2(b.x - a.x, b.z - a.z)
		var length := flat.length()
		if length < 40.0:
			continue
		var a2 := Vector2(a.x, a.z)
		var b2 := Vector2(b.x, b.z)
		var dir := flat / length
		var perp := Vector2(-dir.y, dir.x)
		var width := float(road.get("width", 4.0))
		var dir_yaw := _yaw_for_dir_2d(dir)
		if pole_transforms.size() < MAX_RURAL_TELEGRAPH_POLES and (ri % 2 == 0 or length > 120.0):
			var pole_side := 1.0 if ri % 3 == 0 else -1.0
			var pole_count := clampi(int(length / 68.0), 1, 4)
			for k in range(pole_count):
				if pole_transforms.size() >= MAX_RURAL_TELEGRAPH_POLES:
					break
				var t := (float(k) + 0.5) / float(pole_count)
				var p := a2.lerp(b2, t) + perp * (pole_side * (width * 0.5 + 2.9))
				if _rural_can_place(resolved, zone_grid, used, terrain, p.x, p.y, 0.6, 1.6, 28.0):
					var basis_p := Basis(Vector3.UP, deg_to_rad(dir_yaw)).scaled(Vector3(0.95, 0.92, 0.95))
					pole_transforms.append(Transform3D(basis_p, Vector3(p.x, terrain.height_at(p.x, p.y) - 0.03, p.y)))
		if wall_transforms.size() < MAX_RURAL_STONE_WALLS and (ri * 7 + 3) % 13 < 3:
			var wall_side := 1.0 if ri % 2 == 0 else -1.0
			var w_t0 := 0.18
			var w_t1 := 0.64
			var w_count := maxi(1, int(length * (w_t1 - w_t0) / 3.9))
			for k in range(w_count):
				if wall_transforms.size() >= MAX_RURAL_STONE_WALLS:
					break
				var t := w_t0 + (w_t1 - w_t0) * (float(k) + 0.5) / float(w_count)
				var p := a2.lerp(b2, t) + perp * (wall_side * (width * 0.5 + 2.4))
				if _rural_can_place(resolved, zone_grid, used, terrain, p.x, p.y, 1.65, 1.35, 25.0):
					var sc := rng.randf_range(0.95, 1.08)
					var basis_w := Basis(Vector3.UP, deg_to_rad(dir_yaw + rng.randf_range(-2.0, 2.0))).scaled(Vector3(sc, sc, sc))
					wall_transforms.append(Transform3D(basis_w, Vector3(p.x, terrain.height_at(p.x, p.y) - 0.03, p.y)))
		if fence_transforms.size() < MAX_RURAL_FENCES and (ri * 5 + 1) % 13 < 2:
			var fence_side := -1.0 if ri % 2 == 0 else 1.0
			var f_t0 := 0.22
			var f_t1 := 0.58
			var f_count := maxi(1, int(length * (f_t1 - f_t0) / 3.4))
			for k in range(f_count):
				if fence_transforms.size() >= MAX_RURAL_FENCES:
					break
				var t := f_t0 + (f_t1 - f_t0) * (float(k) + 0.5) / float(f_count)
				var p := a2.lerp(b2, t) + perp * (fence_side * (width * 0.5 + 1.9))
				if _rural_can_place(resolved, zone_grid, used, terrain, p.x, p.y, 1.5, 1.25, 25.0):
					var sc := rng.randf_range(0.94, 1.06)
					var basis_f := Basis(Vector3.UP, deg_to_rad(dir_yaw + rng.randf_range(-2.0, 2.0))).scaled(Vector3(sc, sc, sc))
					fence_transforms.append(Transform3D(basis_f, Vector3(p.x, terrain.height_at(p.x, p.y) - 0.03, p.y)))
	_rural_layer_transforms["RuralBocage"] = bocage_transforms
	_rural_layer_transforms["RuralTreeLines"] = tree_transforms
	_rural_layer_transforms["RuralOrchards"] = bush_transforms
	_rural_layer_transforms["RuralStoneWalls"] = wall_transforms
	_rural_layer_transforms["RuralFences"] = fence_transforms
	_rural_layer_transforms["RuralTelegraphPoles"] = pole_transforms
	var hedge_mesh := _prepared_scatter_proxy("hedgerow", "hedge")
	if hedge_mesh != null and not bocage_transforms.is_empty():
		_spawn_multimesh(hedge_mesh, bocage_transforms, "RuralBocage", false)
	var tree_mesh := _prepared_scatter_proxy("pine_tree", "conifer")
	if tree_mesh != null and not tree_transforms.is_empty():
		_spawn_multimesh(tree_mesh, tree_transforms, "RuralTreeLines", true, ENV_TREE_VISIBILITY)
	var bush_mesh := _prepared_scatter_proxy("bush", "hedge")
	if bush_mesh != null and not bush_transforms.is_empty():
		_spawn_multimesh(bush_mesh, bush_transforms, "RuralOrchards", false)
	var wall_mesh := _prepared_scatter_proxy("stone_wall", "wall")
	if wall_mesh != null and not wall_transforms.is_empty():
		_spawn_multimesh(wall_mesh, wall_transforms, "RuralStoneWalls", false)
	var fence_mesh := _prepared_scatter_proxy("fence", "fence")
	if fence_mesh != null and not fence_transforms.is_empty():
		_spawn_multimesh(fence_mesh, fence_transforms, "RuralFences", false)
	var pole_mesh := _prepared_scatter_proxy("telegraph_pole", "pole")
	if pole_mesh != null and not pole_transforms.is_empty():
		_spawn_multimesh(pole_mesh, pole_transforms, "RuralTelegraphPoles", false)


func _building_specs() -> Dictionary:
	return {
		"farmhouse": {
			"width": 8.6, "depth": 6.4, "wall_height": 2.95, "roof_height": 1.8, "roof_style": "gable",
			"wall_kind": "plaster", "wall_tint": Color(0.97, 0.95, 0.89), "wall_scale": 1.20,
			"floor_kind": "wood", "floor_tint": Color(0.86, 0.80, 0.69), "floor_scale": 0.65,
			"ceiling_kind": "wood", "ceiling_tint": Color(0.72, 0.66, 0.56),
			"roof_kind": "roof", "roof_tint": Color(0.88, 0.88, 0.86),
			"foundation_kind": "rock", "foundation_tint": Color(0.82, 0.80, 0.76),
			"partition": true, "partition_kind": "wood", "partition_tint": Color(0.80, 0.74, 0.63),
			"door_x": 0.0, "door_width": 1.45, "door_height": 2.25,
			"front_windows": [[-2.6, 1.15, 1.05, 2.05], [2.6, 1.15, 1.05, 2.05]],
			"back_windows": [[-2.1, 1.1, 1.05, 2.05], [2.1, 1.1, 1.05, 2.05]],
			"side_windows": [[0.0, 1.0, 1.05, 2.05]],
			"interior": "farmhouse", "light_color": Color(1.0, 0.76, 0.50, 1.0), "light_energy": 1.55,
		},
		"barn_shed": {
			"width": 10.4, "depth": 7.0, "wall_height": 3.7, "roof_height": 1.9, "roof_style": "gable",
			"wall_kind": "wood", "wall_tint": Color(0.86, 0.80, 0.69), "wall_scale": 0.58,
			"floor_kind": "concrete", "floor_tint": Color(0.82, 0.78, 0.70), "floor_scale": 0.48,
			"ceiling_kind": "wood", "ceiling_tint": Color(0.68, 0.61, 0.50),
			"roof_kind": "metal", "roof_tint": Color(0.84, 0.84, 0.82),
			"foundation_kind": "rock", "foundation_tint": Color(0.78, 0.76, 0.71),
			"partition": false, "partition_kind": "wood", "partition_tint": Color(0.80, 0.74, 0.63),
			"door_x": 0.0, "door_width": 2.1, "door_height": 2.7,
			"front_windows": [[-3.8, 1.0, 1.55, 2.35], [3.8, 1.0, 1.55, 2.35]],
			"back_windows": [[0.0, 1.3, 1.55, 2.35]],
			"side_windows": [[0.0, 1.0, 1.6, 2.35]],
			"interior": "barn", "light_color": Color(1.0, 0.78, 0.54, 1.0), "light_energy": 1.6,
		},
		"stone_ruin": {
			"width": 7.2, "depth": 5.4, "wall_height": 2.7, "roof_height": 1.15, "roof_style": "gable",
			"wall_kind": "rock", "wall_tint": Color(0.82, 0.79, 0.72), "wall_scale": 0.52,
			"floor_kind": "rock", "floor_tint": Color(0.76, 0.73, 0.66), "floor_scale": 0.5,
			"ceiling_kind": "wood", "ceiling_tint": Color(0.66, 0.58, 0.46),
			"roof_kind": "wood", "roof_tint": Color(0.68, 0.60, 0.48),
			"foundation_kind": "rock", "foundation_tint": Color(0.78, 0.75, 0.68),
			"partition": false, "partition_kind": "wood", "partition_tint": Color(0.80, 0.74, 0.63),
			"door_x": 0.0, "door_width": 1.45, "door_height": 2.2, "partial_roof": true,
			"front_windows": [[2.35, 0.9, 1.1, 1.95]],
			"back_windows": [[-1.8, 0.95, 1.1, 1.95]],
			"side_windows": [],
			"interior": "ruin", "light_color": Color(1.0, 0.74, 0.48, 1.0), "light_energy": 0.8,
		},
		"bunker_room": {
			"width": 7.6, "depth": 5.6, "wall_height": 2.6, "roof_height": 0.0, "roof_style": "flat",
			"wall_kind": "concrete", "wall_tint": Color(0.86, 0.85, 0.80), "wall_scale": 0.44,
			"floor_kind": "concrete", "floor_tint": Color(0.78, 0.77, 0.72), "floor_scale": 0.5,
			"ceiling_kind": "concrete", "ceiling_tint": Color(0.76, 0.75, 0.70),
			"roof_kind": "concrete", "roof_tint": Color(0.80, 0.79, 0.74),
			"foundation_kind": "concrete", "foundation_tint": Color(0.74, 0.73, 0.68),
			"partition": false, "partition_kind": "wood", "partition_tint": Color(0.80, 0.74, 0.63),
			"door_x": 0.0, "door_width": 1.35, "door_height": 2.2,
			"front_windows": [[-2.45, 1.1, 1.35, 1.72], [2.45, 1.1, 1.35, 1.72]],
			"back_windows": [[0.0, 1.4, 1.35, 1.72]],
			"side_windows": [[0.0, 1.3, 1.35, 1.72]],
			"interior": "bunker", "light_color": Color(1.0, 0.78, 0.52, 1.0), "light_energy": 1.2,
		},
		"warehouse": {
			"width": 12.0, "depth": 8.0, "wall_height": 4.0, "roof_height": 2.0, "roof_style": "gable",
			"wall_kind": "brick", "wall_tint": Color(0.88, 0.84, 0.78), "wall_scale": 0.52,
			"floor_kind": "concrete", "floor_tint": Color(0.82, 0.79, 0.72), "floor_scale": 0.46,
			"ceiling_kind": "wood", "ceiling_tint": Color(0.68, 0.62, 0.52),
			"roof_kind": "metal", "roof_tint": Color(0.82, 0.82, 0.80),
			"foundation_kind": "rock", "foundation_tint": Color(0.78, 0.76, 0.71),
			"partition": false, "partition_kind": "wood", "partition_tint": Color(0.80, 0.74, 0.63),
			"door_x": 0.0, "door_width": 2.2, "door_height": 2.8,
			"front_windows": [[-4.3, 1.25, 1.7, 2.6], [4.3, 1.25, 1.7, 2.6]],
			"back_windows": [[-3.6, 1.2, 1.7, 2.6], [3.6, 1.2, 1.7, 2.6]],
			"side_windows": [[-1.7, 1.2, 1.7, 2.6], [1.7, 1.2, 1.7, 2.6]],
			"interior": "warehouse", "light_color": Color(1.0, 0.80, 0.56, 1.0), "light_energy": 1.85,
		},
		"gatehouse": {
			"width": 6.6, "depth": 5.2, "wall_height": 2.85, "roof_height": 1.5, "roof_style": "gable",
			"wall_kind": "brick", "wall_tint": Color(0.90, 0.86, 0.80), "wall_scale": 0.52,
			"floor_kind": "wood", "floor_tint": Color(0.84, 0.78, 0.67), "floor_scale": 0.65,
			"ceiling_kind": "wood", "ceiling_tint": Color(0.70, 0.64, 0.54),
			"roof_kind": "roof", "roof_tint": Color(0.86, 0.86, 0.84),
			"foundation_kind": "rock", "foundation_tint": Color(0.80, 0.78, 0.73),
			"partition": false, "partition_kind": "wood", "partition_tint": Color(0.80, 0.74, 0.63),
			"door_x": 0.0, "door_width": 1.4, "door_height": 2.25,
			"front_windows": [[-2.1, 0.95, 1.05, 2.05], [2.1, 0.95, 1.05, 2.05]],
			"back_windows": [[0.0, 1.0, 1.05, 2.05]],
			"side_windows": [[0.0, 0.95, 1.05, 2.05]],
			"interior": "gatehouse", "light_color": Color(1.0, 0.78, 0.52, 1.0), "light_energy": 1.25,
		},
		"timber_shed": {
			"width": 6.4, "depth": 4.8, "wall_height": 2.75, "roof_height": 1.2, "roof_style": "gable",
			"wall_kind": "wood", "wall_tint": Color(0.84, 0.78, 0.66), "wall_scale": 0.6,
			"floor_kind": "concrete", "floor_tint": Color(0.80, 0.77, 0.70), "floor_scale": 0.5,
			"ceiling_kind": "wood", "ceiling_tint": Color(0.68, 0.61, 0.50),
			"roof_kind": "metal", "roof_tint": Color(0.82, 0.82, 0.80),
			"foundation_kind": "rock", "foundation_tint": Color(0.78, 0.76, 0.71),
			"partition": false, "partition_kind": "wood", "partition_tint": Color(0.80, 0.74, 0.63),
			"door_x": 0.0, "door_width": 1.6, "door_height": 2.2,
			"front_windows": [[-2.2, 0.8, 1.15, 2.0], [2.2, 0.8, 1.15, 2.0]],
			"back_windows": [],
			"side_windows": [[0.0, 0.8, 1.2, 2.0]],
			"interior": "shed", "light_color": Color(1.0, 0.76, 0.50, 1.0), "light_energy": 1.15,
		},
		"woodland_shed": {
			"width": 6.0, "depth": 4.6, "wall_height": 2.6, "roof_height": 1.15, "roof_style": "gable",
			"wall_kind": "wood", "wall_tint": Color(0.80, 0.75, 0.64), "wall_scale": 0.6,
			"floor_kind": "wood", "floor_tint": Color(0.82, 0.76, 0.65), "floor_scale": 0.66,
			"ceiling_kind": "wood", "ceiling_tint": Color(0.68, 0.61, 0.50),
			"roof_kind": "wood", "roof_tint": Color(0.68, 0.60, 0.48),
			"foundation_kind": "rock", "foundation_tint": Color(0.78, 0.76, 0.71),
			"partition": false, "partition_kind": "wood", "partition_tint": Color(0.80, 0.74, 0.63),
			"door_x": 0.0, "door_width": 1.5, "door_height": 2.2,
			"front_windows": [[2.05, 0.75, 1.2, 2.0]],
			"back_windows": [],
			"side_windows": [],
			"interior": "woodland", "light_color": Color(1.0, 0.76, 0.50, 1.0), "light_energy": 1.05,
		},
		"church": {
			"width": 10.4, "depth": 18.0, "wall_height": 6.2, "roof_height": 2.8, "roof_style": "gable",
			"wall_kind": "plaster", "wall_tint": Color(0.88, 0.86, 0.80), "wall_scale": 0.82,
			"floor_kind": "cobble", "floor_tint": Color(0.80, 0.78, 0.72), "floor_scale": 0.5,
			"ceiling_kind": "wood", "ceiling_tint": Color(0.64, 0.58, 0.48),
			"roof_kind": "roof", "roof_tint": Color(0.78, 0.80, 0.78),
			"foundation_kind": "rock", "foundation_tint": Color(0.76, 0.74, 0.68),
			"partition": false, "partition_kind": "wood", "partition_tint": Color(0.80, 0.74, 0.63),
			"door_x": 0.0, "door_width": 1.8, "door_height": 2.9,
			"front_windows": [[-3.1, 1.1, 1.3, 3.6], [3.1, 1.1, 1.3, 3.6]],
			"back_windows": [[-2.6, 1.1, 1.2, 3.4], [2.6, 1.1, 1.2, 3.4]],
			"side_windows": [[-4.8, 1.2, 1.4, 3.8], [-1.6, 1.2, 1.4, 3.8], [1.6, 1.2, 1.4, 3.8], [4.8, 1.2, 1.4, 3.8]],
			"interior": "church", "light_color": Color(1.0, 0.80, 0.56, 1.0), "light_energy": 1.9,
			"steeple_back": 2.4, "steeple_width": 4.4, "steeple_height": 11.5,
		},
		"townhouse": {
			"width": 6.8, "depth": 7.2, "wall_height": 3.3, "roof_height": 1.8, "roof_style": "gable",
			"wall_kind": "plaster", "wall_tint": Color(0.94, 0.91, 0.84), "wall_scale": 1.15,
			"floor_kind": "wood", "floor_tint": Color(0.84, 0.78, 0.68), "floor_scale": 0.66,
			"ceiling_kind": "wood", "ceiling_tint": Color(0.70, 0.64, 0.54),
			"roof_kind": "roof", "roof_tint": Color(0.86, 0.86, 0.83),
			"foundation_kind": "rock", "foundation_tint": Color(0.80, 0.78, 0.72),
			"partition": true, "partition_kind": "wood", "partition_tint": Color(0.80, 0.74, 0.63),
			"door_x": 0.0, "door_width": 1.4, "door_height": 2.25,
			"front_windows": [[-2.1, 1.0, 1.05, 2.15], [2.1, 1.0, 1.05, 2.15]],
			"back_windows": [[-1.7, 1.0, 1.05, 2.15], [1.7, 1.0, 1.05, 2.15]],
			"side_windows": [[0.0, 1.0, 1.05, 2.15]],
			"interior": "farmhouse", "light_color": Color(1.0, 0.76, 0.50, 1.0), "light_energy": 1.5,
		},
		"stone_house": {
			"width": 7.8, "depth": 6.2, "wall_height": 3.0, "roof_height": 1.7, "roof_style": "gable",
			"wall_kind": "rock", "wall_tint": Color(0.84, 0.82, 0.76), "wall_scale": 0.5,
			"floor_kind": "wood", "floor_tint": Color(0.84, 0.78, 0.68), "floor_scale": 0.66,
			"ceiling_kind": "wood", "ceiling_tint": Color(0.70, 0.64, 0.54),
			"roof_kind": "roof", "roof_tint": Color(0.84, 0.84, 0.81),
			"foundation_kind": "rock", "foundation_tint": Color(0.78, 0.76, 0.70),
			"partition": true, "partition_kind": "wood", "partition_tint": Color(0.80, 0.74, 0.63),
			"door_x": 0.0, "door_width": 1.4, "door_height": 2.25,
			"front_windows": [[-2.5, 1.05, 1.05, 2.1], [2.5, 1.05, 1.05, 2.1]],
			"back_windows": [[-2.0, 1.0, 1.05, 2.1], [2.0, 1.0, 1.05, 2.1]],
			"side_windows": [[0.0, 1.0, 1.05, 2.1]],
			"interior": "farmhouse", "light_color": Color(1.0, 0.76, 0.50, 1.0), "light_energy": 1.45,
		},
		"casemate": {
			"width": 10.6, "depth": 7.4, "wall_height": 3.1, "roof_height": 0.0, "roof_style": "flat",
			"wall_kind": "concrete", "wall_tint": Color(0.82, 0.82, 0.78), "wall_scale": 0.4,
			"floor_kind": "concrete", "floor_tint": Color(0.76, 0.75, 0.70), "floor_scale": 0.5,
			"ceiling_kind": "concrete", "ceiling_tint": Color(0.74, 0.73, 0.68),
			"roof_kind": "concrete", "roof_tint": Color(0.78, 0.78, 0.73),
			"foundation_kind": "concrete", "foundation_tint": Color(0.72, 0.71, 0.66),
			"partition": false, "partition_kind": "concrete", "partition_tint": Color(0.74, 0.73, 0.68),
			"door_x": 0.0, "door_width": 1.55, "door_height": 2.3,
			"front_windows": [[-3.6, 1.5, 1.05, 1.65], [3.6, 1.5, 1.05, 1.65]],
			"back_windows": [[-2.4, 1.5, 1.05, 1.65], [2.4, 1.5, 1.05, 1.65]],
			"side_windows": [[-1.6, 1.5, 1.1, 1.65], [1.6, 1.5, 1.1, 1.65]],
			"interior": "bunker", "light_color": Color(1.0, 0.78, 0.52, 1.0), "light_energy": 1.25,
		},
		"command_post": {
			"width": 8.0, "depth": 6.2, "wall_height": 3.5, "roof_height": 0.0, "roof_style": "flat",
			"wall_kind": "concrete", "wall_tint": Color(0.80, 0.80, 0.76), "wall_scale": 0.42,
			"floor_kind": "concrete", "floor_tint": Color(0.76, 0.75, 0.70), "floor_scale": 0.5,
			"ceiling_kind": "concrete", "ceiling_tint": Color(0.74, 0.73, 0.68),
			"roof_kind": "concrete", "roof_tint": Color(0.76, 0.76, 0.72),
			"foundation_kind": "concrete", "foundation_tint": Color(0.70, 0.69, 0.64),
			"partition": false, "partition_kind": "concrete", "partition_tint": Color(0.74, 0.73, 0.68),
			"door_x": 0.0, "door_width": 1.5, "door_height": 2.3,
			"front_windows": [[-2.6, 1.4, 1.0, 1.75], [2.6, 1.4, 1.0, 1.75]],
			"back_windows": [[0.0, 1.5, 1.2, 1.8]],
			"side_windows": [[0.0, 1.4, 1.2, 1.8]],
			"interior": "bunker", "light_color": Color(1.0, 0.78, 0.52, 1.0), "light_energy": 1.5,
		},
		"warehouse_large": {
			"width": 17.0, "depth": 9.6, "wall_height": 4.5, "roof_height": 2.1, "roof_style": "gable",
			"wall_kind": "brick", "wall_tint": Color(0.86, 0.82, 0.76), "wall_scale": 0.5,
			"floor_kind": "concrete", "floor_tint": Color(0.80, 0.78, 0.72), "floor_scale": 0.46,
			"ceiling_kind": "wood", "ceiling_tint": Color(0.66, 0.60, 0.50),
			"roof_kind": "metal", "roof_tint": Color(0.80, 0.81, 0.79),
			"foundation_kind": "rock", "foundation_tint": Color(0.78, 0.76, 0.71),
			"partition": false, "partition_kind": "wood", "partition_tint": Color(0.80, 0.74, 0.63),
			"door_x": 0.0, "door_width": 2.6, "door_height": 3.0,
			"front_windows": [[-6.2, 1.7, 1.8, 2.8], [6.2, 1.7, 1.8, 2.8]],
			"back_windows": [[-5.4, 1.4, 1.8, 2.7], [0.0, 1.4, 1.8, 2.7], [5.4, 1.4, 1.8, 2.7]],
			"side_windows": [[-2.2, 1.4, 1.8, 2.7], [2.2, 1.4, 1.8, 2.7]],
			"interior": "warehouse", "light_color": Color(1.0, 0.80, 0.56, 1.0), "light_energy": 1.95,
		},
		"engine_shed": {
			"width": 14.0, "depth": 8.2, "wall_height": 4.3, "roof_height": 2.0, "roof_style": "gable",
			"wall_kind": "brick", "wall_tint": Color(0.84, 0.80, 0.74), "wall_scale": 0.5,
			"floor_kind": "concrete", "floor_tint": Color(0.78, 0.76, 0.70), "floor_scale": 0.48,
			"ceiling_kind": "wood", "ceiling_tint": Color(0.66, 0.60, 0.50),
			"roof_kind": "metal", "roof_tint": Color(0.78, 0.80, 0.78),
			"foundation_kind": "rock", "foundation_tint": Color(0.76, 0.74, 0.69),
			"partition": false, "partition_kind": "wood", "partition_tint": Color(0.80, 0.74, 0.63),
			"door_x": 0.0, "door_width": 3.1, "door_height": 3.2,
			"front_windows": [[-5.0, 1.6, 1.8, 2.8], [5.0, 1.6, 1.8, 2.8]],
			"back_windows": [[-4.2, 1.5, 1.8, 2.7], [4.2, 1.5, 1.8, 2.7]],
			"side_windows": [[-1.8, 1.5, 1.8, 2.7], [1.8, 1.5, 1.8, 2.7]],
			"interior": "warehouse", "light_color": Color(1.0, 0.80, 0.56, 1.0), "light_energy": 1.85,
		},
		"station": {
			"width": 11.4, "depth": 6.4, "wall_height": 3.4, "roof_height": 1.8, "roof_style": "gable",
			"wall_kind": "brick", "wall_tint": Color(0.88, 0.84, 0.78), "wall_scale": 0.5,
			"floor_kind": "wood", "floor_tint": Color(0.82, 0.76, 0.66), "floor_scale": 0.64,
			"ceiling_kind": "wood", "ceiling_tint": Color(0.68, 0.62, 0.52),
			"roof_kind": "roof", "roof_tint": Color(0.80, 0.81, 0.79),
			"foundation_kind": "rock", "foundation_tint": Color(0.78, 0.76, 0.71),
			"partition": false, "partition_kind": "wood", "partition_tint": Color(0.80, 0.74, 0.63),
			"door_x": 0.0, "door_width": 1.7, "door_height": 2.5,
			"front_windows": [[-3.8, 1.15, 1.1, 2.2], [3.8, 1.15, 1.1, 2.2]],
			"back_windows": [[-3.4, 1.15, 1.1, 2.2], [3.4, 1.15, 1.1, 2.2]],
			"side_windows": [[-1.2, 1.1, 1.1, 2.2], [1.2, 1.1, 1.1, 2.2]],
			"interior": "gatehouse", "light_color": Color(1.0, 0.78, 0.52, 1.0), "light_energy": 1.55,
		},
		"stone_farmhouse": {
			"width": 8.8, "depth": 6.6, "wall_height": 2.95, "roof_height": 1.8, "roof_style": "gable",
			"wall_kind": "rock", "wall_tint": Color(0.85, 0.83, 0.77), "wall_scale": 0.48,
			"floor_kind": "wood", "floor_tint": Color(0.86, 0.80, 0.69), "floor_scale": 0.65,
			"ceiling_kind": "wood", "ceiling_tint": Color(0.72, 0.66, 0.56),
			"roof_kind": "roof", "roof_tint": Color(0.86, 0.86, 0.83),
			"foundation_kind": "rock", "foundation_tint": Color(0.78, 0.76, 0.70),
			"partition": true, "partition_kind": "wood", "partition_tint": Color(0.80, 0.74, 0.63),
			"door_x": 0.0, "door_width": 1.45, "door_height": 2.25,
			"front_windows": [[-2.7, 1.1, 1.05, 2.05], [2.7, 1.1, 1.05, 2.05]],
			"back_windows": [[-2.2, 1.05, 1.05, 2.05], [2.2, 1.05, 1.05, 2.05]],
			"side_windows": [[0.0, 1.0, 1.05, 2.05]],
			"interior": "farmhouse", "light_color": Color(1.0, 0.76, 0.50, 1.0), "light_energy": 1.55,
		},
		"barn_large": {
			"width": 13.0, "depth": 8.2, "wall_height": 3.9, "roof_height": 2.1, "roof_style": "gable",
			"wall_kind": "wood", "wall_tint": Color(0.84, 0.78, 0.67), "wall_scale": 0.56,
			"floor_kind": "concrete", "floor_tint": Color(0.80, 0.77, 0.70), "floor_scale": 0.48,
			"ceiling_kind": "wood", "ceiling_tint": Color(0.66, 0.60, 0.50),
			"roof_kind": "metal", "roof_tint": Color(0.82, 0.83, 0.81),
			"foundation_kind": "rock", "foundation_tint": Color(0.76, 0.74, 0.69),
			"partition": false, "partition_kind": "wood", "partition_tint": Color(0.80, 0.74, 0.63),
			"door_x": 0.0, "door_width": 2.6, "door_height": 2.8,
			"front_windows": [[-4.7, 1.15, 1.6, 2.5], [4.7, 1.15, 1.6, 2.5]],
			"back_windows": [[-3.8, 1.15, 1.6, 2.5], [3.8, 1.15, 1.6, 2.5]],
			"side_windows": [[-1.8, 1.1, 1.6, 2.5], [1.8, 1.1, 1.6, 2.5]],
			"interior": "barn", "light_color": Color(1.0, 0.78, 0.54, 1.0), "light_energy": 1.7,
		},
		"orchard_cottage": {
			"width": 6.2, "depth": 5.4, "wall_height": 2.7, "roof_height": 1.5, "roof_style": "gable",
			"wall_kind": "plaster", "wall_tint": Color(0.94, 0.92, 0.86), "wall_scale": 1.2,
			"floor_kind": "wood", "floor_tint": Color(0.84, 0.78, 0.67), "floor_scale": 0.66,
			"ceiling_kind": "wood", "ceiling_tint": Color(0.70, 0.64, 0.54),
			"roof_kind": "roof", "roof_tint": Color(0.85, 0.85, 0.82),
			"foundation_kind": "rock", "foundation_tint": Color(0.80, 0.78, 0.72),
			"partition": true, "partition_kind": "wood", "partition_tint": Color(0.80, 0.74, 0.63),
			"door_x": 0.0, "door_width": 1.35, "door_height": 2.2,
			"front_windows": [[-1.9, 0.9, 1.0, 1.95], [1.9, 0.9, 1.0, 1.95]],
			"back_windows": [[-1.6, 0.9, 1.0, 1.95]],
			"side_windows": [[0.0, 0.85, 1.0, 1.95]],
			"interior": "farmhouse", "light_color": Color(1.0, 0.76, 0.50, 1.0), "light_energy": 1.4,
		},
	}


func _building_types_for_profile(profile: String) -> Array[String]:
	match profile:
		"village":
			return ["church", "townhouse", "townhouse", "stone_house", "farmhouse", "barn_shed", "townhouse", "timber_shed", "stone_ruin", "stone_house", "stone_ruin"]
		"strongpoint":
			return ["casemate", "casemate", "command_post", "bunker_room", "casemate", "bunker_room", "stone_ruin", "timber_shed", "casemate", "stone_ruin"]
		"depot":
			return ["warehouse_large", "station", "warehouse", "engine_shed", "gatehouse", "warehouse_large", "warehouse", "timber_shed", "warehouse", "timber_shed"]
		"farmstead":
			return ["stone_farmhouse", "barn_large", "stone_farmhouse", "barn_shed", "orchard_cottage", "woodland_shed", "orchard_cottage", "barn_shed", "timber_shed", "stone_ruin"]
		_:
			return ["timber_shed", "stone_ruin"]


func _yaw_local_to_world(center: Vector3, yaw: float, lx: float, lz: float) -> Vector3:
	return Vector3(
		center.x + lx * cos(yaw) + lz * sin(yaw),
		0.0,
		center.z - lx * sin(yaw) + lz * cos(yaw)
	)


func _building_avoid_zones(layout: Dictionary) -> Array:
	var zones: Array = _water_avoid_zones(layout)
	zones.append_array(_rail_corridor_zones(layout))
	var hub: Vector3 = (layout.get("crossroads", {}) as Dictionary).get("center", Vector3.ZERO)
	if layout.has("crossroads"):
		zones.append([Vector3(hub.x, 0.0, hub.z), 58.0])
	for raw_hamlet in layout.get("hamlets", []):
		if typeof(raw_hamlet) != TYPE_DICTIONARY:
			continue
		var hamlet_center: Vector3 = (raw_hamlet as Dictionary).get("center", Vector3.ZERO)
		zones.append([Vector3(hamlet_center.x, 0.0, hamlet_center.z), 26.0])
	for raw_site in layout.get("sites", []):
		var site: Dictionary = raw_site
		var center: Vector3 = site.get("center", Vector3.ZERO)
		zones.append([Vector3(center.x, 0.0, center.z), 26.0])
		var staging: Vector3 = site.get("staging_center", center)
		zones.append([Vector3(staging.x, 0.0, staging.z), 14.0])
		for raw_pos in site.get("insertion", []):
			var p: Vector3 = raw_pos
			zones.append([Vector3(p.x, 0.0, p.z), 3.5])
		for raw_pos in site.get("objectives", []):
			var p2: Vector3 = raw_pos
			zones.append([Vector3(p2.x, 0.0, p2.z), 12.0])
		var ext: Vector3 = site.get("extraction", Vector3.ZERO)
		zones.append([Vector3(ext.x, 0.0, ext.z), 10.0])
		for raw_pos in site.get("enemy_spawns", []):
			var p3: Vector3 = raw_pos
			zones.append([Vector3(p3.x, 0.0, p3.z), 3.5])
		for raw_pos in site.get("reinforcement_spawns", []):
			var p4: Vector3 = raw_pos
			zones.append([Vector3(p4.x, 0.0, p4.z), 3.5])
	for raw_garrison in layout.get("garrison_positions", []):
		var gp: Vector3 = raw_garrison
		zones.append([Vector3(gp.x, 0.0, gp.z), 5.0])
	for raw_spawn in layout.get("player_spawns", []):
		var sp: Vector3 = raw_spawn
		zones.append([Vector3(sp.x, 0.0, sp.z), 4.0])
	for raw_obj in layout.get("objective_positions", []):
		var op: Vector3 = raw_obj
		zones.append([Vector3(op.x, 0.0, op.z), 12.0])
	var extract_pos: Vector3 = layout.get("extraction_position", Vector3.ZERO)
	if layout.has("extraction_position"):
		zones.append([Vector3(extract_pos.x, 0.0, extract_pos.z), 10.0])
	for raw_enemy in layout.get("enemy_spawns", []):
		var ep: Vector3 = raw_enemy
		zones.append([Vector3(ep.x, 0.0, ep.z), 3.5])
	for raw_reinf in layout.get("reinforcement_spawns", []):
		var rp: Vector3 = raw_reinf
		zones.append([Vector3(rp.x, 0.0, rp.z), 3.5])
	for raw_zone in _mission_avoid_zones(10.0, 4.0, 3.0, layout):
		zones.append(raw_zone)
	return zones


func _building_ground_fits(pos: Vector3, yaw: float, width: float, depth: float, back_extra: float = 0.0) -> bool:
	var samples: Array[float] = []
	var hw := width * 0.5
	var hd := depth * 0.5
	var locals: Array = [
		Vector2(0.0, 0.0), Vector2(-hw, -hd), Vector2(hw, -hd), Vector2(-hw, hd), Vector2(hw, hd),
		Vector2(0.0, -hd), Vector2(0.0, hd), Vector2(-hw, 0.0), Vector2(hw, 0.0),
		Vector2(0.0, hd + 3.0),
	]
	if back_extra > 0.0:
		locals.append(Vector2(0.0, -(hd + back_extra * 0.5)))
		locals.append(Vector2(0.0, -(hd + back_extra)))
		locals.append(Vector2(-hw * 0.5, -(hd + back_extra)))
		locals.append(Vector2(hw * 0.5, -(hd + back_extra)))
	for local in locals:
		var lv: Vector2 = local
		var wp := _yaw_local_to_world(pos, yaw, lv.x, lv.y)
		samples.append(_terrain_height(wp.x, wp.z))
	var low := samples[0]
	var high := samples[0]
	for value in samples:
		low = minf(low, value)
		high = maxf(high, value)
	return high - low <= 1.6


func _find_building_spot(type: String, spec: Dictionary, site: Dictionary, layout: Dictionary, placed: Array, salt: int, zones: Array, obstacles: Array) -> Dictionary:
	var width := float(spec.get("width", 7.0))
	var depth := float(spec.get("depth", 5.0))
	var back_extra := float(spec.get("steeple_back", 0.0))
	var half_diag := Vector2(width * 0.5, depth * 0.5 + back_extra).length()
	var clear_radius := half_diag + 3.0
	var center: Vector3 = site.get("center", Vector3.ZERO)
	var site_radius := maxf(180.0, float(site.get("radius", 300.0)))
	var band_lo := 0.09
	var band_hi := 0.22
	if salt >= 9:
		band_lo = 0.48
		band_hi = 0.78
	elif salt >= 6:
		band_lo = 0.36
		band_hi = 0.62
	elif salt >= 3:
		band_lo = 0.24
		band_hi = 0.46
	elif salt >= 1:
		band_lo = 0.14
		band_hi = 0.34
	var rings: Array[float] = []
	for r in range(10):
		rings.append(site_radius * (band_lo + (band_hi - band_lo) * float(r) / 9.0))
	var base_angle := fposmod(float(salt) * 1.7 + center.x * 0.013 + center.z * 0.017, TAU)
	for ring in rings:
		for k in range(24):
			var ang := base_angle + float(k) * TAU / 24.0 + float(salt) * 0.11 + float(ring) * 0.019
			var pos := Vector3(center.x + cos(ang) * float(ring), 0.0, center.z + sin(ang) * float(ring))
			if _in_depot_rail_corridor(site, pos):
				continue
			if _road_clearance(pos, layout) < half_diag + 2.4:
				continue
			if _inside_pond(pos.x, pos.z, half_diag + 2.0, layout):
				continue
			if _creek_distance(pos.x, pos.z, layout) < half_diag + 2.5:
				continue
			if _placement_blocked(pos, zones, clear_radius):
				continue
			if _placement_blocked(pos, obstacles, clear_radius):
				continue
			var overlap := false
			for raw_other in placed:
				var other: Dictionary = raw_other as Dictionary
				var other_center: Vector3 = other.get("pos", Vector3.ZERO)
				if Vector2(pos.x - other_center.x, pos.z - other_center.z).length() < clear_radius + float(other.get("clear_radius", 6.0)) + 1.0:
					overlap = true
					break
			if overlap:
				continue
			var yaw := atan2(center.x - pos.x, center.z - pos.z)
			if not _building_ground_fits(pos, yaw, width, depth, back_extra):
				continue
			return {"pos": pos, "yaw": yaw, "clear_radius": clear_radius}
	return {}


func _build_sector_buildings(site: Dictionary, _palette: Dictionary, layout: Dictionary) -> void:
	var profile := str(site.get("profile", "village"))
	var types := _building_types_for_profile(profile)
	var specs := _building_specs()
	var zones := _building_avoid_zones(layout)
	var obstacles := _existing_static_obstacle_zones(layout, true)
	var placed: Array = []
	for i in range(types.size()):
		var type := types[i]
		if not specs.has(type):
			continue
		var spec: Dictionary = specs[type]
		var spot := _find_building_spot(type, spec, site, layout, placed, i, zones, obstacles)
		if spot.is_empty():
			continue
		var record := _build_enterable_building(type, spec, spot["pos"], float(spot["yaw"]), site, profile)
		if record.is_empty():
			continue
		record["clear_radius"] = spot["clear_radius"]
		placed.append(record)
		_enterable_buildings.append(record)


func _add_building_box(body: StaticBody3D, size: Vector3, local_pos: Vector3, mat: Material, yaw: float = 0.0, with_collision: bool = true, cast_shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = local_pos
	mi.rotation.y = yaw
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = STRUCTURE_VISIBILITY_RANGE
	body.add_child(mi)
	if with_collision:
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		col.position = local_pos
		col.rotation.y = yaw
		body.add_child(col)
	return mi


func _add_building_wall(body: StaticBody3D, axis: String, fixed: float, start: float, end: float, y_base: float, height: float, thickness: float, mat: Material, openings: Array) -> int:
	var sorted_ops: Array = openings.duplicate()
	sorted_ops.sort_custom(func(a, b): return float((a as Dictionary)["a"]) < float((b as Dictionary)["b"]))
	var pieces: Array = []
	var cursor := start
	for raw_op in sorted_ops:
		var op: Dictionary = raw_op as Dictionary
		var oa := maxf(start, float(op.get("a", start)))
		var ob := minf(end, float(op.get("b", end)))
		if ob <= cursor + 0.002 or oa >= end - 0.002:
			continue
		oa = maxf(oa, cursor)
		if oa > cursor + 0.002:
			pieces.append([cursor, oa, 0.0, height])
		var sill := maxf(0.0, float(op.get("sill", 0.0)))
		var top := minf(height, float(op.get("top", height)))
		if sill > 0.01:
			pieces.append([oa, ob, 0.0, sill])
		if top < height - 0.01:
			pieces.append([oa, ob, top, height])
		cursor = maxf(cursor, ob)
	if cursor < end - 0.002:
		pieces.append([cursor, end, 0.0, height])
	for raw_piece in pieces:
		var piece: Array = raw_piece as Array
		var a := float(piece[0])
		var b := float(piece[1])
		var y0 := float(piece[2])
		var y1 := float(piece[3])
		if b - a <= 0.005 or y1 - y0 <= 0.005:
			continue
		var mid := (a + b) * 0.5
		var ymid := y_base + (y0 + y1) * 0.5
		if axis == "x":
			_add_building_box(body, Vector3(b - a, y1 - y0, thickness), Vector3(mid, ymid, fixed), mat, 0.0, true)
		else:
			_add_building_box(body, Vector3(thickness, y1 - y0, b - a), Vector3(fixed, ymid, mid), mat, 0.0, true)
	return pieces.size()


func _add_opening_trim(body: StaticBody3D, axis: String, fixed: float, a: float, b: float, sill: float, top: float, y_base: float, thickness: float, mat: Material) -> void:
	var jamb := 0.07
	var depth := thickness + 0.07
	if axis == "x":
		for x in [a - jamb * 0.5, b + jamb * 0.5]:
			_add_building_box(body, Vector3(jamb, top - sill, depth), Vector3(x, y_base + (sill + top) * 0.5, fixed), mat, 0.0, false, false)
		if sill > 0.02:
			_add_building_box(body, Vector3(b - a + jamb * 2.0, jamb, depth + 0.07), Vector3((a + b) * 0.5, y_base + sill - jamb * 0.5, fixed), mat, 0.0, false, false)
		_add_building_box(body, Vector3(b - a + jamb * 2.0, jamb, depth + 0.07), Vector3((a + b) * 0.5, y_base + top + jamb * 0.5, fixed), mat, 0.0, false, false)
	else:
		for z in [a - jamb * 0.5, b + jamb * 0.5]:
			_add_building_box(body, Vector3(depth, top - sill, jamb), Vector3(fixed, y_base + (sill + top) * 0.5, z), mat, 0.0, false, false)
		if sill > 0.02:
			_add_building_box(body, Vector3(depth + 0.07, jamb, b - a + jamb * 2.0), Vector3(fixed, y_base + sill - jamb * 0.5, (a + b) * 0.5), mat, 0.0, false, false)
		_add_building_box(body, Vector3(depth + 0.07, jamb, b - a + jamb * 2.0), Vector3(fixed, y_base + top + jamb * 0.5, (a + b) * 0.5), mat, 0.0, false, false)


func _sanitize_windows(raw_windows: Array, span: float, door_a: float, door_b: float, wall_height: float) -> Array:
	var result: Array = []
	var limit := span * 0.5 - 0.32
	for raw in raw_windows:
		if not (raw is Array) or (raw as Array).size() < 4:
			continue
		var item: Array = raw as Array
		var center := float(item[0])
		var width := float(item[1])
		var sill := clampf(float(item[2]), 0.2, wall_height - 0.5)
		var top := clampf(float(item[3]), sill + 0.3, wall_height - 0.25)
		if width <= 0.2:
			continue
		var a := maxf(-limit, center - width * 0.5)
		var b := minf(limit, center + width * 0.5)
		if b - a < 0.35:
			continue
		if door_b > door_a and a < door_b + 0.18 and b > door_a - 0.18:
			continue
		result.append([(a + b) * 0.5, b - a, sill, top])
	return result


func _add_rotated_building_box(body: StaticBody3D, size: Vector3, local_pos: Vector3, rot_x: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = local_pos
	mi.rotation.x = rot_x
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.visibility_range_end = STRUCTURE_VISIBILITY_RANGE
	body.add_child(mi)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	col.position = local_pos
	col.rotation.x = rot_x
	body.add_child(col)


func _build_enterable_building(type: String, spec: Dictionary, pos: Vector3, yaw: float, site: Dictionary, profile: String) -> Dictionary:
	var width := float(spec.get("width", 7.0))
	var depth := float(spec.get("depth", 5.0))
	var wall_height := float(spec.get("wall_height", 2.8))
	var roof_height := float(spec.get("roof_height", 1.4))
	var hw := width * 0.5
	var hd := depth * 0.5
	var door_x := float(spec.get("door_x", 0.0))
	var door_width := float(spec.get("door_width", ENV_BUILDING_DOOR_WIDTH))
	var door_height := float(spec.get("door_height", ENV_BUILDING_DOOR_HEIGHT))
	var partial_roof := bool(spec.get("partial_roof", false))
	var open_front := bool(spec.get("open_front", false))
	# Sample the graded site pad so the floor sits above the terrain and a ramp
	# meets grade at the doorway.
	var max_ground := -100000.0
	for local in [
		Vector2(0.0, 0.0), Vector2(-hw, -hd), Vector2(hw, -hd), Vector2(-hw, hd), Vector2(hw, hd),
		Vector2(-hw, 0.0), Vector2(hw, 0.0), Vector2(0.0, -hd), Vector2(0.0, hd),
		Vector2(door_x, hd + 3.2),
	]:
		var lv: Vector2 = local
		var wp := _yaw_local_to_world(pos, yaw, lv.x, lv.y)
		max_ground = maxf(max_ground, _terrain_height(wp.x, wp.z))
	var floor_world_y := max_ground + 0.10
	var body := StaticBody3D.new()
	var site_id := str(site.get("id", "site"))
	body.name = "EnvBuilding_%s_%s_%d" % [site_id, type, _building_sequence]
	_building_sequence += 1
	body.position = Vector3(pos.x, _terrain_height(pos.x, pos.z), pos.z)
	body.rotation.y = yaw
	body.collision_layer = 1
	body.collision_mask = 1
	add_child(body)
	var y_base := floor_world_y - body.position.y

	var wall_mat := _triplanar_environment_material(str(spec.get("wall_kind", "plaster")), spec.get("wall_tint", Color(0.9, 0.88, 0.82)), float(spec.get("wall_scale", 0.48)), 0.95)
	var floor_mat := _triplanar_environment_material(str(spec.get("floor_kind", "wood")), spec.get("floor_tint", Color(0.84, 0.78, 0.68)), float(spec.get("floor_scale", 0.62)), 0.9)
	var ceiling_mat := _triplanar_environment_material(str(spec.get("ceiling_kind", "wood")), spec.get("ceiling_tint", Color(0.72, 0.66, 0.56)), 0.62, 0.93)
	var roof_mat := _triplanar_environment_material(str(spec.get("roof_kind", "roof")), spec.get("roof_tint", Color(0.86, 0.86, 0.84)), 0.66, 0.86, 0.06)
	var foundation_mat := _triplanar_environment_material(str(spec.get("foundation_kind", "rock")), spec.get("foundation_tint", Color(0.8, 0.78, 0.74)), 0.5, 0.96)
	var trim_mat := _triplanar_environment_material("wood", Color(0.76, 0.70, 0.60), 0.85, 0.9)
	var partition_mat := _triplanar_environment_material(str(spec.get("partition_kind", "wood")), spec.get("partition_tint", Color(0.80, 0.74, 0.63)), 0.62, 0.92)

	# Foundation skirt and floor slab (top at y_base) with real floor collision.
	_add_building_box(body, Vector3(width + 0.3, 1.5, depth + 0.3), Vector3(0.0, y_base - 0.89, 0.0), foundation_mat, 0.0, false, false)
	_add_building_box(body, Vector3(width + 0.44, 0.28, depth + 0.44), Vector3(0.0, y_base - 0.14, 0.0), floor_mat, 0.0, true, false)

	var window_count := 0
	var thick := ENV_BUILDING_WALL_THICKNESS
	var door_a := door_x - door_width * 0.5
	var door_b := door_x + door_width * 0.5
	# Front wall (+Z) with doorway and windows, or open front posts for sheds.
	if open_front:
		for side in [-1.0, 1.0]:
			_add_building_box(body, Vector3(0.26, wall_height, 0.26), Vector3(float(side) * (hw - 0.16), y_base + wall_height * 0.5, hd - 0.15), trim_mat, 0.0, true)
		_add_building_box(body, Vector3(width, 0.34, 0.26), Vector3(0.0, y_base + wall_height - 0.17, hd - 0.15), trim_mat, 0.0, true)
	else:
		var front_ops: Array = [{"a": door_a, "b": door_b, "sill": 0.0, "top": door_height}]
		_add_opening_trim(body, "x", hd, door_a, door_b, 0.0, door_height, y_base, thick, trim_mat)
		var front_windows := _sanitize_windows(spec.get("front_windows", []), width, door_a, door_b, wall_height)
		for raw_win in front_windows:
			var win: Array = raw_win as Array
			var wa := float(win[0]) - float(win[1]) * 0.5
			var wb := float(win[0]) + float(win[1]) * 0.5
			front_ops.append({"a": wa, "b": wb, "sill": float(win[2]), "top": float(win[3])})
			_add_opening_trim(body, "x", hd, wa, wb, float(win[2]), float(win[3]), y_base, thick, trim_mat)
			window_count += 1
		_add_building_wall(body, "x", hd, -hw, hw, y_base, wall_height, thick, wall_mat, front_ops)
	# Back wall (-Z).
	var back_ops: Array = []
	for raw_win in _sanitize_windows(spec.get("back_windows", []), width, 1.0, -1.0, wall_height):
		var win2: Array = raw_win as Array
		var ba := float(win2[0]) - float(win2[1]) * 0.5
		var bb := float(win2[0]) + float(win2[1]) * 0.5
		back_ops.append({"a": ba, "b": bb, "sill": float(win2[2]), "top": float(win2[3])})
		_add_opening_trim(body, "x", -hd, ba, bb, float(win2[2]), float(win2[3]), y_base, thick, trim_mat)
		window_count += 1
	_add_building_wall(body, "x", -hd, -hw, hw, y_base, wall_height, thick, wall_mat, back_ops)
	# Side walls (+/-X).
	for side_sign in [-1.0, 1.0]:
		var fixed_x := float(side_sign) * hw
		var side_ops: Array = []
		for raw_win in _sanitize_windows(spec.get("side_windows", []), depth, 1.0, -1.0, wall_height):
			var win3: Array = raw_win as Array
			var sa := float(win3[0]) - float(win3[1]) * 0.5
			var sb := float(win3[0]) + float(win3[1]) * 0.5
			side_ops.append({"a": sa, "b": sb, "sill": float(win3[2]), "top": float(win3[3])})
			_add_opening_trim(body, "z", fixed_x, sa, sb, float(win3[2]), float(win3[3]), y_base, thick, trim_mat)
			window_count += 1
		_add_building_wall(body, "z", fixed_x, -hd, hd, y_base, wall_height, thick, wall_mat, side_ops)

	# Optional interior partition (two-room farmhouse) with a passable door.
	var partition := bool(spec.get("partition", false))
	var split_z := -0.2
	if partition:
		var part_thick := 0.14
		var p_start := -hw + 0.22
		var p_end := hw - 0.22
		var inner_door_w := 1.32
		var inner_door_h := minf(2.15, wall_height - 0.35)
		var inner_a := -inner_door_w * 0.5
		var inner_b := inner_door_w * 0.5
		_add_building_wall(body, "x", split_z, p_start, p_end, y_base, wall_height, part_thick, partition_mat, [{"a": inner_a, "b": inner_b, "sill": 0.0, "top": inner_door_h}])
		_add_opening_trim(body, "x", split_z, inner_a, inner_b, 0.0, inner_door_h, y_base, part_thick, trim_mat)

	# Ceiling + roof.
	if str(spec.get("roof_style", "gable")) == "flat":
		_add_building_box(body, Vector3(width + 0.5, 0.26, depth + 0.5), Vector3(0.0, y_base + wall_height + 0.13, 0.0), roof_mat, 0.0, true)
		_add_building_box(body, Vector3(width - 0.14, 0.08, depth - 0.14), Vector3(0.0, y_base + wall_height - 0.04, 0.0), ceiling_mat, 0.0, false, false)
	else:
		var cover_ratio := 0.62 if partial_roof else 1.0
		var roof_depth := (depth + 0.8) * cover_ratio
		var roof_center_z := (-hd * 0.38) if partial_roof else 0.0
		var prism := PrismMesh.new()
		prism.size = Vector3(width + 0.8, roof_height, roof_depth)
		var roof_mi := MeshInstance3D.new()
		roof_mi.name = "Roof"
		roof_mi.mesh = prism
		roof_mi.material_override = roof_mat
		roof_mi.position = Vector3(0.0, y_base + wall_height + 0.10 + roof_height * 0.5, roof_center_z)
		roof_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		roof_mi.visibility_range_end = STRUCTURE_VISIBILITY_RANGE
		body.add_child(roof_mi)
		var ceil_depth := depth * cover_ratio
		var ceil_center_z := (-hd * 0.38) if partial_roof else 0.0
		_add_building_box(body, Vector3(width + 0.4, 0.24, ceil_depth + 0.3 if not partial_roof else ceil_depth), Vector3(0.0, y_base + wall_height + 0.12, ceil_center_z), ceiling_mat, 0.0, true, false)
		if not partial_roof:
			_add_building_box(body, Vector3(width - 0.14, 0.08, depth - 0.14), Vector3(0.0, y_base + wall_height - 0.04, 0.0), ceiling_mat, 0.0, false, false)

	# Optional stone bell tower and spire attached to the rear gable (church landmark).
	var steeple_back := float(spec.get("steeple_back", 0.0))
	if steeple_back > 0.0:
		var tower_w := float(spec.get("steeple_width", 4.4))
		var steeple_height := float(spec.get("steeple_height", 11.0))
		var roof_ridge := y_base + wall_height + roof_height
		var tower_top := roof_ridge + 2.2
		var tower_bottom := y_base - 1.4
		var tower_h := tower_top - tower_bottom
		var tower_z := -hd - steeple_back * 0.5 + 0.08
		_add_building_box(body, Vector3(tower_w, tower_h, steeple_back + 0.16), Vector3(0.0, (tower_top + tower_bottom) * 0.5, tower_z), wall_mat, 0.0, true, true)
		_add_building_box(body, Vector3(tower_w + 0.34, 0.34, steeple_back + 0.5), Vector3(0.0, tower_bottom + 0.62, tower_z), foundation_mat, 0.0, false, false)
		_add_building_box(body, Vector3(tower_w + 0.28, 0.26, steeple_back + 0.44), Vector3(0.0, tower_top + 0.13, tower_z), foundation_mat, 0.0, false, false)
		var dark_mat := _triplanar_environment_material("concrete", Color(0.10, 0.10, 0.09, 1.0), 0.5, 0.95)
		var belfry_y := tower_top - 1.55
		for side in [-1.0, 1.0]:
			_add_building_box(body, Vector3(tower_w * 0.44, 1.7, 0.06), Vector3(0.0, belfry_y, tower_z + float(side) * (steeple_back * 0.5 + 0.085)), dark_mat, 0.0, false, false)
			_add_building_box(body, Vector3(0.06, 1.7, (steeple_back + 0.16) * 0.5), Vector3(float(side) * (tower_w * 0.5 + 0.005), belfry_y, tower_z), dark_mat, 0.0, false, false)
		var spire_h := maxf(3.2, steeple_height - 6.3)
		var spire := MeshInstance3D.new()
		spire.name = "SteepleSpire"
		var spire_mesh := CylinderMesh.new()
		spire_mesh.top_radius = 0.06
		spire_mesh.bottom_radius = tower_w * 0.78
		spire_mesh.height = spire_h
		spire_mesh.radial_segments = 4
		spire_mesh.rings = 1
		spire.mesh = spire_mesh
		spire.material_override = roof_mat
		spire.position = Vector3(0.0, tower_top + 0.24 + spire_h * 0.5, tower_z)
		spire.rotation_degrees = Vector3(0.0, 45.0, 0.0)
		spire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		spire.visibility_range_end = STRUCTURE_VISIBILITY_RANGE
		body.add_child(spire)
		var cross_mat := _shared_material(Color(0.20, 0.19, 0.17, 1.0), 0.7)
		_add_building_box(body, Vector3(0.10, 1.15, 0.10), Vector3(0.0, tower_top + 0.24 + spire_h + 0.42, tower_z), cross_mat, 0.0, false, false)
		_add_building_box(body, Vector3(0.56, 0.10, 0.10), Vector3(0.0, tower_top + 0.24 + spire_h + 0.58, tower_z), cross_mat, 0.0, false, false)

	# Walkable ramp from the doorway threshold down to the terrain.
	var ramp_z0 := hd + 0.18
	var ramp_guess := _yaw_local_to_world(pos, yaw, door_x, ramp_z0 + 2.4)
	var guess_ground := _terrain_height(ramp_guess.x, ramp_guess.z) - body.position.y
	var guess_drop := maxf(0.0, y_base - guess_ground)
	var ramp_len := clampf(1.8 + guess_drop * 2.2, 2.0, 4.2)
	var ramp_end := _yaw_local_to_world(pos, yaw, door_x, ramp_z0 + ramp_len)
	var ramp_ground := _terrain_height(ramp_end.x, ramp_end.z) - body.position.y
	var ramp_drop := maxf(0.0, y_base - ramp_ground)
	ramp_len = clampf(1.8 + ramp_drop * 2.2, 2.0, 4.4)
	ramp_end = _yaw_local_to_world(pos, yaw, door_x, ramp_z0 + ramp_len)
	ramp_ground = _terrain_height(ramp_end.x, ramp_end.z) - body.position.y
	ramp_drop = maxf(0.02, y_base - ramp_ground)
	var ramp_angle := atan2(ramp_drop, ramp_len)
	var ramp_size := Vector3(door_width + 0.55, 0.16, sqrt(ramp_len * ramp_len + ramp_drop * ramp_drop) + 0.12)
	var ramp_mid_z := ramp_z0 + ramp_len * 0.5
	var ramp_center := Vector3(
		door_x,
		(y_base + ramp_ground) * 0.5 - 0.08 * cos(ramp_angle),
		ramp_mid_z - 0.08 * sin(ramp_angle)
	)
	var ramp_mat := _triplanar_environment_material(str(spec.get("foundation_kind", "rock")), spec.get("foundation_tint", Color(0.8, 0.78, 0.74)), 0.5, 0.95)
	_add_rotated_building_box(body, ramp_size, ramp_center, ramp_angle, ramp_mat)

	# Hanging lamp + practical interior light so rooms are readable from inside.
	var light := OmniLight3D.new()
	light.name = "InteriorLight"
	light.position = Vector3(0.0, y_base + minf(wall_height - 0.45, 2.35), 0.0)
	light.light_color = spec.get("light_color", Color(1.0, 0.76, 0.50, 1.0))
	light.light_energy = float(spec.get("light_energy", 1.4))
	light.omni_range = maxf(width, depth) * 0.72 + 2.2
	light.omni_attenuation = 1.15
	light.shadow_enabled = false
	body.add_child(light)
	_flicker_lights.append({
		"light": light,
		"base_energy": light.light_energy,
		"phase": 0.0,
		"speed": 0.0,
		"range": light.omni_range,
		"steady": true,
	})
	var lamp_mat := StandardMaterial3D.new()
	lamp_mat.albedo_color = Color(0.24, 0.21, 0.17, 1.0)
	lamp_mat.metallic = 0.45
	lamp_mat.roughness = 0.6
	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = Color(1.0, 0.78, 0.48, 1.0)
	glow_mat.emission_enabled = true
	glow_mat.emission = Color(1.0, 0.72, 0.40, 1.0)
	glow_mat.emission_energy_multiplier = 1.1
	_add_building_box(body, Vector3(0.03, 0.55, 0.03), Vector3(0.0, y_base + wall_height - 0.32, 0.0), lamp_mat, 0.0, false, false)
	_add_building_box(body, Vector3(0.26, 0.12, 0.26), Vector3(0.0, y_base + wall_height - 0.63, 0.0), lamp_mat, 0.0, false, false)
	_add_building_box(body, Vector3(0.15, 0.2, 0.15), Vector3(0.0, y_base + wall_height - 0.78, 0.0), glow_mat, 0.0, false, false)

	var furniture_count := _populate_building_interior(body, str(spec.get("interior", "shed")), width, depth, wall_height, y_base, split_z, partition)

	var collision_shapes := 0
	for sub in body.get_children():
		if sub is CollisionShape3D:
			collision_shapes += 1
	var door_world := _yaw_local_to_world(pos, yaw, door_x, hd + 0.1)
	var outside_world := _yaw_local_to_world(pos, yaw, door_x, hd + ramp_z0 - hd + ramp_len + 0.9)
	var interior_world := _yaw_local_to_world(pos, yaw, 0.0, (split_z + hd) * 0.5 if partition else hd * 0.42)
	var back_world := _yaw_local_to_world(pos, yaw, 0.0, (split_z - hd) * 0.5) if partition else interior_world
	return {
		"name": str(body.name),
		"type": type,
		"site_id": site_id,
		"profile": profile,
		"body": body,
		"pos": pos,
		"yaw": yaw,
		"width": width,
		"depth": depth,
		"wall_height": wall_height,
		"floor_y": floor_world_y,
		"door_local_x": door_x,
		"door_width": door_width,
		"door_height": door_height,
		"door_world": door_world,
		"outside_world": outside_world,
		"interior_world": interior_world,
		"back_room_world": back_world,
		"ramp_len": ramp_len,
		"window_count": window_count,
		"rooms": 2 if partition else 1,
		"has_light": true,
		"collision_shapes": collision_shapes,
		"furniture_count": furniture_count,
	}


func _rotate_local_offset(offset: Vector3, yaw: float) -> Vector3:
	return Vector3(
		offset.x * cos(yaw) + offset.z * sin(yaw),
		offset.y,
		-offset.x * sin(yaw) + offset.z * cos(yaw)
	)


func _add_furniture_collider(body: StaticBody3D, size: Vector3, center: Vector3, yaw: float = 0.0) -> void:
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	col.position = center
	col.rotation.y = yaw
	body.add_child(col)


func _add_interior_table(body: StaticBody3D, floor_y: float, cx: float, cz: float, yaw_deg: float, wood_mat: Material) -> void:
	var yaw := deg_to_rad(yaw_deg)
	var top_size := Vector3(1.55, 0.07, 0.82)
	var top_h := 0.78
	_add_building_box(body, top_size, Vector3(cx, floor_y + top_h - 0.035, cz), wood_mat, yaw, false, false)
	for raw_off in [[-0.66, -0.32], [0.66, -0.32], [-0.66, 0.32], [0.66, 0.32]]:
		var off: Array = raw_off as Array
		var local := _rotate_local_offset(Vector3(float(off[0]), 0.0, float(off[1])), yaw)
		_add_building_box(body, Vector3(0.09, top_h - 0.07, 0.09), Vector3(cx + local.x, floor_y + (top_h - 0.07) * 0.5, cz + local.z), wood_mat, yaw, false, false)
	for raw_stretcher in [[0.0, -0.32], [0.0, 0.32]]:
		var st: Array = raw_stretcher as Array
		var local_st := _rotate_local_offset(Vector3(float(st[0]), 0.0, float(st[1])), yaw)
		_add_building_box(body, Vector3(1.24, 0.05, 0.05), Vector3(cx + local_st.x, floor_y + 0.24, cz + local_st.z), wood_mat, yaw, false, false)
	_add_furniture_collider(body, Vector3(1.55, top_h, 0.82), Vector3(cx, floor_y + top_h * 0.5, cz), yaw)


func _add_interior_bench(body: StaticBody3D, floor_y: float, cx: float, cz: float, yaw_deg: float, wood_mat: Material) -> void:
	var yaw := deg_to_rad(yaw_deg)
	_add_building_box(body, Vector3(1.4, 0.06, 0.38), Vector3(cx, floor_y + 0.42, cz), wood_mat, yaw, false, false)
	for raw_off in [[-0.58, -0.13], [0.58, -0.13], [-0.58, 0.13], [0.58, 0.13]]:
		var off: Array = raw_off as Array
		var local := _rotate_local_offset(Vector3(float(off[0]), 0.0, float(off[1])), yaw)
		_add_building_box(body, Vector3(0.07, 0.39, 0.07), Vector3(cx + local.x, floor_y + 0.195, cz + local.z), wood_mat, yaw, false, false)
	_add_furniture_collider(body, Vector3(1.4, 0.45, 0.38), Vector3(cx, floor_y + 0.225, cz), yaw)


func _add_interior_shelf(body: StaticBody3D, floor_y: float, cx: float, cz: float, yaw_deg: float, wood_mat: Material, height: float = 1.85) -> void:
	var yaw := deg_to_rad(yaw_deg)
	var width := 1.55
	var depth := 0.36
	for raw_side in [-1.0, 1.0]:
		var local := _rotate_local_offset(Vector3(float(raw_side) * (width * 0.5 - 0.03), 0.0, 0.0), yaw)
		_add_building_box(body, Vector3(0.06, height, depth), Vector3(cx + local.x, floor_y + height * 0.5, cz + local.z), wood_mat, yaw, false, false)
	var back_local := _rotate_local_offset(Vector3(0.0, 0.0, -depth * 0.5 + 0.02), yaw)
	_add_building_box(body, Vector3(width, height, 0.04), Vector3(cx + back_local.x, floor_y + height * 0.5, cz + back_local.z), wood_mat, yaw, false, false)
	for shelf_h in [0.12, 0.58, 1.02, 1.46]:
		_add_building_box(body, Vector3(width - 0.1, 0.045, depth - 0.04), Vector3(cx, floor_y + float(shelf_h), cz), wood_mat, yaw, false, false)
	_add_furniture_collider(body, Vector3(width, height, depth), Vector3(cx, floor_y + height * 0.5, cz), yaw)


func _add_interior_bunk(body: StaticBody3D, floor_y: float, cx: float, cz: float, yaw_deg: float, wood_mat: Material, canvas_mat: Material) -> void:
	var yaw := deg_to_rad(yaw_deg)
	var length := 2.0
	var width := 0.86
	var deck_h := 0.42
	for raw_off in [[-0.94, -0.37], [0.94, -0.37], [-0.94, 0.37], [0.94, 0.37]]:
		var off: Array = raw_off as Array
		var local := _rotate_local_offset(Vector3(float(off[0]), 0.0, float(off[1])), yaw)
		_add_building_box(body, Vector3(0.08, 0.72, 0.08), Vector3(cx + local.x, floor_y + 0.36, cz + local.z), wood_mat, yaw, false, false)
	for z_side in [-0.37, 0.37]:
		var local_rail := _rotate_local_offset(Vector3(0.0, 0.0, float(z_side)), yaw)
		_add_building_box(body, Vector3(length - 0.12, 0.1, 0.05), Vector3(cx + local_rail.x, floor_y + deck_h, cz + local_rail.z), wood_mat, yaw, false, false)
	_add_building_box(body, Vector3(length - 0.14, 0.16, width - 0.14), Vector3(cx, floor_y + deck_h + 0.13, cz), canvas_mat, yaw, false, false)
	var blanket_local := _rotate_local_offset(Vector3(-0.35, 0.0, 0.0), yaw)
	_add_building_box(body, Vector3(length * 0.48, 0.06, width - 0.16), Vector3(cx + blanket_local.x, floor_y + deck_h + 0.235, cz + blanket_local.z), canvas_mat, yaw, false, false)
	var pillow_local := _rotate_local_offset(Vector3(0.74, 0.0, 0.0), yaw)
	_add_building_box(body, Vector3(0.34, 0.09, width - 0.24), Vector3(cx + pillow_local.x, floor_y + deck_h + 0.255, cz + pillow_local.z), canvas_mat, yaw, false, false)
	_add_furniture_collider(body, Vector3(length, 0.62, width), Vector3(cx, floor_y + 0.31, cz), yaw)


func _add_interior_stove(body: StaticBody3D, floor_y: float, cx: float, cz: float, yaw_deg: float, metal_mat: Material, wall_height: float) -> void:
	var yaw := deg_to_rad(yaw_deg)
	_add_building_box(body, Vector3(0.64, 0.66, 0.54), Vector3(cx, floor_y + 0.45, cz), metal_mat, yaw, false, false)
	_add_building_box(body, Vector3(0.74, 0.06, 0.62), Vector3(cx, floor_y + 0.80, cz), metal_mat, yaw, false, false)
	for raw_foot in [[-0.25, -0.2], [0.25, -0.2], [-0.25, 0.2], [0.25, 0.2]]:
		var foot: Array = raw_foot as Array
		var local := _rotate_local_offset(Vector3(float(foot[0]), 0.0, float(foot[1])), yaw)
		_add_building_box(body, Vector3(0.08, 0.14, 0.08), Vector3(cx + local.x, floor_y + 0.07, cz + local.z), metal_mat, yaw, false, false)
	var door_local := _rotate_local_offset(Vector3(0.0, 0.0, 0.275), yaw)
	_add_building_box(body, Vector3(0.34, 0.32, 0.03), Vector3(cx + door_local.x, floor_y + 0.47, cz + door_local.z), metal_mat, yaw, false, false)
	var flue_h := maxf(0.4, wall_height - 0.92)
	var flue := MeshInstance3D.new()
	var flue_mesh := CylinderMesh.new()
	flue_mesh.top_radius = 0.065
	flue_mesh.bottom_radius = 0.075
	flue_mesh.height = flue_h
	flue_mesh.radial_segments = 10
	flue.mesh = flue_mesh
	flue.material_override = metal_mat
	flue.position = Vector3(cx, floor_y + 0.84 + flue_h * 0.5, cz)
	flue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flue.visibility_range_end = STRUCTURE_VISIBILITY_RANGE
	body.add_child(flue)
	_add_furniture_collider(body, Vector3(0.72, 0.84, 0.62), Vector3(cx, floor_y + 0.42, cz), yaw)


func _add_hay_bale(body: StaticBody3D, base_y: float, cx: float, cz: float, yaw_deg: float, hay_mat: Material) -> void:
	var yaw := deg_to_rad(yaw_deg)
	_add_building_box(body, Vector3(1.15, 0.52, 0.62), Vector3(cx, base_y + 0.26, cz), hay_mat, yaw, true, false)


func _add_interior_model(body: StaticBody3D, floor_y: float, model_id: String, lx: float, lz: float, yaw_deg: float, scale_f: float = 1.0, with_collision: bool = true) -> bool:
	var mesh: ArrayMesh = WorldAssetLibraryScript.model_mesh(model_id)
	if mesh == null:
		return false
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = Vector3(lx, floor_y, lz)
	mi.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	mi.scale = Vector3(scale_f, scale_f, scale_f)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.visibility_range_end = STRUCTURE_VISIBILITY_RANGE
	body.add_child(mi)
	if not with_collision:
		return true
	var collider_type: String = WorldAssetLibraryScript.model_collider_type(model_id)
	if collider_type == "none":
		return true
	var aabb := mesh.get_aabb()
	var col := CollisionShape3D.new()
	if collider_type == "cylinder":
		var cyl := CylinderShape3D.new()
		cyl.radius = maxf(0.16, maxf(aabb.size.x, aabb.size.z) * 0.5 * 0.92 * scale_f)
		cyl.height = maxf(0.22, aabb.size.y * 0.92 * scale_f)
		col.shape = cyl
		col.position = Vector3(lx, floor_y + cyl.height * 0.5, lz)
	else:
		var shape := BoxShape3D.new()
		shape.size = Vector3(maxf(0.16, aabb.size.x * 0.86 * scale_f), maxf(0.16, aabb.size.y * 0.92 * scale_f), maxf(0.16, aabb.size.z * 0.86 * scale_f))
		col.shape = shape
		col.position = Vector3(lx, floor_y + shape.size.y * 0.5, lz)
		col.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	body.add_child(col)
	return true


func _populate_building_interior(body: StaticBody3D, interior: String, width: float, depth: float, wall_height: float, y_base: float, split_z: float, partition: bool) -> int:
	var hw := width * 0.5
	var hd := depth * 0.5
	var wood_mat := _triplanar_environment_material("wood", Color(0.80, 0.73, 0.61), 0.72, 0.9)
	var dark_wood_mat := _triplanar_environment_material("wood", Color(0.70, 0.64, 0.54), 0.74, 0.92)
	var canvas_mat := _triplanar_environment_material("fabric", Color(0.74, 0.70, 0.60), 0.85, 0.96)
	var hay_mat := _triplanar_environment_material("fabric", Color(0.74, 0.63, 0.40), 0.9, 0.96)
	var metal_mat := _triplanar_environment_material("metal", Color(0.70, 0.70, 0.68), 0.9, 0.78, 0.35)
	var count := 0
	match interior:
		"farmhouse":
			var tx := -hw + 1.25
			var tz := hd * 0.42
			_add_interior_table(body, y_base, tx, tz, 0.0, wood_mat)
			_add_interior_bench(body, y_base, tx, tz - 0.82, 0.0, wood_mat)
			_add_interior_shelf(body, y_base, hw - 0.55, 0.45, 90.0, wood_mat)
			_add_interior_stove(body, y_base, hw - 1.35, hd - 0.95, 0.0, metal_mat, wall_height)
			count += 4
			if _add_interior_model(body, y_base, "wine_barrel_01", -hw + 0.55, hd - 0.62, 20.0, 0.82):
				count += 1
			if _add_interior_model(body, y_base, "ammo_box", -hw + 0.72, 0.28, 35.0, 0.82):
				count += 1
			if _add_interior_model(body, y_base + 0.80, "Lantern_01", tx, tz, 0.0, 0.8, false):
				count += 1
			if _add_interior_model(body, y_base, "wooden_crate_02", hw - 0.85, -0.05, 15.0, 0.9):
				count += 1
			_add_interior_bunk(body, y_base, -hw + 1.05, -hd + 1.42, 0.0, wood_mat, canvas_mat)
			_add_interior_bunk(body, y_base, hw - 1.05, -hd + 1.42, 180.0, wood_mat, canvas_mat)
			_add_interior_shelf(body, y_base, 0.0, -hd + 0.30, 0.0, dark_wood_mat)
			count += 3
			if _add_interior_model(body, y_base, "wine_barrel_01", -hw + 0.55, -hd + 0.55, -15.0, 0.85):
				count += 1
			if _add_interior_model(body, y_base, "ammo_box", hw - 0.62, -hd + 0.52, 12.0, 0.9):
				count += 1
		"barn":
			if _add_interior_model(body, y_base, "wooden_crate_02", -hw + 1.25, -hd + 1.15, 90.0, 0.98):
				count += 1
			if _add_interior_model(body, y_base, "wooden_crate_02", hw - 1.25, -hd + 1.15, 90.0, 0.98):
				count += 1
			if _add_interior_model(body, y_base, "old_military_crate", -hw + 1.25, hd - 1.15, 0.0, 0.98):
				count += 1
			if _add_interior_model(body, y_base, "old_military_crate", hw - 1.25, hd - 1.15, 0.0, 0.98):
				count += 1
			if _add_interior_model(body, y_base, "wine_barrel_01", hw - 0.95, 0.35, 12.0, 1.0):
				count += 1
			if _add_interior_model(body, y_base, "wine_barrel_01", hw - 0.92, -0.5, -25.0, 0.94):
				count += 1
			_add_hay_bale(body, y_base, -hw + 1.05, 0.35, 90.0, hay_mat)
			_add_hay_bale(body, y_base, -hw + 1.05, -0.38, 90.0, hay_mat)
			_add_hay_bale(body, y_base + 0.52, -hw + 1.05, -0.02, 88.0, hay_mat)
			count += 3
			if _add_interior_model(body, y_base, "wooden_ladder", hw - 0.75, -hd + 0.6, 78.0, 0.92, false):
				count += 1
			if _add_interior_model(body, y_base, "ammo_box", -hw + 2.6, hd - 0.95, -18.0, 0.9):
				count += 1
		"warehouse":
			for shelf_i in range(3):
				var shelf_z := -hd + 1.55 + float(shelf_i) * 2.2
				if shelf_z < hd - 1.4:
					_add_interior_shelf(body, y_base, -hw + 0.58, shelf_z, 90.0, wood_mat, 2.1)
					_add_interior_shelf(body, y_base, hw - 0.58, shelf_z, -90.0, wood_mat, 2.1)
					count += 2
			if _add_interior_model(body, y_base, "wooden_crate_02", -hw + 2.0, -hd + 1.05, 90.0, 0.98):
				count += 1
			if _add_interior_model(body, y_base, "wooden_crate_02", hw - 2.0, -hd + 1.05, 90.0, 0.98):
				count += 1
			if _add_interior_model(body, y_base, "old_military_crate", hw - 2.0, hd - 1.25, 0.0, 0.98):
				count += 1
			if _add_interior_model(body, y_base, "wine_barrel_01", hw - 0.85, hd - 0.95, 18.0, 0.95):
				count += 1
			if _add_interior_model(body, y_base, "wine_barrel_01", -hw + 0.85, hd - 0.95, -14.0, 0.95):
				count += 1
			if _add_interior_model(body, y_base, "ammo_box", -hw + 2.1, hd - 1.05, 22.0, 0.95):
				count += 1
			if _add_interior_model(body, y_base, "wooden_ladder", hw - 0.72, 0.15, 70.0, 1.0, false):
				count += 1
			if _add_interior_model(body, y_base, "ammo_box", hw - 3.4, -hd + 1.9, -12.0, 0.9):
				count += 1
		"gatehouse":
			var gx := -hw + 1.25
			_add_interior_table(body, y_base, gx, hd * 0.28, 0.0, wood_mat)
			_add_interior_bench(body, y_base, gx, hd * 0.28 - 0.75, 0.0, wood_mat)
			_add_interior_shelf(body, y_base, hw * 0.62, 0.65, 90.0, wood_mat)
			count += 3
			if _add_interior_model(body, y_base, "wine_barrel_01", hw - 0.85, -hd + 0.85, 15.0, 0.88):
				count += 1
			if _add_interior_model(body, y_base, "ammo_box", -hw + 0.85, -hd + 0.82, -20.0, 0.95):
				count += 1
			if _add_interior_model(body, y_base, "ammo_box", -hw + 1.6, 0.7, 10.0, 0.85, false):
				count += 1
			if _add_interior_model(body, y_base, "old_military_crate", hw - 1.2, hd - 1.0, 12.0, 0.95):
				count += 1
			if _add_interior_model(body, y_base + 0.78, "Lantern_01", gx, hd * 0.28 + 0.2, 0.0, 0.75, false):
				count += 1
		"bunker":
			_add_interior_bench(body, y_base, -hw + 1.02, -0.35, 90.0, dark_wood_mat)
			_add_interior_bench(body, y_base, hw - 1.02, -0.35, 90.0, dark_wood_mat)
			var bx := -hw + 1.45
			var bz := hd - 1.35
			_add_interior_table(body, y_base, bx, bz, 0.0, wood_mat)
			count += 3
			if _add_interior_model(body, y_base, "wooden_crate_02", hw - 1.35, bz, 90.0, 0.96):
				count += 1
			if _add_interior_model(body, y_base, "ammo_box", -hw + 1.15, -hd + 0.85, -15.0, 0.95):
				count += 1
			if _add_interior_model(body, y_base, "ammo_box", -hw + 1.9, -hd + 0.75, 20.0, 0.9):
				count += 1
			if _add_interior_model(body, y_base, "wine_barrel_01", -hw + 0.75, -hd + 1.65, 18.0, 0.84):
				count += 1
			if _add_interior_model(body, y_base + 0.78, "Lantern_01", bx + 0.3, bz, 0.0, 0.75, false):
				count += 1
		"ruin":
			if _add_interior_model(body, y_base, "rock_07", -hw + 1.35, -hd + 1.25, 40.0, 1.05):
				count += 1
			if _add_interior_model(body, y_base, "rock_09", hw - 1.35, -hd + 1.25, -25.0, 1.0):
				count += 1
			if _add_interior_model(body, y_base, "wine_barrel_01", -hw + 0.85, hd - 1.25, 20.0, 0.9):
				count += 1
			if _add_interior_model(body, y_base, "wooden_crate_02", hw - 1.1, -0.1, 90.0, 0.92):
				count += 1
			if _add_interior_model(body, y_base, "ammo_box", hw - 1.25, hd - 1.25, 28.0, 0.9):
				count += 1
			_add_hay_bale(body, y_base, -hw + 1.05, 0.35, 90.0, hay_mat)
			count += 1
		"woodland":
			_add_interior_shelf(body, y_base, -hw + 0.9, -hd + 0.34, 0.0, dark_wood_mat, 1.7)
			_add_interior_bench(body, y_base, hw - 1.35, -hd + 1.35, 90.0, wood_mat)
			count += 2
			if _add_interior_model(body, y_base, "wooden_crate_02", hw - 1.25, hd - 1.2, 90.0, 0.9):
				count += 1
			if _add_interior_model(body, y_base, "old_military_crate", -hw + 1.15, hd - 1.2, 180.0, 0.9):
				count += 1
			if _add_interior_model(body, y_base, "wine_barrel_01", -hw + 0.72, -0.5, 25.0, 0.82):
				count += 1
			if _add_interior_model(body, y_base, "ammo_box", hw - 0.95, 0.35, -10.0, 0.85):
				count += 1
		"church":
			for row in range(4):
				var row_z := -hd + 3.4 + float(row) * 2.0
				if row_z > hd - 2.6:
					continue
				_add_interior_bench(body, y_base, -hw * 0.5, row_z, 0.0, dark_wood_mat)
				_add_interior_bench(body, y_base, hw * 0.5, row_z, 0.0, dark_wood_mat)
				count += 2
			_add_interior_table(body, y_base, 0.0, -hd + 1.65, 0.0, dark_wood_mat)
			count += 1
			if _add_interior_model(body, y_base, "wine_barrel_01", -hw + 0.8, -hd + 0.75, 18.0, 0.86):
				count += 1
			if _add_interior_model(body, y_base, "wooden_crate_02", hw - 0.9, -hd + 0.75, 90.0, 0.92):
				count += 1
			if _add_interior_model(body, y_base + 0.80, "Lantern_01", -hw * 0.42, -hd + 1.65, 0.0, 0.8, false):
				count += 1
			if _add_interior_model(body, y_base + 0.80, "Lantern_01", hw * 0.42, -hd + 1.65, 0.0, 0.8, false):
				count += 1
			if _add_interior_model(body, y_base, "ammo_box", hw - 2.35, hd - 2.1, 12.0, 0.9):
				count += 1
		_:
			_add_interior_shelf(body, y_base, -hw + 0.95, -hd + 0.36, 0.0, dark_wood_mat)
			count += 1
			if _add_interior_model(body, y_base, "wooden_crate_02", hw - 1.15, -hd + 0.66, 90.0, 0.9):
				count += 1
			if _add_interior_model(body, y_base, "wine_barrel_01", hw - 0.72, hd - 0.82, 15.0, 0.84):
				count += 1
			if _add_interior_model(body, y_base, "old_military_crate", -hw + 0.92, hd - 1.35, 0.0, 0.9):
				count += 1
			if _add_interior_model(body, y_base, "ammo_box", hw - 1.15, 0.55, 20.0, 0.85):
				count += 1
	return count


func building_path_clear(record: Dictionary, from_xz: Vector2, to_xz: Vector2, radius: float = 0.4, capsule_height: float = 1.6) -> bool:
	var body := record.get("body") as StaticBody3D
	if body == null:
		return false
	var floor_y := float(record.get("floor_y", 0.0))
	var heights: Array[float] = [floor_y + 0.35, floor_y + 0.9, floor_y + capsule_height - 0.15]
	for step in range(0, 25):
		var t := float(step) / 24.0
		var wx := lerpf(from_xz.x, to_xz.x, t)
		var wz := lerpf(from_xz.y, to_xz.y, t)
		for height in heights:
			var local := body.transform.affine_inverse() * Vector3(wx, height, wz)
			for sub in body.get_children():
				if not (sub is CollisionShape3D):
					continue
				var col := sub as CollisionShape3D
				var p := col.transform.affine_inverse() * local
				if col.shape is BoxShape3D:
					var half := (col.shape as BoxShape3D).size * 0.5
					if absf(p.x) <= half.x + radius and absf(p.z) <= half.z + radius and absf(p.y) <= half.y + 0.12:
						return false
				elif col.shape is CylinderShape3D:
					var cyl := col.shape as CylinderShape3D
					if Vector2(p.x, p.z).length() <= cyl.radius + radius and absf(p.y) <= cyl.height * 0.5 + 0.12:
						return false
	return true


func _mercenary_for_peer(peer_id: int) -> MercenaryData:
	var has_net_peer := is_inside_tree() and multiplayer != null and multiplayer.multiplayer_peer != null
	var local_peer := multiplayer.get_unique_id() if has_net_peer else 1
	var active := GameState.get_active_merc()
	if peer_id == local_peer:
		return active
	if not GameState.roster.is_empty():
		var idx := absi(peer_id) % GameState.roster.size()
		var candidate: MercenaryData = GameState.roster[idx]
		if candidate != null:
			return candidate
	return active


func _build_player_visual(parent: Node3D, body_col: Color, merc: MercenaryData = null) -> Dictionary:
	var mesh := Node3D.new()
	mesh.name = "Visual"
	parent.add_child(mesh)
	var legs: Array[MeshInstance3D] = []
	var arms: Array[MeshInstance3D] = []
	var gun: Node3D = null
	var gun_id := "rifle_m24"
	if merc != null:
		gun_id = _weapon_id_for_merc(merc)
	var soldier := _build_character_visual(mesh, "ally", gun_id, false, Vector3.ONE, 0.0, merc)
	var model_root: Node3D = null
	var model_torso: Node3D = null
	if bool(soldier.get("use_models", false)):
		var leg_list: Array = soldier.get("legs", [])
		for leg_item in leg_list:
			if leg_item is MeshInstance3D:
				legs.append(leg_item as MeshInstance3D)
		var arm_list: Array = soldier.get("arms", [])
		for arm_item in arm_list:
			if arm_item is MeshInstance3D:
				arms.append(arm_item as MeshInstance3D)
		gun = soldier.get("gun") as Node3D
		model_root = soldier.get("root") as Node3D
		model_torso = soldier.get("mesh") as Node3D
	else:
		var uniform := StandardMaterial3D.new()
		uniform.albedo_color = body_col
		var skin_col := Color(0.78, 0.67, 0.56, 1.0)
		var helmet_col := Color(0.28, 0.33, 0.24, 1.0)
		var leg_col := Color(0.26, 0.28, 0.24, 1.0)
		if merc != null:
			var legacy_side := EraContext.default_side(GameState.active_era_id())
			if GameState.active_contract != null:
				legacy_side = str(GameState.active_contract.player_side)
			var legacy_palette := IdentityRules.side_palette(legacy_side)
			var legacy_tier := str(merc.kit.tier) if merc.kit != null else "issue"
			uniform.albedo_color = IdentityRules.uniform_color(legacy_palette)
			skin_col = IdentityRules.skin_color(merc.look.skin_tone if merc.look != null else "tan")
			helmet_col = IdentityRules.helmet_color(IdentityRules.helmet_variant_for_side(legacy_side, legacy_tier), legacy_palette)
			leg_col = IdentityRules.uniform_dark_color(legacy_palette)
		var torso := MeshInstance3D.new()
		var tmesh := BoxMesh.new()
		tmesh.size = Vector3(0.45, 0.65, 0.25)
		torso.mesh = tmesh
		torso.material_override = uniform
		torso.position = Vector3(0, 0.15, 0)
		mesh.add_child(torso)
		var head := MeshInstance3D.new()
		var hmesh := BoxMesh.new()
		hmesh.size = Vector3(0.3, 0.28, 0.3)
		head.mesh = hmesh
		var hmat := StandardMaterial3D.new()
		hmat.albedo_color = skin_col
		head.material_override = hmat
		head.position = Vector3(0, 0.65, 0)
		mesh.add_child(head)
		var helmet := MeshInstance3D.new()
		var helmet_mesh := BoxMesh.new()
		helmet_mesh.size = Vector3(0.34, 0.16, 0.34)
		helmet.mesh = helmet_mesh
		var helmet_mat := StandardMaterial3D.new()
		helmet_mat.albedo_color = helmet_col
		helmet.material_override = helmet_mat
		helmet.position = Vector3(0, 0.78, 0)
		mesh.add_child(helmet)
		for sx in [-0.13, 0.13]:
			var leg := MeshInstance3D.new()
			var lmesh := BoxMesh.new()
			lmesh.size = Vector3(0.16, 0.6, 0.18)
			leg.mesh = lmesh
			var lmat := StandardMaterial3D.new()
			lmat.albedo_color = leg_col
			leg.material_override = lmat
			leg.position = Vector3(sx, -0.45, 0)
			mesh.add_child(leg)
			legs.append(leg)
		for sx2 in [-0.3, 0.3]:
			var arm := MeshInstance3D.new()
			var amesh := BoxMesh.new()
			amesh.size = Vector3(0.12, 0.45, 0.14)
			arm.mesh = amesh
			arm.material_override = uniform
			arm.position = Vector3(sx2, 0.15, 0)
			mesh.add_child(arm)
			arms.append(arm)
		var gun_mesh := MeshInstance3D.new()
		var gmesh := BoxMesh.new()
		gmesh.size = Vector3(0.08, 0.08, 0.45)
		gun_mesh.mesh = gmesh
		var gmat := StandardMaterial3D.new()
		gmat.albedo_color = Color(0.15, 0.15, 0.15, 1.0)
		gun_mesh.material_override = gmat
		gun_mesh.position = Vector3(0.28, 0.2, -0.25)
		mesh.add_child(gun_mesh)
		gun = gun_mesh
		if merc != null:
			_add_mercenary_style_attachments(mesh, merc)
	return {
		"mesh": mesh,
		"legs": legs,
		"arms": arms,
		"gun": gun,
		"root": model_root,
		"torso": model_torso,
	}


func _register_player_visual(peer_id: int, player: Node3D, visual: Dictionary) -> void:
	var legs_val: Variant = visual.get("legs", [])
	var leg_base_y := 0.0
	if legs_val is Array and (legs_val as Array).size() > 0 and (legs_val as Array)[0] is Node3D:
		leg_base_y = ((legs_val as Array)[0] as Node3D).position.y
	var root_node := visual.get("root") as Node3D
	_player_visual_by_peer[peer_id] = {
		"mesh": visual.get("mesh"),
		"root": root_node,
		"torso": visual.get("torso"),
		"legs": legs_val,
		"arms": visual.get("arms", []),
		"gun": visual.get("gun"),
		"gun_base": (visual.get("gun") as Node3D).position if visual.get("gun") is Node3D else Vector3.ZERO,
		"leg_base_y": leg_base_y,
		"root_base_y": root_node.position.y if root_node != null else 0.0,
		"last_pos": player.position,
		"anim_t": randf() * 6.0,
		"hit_t": 0.0,
		"recoil": 0.0,
	}


func _build_players() -> void:
	_players_by_peer.clear()
	_player_visual_by_peer.clear()
	_player_hp_by_peer.clear()
	_player_state_by_peer.clear()
	_player_bleedout_by_peer.clear()
	_player_class_by_peer.clear()
	_player_max_hp_by_peer.clear()
	var ids: Array[int] = []
	var has_net_peer := is_inside_tree() and multiplayer != null and multiplayer.multiplayer_peer != null
	var local_peer_id := multiplayer.get_unique_id() if has_net_peer else 1
	if has_net_peer and not SessionNet.players.is_empty():
		for key in SessionNet.players.keys():
			ids.append(int(key))
		ids.sort()
	else:
		ids = [local_peer_id]

	var layout := _ensure_layout()
	var spawn_positions: Array = layout.get("player_spawns", [])
	if spawn_positions.is_empty():
		spawn_positions = [Vector3.ZERO]
	for i in range(ids.size()):
		var peer_id := ids[i]
		var player := CharacterBody3D.new()
		player.name = "Player_%d" % peer_id
		var raw_spawn: Vector3 = spawn_positions[i % spawn_positions.size()]
		player.position = Vector3(raw_spawn.x, _terrain_height(raw_spawn.x, raw_spawn.z) + 1.2, raw_spawn.z)
		var first_obj_pos := _objective_position(0)
		var spawn_to_first := Vector2(first_obj_pos.x - raw_spawn.x, first_obj_pos.z - raw_spawn.z)
		if spawn_to_first.length() > 1.0:
			player.rotation.y = atan2(-spawn_to_first.x, -spawn_to_first.y)
		add_child(player)

		var body := CollisionShape3D.new()
		var capsule := CapsuleShape3D.new()
		capsule.radius = MovementRules.PLAYER_RADIUS
		capsule.height = MovementRules.STAND_CAPSULE_HEIGHT
		body.shape = capsule
		player.add_child(body)
		player.motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
		player.floor_snap_length = MovementRules.FLOOR_SNAP_LENGTH
		player.floor_max_angle = deg_to_rad(MovementRules.MAX_FLOOR_ANGLE_DEG)

		var is_local := peer_id == local_peer_id
		var body_col := Color(0.3, 0.8, 0.4, 1.0) if is_local else Color(0.2, 0.45, 0.9, 1.0)
		var merc := _mercenary_for_peer(peer_id)
		var visual := _build_player_visual(player, body_col, merc)
		var mesh := visual.get("mesh") as Node3D
		_register_player_visual(peer_id, player, visual)

		var name_label := Label3D.new()
		var pname := "P%d" % peer_id
		if SessionNet != null and SessionNet.players.has(peer_id):
			pname = str(SessionNet.players[peer_id].get("name", pname))
		if merc != null and not merc.nickname.is_empty():
			pname = "%s / %s" % [pname, merc.nickname]
		name_label.text = pname
		name_label.position = Vector3(0, 1.2, 0)
		name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		player.add_child(name_label)

		_players_by_peer[peer_id] = player
		_player_hp_by_peer[peer_id] = _default_player_hp()
		_player_state_by_peer[peer_id] = "alive"
		_player_bleedout_by_peer[peer_id] = 0.0
		if is_local and merc != null:
			_player_class_by_peer[peer_id] = _merc_role_key(merc)
			_player_max_hp_by_peer[peer_id] = maxi(1, GameState.mission_max_hp)
		if is_local:
			_player = player
			_player_shape = body
			_camera_pivot = Node3D.new()
			_camera_pivot.position = Vector3(0, MovementRules.camera_pivot_y(0.0), 0)
			_player.add_child(_camera_pivot)
			_recoil_pivot = Node3D.new()
			_recoil_pivot.name = "RecoilPivot"
			_camera_pivot.add_child(_recoil_pivot)
			_camera = Camera3D.new()
			_camera.current = true
			_camera.near = CAMERA_NEAR_PLANE
			_camera.far = 3800.0
			_camera.fov = _base_fov
			_recoil_pivot.add_child(_camera)
			mesh.visible = false
			name_label.visible = false

	if _player == null and not _players_by_peer.is_empty():
		var first_key: int = int(_players_by_peer.keys()[0])
		_player = _players_by_peer[first_key]


func _add_objective_box(parent: Node3D, node_name: String, pos: Vector3, size: Vector3, color: Color, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = _shared_material(color, 0.92)
	parent.add_child(mi)
	return mi


func _objective_marker_color(kind: String) -> Color:
	match kind:
		"capture":
			return Color(0.42, 0.55, 0.40, 1.0)
		"secure":
			return Color(0.58, 0.52, 0.36, 1.0)
		"clear":
			return Color(0.55, 0.45, 0.35, 1.0)
		"destroy":
			return Color(0.58, 0.36, 0.32, 1.0)
		"recon":
			return Color(0.40, 0.48, 0.56, 1.0)
		"retrieve":
			return Color(0.54, 0.50, 0.38, 1.0)
		"defend", "hold":
			return Color(0.56, 0.47, 0.34, 1.0)
		"eliminate":
			return Color(0.58, 0.32, 0.27, 1.0)
		_:
			return Color(0.52, 0.48, 0.36, 1.0)


func _objective_action_text(kind: String, meta: Dictionary) -> String:
	match kind:
		"capture":
			return "Hold E to seize"
		"secure":
			return "Hold E to secure"
		"clear":
			return "Clear defenders, hold E to confirm"
		"destroy":
			return "Hold E to plant charge"
		"recon":
			return "Hold E to signal report"
		"retrieve":
			return "Hold E to recover intel"
		"defend", "hold":
			return "Hold position for %ds" % int(round(float(meta.get("duration_seconds", 8.0))))
		"eliminate":
			return "Clear enemies"
		"extract":
			return "Hold E to extract"
		_:
			return "Hold E"


func _populate_destroy_objective_props(prop_root: Node3D, prop: String) -> void:
	var target := Node3D.new()
	target.name = "TargetProp"
	prop_root.add_child(target)
	var destroyed := Node3D.new()
	destroyed.name = "DestroyedProp"
	destroyed.visible = false
	prop_root.add_child(destroyed)
	match prop:
		"artillery":
			_add_model_instance(target, "artillery", Vector3(0.0, 0.0, 0.0), Vector3(0.0, 20.0, 0.0), Vector3(1.0, 1.0, 1.0))
			_add_model_instance(target, "ammo_box", Vector3(1.4, 0.0, 0.8), Vector3(0.0, -15.0, 0.0))
			_add_model_instance(target, "sandbag", Vector3(-1.5, 0.0, 1.0), Vector3(0.0, 70.0, 0.0), Vector3(0.85, 0.9, 0.9))
			_add_model_instance(destroyed, "rubble_pile", Vector3(0.0, 0.0, 0.0), Vector3(0.0, 15.0, 0.0), Vector3(1.25, 1.0, 1.25))
			_add_objective_box(destroyed, "WreckedTube", Vector3(0.2, 0.45, 0.2), Vector3(0.24, 0.24, 2.1), Color(0.15, 0.15, 0.14, 1.0), Vector3(0.0, 35.0, 24.0))
			_add_objective_box(destroyed, "WreckedCarriage", Vector3(-0.35, 0.3, -0.25), Vector3(1.1, 0.42, 1.4), Color(0.20, 0.18, 0.15, 1.0), Vector3(0.0, 12.0, 18.0))
		"truck":
			_add_objective_box(target, "TruckBed", Vector3(0.0, 0.95, -0.3), Vector3(2.15, 0.70, 3.1), Color(0.27, 0.31, 0.22, 1.0))
			_add_objective_box(target, "TruckCab", Vector3(0.0, 1.42, 1.45), Vector3(1.95, 0.95, 1.0), Color(0.24, 0.28, 0.20, 1.0))
			_add_objective_box(target, "TruckCanopy", Vector3(0.0, 1.72, -0.65), Vector3(2.02, 0.82, 2.05), Color(0.33, 0.35, 0.25, 1.0))
			for wz in [-1.35, 1.35]:
				for wx in [-1.05, 1.05]:
					_add_objective_box(target, "TruckWheel", Vector3(wx, 0.48, wz), Vector3(0.30, 0.82, 0.82), Color(0.13, 0.13, 0.12, 1.0))
			_add_objective_box(destroyed, "TruckWreck", Vector3(0.0, 0.48, 0.0), Vector3(2.15, 0.65, 3.4), Color(0.14, 0.13, 0.12, 1.0), Vector3(0.0, 8.0, 8.0))
			_add_model_instance(destroyed, "rubble_pile", Vector3(0.3, 0.0, 0.2), Vector3(0.0, 20.0, 0.0), Vector3(1.0, 0.8, 1.0))
		"radio":
			_add_model_instance(target, "crate", Vector3(0.0, 0.0, 0.0), Vector3(0.0, 12.0, 0.0), Vector3(1.1, 0.95, 1.0))
			_add_model_instance(target, "radio", Vector3(0.0, 0.68, 0.0), Vector3(0.0, 18.0, 0.0), Vector3(1.0, 1.05, 1.0))
			_add_model_instance(target, "telegraph_pole", Vector3(-1.1, 0.0, -0.4), Vector3(0.0, 0.0, 0.0), Vector3(0.42, 0.72, 0.42))
			_add_model_instance(target, "ammo_box", Vector3(1.0, 0.0, 0.5), Vector3(0.0, -20.0, 0.0))
			_add_model_instance(destroyed, "rubble_pile", Vector3(0.0, 0.0, 0.0), Vector3(0.0, 25.0, 0.0), Vector3(0.95, 0.7, 0.95))
			_add_objective_box(destroyed, "WreckedRadio", Vector3(0.0, 0.28, 0.0), Vector3(0.62, 0.38, 0.42), Color(0.10, 0.10, 0.09, 1.0), Vector3(18.0, 24.0, 36.0))
		_:
			_add_model_instance(target, "crate", Vector3(0.0, 0.0, 0.0), Vector3(0.0, 12.0, 0.0), Vector3(1.05, 0.98, 1.0))
			_add_model_instance(target, "crate", Vector3(0.95, 0.0, 0.35), Vector3(0.0, -22.0, 0.0), Vector3(0.86, 0.82, 0.9))
			_add_model_instance(target, "barrel", Vector3(-1.0, 0.0, 0.45), Vector3(0.0, 18.0, 0.0))
			_add_model_instance(target, "barrel", Vector3(-1.65, 0.0, -0.2), Vector3(0.0, -34.0, 0.0))
			_add_model_instance(target, "ammo_box", Vector3(0.85, 0.0, -0.85), Vector3(0.0, 16.0, 0.0))
			_add_model_instance(target, "ammo_box", Vector3(1.45, 0.0, 0.8), Vector3(0.0, -8.0, 0.0))
			_add_model_instance(destroyed, "rubble_pile", Vector3(0.0, 0.0, 0.0), Vector3(0.0, 20.0, 0.0), Vector3(1.2, 0.85, 1.1))
			_add_objective_box(destroyed, "CharredCrate", Vector3(0.55, 0.24, -0.25), Vector3(0.95, 0.48, 0.82), Color(0.13, 0.12, 0.11, 1.0), Vector3(0.0, 22.0, 12.0))
			_add_model_instance(destroyed, "barrel", Vector3(-0.85, 0.0, 0.35), Vector3(0.0, 30.0, 0.0), Vector3(0.85, 0.85, 0.85))
	_add_objective_box(target, "PlantedCharge", Vector3(0.0, 0.42, 0.0), Vector3(0.32, 0.22, 0.24), Color(0.23, 0.18, 0.12, 1.0), Vector3(0.0, 30.0, 0.0))


func _populate_objective_props(prop_root: Node3D, kind: String, prop: String) -> void:
	match kind:
		"capture":
			_add_model_instance(prop_root, "flagpole", Vector3(-0.85, 0.0, -0.8), Vector3(0.0, -20.0, 0.0), Vector3(0.9, 0.95, 0.9))
			var hostile_flag := _add_model_instance(prop_root, "flag", Vector3(-0.79, 2.38, -0.745), Vector3(0.0, -20.0, 0.0), Vector3(0.95, 0.9, 0.95))
			if hostile_flag != null:
				var red_flag := StandardMaterial3D.new()
				red_flag.albedo_color = Color(0.46, 0.19, 0.16, 1.0)
				red_flag.roughness = 0.9
				hostile_flag.material_override = red_flag
			_add_model_instance(prop_root, "radio", Vector3(0.6, 0.0, 0.0), Vector3(0.0, 20.0, 0.0), Vector3(0.9, 0.92, 0.9))
			_add_model_instance(prop_root, "sandbag", Vector3(0.9, 0.0, 0.7), Vector3(0.0, 30.0, 0.0), Vector3(0.75, 0.82, 0.85))
		"secure", "defend", "hold":
			_add_model_instance(prop_root, "sandbag", Vector3(-1.2, 0.0, 0.2), Vector3(0.0, 24.0, 0.0), Vector3(0.85, 0.9, 0.95))
			_add_model_instance(prop_root, "sandbag", Vector3(1.2, 0.0, -0.2), Vector3(0.0, -24.0, 0.0), Vector3(0.85, 0.9, 0.95))
			_add_model_instance(prop_root, "crate", Vector3(0.0, 0.0, 0.0), Vector3(0.0, 12.0, 0.0), Vector3(1.0, 0.9, 1.0))
			_add_model_instance(prop_root, "radio", Vector3(-0.15, 0.72, 0.0), Vector3(0.0, 20.0, 0.0), Vector3(0.86, 0.88, 0.86))
			_add_model_instance(prop_root, "ammo_box", Vector3(0.95, 0.0, 0.75), Vector3(0.0, -18.0, 0.0))
		"clear":
			_add_model_instance(prop_root, "sandbag", Vector3(-1.25, 0.0, 0.0), Vector3(0.0, 78.0, 0.0), Vector3(0.9, 0.94, 0.96))
			_add_model_instance(prop_root, "sandbag", Vector3(1.25, 0.0, 0.0), Vector3(0.0, -78.0, 0.0), Vector3(0.9, 0.94, 0.96))
			_add_model_instance(prop_root, "tank_trap", Vector3(0.0, 0.0, 1.5), Vector3(0.0, 18.0, 0.0), Vector3(0.8, 0.85, 0.8))
			_add_model_instance(prop_root, "barbed_wire", Vector3(0.0, 0.0, -1.6), Vector3(0.0, 4.0, 0.0), Vector3(0.9, 0.9, 0.9))
			_add_model_instance(prop_root, "crate", Vector3(-0.7, 0.0, -0.55), Vector3(0.0, 16.0, 0.0), Vector3(0.82, 0.78, 0.88))
		"recon":
			_add_model_instance(prop_root, "telegraph_pole", Vector3(-0.9, 0.0, -0.4), Vector3(0.0, 8.0, 0.0), Vector3(0.44, 0.78, 0.44))
			_add_model_instance(prop_root, "radio", Vector3(0.25, 0.0, 0.15), Vector3(0.0, 24.0, 0.0), Vector3(0.96, 1.02, 0.96))
			_add_model_instance(prop_root, "crate", Vector3(0.0, 0.0, 0.1), Vector3(0.0, 12.0, 0.0), Vector3(0.9, 0.78, 0.95))
			_add_model_instance(prop_root, "ammo_box", Vector3(1.05, 0.0, -0.5), Vector3(0.0, -14.0, 0.0))
			_add_objective_box(prop_root, "SignalLamp", Vector3(-1.15, 0.45, 0.55), Vector3(0.22, 0.34, 0.22), Color(0.62, 0.57, 0.36, 1.0), Vector3(0.0, 25.0, 0.0))
		"retrieve":
			var intel_prop := Node3D.new()
			intel_prop.name = "IntelProp"
			prop_root.add_child(intel_prop)
			_add_model_instance(intel_prop, "crate", Vector3(0.0, 0.0, 0.0), Vector3(0.0, 12.0, 0.0), Vector3(0.88, 0.72, 0.95))
			_add_model_instance(intel_prop, "ammo_box", Vector3(-0.85, 0.0, 0.6), Vector3(0.0, -16.0, 0.0), Vector3(0.85, 0.85, 0.85))
			_add_objective_box(intel_prop, "IntelCase", Vector3(0.0, 0.76, 0.0), Vector3(0.42, 0.18, 0.30), Color(0.24, 0.20, 0.14, 1.0), Vector3(0.0, 18.0, 0.0))
			_add_objective_box(intel_prop, "IntelPapers", Vector3(0.05, 0.87, 0.02), Vector3(0.24, 0.035, 0.18), Color(0.62, 0.59, 0.48, 1.0), Vector3(0.0, -12.0, 0.0))
			_add_model_instance(prop_root, "telegraph_pole", Vector3(1.35, 0.0, -0.8), Vector3(0.0, 20.0, 0.0), Vector3(0.38, 0.62, 0.38))
		"destroy":
			_populate_destroy_objective_props(prop_root, prop)
		"eliminate":
			_add_model_instance(prop_root, "flagpole", Vector3(-0.85, 0.0, -0.8), Vector3(0.0, -20.0, 0.0), Vector3(0.9, 0.95, 0.9))
			var enemy_flag := _add_model_instance(prop_root, "flag", Vector3(-0.79, 2.38, -0.745), Vector3(0.0, -20.0, 0.0), Vector3(0.95, 0.9, 0.95))
			if enemy_flag != null:
				var red_flag2 := StandardMaterial3D.new()
				red_flag2.albedo_color = Color(0.46, 0.19, 0.16, 1.0)
				red_flag2.roughness = 0.9
				enemy_flag.material_override = red_flag2
			_add_model_instance(prop_root, "sandbag", Vector3(0.9, 0.0, 0.5), Vector3(0.0, 30.0, 0.0), Vector3(0.7, 0.8, 0.85))
		_:
			_add_model_instance(prop_root, "crate", Vector3(0.0, 0.0, 0.0), Vector3(0.0, 12.0, 0.0), Vector3(1.0, 0.9, 1.0))
			_add_model_instance(prop_root, "crate", Vector3(0.75, 0.0, 0.35), Vector3(0.0, -20.0, 0.0), Vector3(0.72, 0.66, 0.78))
			_add_model_instance(prop_root, "barrel", Vector3(-0.75, 0.0, 0.45), Vector3(0.0, 15.0, 0.0), Vector3(0.9, 0.9, 0.9))


func _build_objectives() -> void:
	_objective_areas.clear()
	_objective_markers.clear()
	var layout := _ensure_layout()
	var positions: Array = layout.get("gameplay_objective_positions", layout.get("objective_positions", []))
	var site_center: Vector3 = layout.get("site_center", Vector3.ZERO)
	for i in range(GameState.objectives.size()):
		var raw_pos: Vector3 = positions[i] if i < positions.size() else site_center + Vector3(float(i) * 3.0, 0.0, 0.0)
		var pos := Vector3(raw_pos.x, _terrain_height(raw_pos.x, raw_pos.z) + 0.5, raw_pos.z)
		var marker := Node3D.new()
		marker.name = "ObjectiveMarker_%d" % i
		marker.position = pos
		add_child(marker)
		_objective_markers.append(marker)
		var obj_kind := "capture"
		var description := ""
		if i < GameState.objectives.size():
			obj_kind = str(GameState.objectives[i].kind)
			description = str(GameState.objectives[i].description)
		var meta := _mission_objective_meta(i)
		var label_name := str(meta.get("label", ""))
		var prop_kind := str(meta.get("prop", ""))
		var kind := str(meta.get("kind", obj_kind))
		var optional_flag := bool(meta.get("optional", false))
		marker.set_meta("objective_kind", kind)
		marker.set_meta("optional", optional_flag)

		if kind == "extract":
			var label_extract := Label3D.new()
			label_extract.name = "ObjectiveLabel"
			label_extract.text = "EXTRACTION OBJECTIVE\n%s\n(%s)" % [description, _objective_action_text(kind, meta)]
			label_extract.position = Vector3(0, 2.2, 0)
			label_extract.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label_extract.modulate = Color(0.93, 0.90, 0.82, 1.0)
			label_extract.visible = false
			marker.add_child(label_extract)
			continue

		var prop_root := Node3D.new()
		prop_root.name = "Props"
		prop_root.position = Vector3(0.0, -0.5, 0.0)
		marker.add_child(prop_root)
		_populate_objective_props(prop_root, kind, prop_kind)

		var marker_color := _objective_marker_color(kind)
		var spinner := Node3D.new()
		spinner.name = "Spinner"
		spinner.position = Vector3(0.0, 1.45, 0.0)
		marker.add_child(spinner)
		var ind_mat := StandardMaterial3D.new()
		ind_mat.albedo_color = marker_color
		ind_mat.emission_enabled = true
		ind_mat.emission = marker_color
		ind_mat.emission_energy_multiplier = 0.55
		ind_mat.roughness = 0.55
		ind_mat.metallic = 0.25
		var core := MeshInstance3D.new()
		var core_mesh := PrismMesh.new()
		core_mesh.size = Vector3(0.34, 0.52, 0.34)
		core.mesh = core_mesh
		core.material_override = ind_mat
		spinner.add_child(core)
		var ring := MeshInstance3D.new()
		var ring_mesh := TorusMesh.new()
		ring_mesh.inner_radius = 0.33
		ring_mesh.outer_radius = 0.40
		ring_mesh.rings = 24
		ring_mesh.ring_segments = 8
		ring.mesh = ring_mesh
		ring.material_override = ind_mat
		ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		spinner.add_child(ring)
		var glow := OmniLight3D.new()
		glow.light_color = marker_color
		glow.light_energy = 0.34
		glow.omni_range = 2.5
		glow.position = Vector3(0.0, 0.1, 0.0)
		spinner.add_child(glow)

		var area := Area3D.new()
		var sphere := SphereShape3D.new()
		var meta_radius := float(meta.get("radius", 10.0))
		sphere.radius = clampf(meta_radius * 0.7, 3.0, 9.0)
		var shape_node := CollisionShape3D.new()
		shape_node.shape = sphere
		area.add_child(shape_node)
		marker.add_child(area)
		_objective_areas.append(area)

		var obj_label := Label3D.new()
		obj_label.name = "ObjectiveLabel"
		var heading_prefix := "SIDE OBJ" if optional_flag else "OBJ %d" % (i + 1)
		var heading_text := "%s [%s] %s" % [heading_prefix, kind.to_upper(), label_name] if label_name != "" else "%s [%s]" % [heading_prefix, kind.to_upper()]
		obj_label.text = "%s\n%s\n(%s)" % [heading_text, description, _objective_action_text(kind, meta)]
		obj_label.position = Vector3(0, 2.45, 0)
		obj_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		obj_label.modulate = Color(0.93, 0.90, 0.82, 1.0)
		obj_label.visible = false
		marker.add_child(obj_label)


func _build_extraction() -> void:
	var layout := _ensure_layout()
	var raw_extract: Vector3 = layout.get("extraction_position", Vector3.ZERO)
	var marker := Node3D.new()
	marker.name = "ExtractionMarker"
	marker.position = Vector3(raw_extract.x, _terrain_height(raw_extract.x, raw_extract.z), raw_extract.z)
	add_child(marker)
	_extraction_marker = marker

	var pad := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 2.0
	cyl.bottom_radius = 2.1
	cyl.height = 0.14
	pad.mesh = cyl
	_extraction_mat = StandardMaterial3D.new()
	_extraction_mat.albedo_color = Color(0.42, 0.42, 0.40, 0.95)
	_extraction_mat.albedo_texture = _load_texture("metal")
	_extraction_mat.uv1_scale = Vector3(2.5, 2.5, 1.0)
	_extraction_mat.normal_enabled = _load_texture("metal_n") != null
	if _extraction_mat.normal_enabled:
		_extraction_mat.normal_texture = _load_texture("metal_n")
		_extraction_mat.normal_scale = 0.7
	_bind_pbr_companion_maps(_extraction_mat, "metal")
	_extraction_mat.roughness = 0.72
	_extraction_mat.metallic = 0.22
	pad.material_override = _extraction_mat
	pad.position = Vector3(0, 0.07, 0)
	marker.add_child(pad)

	var pad_ring := Node3D.new()
	pad_ring.name = "PadRing"
	marker.add_child(pad_ring)
	var rim := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.78
	torus.outer_radius = 1.98
	torus.rings = 36
	torus.ring_segments = 8
	rim.mesh = torus
	rim.material_override = _extraction_mat
	rim.position = Vector3(0, 0.15, 0)
	pad_ring.add_child(rim)
	for k in range(8):
		var ang := float(k) * TAU / 8.0
		var seg := MeshInstance3D.new()
		var sbox := BoxMesh.new()
		sbox.size = Vector3(0.34, 0.05, 0.10)
		seg.mesh = sbox
		seg.material_override = _extraction_mat
		seg.position = Vector3(cos(ang) * 2.14, 0.05, sin(ang) * 2.14)
		seg.rotation.y = -ang
		pad_ring.add_child(seg)

	var beacon := _add_model_instance(marker, "beacon", Vector3(1.25, 0.14, 0.25), Vector3(0.0, 35.0, 0.0), Vector3(1.05, 1.1, 1.05))
	if beacon == null:
		var pole := MeshInstance3D.new()
		var pole_box := BoxMesh.new()
		pole_box.size = Vector3(0.2, 2.6, 0.2)
		pole.mesh = pole_box
		var pole_mat := StandardMaterial3D.new()
		pole_mat.albedo_color = Color(0.75, 0.75, 0.7, 1.0)
		pole.material_override = pole_mat
		pole.position = Vector3(0, 1.3, 0)
		marker.add_child(pole)

	_extraction_light = OmniLight3D.new()
	_extraction_light.light_color = Color(0.66, 0.82, 0.60, 1.0)
	_extraction_light.light_energy = 0.12
	_extraction_light.omni_range = 5.5
	_extraction_light.omni_attenuation = 1.6
	_extraction_light.position = Vector3(1.25, 2.1, 0.25)
	marker.add_child(_extraction_light)

	_extraction_area = Area3D.new()
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 2.5
	shape.shape = sphere
	_extraction_area.add_child(shape)
	marker.add_child(_extraction_area)

	_extraction_label = Label3D.new()
	_extraction_label.text = "EXTRACTION POINT (LOCKED)"
	_extraction_label.position = Vector3(0, 2.9, 0)
	_extraction_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_extraction_label.modulate = Color(0.92, 0.88, 0.76, 1.0)
	_extraction_label.visible = false
	marker.add_child(_extraction_label)


func _build_enemies() -> void:
	_enemies.clear()
	_garrison_enemy_indices.clear()
	_objective_enemy_indices.clear()
	_defend_progress.clear()
	_enemy_squads.clear()
	_squad_sequence = 0
	var layout := _ensure_layout()
	var objective_enemy_positions: Array = layout.get("objective_enemy_positions", [])
	if objective_enemy_positions.is_empty():
		var fallback_positions: Array = layout.get("garrison_positions", [])
		if fallback_positions.is_empty():
			fallback_positions = layout.get("enemy_spawns", [])
		if fallback_positions.is_empty():
			var center: Vector3 = layout.get("site_center", Vector3.ZERO)
			fallback_positions = [center + Vector3(12.0, 0.0, 8.0)]
		var fallback_indices: Array[int] = []
		var enemy_ids_fb: Array = _mission_def.get("enemy_ids", [])
		if enemy_ids_fb.is_empty():
			enemy_ids_fb = _content.get_default_enemy_ids()
		for i in range(fallback_positions.size()):
			var raw_pos_fb: Vector3 = fallback_positions[i]
			_spawn_enemy(i, Vector3(raw_pos_fb.x, _terrain_height(raw_pos_fb.x, raw_pos_fb.z) + 1.0, raw_pos_fb.z), str(enemy_ids_fb[i % enemy_ids_fb.size()]))
			fallback_indices.append(i)
			_garrison_enemy_indices.append(i)
		_objective_enemy_indices.append(fallback_indices)
	else:
		var enemy_ids: Array = _mission_def.get("enemy_ids", [])
		if enemy_ids.is_empty():
			enemy_ids = _content.get_default_enemy_ids()
		var final_index := int(layout.get("final_objective_index", -1))
		for obj_idx in range(objective_enemy_positions.size()):
			var indices: Array[int] = []
			var raw_list: Variant = objective_enemy_positions[obj_idx]
			var positions: Array = raw_list if typeof(raw_list) == TYPE_ARRAY else []
			var meta := _mission_objective_meta(obj_idx)
			var obj_pos: Vector3 = meta.get("position", Vector3.ZERO)
			var leash_radius := float(layout.get("assault_leash_radius", GARRISON_DEFAULT_LEASH)) if obj_idx == final_index else 46.0
			for raw_pos in positions:
				var p: Vector3 = raw_pos
				var idx := _enemies.size()
				var enemy_id := str(enemy_ids[idx % enemy_ids.size()])
				_spawn_enemy(idx, Vector3(p.x, _terrain_height(p.x, p.z) + 1.0, p.z), enemy_id)
				var enemy := _enemy_by_index(idx)
				if not enemy.is_empty():
					enemy["objective_index"] = obj_idx
					enemy["leash_center"] = Vector3(obj_pos.x, 0.0, obj_pos.z)
					enemy["leash_radius"] = leash_radius
					enemy["home"] = Vector3(p.x, 0.0, p.z)
					enemy["aggro_radius"] = clampf(float(enemy.get("aggro_radius", 42.0)), 32.0, 52.0)
				indices.append(idx)
				_garrison_enemy_indices.append(idx)
			_objective_enemy_indices.append(indices)
	var squad_indices: Array = []
	for raw_idx in _garrison_enemy_indices:
		squad_indices.append(int(raw_idx))
	_assign_mission_squads(squad_indices)
	_reset_defense_state()
	_sync_defense_phase_from_objectives()


func _spawn_enemy(index: int, pos: Vector3, enemy_id: String) -> void:
	var enemy_def := _content.get_enemy(enemy_id)
	var enemy_name := str(enemy_def.get("name", enemy_id))
	var max_health := int(enemy_def.get("health", 100))
	var armor := float(enemy_def.get("armor_value", 0))
	var ai_profile := EnemyAIRules.role_profile(enemy_id, enemy_def)

	var style := _character_style_for_enemy(enemy_id)
	var gun_id := _enemy_gun_model_id(enemy_id)
	var enemy := CharacterBody3D.new()
	enemy.position = pos
	add_child(enemy)
	var assault_flat := _assault_position_flat()
	var initial_yaw := float(index) * 0.7
	var layout := _ensure_layout()
	var spawns: Array = layout.get("player_spawns", [])
	if not spawns.is_empty():
		var raw_spawn: Vector3 = spawns[0]
		var to_approach := Vector3(raw_spawn.x - pos.x, 0.0, raw_spawn.z - pos.z)
		if to_approach.length() > 1.0:
			initial_yaw = atan2(to_approach.x, to_approach.z)
	else:
		var outward := Vector3(pos.x - assault_flat.x, 0.0, pos.z - assault_flat.z)
		if outward.length() > 1.0:
			initial_yaw = atan2(outward.x, outward.z)
	enemy.rotation.y = initial_yaw

	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.45
	shape.height = 1.4
	col.shape = shape
	enemy.add_child(col)
	enemy.floor_snap_length = MovementRules.FLOOR_SNAP_LENGTH
	enemy.floor_max_angle = deg_to_rad(MovementRules.MAX_FLOOR_ANGLE_DEG)

	var visual := _build_character_visual(enemy, style, gun_id, true, Vector3(0.95, 0.95, 0.95), 0.06, null, enemy_id)
	var mesh_instance: MeshInstance3D = null
	var head: MeshInstance3D = null
	var leg_l: MeshInstance3D = null
	var leg_r: MeshInstance3D = null
	var gun: Node3D = null
	var muzzle: MeshInstance3D = null
	var leg_base_y := -0.55
	var gun_base := Vector3(0.28, 0.35, -0.35)
	var flash_parts: Array = []
	var arms_arr: Array = []
	var rig_root: Node3D = null
	var rig_torso: Node3D = null
	var use_models := bool(visual.get("use_models", false))
	if use_models:
		mesh_instance = visual.get("mesh") as MeshInstance3D
		leg_l = visual.get("leg_l") as MeshInstance3D
		leg_r = visual.get("leg_r") as MeshInstance3D
		gun = visual.get("gun") as Node3D
		muzzle = visual.get("muzzle") as MeshInstance3D
		rig_root = visual.get("root") as Node3D
		rig_torso = mesh_instance
		arms_arr = visual.get("arms", [])
		leg_base_y = 0.0
		if gun != null:
			gun_base = gun.position
		flash_parts = visual.get("flash_parts", [])
	else:
		mesh_instance = MeshInstance3D.new()
		var capsule := CapsuleMesh.new()
		capsule.radius = 0.4
		capsule.height = 1.4
		mesh_instance.mesh = capsule
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.45, 0.46, 0.40, 1.0)
		mesh_instance.material_override = mat
		enemy.add_child(mesh_instance)

		head = MeshInstance3D.new()
		var hbox := BoxMesh.new()
		hbox.size = Vector3(0.35, 0.25, 0.35)
		head.mesh = hbox
		var hmat := StandardMaterial3D.new()
		hmat.albedo_color = Color(0.25, 0.28, 0.22, 1.0)
		head.material_override = hmat
		head.position = Vector3(0, 0.85, 0)
		enemy.add_child(head)

		leg_l = MeshInstance3D.new()
		var leg_box := BoxMesh.new()
		leg_box.size = Vector3(0.16, 0.55, 0.18)
		leg_l.mesh = leg_box
		var leg_mat := StandardMaterial3D.new()
		leg_mat.albedo_color = Color(0.28, 0.30, 0.26, 1.0)
		leg_l.material_override = leg_mat
		leg_l.position = Vector3(-0.12, -0.55, 0)
		enemy.add_child(leg_l)
		leg_r = leg_l.duplicate() as MeshInstance3D
		leg_r.position = Vector3(0.12, -0.55, 0)
		enemy.add_child(leg_r)

		var arm_l := MeshInstance3D.new()
		var arm_box := BoxMesh.new()
		arm_box.size = Vector3(0.12, 0.45, 0.14)
		arm_l.mesh = arm_box
		var arm_mat := StandardMaterial3D.new()
		arm_mat.albedo_color = Color(0.36, 0.38, 0.32, 1.0)
		arm_l.material_override = arm_mat
		arm_l.position = Vector3(-0.32, 0.25, 0)
		arm_l.rotation_degrees = Vector3(-20, 0, 0)
		enemy.add_child(arm_l)
		var arm_r := arm_l.duplicate() as MeshInstance3D
		arm_r.position = Vector3(0.32, 0.25, -0.05)
		arm_r.rotation_degrees = Vector3(-55, 0, 0)
		enemy.add_child(arm_r)
		arms_arr = [arm_l, arm_r]
		rig_torso = mesh_instance

		var pack := MeshInstance3D.new()
		var pbox := BoxMesh.new()
		pbox.size = Vector3(0.28, 0.35, 0.16)
		pack.mesh = pbox
		var pmat := StandardMaterial3D.new()
		pmat.albedo_color = Color(0.26, 0.24, 0.18, 1.0)
		pack.material_override = pmat
		pack.position = Vector3(0, 0.35, 0.28)
		enemy.add_child(pack)

		gun = MeshInstance3D.new()
		var gun_box := BoxMesh.new()
		gun_box.size = Vector3(0.08, 0.08, 0.5)
		(gun as MeshInstance3D).mesh = gun_box
		var gmat := StandardMaterial3D.new()
		gmat.albedo_color = Color(0.15, 0.15, 0.15, 1.0)
		(gun as MeshInstance3D).material_override = gmat
		gun.position = Vector3(0.28, 0.35, -0.35)
		enemy.add_child(gun)
		muzzle = MeshInstance3D.new()
		var muzzle_box := BoxMesh.new()
		muzzle_box.size = Vector3(0.07, 0.07, 0.07)
		muzzle.mesh = muzzle_box
		var mmat := StandardMaterial3D.new()
		mmat.albedo_color = Color(1.0, 0.8, 0.3, 1.0)
		mmat.emission_enabled = true
		mmat.emission = Color(1.0, 0.7, 0.2, 1.0)
		mmat.emission_energy_multiplier = 2.0
		muzzle.material_override = mmat
		muzzle.position = Vector3(0.0, 0.0, -0.32)
		muzzle.visible = false
		gun.add_child(muzzle)

	var label := Label3D.new()
	label.text = "%s  HP %d/%d" % [enemy_name, max_health, max_health]
	label.position = Vector3(0, 1.32, 0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 36
	label.pixel_size = 0.0042
	label.outline_size = 6
	label.modulate = Color(0.90, 0.86, 0.80, 1.0)
	label.visible = false
	enemy.add_child(label)

	var hp_bar := MeshInstance3D.new()
	var hp_box := BoxMesh.new()
	hp_box.size = Vector3(0.8, 0.06, 0.04)
	hp_bar.mesh = hp_box
	var hbmat := StandardMaterial3D.new()
	hbmat.albedo_color = Color(0.52, 0.58, 0.36, 1.0)
	hp_bar.material_override = hbmat
	hp_bar.position = Vector3(0, 1.12, 0)
	hp_bar.visible = false
	enemy.add_child(hp_bar)

	var aim_glint: MeshInstance3D = null
	if gun != null:
		aim_glint = MeshInstance3D.new()
		aim_glint.name = "AimGlint"
		var glint_mesh := SphereMesh.new()
		glint_mesh.radius = 0.035
		glint_mesh.height = 0.07
		aim_glint.mesh = glint_mesh
		var glint_mat := StandardMaterial3D.new()
		glint_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glint_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glint_mat.albedo_color = Color(1.0, 0.68, 0.32, 0.78)
		aim_glint.material_override = glint_mat
		aim_glint.position = Vector3(0.0, 0.06, _weapon_muzzle_z(gun_id) - 0.04)
		aim_glint.visible = false
		gun.add_child(aim_glint)

	var cue := Label3D.new()
	cue.name = "AwarenessCue"
	cue.position = Vector3(0.0, 1.5, 0.0)
	cue.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	cue.font_size = 84
	cue.pixel_size = 0.0042
	cue.outline_size = 10
	cue.no_depth_test = true
	cue.modulate = Color(0.92, 0.74, 0.36, 0.92)
	cue.visible = false
	enemy.add_child(cue)

	var base_tint := Color(1.0, 1.0, 1.0, 1.0)
	var actor_meta: Variant = rig_root.get_meta("character_actor", null) if rig_root != null else null
	if actor_meta is CharacterActor:
		base_tint = (actor_meta as CharacterActor).material_tint

	_enemies.append({
		"index": index,
		"node": enemy,
		"mesh": mesh_instance,
		"head": head,
		"leg_l": leg_l,
		"leg_r": leg_r,
		"leg_base_y": leg_base_y,
		"gun": gun,
		"gun_base": gun_base,
		"muzzle": muzzle,
		"muzzle_t": 0.0,
		"anim_t": float(index) * 0.37,
		"hit_t": 0.0,
		"recoil": 0.0,
		"root": rig_root,
		"root_base_y": rig_root.position.y if rig_root != null else 0.0,
		"torso": rig_torso,
		"arms": arms_arr,
		"legs": [leg_l, leg_r],
		"id": enemy_id,
		"name": enemy_name,
		"health": max_health,
		"max_health": max_health,
		"armor": armor,
		"alive": true,
		"label": label,
		"hp_bar": hp_bar,
		"cue": cue,
		"damage_label_timer": 0.0,
		"aim_glint": aim_glint,
		"aiming": false,
		"aim_timer": 0.0,
		"aim_blend": 0.0,
		"burst_left": 0,
		"fire_cooldown": 1.0 + float(index) * 0.2,
		"damage": int(enemy_def.get("damage", 10)),
		"attack_range": float(enemy_def.get("attack_range", 8.0)),
		"use_models": use_models,
		"flash_parts": flash_parts,
		"role": "garrison",
		"objective_index": -1,
		"home": Vector3(pos.x, 0.0, pos.z),
		"leash_center": assault_flat,
		"leash_radius": float(_ensure_layout().get("assault_leash_radius", GARRISON_DEFAULT_LEASH)),
		"aggro_radius": clampf(float(enemy_def.get("vision_range", 40.0)), 32.0, 52.0),
		"alert_timer": 0.0,
		"aggro": false,
		"idle_time": float(index) * 0.7,
		"ai_role": str(ai_profile.get("role", EnemyAIRules.ROLE_INFANTRY)),
		"ai_profile": ai_profile,
		"squad_role": str(ai_profile.get("squad_role", EnemyAIRules.SQUAD_ROLE_ASSAULT)),
		"squad_id": -1,
		"squad_leader": -1,
		"squad_tactic": EnemyAIRules.TACTIC_PATROL,
		"flank_side": 0.0,
		"bound_phase": 0,
		"ai_state": EnemyAIRules.STATE_PATROL,
		"ai_state_time": 0.0,
		"awareness": 0.0,
		"lost_time": 0.0,
		"last_seen_pos": Vector3(pos.x, pos.y, pos.z),
		"stimulus_pos": Vector3(pos.x, pos.y, pos.z),
		"last_known_fresh": false,
		"behavior": EnemyAIRules.BEHAVIOR_PATROL,
		"cover_pos": Vector3.ZERO,
		"cover_valid": false,
		"cover_timer": float(index) * 0.17,
		"suppressed_timer": 0.0,
		"stagger_timer": 0.0,
		"comm_cooldown": 0.0,
		"callout_cooldown": 0.0,
		"death_reaction": "",
		"stride_dist": float(index) * 0.7,
		"locomotion_speed": 0.0,
		"stuck_timer": 0.0,
		"nudge_timer": 0.0,
		"nudge_side": 1.0 if index % 2 == 0 else -1.0,
		"prev_pos": Vector3(pos.x, pos.y, pos.z),
		"tint_flash_timer": 0.0,
		"tint_flashing": false,
		"base_tint": base_tint,
	})


func _build_briefing_overlay() -> void:
	if DisplayServer.get_name() == "headless":
		_briefing_active = false
		return
	_briefing_active = true
	_briefing_layer = CanvasLayer.new()
	_briefing_layer.layer = 10
	add_child(_briefing_layer)

	var dim := ColorRect.new()
	dim.name = "BriefingDim"
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.0, 0.0, 0.0, 0.34)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_briefing_layer.add_child(dim)

	var center := CenterContainer.new()
	center.name = "BriefingCenter"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_briefing_layer.add_child(center)

	var panel := UITheme.make_panel("hero", 22)
	panel.name = "BriefingPanel"
	panel.custom_minimum_size = Vector2(760, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vbox)

	var title := UITheme.make_label("MISSION BRIEFING", UITheme.FONT_TITLE, UITheme.COLOR_GOLD)
	title.name = "BriefingTitle"
	vbox.add_child(title)
	vbox.add_child(UITheme.make_divider())

	var body := UITheme.make_label("", 14, UITheme.COLOR_TEXT, true)
	body.name = "BriefingBody"
	body.custom_minimum_size = Vector2(712, 0)
	body.add_theme_constant_override("line_spacing", 3)
	var mission_name := str(_mission_def.get("name", "Mission"))
	var era := str(GameState.active_contract.era).to_upper() if GameState.active_contract != null else "WW1"
	var setting := _mission_setting()
	var lines: Array[String] = []
	var active_merc := GameState.get_active_merc()
	lines.append("Mission: %s" % mission_name)
	lines.append("Era / Setting: %s - %s" % [era, setting])
	lines.append(StoryCopy.briefing_company_note())
	lines.append("Enemy composition: %s" % _mission_enemy_summary())
	var camp_label := str(_ensure_layout().get("camp_label", "Allied forward camp"))
	var camp_description := str(_ensure_layout().get("camp_description", ""))
	if camp_description != "":
		lines.append("Insertion: %s - %s" % [camp_label, camp_description])
	else:
		lines.append("Insertion: %s" % camp_label)
	var assault_label := str(_ensure_layout().get("assault_label", ""))
	var local_defenders := (_ensure_layout().get("garrison_positions", []) as Array).size()
	if assault_label != "":
		lines.append("Final objective: %s (%d local defenders across the objective chain)" % [assault_label, local_defenders])
	else:
		lines.append("Local defenders across the objective chain: %d" % local_defenders)
	if _defense_configured():
		lines.append(
			"Optional: after the final objective, extract immediately or hold the captured position to repel %d counterattack waves."
			% [_defense_waves_list().size()]
		)
	if active_merc != null:
		var brief_person := GameState.get_merc_dict(active_merc.merc_uuid)
		lines.append("Mercenary: %s | %s" % [active_merc.display_name(), CompanyDisplay.signature_label(brief_person)])
	lines.append("Weapon: %s (%s)" % [_weapon_name, _weapon_id])
	lines.append("")
	lines.append("Objectives:")
	for i in range(GameState.objectives.size()):
		var obj: ObjectiveData = GameState.objectives[i]
		lines.append("%d. [%s] %s" % [i + 1, obj.kind.to_upper(), obj.description])
	lines.append("")
	lines.append(_briefing_controls_line())
	lines.append(StoryCopy.briefing_tip())
	body.text = "\n".join(lines)
	vbox.add_child(body)

	var prompt := UITheme.make_label("Press Enter / Left Click to deploy", UITheme.FONT_SMALL, UITheme.COLOR_GOLD_BRIGHT)
	prompt.name = "BriefingPrompt"
	vbox.add_child(prompt)
	MissionInput.allow_gameplay_mouse(_briefing_layer)


func _briefing_controls_line() -> String:
	return StoryCopy.controls_compact_line()


func _dismiss_briefing() -> void:
	if not _briefing_active:
		return
	_briefing_active = false
	_jump_lockout = _jump_lockout or Input.is_action_pressed("jump")
	if _briefing_layer != null:
		_briefing_layer.queue_free()
		_briefing_layer = null
	_apply_mouse_mode()
	_sync_hud_visibility()
	_play_audio("ui_confirm")
	_radio_message("Command: Forward camp secure. Move out to OBJ 1. Good hunting.")
	_update_mission_audio(0.0)


func _toggle_pause_menu() -> void:
	if _pause_active:
		_close_pause_menu()
	else:
		_open_pause_menu()


func _open_pause_menu() -> void:
	if _pause_active:
		return
	_pause_active = true
	_pause_help = null
	_aiming = false
	var audio_manager := _audio()
	if audio_manager != null and audio_manager.has_method("set_paused"):
		audio_manager.call("set_paused", true)
	_apply_mouse_mode()
	_sync_hud_visibility()
	_pause_layer = CanvasLayer.new()
	_pause_layer.name = "PauseLayer"
	_pause_layer.layer = 4
	add_child(_pause_layer)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.45)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_layer.add_child(dim)

	var center := CenterContainer.new()
	center.name = "PauseCenter"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_layer.add_child(center)

	var panel := UITheme.make_panel("modal", 22)
	panel.name = "PausePanel"
	panel.custom_minimum_size = Vector2(440, 0)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var title := UITheme.make_label("PAUSED", UITheme.FONT_TITLE, UITheme.COLOR_GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	vbox.add_child(title)
	vbox.add_child(UITheme.make_divider())

	var hint := UITheme.make_label(
		"Mission is still in progress." if _is_net_mode() else "Take a breather. The mission is paused.",
		UITheme.FONT_SMALL,
		UITheme.COLOR_MUTED,
		true
	)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.custom_minimum_size = Vector2(396, 0)
	vbox.add_child(hint)

	var controls_hint := UITheme.make_label(
		"WASD move | RMB aim | LMB fire | R reload | Hold E interact/extract | Esc pause",
		UITheme.FONT_MICRO,
		UITheme.COLOR_DIM,
		true
	)
	controls_hint.name = "PauseControlsHint"
	controls_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls_hint.custom_minimum_size = Vector2(396, 0)
	vbox.add_child(controls_hint)

	var resume := UITheme.make_button("Resume", "primary", Vector2(0, 40))
	resume.name = "ResumeButton"
	resume.pressed.connect(_close_pause_menu)
	vbox.add_child(resume)

	var manual := UITheme.make_button("Field Manual / Controls", "secondary", Vector2(0, 40))
	manual.name = "PauseHelpButton"
	manual.tooltip_text = "Replay the field manual: controls, aiming, revive, extraction and permadeath."
	manual.pressed.connect(_open_pause_help)
	vbox.add_child(manual)

	var abort := UITheme.make_button("Abort Mission", "danger", Vector2(0, 40))
	abort.name = "AbortMissionButton"
	abort.tooltip_text = "Abort the mission: no fee or rewards. The deployed mercenary returns to the roster; fallen mercenaries stay lost."
	abort.pressed.connect(func():
		_close_pause_menu(false)
		_request_abort()
	)
	vbox.add_child(abort)

	var note := UITheme.make_label(
		"Abort: no fee or rewards. The deployed mercenary returns to the roster; fallen mercenaries stay lost.",
		UITheme.FONT_MICRO,
		UITheme.COLOR_DIM,
		true
	)
	note.name = "PauseAbortNote"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.custom_minimum_size = Vector2(396, 0)
	vbox.add_child(note)
	UITheme.request_focus(resume)


func _open_pause_help() -> void:
	if not _pause_active:
		return
	if _pause_help == null:
		_pause_help = OnboardingOverlayScript.new()
		_pause_help.name = "PauseHelpOverlay"
		if _pause_layer != null:
			_pause_layer.add_child(_pause_help)
		_pause_help.closed.connect(_on_pause_help_closed)
	_pause_help.open(true)


func _on_pause_help_closed(_dont_show_again: bool, _skipped: bool) -> void:
	if _pause_help != null:
		_pause_help.visible = false
	if _pause_layer != null:
		UITheme.request_focus(_pause_layer.find_child("ResumeButton", true, false) as Control)


func _close_pause_menu(recapture: bool = true) -> void:
	if not _pause_active:
		return
	_pause_active = false
	var audio_manager := _audio()
	if audio_manager != null and audio_manager.has_method("set_paused"):
		audio_manager.call("set_paused", false)
	_pause_help = null
	if _pause_layer != null:
		_pause_layer.queue_free()
		_pause_layer = null
	if recapture:
		_apply_mouse_mode()
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_sync_hud_visibility()


func _update_feedback_fx(delta: float) -> void:
	_damage_flash = maxf(0.0, _damage_flash - delta * 1.8)
	_suppression_feedback_timer = maxf(0.0, _suppression_feedback_timer - delta)
	if _hud != null:
		_hud.set_damage_flash(_damage_flash)
		_hud.tick_events(delta)
		var vitals := _local_vitals()
		_hud.set_low_health_vignette(
			MissionHudScript.low_health_vignette_alpha(
				int(vitals.get("hp", 0)), str(vitals.get("state", "alive")), _world_anim_t
			)
		)
	elif _damage_flash_rect != null:
		_damage_flash_rect.color = Color(
			MissionHudScript.COLOR_DAMAGE_FLASH.r,
			MissionHudScript.COLOR_DAMAGE_FLASH.g,
			MissionHudScript.COLOR_DAMAGE_FLASH.b,
			_damage_flash * MissionHudScript.DAMAGE_FLASH_ALPHA
		)
	_hit_marker_timer = maxf(0.0, _hit_marker_timer - delta)
	_recoil_reset_timer = maxf(0.0, _recoil_reset_timer - delta)
	if _recoil_reset_timer <= 0.0:
		_recoil_shot_index = 0
	var rec_params := _runtime_weapon_params()
	var recovered := CombatBallistics.recover_recoil(
		_recoil_pitch, _recoil_yaw, float(rec_params.get("recoil_recovery", 9.0)), delta
	)
	_recoil_pitch = float(recovered.get("pitch", 0.0))
	_recoil_yaw = float(recovered.get("yaw", 0.0))
	_spread_bloom = maxf(
		0.0,
		_spread_bloom - maxf(0.0, float(rec_params.get("spread_recovery", 4.0))) * maxf(0.0, delta)
	)
	if _recoil_pivot != null:
		_recoil_pivot.rotation = Vector3(deg_to_rad(_recoil_pitch), -deg_to_rad(_recoil_yaw), 0.0)
	_muzzle_flash_timer = maxf(0.0, _muzzle_flash_timer - delta)
	if _muzzle_flash != null:
		_muzzle_flash.visible = _muzzle_flash_timer > 0.0
	if _muzzle_light != null:
		_muzzle_light.light_energy = 1.7 if _muzzle_flash_timer > 0.0 else 0.0
	if _is_local_player_dead() or _pause_active or _briefing_active:
		_aiming = false
		_trigger_held = false
		_queued_shot = false
		_sprint_fire_delay = 0.0
	_aim_blend = move_toward(_aim_blend, 1.0 if (_aiming and _reload_remaining <= 0.0 and not _is_local_player_dead()) else 0.0, delta * 7.5)
	_mouse_sway = _mouse_sway.lerp(Vector2.ZERO, clampf(delta * 7.0, 0.0, 1.0))
	var local_dead := _is_local_player_dead()
	var scoped := bool(_weapon_pose.get("scoped", false))
	var scope_alpha := MissionHudScript.scope_overlay_alpha(_aim_blend, scoped, local_dead)
	if _hud != null:
		var viewport_size := Vector2.ZERO
		if is_inside_tree() and get_viewport() != null:
			viewport_size = get_viewport().get_visible_rect().size
		_hud.set_scope_overlay(scope_alpha, viewport_size)
	if _weapon_holder != null:
		var hide_scoped_view := scoped and not local_dead and _aim_blend >= SCOPED_VIEW_HIDE_BLEND
		_weapon_holder.visible = not hide_scoped_view
	_apply_ads_sight_clearance(not local_dead and _aim_blend >= ADS_SIGHT_CLEARANCE_BLEND)
	if _camera != null:
		var ads_near := float(_weapon_pose.get("ads_near", CAMERA_NEAR_PLANE))
		_camera.near = lerpf(CAMERA_NEAR_PLANE, ads_near, clampf(_aim_blend, 0.0, 1.0))
	if _camera != null and not local_dead:
		var ads_fov := float(_weapon_pose.get("ads_fov", 52.0))
		var fov_scale := _base_fov / BASE_CAMERA_FOV
		var scaled_ads_fov := clampf(ads_fov * fov_scale, 20.0, _base_fov)
		var target_fov := lerpf(_base_fov, scaled_ads_fov, _aim_blend)
		_camera.fov = lerpf(_camera.fov, target_fov, clampf(delta * 12.0, 0.0, 1.0))
	if _crosshair_label != null:
		var reticle := MissionHudScript.reticle_state(
			_aim_blend,
			_hit_marker_timer,
			_reload_remaining,
			local_dead,
			_hit_marker_headshot,
			_current_spread_ratio()
		)
		_crosshair_label.visible = bool(reticle.get("visible", false))
		_crosshair_label.text = str(reticle.get("text", ""))
		_crosshair_label.add_theme_color_override("font_color", reticle.get("color", MissionHudScript.COLOR_BONE) as Color)
		_crosshair_label.scale = Vector2.ONE
	_weapon_recoil = lerpf(_weapon_recoil, 0.0, clampf(delta * 9.0, 0.0, 1.0))
	var bob_scale := 1.0 - _aim_blend * 0.92
	var bob_x := (sin(_bob_time * 0.5) * 0.008 + sin(_bob_time * 0.25) * 0.003) * _bob_amount * bob_scale
	var bob_y := (sin(_bob_time) * 0.012 + cos(_bob_time * 0.5) * 0.003) * _bob_amount * bob_scale
	var idle_x := sin(_world_anim_t * 1.3) * 0.0022 * (1.0 - _aim_blend * 0.90)
	var idle_y := sin(_world_anim_t * 2.1 + 0.7) * 0.0018 * (1.0 - _aim_blend * 0.90)
	var sway_scale := 1.0 - _aim_blend * 0.88
	var sway_pitch := rad_to_deg(clampf(-_mouse_sway.y * 0.0008, -0.025, 0.025) * sway_scale)
	var sway_yaw := rad_to_deg(clampf(-_mouse_sway.x * 0.0009, -0.03, 0.03) * sway_scale)
	var reload_dip := 0.0
	var reload_rot := 0.0
	var reload_roll := 0.0
	var reload_yaw := 0.0
	var reload_t := 0.0
	if _reload_remaining > 0.0 and _reload_time > 0.0:
		reload_t = 1.0 - clampf(_reload_remaining / _reload_time, 0.0, 1.0)
		var r_env := sin(reload_t * PI)
		reload_dip = -0.11 * r_env
		reload_rot = 22.0 * r_env
		reload_roll = 26.0 * r_env
		reload_yaw = 9.0 * sin(reload_t * TAU)
	var ads_pos: Vector3 = _weapon_pose.get("ads_pos", _weapon_base_pos)
	var ads_rot: Vector3 = _weapon_pose.get("ads_rot", _weapon_base_rot)
	var pose_pos := _weapon_base_pos.lerp(ads_pos, _aim_blend)
	var pose_rot := _weapon_base_rot.lerp(ads_rot, _aim_blend)
	var muzzle_kick := _weapon_recoil * (1.0 - _aim_blend * 0.25)
	if _weapon_holder != null:
		var pose_frac := clampf(delta * 16.0, 0.0, 1.0)
		var target_pos := pose_pos + Vector3(bob_x + idle_x, bob_y + idle_y + reload_dip, muzzle_kick)
		var recoil_view_yaw := -clampf(_recoil_yaw, -6.0, 6.0) * 0.35
		var target_rot_deg := pose_rot + Vector3(-muzzle_kick * 35.0 + reload_rot + sway_pitch, sway_yaw + reload_yaw + recoil_view_yaw, reload_roll)
		_weapon_holder.position = _weapon_holder.position.lerp(target_pos, pose_frac)
		_weapon_holder.rotation_degrees = _weapon_holder.rotation_degrees.lerp(target_rot_deg, pose_frac)
	elif _weapon_mesh != null:
		_weapon_mesh.position = pose_pos + Vector3(bob_x + idle_x, bob_y + idle_y + reload_dip, muzzle_kick)
		_weapon_mesh.rotation_degrees = pose_rot + Vector3(-muzzle_kick * 35.0 + reload_rot + sway_pitch, sway_yaw + reload_yaw, reload_roll)
	if _viewmodel_rig != null:
		var show_arms := _weapon_holder != null and _weapon_holder.visible
		_viewmodel_rig.visible = show_arms
		if show_arms and _weapon_holder != null:
			_viewmodel_rig.update_pose(_weapon_holder, _aim_blend, reload_t)
	if _weapon_mag != null:
		var mag_pos := Vector3(0, -0.16, -0.05)
		if reload_t > 0.0:
			var dip := sin(clampf(reload_t * 1.6, 0.0, 1.0) * PI) * -0.18
			mag_pos = Vector3(0, -0.16 + dip, -0.05 + sin(reload_t * PI) * 0.03)
		_weapon_mag.position = mag_pos
	_damage_dir_timer = maxf(0.0, _damage_dir_timer - delta)
	if _damage_dir_label != null:
		if _damage_dir_timer > 0.0 and _player != null and _camera != null:
			var to_src := _last_damage_source - _node_world_pos(_player)
			to_src.y = 0.0
			if to_src.length() > 0.1:
				var cam_forward := -_camera.transform.basis.z if not _camera.is_inside_tree() else -_camera.global_transform.basis.z
				cam_forward.y = 0.0
				var cam_right := _camera.transform.basis.x if not _camera.is_inside_tree() else _camera.global_transform.basis.x
				cam_right.y = 0.0
				cam_forward = cam_forward.normalized()
				cam_right = cam_right.normalized()
				var dir := to_src.normalized()
				var forward_dot := cam_forward.dot(dir)
				var right_dot := cam_right.dot(dir)
				_damage_dir_label.text = MissionHudScript.damage_direction_text(forward_dot, right_dot)
			else:
				_damage_dir_label.text = "HIT"
		else:
			_damage_dir_label.text = ""
	_banner_timer = maxf(0.0, _banner_timer - delta)
	if _banner_label != null:
		if _banner_timer <= 0.0:
			_banner_label.text = ""
		else:
			_banner_label.modulate.a = MissionHudScript.banner_alpha(_banner_timer)
	_update_waypoint()
	_world_anim_t += delta
	_update_weather_fx(delta)
	_update_transient_fx(delta)
	_update_ambient_battle(delta)
	for i in range(_objective_markers.size()):
		var m := _objective_markers[i] as Node3D
		if m == null:
			continue
		var obj_label := m.get_node_or_null("ObjectiveLabel") as Label3D
		if obj_label != null:
			var completed_obj := i < GameState.objectives.size() and GameState.objectives[i].is_completed()
			var near_obj := _player != null and _flat_distance_2d(_player.position, m.position) <= 16.0
			obj_label.visible = near_obj and not completed_obj
		var spinner := m.get_node_or_null("Spinner") as Node3D
		if spinner == null:
			continue
		var bob := sin(_world_anim_t * 2.0 + float(i)) * 0.05
		spinner.position.y = 1.45 + bob
		spinner.rotation.y += delta * 0.5
		var pulse := 1.0 + sin(_world_anim_t * 3.0 + float(i)) * 0.02
		spinner.scale = Vector3(pulse, pulse, pulse)
	if _extraction_area != null:
		var parent := _extraction_area.get_parent() as Node3D
		if parent != null:
			var ready := GameState.can_extract()
			var epulse := (1.0 + sin(_world_anim_t * 2.5) * 0.012) if ready else 1.0
			parent.scale = Vector3(epulse, epulse, epulse)
			var pad_ring := parent.get_node_or_null("PadRing") as Node3D
			if pad_ring != null and ready:
				pad_ring.rotation.y += delta * 0.12
			if _extraction_light != null:
				_extraction_light.light_energy = (0.62 + sin(_world_anim_t * 4.0) * 0.18) if ready else 0.12
	_update_player_visuals(delta)
	for prop in _animated_props:
		var node := prop.get("node") as Node3D
		if node == null:
			continue
		var kind := str(prop.get("kind", ""))
		if kind == "flag":
			var base_pos: Vector3 = prop.get("base_pos", node.position)
			node.rotation.y = sin(_world_anim_t * 2.4) * 0.25
			node.position = base_pos + Vector3(sin(_world_anim_t * 2.4) * 0.05, 0, 0)
		elif kind == "smoke":
			var phase := float(prop.get("phase", 0.0))
			var t := fmod(_world_anim_t * 0.35 + phase, 1.0)
			var base_pos: Vector3 = prop.get("base_pos", node.position)
			var rise := float(prop.get("rise", 1.2))
			node.position = base_pos + Vector3(sin(_world_anim_t + phase) * 0.08, t * rise, cos(_world_anim_t * 0.7 + phase) * 0.08)
			node.scale = Vector3.ONE * (0.7 + t * 0.8)
		elif kind == "fire_glow":
			var phase := float(prop.get("phase", 0.0))
			var mat := prop.get("material") as StandardMaterial3D
			if mat != null:
				var color: Color = prop.get("color", Color(1.0, 0.55, 0.25, 1.0))
				var base_alpha := float(prop.get("base_alpha", 0.5))
				var flick := 0.78 + 0.16 * sin(_world_anim_t * 9.0 + phase) + 0.06 * sin(_world_anim_t * 17.3 + phase * 2.1)
				mat.albedo_color = Color(color.r, color.g, color.b, clampf(base_alpha * flick, 0.0, 0.9))
				var pulse := 0.9 + 0.12 * sin(_world_anim_t * 6.3 + phase * 1.3)
				node.scale = Vector3(pulse, pulse * 1.05, pulse)
		elif kind == "searchlight":
			var base_rot: Vector3 = prop.get("base_rot", node.rotation_degrees)
			var phase := float(prop.get("phase", 0.0))
			node.rotation_degrees = Vector3(base_rot.x, base_rot.y + sin(_world_anim_t * 0.18 + phase) * 22.0, base_rot.z)
		elif kind == "birds":
			var base_pos: Vector3 = prop.get("base_pos", node.position)
			var phase := float(prop.get("phase", 0.0))
			node.position = base_pos + Vector3(
				cos(_world_anim_t * 0.14 + phase) * 18.0 - 18.0,
				sin(_world_anim_t * 0.33 + phase) * 1.4,
				sin(_world_anim_t * 0.14 + phase) * 14.0
			)
			node.rotation.y = -_world_anim_t * 0.14 + phase
			var birds: Array = prop.get("children", [])
			for ci in range(birds.size()):
				var bird := birds[ci] as Node3D
				if bird != null:
					bird.rotation.z = sin(_world_anim_t * 7.5 + float(ci) * 1.9) * 0.26
		elif kind == "liveliness_patrol":
			var patrol_node := prop.get("node") as Node3D
			if patrol_node == null:
				continue
			var route: Dictionary = prop.get("route", {})
			var route_mid: Vector3 = prop.get("mid", Vector3.ZERO)
			var observer := _liveliness_observer_pos()
			var patrol_active: bool = Vector2(route_mid.x - observer.x, route_mid.z - observer.z).length() <= LivelinessRules.PATROL_VISIBLE_RADIUS
			patrol_node.visible = patrol_active
			if not patrol_active:
				continue
			var sample: Dictionary = LivelinessRules.patrol_sample(route, _world_anim_t)
			var sample_pos: Vector3 = sample.get("pos", Vector3.ZERO)
			var step_phase := float(sample.get("step_phase", 0.0))
			var bob := absf(sin(step_phase)) * 0.025
			patrol_node.position = Vector3(sample_pos.x, _terrain_height(sample_pos.x, sample_pos.z) + 0.03 + bob, sample_pos.z)
			patrol_node.rotation.y = float(sample.get("yaw", 0.0))
			var squad: Array = patrol_node.get_children()
			for si in range(squad.size()):
				var member := squad[si] as Node3D
				if member != null:
					member.position.y = absf(sin(step_phase + float(si) * 1.8)) * 0.018
		elif kind == "liveliness_sentry":
			var sentry_node := prop.get("node") as Node3D
			if sentry_node == null:
				continue
			var sentry_base: Vector3 = prop.get("base_pos", sentry_node.position)
			var sentry_observer := _liveliness_observer_pos()
			var sentry_active: bool = Vector2(sentry_base.x - sentry_observer.x, sentry_base.z - sentry_observer.z).length() <= LivelinessRules.SENTRY_VISIBLE_RADIUS
			sentry_node.visible = sentry_active
			if not sentry_active:
				continue
			var pose: Dictionary = LivelinessRules.sentry_pose(_world_anim_t, float(prop.get("base_yaw", 0.0)), float(prop.get("phase", 0.0)))
			sentry_node.position = sentry_base + Vector3(0.0, float(pose.get("bob", 0.0)), 0.0)
			sentry_node.rotation.y = float(pose.get("yaw", 0.0))
		elif kind == "liveliness_flag":
			var flag_node := prop.get("node") as Node3D
			if flag_node == null:
				continue
			var flag_pose: Dictionary = LivelinessRules.flag_pose(_world_anim_t, float(prop.get("base_yaw", 0.0)), float(prop.get("phase", 0.0)))
			flag_node.position = (prop.get("base_pos", flag_node.position) as Vector3) + (flag_pose.get("offset", Vector3.ZERO) as Vector3)
			flag_node.rotation.y = float(flag_pose.get("yaw", 0.0))


func _maybe_spawn_reinforcements() -> void:
	if _defense_configured():
		_sync_defense_phase_from_objectives()
		return
	var completed := 0
	for obj in GameState.objectives:
		if obj.is_completed():
			completed += 1
	if completed >= 1:
		_spawn_reinforcement_wave()


# Living battlefield + assault/defense integration block.

func _flat_distance_2d(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _mission_objective_meta(index: int) -> Dictionary:
	if _layout.is_empty():
		_ensure_layout()
	var metas: Array = _layout.get("mission_objectives", [])
	if index >= 0 and index < metas.size() and typeof(metas[index]) == TYPE_DICTIONARY:
		return metas[index]
	return {}


func _objective_kind_for(index: int, fallback: String = "") -> String:
	if fallback != "":
		return fallback
	var meta := _mission_objective_meta(index)
	if meta.is_empty():
		return "capture"
	return str(meta.get("kind", "capture"))


func _objective_position(index: int) -> Vector3:
	var meta := _mission_objective_meta(index)
	if not meta.is_empty():
		return meta.get("position", Vector3.ZERO)
	if index >= 0 and index < _objective_markers.size():
		return (_objective_markers[index] as Node3D).position
	return Vector3.ZERO


func _objective_enemy_indices_for(index: int) -> Array[int]:
	var result: Array[int] = []
	if index >= 0 and index < _objective_enemy_indices.size():
		for raw in _objective_enemy_indices[index]:
			result.append(int(raw))
		return result
	for enemy in _enemies:
		if int(enemy.get("objective_index", -1)) == index:
			result.append(int(enemy.get("index", -1)))
	return result


func _objective_enemies_alive(index: int) -> int:
	var alive := 0
	for raw_idx in _objective_enemy_indices_for(index):
		var enemy := _enemy_by_index(int(raw_idx))
		if not enemy.is_empty() and bool(enemy.get("alive", false)):
			alive += 1
	return alive


func _objective_is_required(index: int) -> bool:
	if index < 0 or index >= GameState.objectives.size():
		return false
	return not bool(GameState.objectives[index].optional)


func _objective_chain_ready(index: int) -> bool:
	for previous_index in range(index):
		if not _objective_is_required(previous_index):
			continue
		if not GameState.objectives[previous_index].is_completed():
			return false
	return true


func _camp_safe_radius() -> float:
	if _layout.is_empty():
		_ensure_layout()
	return maxf(12.0, float(_layout.get("camp_safe_radius", float(_layout.get("camp_radius", 22.0)) + 10.0)))


func _in_safe_camp(pos: Vector3) -> bool:
	if _layout.is_empty():
		_ensure_layout()
	var center: Vector3 = _layout.get("camp_center", Vector3.ZERO)
	return _flat_distance_2d(pos, center) <= _camp_safe_radius()


func _clamp_outside_safe_camp(pos: Vector3, desired: Vector3, delta: float) -> Vector3:
	if desired.length() < 0.0001 or _layout.is_empty():
		return desired
	var center: Vector3 = _layout.get("camp_center", Vector3.ZERO)
	var safe := _camp_safe_radius()
	var next_flat := pos + desired * delta
	var from_center := Vector3(next_flat.x - center.x, 0.0, next_flat.z - center.z)
	if from_center.length() >= safe:
		return desired
	var current_from_center := Vector3(pos.x - center.x, 0.0, pos.z - center.z)
	if current_from_center.length() < 0.01:
		return desired
	var push_dir := current_from_center.normalized()
	var required_step := maxf(0.0, safe - current_from_center.length() + 0.1) / maxf(delta, 0.0001)
	return push_dir * maxf(desired.length(), required_step)


func _key_objective_completed() -> bool:
	if _layout.is_empty():
		_ensure_layout()
	var final_index := int(_layout.get("final_objective_index", -1))
	if final_index >= 0 and final_index < GameState.objectives.size():
		return GameState.objectives[final_index].is_completed()
	return _capture_objective_completed()


func _defend_objective_state(index: int) -> Dictionary:
	var meta := _mission_objective_meta(index)
	var duration := maxf(1.0, float(meta.get("duration_seconds", 8.0)))
	var progress := clampf(float(_defend_progress.get(index, 0.0)), 0.0, duration)
	return {"progress": progress, "duration": duration}


func _active_defend_objective_index() -> int:
	for i in range(GameState.objectives.size()):
		var obj: ObjectiveData = GameState.objectives[i]
		if obj.is_completed() or obj.optional:
			continue
		if _objective_kind_for(i, str(obj.kind)) != "defend" and _objective_kind_for(i, str(obj.kind)) != "hold":
			continue
		if _objective_chain_ready(i):
			return i
	return -1


func _assault_position() -> Vector3:
	return _ensure_layout().get("assault_position", Vector3.ZERO)


func _assault_position_flat() -> Vector3:
	var raw := _assault_position()
	return Vector3(raw.x, 0.0, raw.z)


func _assault_radius() -> float:
	return maxf(4.0, float(_ensure_layout().get("assault_radius", 22.0)))


func _assault_gate_enabled() -> bool:
	if _layout.is_empty():
		return false
	return bool(_layout.get("assault_enabled", false))


func _defense_configured() -> bool:
	if _layout.is_empty():
		return false
	return not (_layout.get("defense_waves", []) as Array).is_empty()


func _defense_waves_list() -> Array:
	var waves: Array = []
	if _layout.is_empty():
		return waves
	for raw_wave in _layout.get("defense_waves", []):
		var count := int(raw_wave)
		if count > 0:
			waves.append(count)
	return waves


func _defense_bonus_config() -> float:
	if _layout.is_empty():
		return 0.0
	return clampf(float(_layout.get("defense_bonus_percent", 0.0)), 0.0, 1.0)


func _defense_bonus_percent_int() -> int:
	return int(round(_defense_bonus_percent * 100.0))


func _reset_defense_state() -> void:
	_defense_initialized = true
	_defense_waves = _defense_waves_list()
	_defense_bonus_percent = _defense_bonus_config()
	_defense_wave_index = 0
	_defense_wave_enemies.clear()
	_defense_wave_delay = 0.0
	_defense_completed = false
	_defense_bonus_earned = false
	_defense_offer_notified = false
	_defense_phase = "locked" if not _defense_waves.is_empty() else "none"


func _ensure_defense_initialized() -> void:
	if not _defense_initialized:
		_reset_defense_state()


func _capture_objective_completed() -> bool:
	for obj in GameState.objectives:
		if obj.kind == "capture" and obj.is_completed():
			return true
	return false


func _assault_garrison_indices() -> Array[int]:
	if not _layout.is_empty():
		var final_index := int(_layout.get("final_objective_index", -1))
		if final_index >= 0 and final_index < _objective_enemy_indices.size():
			return _objective_enemy_indices_for(final_index)
	if not _garrison_enemy_indices.is_empty():
		return _garrison_enemy_indices
	var fallback: Array[int] = []
	for enemy in _enemies:
		if str(enemy.get("role", "garrison")) != "counterattack":
			fallback.append(int(enemy.get("index", -1)))
	return fallback


func _assault_garrison_alive() -> int:
	var alive := 0
	for idx in _assault_garrison_indices():
		var enemy := _enemy_by_index(idx)
		if enemy.is_empty():
			continue
		if bool(enemy.get("alive", false)):
			alive += 1
	return alive


func _sync_defense_phase_from_objectives() -> void:
	_ensure_defense_initialized()
	if _defense_waves.is_empty():
		return
	if _defense_phase == "locked" and _key_objective_completed():
		_defense_phase = "available"
	if _defense_phase == "available" and not _defense_offer_notified:
		_defense_offer_notified = true
		_notify_feedback(
			"Key position seized: extract now, or hold E at the position to defend.",
			MissionHudScript.COLOR_OLIVE
		)


func _defense_hud_hint() -> String:
	if not _defense_initialized:
		return ""
	if _defense_phase == "available":
		return "OPTIONAL DEFENSE: hold E at captured position"
	if _defense_phase == "active":
		return "DEFENDING WAVE %d/%d - %d HOSTILES" % [
			_defense_wave_index + 1,
			_defense_waves.size(),
			_defense_wave_alive(),
		]
	if _defense_phase == "repelled":
		return "POSITION HELD - DEFENSE BONUS SECURED"
	return ""


func _defense_wave_alive() -> int:
	var alive := 0
	for idx in _defense_wave_enemies:
		var enemy := _enemy_by_index(int(idx))
		if not enemy.is_empty() and bool(enemy.get("alive", false)):
			alive += 1
	return alive


func _defense_state_snapshot() -> Dictionary:
	if not _defense_initialized:
		return {}
	return {
		"phase": _defense_phase,
		"wave_index": _defense_wave_index,
		"wave_enemies": _defense_wave_enemies.duplicate(),
		"wave_delay": _defense_wave_delay,
		"bonus_earned": _defense_bonus_earned,
		"completed": _defense_completed,
	}


func _earned_defense_bonus() -> float:
	if not _defense_initialized or not _defense_bonus_earned:
		return 0.0
	return clampf(_defense_bonus_percent, 0.0, 1.0)


func _request_start_defense() -> void:
	if _is_net_mode():
		if multiplayer.is_server():
			_host_start_defense(multiplayer.get_unique_id())
		else:
			rpc_id(1, "_request_start_defense_rpc")
		return
	_begin_defense()


func _host_start_defense(peer_id: int) -> bool:
	if _is_net_mode() and not multiplayer.is_server():
		return false
	if not _is_net_mode():
		return _begin_defense()
	var state := str(_player_state_by_peer.get(peer_id, "alive"))
	if state == "dead" or state == "downed":
		return false
	var node := _players_by_peer.get(peer_id, null) as Node3D
	if node == null or not is_instance_valid(node):
		return false
	var node_pos := node.global_position if node.is_inside_tree() else node.position
	if _flat_distance_2d(node_pos, _assault_position_flat()) > _assault_radius() + 6.0:
		return false
	return _begin_defense()


func _begin_defense() -> bool:
	_ensure_defense_initialized()
	if _defense_waves.is_empty():
		return false
	if _defense_phase != "available":
		return false
	if not _key_objective_completed():
		return false
	if _defense_phase == "repelled":
		return false
	_defense_phase = "active"
	_defense_wave_index = 0
	_defense_completed = false
	_defense_bonus_earned = false
	_defense_wave_delay = 0.0
	_defense_wave_enemies.clear()
	_spawn_defense_wave(0)
	return true


@rpc("any_peer", "reliable")
func _request_start_defense_rpc() -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0:
		return
	_host_start_defense(sender)


func _spawn_defense_wave(wave_idx: int) -> void:
	_ensure_defense_initialized()
	if wave_idx < 0 or wave_idx >= _defense_waves.size():
		return
	var count := int(_defense_waves[wave_idx])
	var enemy_ids: Array = _mission_def.get("enemy_ids", [])
	if enemy_ids.is_empty():
		enemy_ids = _content.get_default_enemy_ids()
	var layout := _ensure_layout()
	var wave_spawns: Array = layout.get("defense_wave_spawns", [])
	if wave_spawns.is_empty():
		wave_spawns = layout.get("reinforcement_spawns", [])
	if wave_spawns.is_empty():
		wave_spawns = [_assault_position()]
	var assault_flat := _assault_position_flat()
	var new_indices: Array[int] = []
	var specs: Array = []
	for i in range(count):
		var raw_pos: Vector3 = wave_spawns[(i + wave_idx * 2) % wave_spawns.size()]
		var enemy_id := str(enemy_ids[(i + wave_idx) % maxi(1, enemy_ids.size())])
		var spawn_pos := Vector3(raw_pos.x, _terrain_height(raw_pos.x, raw_pos.z) + 1.0, raw_pos.z)
		var idx := _enemies.size()
		_spawn_enemy(idx, spawn_pos, enemy_id)
		var enemy := _enemy_by_index(idx)
		if not enemy.is_empty():
			enemy["role"] = "counterattack"
			enemy["home"] = Vector3(raw_pos.x, 0.0, raw_pos.z)
			enemy["leash_center"] = assault_flat
			enemy["leash_radius"] = DEFENSE_WAVE_LEASH
			enemy["aggro_radius"] = clampf(float(enemy.get("aggro_radius", 42.0)), 38.0, 54.0)
			enemy["alert_timer"] = 0.0
			enemy["aggro"] = false
			enemy["wave_index"] = wave_idx
			enemy["fire_cooldown"] = 1.0 + float(i) * 0.25
			var node := enemy.get("node") as Node3D
			if node != null:
				var to_objective := assault_flat - Vector3(spawn_pos.x, 0.0, spawn_pos.z)
				if to_objective.length() > 0.5:
					node.rotation.y = atan2(to_objective.x, to_objective.z)
		new_indices.append(idx)
		specs.append({"index": idx, "id": enemy_id, "pos": spawn_pos, "role": "counterattack"})
	_assign_mission_squads(new_indices)
	_defense_wave_enemies = new_indices
	_defense_wave_delay = 0.0
	_combat_audio_timer = 6.0
	_notify_feedback(
		"Counterattack wave %d/%d incoming: %d hostiles!" % [wave_idx + 1, _defense_waves.size(), count],
		MissionHudScript.COLOR_RUST
	)
	_show_banner("COUNTERATTACK %d/%d" % [wave_idx + 1, _defense_waves.size()], MissionHudScript.COLOR_RUST)
	_play_audio("wave_warning")
	_radio_message(
		"Counterattack wave %d of %d inbound. Hold the position!" % [wave_idx + 1, _defense_waves.size()],
		MissionHudScript.COLOR_RUST
	)
	_update_mission_audio(0.0)
	_broadcast_defense_state(specs)


func _update_defense(delta: float) -> void:
	if not _defense_initialized or not _local_authority():
		return
	if _defense_phase != "active":
		return
	if _defense_wave_alive() > 0:
		return
	if _defense_wave_index + 1 < _defense_waves.size():
		if _defense_wave_delay <= 0.0:
			_defense_wave_delay = maxf(0.5, float(_ensure_layout().get("defense_wave_delay", 4.0)))
			_broadcast_defense_state()
		_defense_wave_delay = maxf(0.0, _defense_wave_delay - delta)
		if _defense_wave_delay <= 0.0:
			_defense_wave_index += 1
			_spawn_defense_wave(_defense_wave_index)
		return
	_defense_phase = "repelled"
	_defense_completed = true
	_defense_bonus_earned = true
	_defense_wave_enemies.clear()
	_defense_wave_delay = 0.0
	_notify_feedback("Position held! Defense bonus secured.", MissionHudScript.COLOR_OLIVE)
	_show_banner("POSITION HELD  |  DEFENSE BONUS", MissionHudScript.COLOR_OLIVE)
	_play_audio("extraction_chime")
	_radio_message("Position held. Bonus secured. Proceed to exfil.", MissionHudScript.COLOR_OLIVE)
	_update_mission_audio(0.0)
	_broadcast_defense_state()


func _broadcast_defense_state(spawn_specs: Array = []) -> void:
	if not _is_net_mode() or not multiplayer.is_server() or not is_inside_tree():
		return
	var payload := _defense_state_snapshot()
	payload["spawn"] = spawn_specs.duplicate(true)
	rpc("_net_defense_state", payload)


@rpc("authority", "reliable")
func _net_defense_state(payload: Dictionary) -> void:
	if _is_net_mode() and multiplayer.is_server():
		return
	_apply_defense_state(payload)


func _apply_defense_state(payload: Dictionary) -> void:
	if payload.is_empty():
		return
	_ensure_defense_initialized()
	var spawned_wave := false
	for raw_spec in payload.get("spawn", []):
		if typeof(raw_spec) != TYPE_DICTIONARY:
			continue
		var spec: Dictionary = raw_spec
		var idx := int(spec.get("index", -1))
		if idx < 0 or not _enemy_by_index(idx).is_empty():
			continue
		var spawn_pos: Vector3 = spec.get("pos", Vector3.ZERO)
		var enemy_id := str(spec.get("id", "german_soldier"))
		_spawn_enemy(idx, spawn_pos, enemy_id)
		spawned_wave = true
		var created := _enemy_by_index(idx)
		if not created.is_empty():
			var assault_flat := _assault_position_flat()
			created["role"] = "counterattack"
			created["home"] = Vector3(spawn_pos.x, 0.0, spawn_pos.z)
			created["leash_center"] = assault_flat
			created["leash_radius"] = DEFENSE_WAVE_LEASH
			created["aggro_radius"] = clampf(float(created.get("aggro_radius", 42.0)), 38.0, 54.0)
			created["alert_timer"] = 0.0
			created["aggro"] = false
			created["wave_index"] = int(payload.get("wave_index", 0))
			var created_node := created.get("node") as Node3D
			if created_node != null:
				var to_objective := assault_flat - Vector3(spawn_pos.x, 0.0, spawn_pos.z)
				if to_objective.length() > 0.5:
					created_node.rotation.y = atan2(to_objective.x, to_objective.z)
	var was_repelled := _defense_phase == "repelled"
	_defense_phase = str(payload.get("phase", _defense_phase))
	_defense_wave_index = int(payload.get("wave_index", _defense_wave_index))
	_defense_wave_enemies.clear()
	for raw_idx in payload.get("wave_enemies", []):
		_defense_wave_enemies.append(int(raw_idx))
	_defense_wave_delay = float(payload.get("wave_delay", 0.0))
	_defense_bonus_earned = bool(payload.get("bonus_earned", false))
	_defense_completed = bool(payload.get("completed", false))
	if spawned_wave and _defense_phase == "active":
		var wave_total := maxi(1, _defense_waves.size())
		var wave_num := clampi(_defense_wave_index + 1, 1, wave_total)
		var hostiles := int(payload.get("spawn", []).size())
		_notify_feedback("Counterattack wave %d/%d incoming: %d hostiles!" % [wave_num, wave_total, hostiles], MissionHudScript.COLOR_RUST)
		_show_banner("COUNTERATTACK %d/%d" % [wave_num, wave_total], MissionHudScript.COLOR_RUST)
	if _defense_phase == "repelled" and not was_repelled:
		_notify_feedback("Position held! Defense bonus secured.", MissionHudScript.COLOR_OLIVE)
		_show_banner("POSITION HELD  |  DEFENSE BONUS", MissionHudScript.COLOR_OLIVE)
	_sync_enemy_squads_from_fields()


func _battlefield_seed() -> int:
	return (abs(_ambient_battle_seed()) + 7919) & 0x7fffffff


func _build_battlefield() -> void:
	if _battlefield != null:
		return
	_battlefield = BattlefieldRuntimeScript.new()
	_battlefield.name = "Battlefield"
	add_child(_battlefield)
	_battlefield.setup(self, _ensure_layout(), _battlefield_seed())


func _update_battlefield(delta: float) -> void:
	if _battlefield != null:
		_battlefield.update(delta)


func _apply_battlefield_snapshot(snapshot_data: Dictionary) -> void:
	if _battlefield != null and not snapshot_data.is_empty():
		_battlefield.apply_net_snapshot(snapshot_data)


func _alert_mission_enemies_to_gunfire(origin: Vector3) -> void:
	_last_player_shot_timer = ENEMY_GUNFIRE_MEMORY
	_last_player_shot_origin = origin
	if _in_safe_camp(origin):
		return
	for enemy in _enemies:
		if not bool(enemy.get("alive", false)):
			continue
		var node := enemy.get("node") as Node3D
		if node == null or not is_instance_valid(node):
			continue
		var node_pos := node.global_position if node.is_inside_tree() else node.position
		var profile := _enemy_profile(enemy)
		var hearing := minf(maxf(profile.get("hearing_range", 46.0) * 1.25, GUNFIRE_ALERT_RADIUS), 65.0)
		if _flat_distance_2d(origin, node_pos) <= hearing:
			enemy["alert_timer"] = maxf(float(enemy.get("alert_timer", 0.0)), ENEMY_ALERT_SECONDS)
			enemy["stimulus_pos"] = origin
			enemy["awareness"] = maxf(float(enemy.get("awareness", 0.0)), EnemyAIRules.SUSPICIOUS_THRESHOLD + 0.04)
			var label := enemy.get("label") as Label3D
			if label != null:
				label.text = _enemy_label_text(enemy, int(enemy.get("health", 0)))


func _spawn_reinforcement_wave() -> void:
	if _reinforcement_wave_spawned:
		return
	_reinforcement_wave_spawned = true
	var enemy_ids: Array = _mission_def.get("enemy_ids", [])
	if enemy_ids.is_empty():
		enemy_ids = _content.get_default_enemy_ids()
	var layout := _ensure_layout()
	var positions: Array = layout.get("reinforcement_spawns", [])
	var base_index := _enemies.size()
	var new_indices: Array = []
	for i in range(positions.size()):
		var enemy_id := str(enemy_ids[(i + 1) % max(1, enemy_ids.size())])
		var raw_pos: Vector3 = positions[i]
		_spawn_enemy(base_index + i, Vector3(raw_pos.x, _terrain_height(raw_pos.x, raw_pos.z) + 1.0, raw_pos.z), enemy_id)
		new_indices.append(base_index + i)
	_assign_mission_squads(new_indices)
	_notify_feedback("Reinforcements arrived! Stay sharp.", MissionHudScript.COLOR_AMBER)


func _build_hud() -> void:
	if _hud == null:
		_hud = MissionHudScript.new()
		_hud.build(self)
	_hud_status = _hud.objective_label
	_hud_prompt = _hud.prompt_label
	_hud_waypoint = _hud.waypoint_label
	_waypoint_layer = _hud.waypoint_layer
	_waypoint_labels.clear()
	_interact_progress = _hud.interact_progress
	_banner_label = _hud.banner_label
	_damage_flash_rect = _hud.damage_flash_rect
	_damage_dir_label = _hud.damage_dir_label
	_crosshair_label = _hud.crosshair_label
	MissionInput.allow_gameplay_mouse(_hud.layer)


func _toggle_hud_visibility() -> void:
	_hud_hidden_by_player = not _hud_hidden_by_player
	_sync_hud_visibility()


func _sync_hud_visibility() -> void:
	if _hud != null:
		_hud.set_hidden(_briefing_active or _pause_active or _hud_hidden_by_player)


func _notify_feedback(text_value: String, color: Color = Color(0.90, 0.89, 0.82, 0.95)) -> void:
	_hit_feedback = text_value
	if _hud != null:
		_hud.push_event(text_value, color)


func _hint_color(severity: String) -> Color:
	match severity:
		"danger":
			return MissionHudScript.COLOR_RUST
		"warn":
			return MissionHudScript.COLOR_AMBER
		"success":
			return MissionHudScript.COLOR_OLIVE
		_:
			return MissionHudScript.COLOR_BONE


func _contextual_hint_context() -> Dictionary:
	var local_vitals := _local_vitals()
	return {
		"briefing_active": _briefing_active,
		"pause_active": _pause_active,
		"local_state": str(local_vitals.get("state", "alive")),
		"hp": int(local_vitals.get("hp", 0)),
		"max_hp": int(local_vitals.get("max_hp", 100)),
		"bleedout": float(local_vitals.get("bleedout", 0.0)),
		"ammo": _ammo_in_mag,
		"magazine": _magazine_size,
		"reload_remaining": _reload_remaining,
		"revive_target": _near_downed_peer(),
		"defense_phase": _defense_phase if _defense_initialized else "none",
		"defense_bonus_percent": _defense_bonus_percent_int(),
		"near_assault": _near_assault,
		"can_extract": GameState.can_extract() if GameState.mission_started else false,
		"near_extraction": _near_extraction,
	}


func _tick_contextual_hints(delta: float) -> void:
	if _briefing_active or _pause_active or _leaving:
		return
	_hint_check_timer -= delta
	if _hint_check_timer > 0.0:
		return
	_hint_check_timer = 0.25
	var hint := ContextualHelp.hint_for_state(
		_contextual_hint_context(),
		_seen_hints,
		_mission_clock
	)
	if hint.is_empty():
		return
	_notify_feedback(str(hint.get("text", "")), _hint_color(str(hint.get("severity", "info"))))
	ContextualHelp.record_hint(_seen_hints, hint, _mission_clock)


func _enemy_role(enemy: Dictionary) -> String:
	var stored := str(enemy.get("ai_role", ""))
	if EnemyAIRules.VALID_ROLES.has(stored):
		return stored
	return EnemyAIRules.role_for(str(enemy.get("id", "german_soldier")))


func _enemy_profile(enemy: Dictionary) -> Dictionary:
	var stored: Variant = enemy.get("ai_profile", null)
	if typeof(stored) == TYPE_DICTIONARY and not (stored as Dictionary).is_empty():
		return stored as Dictionary
	var enemy_id := str(enemy.get("id", "german_soldier"))
	var profile := EnemyAIRules.role_profile(enemy_id, _content.get_enemy(enemy_id))
	enemy["ai_profile"] = profile
	enemy["ai_role"] = str(profile.get("role", EnemyAIRules.ROLE_INFANTRY))
	return profile


func _is_hard_contract() -> bool:
	return GameState.active_contract != null and bool(GameState.active_contract.is_hard)


func _mission_difficulty() -> Dictionary:
	return EnemyAIRules.difficulty_profile(_is_hard_contract())


func _assign_mission_squads(indices: Array) -> void:
	if indices.is_empty():
		return
	var units: Array = []
	for raw in indices:
		var idx := int(raw)
		var enemy := _enemy_by_index(idx)
		if enemy.is_empty():
			continue
		var node := enemy.get("node") as Node3D
		var pos: Vector3 = _node_world_pos(node) if node != null else Vector3.ZERO
		var enemy_id := str(enemy.get("id", "german_soldier"))
		var squad_role := str(enemy.get("squad_role", ""))
		if not EnemyAIRules.VALID_SQUAD_ROLES.has(squad_role):
			squad_role = EnemyAIRules.squad_role_for(enemy_id, _content.get_enemy(enemy_id))
		units.append({
			"index": idx,
			"pos": pos,
			"id": enemy_id,
			"ai_role": _enemy_role(enemy),
			"squad_role": squad_role,
		})
	if units.is_empty():
		return
	var hard := _is_hard_contract()
	var swap := float(_mission_difficulty().get("swap_seconds", 3.6))
	var teams: Array = EnemyAIRules.build_squads(units, EnemyAIRules.SQUAD_DEFAULT_SIZE)
	for raw_team in teams:
		var team: Dictionary = raw_team
		var squad_id := _squad_sequence
		_squad_sequence += 1
		var members: Array = (team.get("members", []) as Array).duplicate()
		var leader := int(team.get("leader", -1))
		_enemy_squads[squad_id] = {
			"id": squad_id,
			"leader": leader,
			"members": members,
			"center": team.get("center", Vector3.ZERO),
			"phase": 0,
			"phase_timer": swap,
			"callout_cooldown": 0.0,
			"hard": hard,
			"last_tactics": "",
		}
		for raw_member in members:
			var enemy := _enemy_by_index(int(raw_member))
			if enemy.is_empty():
				continue
			enemy["squad_id"] = squad_id
			enemy["squad_leader"] = leader
			enemy["bound_phase"] = 0
			enemy["squad_phase_timer"] = swap


func _sync_enemy_squads_from_fields() -> void:
	var groups: Dictionary = {}
	var unassigned: Array = []
	for enemy in _enemies:
		var sid := int(enemy.get("squad_id", -1))
		if sid < 0:
			unassigned.append(int(enemy.get("index", -1)))
			continue
		if not groups.has(sid):
			groups[sid] = []
		(groups[sid] as Array).append(int(enemy.get("index", -1)))
	for raw_sid in groups.keys():
		var sid := int(raw_sid)
		if _enemy_squads.has(sid):
			continue
		var members: Array = groups[raw_sid]
		members.sort()
		if members.is_empty():
			continue
		var leader := -1
		for raw_idx in members:
			var e := _enemy_by_index(int(raw_idx))
			if str(e.get("squad_role", "")) == EnemyAIRules.SQUAD_ROLE_LEADER or _enemy_role(e) == EnemyAIRules.ROLE_LEADER:
				leader = int(raw_idx)
				break
		if leader < 0:
			leader = int(members[0])
		_enemy_squads[sid] = {
			"id": sid,
			"leader": leader,
			"members": members,
			"center": Vector3.ZERO,
			"phase": 0,
			"phase_timer": float(_mission_difficulty().get("swap_seconds", 3.6)),
			"callout_cooldown": 0.0,
			"hard": _is_hard_contract(),
			"last_tactics": "",
		}
	if not unassigned.is_empty():
		_assign_mission_squads(unassigned)


func _squad_callout_text(tactics: Array, hard: bool) -> String:
	var has_suppress := tactics.has(EnemyAIRules.TACTIC_SUPPRESS)
	var has_flank := tactics.has(EnemyAIRules.TACTIC_FLANK_LEFT) or tactics.has(EnemyAIRules.TACTIC_FLANK_RIGHT)
	var has_overwatch := tactics.has(EnemyAIRules.TACTIC_OVERWATCH)
	var has_regroup := tactics.has(EnemyAIRules.TACTIC_REGROUP) or tactics.has(EnemyAIRules.TACTIC_WITHDRAW)
	if has_regroup:
		return "Enemy fireteam falling back to cover!"
	if hard and has_suppress and has_flank:
		return "Enemy fireteam: MG suppressing, pincer flanking!"
	if has_suppress and has_flank:
		return "Enemy fireteam: MG suppressing, riflemen flanking!"
	if has_flank:
		return "Enemy riflemen flanking - watch your sides!"
	if has_suppress:
		return "Enemy MG laying down fire!"
	if has_overwatch:
		return "Enemy squad holding overwatch!"
	return "Enemy squad advancing!"


func _update_enemy_squads(delta: float, player_pos: Vector3, player_alive: bool) -> void:
	if _enemy_squads.is_empty():
		return
	var hard := _is_hard_contract()
	var diff := _mission_difficulty()
	var swap_seconds := float(diff.get("swap_seconds", 3.6))
	for raw_sid in _enemy_squads.keys():
		var squad: Dictionary = _enemy_squads[raw_sid]
		var member_indices: Array = squad.get("members", [])
		var members: Array = []
		var positions: Dictionary = {}
		for raw_idx in member_indices:
			var idx := int(raw_idx)
			var enemy := _enemy_by_index(idx)
			if enemy.is_empty():
				continue
			var node := enemy.get("node") as Node3D
			var pos: Vector3 = _node_world_pos(node) if node != null else Vector3.ZERO
			positions[idx] = pos
			if not bool(enemy.get("alive", false)):
				continue
			var max_hp := maxi(1, int(enemy.get("max_health", 100)))
			members.append({
				"index": idx,
				"pos": pos,
				"role": _enemy_role(enemy),
				"squad_role": str(enemy.get("squad_role", EnemyAIRules.SQUAD_ROLE_ASSAULT)),
				"health_ratio": clampf(float(enemy.get("health", max_hp)) / float(max_hp), 0.0, 1.0),
				"suppressed": float(enemy.get("suppressed_timer", 0.0)) > 0.0,
				"alive": true,
			})
		if members.is_empty():
			continue
		var leader := int(squad.get("leader", -1))
		var leader_enemy := _enemy_by_index(leader)
		if leader_enemy.is_empty() or not bool(leader_enemy.get("alive", false)):
			leader = -1
			for raw_member in members:
				var mrow: Dictionary = raw_member
				if str(mrow.get("squad_role", "")) == EnemyAIRules.SQUAD_ROLE_LEADER or str(mrow.get("role", "")) == EnemyAIRules.ROLE_LEADER:
					leader = int(mrow.get("index", -1))
					break
			if leader < 0:
				leader = int((members[0] as Dictionary).get("index", -1))
			squad["leader"] = leader
		var phase_timer := maxf(0.0, float(squad.get("phase_timer", swap_seconds)) - maxf(0.0, delta))
		if phase_timer <= 0.0:
			squad["phase"] = int(squad.get("phase", 0)) + 1
			phase_timer = swap_seconds
		squad["phase_timer"] = phase_timer
		var phase := int(squad.get("phase", 0))
		squad["callout_cooldown"] = maxf(0.0, float(squad.get("callout_cooldown", 0.0)) - maxf(0.0, delta))
		var orders: Dictionary = EnemyAIRules.squad_tactic_assignments(members, player_pos, hard, phase)
		var tactics_seen: Array = []
		var engaged_near := false
		for raw_idx in member_indices:
			var idx := int(raw_idx)
			var enemy := _enemy_by_index(idx)
			if enemy.is_empty():
				continue
			enemy["squad_leader"] = leader
			if orders.has(idx):
				var order: Dictionary = orders[idx]
				var tactic := str(order.get("tactic", EnemyAIRules.TACTIC_HOLD))
				enemy["squad_tactic"] = tactic
				enemy["flank_side"] = float(order.get("flank_side", 0.0))
				enemy["squad_overwatch"] = bool(order.get("overwatch", false))
				enemy["bound_phase"] = phase
				if bool(enemy.get("alive", false)):
					if not tactics_seen.has(tactic):
						tactics_seen.append(tactic)
					var state := str(enemy.get("ai_state", EnemyAIRules.STATE_PATROL))
					if player_alive and (state == EnemyAIRules.STATE_ALERT or state == EnemyAIRules.STATE_ENGAGE):
						var pos: Vector3 = positions.get(idx, Vector3.ZERO)
						if _flat_distance_2d(pos, player_pos) <= SQUAD_CALLOUT_RANGE:
							engaged_near = true
			else:
				enemy["squad_tactic"] = EnemyAIRules.TACTIC_PATROL
				enemy["flank_side"] = 0.0
				enemy["squad_overwatch"] = false
		if engaged_near and float(squad.get("callout_cooldown", 0.0)) <= 0.0:
			var tactics_key := ",".join(PackedStringArray(tactics_seen))
			if tactics_key != str(squad.get("last_tactics", "")):
				squad["last_tactics"] = tactics_key
				var text := _squad_callout_text(tactics_seen, hard)
				var has_regroup := tactics_seen.has(EnemyAIRules.TACTIC_REGROUP) or tactics_seen.has(EnemyAIRules.TACTIC_WITHDRAW)
				_notify_feedback(text, MissionHudScript.COLOR_AMBER if has_regroup else MissionHudScript.COLOR_RUST)
				squad["callout_cooldown"] = SQUAD_CALLOUT_COOLDOWN


func _share_enemy_contact(
	enemy: Dictionary,
	pos: Vector3,
	awareness: float,
	last_seen: Vector3,
	visible: bool,
	hard: bool
) -> void:
	var enemy_index := int(enemy.get("index", -1))
	var ai_role := _enemy_role(enemy)
	var positions: Dictionary = {}
	for other in _enemies:
		if not bool(other.get("alive", false)):
			continue
		var node := other.get("node") as Node3D
		if node == null:
			continue
		positions[int(other.get("index", -1))] = _node_world_pos(node)
	var targets: Array[int] = []
	var squad_id := int(enemy.get("squad_id", -1))
	if squad_id >= 0 and _enemy_squads.has(squad_id):
		var members: Array = (_enemy_squads[squad_id] as Dictionary).get("members", [])
		targets = EnemyAIRules.share_targets(members, enemy_index, pos, positions, 45.0)
	if ai_role == EnemyAIRules.ROLE_LEADER:
		var allies_list: Array = []
		for other in _enemies:
			if not bool(other.get("alive", false)):
				continue
			var idx := int(other.get("index", -1))
			if idx == enemy_index or not positions.has(idx):
				continue
			allies_list.append({"index": idx, "pos": positions[idx]})
		for idx in EnemyAIRules.leader_alert_allies(enemy_index, pos, allies_list):
			if not targets.has(idx):
				targets.append(idx)
	targets.sort()
	var is_leader := ai_role == EnemyAIRules.ROLE_LEADER
	var shared := EnemyAIRules.shared_awareness(awareness, is_leader, hard)
	for raw_idx in targets:
		var idx := int(raw_idx)
		var ally := _enemy_by_index(idx)
		if ally.is_empty() or not bool(ally.get("alive", false)):
			continue
		ally["awareness"] = maxf(float(ally.get("awareness", 0.0)), shared)
		ally["stimulus_pos"] = last_seen
		if visible:
			ally["last_seen_pos"] = last_seen
		ally["alert_timer"] = maxf(float(ally.get("alert_timer", 0.0)), ENEMY_ALERT_SECONDS * 0.65)
		var ally_state := str(ally.get("ai_state", EnemyAIRules.STATE_PATROL))
		var changed := false
		if shared >= EnemyAIRules.IDENTIFIED_THRESHOLD and (
			ally_state == EnemyAIRules.STATE_PATROL or ally_state == EnemyAIRules.STATE_SUSPICIOUS
		):
			ally["ai_state"] = EnemyAIRules.STATE_ALERT
			ally["ai_state_time"] = 0.0
			ally["lost_time"] = 0.0
			changed = true
		elif shared >= EnemyAIRules.SUSPICIOUS_THRESHOLD and ally_state == EnemyAIRules.STATE_PATROL:
			ally["ai_state"] = EnemyAIRules.STATE_SUSPICIOUS
			ally["ai_state_time"] = 0.0
			ally["lost_time"] = 0.0
			changed = true
		if changed:
			var label := ally.get("label") as Label3D
			if label != null:
				label.text = _enemy_label_text(ally, int(ally.get("health", 0)))


func _enemy_intent(enemy: Dictionary, pos: Vector3, player_pos: Vector3, player_alive: bool, delta: float) -> Dictionary:
	if not enemy.has("home"):
		enemy["home"] = Vector3(pos.x, 0.0, pos.z)
	if not enemy.has("leash_center"):
		enemy["leash_center"] = enemy.get("home", Vector3(pos.x, 0.0, pos.z))
	if not enemy.has("leash_radius"):
		enemy["leash_radius"] = GARRISON_DEFAULT_LEASH
	if not enemy.has("aggro_radius"):
		enemy["aggro_radius"] = clampf(float(enemy.get("attack_range", 8.0)) + 26.0, 34.0, 52.0)
	if not enemy.has("role"):
		enemy["role"] = "garrison"
	var home: Vector3 = enemy["home"]
	var leash_center: Vector3 = enemy["leash_center"]
	var leash_radius := maxf(8.0, float(enemy.get("leash_radius", GARRISON_DEFAULT_LEASH)))
	var aggro_radius := maxf(8.0, float(enemy.get("aggro_radius", 42.0)))
	var role := str(enemy.get("role", "garrison"))
	var ai_role := _enemy_role(enemy)
	var profile := _enemy_profile(enemy)
	var preferred_range := float(profile.get("preferred_range", 12.0))
	var alert_timer := maxf(0.0, float(enemy.get("alert_timer", 0.0)) - delta)
	enemy["alert_timer"] = alert_timer
	var to_player := player_pos - pos
	to_player.y = 0.0
	var dist := to_player.length()
	var dir := to_player.normalized() if dist > 0.001 else Vector3.ZERO
	var player_safe_in_camp := _in_safe_camp(player_pos)
	var player_in_leash := (not player_safe_in_camp) and _flat_distance_2d(player_pos, leash_center) <= leash_radius + 4.0
	var aggro_envelope := bool(enemy.get("aggro", false))
	if player_alive and not player_safe_in_camp and player_in_leash:
		if dist <= aggro_radius:
			aggro_envelope = true
		elif alert_timer > 0.0 and dist <= aggro_radius * 1.45:
			aggro_envelope = true
		elif aggro_envelope and dist <= aggro_radius * 1.9:
			aggro_envelope = true
	else:
		aggro_envelope = false
	if not player_alive:
		aggro_envelope = false
	enemy["aggro"] = aggro_envelope
	var strafe_sign := 1.0 if int(enemy.get("index", 0)) % 2 == 0 else -1.0
	var strafe := Vector3(-dir.z, 0.0, dir.x) * strafe_sign
	var desired := Vector3.ZERO
	var face_dir := dir
	var ai_state := str(enemy.get("ai_state", EnemyAIRules.STATE_PATROL))
	if not EnemyAIRules.VALID_STATES.has(ai_state):
		ai_state = EnemyAIRules.STATE_PATROL
	var suppressed := float(enemy.get("suppressed_timer", 0.0)) > 0.0
	var max_health := maxi(1, int(enemy.get("max_health", 100)))
	var health_ratio := clampf(float(enemy.get("health", max_health)) / float(max_health), 0.0, 1.0)
	var cover_pos: Vector3 = enemy.get("cover_pos", Vector3.ZERO)
	var has_cover := bool(enemy.get("cover_valid", false))
	var behavior := EnemyAIRules.movement_behavior(
		ai_role, ai_state, suppressed, health_ratio, has_cover, dist, preferred_range
	)
	var to_cover := cover_pos - pos
	to_cover.y = 0.0
	var cover_dist := to_cover.length()
	var cover_dir := to_cover.normalized() if cover_dist > 0.001 else Vector3.ZERO
	var defensive := behavior == EnemyAIRules.BEHAVIOR_WITHDRAW or behavior == EnemyAIRules.BEHAVIOR_REGROUP
	var combat_ready := aggro_envelope and player_alive and (
		ai_state == EnemyAIRules.STATE_ENGAGE or ai_state == EnemyAIRules.STATE_ALERT
	)
	var investigating := player_alive and (
		ai_state == EnemyAIRules.STATE_SUSPICIOUS
		or ai_state == EnemyAIRules.STATE_SEARCH
		or (alert_timer > 0.0 and ai_state == EnemyAIRules.STATE_PATROL)
	)
	if defensive:
		if has_cover and cover_dist > 0.45:
			desired = cover_dir * (1.15 if behavior == EnemyAIRules.BEHAVIOR_WITHDRAW else 0.95)
			face_dir = cover_dir
		elif behavior == EnemyAIRules.BEHAVIOR_WITHDRAW:
			desired = (-dir * 1.0) + strafe * 0.3
			face_dir = dir
		else:
			desired = strafe * 0.5 - dir * 0.35
			face_dir = dir
	elif combat_ready:
		var tactic := str(enemy.get("squad_tactic", ""))
		if not [EnemyAIRules.TACTIC_SUPPRESS, EnemyAIRules.TACTIC_OVERWATCH, EnemyAIRules.TACTIC_ADVANCE, EnemyAIRules.TACTIC_FLANK_LEFT, EnemyAIRules.TACTIC_FLANK_RIGHT, EnemyAIRules.TACTIC_REGROUP, EnemyAIRules.TACTIC_WITHDRAW, EnemyAIRules.TACTIC_HOLD].has(tactic):
			if ai_role == EnemyAIRules.ROLE_GUNNER:
				tactic = EnemyAIRules.TACTIC_SUPPRESS
			elif has_cover and ai_role != EnemyAIRules.ROLE_LEADER:
				tactic = EnemyAIRules.TACTIC_OVERWATCH
			else:
				tactic = EnemyAIRules.TACTIC_ADVANCE
		var diff := _mission_difficulty()
		var flank_angle := float(diff.get("flank_angle_degrees", 38.0))
		match tactic:
			EnemyAIRules.TACTIC_SUPPRESS, EnemyAIRules.TACTIC_REGROUP, EnemyAIRules.TACTIC_WITHDRAW:
				behavior = EnemyAIRules.BEHAVIOR_SUPPRESS
				if tactic == EnemyAIRules.TACTIC_SUPPRESS:
					if has_cover and cover_dist > 0.6:
						desired = cover_dir * 0.95
					else:
						desired = strafe * 0.12
					face_dir = dir
				elif has_cover and cover_dist > 0.5:
					desired = cover_dir * 1.05
					face_dir = cover_dir
				else:
					desired = strafe * 0.35 - dir * 0.2
					face_dir = dir
			EnemyAIRules.TACTIC_OVERWATCH:
				behavior = EnemyAIRules.BEHAVIOR_PEEK
				if has_cover and cover_dist > 0.6:
					desired = cover_dir * 1.15
				else:
					desired = strafe * 0.14
				face_dir = dir
			EnemyAIRules.TACTIC_FLANK_LEFT, EnemyAIRules.TACTIC_FLANK_RIGHT:
				behavior = EnemyAIRules.BEHAVIOR_FLANK
				var side := float(enemy.get("flank_side", -1.0 if tactic == EnemyAIRules.TACTIC_FLANK_LEFT else 1.0))
				if absf(side) < 0.01:
					side = -1.0 if tactic == EnemyAIRules.TACTIC_FLANK_LEFT else 1.0
				var flank_dir := EnemyAIRules.flank_direction(dir, side, flank_angle)
				if dist > preferred_range * 1.15:
					desired = flank_dir * 1.15 + dir * 0.25
				elif dist > 4.0:
					desired = flank_dir * 0.85
				else:
					desired = (-dir * 0.7) + flank_dir * 0.45
				face_dir = dir
			EnemyAIRules.TACTIC_ADVANCE:
				behavior = EnemyAIRules.BEHAVIOR_ADVANCE
				if has_cover and cover_dist > 0.65 and dist > preferred_range * 0.45:
					desired = cover_dir * 1.05
				elif dist > maxf(18.0, preferred_range * 1.5):
					desired = dir * 1.55 + strafe * 0.30
				elif dist > preferred_range * 0.55:
					desired = dir * 0.9 + strafe * float(profile.get("strafe_speed", 0.65))
				elif dist > 4.0:
					desired = strafe * 0.9
				elif dist > 0.1:
					desired = (-dir * 0.8) + strafe * 0.3
				face_dir = dir
			_:
				desired = strafe * 0.18
				face_dir = dir
	elif investigating:
		var inspect_pos := home
		if ai_state == EnemyAIRules.STATE_SEARCH:
			inspect_pos = enemy.get("last_seen_pos", enemy.get("stimulus_pos", home))
		elif ai_state == EnemyAIRules.STATE_SUSPICIOUS:
			inspect_pos = enemy.get("stimulus_pos", enemy.get("last_seen_pos", home))
		elif alert_timer > 0.0:
			inspect_pos = enemy.get("stimulus_pos", player_pos)
		var to_inspect := inspect_pos - pos
		to_inspect.y = 0.0
		if to_inspect.length() > 1.6:
			desired = to_inspect.normalized() * 1.05
			face_dir = to_inspect.normalized()
			behavior = EnemyAIRules.BEHAVIOR_SEARCH if ai_state == EnemyAIRules.STATE_SEARCH else EnemyAIRules.BEHAVIOR_PEEK
		else:
			var scan_time := maxf(0.0, float(enemy.get("idle_time", 0.0)) + delta)
			enemy["idle_time"] = scan_time
			var scan_angle := scan_time * 0.55 + float(enemy.get("index", 0)) * 1.1
			face_dir = Vector3(cos(scan_angle), 0.0, sin(scan_angle))
			behavior = EnemyAIRules.BEHAVIOR_SEARCH if ai_state == EnemyAIRules.STATE_SEARCH else EnemyAIRules.BEHAVIOR_HOLD
		if has_cover and cover_dist > 0.65 and to_inspect.length() <= 1.6:
			desired = cover_dir * 0.7
	elif role == "counterattack":
		var to_assault := leash_center - pos
		to_assault.y = 0.0
		if to_assault.length() > 7.0:
			desired = to_assault.normalized() * 1.85
			face_dir = to_assault.normalized()
		else:
			var hold_angle := float(enemy.get("index", 0)) * 1.3 + _world_anim_t * 0.25
			var hold_dir := Vector3(cos(hold_angle), 0.0, sin(hold_angle))
			desired = hold_dir * 0.35
			face_dir = hold_dir
		behavior = EnemyAIRules.BEHAVIOR_ADVANCE
	else:
		var to_home := home - pos
		to_home.y = 0.0
		if to_home.length() > 1.8:
			desired = to_home.normalized() * 1.25
			face_dir = to_home.normalized()
		else:
			var idle_time := maxf(0.0, float(enemy.get("idle_time", 0.0)) + delta)
			enemy["idle_time"] = idle_time
			var idle_angle := idle_time * 0.32 + float(int(enemy.get("index", 0)) % 7) * 0.9
			face_dir = Vector3(cos(idle_angle), 0.0, sin(idle_angle))
			desired = Vector3.ZERO
			behavior = EnemyAIRules.BEHAVIOR_PATROL
	enemy["behavior"] = behavior
	if desired.length() > 0.001:
		var next_pos := pos + desired * delta
		var leash_offset := next_pos - leash_center
		leash_offset.y = 0.0
		if leash_offset.length() > leash_radius:
			var clamped := leash_center + leash_offset.normalized() * leash_radius
			var corrected := Vector3(clamped.x - pos.x, 0.0, clamped.z - pos.z)
			desired = corrected / maxf(delta, 0.0001)
	desired = _clamp_outside_safe_camp(pos, desired, delta)
	return {
		"engaged": aggro_envelope,
		"combat_ready": combat_ready,
		"desired": desired,
		"face_dir": face_dir,
		"dist": dist,
		"dir": dir,
		"behavior": behavior,
		"ai_state": ai_state,
	}


func _update_enemy_perception(enemy: Dictionary, node: Node3D, pos: Vector3, player_pos: Vector3, player_alive: bool, delta: float, forced_los: Variant = null) -> void:
	var profile := _enemy_profile(enemy)
	var ai_role := _enemy_role(enemy)
	enemy["ai_role"] = ai_role
	var state := str(enemy.get("ai_state", EnemyAIRules.STATE_PATROL))
	if not EnemyAIRules.VALID_STATES.has(state):
		state = EnemyAIRules.STATE_PATROL
	var state_time := float(enemy.get("ai_state_time", 0.0))
	var suppressed_timer := maxf(0.0, float(enemy.get("suppressed_timer", 0.0)) - delta)
	enemy["suppressed_timer"] = suppressed_timer
	var comm_cooldown := maxf(0.0, float(enemy.get("comm_cooldown", 0.0)) - delta)
	enemy["comm_cooldown"] = comm_cooldown
	var dist := _flat_distance_2d(pos, player_pos)
	var facing := Vector3.ZERO
	if node != null and is_instance_valid(node):
		var basis := node.global_transform.basis if node.is_inside_tree() else node.transform.basis
		facing = basis.z
		facing.y = 0.0
	var to_player := player_pos - pos
	to_player.y = 0.0
	var player_safe_in_camp := _in_safe_camp(player_pos)
	var observable_player := player_alive and not player_safe_in_camp
	var has_los := true
	var sight_cap := maxf(float(profile.get("vision_range", 40.0)) * 1.2, float(profile.get("hearing_range", 46.0)) * 1.7)
	if player_safe_in_camp:
		has_los = false
	elif forced_los != null and dist <= sight_cap:
		has_los = bool(forced_los)
	elif observable_player and is_inside_tree() and _player != null and _player.is_inside_tree() and dist <= sight_cap:
		has_los = _has_line_of_sight_to_player(pos + Vector3(0.0, 1.0, 0.0))
	var in_fov := EnemyAIRules.in_detection_cone(
		facing,
		to_player,
		float(profile.get("fov_degrees", 180.0)),
		dist
	)
	var player_moving := _player_is_moving()
	var player_crouched := _player_is_crouched()
	var hard := _is_hard_contract()
	var firing_recent := _last_player_shot_timer > 0.0
	var noise_gain := 0.0
	var noise_pos: Variant = null
	if observable_player:
		if firing_recent:
			var gunfire_radius := EnemyAIRules.hearing_radius(profile, _sprinting, player_moving, true)
			if dist <= gunfire_radius:
				noise_gain = 0.55
				noise_pos = _last_player_shot_origin
		else:
			var foot_radius := EnemyAIRules.hearing_radius(profile, _sprinting, player_moving, false)
			if dist <= foot_radius:
				noise_gain = 0.36 if _sprinting else (0.20 if player_moving else 0.12)
				noise_pos = player_pos
	var sample := {
		"distance": dist,
		"in_fov": in_fov,
		"has_los": has_los,
		"player_pos": player_pos,
		"player_moving": player_moving,
		"player_crouched": player_crouched,
		"player_sprinting": _sprinting,
		"player_firing": observable_player and firing_recent and dist <= float(profile.get("hearing_range", 46.0)) * 1.4,
		"is_hard": hard,
		"suppressed": suppressed_timer > 0.0,
		"noise_gain": noise_gain,
		"noise_pos": noise_pos,
	}
	var state_in := {
		"state": state,
		"awareness": float(enemy.get("awareness", 0.0)),
		"state_time": state_time,
		"lost_time": float(enemy.get("lost_time", 0.0)),
		"last_seen_pos": enemy.get("last_seen_pos", pos),
		"stimulus_pos": enemy.get("stimulus_pos", pos),
		"suppressed": suppressed_timer > 0.0,
		"alive": bool(enemy.get("alive", true)),
	}
	var result := EnemyAIRules.discovery_step(state_in, sample, profile, delta)
	var new_state := str(result.get("state", state))
	enemy["ai_state"] = new_state
	enemy["ai_state_time"] = float(result.get("state_time", 0.0))
	enemy["awareness"] = float(result.get("awareness", 0.0))
	enemy["lost_time"] = float(result.get("lost_time", 0.0))
	enemy["last_seen_pos"] = result.get("last_seen_pos", enemy.get("last_seen_pos", pos))
	enemy["stimulus_pos"] = result.get("stimulus_pos", enemy.get("stimulus_pos", pos))
	enemy["ai_tier"] = str(result.get("tier", "unseen"))
	enemy["ai_cue"] = str(result.get("cue", ""))
	var visible := bool(result.get("visible", false))
	if visible or new_state != state:
		var label := enemy.get("label") as Label3D
		if label != null:
			label.text = _enemy_label_text(enemy, int(enemy.get("health", 0)))
	if (visible or bool(result.get("entered_suspicious", false)) or bool(result.get("entered_alert", false))) and float(enemy.get("awareness", 0.0)) >= EnemyAIRules.SUSPICIOUS_THRESHOLD and comm_cooldown <= 0.0:
		var share_point: Vector3 = player_pos if visible else enemy.get("stimulus_pos", player_pos)
		_share_enemy_contact(enemy, pos, float(enemy.get("awareness", 0.0)), share_point, visible, hard)
		enemy["comm_cooldown"] = 2.4


func _cover_blocked_from_threat(candidate: Vector3, threat_pos: Vector3, enemy: Dictionary) -> bool:
	if not is_inside_tree():
		return false
	var space := get_world_3d().direct_space_state
	if space == null:
		return false
	var query := PhysicsRayQueryParameters3D.create(
		threat_pos + Vector3(0.0, 1.15, 0.0),
		candidate + Vector3(0.0, 0.85, 0.0)
	)
	var exclude: Array[RID] = []
	var enemy_node := enemy.get("node") as CollisionObject3D
	if enemy_node != null and is_instance_valid(enemy_node):
		exclude.append(enemy_node.get_rid())
	for other in _enemies:
		var other_node := other.get("node") as CollisionObject3D
		if other_node != null and is_instance_valid(other_node):
			var rid := other_node.get_rid()
			if not exclude.has(rid):
				exclude.append(rid)
	if _player != null and is_instance_valid(_player):
		var local_rid := _player.get_rid()
		if not exclude.has(local_rid):
			exclude.append(local_rid)
	query.exclude = exclude
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return false
	var collider: Variant = hit.get("collider")
	if collider == null or collider == enemy_node or collider == _player:
		return false
	return true


func _assign_enemy_cover(enemy: Dictionary, pos: Vector3, threat_pos: Vector3, profile: Dictionary, candidate_count: int = EnemyAIRules.COVER_CANDIDATE_COUNT) -> void:
	enemy["cover_valid"] = false
	var radius := float(profile.get("cover_radius", 0.0))
	if radius <= 0.1:
		return
	var leash_center: Vector3 = enemy.get("leash_center", pos)
	var leash_radius := maxf(8.0, float(enemy.get("leash_radius", GARRISON_DEFAULT_LEASH)))
	var raw_candidates := EnemyAIRules.cover_candidates(pos, threat_pos, radius, candidate_count)
	var candidates: Array = []
	var blocked_flags: Array = []
	for raw in raw_candidates:
		var candidate: Vector3 = raw
		var grounded := Vector3(candidate.x, _terrain_height(candidate.x, candidate.z), candidate.z)
		if _flat_distance_2d(grounded, leash_center) > leash_radius:
			continue
		if absf(grounded.x) > _map_half_extent - 4.0 or absf(grounded.z) > _map_half_extent - 4.0:
			continue
		candidates.append(grounded)
		blocked_flags.append(_cover_blocked_from_threat(grounded, threat_pos, enemy))
	if candidates.is_empty():
		return
	var best := EnemyAIRules.choose_cover_index(candidates, blocked_flags, pos, radius + 2.0)
	if best < 0:
		return
	enemy["cover_pos"] = candidates[best]
	enemy["cover_valid"] = true


func _enemy_probe_avoid_direction(enemy: Dictionary, pos: Vector3, direction: Vector3) -> Vector3:
	if not is_inside_tree():
		return Vector3.ZERO
	var world := get_world_3d()
	if world == null:
		return Vector3.ZERO
	var space := world.direct_space_state
	if space == null:
		return Vector3.ZERO
	var flat_dir := Vector3(direction.x, 0.0, direction.z)
	if flat_dir.length() < 0.001:
		return Vector3.ZERO
	flat_dir = flat_dir.normalized()
	var from_pos := pos + Vector3(0.0, 0.95, 0.0)
	var to_pos := from_pos + flat_dir * 1.75
	var query := PhysicsRayQueryParameters3D.create(from_pos, to_pos)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var exclude: Array[RID] = []
	for other in _enemies:
		var other_node := other.get("node") as CollisionObject3D
		if other_node != null and is_instance_valid(other_node):
			exclude.append(other_node.get_rid())
	if _player != null and is_instance_valid(_player):
		var player_rid := _player.get_rid()
		if not exclude.has(player_rid):
			exclude.append(player_rid)
	query.exclude = exclude
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return Vector3.ZERO
	var collider: Variant = hit.get("collider")
	if not (collider is StaticBody3D):
		return Vector3.ZERO
	var normal: Vector3 = hit.get("normal", Vector3.UP)
	var slide := EnemyAIRules.obstacle_slide_direction(flat_dir, normal)
	if slide.length() < 0.05:
		return Vector3.ZERO
	return slide


func _update_enemies(delta: float) -> void:
	_contact_damage_timer = maxf(0.0, _contact_damage_timer - delta)
	_update_enemy_labels(delta)
	if _player == null:
		return
	var player_alive := not _is_local_player_dead()
	var player_pos := _player.global_position if _player.is_inside_tree() else _player.position
	_update_enemy_squads(delta, player_pos, player_alive)
	var cover_budget := 1
	for enemy in _enemies:
		if not bool(enemy.get("alive", false)):
			continue
		var node := enemy.get("node") as CharacterBody3D
		if node == null:
			continue
		var pos := node.global_position if node.is_inside_tree() else node.position
		if _flat_distance_2d(pos, player_pos) > 72.0 and not bool(enemy.get("aiming", false)) and int(enemy.get("burst_left", 0)) <= 0 and not bool(enemy.get("aggro", false)):
			var pending := float(enemy.get("far_ai_pending", 0.0)) + delta
			enemy["far_ai_pending"] = minf(0.25, pending)
			var far_timer := maxf(0.0, float(enemy.get("far_ai_timer", 0.0)) - delta)
			enemy["far_ai_timer"] = far_timer
			if far_timer > 0.0:
				continue
			enemy["far_ai_timer"] = 0.2
		var step_dt := minf(0.25, delta + float(enemy.get("far_ai_pending", 0.0)))
		enemy["far_ai_pending"] = 0.0
		var perception_timer := maxf(0.0, float(enemy.get("perception_timer", 0.0)) - step_dt)
		var forced_los: Variant = null
		if perception_timer <= 0.0:
			perception_timer = 0.12 + float(int(enemy.get("index", 0)) % 4) * 0.025
			var cached_los := true
			if player_alive and is_inside_tree() and _player.is_inside_tree():
				var sight_profile := _enemy_profile(enemy)
				var sight_cap := maxf(float(sight_profile.get("vision_range", 40.0)) * 1.2, float(sight_profile.get("hearing_range", 46.0)) * 1.7)
				if _flat_distance_2d(pos, player_pos) <= sight_cap:
					cached_los = _has_line_of_sight_to_player(pos + Vector3(0.0, 1.0, 0.0))
			enemy["perception_los"] = cached_los
			forced_los = cached_los
		enemy["perception_timer"] = perception_timer
		_update_enemy_perception(enemy, node, pos, player_pos, player_alive, step_dt, forced_los)
		enemy["stagger_timer"] = maxf(0.0, float(enemy.get("stagger_timer", 0.0)) - step_dt)
		var cover_timer := maxf(0.0, float(enemy.get("cover_timer", 0.0)) - step_dt)
		enemy["cover_timer"] = cover_timer
		var flash_timer := maxf(0.0, float(enemy.get("tint_flash_timer", 0.0)) - delta)
		enemy["tint_flash_timer"] = flash_timer
		if flash_timer <= 0.0 and bool(enemy.get("tint_flashing", false)):
			enemy["tint_flashing"] = false
			var rig_root := enemy.get("root") as Node3D
			var actor_meta: Variant = rig_root.get_meta("character_actor", null) if rig_root != null else null
			if actor_meta is CharacterActor:
				var actor := actor_meta as CharacterActor
				if actor.is_valid_actor():
					var restored_tint: Color = enemy.get("base_tint", Color(1.0, 1.0, 1.0, 1.0))
					actor.set_tint(restored_tint, actor.wetness)
		var ai_state := str(enemy.get("ai_state", EnemyAIRules.STATE_PATROL))
		var should_cover := (
			float(enemy.get("suppressed_timer", 0.0)) > 0.0
			or ai_state == EnemyAIRules.STATE_ALERT
			or ai_state == EnemyAIRules.STATE_ENGAGE
			or ai_state == EnemyAIRules.STATE_REGROUP
		)
		if cover_timer <= 0.0 and should_cover:
			if cover_budget > 0 and _flat_distance_2d(pos, player_pos) <= 66.0:
				_assign_enemy_cover(enemy, pos, player_pos, _enemy_profile(enemy), 4)
				var enemy_index := int(enemy.get("index", 0))
				enemy["cover_timer"] = 1.35 + float(enemy_index % 8) * 0.17 + float(enemy_index) * 0.03
				cover_budget -= 1
			else:
				enemy["cover_timer"] = 0.22 + float(int(enemy.get("index", 0)) % 5) * 0.04
		var intent := _enemy_intent(enemy, pos, player_pos, player_alive, step_dt)
		var engaged := bool(intent.get("engaged", false))
		var desired: Vector3 = intent.get("desired", Vector3.ZERO)
		var face_dir: Vector3 = intent.get("face_dir", Vector3.ZERO)
		var dist := float(intent.get("dist", 0.0))
		var dir: Vector3 = intent.get("dir", Vector3.ZERO)
		var behavior := str(intent.get("behavior", ""))
		var muzzle_t := maxf(0.0, float(enemy.get("muzzle_t", 0.0)) - step_dt)
		enemy["muzzle_t"] = muzzle_t
		var hit_t := maxf(0.0, float(enemy.get("hit_t", 0.0)) - step_dt)
		enemy["hit_t"] = hit_t
		var recoil := maxf(0.0, float(enemy.get("recoil", 0.0)) - step_dt * 4.5)
		enemy["recoil"] = recoil
		_update_enemy_attack(enemy, node, pos, dist, dir, engaged, step_dt)
		var aim_target := 1.0 if (bool(enemy.get("aiming", false)) or int(enemy.get("burst_left", 0)) > 0) else 0.0
		var aim_blend := move_toward(float(enemy.get("aim_blend", 0.0)), aim_target, step_dt * 6.0)
		enemy["aim_blend"] = aim_blend
		var defensive := behavior == EnemyAIRules.BEHAVIOR_WITHDRAW or behavior == EnemyAIRules.BEHAVIOR_REGROUP
		if not defensive and (bool(enemy.get("aiming", false)) or int(enemy.get("burst_left", 0)) > 0):
			desired *= 0.35
		if float(enemy.get("stagger_timer", 0.0)) > 0.0:
			desired *= 0.45
		var profile := _enemy_profile(enemy)
		var ai_role := _enemy_role(enemy)
		var move_speed := maxf(0.4, float(profile.get("movement_speed", 3.0)))
		var nudge_timer := maxf(0.0, float(enemy.get("nudge_timer", 0.0)) - step_dt)
		enemy["nudge_timer"] = nudge_timer
		if nudge_timer > 0.0 and desired.length() > 0.001:
			var perp := Vector3(-desired.z, 0.0, desired.x).normalized() * float(enemy.get("nudge_side", 1.0))
			desired = (desired.normalized() * 0.55 + perp * 0.75) * desired.length()
		var desired_vel := Vector3.ZERO
		if desired.length() > 0.001:
			var desired_speed := clampf(desired.length() * move_speed * 0.55, 0.0, move_speed)
			desired_vel = desired.normalized() * desired_speed
		var neighbors: Array = []
		for other in _enemies:
			if int(other.get("index", -1)) == int(enemy.get("index", -2)):
				continue
			if not bool(other.get("alive", false)):
				continue
			var other_node := other.get("node") as Node3D
			if other_node == null:
				continue
			var other_pos: Vector3 = other_node.global_position if other_node.is_inside_tree() else other_node.position
			neighbors.append({"index": int(other.get("index", -1)), "pos": other_pos})
		var separation := EnemyAIRules.separation_velocity(int(enemy.get("index", 0)), pos, neighbors, 1.35, 1.45)
		desired_vel += separation
		if desired_vel.length() > move_speed * 1.15:
			desired_vel = desired_vel.normalized() * move_speed * 1.15
		if is_inside_tree() and desired_vel.length() > 0.2:
			var avoid := _enemy_probe_avoid_direction(enemy, pos, desired_vel.normalized())
			if avoid.length() > 0.05:
				desired_vel = avoid.normalized() * desired_vel.length()
		var current_h := Vector3(node.velocity.x, 0.0, node.velocity.z)
		var new_h := EnemyAIRules.steer_horizontal(current_h, desired_vel, step_dt, 7.5, 10.5)
		node.velocity.x = new_h.x
		node.velocity.z = new_h.z
		if not node.is_on_floor():
			node.velocity.y -= GRAVITY * step_dt
		else:
			node.velocity.y = -0.1
		var before := node.global_position if node.is_inside_tree() else node.position
		if node.is_inside_tree():
			node.move_and_slide()
		var after := node.global_position if node.is_inside_tree() else node.position
		var moved_flat := Vector2(after.x - before.x, after.z - before.z).length()
		var actual_speed := moved_flat / maxf(step_dt, 0.0001) if step_dt > 0.0 else 0.0
		if desired.length() > 0.25 and actual_speed < 0.15:
			enemy["stuck_timer"] = float(enemy.get("stuck_timer", 0.0)) + step_dt
			if float(enemy.get("stuck_timer", 0.0)) >= 0.9:
				enemy["stuck_timer"] = 0.0
				enemy["nudge_timer"] = 0.8
				enemy["nudge_side"] = -float(enemy.get("nudge_side", 1.0))
		else:
			enemy["stuck_timer"] = maxf(0.0, float(enemy.get("stuck_timer", 0.0)) - step_dt * 1.5)
		if node.is_inside_tree() and node.is_on_floor():
			var ground_y := _terrain_height(after.x, after.z) + ENEMY_GROUND_OFFSET
			var settled := EnemyAIRules.settle_ground_y(after.y, ground_y, step_dt, 18.0)
			if absf(settled - after.y) > 0.00001:
				node.global_position.y = settled
		var target_yaw := node.rotation.y
		if face_dir.length() > 0.001:
			target_yaw = atan2(face_dir.x, face_dir.z)
		var max_turn := ENEMY_MAX_TURN_RATE
		if ai_role == EnemyAIRules.ROLE_LEADER:
			max_turn = 4.2
		elif ai_role == EnemyAIRules.ROLE_GUNNER:
			max_turn = 2.7
		if aim_blend > 0.35:
			max_turn *= 0.78
		node.rotation.y = wrapf(EnemyAIRules.turn_yaw(node.rotation.y, target_yaw, step_dt, max_turn), -PI, PI)
		var anim_t := float(enemy.get("anim_t", 0.0)) + step_dt
		enemy["anim_t"] = anim_t
		enemy["locomotion_speed"] = EnemyAIRules.stride_speed_blend(
			float(enemy.get("locomotion_speed", 0.0)), actual_speed, step_dt, 9.0
		)
		enemy["stride_dist"] = float(enemy.get("stride_dist", 0.0)) + moved_flat
		enemy["prev_pos"] = after
		var muzzle_node := enemy.get("muzzle") as MeshInstance3D
		if muzzle_node != null:
			muzzle_node.visible = float(enemy.get("muzzle_t", 0.0)) > 0.0
		var legs: Array = [enemy.get("leg_l"), enemy.get("leg_r")]
		var root_node := enemy.get("root") as Node3D
		var torso_node := enemy.get("torso") as Node3D
		var gun_node := enemy.get("gun") as Node3D
		var gun_base: Vector3 = enemy.get("gun_base", Vector3(0.28, 0.35, -0.35))
		enemy["pose_accum"] = float(enemy.get("pose_accum", 0.0)) + step_dt
		if enemy["pose_accum"] >= 0.05:
			enemy["pose_accum"] = 0.0
			if dist <= 84.0:
				_pose_character_rig(
					root_node,
					torso_node,
					legs,
					enemy.get("arms", []),
					gun_node,
					gun_base,
					float(enemy.get("leg_base_y", -0.55)),
					float(enemy.get("root_base_y", 0.0)),
					anim_t,
					float(enemy.get("locomotion_speed", actual_speed)),
					hit_t,
					float(enemy.get("recoil", recoil)),
					aim_blend,
					step_dt,
					moved_flat
				)

		if dist < 1.5 and _contact_damage_timer <= 0.0 and not _is_local_player_dead() and not _in_safe_camp(pos):
			_last_damage_source = pos
			_damage_dir_timer = 1.2
			_apply_player_contact_damage(step_dt, enemy)
			_contact_damage_timer = CONTACT_DAMAGE_COOLDOWN


func _update_enemy_labels(delta: float) -> void:
	if _player == null:
		return
	var cam_pos := _node_world_pos(_player) + Vector3(0.0, 1.1, 0.0)
	var cam_forward := -_node_world_basis(_player).z
	if _camera != null and is_instance_valid(_camera):
		cam_pos = _node_world_pos(_camera)
		cam_forward = -_node_world_basis(_camera).z
	for enemy in _enemies:
		var label := enemy.get("label") as Label3D
		var hp_bar := enemy.get("hp_bar") as MeshInstance3D
		if label == null and hp_bar == null:
			continue
		var alive := bool(enemy.get("alive", false))
		var timer := maxf(0.0, float(enemy.get("damage_label_timer", 0.0)) - delta)
		enemy["damage_label_timer"] = timer
		var node := enemy.get("node") as Node3D
		if node == null or not is_instance_valid(node):
			if label != null:
				label.visible = false
			if hp_bar != null:
				hp_bar.visible = false
			var hidden_cue := enemy.get("cue") as Label3D
			if hidden_cue != null:
				hidden_cue.visible = false
			continue
		var enemy_pos := node.global_position if node.is_inside_tree() else node.position
		var center := enemy_pos + Vector3(0.0, 0.9, 0.0)
		var to_enemy := center - cam_pos
		var dist := to_enemy.length()
		var aimed := MissionHudScript.enemy_aimed_at(cam_forward, to_enemy, dist)
		var ai_state := str(enemy.get("ai_state", EnemyAIRules.STATE_PATROL))
		var awareness := float(enemy.get("awareness", 0.0))
		var cue_text := EnemyAIRules.discovery_cue(ai_state, awareness)
		var line_of_sight := false
		if alive and (timer > 0.0 or aimed or dist <= MissionHudScript.ENEMY_LABEL_NEAR_RANGE or (cue_text != "" and dist <= 46.0)):
			if is_inside_tree():
				var label_los_timer := maxf(0.0, float(enemy.get("label_los_timer", 0.0)) - delta)
				if label_los_timer <= 0.0 or not enemy.has("label_los"):
					label_los_timer = 0.12
					enemy["label_los"] = _has_line_of_sight_to_player(enemy_pos + Vector3(0.0, 1.0, 0.0))
				enemy["label_los_timer"] = label_los_timer
				line_of_sight = bool(enemy.get("label_los", false))
			else:
				line_of_sight = _has_line_of_sight_to_player(enemy_pos + Vector3(0.0, 1.0, 0.0))
		var state := MissionHudScript.enemy_label_state(alive, timer, aimed, dist, line_of_sight)
		var show_label := bool(state.get("visible", false))
		if label != null:
			label.visible = show_label
			if show_label:
				var alpha := clampf(float(state.get("alpha", 1.0)), 0.0, 1.0)
				label.modulate.a = alpha
				var s := float(state.get("scale", 1.0))
				label.scale = Vector3(s, s, s)
		if hp_bar != null:
			hp_bar.visible = show_label
			if show_label:
				var hs := float(state.get("scale", 1.0))
				hp_bar.scale = Vector3(hp_bar.scale.x, hs, hs)
		var cue := enemy.get("cue") as Label3D
		if cue != null:
			var show_cue := alive and cue_text != "" and line_of_sight and dist <= 46.0 and not _briefing_active and not _pause_active
			cue.visible = show_cue
			if show_cue:
				cue.text = cue_text
				if cue_text == "?":
					cue.modulate = Color(0.92, 0.74, 0.36, 0.92)
				else:
					cue.modulate = Color(0.90, 0.42, 0.32, 0.96)
				var cs := clampf(1.15 - dist * 0.01, 0.72, 1.15)
				cue.scale = Vector3(cs, cs, cs)


func _update_enemy_attack(
	enemy: Dictionary,
	_node: Node3D,
	pos: Vector3,
	dist: float,
	dir: Vector3,
	engaged: bool,
	delta: float
) -> void:
	var fire_cd := maxf(0.0, float(enemy.get("fire_cooldown", 0.0)) - delta)
	enemy["fire_cooldown"] = fire_cd
	var enemy_id := str(enemy.get("id", "german_soldier"))
	var enemy_index := int(enemy.get("index", 0))
	var attack_range := float(enemy.get("attack_range", 8.0))
	var glint := enemy.get("aim_glint") as MeshInstance3D
	var suppressed := float(enemy.get("suppressed_timer", 0.0)) > 0.0
	var ai_state := str(enemy.get("ai_state", ""))
	var state_allows_fire := ai_state == "" or ai_state == EnemyAIRules.STATE_ENGAGE
	var player_safe := _player != null and _in_safe_camp(_node_world_pos(_player))
	var can_engage := engaged and bool(enemy.get("alive", true)) and dist <= EnemyCombatRules.effective_range(attack_range) and not _is_local_player_dead() and not suppressed and state_allows_fire and not player_safe
	var has_los := false
	if can_engage:
		var attack_los_timer := maxf(0.0, float(enemy.get("attack_los_timer", 0.0)) - delta)
		if attack_los_timer <= 0.0 or not enemy.has("attack_los"):
			attack_los_timer = 0.12
			enemy["attack_los"] = _has_line_of_sight_to_player(pos + Vector3(0.0, 1.0, 0.0))
		enemy["attack_los_timer"] = attack_los_timer
		has_los = bool(enemy.get("attack_los", false))
	if not can_engage or not has_los:
		enemy["aiming"] = false
		enemy["aim_timer"] = 0.0
		enemy["burst_left"] = 0
		if glint != null:
			glint.visible = false
		return
	var burst_left := int(enemy.get("burst_left", 0))
	if burst_left > 0:
		if fire_cd <= 0.0:
			_enemy_fire_shot(enemy, pos, dist, dir)
			burst_left -= 1
			enemy["burst_left"] = burst_left
			if burst_left > 0:
				enemy["fire_cooldown"] = EnemyCombatRules.INTRA_BURST_INTERVAL
			else:
				enemy["aiming"] = false
				enemy["fire_cooldown"] = EnemyCombatRules.burst_cooldown(enemy_index, enemy_id)
	elif bool(enemy.get("aiming", false)):
		var aim_timer := maxf(0.0, float(enemy.get("aim_timer", 0.0)) - delta)
		enemy["aim_timer"] = aim_timer
		if aim_timer <= 0.0:
			_enemy_fire_shot(enemy, pos, dist, dir)
			var extra_shots := EnemyCombatRules.burst_count(enemy_id) - 1
			enemy["burst_left"] = extra_shots
			if extra_shots > 0:
				enemy["aiming"] = true
				enemy["fire_cooldown"] = EnemyCombatRules.INTRA_BURST_INTERVAL
			else:
				enemy["aiming"] = false
				enemy["aim_timer"] = 0.0
				enemy["fire_cooldown"] = EnemyCombatRules.burst_cooldown(enemy_index, enemy_id)
	elif fire_cd <= 0.0:
		enemy["aiming"] = true
		enemy["aim_timer"] = EnemyCombatRules.aim_delay(enemy_index, enemy_id)
		enemy["burst_left"] = 0
	if glint != null:
		glint.visible = bool(enemy.get("aiming", false)) or int(enemy.get("burst_left", 0)) > 0


func _enemy_fire_shot(enemy: Dictionary, pos: Vector3, dist: float, dir: Vector3) -> void:
	if _player == null:
		return
	if _in_safe_camp(_node_world_pos(_player)):
		return
	var enemy_name := str(enemy.get("name", "Enemy"))
	var attack_range := float(enemy.get("attack_range", 8.0))
	var base_damage := int(enemy.get("damage", 10))
	var moving := _player_is_moving()
	var crouched := _player_is_crouched()
	var outcome := EnemyCombatRules.resolve_shot(
		_rng.randf(), dist, attack_range, moving, crouched, _sprinting, base_damage
	)
	var hit := bool(outcome.get("hit", false))
	var dmg := int(outcome.get("damage", 0))
	var from_pos := pos + Vector3(0.0, 1.0, 0.0)
	var target := _node_world_pos(_player) + Vector3(0.0, lerpf(1.0, 0.62, clampf(_crouch_blend, 0.0, 1.0)), 0.0)
	if hit and dmg > 0:
		if _apply_player_damage(dmg):
			_notify_feedback("%s fired! (-%d)" % [enemy_name, dmg], MissionHudScript.COLOR_RUST)
			_damage_flash = 1.0
			_last_damage_source = pos
			_damage_dir_timer = 1.2
	else:
		var miss := EnemyCombatRules.miss_target(target, dir, int(enemy.get("index", 0)))
		target = miss.get("point", target)
		if bool(miss.get("whiz", false)):
			_suppression_feedback()
	_spawn_muzzle_puff(from_pos + dir * 0.8)
	_spawn_shot_fx(from_pos, target, hit, false)
	_combat_audio_timer = 5.0
	var enemy_id := str(enemy.get("id", "german_soldier"))
	if _is_finite_vec3(from_pos):
		_play_audio_at(AudioRules.enemy_fire_sound(enemy_id), from_pos, 0.0)
	if hit:
		if _player != null and _is_finite_vec3(target):
			_play_audio_at("impact_thud", target, -2.0)
	else:
		_play_audio_at(AudioRules.whiz_sound(int(enemy.get("index", 0))), target, 0.0)
	enemy["recoil"] = 1.0
	var muzzle_node := enemy.get("muzzle") as MeshInstance3D
	if muzzle_node != null:
		muzzle_node.visible = true
		enemy["muzzle_t"] = 0.06


func _suppression_feedback() -> void:
	_suppression_events += 1
	if _suppression_feedback_timer > 0.0:
		return
	_suppression_feedback_timer = EnemyCombatRules.WHIZ_BY_EVENT_COOLDOWN
	if _hud != null:
		_hud.push_event(EnemyCombatRules.WHIZ_BY_TEXT, MissionHudScript.COLOR_MUTED)


func _apply_player_contact_damage(_delta: float, _enemy: Dictionary) -> void:
	_apply_player_damage(10)


func _apply_player_damage(damage: int) -> bool:
	# Local player damage; net mode routes through host for shared HP state.
	if _player_hit_invuln > 0.0:
		return false
	if _is_net_mode():
		var peer_id := multiplayer.get_unique_id()
		_request_player_damage(peer_id, damage)
		_damage_flash = 1.0
		_player_hit_invuln = PLAYER_HIT_INVULN
		return true
	if GameState.roster.is_empty():
		return false
	var merc: MercenaryData = GameState.get_active_merc()
	if merc == null or GameState.mission_dead:
		return false
	GameState.apply_deployed_damage(damage)
	_damage_flash = 1.0
	_player_hit_invuln = PLAYER_HIT_INVULN
	if GameState.mission_hp <= 0:
		_request_fail()
	return true


func _request_abort() -> void:
	if _fail_requested:
		return
	_fail_requested = true
	_mark_leaving()
	if not _is_net_mode():
		GameState.abort_mission("aborted_pause")
		get_tree().change_scene_to_file("res://game/src/ui/results.tscn")
		return
	if multiplayer.is_server():
		_host_request_abort()
	else:
		rpc_id(1, "_request_abort_rpc")


func _request_player_damage(peer_id: int, damage: int) -> void:
	if not _is_net_mode():
		return
	if multiplayer.is_server():
		_host_apply_player_damage(peer_id, damage)
	else:
		rpc_id(1, "_request_player_damage_rpc", peer_id, damage)


@rpc("any_peer", "reliable")
func _request_player_damage_rpc(peer_id: int, damage: int) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	# only allow players to report their own damage in this skeleton
	if sender != peer_id:
		return
	_host_apply_player_damage(peer_id, damage)


func _host_apply_player_damage(peer_id: int, damage: int) -> void:
	if not multiplayer.is_server():
		return
	if not _player_hp_by_peer.has(peer_id):
		_player_hp_by_peer[peer_id] = _default_player_hp()
	var cur_state := str(_player_state_by_peer.get(peer_id, "alive"))
	if cur_state == "dead" or cur_state == "downed":
		return
	var hp: int = maxi(0, int(_player_hp_by_peer[peer_id]) - maxi(0, damage))
	_player_hp_by_peer[peer_id] = hp
	var state := "downed" if hp <= 0 else "alive"
	var bleed := PLAYER_BLEEDOUT_SECONDS if state == "downed" else 0.0
	_player_state_by_peer[peer_id] = state
	_player_bleedout_by_peer[peer_id] = bleed
	rpc("_apply_player_state", peer_id, hp, state, bleed)
	_apply_player_state(peer_id, hp, state, bleed)
	if state == "downed" and _all_players_down_or_dead():
		_host_request_fail()


@rpc("authority", "reliable")
func _apply_player_state(peer_id: int, hp: int, state: String, bleedout: float = 0.0) -> void:
	var old_hp := int(_player_hp_by_peer.get(peer_id, hp))
	var old_state := str(_player_state_by_peer.get(peer_id, "alive"))
	_player_hp_by_peer[peer_id] = maxi(0, hp)
	_player_state_by_peer[peer_id] = state
	_player_bleedout_by_peer[peer_id] = bleedout
	var local_id := 1
	if is_inside_tree() and multiplayer != null:
		local_id = multiplayer.get_unique_id()
	if peer_id == local_id and hp < old_hp:
		_damage_flash = 1.0
	if peer_id == local_id and state != old_state:
		if state == "downed":
			_radio_message("You are down! Hold out for a revive.", MissionHudScript.COLOR_RUST)
			_play_audio("impact_thud")
		elif state == "dead":
			_radio_message("Operative down.", MissionHudScript.COLOR_RUST)
		elif old_state == "downed" and state == "alive":
			_radio_message("Revived. Back on your feet.", MissionHudScript.COLOR_OLIVE)
	_refresh_hud()


func _has_line_of_sight_to_player(from_pos: Vector3) -> bool:
	if _player == null:
		return false
	if not is_inside_tree():
		return true
	var target_height := lerpf(1.0, 0.62, clampf(_crouch_blend, 0.0, 1.0))
	var to_pos := _node_world_pos(_player) + Vector3(0, target_height, 0)
	var space := get_world_3d().direct_space_state
	if space == null:
		return true
	var query := PhysicsRayQueryParameters3D.create(from_pos, to_pos)
	query.exclude = [_player]
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return true
	# if we hit the player collider somehow, treat as visible
	var collider: Variant = hit.get("collider")
	return collider == _player


func _all_players_dead() -> bool:
	if _player_state_by_peer.is_empty():
		return false
	for key in _player_state_by_peer.keys():
		if str(_player_state_by_peer[key]) != "dead":
			return false
	return true


func _all_players_down_or_dead() -> bool:
	if _player_state_by_peer.is_empty():
		return false
	for key in _player_state_by_peer.keys():
		var st := str(_player_state_by_peer[key])
		if st != "dead" and st != "downed":
			return false
	return true


func _request_fail() -> void:
	if _fail_requested:
		return
	_fail_requested = true
	_mark_leaving()
	if not _is_net_mode():
		GameState.fail_mission(_failure_cause())
		get_tree().change_scene_to_file("res://game/src/ui/results.tscn")
		return
	if multiplayer.is_server():
		_host_request_fail()
	else:
		rpc_id(1, "_request_fail_rpc")


func _failure_cause() -> String:
	if _is_net_mode() and _all_players_down_or_dead():
		return "squad_wiped"
	if GameState.roster.size() > 1:
		return "active_merc_killed"
	return "all_dead" if GameState.roster.is_empty() else "active_merc_killed"


@rpc("any_peer", "reliable")
func _request_abort_rpc() -> void:
	if not multiplayer.is_server():
		return
	_host_request_abort()


func _host_request_abort() -> void:
	if not multiplayer.is_server():
		return
	if not GameState.mission_started:
		return
	var result := GameState.abort_mission("aborted_pause")
	if _is_net_mode():
		SessionNet.end_mission()
	rpc("_apply_fail_result", result)
	_apply_fail_result(result)


@rpc("any_peer", "reliable")
func _request_fail_rpc() -> void:
	if not multiplayer.is_server():
		return
	_host_request_fail()


func _host_request_fail() -> void:
	if not multiplayer.is_server():
		return
	if not GameState.mission_started:
		return
	var result := GameState.fail_mission(_failure_cause())
	if _is_net_mode():
		SessionNet.end_mission()
	rpc("_apply_fail_result", result)
	_apply_fail_result(result)


@rpc("authority", "reliable")
func _apply_fail_result(result: String) -> void:
	GameState.last_result = result
	GameState.mission_started = false
	_mark_leaving()
	get_tree().change_scene_to_file("res://game/src/ui/results.tscn")


func _setup_mission_def() -> void:
	var era := "wwii"
	var mission_id := ""
	var contract_id := ""
	var player_side := ""
	if GameState.active_contract != null:
		era = str(GameState.active_contract.era)
		mission_id = str(GameState.active_contract.mission_id)
		contract_id = str(GameState.active_contract.id)
		player_side = str(GameState.active_contract.player_side)
	_mission_def = _content.get_mission_for_contract(mission_id, contract_id, era, player_side)
	_layout = {}


func _mission_enemy_summary() -> String:
	var enemy_ids: Array = _mission_def.get("enemy_ids", [])
	var summary := _content.describe_enemy_composition(enemy_ids)
	if summary == "":
		return "Unknown"
	return summary


func _mission_setting() -> String:
	var explicit := str(_mission_def.get("setting", ""))
	if explicit != "":
		return explicit
	var era := str(GameState.active_contract.era) if GameState.active_contract != null else "wwii"
	if era == "cold_war":
		return "Cold War Zone"
	if era == "modern":
		return "Modern Zone"
	return "Ancre Sector, September 1916"


func _apply_runtime_settings() -> void:
	var settings: Dictionary = GameState.runtime_settings()
	var sens := float(settings.get("mouse_sensitivity", 1.0))
	_mouse_sensitivity = 0.002 * clampf(sens, AudioRules.SENS_MIN, AudioRules.SENS_MAX)
	_invert_y = bool(settings.get("invert_y", false))
	_base_fov = clampf(float(settings.get("fov", AudioRules.FOV_DEFAULT)), AudioRules.FOV_MIN, AudioRules.FOV_MAX)
	_reduced_motion = bool(settings.get("reduced_motion", false))
	if DisplayServer.get_name() != "headless":
		var fullscreen := bool(settings.get("fullscreen", true))
		if fullscreen:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		else:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if bool(settings.get("vsync", true)) else DisplayServer.VSYNC_DISABLED
		)
	var audio_manager := _audio()
	if audio_manager != null and audio_manager.has_method("apply_settings"):
		audio_manager.call("apply_settings", settings)
	if _camera != null:
		_camera.fov = _base_fov


const MODEL_DIR := "res://game/assets/models/"


func _model_mesh(model_name: String) -> Mesh:
	if model_name == "":
		return null
	var path := MODEL_DIR + model_name + ".obj"
	if not ResourceLoader.exists(path):
		return null
	var res = load(path)
	if res is Mesh:
		return res as Mesh
	return null


func _add_model_instance(parent: Node3D, model_name: String, pos: Vector3 = Vector3.ZERO, rot_deg: Vector3 = Vector3.ZERO, scale_v: Vector3 = Vector3.ONE, visibility_end: float = 360.0) -> MeshInstance3D:
	var mesh := _prepared_model_mesh(model_name)
	if mesh == null:
		return null
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.position = pos
	inst.rotation_degrees = rot_deg
	inst.scale = scale_v
	if visibility_end > 0.0:
		inst.visibility_range_end = visibility_end
	parent.add_child(inst)
	return inst


func _weapon_model_name(weapon_id: String = "") -> String:
	var wid := weapon_id if weapon_id != "" else _weapon_id
	match wid:
		"pistol_1911":
			return "view_pistol_1911"
		"mg_browning":
			return "view_mg_browning"
		"shotgun_12ga":
			return "view_shotgun_12ga"
		"rifle_30cal":
			return "view_rifle_30cal"
		"rifle_m24":
			return "view_rifle_m24"
		_:
			return ""


func _weapon_gun_model_name(weapon_id: String) -> String:
	match weapon_id:
		"pistol_1911", "mg_browning", "shotgun_12ga", "rifle_30cal", "rifle_m24":
			return weapon_id
		_:
			return "rifle_m24"


func _weapon_muzzle_z(weapon_id: String) -> float:
	match weapon_id:
		"pistol_1911":
			return -0.215
		"mg_browning":
			return -1.090
		"shotgun_12ga":
			return -0.885
		"rifle_30cal":
			return -1.060
		_:
			return -0.870


static func ads_pose_from_sights(sight_rear: Vector3, sight_front: Vector3, eye_relief: float) -> Dictionary:
	var depth := sight_rear.z - sight_front.z
	var drop := sight_rear.y - sight_front.y
	var pitch := atan2(drop, depth) if depth > 0.0001 else 0.0
	var rotated_rear := Basis(Vector3.RIGHT, pitch) * sight_rear
	return {
		"ads_pos": Vector3(-rotated_rear.x, -rotated_rear.y, -eye_relief - rotated_rear.z),
		"ads_rot": Vector3(rad_to_deg(pitch), 0.0, 0.0),
	}


static func _sight_pose(
	weapon_id: String,
	hip_pos: Vector3,
	hip_rot: Vector3,
	sight_rear: Vector3,
	sight_front: Vector3,
	eye_relief: float,
	ads_fov: float,
	kick: float,
	scoped: bool,
	ads_near: float = 0.0,
	hide_materials: Array = []
) -> Dictionary:
	var ads := ads_pose_from_sights(sight_rear, sight_front, eye_relief)
	return {
		"id": weapon_id,
		"pos": hip_pos,
		"rot": hip_rot,
		"ads_pos": ads.get("ads_pos", Vector3.ZERO),
		"ads_rot": ads.get("ads_rot", Vector3.ZERO),
		"ads_fov": ads_fov,
		"kick": kick,
		"sight_rear": sight_rear,
		"sight_front": sight_front,
		"ads_eye_relief": eye_relief,
		"scoped": scoped,
		"ads_near": maxf(CAMERA_NEAR_PLANE, ads_near) if ads_near > 0.0 else CAMERA_NEAR_PLANE,
		"ads_hide_materials": hide_materials.duplicate(),
	}


func _weapon_view_pose(weapon_id: String) -> Dictionary:
	# Sight anchors match tools/build_3d_assets.py view-model geometry (muzzle -Z, stock +Z):
	# rear/front reference points are aligned along the camera -Z axis at ADS.
	# Clearance notes from mesh ray checks: the 1911 hammer sits above its sight plane
	# (ads_near clips it behind the rear sight); the Browning carry handle uses the
	# wood_dark surface (hidden only during ADS so the rear/front sight line is clear).
	match weapon_id:
		"pistol_1911":
			return _sight_pose(
				weapon_id, Vector3(0.18, -0.17, -0.30), Vector3.ZERO,
				Vector3(0.0, 0.083, 0.006), Vector3(0.0, 0.0825, -0.180),
				0.25, 58.0, 0.07, false, 0.235
			)
		"mg_browning":
			return _sight_pose(
				weapon_id, Vector3(0.20, -0.25, -0.74), Vector3.ZERO,
				Vector3(0.0, 0.132, 0.070), Vector3(0.0, 0.119, -0.955),
				0.45, 58.0, 0.05, false, 0.24, ["wood_dark"]
			)
		"shotgun_12ga":
			return _sight_pose(
				weapon_id, Vector3(0.20, -0.21, -0.36), Vector3.ZERO,
				Vector3(0.0, 0.077, 0.095), Vector3(0.0, 0.095, -0.845),
				0.28, 56.0, 0.14, false, 0.17
			)
		"rifle_30cal":
			return _sight_pose(
				weapon_id, Vector3(0.20, -0.21, -0.38), Vector3.ZERO,
				Vector3(0.0, 0.146, 0.222), Vector3(0.0, 0.146, -0.300),
				0.12, 24.0, 0.13, true
			)
		_:
			return _sight_pose(
				"rifle_m24", Vector3(0.20, -0.21, -0.36), Vector3.ZERO,
				Vector3(0.0, 0.125, 0.052), Vector3(0.0, 0.125, -0.832),
				0.18, 52.0, 0.12, false
			)


func _add_view_muzzle_fx(muzzle_z: float) -> void:
	_muzzle_flash = MeshInstance3D.new()
	var flash_box := BoxMesh.new()
	flash_box.size = Vector3(0.09, 0.09, 0.16)
	_muzzle_flash.mesh = flash_box
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(1.0, 0.85, 0.35, 1.0)
	fmat.emission_enabled = true
	fmat.emission = Color(1.0, 0.75, 0.25, 1.0)
	fmat.emission_energy_multiplier = 1.9
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_muzzle_flash.material_override = fmat
	_muzzle_flash.position = Vector3(0.0, 0.035, muzzle_z)
	_muzzle_flash.visible = false
	_weapon_holder.add_child(_muzzle_flash)

	_muzzle_smoke = CPUParticles3D.new()
	_muzzle_smoke.name = "MuzzleSmoke"
	_muzzle_smoke.amount = 10
	_muzzle_smoke.lifetime = 0.55
	_muzzle_smoke.one_shot = true
	_muzzle_smoke.explosiveness = 0.9
	_muzzle_smoke.randomness = 0.45
	_muzzle_smoke.emitting = false
	_muzzle_smoke.local_coords = false
	_muzzle_smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_muzzle_smoke.emission_sphere_radius = 0.03
	_muzzle_smoke.direction = Vector3(0.0, 0.08, -1.0)
	_muzzle_smoke.spread = 16.0
	_muzzle_smoke.gravity = Vector3(0.12, 0.45, 0.0)
	_muzzle_smoke.initial_velocity_min = 1.2
	_muzzle_smoke.initial_velocity_max = 2.6
	_muzzle_smoke.scale_amount_min = 0.06
	_muzzle_smoke.scale_amount_max = 0.17
	_muzzle_smoke.color = Color(1.0, 1.0, 1.0, 1.0)
	_muzzle_smoke.color_ramp = _make_smoke_gradient(
		Color(0.74, 0.72, 0.68, 0.36),
		Color(0.62, 0.61, 0.58, 0.22),
		Color(0.55, 0.54, 0.52, 0.0)
	)
	_muzzle_smoke.mesh = _particle_quad_mesh(1.0)
	_muzzle_smoke.position = Vector3(0.0, 0.04, muzzle_z)
	_muzzle_smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_weapon_holder.add_child(_muzzle_smoke)

	_muzzle_light = OmniLight3D.new()
	_muzzle_light.light_color = Color(1.0, 0.8, 0.4, 1.0)
	_muzzle_light.light_energy = 0.0
	_muzzle_light.omni_range = 6.0
	_muzzle_light.light_volumetric_fog_energy = 1.8
	_muzzle_light.position = Vector3(0.0, 0.05, muzzle_z + 0.25)
	_weapon_holder.add_child(_muzzle_light)


func _apply_ads_sight_clearance(active: bool) -> void:
	if _weapon_mesh == null or _weapon_mesh.mesh == null:
		return
	var hide_names: Array = _weapon_pose.get("ads_hide_materials", [])
	if hide_names.is_empty():
		return
	if active:
		if _ads_hide_active:
			return
		_ads_hide_active = true
		if _ads_hide_material == null:
			_ads_hide_material = StandardMaterial3D.new()
			_ads_hide_material.resource_name = "ads_sight_clearance_hidden"
			_ads_hide_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_ads_hide_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_ads_hide_material.albedo_color = Color(0.0, 0.0, 0.0, 0.0)
		for i in range(_weapon_mesh.mesh.get_surface_count()):
			var source := _weapon_mesh.mesh.surface_get_material(i)
			if source != null and hide_names.has(str(source.resource_name)):
				_weapon_mesh.set_surface_override_material(i, _ads_hide_material)
		return
	if not _ads_hide_active:
		return
	_ads_hide_active = false
	for i in range(_weapon_mesh.mesh.get_surface_count()):
		var source := _weapon_mesh.mesh.surface_get_material(i)
		if source != null and hide_names.has(str(source.resource_name)):
			_weapon_mesh.set_surface_override_material(i, null)


func _build_weapon_view() -> void:
	if _camera == null:
		return
	_clear_viewmodel_arms()
	_ads_hide_active = false
	_ads_hide_material = null
	_weapon_holder = Node3D.new()
	_weapon_holder.name = "WeaponHolder"
	_camera.add_child(_weapon_holder)
	_weapon_pose = _weapon_view_pose(_weapon_id)
	_weapon_base_pos = _weapon_pose.get("pos", Vector3(0.20, -0.21, -0.36))
	_weapon_base_rot = _weapon_pose.get("rot", Vector3.ZERO)
	_weapon_holder.position = _weapon_base_pos
	_weapon_holder.rotation_degrees = _weapon_base_rot
	_weapon_holder.visible = true
	var muzzle_z := _weapon_muzzle_z(_weapon_id)

	var view_mesh := _prepared_model_mesh(_weapon_model_name())
	if view_mesh != null:
		_weapon_mesh = MeshInstance3D.new()
		_weapon_mesh.mesh = view_mesh
		_apply_appearance_material_overrides(_weapon_mesh, GameState.get_active_merc())
		_weapon_holder.add_child(_weapon_mesh)
		_weapon_mag = null
		_build_viewmodel_arms()
		_add_view_muzzle_fx(muzzle_z)
		return

	# Primitive fallback keeps the mission playable if imported assets are absent.
	_weapon_mesh = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.12, 0.12, 0.7)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.22, 0.22, 0.22, 1.0)
	if "rifle" in _weapon_id:
		mat.albedo_color = Color(0.28, 0.24, 0.18, 1.0)
		box.size = Vector3(0.1, 0.12, 0.9)
	elif "pistol" in _weapon_id:
		box.size = Vector3(0.08, 0.10, 0.34)
	elif "mg" in _weapon_id:
		box.size = Vector3(0.13, 0.16, 1.0)
	elif "shotgun" in _weapon_id:
		mat.albedo_color = Color(0.32, 0.25, 0.18, 1.0)
		box.size = Vector3(0.13, 0.12, 0.75)
	_weapon_mesh.mesh = box
	_weapon_mesh.material_override = mat
	_weapon_mesh.position = Vector3.ZERO
	_weapon_holder.add_child(_weapon_mesh)

	_weapon_mag = MeshInstance3D.new()
	var mag_box := BoxMesh.new()
	mag_box.size = Vector3(0.05, 0.18, 0.1)
	_weapon_mag.mesh = mag_box
	var magmat := StandardMaterial3D.new()
	magmat.albedo_color = Color(0.14, 0.14, 0.14, 1.0)
	_weapon_mag.material_override = magmat
	_weapon_mag.position = Vector3(0, -0.16, 0.05)
	_weapon_holder.add_child(_weapon_mag)

	var hand_mat := StandardMaterial3D.new()
	hand_mat.albedo_color = Color(0.45, 0.42, 0.36, 1.0)
	for sx in [-0.07, 0.07]:
		var arm := MeshInstance3D.new()
		var abox := BoxMesh.new()
		abox.size = Vector3(0.07, 0.07, 0.35)
		arm.mesh = abox
		arm.material_override = hand_mat
		arm.position = Vector3(sx, -0.1, 0.2)
		arm.rotation_degrees = Vector3(-10, 0, 0)
		_weapon_holder.add_child(arm)

	_add_view_muzzle_fx(muzzle_z)


func _clear_viewmodel_arms() -> void:
	if _viewmodel_rig != null:
		if _viewmodel_rig.get_parent() != null:
			_viewmodel_rig.get_parent().remove_child(_viewmodel_rig)
		_viewmodel_rig.free()
		_viewmodel_rig = null
	if _viewmodel_fallback_arms != null:
		if _viewmodel_fallback_arms.get_parent() != null:
			_viewmodel_fallback_arms.get_parent().remove_child(_viewmodel_fallback_arms)
		_viewmodel_fallback_arms.free()
		_viewmodel_fallback_arms = null


func _build_viewmodel_arms() -> void:
	if _camera == null or _weapon_holder == null:
		return
	var merc: MercenaryData = GameState.get_active_merc()
	_viewmodel_rig = ViewmodelRig.new()
	_viewmodel_rig.name = "ViewmodelRig"
	_camera.add_child(_viewmodel_rig)
	if not _viewmodel_rig.setup(merc, _weapon_id, _weather_wetness()):
		_camera.remove_child(_viewmodel_rig)
		_viewmodel_rig.free()
		_viewmodel_rig = null
		_add_fallback_view_arms()
		return
	_viewmodel_rig.update_pose(_weapon_holder, 0.0, 0.0)


func _add_fallback_view_arms() -> void:
	# Primitive legs/arms are only used when the rigged character assets are absent.
	if _weapon_holder == null:
		return
	_viewmodel_fallback_arms = Node3D.new()
	_viewmodel_fallback_arms.name = "FallbackViewArms"
	_weapon_holder.add_child(_viewmodel_fallback_arms)
	var merc: MercenaryData = GameState.get_active_merc()
	var arm_side := EraContext.default_side(GameState.active_era_id())
	var sleeve_tint := IdentityRules.uniform_color(IdentityRules.side_palette(arm_side)) if merc != null else Color(0.30, 0.32, 0.23, 1.0)
	var glove_tint := IdentityRules.skin_color(merc.look.skin_tone if merc != null and merc.look != null else "tan") if merc != null else Color(0.42, 0.34, 0.26, 1.0)
	var sleeve_mat := CharacterMaterialLibrary.build_material("sleeve_ally", sleeve_tint, _weather_wetness())
	var glove_mat := CharacterMaterialLibrary.build_material("glove", glove_tint, _weather_wetness())
	var grip := ViewmodelRig.grip_config(_weapon_id)
	for side in ["right", "left"]:
		var grip_pos: Vector3 = grip.get(side, Vector3(0.0, -0.05, -0.2))
		var side_sign := 1.0 if side == "right" else -1.0
		var suffix_text := "R" if side == "right" else "L"
		var arm := MeshInstance3D.new()
		arm.name = "FallbackViewArm%s" % suffix_text
		var arm_mesh := CapsuleMesh.new()
		arm_mesh.radius = 0.045
		arm_mesh.height = 0.34
		arm_mesh.radial_segments = 12
		arm_mesh.rings = 4
		arm.mesh = arm_mesh
		arm.material_override = sleeve_mat
		arm.position = grip_pos + Vector3(side_sign * 0.18, -0.22, 0.26)
		arm.rotation_degrees = Vector3(-52.0, 0.0, side_sign * 20.0)
		_viewmodel_fallback_arms.add_child(arm)
		var hand := MeshInstance3D.new()
		hand.name = "FallbackViewHand%s" % suffix_text
		var hand_mesh := SphereMesh.new()
		hand_mesh.radius = 0.045
		hand_mesh.height = 0.08
		hand_mesh.radial_segments = 10
		hand_mesh.rings = 6
		hand.mesh = hand_mesh
		hand.material_override = glove_mat
		hand.position = grip_pos
		_viewmodel_fallback_arms.add_child(hand)


func _character_style_for_enemy(enemy_id: String) -> String:
	if "sergeant" in enemy_id or "officer" in enemy_id:
		return "officer"
	return "enemy"


func _enemy_gun_model_id(enemy_id: String) -> String:
	if "machine_gunner" in enemy_id:
		return "mg_browning"
	if "ally" in enemy_id:
		return "rifle_m24"
	return "rifle_30cal"


func _apply_appearance_material_overrides(mi: MeshInstance3D, merc: MercenaryData) -> void:
	if mi == null or mi.mesh == null or merc == null:
		return
	var mesh: Mesh = mi.mesh
	for surface_index in range(mesh.get_surface_count()):
		var mat := mesh.surface_get_material(surface_index)
		if not (mat is StandardMaterial3D):
			continue
		var source := mat as StandardMaterial3D
		var tint: Variant = _appearance_tint_for_material(str(source.resource_name), merc)
		if tint == null:
			continue
		var override_mat := CharacterMaterialLibrary.material_from_source(source, 0.0, tint)
		if override_mat == null:
			continue
		override_mat.metallic_specular = 0.42
		_merc_style_materials.append(override_mat)
		mi.set_surface_override_material(surface_index, override_mat)


func _appearance_tint_for_material(mat_name: String, merc: MercenaryData) -> Variant:
	if merc == null:
		return null
	var legacy_side := EraContext.default_side(GameState.active_era_id())
	if GameState.active_contract != null:
		legacy_side = str(GameState.active_contract.player_side)
	var legacy_palette := IdentityRules.side_palette(legacy_side)
	var legacy_tier := str(merc.kit.tier) if merc.kit != null else "issue"
	var legacy_helmet := IdentityRules.helmet_variant_for_side(legacy_side, legacy_tier)
	match mat_name:
		"uniform_ally", "sleeve_ally":
			return IdentityRules.uniform_color(legacy_palette)
		"uniform_ally_dark":
			return IdentityRules.uniform_dark_color(legacy_palette)
		"skin", "skin_dark":
			return IdentityRules.skin_color(merc.look.skin_tone if merc.look != null else "tan")
		"helmet_ally":
			return IdentityRules.helmet_color(legacy_helmet, legacy_palette)
		_:
			return null


func _apply_mercenary_model_style(root: Node3D, meshes: Array, merc: MercenaryData) -> void:
	if root == null or merc == null:
		return
	for item in meshes:
		if item is MeshInstance3D:
			_apply_appearance_material_overrides(item as MeshInstance3D, merc)
	_add_mercenary_style_attachments(root, merc)


func _add_mercenary_style_attachments(root: Node3D, merc: MercenaryData) -> void:
	if root == null or merc == null:
		return
	if root.get_node_or_null("AppearanceStyle") != null:
		return
	var style_root := Node3D.new()
	style_root.name = "AppearanceStyle"
	root.add_child(style_root)
	_add_helmet_style_attachments(style_root, merc)
	_add_gear_style_attachments(style_root, merc)
	_add_class_style_attachments(style_root, merc)


func _style_group(parent: Node3D, group_name: String) -> Node3D:
	var group := Node3D.new()
	group.name = group_name
	parent.add_child(group)
	return group


func _style_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.78
	return mat


func _add_style_mesh(parent: Node3D, mesh: Mesh, pos: Vector3, color: Color, rot_deg: Vector3 = Vector3.ZERO, scale_v: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = _style_material(color)
	instance.position = pos
	instance.rotation_degrees = rot_deg
	instance.scale = scale_v
	parent.add_child(instance)
	return instance


func _add_style_box(parent: Node3D, box_size: Vector3, pos: Vector3, color: Color, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = box_size
	return _add_style_mesh(parent, box, pos, color, rot_deg)


func _add_style_cylinder(parent: Node3D, radius: float, height: float, pos: Vector3, color: Color, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = height
	cylinder.radial_segments = 10
	return _add_style_mesh(parent, cylinder, pos, color, rot_deg)


func _add_helmet_style_attachments(parent: Node3D, merc: MercenaryData) -> void:
	var legacy_side := EraContext.default_side(GameState.active_era_id())
	if GameState.active_contract != null:
		legacy_side = str(GameState.active_contract.player_side)
	var legacy_palette := IdentityRules.side_palette(legacy_side)
	var helmet_variant := IdentityRules.helmet_variant_for_side(legacy_side, str(merc.kit.tier) if merc.kit != null else "issue")
	match helmet_variant:
		"netted", "brodie_netted", "stahlhelm_netted":
			var netted_group := _style_group(parent, "Helmet_%s" % _helmet_style_variant_name(helmet_variant))
			var band := TorusMesh.new()
			band.inner_radius = 0.165
			band.outer_radius = 0.198
			band.rings = 20
			band.ring_segments = 6
			_add_style_mesh(netted_group, band, Vector3(0.0, 0.725, 0.0), Color(0.12, 0.14, 0.10, 1.0), Vector3.ZERO, Vector3(1.0, 1.0, 1.12))
			_add_style_box(netted_group, Vector3(0.36, 0.02, 0.03), Vector3(0.0, 0.775, 0.03), Color(0.16, 0.18, 0.12, 1.0))
			_add_style_box(netted_group, Vector3(0.03, 0.02, 0.40), Vector3(0.0, 0.775, 0.0), Color(0.16, 0.18, 0.12, 1.0))
			_add_style_box(netted_group, Vector3(0.04, 0.07, 0.04), Vector3(-0.18, 0.69, -0.03), Color(0.10, 0.11, 0.08, 1.0))
		"field_cap":
			var cap_group := _style_group(parent, "Helmet_field_cap")
			_add_style_cylinder(cap_group, 0.165, 0.09, Vector3(0.0, 0.80, 0.0), IdentityRules.uniform_dark_color(legacy_palette))
			_add_style_box(cap_group, Vector3(0.28, 0.028, 0.16), Vector3(0.0, 0.69, 0.19), IdentityRules.uniform_dark_color(legacy_palette))
			_add_style_box(cap_group, Vector3(0.04, 0.04, 0.02), Vector3(0.0, 0.79, 0.16), Color(0.78, 0.62, 0.24, 1.0))
		"brodie":
			var brodie_group := _style_group(parent, "Helmet_brodie")
			_add_style_mesh(brodie_group, _bowl_mesh(0.19, 0.08), Vector3(0.0, 0.73, 0.0), IdentityRules.helmet_color("brodie", legacy_palette))
			_add_style_mesh(brodie_group, _bowl_mesh(0.23, 0.025), Vector3(0.0, 0.705, 0.0), IdentityRules.helmet_color("brodie", legacy_palette).darkened(0.12))
		"stahlhelm":
			var stahl_group := _style_group(parent, "Helmet_stahlhelm")
			_add_style_mesh(stahl_group, _bowl_mesh(0.19, 0.12), Vector3(0.0, 0.73, 0.0), IdentityRules.helmet_color("stahlhelm", legacy_palette))
			_add_style_box(stahl_group, Vector3(0.36, 0.035, 0.05), Vector3(0.0, 0.70, 0.17), IdentityRules.helmet_color("stahlhelm", legacy_palette).darkened(0.12))
			_add_style_box(stahl_group, Vector3(0.05, 0.025, 0.22), Vector3(0.0, 0.78, 0.05), IdentityRules.helmet_color("stahlhelm", legacy_palette).lightened(0.05))
		_:
			var standard_group := _style_group(parent, "Helmet_standard")
			_add_style_box(standard_group, Vector3(0.045, 0.04, 0.03), Vector3(0.0, 0.705, 0.205), Color(0.30, 0.31, 0.27, 1.0))


func _helmet_style_variant_name(variant: String) -> String:
	if variant == "brodie_netted":
		return "brodie_netted"
	if variant == "stahlhelm_netted":
		return "stahlhelm_netted"
	return "netted"


func _bowl_mesh(radius: float, height: float) -> Mesh:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius * 0.62
	cylinder.bottom_radius = radius
	cylinder.height = height
	cylinder.radial_segments = 16
	return cylinder


func _add_gear_style_attachments(parent: Node3D, merc: MercenaryData) -> void:
	var gear_marker := IdentityRules.pattern_gear_marker(str(merc.kit.pattern_id) if merc.kit != null else "line")
	var group := _style_group(parent, "Gear_%s" % gear_marker)
	match gear_marker:
		"ammo_bandolier":
			_add_style_box(group, Vector3(0.055, 0.46, 0.03), Vector3(0.0, 0.25, 0.165), Color(0.29, 0.19, 0.10, 1.0), Vector3(0.0, 0.0, -32.0))
			_add_style_box(group, Vector3(0.035, 0.06, 0.022), Vector3(-0.105, 0.36, 0.185), Color(0.78, 0.60, 0.22, 1.0), Vector3(0.0, 0.0, -32.0))
			_add_style_box(group, Vector3(0.035, 0.06, 0.022), Vector3(-0.015, 0.26, 0.19), Color(0.78, 0.60, 0.22, 1.0), Vector3(0.0, 0.0, -32.0))
			_add_style_box(group, Vector3(0.035, 0.06, 0.022), Vector3(0.075, 0.16, 0.185), Color(0.78, 0.60, 0.22, 1.0), Vector3(0.0, 0.0, -32.0))
		"armor_plate":
			_add_style_box(group, Vector3(0.30, 0.25, 0.05), Vector3(0.0, 0.27, 0.15), Color(0.30, 0.32, 0.34, 1.0))
			_add_style_box(group, Vector3(0.24, 0.03, 0.02), Vector3(0.0, 0.37, 0.18), Color(0.42, 0.44, 0.46, 1.0))
			_add_style_box(group, Vector3(0.05, 0.05, 0.02), Vector3(-0.11, 0.28, 0.185), Color(0.72, 0.62, 0.30, 1.0))
			_add_style_box(group, Vector3(0.05, 0.05, 0.02), Vector3(0.11, 0.28, 0.185), Color(0.72, 0.62, 0.30, 1.0))
		"binoculars":
			_add_style_box(group, Vector3(0.065, 0.09, 0.06), Vector3(-0.05, 0.30, 0.17), Color(0.18, 0.20, 0.22, 1.0))
			_add_style_box(group, Vector3(0.065, 0.09, 0.06), Vector3(0.05, 0.30, 0.17), Color(0.18, 0.20, 0.22, 1.0))
			_add_style_box(group, Vector3(0.05, 0.025, 0.02), Vector3(0.0, 0.31, 0.20), Color(0.26, 0.28, 0.30, 1.0))
			_add_style_box(group, Vector3(0.04, 0.05, 0.012), Vector3(-0.05, 0.30, 0.205), Color(0.25, 0.45, 0.55, 1.0))
			_add_style_box(group, Vector3(0.04, 0.05, 0.012), Vector3(0.05, 0.30, 0.205), Color(0.25, 0.45, 0.55, 1.0))
			_add_style_box(group, Vector3(0.24, 0.02, 0.02), Vector3(0.0, 0.40, 0.145), Color(0.29, 0.19, 0.10, 1.0))
		"camo_veil":
			_add_style_box(group, Vector3(0.13, 0.03, 0.27), Vector3(-0.18, 0.44, 0.02), Color(0.22, 0.29, 0.15, 1.0))
			_add_style_box(group, Vector3(0.13, 0.03, 0.27), Vector3(0.18, 0.44, 0.02), Color(0.20, 0.27, 0.14, 1.0))
			_add_style_box(group, Vector3(0.25, 0.03, 0.20), Vector3(0.0, 0.73, -0.08), Color(0.18, 0.24, 0.13, 1.0))
			_add_style_box(group, Vector3(0.05, 0.02, 0.38), Vector3(-0.10, 0.77, 0.0), Color(0.28, 0.34, 0.18, 1.0), Vector3(0.0, 0.0, 12.0))
			_add_style_box(group, Vector3(0.05, 0.02, 0.34), Vector3(0.12, 0.765, 0.02), Color(0.24, 0.30, 0.16, 1.0), Vector3(0.0, 0.0, -14.0))
		"medic_satchel":
			_add_style_box(group, Vector3(0.22, 0.16, 0.09), Vector3(0.0, 0.12, 0.17), Color(0.48, 0.44, 0.30, 1.0))
			_add_style_box(group, Vector3(0.10, 0.10, 0.015), Vector3(0.0, 0.13, 0.22), Color(0.86, 0.85, 0.79, 1.0))
			_add_style_box(group, Vector3(0.025, 0.075, 0.018), Vector3(0.0, 0.13, 0.23), Color(0.74, 0.14, 0.12, 1.0))
			_add_style_box(group, Vector3(0.075, 0.025, 0.018), Vector3(0.0, 0.13, 0.23), Color(0.74, 0.14, 0.12, 1.0))
		"radio_pack":
			_add_style_box(group, Vector3(0.18, 0.24, 0.09), Vector3(0.0, 0.32, -0.31), Color(0.20, 0.22, 0.18, 1.0))
			_add_style_cylinder(group, 0.012, 0.48, Vector3(0.07, 0.62, -0.31), Color(0.12, 0.13, 0.12, 1.0))
			_add_style_box(group, Vector3(0.035, 0.035, 0.02), Vector3(0.0, 0.36, -0.36), Color(0.30, 0.80, 0.40, 1.0))
		"tool_pack":
			_add_style_box(group, Vector3(0.10, 0.17, 0.15), Vector3(0.24, 0.12, 0.02), Color(0.29, 0.19, 0.10, 1.0))
			_add_style_box(group, Vector3(0.03, 0.22, 0.03), Vector3(0.24, 0.26, 0.02), Color(0.55, 0.57, 0.58, 1.0))
			_add_style_box(group, Vector3(0.08, 0.10, 0.12), Vector3(-0.235, 0.12, 0.02), Color(0.32, 0.27, 0.18, 1.0))
		"demo_charges":
			for offset in [-0.10, 0.0, 0.10]:
				_add_style_box(group, Vector3(0.07, 0.13, 0.055), Vector3(float(offset), 0.10, 0.17), Color(0.38, 0.16, 0.12, 1.0))
			_add_style_box(group, Vector3(0.22, 0.025, 0.02), Vector3(0.0, 0.17, 0.20), Color(0.78, 0.60, 0.22, 1.0))
		_:
			_add_style_box(group, Vector3(0.06, 0.06, 0.02), Vector3(0.0, 0.28, 0.17), Color(0.60, 0.60, 0.56, 1.0))


func _add_class_style_attachments(parent: Node3D, merc: MercenaryData) -> void:
	var side := EraContext.default_side(GameState.active_era_id())
	if GameState.active_contract != null:
		side = str(GameState.active_contract.player_side)
	var accent := IdentityRules.side_accent(side)
	var pattern_id := str(merc.kit.pattern_id) if merc != null and merc.kit != null else "line"
	var group := _style_group(parent, "Pattern_%s" % pattern_id)
	match pattern_id:
		"line", "heavy", "shield_anchor":
			_add_style_box(group, Vector3(0.17, 0.11, 0.25), Vector3(-0.24, 0.41, 0.0), IdentityRules.uniform_dark_color(IdentityRules.side_palette(side)))
			_add_style_box(group, Vector3(0.10, 0.025, 0.15), Vector3(-0.25, 0.47, 0.02), accent)
		"marksman", "skirmisher":
			_add_style_box(group, Vector3(0.16, 0.045, 0.22), Vector3(0.03, 0.44, -0.14), Color(0.24, 0.28, 0.18, 1.0), Vector3(18.0, 0.0, 0.0))
			_add_style_box(group, Vector3(0.10, 0.06, 0.14), Vector3(0.285, 0.22, 0.0), accent)
		"medic", "signaller":
			_add_style_box(group, Vector3(0.135, 0.065, 0.135), Vector3(-0.245, 0.22, 0.0), Color(0.86, 0.85, 0.79, 1.0))
			_add_style_box(group, Vector3(0.075, 0.022, 0.015), Vector3(-0.245, 0.22, 0.085), Color(0.74, 0.14, 0.12, 1.0))
			_add_style_box(group, Vector3(0.022, 0.075, 0.015), Vector3(-0.245, 0.22, 0.085), Color(0.74, 0.14, 0.12, 1.0))
		"sapper", "duelist", "reach":
			_add_style_box(group, Vector3(0.12, 0.055, 0.16), Vector3(0.02, 0.42, 0.12), accent)
			_add_style_cylinder(group, 0.02, 0.30, Vector3(-0.22, 0.20, -0.12), Color(0.24, 0.24, 0.24, 1.0), Vector3(0.0, 0.0, 12.0))
		_:
			_add_style_box(group, Vector3(0.08, 0.05, 0.12), Vector3(0.02, 0.42, 0.12), accent)


func _build_ambient_actor_visual(parent: Node3D, style: String, gun_id: String) -> Dictionary:
	var model_name := "soldier_ally" if style == "ally" else ("soldier_officer" if style == "officer" else "soldier_enemy")
	var soldier_mesh := _prepared_model_mesh(model_name)
	if soldier_mesh == null:
		return {}
	var root := Node3D.new()
	root.name = "ModelRoot"
	parent.add_child(root)
	var body := MeshInstance3D.new()
	body.name = "AmbientSoldier"
	body.mesh = soldier_mesh
	body.position = Vector3(0.0, -0.95, 0.0)
	body.scale = Vector3(0.95, 0.95, 0.95)
	body.visibility_range_end = 220.0
	root.add_child(body)
	var gun := Node3D.new()
	gun.name = "Gun"
	gun.position = Vector3(0.24, 0.25, -0.35)
	root.add_child(gun)
	var gun_mesh := _prepared_model_mesh(_weapon_gun_model_name(gun_id))
	if gun_mesh != null:
		var gun_inst := MeshInstance3D.new()
		gun_inst.mesh = gun_mesh
		gun_inst.visibility_range_end = 180.0
		gun.add_child(gun_inst)
	var muzzle := MeshInstance3D.new()
	var muzzle_box := BoxMesh.new()
	muzzle_box.size = Vector3(0.07, 0.07, 0.10)
	muzzle.mesh = muzzle_box
	var mmat := StandardMaterial3D.new()
	mmat.albedo_color = Color(1.0, 0.8, 0.3, 1.0)
	mmat.emission_enabled = true
	mmat.emission = Color(1.0, 0.7, 0.2, 1.0)
	mmat.emission_energy_multiplier = 2.0
	mmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	muzzle.material_override = mmat
	muzzle.position = Vector3(0.0, 0.04, _weapon_muzzle_z(gun_id))
	muzzle.visible = false
	gun.add_child(muzzle)
	return {
		"use_models": true,
		"root": root,
		"mesh": body,
		"legs": [],
		"leg_l": null,
		"leg_r": null,
		"arm_l": null,
		"arm_r": null,
		"arms": [],
		"gun": gun,
		"gun_mesh": gun_mesh,
		"muzzle": muzzle,
		"torso": body,
		"flash_parts": [body],
	}


func _build_character_visual(parent: Node3D, style: String, gun_id: String, with_muzzle: bool, scale_v: Vector3 = Vector3.ONE, offset_y: float = 0.0, merc: MercenaryData = null, enemy_id: String = "", prefer_rigged: bool = true) -> Dictionary:
	if prefer_rigged:
		var rigged := _build_rigged_character_visual(parent, style, gun_id, with_muzzle, scale_v, offset_y, merc, enemy_id)
		if not rigged.is_empty():
			return rigged
	# Modular imported soldier parts with limb pivots ready for animation.
	var torso_name := "ally_torso" if style == "ally" else ("officer_torso" if style == "officer" else "enemy_torso")
	var leg_name := "ally_leg" if style == "ally" else "enemy_leg"
	var arm_sleeve := "ally" if style == "ally" else "enemy"
	var torso_mesh := _prepared_model_mesh(torso_name)
	var leg_mesh := _prepared_model_mesh(leg_name)
	var arm_l_mesh := _prepared_model_mesh(arm_sleeve + "_arm_l")
	var arm_r_mesh := _prepared_model_mesh(arm_sleeve + "_arm_r")
	if torso_mesh == null or leg_mesh == null or arm_l_mesh == null or arm_r_mesh == null:
		return {"use_models": false}

	var root := Node3D.new()
	root.name = "ModelRoot"
	root.scale = scale_v
	root.position = Vector3(0.0, offset_y, 0.0)
	parent.add_child(root)

	var torso := MeshInstance3D.new()
	torso.mesh = torso_mesh
	root.add_child(torso)

	var legs: Array[MeshInstance3D] = []
	for sx in [-0.125, 0.125]:
		var leg := MeshInstance3D.new()
		leg.mesh = leg_mesh
		leg.position = Vector3(sx, 0.0, 0.0)
		root.add_child(leg)
		legs.append(leg)

	var arm_l := MeshInstance3D.new()
	arm_l.mesh = arm_l_mesh
	arm_l.position = Vector3(-0.245, 0.37, 0.0)
	root.add_child(arm_l)
	var arm_r := MeshInstance3D.new()
	arm_r.mesh = arm_r_mesh
	arm_r.position = Vector3(0.245, 0.37, 0.0)
	root.add_child(arm_r)

	var gun := Node3D.new()
	gun.name = "Gun"
	gun.position = Vector3(0.10, 0.24, 0.17)
	gun.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	root.add_child(gun)
	var gun_mesh := _prepared_model_mesh(_weapon_gun_model_name(gun_id))
	if gun_mesh != null:
		var gun_inst := MeshInstance3D.new()
		gun_inst.mesh = gun_mesh
		gun.add_child(gun_inst)
	else:
		var box := BoxMesh.new()
		box.size = Vector3(0.08, 0.08, 0.55)
		var gun_inst := MeshInstance3D.new()
		gun_inst.mesh = box
		var gmat := StandardMaterial3D.new()
		gmat.albedo_color = Color(0.13, 0.13, 0.13, 1.0)
		gun_inst.material_override = gmat
		gun.add_child(gun_inst)

	var muzzle := MeshInstance3D.new()
	var muzzle_box := BoxMesh.new()
	muzzle_box.size = Vector3(0.07, 0.07, 0.10)
	muzzle.mesh = muzzle_box
	var mmat := StandardMaterial3D.new()
	mmat.albedo_color = Color(1.0, 0.8, 0.3, 1.0)
	mmat.emission_enabled = true
	mmat.emission = Color(1.0, 0.7, 0.2, 1.0)
	mmat.emission_energy_multiplier = 2.0
	mmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	muzzle.material_override = mmat
	muzzle.position = Vector3(0.0, 0.04, _weapon_muzzle_z(gun_id))
	muzzle.visible = false
	gun.add_child(muzzle)

	if style == "ally" and merc != null:
		_apply_mercenary_model_style(root, [torso, legs[0], legs[1], arm_l, arm_r], merc)

	return {
		"use_models": true,
		"root": root,
		"mesh": torso,
		"legs": legs,
		"leg_l": legs[0],
		"leg_r": legs[1],
		"arm_l": arm_l,
		"arm_r": arm_r,
		"arms": [arm_l, arm_r],
		"gun": gun,
		"gun_mesh": gun_mesh,
		"muzzle": muzzle,
		"torso": torso,
		"flash_parts": [torso, legs[0], legs[1], arm_l, arm_r],
	}


func _build_rigged_character_visual(parent: Node3D, style: String, gun_id: String, with_muzzle: bool, scale_v: Vector3, _offset_y: float, merc: MercenaryData, enemy_id: String) -> Dictionary:
	var asset_id := ""
	var tint := Color(1.0, 1.0, 1.0, 1.0)
	var target_height := CharacterAssetLibrary.DEFAULT_HEIGHT_M
	var feet_y := -0.80
	if style == "ally":
		asset_id = CharacterAssetLibrary.mercenary_asset_for(merc)
		if merc != null:
			tint = CharacterAssetLibrary.identity_tint(merc)
		target_height = CharacterAssetLibrary.DEFAULT_HEIGHT_M * maxf(scale_v.x, 0.1)
	else:
		asset_id = CharacterAssetLibrary.enemy_asset_for(style, enemy_id)
		tint = CharacterAssetLibrary.enemy_tint(style, enemy_id)
		target_height = CharacterAssetLibrary.DEFAULT_HEIGHT_M * maxf(scale_v.x, 0.1)
		feet_y = -0.70
	var actor := CharacterActor.new()
	actor.name = "CharacterRig"
	if not actor.setup(asset_id, target_height, CharacterActor.WALK_CLIP):
		actor.free()
		return {}
	var root := Node3D.new()
	root.name = "ModelRoot"
	parent.add_child(root)
	root.add_child(actor)
	root.set_meta("rigged_character", true)
	root.set_meta("character_actor", actor)
	root.set_meta("character_asset_id", asset_id)
	actor.position = Vector3(0.0, feet_y, 0.0)
	actor.set_tint(tint, _weather_wetness())
	actor.advance_showcase(0.0, CharacterActor.WALK_CLIP)
	var foregrip := _rigged_foregrip_offset(gun_id)
	var gun := Node3D.new()
	gun.name = "Gun"
	gun.position = Vector3(-0.16, 0.42, 0.15)
	gun.rotation_degrees = Vector3(-13.0, 180.0, 0.0)
	gun.set_meta("foregrip_offset", foregrip)
	root.add_child(gun)
	var gun_mesh := _prepared_model_mesh(_weapon_gun_model_name(gun_id))
	if gun_mesh != null:
		var gun_inst := MeshInstance3D.new()
		gun_inst.name = "GunMesh"
		gun_inst.mesh = gun_mesh
		gun.add_child(gun_inst)
	else:
		var box := BoxMesh.new()
		box.size = Vector3(0.08, 0.08, 0.55)
		var fallback := MeshInstance3D.new()
		fallback.name = "GunFallback"
		fallback.mesh = box
		var gmat := StandardMaterial3D.new()
		gmat.albedo_color = Color(0.13, 0.13, 0.13, 1.0)
		fallback.material_override = gmat
		gun.add_child(fallback)
	var muzzle := MeshInstance3D.new()
	muzzle.name = "Muzzle"
	var muzzle_box := BoxMesh.new()
	muzzle_box.size = Vector3(0.07, 0.07, 0.10)
	muzzle.mesh = muzzle_box
	var mmat := StandardMaterial3D.new()
	mmat.albedo_color = Color(1.0, 0.8, 0.3, 1.0)
	mmat.emission_enabled = true
	mmat.emission = Color(1.0, 0.7, 0.2, 1.0)
	mmat.emission_energy_multiplier = 2.0
	mmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	muzzle.material_override = mmat
	muzzle.position = Vector3(0.0, 0.04, _weapon_muzzle_z(gun_id))
	muzzle.visible = false
	gun.add_child(muzzle)
	var right_grip := gun.position + gun.transform.basis * Vector3(0.0, -0.02, 0.01)
	var left_grip := gun.position + gun.transform.basis * Vector3(0.0, -0.015, -foregrip)
	actor.apply_weapon_hold(root, right_grip, left_grip)
	var actor_mesh := actor.mesh_instance
	return {
		"use_models": true,
		"rigged": true,
		"root": root,
		"mesh": actor_mesh,
		"legs": [],
		"leg_l": null,
		"leg_r": null,
		"arm_l": null,
		"arm_r": null,
		"arms": [],
		"gun": gun,
		"gun_mesh": gun_mesh,
		"muzzle": muzzle,
		"torso": actor_mesh,
		"flash_parts": [actor_mesh],
		"actor": actor,
		"asset_id": asset_id,
	}


func _setup_weapon() -> void:
	GameState.ensure_starter_roster()
	var merc: MercenaryData = GameState.get_active_merc()
	var weapon_era := GameState.active_era_id()
	var weapon_side := EraContext.default_side(weapon_era)
	if GameState.active_contract != null:
		weapon_era = str(GameState.active_contract.era)
		weapon_side = str(GameState.active_contract.player_side)
	var weapon_dict := _weapon_dict_for_merc(merc, weapon_side, weapon_era)
	_weapon_id = str(weapon_dict.get("id", "rifle_m24"))
	_weapon_name = str(weapon_dict.get("name", "Weapon"))
	_weapon_params = CombatBallistics.weapon_params(weapon_dict)
	_fire_rate = float(weapon_dict.get("fire_rate", 0.25))
	_magazine_size = int(weapon_dict.get("magazine_size", 8))
	_reload_time = float(weapon_dict.get("reload_time", 1.5))
	_reserve_ammo = maxi(0, int(_weapon_params.get("reserve_ammo", _magazine_size * CombatBallistics.DEFAULT_RESERVE_MAGAZINES)))
	_reserve_ammo_max = _reserve_ammo
	_reserve_initialised = true
	_sync_fire_modes(weapon_dict)
	_fire_mode_index = 0
	_fire_mode = _weapon_fire_modes[0] if not _weapon_fire_modes.is_empty() else CombatBallistics.FIRE_MODE_SINGLE
	_burst_remaining = 0
	_ammo_in_mag = _magazine_size
	_fire_cooldown = 0.0
	_reload_remaining = 0.0
	_trigger_held = false
	_recoil_pitch = 0.0
	_recoil_yaw = 0.0
	_recoil_shot_index = 0
	_recoil_reset_timer = 0.0
	_spread_bloom = 0.0
	_sprint_fire_delay = 0.0
	_queued_shot = false


func _sync_fire_modes(weapon_dict: Dictionary) -> void:
	_weapon_fire_modes = CombatBallistics.weapon_fire_modes(weapon_dict)
	_weapon_modes_id = _weapon_id
	_weapon_automatic = _weapon_fire_modes.has(CombatBallistics.FIRE_MODE_AUTO)
	if _weapon_fire_modes.is_empty():
		_weapon_fire_modes.append(CombatBallistics.FIRE_MODE_SINGLE)
	if _fire_mode == "" or not _weapon_fire_modes.has(_fire_mode):
		_fire_mode = _weapon_fire_modes[0]
		_fire_mode_index = 0
	else:
		_fire_mode_index = maxi(0, _weapon_fire_modes.find(_fire_mode))
	_burst_rounds = maxi(1, int(CombatBallistics.weapon_params(weapon_dict).get("burst_rounds", CombatBallistics.DEFAULT_BURST_ROUNDS)))


func _available_fire_modes() -> Array[String]:
	_runtime_weapon_params()
	return _weapon_fire_modes


func _current_fire_mode() -> String:
	var modes := _available_fire_modes()
	if modes.is_empty():
		return CombatBallistics.FIRE_MODE_SINGLE
	if not modes.has(_fire_mode):
		_fire_mode = modes[0]
		_fire_mode_index = 0
	return _fire_mode


func _cycle_fire_mode() -> void:
	var modes := _available_fire_modes()
	if modes.is_empty():
		return
	if not modes.has(_fire_mode):
		_fire_mode_index = 0
		_fire_mode = modes[0]
	elif modes.size() > 1:
		_fire_mode_index = (maxi(0, modes.find(_fire_mode)) + 1) % modes.size()
		_fire_mode = modes[_fire_mode_index]
	_burst_remaining = 0
	_notify_feedback("Fire mode: %s" % MissionHudScript.fire_mode_text(_fire_mode), MissionHudScript.COLOR_MUTED)


func _runtime_weapon_params() -> Dictionary:
	var weapon_key := _weapon_id if _weapon_id != "" else "rifle_m24"
	if not _weapon_params.is_empty() and str(_weapon_params.get("id", "")) == weapon_key:
		if _weapon_modes_id != weapon_key or _weapon_fire_modes.is_empty():
			var cached_dict := _content.get_weapon(weapon_key)
			if cached_dict.is_empty():
				cached_dict = _weapon_dict_for_merc(GameState.get_active_merc())
			_sync_fire_modes(cached_dict)
		return _weapon_params
	var weapon_dict := _content.get_weapon(_weapon_id)
	if weapon_dict.is_empty():
		weapon_dict = _weapon_dict_for_merc(GameState.get_active_merc())
	_weapon_params = CombatBallistics.weapon_params(weapon_dict)
	_sync_fire_modes(weapon_dict)
	return _weapon_params


func _current_aim_blend() -> float:
	return clampf(_aim_blend, 0.0, 1.0)


func _player_is_moving() -> bool:
	if _player == null:
		return false
	var v := _player.velocity
	v.y = 0.0
	return v.length() > 0.5 and _player.is_on_floor()


func _player_is_crouched() -> bool:
	if _player == null:
		return false
	if _crouch_blend >= 0.5:
		return true
	if _player.has_method("is_crouched"):
		return bool(_player.call("is_crouched"))
	if _player.has_meta("crouched"):
		return bool(_player.get_meta("crouched"))
	return false


func _current_spread_degrees() -> float:
	var params := _runtime_weapon_params()
	return CombatBallistics.spread_degrees(
		float(params.get("spread_hip", 1.0)),
		float(params.get("spread_ads", 0.2)),
		float(params.get("spread_move", 0.8)),
		_current_aim_blend(),
		_player_is_moving(),
		_player_is_crouched(),
		_spread_bloom
	)


func _current_spread_ratio() -> float:
	var params := _runtime_weapon_params()
	var ceiling := maxf(1.0, float(params.get("spread_max", 3.0)) + float(params.get("spread_hip", 1.0)))
	return clampf(_current_spread_degrees() / ceiling, 0.0, 1.0)


func _register_recoil_shot(aim_blend: float, moving: bool = false, crouched: bool = false, kick_override: float = -1.0) -> Vector2:
	var params := _runtime_weapon_params()
	var kick := kick_override
	if kick < 0.0:
		kick = float(_weapon_pose.get("kick", 0.10))
	var roll := _rng.randf_range(-1.0, 1.0)
	var impulse := CombatBallistics.recoil_impulse(
		float(params.get("recoil_vertical", 1.5)),
		float(params.get("recoil_horizontal", 0.5)),
		float(params.get("recoil_growth", 0.08)),
		_recoil_shot_index,
		clampf(aim_blend, 0.0, 1.0),
		roll,
		float(params.get("recoil_horizontal_bias", 0.0))
	)
	var pitch_kick := float(impulse.get("vertical", 0.0))
	var yaw_kick := float(impulse.get("horizontal", 0.0))
	if crouched:
		pitch_kick *= 0.85
		yaw_kick *= 0.85
	_recoil_pitch = clampf(_recoil_pitch + pitch_kick, -10.0, 10.0)
	_recoil_yaw = clampf(_recoil_yaw + yaw_kick, -8.0, 8.0)
	_recoil_shot_index += 1
	_recoil_reset_timer = 0.42
	var bloom_gain := float(params.get("spread_bloom", 0.4))
	bloom_gain *= 1.0 - clampf(aim_blend, 0.0, 1.0) * 0.30
	if crouched:
		bloom_gain *= 0.85
	_spread_bloom = minf(_spread_bloom + bloom_gain, maxf(0.0, float(params.get("spread_max", 3.0))))
	_weapon_recoil = clampf(maxf(_weapon_recoil, kick) + kick * 0.35, 0.0, 0.5)
	if _recoil_pivot != null:
		_recoil_pivot.rotation = Vector3(deg_to_rad(_recoil_pitch), -deg_to_rad(_recoil_yaw), 0.0)
	return Vector2(pitch_kick, yaw_kick)


func _tick_fire_control(delta: float) -> void:
	_sprint_fire_delay = maxf(0.0, _sprint_fire_delay - delta)
	if _sprint_fire_delay <= 0.0 and _queued_shot:
		_queued_shot = false
		if not _is_local_player_dead() and not _pause_active and not _briefing_active:
			_shoot()
	_update_burst_fire()


func _update_burst_fire() -> void:
	if _burst_remaining <= 0:
		return
	if _pause_active or _briefing_active or _is_local_player_dead() or _reload_remaining > 0.0:
		_burst_remaining = 0
		return
	if _fire_cooldown > 0.0 or _sprinting or _sprint_fire_delay > 0.0:
		return
	if _ammo_in_mag <= 0:
		_burst_remaining = 0
		if _reserve_initialised and _reserve_ammo <= 0:
			_notify_feedback("Out of ammo - no reserve.", MissionHudScript.COLOR_AMBER)
		else:
			_notify_feedback("Empty - press R to reload.", MissionHudScript.COLOR_AMBER)
		return
	_burst_remaining -= 1
	_fire_round()


func _update_auto_fire() -> void:
	if not _trigger_held:
		return
	if _pause_active or _briefing_active or _is_local_player_dead():
		return
	if _sprint_fire_delay > 0.0 or _sprinting:
		return
	if _reload_remaining > 0.0 or _fire_cooldown > 0.0 or _ammo_in_mag <= 0:
		return
	if _current_fire_mode() != CombatBallistics.FIRE_MODE_AUTO:
		return
	_shoot()


func _start_reload() -> void:
	if _reload_remaining > 0.0:
		return
	if _ammo_in_mag >= _magazine_size:
		_play_audio("empty_click", -4.0)
		_notify_feedback("Magazine full.", MissionHudScript.COLOR_MUTED)
		return
	if _reserve_initialised and _reserve_ammo <= 0:
		_notify_feedback("No reserve ammo.", MissionHudScript.COLOR_AMBER)
		return
	_queued_shot = false
	_burst_remaining = 0
	_reload_remaining = maxf(0.1, _reload_time)
	_play_audio(AudioRules.reload_sound(_weapon_id))
	if _is_net_mode() and not multiplayer.is_server():
		rpc_id(1, "_request_reload_rpc")
	_notify_feedback("Reloading...", MissionHudScript.COLOR_MUTED)


func _finish_reload() -> void:
	if _reserve_initialised:
		var reloaded := CombatBallistics.reload_result(_ammo_in_mag, _magazine_size, _reserve_ammo)
		_ammo_in_mag = int(reloaded.get("ammo_in_mag", _magazine_size))
		_reserve_ammo = int(reloaded.get("reserve_ammo", _reserve_ammo))
	else:
		_ammo_in_mag = _magazine_size


func _shoot() -> void:
	if _camera == null:
		return
	if _sprinting or _sprint_fire_delay > 0.0:
		_sprinting = false
		_sprint_fire_delay = SPRINT_FIRE_DELAY
		_queued_shot = true
		return
	if _reload_remaining > 0.0:
		_notify_feedback("Reloading...", MissionHudScript.COLOR_MUTED)
		return
	if _fire_cooldown > 0.0:
		return
	if _ammo_in_mag <= 0:
		_play_audio("empty_click")
		if _reserve_initialised and _reserve_ammo <= 0:
			_notify_feedback("Out of ammo - no reserve.", MissionHudScript.COLOR_AMBER)
		else:
			_notify_feedback("Empty - press R to reload.", MissionHudScript.COLOR_AMBER)
		return
	var mode := _current_fire_mode()
	if mode == CombatBallistics.FIRE_MODE_BURST and _burst_remaining > 0:
		return
	if mode == CombatBallistics.FIRE_MODE_BURST:
		_burst_remaining = maxi(0, _burst_rounds - 1)
	_fire_round()


func _fire_round() -> void:
	if _camera == null:
		return
	var params := _runtime_weapon_params()
	_fire_cooldown = maxf(0.05, _fire_rate)
	_ammo_in_mag -= 1
	_play_audio(AudioRules.weapon_sound(_weapon_id))
	_combat_audio_timer = 5.0
	_audio_state_timer = 0.25
	if _ammo_in_mag <= 0 and _burst_remaining > 0:
		_burst_remaining = 0
	if _ammo_in_mag <= maxi(1, int(_magazine_size / 4.0)) and _ammo_in_mag > 0 and not _low_ammo_warned:
		_low_ammo_warned = true
		_radio_message("Ammo low. Reload when able.", MissionHudScript.COLOR_AMBER)
	_muzzle_flash_timer = 0.055
	var kick := float(_weapon_pose.get("kick", 0.10))
	if _muzzle_flash != null:
		_muzzle_flash.visible = true
		_muzzle_flash.rotation.z = _rng.randf() * TAU
		var flash_scale := _rng.randf_range(0.85, 1.3)
		_muzzle_flash.scale = Vector3(flash_scale, flash_scale, _rng.randf_range(0.9, 1.35))
	if _muzzle_smoke != null:
		_muzzle_smoke.emitting = true
		_muzzle_smoke.restart()
	if _muzzle_light != null:
		_muzzle_light.light_energy = 1.7
	_spawn_casing()
	var aim_blend := _current_aim_blend()
	var moving := _player_is_moving()
	var crouched := _player_is_crouched()
	var spread := CombatBallistics.spread_degrees(
		float(params.get("spread_hip", 1.0)),
		float(params.get("spread_ads", 0.2)),
		float(params.get("spread_move", 0.8)),
		aim_blend,
		moving,
		crouched,
		_spread_bloom
	)
	var pellet_count := maxi(1, int(params.get("pellet_count", 1)))
	var rolls: Array = []
	for i in range(pellet_count):
		rolls.append(Vector2(_rng.randf(), _rng.randf()))
	var from := _node_world_pos(_camera)
	var forward := -_node_world_basis(_camera).z
	_register_recoil_shot(aim_blend, moving, crouched, kick)
	_dispatch_local_shot(_weapon_id, from, forward, spread, rolls)


func _local_authority() -> bool:
	return not _is_net_mode() or multiplayer.is_server()


func _is_finite_number(value: float) -> bool:
	return not is_nan(value) and not is_inf(value)


func _is_finite_vec3(value: Vector3) -> bool:
	return _is_finite_number(value.x) and _is_finite_number(value.y) and _is_finite_number(value.z)


func _projectile_material(is_local_shot: bool) -> StandardMaterial3D:
	var key := "local" if is_local_shot else "remote"
	if _projectile_materials.has(key):
		return _projectile_materials[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = false
	if is_local_shot:
		mat.albedo_color = Color(0.95, 0.85, 0.55, 0.82)
	else:
		mat.albedo_color = Color(0.68, 0.84, 0.96, 0.84)
	_projectile_materials[key] = mat
	return mat


func _projectile_visual_acquire(owner_peer: int) -> MeshInstance3D:
	var visual: MeshInstance3D = null
	while visual == null and not _projectile_visual_pool.is_empty():
		var pooled: MeshInstance3D = _projectile_visual_pool.pop_back()
		if is_instance_valid(pooled):
			visual = pooled
	if visual == null:
		visual = MeshInstance3D.new()
		visual.name = "Projectile"
		if _projectile_mesh == null:
			_projectile_mesh = BoxMesh.new()
			_projectile_mesh.size = Vector3(1.0, 1.0, 1.0)
		visual.mesh = _projectile_mesh
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(visual)
	visual.visible = true
	visual.material_override = _projectile_material(owner_peer == _local_peer_id())
	return visual


func _projectile_visual_release(proj: Dictionary) -> void:
	var visual := proj.get("visual") as MeshInstance3D
	proj["visual"] = null
	if visual == null or not is_instance_valid(visual):
		return
	visual.visible = false
	_projectile_visual_pool.append(visual)


func _update_projectile_visual(proj: Dictionary) -> void:
	var visual := proj.get("visual") as MeshInstance3D
	if visual == null or not is_instance_valid(visual):
		return
	var vel: Vector3 = proj.get("velocity", Vector3(0.0, 0.0, -1.0))
	var pos: Vector3 = proj.get("pos", Vector3.ZERO)
	var dir := vel.normalized() if vel.length() > 0.01 else Vector3(0.0, 0.0, -1.0)
	var up := Vector3.UP
	if absf(dir.y) > 0.98:
		up = Vector3.RIGHT
	var streak_len := clampf(vel.length() * 0.014, 0.5, 6.5)
	var basis := Basis.looking_at(dir, up)
	visual.transform = Transform3D(basis * Basis.from_scale(Vector3(0.042, 0.042, streak_len)), pos)


func _new_projectile(
	shot_id: int,
	pellet_index: int,
	owner_peer: int,
	weapon_id: String,
	params: Dictionary,
	origin: Vector3,
	direction: Vector3,
	authoritative: bool,
	base_damage: int
) -> Dictionary:
	var speed := float(params.get("bullet_speed", CombatBallistics.DEFAULT_BULLET_SPEED))
	var velocity := CombatBallistics.initial_projectile_velocity(direction, speed)
	var proj := {
		"shot_id": shot_id,
		"pellet_index": pellet_index,
		"owner_peer": owner_peer,
		"weapon_id": weapon_id,
		"params": params,
		"authoritative": authoritative,
		"base_damage": base_damage,
		"origin": origin,
		"prev_pos": origin,
		"pos": origin,
		"velocity": velocity,
		"gravity": float(params.get("bullet_gravity", CombatBallistics.DEFAULT_BULLET_GRAVITY)),
		"drag": float(params.get("bullet_drag", CombatBallistics.DEFAULT_BULLET_DRAG)),
		"age": 0.0,
		"travelled": 0.0,
		"lifetime": float(params.get("projectile_lifetime", CombatBallistics.DEFAULT_PROJECTILE_LIFETIME)),
		"max_range": float(params.get("projectile_range", CombatBallistics.DEFAULT_PROJECTILE_RANGE)),
		"visual": null,
	}
	proj["visual"] = _projectile_visual_acquire(owner_peer)
	_update_projectile_visual(proj)
	return proj


func _remove_projectile_at(index: int) -> void:
	if index < 0 or index >= _projectiles.size():
		return
	var proj: Dictionary = _projectiles[index]
	_projectile_visual_release(proj)
	_projectiles.remove_at(index)


func _push_projectile(proj: Dictionary) -> void:
	while _projectiles.size() >= MAX_ACTIVE_PROJECTILES:
		_remove_projectile_at(0)
	_projectiles.append(proj)


func _host_spawn_shot(
	shooter_peer: int,
	weapon_dict: Dictionary,
	origin: Vector3,
	forward: Vector3,
	spread: float,
	rolls: Array,
	shot_id: int
) -> Array:
	var params := CombatBallistics.weapon_params(weapon_dict)
	var weapon := WeaponData.from_config(weapon_dict)
	if shooter_peer != _local_peer_id() and _is_finite_vec3(origin):
		_play_audio_at(AudioRules.weapon_sound(str(weapon_dict.get("id", ""))), origin, -2.0)
	var pellet_count := maxi(1, int(params.get("pellet_count", 1)))
	var base_roll := CombatRules.calculate_base_damage(weapon, _rng)
	var base_damage := base_roll
	if pellet_count > 1:
		base_damage = CombatBallistics.pellet_damage(base_roll, pellet_count)
	var directions: Array = []
	for i in range(pellet_count):
		var roll := Vector2.ZERO
		if i < rolls.size() and typeof(rolls[i]) == TYPE_VECTOR2:
			roll = rolls[i]
		directions.append(CombatBallistics.apply_spread_direction(forward, spread, roll.x, roll.y))
	var weapon_id := str(weapon_dict.get("id", _weapon_id))
	var spawned: Array = []
	for i in range(directions.size()):
		var proj := _new_projectile(shot_id, i, shooter_peer, weapon_id, params, origin, directions[i], true, base_damage)
		_push_projectile(proj)
		spawned.append(proj)
	if _is_net_mode():
		rpc("_net_projectile_spawn", shot_id, shooter_peer, weapon_id, origin, directions)
	return spawned


func _has_client_projectiles(shot_id: int) -> bool:
	for proj in _projectiles:
		if int(proj.get("shot_id", 0)) == shot_id and not bool(proj.get("authoritative", false)):
			return true
	return false


func _spawn_visual_shot(shot_id: int, shooter_peer: int, weapon_id: String, origin: Vector3, directions: Array) -> void:
	if _has_client_projectiles(shot_id):
		return
	if shooter_peer != _local_peer_id() and _is_finite_vec3(origin):
		_play_audio_at(AudioRules.weapon_sound(weapon_id), origin, -2.0)
	var weapon_dict := _content.get_weapon(weapon_id)
	if weapon_dict.is_empty():
		weapon_dict = _weapon_config_for_peer(shooter_peer)
	if weapon_dict.is_empty():
		return
	var params := CombatBallistics.weapon_params(weapon_dict)
	for i in range(directions.size()):
		var dir: Vector3 = directions[i] if typeof(directions[i]) == TYPE_VECTOR3 else Vector3(0.0, 0.0, -1.0)
		var proj := _new_projectile(shot_id, i, shooter_peer, weapon_id, params, origin, dir, false, 0)
		_push_projectile(proj)


func _dispatch_local_shot(weapon_id: String, origin: Vector3, forward: Vector3, spread: float, rolls: Array) -> void:
	_last_player_shot_timer = ENEMY_GUNFIRE_MEMORY
	_last_player_shot_origin = origin
	_alert_mission_enemies_to_gunfire(origin)
	_next_shot_sequence += 1
	var shot_seq := _next_shot_sequence
	var shot_id := shot_seq + _local_peer_id() * 100000
	var weapon_dict := _content.get_weapon(weapon_id)
	if weapon_dict.is_empty():
		weapon_dict = _weapon_config_for_peer(_local_peer_id())
	if _local_authority():
		_host_spawn_shot(_local_peer_id(), weapon_dict, origin, forward, spread, rolls, shot_id)
		return
	rpc_id(1, "_request_fire_rpc", weapon_id, origin, forward, spread, rolls, shot_seq, shot_id, _current_fire_mode())
	var params := CombatBallistics.weapon_params(weapon_dict)
	var pellet_count := maxi(1, int(params.get("pellet_count", 1)))
	var directions: Array = []
	for i in range(pellet_count):
		var roll := Vector2.ZERO
		if i < rolls.size() and typeof(rolls[i]) == TYPE_VECTOR2:
			roll = rolls[i]
		directions.append(CombatBallistics.apply_spread_direction(forward, spread, roll.x, roll.y))
	_spawn_visual_shot(shot_id, _local_peer_id(), weapon_id, origin, directions)


func _find_projectile_index(shot_id: int, pellet_index: int) -> int:
	for i in range(_projectiles.size()):
		var proj: Dictionary = _projectiles[i]
		if int(proj.get("shot_id", 0)) == shot_id and int(proj.get("pellet_index", -1)) == pellet_index:
			return i
	return -1


func _projectile_world_query(from_pos: Vector3, to_pos: Vector3) -> Dictionary:
	if is_inside_tree():
		var space := get_world_3d().direct_space_state
		if space != null:
			var exclude: Array[RID] = []
			for key in _players_by_peer.keys():
				var player_node := _players_by_peer.get(key, null) as CollisionObject3D
				if player_node != null and is_instance_valid(player_node):
					exclude.append(player_node.get_rid())
			if _player != null and is_instance_valid(_player):
				var local_rid := _player.get_rid()
				if not exclude.has(local_rid):
					exclude.append(local_rid)
			for enemy in _enemies:
				var enemy_node := enemy.get("node") as CollisionObject3D
				if enemy_node != null and is_instance_valid(enemy_node):
					exclude.append(enemy_node.get_rid())
			var query := PhysicsRayQueryParameters3D.create(from_pos, to_pos)
			if not exclude.is_empty():
				query.exclude = exclude
			var hit := space.intersect_ray(query)
			if not hit.is_empty():
				var hit_pos: Vector3 = hit.get("position", to_pos)
				var hit_normal: Vector3 = hit.get("normal", Vector3.UP)
				return {
					"hit": true,
					"position": hit_pos,
					"normal": hit_normal,
					"distance": from_pos.distance_to(hit_pos),
					"collider": hit.get("collider"),
				}
	if to_pos.y <= PROJECTILE_FALLBACK_GROUND_Y and from_pos.y >= PROJECTILE_FALLBACK_GROUND_Y:
		var denom := from_pos.y - to_pos.y
		var frac := clampf(from_pos.y / denom, 0.0, 1.0) if denom > 1.0e-9 else 1.0
		return {
			"hit": true,
			"position": from_pos.lerp(to_pos, frac),
			"normal": Vector3.UP,
			"distance": from_pos.distance_to(to_pos) * frac,
		}
	return {"hit": false}


func _advance_visual_projectile(proj: Dictionary, delta: float) -> bool:
	if delta <= 0.0:
		return true
	var step := CombatBallistics.advance_projectile(
		proj.get("pos", Vector3.ZERO),
		proj.get("velocity", Vector3.ZERO),
		delta,
		float(proj.get("gravity", CombatBallistics.DEFAULT_BULLET_GRAVITY)),
		float(proj.get("drag", CombatBallistics.DEFAULT_BULLET_DRAG))
	)
	var next_pos: Vector3 = step.get("position", Vector3.ZERO)
	var next_vel: Vector3 = step.get("velocity", Vector3.ZERO)
	var seg_len := next_pos.distance_to(proj.get("pos", next_pos))
	proj["prev_pos"] = proj.get("pos", next_pos)
	proj["pos"] = next_pos
	proj["velocity"] = next_vel
	proj["age"] = float(proj.get("age", 0.0)) + delta
	proj["travelled"] = float(proj.get("travelled", 0.0)) + seg_len
	_update_projectile_visual(proj)
	return float(proj["age"]) < float(proj.get("lifetime", 1.0)) and float(proj["travelled"]) < float(proj.get("max_range", 1000.0))


func _advance_authoritative_projectile(proj: Dictionary, delta: float, world_hit_override: Dictionary = {}) -> Dictionary:
	if delta <= 0.0:
		return {"ended": false}
	var prev: Vector3 = proj.get("pos", Vector3.ZERO)
	var vel: Vector3 = proj.get("velocity", Vector3.ZERO)
	var gravity := float(proj.get("gravity", CombatBallistics.DEFAULT_BULLET_GRAVITY))
	var drag := float(proj.get("drag", CombatBallistics.DEFAULT_BULLET_DRAG))
	var step := CombatBallistics.advance_projectile(prev, vel, delta, gravity, drag)
	var next_pos: Vector3 = step.get("position", prev)
	var next_vel: Vector3 = step.get("velocity", vel)
	var segment := next_pos - prev
	var seg_len := segment.length()
	if seg_len <= PROJECTILE_EPSILON:
		proj["age"] = float(proj.get("age", 0.0)) + delta
		proj["velocity"] = next_vel
		if float(proj["age"]) >= float(proj.get("lifetime", 1.0)):
			return {"ended": true, "kind": "expire", "point": prev, "normal": Vector3.UP}
		return {"ended": false}
	var dir := segment / seg_len
	var world_hit: Dictionary = world_hit_override if not world_hit_override.is_empty() else _projectile_world_query(prev, next_pos)
	var world_valid := bool(world_hit.get("hit", false))
	var world_dist := seg_len + 1.0
	if world_valid:
		var world_pos: Vector3 = world_hit.get("position", next_pos)
		world_dist = float(world_hit.get("distance", prev.distance_to(world_pos)))
		world_dist = clampf(world_dist, 0.0, seg_len)
	var best_enemy: Dictionary = {}
	var best_dist := seg_len + 1.0
	for enemy in _enemies:
		if not bool(enemy.get("alive", false)):
			continue
		var node := enemy.get("node") as Node3D
		if node == null or not is_instance_valid(node):
			continue
		var node_pos := node.global_position if node.is_inside_tree() else node.position
		var node_yaw := node.global_rotation.y if node.is_inside_tree() else node.rotation.y
		var zone_hit := CombatBallistics.locate_hit_segment(prev, next_pos, node_pos, rad_to_deg(node_yaw), true)
		if zone_hit.is_empty():
			continue
		var hit_dist := float(zone_hit.get("distance", 0.0))
		if hit_dist < 0.0 or hit_dist > seg_len:
			continue
		if hit_dist < best_dist:
			best_dist = hit_dist
			best_enemy = {"enemy": enemy, "hit": zone_hit, "distance": hit_dist}
	if not best_enemy.is_empty() and best_dist <= world_dist + PROJECTILE_EPSILON:
		var enemy_data: Dictionary = best_enemy.get("enemy", {})
		var zone_data: Dictionary = best_enemy.get("hit", {})
		var hit_point: Vector3 = zone_data.get("point", prev + dir * best_dist)
		var hit_normal: Vector3 = zone_data.get("normal", -dir)
		var travel := float(proj.get("travelled", 0.0)) + best_dist
		proj["prev_pos"] = prev
		proj["pos"] = hit_point
		proj["travelled"] = travel
		proj["age"] = float(proj.get("age", 0.0)) + delta
		_update_projectile_visual(proj)
		return {
			"ended": true,
			"kind": "enemy",
			"enemy_index": int(enemy_data.get("index", -1)),
			"zone": str(zone_data.get("zone", "torso")),
			"part": str(zone_data.get("part", "")),
			"point": hit_point,
			"normal": hit_normal,
			"distance": travel,
		}
	if world_valid:
		var wall_point: Vector3 = world_hit.get("position", next_pos)
		var wall_normal: Vector3 = world_hit.get("normal", -dir)
		var wall_travel := float(proj.get("travelled", 0.0)) + world_dist
		proj["prev_pos"] = prev
		proj["pos"] = wall_point
		proj["travelled"] = wall_travel
		proj["age"] = float(proj.get("age", 0.0)) + delta
		return {
			"ended": true,
			"kind": "world",
			"point": wall_point,
			"normal": wall_normal,
			"distance": wall_travel,
		}
	proj["prev_pos"] = prev
	proj["pos"] = next_pos
	proj["velocity"] = next_vel
	proj["age"] = float(proj.get("age", 0.0)) + delta
	proj["travelled"] = float(proj.get("travelled", 0.0)) + seg_len
	_update_projectile_visual(proj)
	if float(proj["age"]) >= float(proj.get("lifetime", 1.0)) or float(proj["travelled"]) >= float(proj.get("max_range", 1000.0)):
		return {"ended": true, "kind": "expire", "point": next_pos, "normal": Vector3.UP}
	return {"ended": false}


func _host_apply_projectile_damage(enemy_index: int, zone: String, distance: float, proj: Dictionary) -> void:
	var enemy := _enemy_by_index(enemy_index)
	if enemy.is_empty() or not bool(enemy.get("alive", false)):
		return
	if not CombatBallistics.is_valid_zone(zone):
		return
	var params: Dictionary = proj.get("params", _runtime_weapon_params())
	var weapon_range := float(params.get("range", SHOOT_RANGE))
	var falloff_start := float(params.get("falloff_start", 30.0))
	var falloff_min := float(params.get("falloff_min", 0.6))
	var base_damage := maxi(1, int(proj.get("base_damage", 1)))
	var damage := CombatBallistics.calculate_hit_damage(
		base_damage,
		zone,
		distance,
		weapon_range,
		falloff_start,
		falloff_min,
		float(enemy.get("armor", 0.0))
	)
	var hp := maxi(0, int(enemy.get("health", 0)) - damage)
	var alive := hp > 0
	if damage <= 0:
		return
	if _is_net_mode():
		rpc("_apply_enemy_damage_zone", enemy_index, hp, alive, damage, zone)
	_apply_enemy_damage_with_zone(enemy_index, hp, alive, damage, zone)


func _finish_projectile(proj: Dictionary, outcome: Dictionary) -> void:
	var kind := str(outcome.get("kind", "expire"))
	var shot_id := int(proj.get("shot_id", 0))
	var pellet_index := int(proj.get("pellet_index", 0))
	var point: Vector3 = outcome.get("point", proj.get("pos", Vector3.ZERO))
	var normal: Vector3 = outcome.get("normal", Vector3.UP)
	if kind == "enemy":
		var enemy_index := int(outcome.get("enemy_index", -1))
		var zone := str(outcome.get("zone", "torso"))
		var distance := float(outcome.get("distance", float(proj.get("travelled", 0.0))))
		_host_apply_projectile_damage(enemy_index, zone, distance, proj)
		_spawn_impact_fx(point, true, normal, zone)
		if _is_net_mode():
			rpc("_net_projectile_end", shot_id, pellet_index, point, normal, true, zone, false)
		return
	if kind == "world":
		_spawn_impact_fx(point, false, normal, "")
		if _is_net_mode():
			rpc("_net_projectile_end", shot_id, pellet_index, point, normal, false, "", true)
		return
	if _is_net_mode():
		rpc("_net_projectile_end", shot_id, pellet_index, point, normal, false, "", false)


func _update_projectiles(delta: float) -> void:
	var dt := maxf(0.0, delta)
	_host_clock += dt
	var i := 0
	while i < _projectiles.size():
		var proj: Dictionary = _projectiles[i]
		if not bool(proj.get("authoritative", false)):
			if not _advance_visual_projectile(proj, dt):
				_remove_projectile_at(i)
				continue
			_projectiles[i] = proj
			i += 1
			continue
		var outcome := _advance_authoritative_projectile(proj, dt)
		_projectiles[i] = proj
		if bool(outcome.get("ended", false)):
			_remove_projectile_at(i)
			_finish_projectile(proj, outcome)
			continue
		i += 1


func _host_validate_fire_request(
	sender: int,
	weapon_id: String,
	origin: Vector3,
	forward: Vector3,
	spread: float,
	rolls: Array,
	shot_seq: int,
	shot_id: int,
	fire_mode: String = ""
) -> Dictionary:
	if _is_net_mode() and not multiplayer.is_server():
		return {"ok": false, "error": "not_host"}
	if sender <= 0:
		return {"ok": false, "error": "invalid_sender"}
	var state := str(_player_state_by_peer.get(sender, "alive"))
	if state == "dead" or state == "downed":
		return {"ok": false, "error": "shooter_dead"}
	var weapon_dict := _weapon_config_for_peer(sender)
	if weapon_dict.is_empty():
		return {"ok": false, "error": "unknown_weapon"}
	var expected_id := str(weapon_dict.get("id", ""))
	if weapon_id == "" or weapon_id != expected_id:
		return {"ok": false, "error": "weapon_mismatch"}
	if fire_mode != "" and not CombatBallistics.weapon_fire_modes(weapon_dict).has(fire_mode):
		return {"ok": false, "error": "bad_fire_mode"}
	var params := CombatBallistics.weapon_params(weapon_dict)
	if not _is_finite_vec3(origin) or not _is_finite_vec3(forward):
		return {"ok": false, "error": "non_finite"}
	if forward.length() < 0.5 or forward.length() > 2.0:
		return {"ok": false, "error": "bad_direction"}
	if not _is_finite_number(spread) or spread < 0.0 or spread > HOST_MAX_SPREAD_DEGREES:
		return {"ok": false, "error": "bad_spread"}
	var pellet_count := maxi(1, int(params.get("pellet_count", 1)))
	if rolls.size() != pellet_count:
		return {"ok": false, "error": "bad_rolls"}
	for raw_roll in rolls:
		if typeof(raw_roll) != TYPE_VECTOR2:
			return {"ok": false, "error": "bad_rolls"}
		var roll: Vector2 = raw_roll
		if not _is_finite_number(roll.x) or not _is_finite_number(roll.y):
			return {"ok": false, "error": "bad_rolls"}
		if roll.x < 0.0 or roll.x > 1.0 or roll.y < 0.0 or roll.y > 1.0:
			return {"ok": false, "error": "bad_rolls"}
	if shot_seq <= 0 or shot_id <= 0:
		return {"ok": false, "error": "bad_shot_id"}
	var last_seq := int(_peer_last_shot_seq.get(sender, 0))
	if shot_seq <= last_seq:
		return {"ok": false, "error": "stale_shot"}
	var used_ids: Dictionary = _peer_shot_ids.get(sender, {})
	if used_ids.has(shot_id):
		return {"ok": false, "error": "duplicate_shot"}
	var shooter_node := _players_by_peer.get(sender, null) as Node3D
	if _is_net_mode() and (shooter_node == null or not is_instance_valid(shooter_node)):
		return {"ok": false, "error": "unknown_shooter"}
	if shooter_node != null and is_instance_valid(shooter_node):
		var shooter_pos := shooter_node.global_position if shooter_node.is_inside_tree() else shooter_node.position
		var anchor := shooter_pos + Vector3(0.0, 1.0, 0.0)
		if origin.distance_to(anchor) > HOST_FIRE_ORIGIN_RADIUS:
			return {"ok": false, "error": "origin_too_far"}
		var flat_forward := Vector3(forward.x, 0.0, forward.z)
		if flat_forward.length() > 0.05:
			var facing := Vector3(-sin(shooter_node.rotation.y), 0.0, -cos(shooter_node.rotation.y))
			if facing.dot(flat_forward.normalized()) < HOST_FACING_MIN_DOT:
				return {"ok": false, "error": "facing_away"}
	if _host_clock < float(_peer_fire_ready_at.get(sender, -1.0)):
		return {"ok": false, "error": "rate_limited"}
	if _host_clock < float(_peer_reload_until.get(sender, -1.0)):
		return {"ok": false, "error": "reloading"}
	var magazine_size := maxi(1, int(weapon_dict.get("magazine_size", 1)))
	_host_ensure_peer_ammo(sender, weapon_dict)
	if int(_peer_ammo_in_mag.get(sender, 0)) <= 0:
		return {"ok": false, "error": "empty_magazine"}
	return {"ok": true, "error": "", "weapon": weapon_dict, "params": params}


func _host_ensure_peer_ammo(sender: int, weapon_dict: Dictionary) -> void:
	if not _peer_ammo_in_mag.has(sender):
		_peer_ammo_in_mag[sender] = maxi(1, int(weapon_dict.get("magazine_size", 1)))
	if not _peer_reserve_ammo.has(sender):
		var params := CombatBallistics.weapon_params(weapon_dict)
		_peer_reserve_ammo[sender] = maxi(0, int(params.get("reserve_ammo", 24)))


func _host_handle_fire_request(
	sender: int,
	weapon_id: String,
	origin: Vector3,
	forward: Vector3,
	spread: float,
	rolls: Array,
	shot_seq: int,
	shot_id: int,
	fire_mode: String = ""
) -> Dictionary:
	var check := _host_validate_fire_request(sender, weapon_id, origin, forward, spread, rolls, shot_seq, shot_id, fire_mode)
	if not bool(check.get("ok", false)):
		return check
	var weapon_dict: Dictionary = check.get("weapon", {})
	if fire_mode != "":
		_peer_fire_mode[sender] = fire_mode
	_peer_last_shot_seq[sender] = shot_seq
	var used_ids: Dictionary = _peer_shot_ids.get(sender, {})
	if used_ids.size() >= HOST_SHOT_ID_MEMORY:
		used_ids.clear()
	used_ids[shot_id] = true
	_peer_shot_ids[sender] = used_ids
	var magazine_size := maxi(1, int(weapon_dict.get("magazine_size", 1)))
	_host_ensure_peer_ammo(sender, weapon_dict)
	var ammo_before := int(_peer_ammo_in_mag.get(sender, magazine_size))
	_peer_ammo_in_mag[sender] = maxi(0, ammo_before - 1)
	var fire_rate := float(weapon_dict.get("fire_rate", 0.25))
	_peer_fire_ready_at[sender] = _host_clock + maxf(0.02, fire_rate * 0.7)
	var spawned := _host_spawn_shot(sender, weapon_dict, origin, forward, spread, rolls, shot_id)
	return {"ok": true, "error": "", "pellets": spawned.size(), "shot_id": shot_id}


func _host_apply_reload_request(sender: int) -> bool:
	if sender <= 0:
		return false
	if _host_clock < float(_peer_reload_until.get(sender, -1.0)):
		return false
	var state := str(_player_state_by_peer.get(sender, "alive"))
	if state == "dead" or state == "downed":
		return false
	var weapon_dict := _weapon_config_for_peer(sender)
	if weapon_dict.is_empty():
		return false
	var magazine_size := maxi(1, int(weapon_dict.get("magazine_size", 1)))
	_host_ensure_peer_ammo(sender, weapon_dict)
	var ammo_before := clampi(int(_peer_ammo_in_mag.get(sender, magazine_size)), 0, magazine_size)
	if ammo_before >= magazine_size:
		return false
	var reserve_before := maxi(0, int(_peer_reserve_ammo.get(sender, 0)))
	var reloaded := CombatBallistics.reload_result(ammo_before, magazine_size, reserve_before)
	if int(reloaded.get("loaded", 0)) <= 0:
		return false
	_peer_ammo_in_mag[sender] = int(reloaded.get("ammo_in_mag", magazine_size))
	_peer_reserve_ammo[sender] = int(reloaded.get("reserve_ammo", reserve_before))
	var reload_time := float(weapon_dict.get("reload_time", 1.5))
	_peer_reload_until[sender] = _host_clock + maxf(0.05, reload_time * 0.85)
	return true


@rpc("any_peer", "reliable")
func _request_fire_rpc(
	weapon_id: String,
	origin: Vector3,
	forward: Vector3,
	spread: float,
	rolls: Array,
	shot_seq: int,
	shot_id: int,
	fire_mode: String = ""
) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0:
		return
	_host_handle_fire_request(sender, weapon_id, origin, forward, spread, rolls, shot_seq, shot_id, fire_mode)


@rpc("any_peer", "reliable")
func _request_reload_rpc() -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0:
		return
	_host_apply_reload_request(sender)


@rpc("authority", "reliable")
func _net_projectile_spawn(shot_id: int, shooter_peer: int, weapon_id: String, origin: Vector3, directions: Array) -> void:
	if _is_net_mode() and multiplayer.is_server():
		return
	_spawn_visual_shot(shot_id, shooter_peer, weapon_id, origin, directions)


@rpc("authority", "reliable")
func _net_projectile_end(shot_id: int, pellet_index: int, pos: Vector3, normal: Vector3, hit_enemy: bool, zone: String, hit_wall: bool) -> void:
	if _is_net_mode() and multiplayer.is_server():
		return
	var idx := _find_projectile_index(shot_id, pellet_index)
	if idx >= 0:
		_remove_projectile_at(idx)
	if hit_enemy or hit_wall:
		_spawn_impact_fx(pos, hit_enemy, normal, zone)


func _weapon_config_for_peer(shooter_peer: int) -> Dictionary:
	if not _is_net_mode() or shooter_peer <= 0 or shooter_peer == _local_peer_id():
		var local_dict := _content.get_weapon(_weapon_id)
		if local_dict.is_empty():
			local_dict = _weapon_dict_for_merc(GameState.get_active_merc())
		return local_dict
	var merc := _mercenary_for_peer(shooter_peer)
	return _weapon_dict_for_merc(merc)


func _host_shot_path_clear(eye: Vector3, target: Vector3) -> bool:
	if not is_inside_tree():
		return true
	var space := get_world_3d().direct_space_state
	if space == null:
		return true
	var exclude: Array[RID] = []
	for key in _players_by_peer.keys():
		var player_node := _players_by_peer.get(key, null) as CollisionObject3D
		if player_node != null:
			exclude.append(player_node.get_rid())
	for enemy in _enemies:
		var enemy_node := enemy.get("node") as CollisionObject3D
		if enemy_node != null:
			exclude.append(enemy_node.get_rid())
	var query := PhysicsRayQueryParameters3D.create(eye, target)
	if not exclude.is_empty():
		query.exclude = exclude
	var hit := space.intersect_ray(query)
	return hit.is_empty()


func _host_apply_shot_hits(shooter_peer: int, hits: Array) -> void:
	if _is_net_mode() and not multiplayer.is_server():
		return
	if hits.is_empty():
		return
	var weapon_dict := _weapon_config_for_peer(shooter_peer)
	if weapon_dict.is_empty():
		return
	var weapon := WeaponData.from_config(weapon_dict)
	var params := CombatBallistics.weapon_params(weapon_dict)
	var max_range := float(params.get("range", 80.0))
	var pellet_count := maxi(1, int(params.get("pellet_count", 1)))
	var remote := _is_net_mode() and shooter_peer != _local_peer_id()
	var shooter_node: Node3D = null
	if remote:
		shooter_node = _players_by_peer.get(shooter_peer, null) as Node3D
	var aggregates: Dictionary = {}
	for raw in hits:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		var enemy_index := int(entry.get("enemy_index", -1))
		var zone := str(entry.get("zone", "torso"))
		if not CombatBallistics.is_valid_zone(zone):
			continue
		var enemy := _enemy_by_index(enemy_index)
		if enemy.is_empty() or not bool(enemy.get("alive", false)):
			continue
		var distance := float(entry.get("distance", 0.0))
		if is_nan(distance) or is_inf(distance) or distance < 0.0:
			continue
		var enemy_node := enemy.get("node") as Node3D
		if remote:
			if shooter_node == null or not is_instance_valid(shooter_node):
				continue
			if enemy_node == null or not is_instance_valid(enemy_node):
				continue
			var eye := shooter_node.global_position + Vector3(0.0, 0.6, 0.0)
			var zone_world := enemy_node.global_transform * CombatBallistics.zone_center_local(zone)
			var target_dist := eye.distance_to(zone_world)
			if target_dist > max_range + 0.75:
				continue
			if not _host_shot_path_clear(eye, zone_world):
				continue
			var to_target := enemy_node.global_position - shooter_node.global_position
			to_target.y = 0.0
			if to_target.length() > 1.0:
				var facing := Vector3(-sin(shooter_node.rotation.y), 0.0, -cos(shooter_node.rotation.y))
				if facing.dot(to_target.normalized()) < 0.1:
					continue
			var dir_to_zone := (zone_world - eye).normalized()
			var zone_check := CombatBallistics.locate_hit(
				eye,
				dir_to_zone,
				enemy_node.global_position,
				rad_to_deg(enemy_node.global_rotation.y),
				max_range + 0.75,
				true
			)
			if zone_check.is_empty():
				continue
			var checked_zone := str(zone_check.get("zone", ""))
			if checked_zone != zone and zone != "arm" and zone != "leg":
				continue
			distance = target_dist
		elif distance > max_range + 0.25:
			continue
		var base_damage := CombatRules.calculate_base_damage(weapon, _rng)
		if pellet_count > 1:
			base_damage = CombatBallistics.pellet_damage(base_damage, pellet_count)
		var final_damage := CombatBallistics.calculate_hit_damage(
			base_damage,
			zone,
			distance,
			max_range,
			weapon.falloff_start,
			weapon.falloff_min,
			float(enemy.get("armor", 0.0))
		)
		var agg: Dictionary = aggregates.get(enemy_index, {"damage": 0, "zone": zone})
		agg["damage"] = int(agg.get("damage", 0)) + final_damage
		if CombatBallistics.zone_priority(zone) > CombatBallistics.zone_priority(str(agg.get("zone", "torso"))):
			agg["zone"] = zone
		aggregates[enemy_index] = agg
	for key in aggregates.keys():
		var idx := int(key)
		var enemy := _enemy_by_index(idx)
		if enemy.is_empty() or not bool(enemy.get("alive", false)):
			continue
		var agg: Dictionary = aggregates[key]
		var total_damage := int(agg.get("damage", 0))
		if total_damage <= 0:
			continue
		var hit_zone := str(agg.get("zone", "torso"))
		var hp: int = maxi(0, int(enemy.get("health", 0)) - total_damage)
		var alive := hp > 0
		if _is_net_mode():
			rpc("_apply_enemy_damage_zone", idx, hp, alive, total_damage, hit_zone)
		_apply_enemy_damage_with_zone(idx, hp, alive, total_damage, hit_zone)


@rpc("authority", "reliable")
func _apply_enemy_damage(enemy_index: int, hp: int, alive: bool, damage: int) -> void:
	_apply_enemy_damage_with_zone(enemy_index, hp, alive, damage, "torso")


@rpc("authority", "reliable")
func _apply_enemy_damage_zone(enemy_index: int, hp: int, alive: bool, damage: int, zone: String) -> void:
	_apply_enemy_damage_with_zone(enemy_index, hp, alive, damage, zone)


func _enemy_label_text(enemy: Dictionary, hp: int) -> String:
	var enemy_name := str(enemy.get("name", "Enemy"))
	var max_health := int(enemy.get("max_health", 100))
	var role := _enemy_role(enemy)
	var role_tag := "INF"
	if role == EnemyAIRules.ROLE_LEADER:
		role_tag = "LDR"
	elif role == EnemyAIRules.ROLE_GUNNER:
		role_tag = "MG"
	var state := str(enemy.get("ai_state", ""))
	if state != "" and state != EnemyAIRules.STATE_PATROL and state != EnemyAIRules.STATE_DEAD:
		role_tag += "/" + state.to_upper()
	return "%s [%s]  HP %d/%d" % [enemy_name, role_tag, maxi(0, hp), maxi(1, max_health)]


func _apply_enemy_damage_with_zone(enemy_index: int, hp: int, alive: bool, damage: int, zone: String) -> void:
	var enemy := _enemy_by_index(enemy_index)
	if enemy.is_empty():
		return
	var was_alive := bool(enemy.get("alive", true))
	enemy["health"] = hp
	enemy["alive"] = alive
	enemy["last_hit_zone"] = zone
	if alive and damage > 0:
		enemy["hit_t"] = maxf(float(enemy.get("hit_t", 0.0)), EnemyCombatRules.hit_flinch_seconds(zone))
		enemy["stagger_timer"] = maxf(float(enemy.get("stagger_timer", 0.0)), EnemyCombatRules.HIT_STAGGER_SECONDS)
		enemy["awareness"] = maxf(float(enemy.get("awareness", 0.0)), 0.75)
		if _player != null:
			enemy["stimulus_pos"] = _node_world_pos(_player)
		var role := _enemy_role(enemy)
		var suppress_seconds := EnemyAIRules.suppression_effect(
			role,
			zone,
			EnemyCombatRules.suppression_seconds(zone, damage)
		)
		enemy["suppressed_timer"] = maxf(float(enemy.get("suppressed_timer", 0.0)), suppress_seconds)
		enemy["hit_reaction"] = EnemyAIRules.hit_zone_behavior(zone)
		enemy["damage_label_timer"] = MissionHudScript.ENEMY_LABEL_HOLD
		if was_alive:
			enemy["behavior"] = EnemyAIRules.BEHAVIOR_REGROUP if zone != "head" else EnemyAIRules.BEHAVIOR_WITHDRAW
	var label := enemy.get("label") as Label3D
	var enemy_name := str(enemy.get("name", "Enemy"))
	var max_health := int(enemy.get("max_health", 100))
	if label != null:
		label.text = _enemy_label_text(enemy, hp)
		label.modulate = Color(0.92, 0.55, 0.42, 1.0) if hp <= maxi(1, max_health / 3) else Color(0.90, 0.86, 0.80, 1.0)
	var hp_bar := enemy.get("hp_bar") as MeshInstance3D
	if hp_bar != null:
		var ratio := clampf(float(maxi(0, hp)) / float(maxi(1, max_health)), 0.0, 1.0)
		hp_bar.scale = Vector3(maxf(0.05, ratio), 1.0, 1.0)
		var mat := hp_bar.material_override as StandardMaterial3D
		if mat != null:
			mat = mat.duplicate()
			mat.albedo_color = Color(0.62, 0.38, 0.26, 1.0) if ratio < 0.35 else Color(0.52, 0.58, 0.36, 1.0)
			hp_bar.material_override = mat
	if bool(enemy.get("use_models", false)):
		var rig_root := enemy.get("root") as Node3D
		var actor: CharacterActor = null
		if rig_root != null and rig_root.has_meta("character_actor"):
			actor = rig_root.get_meta("character_actor") as CharacterActor
		if actor != null and actor.is_valid_actor():
			actor.set_tint(Color(0.95, 0.35, 0.25, 1.0), actor.wetness)
			enemy["tint_flash_timer"] = 0.08
			enemy["tint_flashing"] = true
		else:
			var flash_mat := StandardMaterial3D.new()
			flash_mat.albedo_color = Color(0.95, 0.35, 0.25, 1.0)
			flash_mat.roughness = 0.85
			var parts: Array = enemy.get("flash_parts", [])
			for part in parts:
				if is_instance_valid(part) and part is MeshInstance3D:
					(part as MeshInstance3D).material_override = flash_mat
			enemy["tint_flash_timer"] = 0.08
			enemy["tint_flashing"] = true
	else:
		var body_mesh := enemy.get("mesh") as MeshInstance3D
		if body_mesh != null and body_mesh.material_override is StandardMaterial3D:
			var bmat := (body_mesh.material_override as StandardMaterial3D).duplicate()
			bmat.albedo_color = Color(0.95, 0.35, 0.25, 1.0)
			body_mesh.material_override = bmat
			if is_inside_tree():
				var t := get_tree().create_timer(0.08)
				t.timeout.connect(func():
					if is_instance_valid(body_mesh) and body_mesh.material_override is StandardMaterial3D:
						var m2 := (body_mesh.material_override as StandardMaterial3D).duplicate()
						m2.albedo_color = Color(0.45, 0.46, 0.40, 1.0)
						body_mesh.material_override = m2
				)
	_last_hit_zone = zone
	_last_hit_damage = damage
	if alive:
		if zone == "head":
			_notify_feedback("Headshot on %s for %d!" % [enemy_name, damage], MissionHudScript.COLOR_HEADSHOT)
		elif zone == "arm" or zone == "leg":
			_notify_feedback("Hit %s (%s) for %d." % [enemy_name, zone, damage], MissionHudScript.COLOR_AMBER)
		else:
			_notify_feedback("Hit %s for %d." % [enemy_name, damage], MissionHudScript.COLOR_AMBER)
		_hit_marker_timer = HIT_MARKER_TIME
		_hit_marker_headshot = zone == "head"
	else:
		if zone == "head":
			_notify_feedback("Headshot - %s down!" % enemy_name, MissionHudScript.COLOR_HEADSHOT)
		else:
			_notify_feedback("%s down." % enemy_name, MissionHudScript.COLOR_OLIVE)
		_hit_marker_timer = HIT_MARKER_HEADSHOT_TIME
		_hit_marker_headshot = zone == "head"
		enemy["damage_label_timer"] = 0.0
		enemy["aiming"] = false
		enemy["burst_left"] = 0
		enemy["ai_state"] = EnemyAIRules.STATE_DEAD
		enemy["ai_state_time"] = 0.0
		enemy["suppressed_timer"] = 0.0
		enemy["stagger_timer"] = 0.0
		enemy["death_reaction"] = EnemyAIRules.hit_zone_behavior(zone)
		if label != null:
			label.visible = false
		if hp_bar != null:
			hp_bar.visible = false
		var glint := enemy.get("aim_glint") as MeshInstance3D
		if glint != null:
			glint.visible = false
		var cue := enemy.get("cue") as Label3D
		if cue != null:
			cue.visible = false
		var node := enemy.get("node") as Node3D
		if node != null:
			var node_pos := node.global_position if node.is_inside_tree() else node.position
			_spawn_death_marker(node_pos, enemy_name)
			var enemy_id_str := str(enemy.get("id", ""))
			_spawn_corpse(
				node_pos,
				"officer" in enemy_id_str or "sergeant" in enemy_id_str,
				_enemy_gun_model_id(enemy_id_str)
			)
			node.visible = false
			node.process_mode = Node.PROCESS_MODE_DISABLED
		if _all_enemies_dead():
			_try_complete_eliminate_objective()


func _enemy_by_index(enemy_index: int) -> Dictionary:
	for enemy in _enemies:
		if int(enemy.get("index", -1)) == enemy_index:
			return enemy
	return {}


func _current_weapon_damage() -> int:
	var weapon_dict := _content.get_weapon(_weapon_id)
	if weapon_dict.is_empty():
		weapon_dict = _weapon_dict_for_merc(GameState.get_active_merc())
	var weapon := WeaponData.from_config(weapon_dict)
	return CombatRules.calculate_base_damage(weapon, _rng)


func _all_enemies_dead() -> bool:
	for enemy in _enemies:
		if bool(enemy.get("alive", false)):
			return false
	return true


func _try_complete_eliminate_objective() -> void:
	for obj in GameState.objectives:
		if obj.kind == "eliminate" and not obj.is_completed():
			if _is_net_mode():
				if multiplayer.is_server():
					_host_complete_objective(multiplayer.get_unique_id(), obj.id)
			else:
				GameState.complete_objective(obj.id)
			return


func _try_complete_extract_objective() -> void:
	for obj in GameState.objectives:
		if obj.kind == "extract" and not obj.is_completed():
			if _is_net_mode():
				if multiplayer.is_server():
					_host_complete_objective(multiplayer.get_unique_id(), obj.id)
			else:
				GameState.complete_objective(obj.id)
			return


func _update_proximity() -> void:
	_near_objective_index = -1
	for i in range(_objective_areas.size()):
		if i >= GameState.objectives.size():
			continue
		var area := _objective_areas[i]
		if _is_player_near(area):
			_near_objective_index = i
			break
	_near_extraction = _extraction_area != null and _is_player_near(_extraction_area)
	_near_assault = false
	if _player != null and not _layout.is_empty():
		_near_assault = _flat_distance_2d(_player.global_position, _assault_position()) <= _assault_radius() + 2.0
	if _near_assault and not _assault_radio_played:
		_assault_radio_played = true
		_radio_message("Command: Garrison in sight. Clear the position.", MissionHudScript.COLOR_AMBER)


func _is_player_near(area: Area3D) -> bool:
	if _player == null or area == null:
		return false
	var shape := area.get_child(0) as CollisionShape3D
	if shape == null or shape.shape == null:
		return false
	var radius := 2.5
	if shape.shape is SphereShape3D:
		radius = (shape.shape as SphereShape3D).radius
	return _player.global_position.distance_to(area.global_position) <= radius + 0.5


func _local_can_revive() -> bool:
	if _is_local_player_dead():
		return false
	var merc := GameState.get_active_merc()
	if merc == null:
		return false
	var snapshot := GameState.deploy_snapshot_for_contract(GameState.active_contract)
	var snapshot_uuid := str(snapshot.get("merc_uuid", ""))
	if snapshot_uuid != "" and snapshot_uuid != merc.merc_uuid:
		snapshot = GameState.build_deploy_snapshot(GameState.active_contract, merc.merc_uuid)
	if not CombatRules.can_revive_profile(snapshot):
		return false
	var vitals := _local_vitals()
	return int(vitals.get("hp", 0)) > CombatRules.REVIVE_HEALTH_COST


func _near_downed_peer() -> int:
	if _player == null or not _local_can_revive():
		return -1
	for key in _players_by_peer.keys():
		var pid := int(key)
		if pid == _local_peer_id():
			continue
		if str(_player_state_by_peer.get(pid, "alive")) != "downed":
			continue
		var node := _players_by_peer.get(pid, null) as Node3D
		if node == null:
			continue
		if _node_world_pos(_player).distance_to(_node_world_pos(node)) <= PLAYER_REVIVE_RANGE:
			return pid
	return -1


func _request_revive(target_peer_id: int) -> void:
	if target_peer_id < 0:
		return
	if not _is_net_mode():
		return
	if multiplayer.is_server():
		_host_revive_player(multiplayer.get_unique_id(), target_peer_id)
	else:
		_send_merc_registration()
		rpc_id(1, "_request_revive_rpc", target_peer_id)


@rpc("any_peer", "reliable")
func _request_revive_rpc(target_peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0:
		return
	_host_revive_player(sender, target_peer_id)


func _send_merc_registration() -> void:
	if not _is_net_mode() or multiplayer.is_server():
		return
	var merc := GameState.get_active_merc()
	var role_key := _merc_role_key(merc) if merc != null else "line"
	var max_hp := maxi(1, GameState.mission_max_hp) if merc != null else 100
	rpc_id(1, "_request_register_merc_rpc", role_key, max_hp)


@rpc("any_peer", "reliable")
func _request_register_merc_rpc(class_type: String, max_health: int) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0:
		return
	_host_register_peer_merc(sender, class_type, max_health)


func _host_register_peer_merc(peer_id: int, class_type: String, max_health: int) -> bool:
	if _is_net_mode() and not multiplayer.is_server():
		return false
	if peer_id <= 0:
		return false
	if not _players_by_peer.has(peer_id) and not SessionNet.players.has(peer_id):
		return false
	if not _valid_role_key(class_type):
		return false
	if max_health <= 0:
		return false
	if _player_class_by_peer.has(peer_id):
		var registered_class := str(_player_class_by_peer[peer_id])
		var registered_max := int(_player_max_hp_by_peer.get(peer_id, 0))
		return registered_class == class_type and registered_max == max_health
	_player_class_by_peer[peer_id] = class_type
	_player_max_hp_by_peer[peer_id] = maxi(1, max_health)
	if not _player_hp_by_peer.has(peer_id):
		_player_hp_by_peer[peer_id] = maxi(1, max_health)
	if not _player_state_by_peer.has(peer_id):
		_player_state_by_peer[peer_id] = "alive"
	if not _player_bleedout_by_peer.has(peer_id):
		_player_bleedout_by_peer[peer_id] = 0.0
	return true


func _peer_class_type(peer_id: int) -> String:
	if _player_class_by_peer.has(peer_id):
		return str(_player_class_by_peer[peer_id])
	if peer_id == _local_peer_id():
		var merc := GameState.get_active_merc()
		if merc != null:
			return _merc_role_key(merc)
	return ""


func _peer_max_hp(peer_id: int) -> int:
	if _player_max_hp_by_peer.has(peer_id):
		return maxi(1, int(_player_max_hp_by_peer[peer_id]))
	if peer_id == _local_peer_id():
		var merc := GameState.get_active_merc()
		if merc != null:
			return maxi(1, int(GameState.mission_max_hp))
	return maxi(1, _default_player_hp())


func _host_validate_revive_request(reviver_peer_id: int, target_peer_id: int) -> Dictionary:
	if _is_net_mode() and not multiplayer.is_server():
		return {"ok": false, "error": "not_host"}
	if reviver_peer_id <= 0:
		return {"ok": false, "error": "invalid_sender"}
	if target_peer_id <= 0:
		return {"ok": false, "error": "invalid_target"}
	if reviver_peer_id == target_peer_id:
		return {"ok": false, "error": "self_revive"}
	var reviver_value: Variant = _players_by_peer.get(reviver_peer_id, null)
	if reviver_value == null or not is_instance_valid(reviver_value) or not (reviver_value is Node3D):
		return {"ok": false, "error": "unknown_reviver"}
	var reviver_node := reviver_value as Node3D
	if not _player_state_by_peer.has(reviver_peer_id) or not _player_hp_by_peer.has(reviver_peer_id):
		return {"ok": false, "error": "unknown_reviver"}
	var target_value: Variant = _players_by_peer.get(target_peer_id, null)
	if target_value == null or not is_instance_valid(target_value) or not (target_value is Node3D):
		return {"ok": false, "error": "unknown_target"}
	var target_node := target_value as Node3D
	if not _player_state_by_peer.has(target_peer_id) or not _player_hp_by_peer.has(target_peer_id):
		return {"ok": false, "error": "unknown_target"}
	if not CombatRules.can_revive_key(_peer_class_type(reviver_peer_id)):
		return {"ok": false, "error": "not_revive_capable"}
	var reviver_state := str(_player_state_by_peer.get(reviver_peer_id, "alive"))
	if reviver_state != "alive":
		return {"ok": false, "error": "reviver_not_alive"}
	var target_state := str(_player_state_by_peer.get(target_peer_id, "alive"))
	if target_state == "dead":
		return {"ok": false, "error": "target_dead"}
	if target_state != "downed":
		return {"ok": false, "error": "target_not_downed"}
	var reviver_hp := maxi(0, int(_player_hp_by_peer.get(reviver_peer_id, 0)))
	if reviver_hp <= CombatRules.REVIVE_HEALTH_COST:
		return {"ok": false, "error": "reviver_too_weak"}
	var target_hp := maxi(0, int(_player_hp_by_peer.get(target_peer_id, 0)))
	var target_max_hp := _peer_max_hp(target_peer_id)
	if not CombatRules.is_downed_health(target_hp, target_max_hp):
		return {"ok": false, "error": "target_not_downed"}
	if _node_world_pos(reviver_node).distance_to(_node_world_pos(target_node)) > PLAYER_REVIVE_RANGE:
		return {"ok": false, "error": "out_of_range"}
	var health_result := CombatRules.revive_health_result(reviver_hp, target_hp, target_max_hp)
	return {
		"ok": true,
		"error": "",
		"reviver_health": int(health_result.get("reviver_health", reviver_hp)),
		"target_health": int(health_result.get("target_health", target_hp)),
		"heal": int(health_result.get("heal", 0)),
	}


func _host_revive_player(reviver_peer_id: int, target_peer_id: int) -> bool:
	if _is_net_mode() and not multiplayer.is_server():
		return false
	var validation := _host_validate_revive_request(reviver_peer_id, target_peer_id)
	if not bool(validation.get("ok", false)):
		return false
	var reviver_hp := int(validation.get("reviver_health", 0))
	var target_hp := int(validation.get("target_health", 0))
	_play_audio("hold_progress_chime")
	_radio_message("Revive complete. Back in the fight.", MissionHudScript.COLOR_OLIVE)
	if _is_net_mode():
		rpc("_apply_player_state", reviver_peer_id, reviver_hp, "alive", 0.0)
		rpc("_apply_player_state", target_peer_id, target_hp, "alive", 0.0)
	_apply_player_state(reviver_peer_id, reviver_hp, "alive", 0.0)
	_apply_player_state(target_peer_id, target_hp, "alive", 0.0)
	return true


func _is_net_mode() -> bool:
	if not is_inside_tree():
		return false
	return multiplayer.multiplayer_peer != null and SessionNet.players.size() > 1


func _objective_hold_seconds(objective: ObjectiveData) -> float:
	if objective != null:
		for i in range(GameState.objectives.size()):
			if GameState.objectives[i] == objective:
				var meta := _mission_objective_meta(i)
				if not meta.is_empty() and meta.has("hold_seconds"):
					return maxf(0.0, float(meta.get("hold_seconds", 0.0)))
				break
	match (objective.kind if objective != null else ""):
		"extract":
			return 2.0
		"eliminate", "defend", "hold":
			return 0.0
		"clear", "retrieve":
			return 1.5
		"destroy", "recon":
			return 2.4
		_:
			return 3.0


func _objective_gate_prompt_text(kind: String, remaining: int) -> String:
	match kind:
		"capture":
			return "Clear the position garrison first (%d left)." % remaining
		"clear":
			return "Clear the objective area first (%d left)." % remaining
		"secure":
			return "Clear the area defenders first (%d left)." % remaining
		_:
			return "Clear the objective area first (%d left)." % remaining


func _update_defend_objectives(delta: float) -> void:
	var idx := _active_defend_objective_index()
	if idx < 0:
		return
	if not _local_authority():
		return
	var meta := _mission_objective_meta(idx)
	var radius := maxf(4.0, float(meta.get("radius", 14.0)))
	var duration := maxf(1.0, float(meta.get("duration_seconds", 8.0)))
	var pos := _objective_position(idx)
	var any_in_zone := false
	if not _players_by_peer.is_empty():
		for key in _players_by_peer.keys():
			var pid := int(key)
			if str(_player_state_by_peer.get(pid, "alive")) != "alive":
				continue
			var node := _players_by_peer.get(key, null) as Node3D
			if node == null or not is_instance_valid(node):
				continue
			if _flat_distance_2d(_node_world_pos(node), pos) <= radius + 2.0:
				any_in_zone = true
				break
	elif _player != null and not _is_local_player_dead():
		any_in_zone = _flat_distance_2d(_node_world_pos(_player), pos) <= radius + 2.0
	if not any_in_zone:
		return
	var current := float(_defend_progress.get(idx, 0.0))
	current = minf(duration, current + delta)
	_defend_progress[idx] = current
	if current >= duration - 0.0001:
		_defend_progress[idx] = duration
		_complete_objective(GameState.objectives[idx], idx)


func _update_objective_interaction(delta: float) -> void:
	if _is_local_player_dead() or not GameState.mission_started or _pause_active:
		_objective_progress = 0.0
		_objective_progress_index = -1
		return
	if not Input.is_action_pressed("interact"):
		_objective_progress = 0.0
		_objective_progress_index = -1
		return

	# Extraction hold
	if _near_extraction:
		_try_complete_extract_objective()
		if not GameState.can_extract():
			return
		var target := 2.0
		if _objective_progress_index != 999:
			_objective_progress = 0.0
			_objective_progress_index = 999
			_objective_progress_target = target
			_play_audio("hold_progress_chime", -2.0)
		_objective_progress += delta
		if _objective_progress >= target:
			_objective_progress = 0.0
			_objective_progress_index = -1
			_perform_extract()
		return

	if _defense_initialized and _defense_phase == "available" and _near_assault:
		var accept_target := DEFENSE_ACCEPT_HOLD
		if _objective_progress_index != DEFENSE_PROGRESS_INDEX:
			_objective_progress = 0.0
			_objective_progress_index = DEFENSE_PROGRESS_INDEX
			_objective_progress_target = accept_target
		_objective_progress += delta
		if _objective_progress >= accept_target:
			_objective_progress = 0.0
			_objective_progress_index = -1
			_request_start_defense()
		return
	if _near_objective_index < 0 or _near_objective_index >= GameState.objectives.size():
		_objective_progress = 0.0
		_objective_progress_index = -1
		return
	var obj: ObjectiveData = GameState.objectives[_near_objective_index]
	if obj.is_completed():
		_objective_progress = 0.0
		_objective_progress_index = -1
		return
	var kind := _objective_kind_for(_near_objective_index, str(obj.kind))
	if kind == "eliminate":
		if not _all_enemies_dead():
			_hud_prompt.text = "Eliminate all enemies first (%d left)." % _alive_enemy_count()
			_objective_progress = 0.0
			_objective_progress_index = -1
			return
		_complete_objective(obj, _near_objective_index)
		return
	if kind == "defend" or kind == "hold":
		_objective_progress = 0.0
		_objective_progress_index = -1
		return
	if kind == "capture" or kind == "secure" or kind == "clear":
		var remaining := _objective_enemies_alive(_near_objective_index)
		if kind == "capture" and remaining <= 0 and _assault_gate_enabled() and _near_objective_index == int(_ensure_layout().get("final_objective_index", -1)):
			remaining = _assault_garrison_alive()
		if remaining > 0:
			_hud_prompt.text = _objective_gate_prompt_text(kind, remaining)
			_objective_progress = 0.0
			_objective_progress_index = -1
			return
	var target_secs := _objective_hold_seconds(obj)
	if target_secs <= 0.0:
		return
	if _objective_progress_index != _near_objective_index:
		_objective_progress = 0.0
		_objective_progress_index = _near_objective_index
		_objective_progress_target = target_secs
	_objective_progress += delta
	if _objective_progress >= target_secs:
		_objective_progress = 0.0
		_objective_progress_index = -1
		_complete_objective(obj, _near_objective_index)


func _complete_objective(obj: ObjectiveData, index: int) -> void:
	if _is_net_mode():
		if multiplayer.is_server():
			_host_complete_objective(multiplayer.get_unique_id(), obj.id)
		else:
			rpc_id(1, "_request_complete_objective", obj.id)
	else:
		var ok := GameState.complete_objective(obj.id)
		if ok:
			_mark_objective_complete(index)
			_maybe_spawn_reinforcements()
			_refresh_hud()


func _perform_extract() -> void:
	_play_audio("extraction_chime")
	_radio_message("Exfil confirmed. Extracting.", MissionHudScript.COLOR_OLIVE)
	if _is_net_mode():
		if multiplayer.is_server():
			_host_request_extract(multiplayer.get_unique_id())
		else:
			rpc_id(1, "_request_extract")
	else:
		_mark_leaving()
		GameState.extract_all(_earned_defense_bonus())
		get_tree().change_scene_to_file("res://game/src/ui/results.tscn")


func _show_banner(text_value: String, color: Color = Color(0.90, 0.89, 0.82, 0.95)) -> void:
	if _banner_label != null:
		_banner_label.text = text_value
		_banner_label.add_theme_color_override("font_color", color)
		_banner_label.modulate.a = 1.0
		_banner_timer = MissionHudScript.BANNER_LIFETIME


func _mark_objective_complete(index: int) -> void:
	if index < 0 or index >= _objective_markers.size():
		return
	var marker := _objective_markers[index]
	_show_banner("OBJECTIVE COMPLETE", MissionHudScript.COLOR_OLIVE)
	_play_audio("hold_progress_chime")
	var next_hint := "Proceed to exfil."
	for next_index in range(index + 1, GameState.objectives.size()):
		var next_obj: ObjectiveData = GameState.objectives[next_index]
		if next_obj.optional or next_obj.is_completed():
			continue
		next_hint = "Next: %s." % next_obj.description
		break
	if next_hint == "Proceed to exfil." and GameState.can_extract():
		next_hint = "Proceed to exfil."
	_radio_message("Objective complete. %s" % next_hint, MissionHudScript.COLOR_OLIVE)
	_update_mission_audio(0.0)
	var props := marker.get_node_or_null("Props") as Node3D
	if props != null:
		var target_prop := props.get_node_or_null("TargetProp") as Node3D
		var destroyed_prop := props.get_node_or_null("DestroyedProp") as Node3D
		if target_prop != null and destroyed_prop != null:
			target_prop.visible = false
			destroyed_prop.visible = true
		var intel_prop := props.get_node_or_null("IntelProp") as Node3D
		if intel_prop != null:
			intel_prop.visible = false
	_defend_progress.erase(index)
	var spinner := marker.get_node_or_null("Spinner")
	if spinner != null:
		spinner.visible = false
	var obj_label := marker.get_node_or_null("ObjectiveLabel") as Label3D
	if obj_label != null:
		obj_label.visible = false


func _on_peer_connected(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	_ensure_net_player(peer_id)
	_send_snapshot_to(peer_id)
	rpc("_sync_player_roster", _serialize_player_roster())


func _ensure_net_player(peer_id: int) -> void:
	if _players_by_peer.has(peer_id):
		return
	var player := CharacterBody3D.new()
	player.name = "Player_%d" % peer_id
	var idx := _players_by_peer.size()
	var layout := _ensure_layout()
	var layout_spawns: Array = layout.get("player_spawns", [])
	var spawn_positions: Array = []
	if layout_spawns.is_empty():
		spawn_positions = [Vector3(0, 1.2, 10), Vector3(2, 1.2, 10), Vector3(-2, 1.2, 10), Vector3(4, 1.2, 10)]
	else:
		for raw in layout_spawns:
			var p: Vector3 = raw
			spawn_positions.append(Vector3(p.x, 1.2, p.z))
	player.position = spawn_positions[idx % spawn_positions.size()]
	var first_obj_pos := _objective_position(0)
	var spawn_to_first := Vector2(first_obj_pos.x - player.position.x, first_obj_pos.z - player.position.z)
	if spawn_to_first.length() > 1.0:
		player.rotation.y = atan2(-spawn_to_first.x, -spawn_to_first.y)
	add_child(player)

	var body := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.6
	body.shape = capsule
	player.add_child(body)

	var merc := _mercenary_for_peer(peer_id)
	var visual := _build_player_visual(player, Color(0.2, 0.45, 0.9, 1.0), merc)
	_register_player_visual(peer_id, player, visual)

	var name_label := Label3D.new()
	var pname := "P%d" % peer_id
	if SessionNet != null and SessionNet.players.has(peer_id):
		pname = str(SessionNet.players[peer_id].get("name", pname))
	if merc != null and not merc.nickname.is_empty():
		pname = "%s / %s" % [pname, merc.nickname]
	name_label.text = pname
	name_label.position = Vector3(0, 1.2, 0)
	name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	player.add_child(name_label)

	_players_by_peer[peer_id] = player
	if not _player_hp_by_peer.has(peer_id):
		_player_hp_by_peer[peer_id] = _default_player_hp()
	if not _player_state_by_peer.has(peer_id):
		_player_state_by_peer[peer_id] = "alive"
	if not _player_bleedout_by_peer.has(peer_id):
		_player_bleedout_by_peer[peer_id] = 0.0


func _serialize_player_roster() -> Array:
	var arr: Array = []
	for key in _players_by_peer.keys():
		var pid := int(key)
		arr.append({
			"peer_id": pid,
			"hp": int(_player_hp_by_peer.get(pid, _default_player_hp())),
			"state": str(_player_state_by_peer.get(pid, "alive")),
			"bleedout": float(_player_bleedout_by_peer.get(pid, 0.0)),
		})
	return arr


@rpc("authority", "reliable")
func _sync_player_roster(entries: Array) -> void:
	for item in entries:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = item
		var pid := int(d.get("peer_id", 0))
		if pid <= 0:
			continue
		if not _players_by_peer.has(pid):
			_ensure_net_player(pid)
		_player_hp_by_peer[pid] = int(d.get("hp", _default_player_hp()))
		_player_state_by_peer[pid] = str(d.get("state", "alive"))
		_player_bleedout_by_peer[pid] = float(d.get("bleedout", 0.0))
	_refresh_hud()


func _on_peer_disconnected(peer_id: int) -> void:
	var node := _players_by_peer.get(peer_id, null) as Node3D
	if node != null:
		node.queue_free()
	_players_by_peer.erase(peer_id)
	_player_visual_by_peer.erase(peer_id)
	_player_hp_by_peer.erase(peer_id)
	_player_state_by_peer.erase(peer_id)
	_player_bleedout_by_peer.erase(peer_id)
	_player_class_by_peer.erase(peer_id)
	_player_max_hp_by_peer.erase(peer_id)
	_refresh_hud()
	# Host: if no active players remain, fail/abort cleanly.
	if _is_net_mode() and multiplayer.is_server():
		if _player_state_by_peer.is_empty():
			_host_request_abort()
		elif _all_players_down_or_dead():
			_host_request_fail()


@rpc("any_peer", "reliable")
func _request_snapshot() -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	_send_snapshot_to(sender)


func _snapshot_payload() -> Dictionary:
	var objective_states: Array = []
	for obj in GameState.objectives:
		objective_states.append({"id": str(obj.id), "completed": obj.is_completed()})
	var enemy_states: Array = []
	for enemy in _enemies:
		var enemy_node := enemy.get("node") as Node3D
		var node_pos := Vector3.ZERO
		if enemy_node != null and is_instance_valid(enemy_node):
			node_pos = enemy_node.position
		enemy_states.append({
			"index": int(enemy.get("index", -1)),
			"health": int(enemy.get("health", 0)),
			"alive": bool(enemy.get("alive", false)),
			"id": str(enemy.get("id", "german_soldier")),
			"pos": node_pos,
			"role": str(enemy.get("role", "garrison")),
			"objective_index": int(enemy.get("objective_index", -1)),
			"home": enemy.get("home", Vector3.ZERO),
			"leash_center": enemy.get("leash_center", _assault_position_flat()),
			"leash_radius": float(enemy.get("leash_radius", GARRISON_DEFAULT_LEASH)),
			"aggro_radius": float(enemy.get("aggro_radius", 42.0)),
			"ai_role": str(enemy.get("ai_role", "")),
			"ai_state": str(enemy.get("ai_state", "")),
			"ai_state_time": float(enemy.get("ai_state_time", 0.0)),
			"awareness": float(enemy.get("awareness", 0.0)),
			"squad_id": int(enemy.get("squad_id", -1)),
			"squad_leader": int(enemy.get("squad_leader", -1)),
			"squad_role": str(enemy.get("squad_role", "")),
			"squad_tactic": str(enemy.get("squad_tactic", "")),
			"cover_pos": enemy.get("cover_pos", Vector3.ZERO),
			"last_seen_pos": enemy.get("last_seen_pos", node_pos),
			"stimulus_pos": enemy.get("stimulus_pos", node_pos),
			"suppressed_timer": float(enemy.get("suppressed_timer", 0.0)),
		})
	var player_hp: Dictionary = {}
	for key in _player_hp_by_peer.keys():
		player_hp[str(key)] = int(_player_hp_by_peer[key])
	var player_states: Dictionary = {}
	for key in _player_state_by_peer.keys():
		player_states[str(key)] = str(_player_state_by_peer[key])
	var player_bleedouts: Dictionary = {}
	for key in _player_bleedout_by_peer.keys():
		player_bleedouts[str(key)] = float(_player_bleedout_by_peer[key])
	var player_ammo: Dictionary = {}
	for key in _peer_ammo_in_mag.keys():
		player_ammo[str(key)] = int(_peer_ammo_in_mag[key])
	var player_reserve: Dictionary = {}
	for key in _peer_reserve_ammo.keys():
		player_reserve[str(key)] = int(_peer_reserve_ammo[key])
	return {
		"objectives": objective_states,
		"enemies": enemy_states,
		"player_hp": player_hp,
		"player_states": player_states,
		"player_bleedouts": player_bleedouts,
		"reinforcement_spawned": _reinforcement_wave_spawned,
		"battlefield": _battlefield.snapshot_for_net() if _battlefield != null else {},
		"defense": _defense_state_snapshot() if _defense_initialized else {},
		"player_ammo": player_ammo,
		"player_reserve": player_reserve,
		"objective_timers": _defend_progress.duplicate(true),
	}


func _send_snapshot_to(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	var p := _snapshot_payload()
	rpc_id(
		peer_id,
		"_apply_snapshot",
		p["objectives"],
		p["enemies"],
		p["player_hp"],
		p["player_states"],
		p["player_bleedouts"],
		bool(p["reinforcement_spawned"]),
		p.get("battlefield", {}),
		p.get("defense", {}),
		p.get("player_ammo", {}),
		p.get("player_reserve", {}),
		p.get("objective_timers", {})
	)


func _broadcast_snapshot() -> void:
	if not multiplayer.is_server() or not _is_net_mode():
		return
	var p := _snapshot_payload()
	rpc(
		"_apply_snapshot",
		p["objectives"],
		p["enemies"],
		p["player_hp"],
		p["player_states"],
		p["player_bleedouts"],
		bool(p["reinforcement_spawned"]),
		p.get("battlefield", {}),
		p.get("defense", {}),
		p.get("player_ammo", {}),
		p.get("player_reserve", {}),
		p.get("objective_timers", {})
	)


@rpc("authority", "reliable")
func _apply_snapshot(
	objective_states: Array,
	enemy_states: Array,
	player_hp: Dictionary = {},
	player_states: Dictionary = {},
	player_bleedouts: Dictionary = {},
	reinforcement_spawned: bool = false,
	battlefield_snapshot: Dictionary = {},
	defense_state: Dictionary = {},
	player_ammo: Dictionary = {},
	player_reserve: Dictionary = {},
	objective_timers: Dictionary = {}
) -> void:
	if reinforcement_spawned and not _reinforcement_wave_spawned:
		_spawn_reinforcement_wave()
		_hit_feedback = ""
	for item in objective_states:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = item
		var oid := str(d.get("id", ""))
		var completed := bool(d.get("completed", false))
		for i in range(GameState.objectives.size()):
			var obj: ObjectiveData = GameState.objectives[i]
			if obj.id == oid:
				if completed and not obj.is_completed():
					obj.mark_completed("net_sync")
					_mark_objective_complete(i)
				elif not completed:
					obj.completed_mercs.clear()
				break
	for item in enemy_states:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = item
		var idx := int(d.get("index", -1))
		var hp := int(d.get("health", 0))
		var alive := bool(d.get("alive", false))
		var enemy := _enemy_by_index(idx)
		if enemy.is_empty() and alive and idx >= 0:
			var spawn_pos: Vector3 = d.get("pos", Vector3.ZERO)
			_spawn_enemy(idx, spawn_pos, str(d.get("id", "german_soldier")))
			enemy = _enemy_by_index(idx)
			if not enemy.is_empty():
				enemy["role"] = str(d.get("role", "garrison"))
				enemy["objective_index"] = int(d.get("objective_index", -1))
				enemy["home"] = d.get("home", Vector3(spawn_pos.x, 0.0, spawn_pos.z))
				enemy["leash_center"] = d.get("leash_center", _assault_position_flat())
				enemy["leash_radius"] = float(d.get("leash_radius", DEFENSE_WAVE_LEASH if str(enemy.get("role", "")) == "counterattack" else float(_ensure_layout().get("assault_leash_radius", GARRISON_DEFAULT_LEASH))))
				enemy["aggro_radius"] = float(d.get("aggro_radius", 42.0))
				var obj_index := int(enemy.get("objective_index", -1))
				if obj_index >= 0:
					while _objective_enemy_indices.size() <= obj_index:
						_objective_enemy_indices.append([])
					var bucket: Array = _objective_enemy_indices[obj_index]
					if not bucket.has(idx):
						bucket.append(idx)
		if enemy.is_empty():
			continue
		if d.has("objective_index"):
			enemy["objective_index"] = int(d.get("objective_index", -1))
		var old_hp := int(enemy.get("health", hp))
		enemy["health"] = hp
		enemy["alive"] = alive
		enemy["aggro"] = false
		if d.has("ai_role") and str(d.get("ai_role", "")) != "":
			enemy["ai_role"] = str(d.get("ai_role", ""))
		if d.has("ai_state") and str(d.get("ai_state", "")) != "":
			enemy["ai_state"] = str(d.get("ai_state", ""))
		if d.has("ai_state_time"):
			enemy["ai_state_time"] = maxf(0.0, float(d.get("ai_state_time", 0.0)))
		if d.has("awareness"):
			enemy["awareness"] = clampf(float(d.get("awareness", 0.0)), 0.0, 1.0)
		if d.has("last_seen_pos"):
			var raw_seen: Variant = d.get("last_seen_pos")
			if typeof(raw_seen) == TYPE_VECTOR3:
				enemy["last_seen_pos"] = raw_seen
		if d.has("stimulus_pos"):
			var raw_stim: Variant = d.get("stimulus_pos")
			if typeof(raw_stim) == TYPE_VECTOR3:
				enemy["stimulus_pos"] = raw_stim
		if d.has("squad_id"):
			enemy["squad_id"] = int(d.get("squad_id", -1))
		if d.has("squad_leader"):
			enemy["squad_leader"] = int(d.get("squad_leader", -1))
		if d.has("squad_role") and str(d.get("squad_role", "")) != "":
			enemy["squad_role"] = str(d.get("squad_role", ""))
		if d.has("squad_tactic") and str(d.get("squad_tactic", "")) != "":
			enemy["squad_tactic"] = str(d.get("squad_tactic", ""))
		if d.has("leash_radius"):
			enemy["leash_radius"] = float(d.get("leash_radius", GARRISON_DEFAULT_LEASH))
		if d.has("aggro_radius"):
			enemy["aggro_radius"] = float(d.get("aggro_radius", 42.0))
		if d.has("cover_pos"):
			enemy["cover_pos"] = d.get("cover_pos", Vector3.ZERO)
		if d.has("suppressed_timer"):
			enemy["suppressed_timer"] = maxf(0.0, float(d.get("suppressed_timer", 0.0)))
		if alive and hp < old_hp:
			enemy["damage_label_timer"] = MissionHudScript.ENEMY_LABEL_HOLD
		if not alive:
			enemy["damage_label_timer"] = 0.0
		var label := enemy.get("label") as Label3D
		var max_health := int(enemy.get("max_health", maxi(100, hp)))
		if label != null:
			label.text = _enemy_label_text(enemy, hp)
			label.modulate = Color(0.92, 0.55, 0.42, 1.0) if hp <= maxi(1, max_health / 3) else Color(0.90, 0.86, 0.80, 1.0)
			if not alive:
				label.visible = false
		var hp_bar := enemy.get("hp_bar") as MeshInstance3D
		if hp_bar != null:
			var ratio := clampf(float(maxi(0, hp)) / float(maxi(1, max_health)), 0.0, 1.0)
			hp_bar.scale = Vector3(maxf(0.05, ratio), 1.0, 1.0)
			var mat := hp_bar.material_override as StandardMaterial3D
			if mat != null:
				mat = mat.duplicate()
				mat.albedo_color = Color(0.62, 0.38, 0.26, 1.0) if ratio < 0.35 else Color(0.52, 0.58, 0.36, 1.0)
				hp_bar.material_override = mat
			if not alive:
				hp_bar.visible = false
		if not alive:
			var glint := enemy.get("aim_glint") as MeshInstance3D
			if glint != null:
				glint.visible = false
			var cue := enemy.get("cue") as Label3D
			if cue != null:
				cue.visible = false
		var node := enemy.get("node") as Node3D
		if node != null:
			node.visible = alive
			node.process_mode = Node.PROCESS_MODE_INHERIT if alive else Node.PROCESS_MODE_DISABLED
	_sync_enemy_squads_from_fields()
	for key in player_hp.keys():
		var pid := int(str(key))
		_player_hp_by_peer[pid] = int(player_hp[key])
	for key in player_states.keys():
		var pid := int(str(key))
		_player_state_by_peer[pid] = str(player_states[key])
	for key in player_bleedouts.keys():
		var pid := int(str(key))
		_player_bleedout_by_peer[pid] = float(player_bleedouts[key])
	for key in player_ammo.keys():
		var pid := int(str(key))
		var mag_size := maxi(1, _magazine_size)
		var ammo_value := clampi(int(player_ammo[key]), 0, mag_size)
		_peer_ammo_in_mag[pid] = ammo_value
		if pid == _local_peer_id() and _reserve_initialised:
			_ammo_in_mag = ammo_value
	for key in player_reserve.keys():
		var pid := int(str(key))
		var reserve_value := maxi(0, int(player_reserve[key]))
		_peer_reserve_ammo[pid] = reserve_value
		if pid == _local_peer_id() and _reserve_initialised:
			_reserve_ammo = reserve_value
	if not objective_timers.is_empty():
		_defend_progress.clear()
		for raw_key in objective_timers.keys():
			_defend_progress[int(raw_key)] = float(objective_timers[raw_key])
	if not defense_state.is_empty():
		_apply_defense_state(defense_state)
	elif _defense_initialized:
		_sync_defense_phase_from_objectives()
	_apply_battlefield_snapshot(battlefield_snapshot)
	_refresh_hud()


func _default_player_hp() -> int:
	var merc := GameState.get_active_merc()
	if merc != null:
		return maxi(1, GameState.mission_max_hp)
	return 100


func _ensure_waypoint_label(key: String) -> Label:
	if _waypoint_labels.has(key):
		return _waypoint_labels[key] as Label
	var l := Label.new()
	l.add_theme_font_size_override("font_size", MissionHudScript.MARKER_FONT_SIZE)
	l.add_theme_color_override("font_color", MissionHudScript.COLOR_MUTED)
	l.add_theme_color_override("font_outline_color", MissionHudScript.outline_color())
	l.add_theme_constant_override("outline_size", MissionHudScript.OUTLINE_SIZE)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size = Vector2(MissionHudScript.MARKER_WIDTH, 0.0)
	if _waypoint_layer != null:
		_waypoint_layer.add_child(l)
	_waypoint_labels[key] = l
	return l


func _extraction_world_position() -> Vector3:
	if _extraction_marker != null and is_instance_valid(_extraction_marker):
		return _extraction_marker.global_position if _extraction_marker.is_inside_tree() else _extraction_marker.position
	if _extraction_area != null and is_instance_valid(_extraction_area):
		return _extraction_area.global_position if _extraction_area.is_inside_tree() else _extraction_area.position
	return Vector3.ZERO


func _update_screen_marker(key: String, world_pos: Vector3, text: String, color: Color, show: bool) -> void:
	var l := _ensure_waypoint_label(key)
	l.text = text
	l.visible = show
	if not show:
		return
	l.add_theme_color_override("font_color", color)
	if _camera == null or _player == null:
		return
	var cam_xform := _camera.global_transform
	var local := cam_xform.affine_inverse() * world_pos
	var behind := local.z > 0.0
	var screen_pos := _camera.unproject_position(world_pos)
	var viewport_size := get_viewport().get_visible_rect().size
	if behind:
		screen_pos.y = viewport_size.y + 10.0
	screen_pos = MissionHudScript.clamp_marker_position(screen_pos, viewport_size)
	l.position = screen_pos - MissionHudScript.MARKER_LABEL_OFFSET


func _update_player_visuals(delta: float) -> void:
	for key in _player_visual_by_peer.keys():
		var peer_id := int(key)
		var v: Dictionary = _player_visual_by_peer.get(key, {})
		var node := _players_by_peer.get(peer_id, null) as CharacterBody3D
		var mesh := v.get("mesh") as Node3D
		if node == null or mesh == null:
			continue
		if not is_instance_valid(node) or not is_instance_valid(mesh):
			continue
		var last_pos: Vector3 = v.get("last_pos", node.position)
		var move := node.position - last_pos
		move.y = 0.0
		var speed := move.length() / maxf(delta, 0.0001)
		v["last_pos"] = node.position
		var anim_t := float(v.get("anim_t", 0.0)) + delta
		v["anim_t"] = anim_t
		var hit_t := maxf(0.0, float(v.get("hit_t", 0.0)) - delta)
		v["hit_t"] = hit_t
		var recoil := maxf(0.0, float(v.get("recoil", 0.0)) - delta * 4.5)
		v["recoil"] = recoil
		var state := str(_player_state_by_peer.get(peer_id, "alive"))
		var pose_speed := speed if state == "alive" else 0.0
		_pose_character_rig(
			v.get("root") as Node3D,
			v.get("torso") as Node3D,
			v.get("legs", []),
			v.get("arms", []),
			v.get("gun") as Node3D,
			v.get("gun_base", Vector3.ZERO),
			float(v.get("leg_base_y", 0.0)),
			float(v.get("root_base_y", 0.0)),
			anim_t,
			pose_speed,
			hit_t,
			recoil,
			0.0,
			delta,
			Vector2(move.x, move.z).length()
		)
		# pose by state
		if state == "downed":
			mesh.rotation.z = lerpf(mesh.rotation.z, 1.2, delta * 5.0)
			mesh.position.y = lerpf(mesh.position.y, -0.2, delta * 5.0)
		elif state == "dead":
			mesh.rotation.z = lerpf(mesh.rotation.z, 1.45, delta * 5.0)
			mesh.position.y = lerpf(mesh.position.y, -0.5, delta * 5.0)
		else:
			mesh.rotation.z = lerpf(mesh.rotation.z, 0.0, delta * 8.0)
			mesh.position.y = lerpf(mesh.position.y, 0.0, delta * 8.0)
		# Face movement direction for remote players. The node carries the peer's
		# look yaw from the network, so compensate to keep the model on the move yaw.
		var local_peer := multiplayer.get_unique_id() if multiplayer.multiplayer_peer != null else 1
		if peer_id != local_peer and move.length() > 0.001:
			mesh.rotation.y = lerp_angle(mesh.rotation.y, atan2(move.x, move.z) - node.rotation.y, delta * 8.0)
		_player_visual_by_peer[key] = v


func _update_waypoint() -> void:
	if _interact_progress != null:
		var show_progress := _objective_progress_index != -1 and _objective_progress_target > 0.0 and Input.is_action_pressed("interact")
		var defend_idx := _active_defend_objective_index()
		var show_defend := defend_idx >= 0 and _near_objective_index == defend_idx and not _near_extraction
		var show_reload := (not show_progress) and (not show_defend) and _reload_remaining > 0.0 and _reload_time > 0.0
		_interact_progress.visible = show_progress or show_defend or show_reload
		if show_defend:
			var defend_state := _defend_objective_state(defend_idx)
			var defend_duration := maxf(1.0, float(defend_state.get("duration", 8.0)))
			_interact_progress.value = clampf((float(defend_state.get("progress", 0.0)) / defend_duration) * 100.0, 0.0, 100.0)
		elif show_progress:
			_interact_progress.value = clampf((_objective_progress / _objective_progress_target) * 100.0, 0.0, 100.0)
		elif show_reload:
			_interact_progress.value = clampf((1.0 - (_reload_remaining / _reload_time)) * 100.0, 0.0, 100.0)
		if _hud != null:
			_hud.sync_prompt_visibility()
	if _hud_waypoint == null or _player == null:
		return
	var objective_state: Array = []
	var next_obj := -1
	for i in range(GameState.objectives.size()):
		var obj: ObjectiveData = GameState.objectives[i]
		objective_state.append({
			"kind": _objective_kind_for(i, str(obj.kind)),
			"description": str(obj.description),
			"completed": obj.is_completed(),
			"optional": obj.optional,
		})
		if next_obj < 0 and not obj.is_completed() and not obj.optional:
			next_obj = i
	var can_extract := GameState.can_extract()
	var plan := MissionHudScript.marker_plan(objective_state, next_obj, can_extract)
	for i in range(GameState.objectives.size()):
		var key := "obj_%d" % i
		var spec: Dictionary = plan.get(key, {}) as Dictionary
		var show := bool(spec.get("show", false)) and i < _objective_markers.size()
		var pos := Vector3.ZERO
		if show:
			var marker_node := _objective_markers[i] as Node3D
			pos = marker_node.position + Vector3(0, 1.8, 0)
		_update_screen_marker(
			key,
			pos,
			str(spec.get("text", "")),
			spec.get("color", MissionHudScript.COLOR_AMBER) as Color,
			show
		)
	var has_extraction := _extraction_area != null or _extraction_marker != null
	var extract_pos := _extraction_world_position()
	if has_extraction:
		var extract_spec: Dictionary = plan.get("extract", {}) as Dictionary
		_update_screen_marker(
			"extract",
			extract_pos + Vector3(0, 2.5, 0),
			str(extract_spec.get("text", "EXTRACT")),
			extract_spec.get("color", MissionHudScript.COLOR_AMBER) as Color,
			bool(extract_spec.get("show", false))
		)
	var target_pos := Vector3.ZERO
	var label := ""
	var has_target := false
	if next_obj >= 0 and next_obj < objective_state.size():
		var next_state: Dictionary = objective_state[next_obj] as Dictionary
		if str(next_state.get("kind", "")) == "extract":
			if has_extraction:
				target_pos = extract_pos
				label = "EXTRACT"
				has_target = true
		elif next_obj < _objective_markers.size():
			target_pos = (_objective_markers[next_obj] as Node3D).position
			label = "OBJ %d" % (next_obj + 1)
			has_target = true
	elif has_extraction:
		target_pos = extract_pos
		label = "EXTRACT" if can_extract else "EXTRACT LOCKED"
		has_target = true
	if not has_target:
		_hud_waypoint.text = ""
		return
	var to_target := target_pos - _player.position
	to_target.y = 0.0
	var dist := to_target.length()
	var dir_text := ""
	if _camera != null and dist > 0.1:
		var cam_forward := -_camera.global_transform.basis.z
		cam_forward.y = 0.0
		var cam_right := _camera.global_transform.basis.x
		cam_right.y = 0.0
		if cam_forward.length() > 0.001 and cam_right.length() > 0.001:
			cam_forward = cam_forward.normalized()
			cam_right = cam_right.normalized()
			var forward_dot := cam_forward.dot(to_target.normalized())
			var right_dot := cam_right.dot(to_target.normalized())
			if forward_dot > 0.5:
				dir_text = "ahead"
			elif forward_dot < -0.5:
				dir_text = "behind"
			elif right_dot > 0:
				dir_text = "right"
			else:
				dir_text = "left"
	_hud_waypoint.text = MissionHudScript.format_waypoint(label, dist, dir_text)


func _mission_header_lines() -> Array[String]:
	var lines: Array[String] = []
	var contract_id := GameState.active_contract.id if GameState.active_contract != null else "(none)"
	var mission_name := str(_mission_def.get("name", "Mission"))
	var era_name := str(GameState.active_contract.era).to_upper() if GameState.active_contract != null else "WW1"
	var setting := _mission_setting()
	var net_label := "SOLO"
	if _is_net_mode():
		net_label = "HOST (CO-OP)" if multiplayer.is_server() else "CLIENT (CO-OP)"
	lines.append("%s | %s (%s) | %s" % [mission_name, era_name, contract_id, net_label])
	lines.append("Setting: %s" % setting)
	lines.append("Camp: %s" % str(_ensure_layout().get("camp_label", "Allied forward camp")))
	lines.append("Enemy composition: %s" % _mission_enemy_summary())
	var assault_label := str(_ensure_layout().get("assault_label", ""))
	if assault_label != "":
		lines.append("Final objective: %s" % assault_label)
	return lines


func _refresh_hud() -> void:
	var alive := _alive_enemy_count()
	var can_extract := GameState.can_extract()
	if _extraction_mat != null:
		_extraction_mat.albedo_color = Color(0.36, 0.49, 0.34, 0.96) if can_extract else Color(0.42, 0.41, 0.38, 0.95)
	if _extraction_label != null:
		_extraction_label.text = "EXTRACTION POINT (READY - Hold E)" if can_extract else "EXTRACTION POINT (LOCKED)"
		_extraction_label.modulate = Color(0.76, 0.90, 0.72, 1.0) if can_extract else Color(0.92, 0.88, 0.76, 1.0)
		var extraction_dist := 9999.0
		if _player != null:
			extraction_dist = _flat_distance_2d(_player.position, _extraction_world_position())
		elif _extraction_marker != null:
			extraction_dist = 0.0
		_extraction_label.visible = extraction_dist <= 24.0
	if _hud == null:
		return
	var objective_state: Array = []
	for i in range(GameState.objectives.size()):
		var obj_meta: ObjectiveData = GameState.objectives[i]
		var obj_kind := _objective_kind_for(i, str(obj_meta.kind))
		var gate_remaining := -1
		if obj_kind == "capture" or obj_kind == "secure" or obj_kind == "clear":
			gate_remaining = _objective_enemies_alive(i)
		objective_state.append({
			"kind": obj_kind,
			"description": str(obj_meta.description),
			"completed": obj_meta.is_completed(),
			"optional": obj_meta.optional,
			"gate_remaining": gate_remaining,
		})
	var local_vitals := _local_vitals()
	var local_state := str(local_vitals.get("state", "alive"))
	var revive_target := _near_downed_peer()
	var revive_name := ""
	if revive_target != -1:
		revive_name = "teammate"
		if SessionNet != null and SessionNet.players.has(revive_target):
			revive_name = str(SessionNet.players[revive_target].get("name", revive_name))
	var near_objective := _near_objective_index >= 0 and _near_objective_index < GameState.objectives.size()
	var near_kind := ""
	var near_description := ""
	var near_completed := false
	var near_gate_remaining := 0
	var near_defend_progress := 0.0
	var near_defend_duration := 8.0
	if near_objective:
		var near_obj: ObjectiveData = GameState.objectives[_near_objective_index]
		near_kind = _objective_kind_for(_near_objective_index, str(near_obj.kind))
		near_description = str(near_obj.description)
		near_completed = near_obj.is_completed()
		if near_kind == "capture" or near_kind == "secure" or near_kind == "clear":
			near_gate_remaining = _objective_enemies_alive(_near_objective_index)
		if near_kind == "defend" or near_kind == "hold":
			var near_defend := _defend_objective_state(_near_objective_index)
			near_defend_progress = float(near_defend.get("progress", 0.0))
			near_defend_duration = float(near_defend.get("duration", 8.0))
	var holding_objective := (
		near_objective
		and _objective_progress_index == _near_objective_index
		and _objective_progress_target > 0.0
	)
	var hold_percent := 0
	if holding_objective:
		hold_percent = int(clampf(_objective_progress / _objective_progress_target, 0.0, 1.0) * 100.0)
	var extraction_holding := _objective_progress_index == 999 and _objective_progress_target > 0.0
	var extraction_percent := 0
	if extraction_holding:
		extraction_percent = int(clampf(_objective_progress / _objective_progress_target, 0.0, 1.0) * 100.0)
	var defense_phase := _defense_phase if _defense_initialized else "none"
	var defense_bonus_int := _defense_bonus_percent_int()
	var defense_offer := _defense_initialized and defense_phase == "available" and _near_assault
	var assault_remaining := _assault_garrison_alive() if _assault_gate_enabled() else 0
	var prompt_state := MissionHudScript.format_prompt({
		"local_state": local_state,
		"bleedout": float(local_vitals.get("bleedout", 0.0)),
		"revive_target": revive_target,
		"revive_name": revive_name,
		"near_objective": near_objective,
		"objective_completed": near_completed,
		"objective_kind": near_kind,
		"objective_description": near_description,
		"objective_gate_remaining": near_gate_remaining,
		"defend_progress": near_defend_progress,
		"defend_duration": near_defend_duration,
		"eliminate_remaining": alive,
		"assault_remaining": assault_remaining,
		"holding_objective": holding_objective,
		"hold_percent": hold_percent,
		"near_extraction": _near_extraction,
		"can_extract": can_extract,
		"extraction_holding": extraction_holding,
		"extraction_percent": extraction_percent,
		"defense_phase": defense_phase,
		"defense_offer": defense_offer,
		"defense_wave": _defense_wave_index + 1,
		"defense_waves": _defense_waves.size(),
		"defense_remaining": _defense_wave_alive(),
		"defense_bonus_percent": defense_bonus_int,
	})
	_hud.refresh({
		"objectives": objective_state,
		"alive_enemies": alive,
		"can_extract": can_extract,
		"defense_hint": _defense_hud_hint(),
		"local_hp": int(local_vitals.get("hp", 0)),
		"local_max_hp": int(local_vitals.get("max_hp", 100)),
		"local_state": local_state,
		"local_bleedout": float(local_vitals.get("bleedout", 0.0)),
		"teammates": _hud_teammates(),
		"weapon_name": _weapon_name,
		"ammo": _ammo_in_mag,
		"magazine": _magazine_size,
		"reload_remaining": _reload_remaining,
		"fire_mode": _fire_mode,
		"reserve_ammo": _reserve_ammo if _reserve_initialised else -1,
		"stance": MissionHudScript.stance_text(_crouch_blend, _sprinting),
		"prompt": prompt_state,
	})
	_sync_hud_visibility()


func _local_peer_id() -> int:
	if is_inside_tree() and multiplayer != null:
		return multiplayer.get_unique_id()
	return 1


func _local_vitals() -> Dictionary:
	var local_pid := _local_peer_id()
	var active_merc := GameState.get_active_merc()
	var max_hp := 100
	if active_merc != null:
		max_hp = maxi(1, GameState.mission_max_hp)
	var hp := max_hp
	var state := "alive"
	var bleed := 0.0
	if _player_hp_by_peer.size() > 1 or _player_state_by_peer.size() > 1:
		hp = int(_player_hp_by_peer.get(local_pid, max_hp))
		state = str(_player_state_by_peer.get(local_pid, "alive"))
		bleed = float(_player_bleedout_by_peer.get(local_pid, 0.0))
	elif active_merc != null:
		hp = maxi(0, GameState.mission_hp)
		if GameState.mission_dead:
			state = "dead"
	elif _player_hp_by_peer.has(local_pid):
		hp = int(_player_hp_by_peer[local_pid])
		state = str(_player_state_by_peer.get(local_pid, "alive"))
		bleed = float(_player_bleedout_by_peer.get(local_pid, 0.0))
	return {"hp": hp, "max_hp": max_hp, "state": state, "bleedout": bleed}


func _hud_teammates() -> Array:
	var teammates: Array = []
	if _player_hp_by_peer.size() <= 1:
		return teammates
	var local_pid := _local_peer_id()
	var keys: Array = _player_hp_by_peer.keys()
	keys.sort()
	for key in keys:
		var pid := int(key)
		if pid == local_pid:
			continue
		var peer_name := "P%d" % pid
		if SessionNet != null and SessionNet.players.has(pid):
			peer_name = str(SessionNet.players[pid].get("name", peer_name))
		teammates.append({
			"peer_id": pid,
			"name": peer_name,
			"hp": int(_player_hp_by_peer[key]),
			"state": str(_player_state_by_peer.get(pid, "alive")),
			"bleedout": float(_player_bleedout_by_peer.get(pid, 0.0)),
		})
	return teammates


func _alive_enemy_count() -> int:
	var alive := 0
	for enemy in _enemies:
		if bool(enemy.get("alive", false)):
			alive += 1
	return alive





func _sync_network_transform(delta: float) -> void:
	if multiplayer.multiplayer_peer == null or _player == null:
		return
	if not _is_net_mode():
		return
	_net_sync_timer -= delta
	if _net_sync_timer > 0.0:
		return
	_net_sync_timer = 0.05
	rpc("_net_player_transform", multiplayer.get_unique_id(), _player.global_position, _player.rotation.y)
	if multiplayer.is_server():
		_sync_snapshot_timer -= delta
		if _sync_snapshot_timer <= 0.0:
			_sync_snapshot_timer = 2.0
			_broadcast_snapshot()


@rpc("any_peer", "unreliable_ordered")
func _net_player_transform(peer_id: int, pos: Vector3, yaw: float) -> void:
	if not is_inside_tree() or multiplayer == null:
		return
	if peer_id == multiplayer.get_unique_id():
		return
	if not _players_by_peer.has(peer_id):
		return
	var node := _players_by_peer[peer_id] as CharacterBody3D
	if node == null:
		return
	node.global_position = node.global_position.lerp(pos, 0.35)
	node.rotation.y = yaw


@rpc("any_peer", "reliable")
func _request_complete_objective(objective_id: String) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	_host_complete_objective(sender, objective_id)


func _host_complete_objective(_peer_id: int, objective_id: String) -> void:
	if not multiplayer.is_server():
		return
	for i in range(GameState.objectives.size()):
		var obj: ObjectiveData = GameState.objectives[i]
		if obj.id != objective_id:
			continue
		if obj.is_completed():
			return
		var kind := _objective_kind_for(i, str(obj.kind))
		if kind == "eliminate" and not _all_enemies_dead():
			return
		if kind == "capture" or kind == "secure" or kind == "clear":
			var remaining := _objective_enemies_alive(i)
			if kind == "capture" and remaining <= 0 and _assault_gate_enabled() and i == int(_ensure_layout().get("final_objective_index", -1)):
				remaining = _assault_garrison_alive()
			if remaining > 0:
				return
		if kind == "defend" or kind == "hold":
			var duration := maxf(1.0, float(_mission_objective_meta(i).get("duration_seconds", 8.0)))
			if float(_defend_progress.get(i, 0.0)) < duration - 0.001:
				return
		var ok := GameState.complete_objective(obj.id)
		if ok:
			_mark_objective_complete(i)
			_maybe_spawn_reinforcements()
			rpc("_apply_objective_completed", objective_id)
		return


@rpc("authority", "reliable")
func _apply_objective_completed(objective_id: String) -> void:
	for i in range(GameState.objectives.size()):
		var obj: ObjectiveData = GameState.objectives[i]
		if obj.id == objective_id:
			if not obj.is_completed():
				GameState.complete_objective(obj.id)
			_mark_objective_complete(i)
			_maybe_spawn_reinforcements()
			return


@rpc("any_peer", "reliable")
func _request_extract() -> void:
	if not multiplayer.is_server():
		return
	_host_request_extract(multiplayer.get_remote_sender_id())


func _host_request_extract(_peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	if not GameState.can_extract():
		return
	var result := GameState.extract_all(_earned_defense_bonus())
	if _is_net_mode():
		SessionNet.end_mission()
	rpc("_apply_extract_result", result)
	_apply_extract_result(result)


@rpc("authority", "reliable")
func _apply_extract_result(result: String) -> void:
	GameState.last_result = result
	GameState.mission_started = false
	_mark_leaving()
	get_tree().change_scene_to_file("res://game/src/ui/results.tscn")


@rpc("any_peer", "unreliable")
func _net_shot_fx(peer_id: int, from_pos: Vector3, end_pos: Vector3, hit_enemy: bool) -> void:
	if peer_id == multiplayer.get_unique_id():
		return
	_spawn_shot_fx(from_pos, end_pos, hit_enemy, false)


func _spawn_corpse(pos: Vector3, is_officer: bool = false, dropped_weapon_id: String = "rifle_30cal") -> Node3D:
	var corpse := Node3D.new()
	corpse.name = "Corpse"
	var ground_y := _terrain_height(pos.x, pos.z)
	corpse.position = Vector3(pos.x, ground_y + 0.84, pos.z)
	var yaw := randf() * 360.0
	corpse.rotation_degrees = Vector3(0.0, yaw, 0.0)
	add_child(corpse)

	var full_mesh := _prepared_model_mesh("soldier_officer" if is_officer else "soldier_enemy")
	if full_mesh != null:
		var model := MeshInstance3D.new()
		model.mesh = full_mesh
		corpse.add_child(model)
	else:
		var body := MeshInstance3D.new()
		var torso := BoxMesh.new()
		torso.size = Vector3(0.45, 0.7, 0.25)
		body.mesh = torso
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.35, 0.38, 0.30, 1.0)
		body.material_override = mat
		body.position = Vector3(0, 0.1, 0)
		corpse.add_child(body)

		var head := MeshInstance3D.new()
		var h := BoxMesh.new()
		h.size = Vector3(0.28, 0.24, 0.28)
		head.mesh = h
		var hmat := StandardMaterial3D.new()
		hmat.albedo_color = Color(0.25, 0.28, 0.22, 1.0)
		head.material_override = hmat
		head.position = Vector3(0, 0.6, 0)
		corpse.add_child(head)

		for sx in [-0.12, 0.12]:
			var leg := MeshInstance3D.new()
			var l := BoxMesh.new()
			l.size = Vector3(0.14, 0.55, 0.16)
			leg.mesh = l
			var lmat := StandardMaterial3D.new()
			lmat.albedo_color = Color(0.28, 0.30, 0.26, 1.0)
			leg.material_override = lmat
			leg.position = Vector3(sx, -0.45, 0)
			corpse.add_child(leg)

	var target_rot := Vector3(-7.0, yaw, 88.0)
	if is_inside_tree():
		var tween := create_tween()
		tween.tween_property(corpse, "rotation_degrees", target_rot, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.parallel().tween_property(corpse, "position:y", ground_y + 0.30, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_property(corpse, "rotation_degrees:x", -2.0, 0.12).set_trans(Tween.TRANS_SINE)
	else:
		corpse.rotation_degrees = target_rot
		corpse.position.y = ground_y + 0.30

	# A dropped rifle beside the body breaks the "stiff upright mesh toppled
	# over" read and sells the aftermath of the firefight.
	var rifle_mesh := _prepared_model_mesh(dropped_weapon_id if dropped_weapon_id != "" else "rifle_30cal")
	if rifle_mesh == null and dropped_weapon_id != "rifle_30cal":
		rifle_mesh = _prepared_model_mesh("rifle_30cal")
	if rifle_mesh != null:
		var dropped := MeshInstance3D.new()
		dropped.name = "DroppedRifle"
		dropped.mesh = rifle_mesh
		var drop_x := pos.x + randf_range(-0.65, 0.65)
		var drop_z := pos.z + randf_range(0.45, 1.0)
		dropped.position = Vector3(drop_x, _terrain_height(drop_x, drop_z) + 0.075, drop_z)
		dropped.rotation_degrees = Vector3(0.0, randf() * 360.0, 88.0)
		add_child(dropped)
	return corpse


func _impact_decal_texture(dark: bool) -> GradientTexture2D:
	var key := "dark" if dark else "dust"
	if _decal_texture_cache.has(key):
		return _decal_texture_cache[key] as GradientTexture2D
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	if dark:
		gradient.colors = PackedColorArray([
			Color(0.05, 0.045, 0.035, 0.9),
			Color(0.09, 0.075, 0.055, 0.5),
			Color(0.12, 0.10, 0.08, 0.0),
		])
	else:
		gradient.colors = PackedColorArray([
			Color(0.28, 0.25, 0.20, 0.7),
			Color(0.26, 0.23, 0.19, 0.35),
			Color(0.22, 0.20, 0.17, 0.0),
		])
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	_decal_texture_cache[key] = tex
	return tex


func _spawn_impact_decal(pos: Vector3, normal: Vector3) -> void:
	if _impact_decals.size() >= MAX_IMPACT_DECALS:
		var oldest := _impact_decals.pop_front() as Decal
		if oldest != null and is_instance_valid(oldest):
			if oldest.is_inside_tree():
				oldest.queue_free()
			else:
				oldest.free()
	var decal := Decal.new()
	decal.name = "ImpactDecal"
	decal.texture_albedo = _impact_decal_texture(true)
	decal.size = Vector3(0.34, 0.16, 0.34)
	decal.modulate = Color(0.22, 0.19, 0.16, 0.85)
	decal.albedo_mix = 0.65
	var up := normal.normalized() if normal.length() > 0.001 else Vector3.UP
	var helper := Vector3.UP if absf(up.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
	var right := helper.cross(up).normalized()
	var back := right.cross(up).normalized()
	decal.transform = Transform3D(Basis(right, up, back), pos + up * 0.03)
	add_child(decal)
	_impact_decals.append(decal)


func _register_transient(node: Node3D, life: float, kind: String, extra: Dictionary = {}) -> void:
	if node == null:
		return
	if _transient_fx.size() >= MAX_TRANSIENT_FX:
		var oldest: Dictionary = _transient_fx.pop_front()
		var old_node := oldest.get("node") as Node3D
		if old_node != null and is_instance_valid(old_node):
			if old_node.is_inside_tree():
				old_node.queue_free()
			else:
				old_node.free()
	var entry := {"node": node, "age": 0.0, "life": maxf(0.02, life), "kind": kind, "base_scale": 1.0}
	for key in extra.keys():
		entry[key] = extra[key]
	_transient_fx.append(entry)


func _update_transient_fx(delta: float) -> void:
	var i := 0
	while i < _transient_fx.size():
		var fx: Dictionary = _transient_fx[i]
		fx["age"] = float(fx.get("age", 0.0)) + maxf(0.0, delta)
		_transient_fx[i] = fx
		var node := fx.get("node") as Node3D
		var life := maxf(0.02, float(fx.get("life", 0.2)))
		if node == null or not is_instance_valid(node) or float(fx["age"]) >= life:
			if node != null and is_instance_valid(node):
				if node.is_inside_tree():
					node.queue_free()
				else:
					node.free()
			_transient_fx.remove_at(i)
			continue
		var t := clampf(float(fx["age"]) / life, 0.0, 1.0)
		var kind := str(fx.get("kind", ""))
		var base_scale := float(fx.get("base_scale", 1.0))
		if kind == "dust":
			node.scale = Vector3.ONE * base_scale * (1.0 + t * 1.9)
		elif kind == "spark":
			node.scale = Vector3.ONE * maxf(0.05, 1.0 - t * 0.85)
		elif kind == "tracer":
			node.scale = Vector3(1.0, 1.0, maxf(0.1, 1.0 - t * 0.6))
		i += 1


func _spawn_impact_fx(pos: Vector3, enemy_hit: bool, normal: Vector3 = Vector3.UP, zone: String = "") -> void:
	var up := normal.normalized() if normal.length() > 0.001 else Vector3.UP
	var dust_col := Color(0.46, 0.42, 0.34, 0.62) if not enemy_hit else Color(0.50, 0.46, 0.38, 0.55)
	if enemy_hit and zone == "head":
		dust_col = Color(0.62, 0.48, 0.34, 0.62)
	var puff := MeshInstance3D.new()
	puff.name = "ImpactDust"
	var puff_mesh := _smoke_particle_mesh(0.34, dust_col, 0.62)
	puff.mesh = puff_mesh
	puff.position = pos + up * 0.05
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(puff)
	_register_transient(puff, 0.42, "dust", {"base_scale": 1.0})
	var head_accent := enemy_hit and zone == "head"
	if not enemy_hit or head_accent:
		var spark := MeshInstance3D.new()
		spark.name = "ImpactSpark"
		var spark_box := BoxMesh.new()
		spark_box.size = Vector3(0.06, 0.06, 0.06) if head_accent else Vector3(0.045, 0.045, 0.045)
		spark.mesh = spark_box
		var spark_mat := StandardMaterial3D.new()
		spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		spark_mat.albedo_color = Color(1.0, 0.86, 0.42, 1.0) if head_accent else Color(1.0, 0.72, 0.32, 1.0)
		spark_mat.emission_enabled = true
		spark_mat.emission = Color(1.0, 0.78, 0.28, 1.0) if head_accent else Color(1.0, 0.62, 0.24, 1.0)
		spark_mat.emission_energy_multiplier = 2.2 if head_accent else 1.6
		spark.material_override = spark_mat
		spark.position = pos + up * 0.06
		add_child(spark)
		_register_transient(spark, 0.12 if head_accent else 0.09, "spark")
		if not enemy_hit:
			_spawn_impact_decal(pos, up)
	var on_ground := pos.y <= _terrain_height(pos.x, pos.z) + 0.4
	var variant_index := int(absf(pos.x * 13.7 + pos.z * 7.3 + pos.y * 3.1))
	_play_audio_at(AudioRules.impact_sound(enemy_hit, on_ground, variant_index), pos, 0.0)


func _spawn_death_marker(pos: Vector3, enemy_name: String) -> void:
	var marker := Node3D.new()
	marker.position = Vector3(pos.x, _terrain_height(pos.x, pos.z) + 0.05, pos.z)
	add_child(marker)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.8, 0.08, 0.25)
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.25, 0.25, 0.25, 1.0)
	mesh.material_override = mat
	marker.add_child(mesh)
	var cross := MeshInstance3D.new()
	var cbox := BoxMesh.new()
	cbox.size = Vector3(0.25, 0.08, 0.8)
	cross.mesh = cbox
	cross.material_override = mat
	marker.add_child(cross)
	var label := Label3D.new()
	label.text = "Downed: %s" % enemy_name
	label.position = Vector3(0, 0.5, 0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color(0.9, 0.8, 0.7, 1.0)
	marker.add_child(label)


func _spawn_casing() -> void:
	if _camera == null or not is_inside_tree():
		return
	var casing := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.03, 0.03, 0.06)
	casing.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.75, 0.35, 1.0)
	casing.material_override = mat
	var start := _camera.global_position + (-_camera.global_transform.basis.z * 0.6) + (_camera.global_transform.basis.x * 0.2) + (-_camera.global_transform.basis.y * 0.1)
	add_child(casing)
	casing.global_position = start
	casing.rotation = Vector3(randf() * 3.0, randf() * 3.0, randf() * 3.0)
	var end := start + (_camera.global_transform.basis.x * randf_range(0.2, 0.35)) + Vector3(0, -0.5, 0) + (-_camera.global_transform.basis.z * randf_range(-0.05, 0.05))
	var casing_ground_y := _terrain_height(end.x, end.z) + 0.04
	var ground_pos := Vector3(end.x, casing_ground_y, end.z)
	var tw := create_tween()
	tw.tween_property(casing, "global_position", ground_pos, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(casing, "rotation", casing.rotation + Vector3(randf_range(4.0, 8.0), randf_range(2.0, 6.0), 0.0), 0.5)
	tw.tween_property(casing, "global_position:y", casing_ground_y + 0.12, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(casing, "global_position:y", casing_ground_y, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_interval(2.0)
	tw.tween_callback(casing.queue_free)


func _spawn_muzzle_puff(pos: Vector3) -> void:
	var puff := MeshInstance3D.new()
	puff.name = "MuzzleSmoke"
	puff.mesh = _smoke_particle_mesh(0.42, Color(0.66, 0.64, 0.60, 0.55), 0.55)
	puff.position = pos
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(puff)
	_register_transient(puff, 0.28, "dust", {"base_scale": 0.8})


func _spawn_shot_fx(from_pos: Vector3, end_pos: Vector3, _hit_enemy: bool, is_local: bool) -> void:
	if not is_local:
		_spawn_muzzle_puff(from_pos)
	# Thin, short-lived unshaded tracer streak for readability without neon.
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "Tracer"
	var box := BoxMesh.new()
	var length := maxf(0.2, from_pos.distance_to(end_pos))
	box.size = Vector3(0.034, 0.034, length)
	mesh_instance.mesh = box
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.94, 0.84, 0.55, 0.74) if is_local else Color(0.66, 0.82, 0.94, 0.78)
	mat.vertex_color_use_as_albedo = false
	mesh_instance.material_override = mat
	add_child(mesh_instance)
	var mid := (from_pos + end_pos) * 0.5
	mesh_instance.position = mid
	var tracer_dir := end_pos - from_pos
	if tracer_dir.length() > 0.01:
		var up_axis := Vector3.UP if absf(tracer_dir.normalized().y) < 0.98 else Vector3.RIGHT
		mesh_instance.transform = Transform3D(Basis.looking_at(tracer_dir.normalized(), up_axis), mid)
	_register_transient(mesh_instance, 0.065, "tracer")


func _ambient_battle_seed() -> int:
	var mission_id := str(_mission_def.get("id", "wwii_patrol"))
	var era := "wwii"
	if GameState.active_contract != null:
		era = str(GameState.active_contract.era)
	var text := mission_id + "|" + era
	var h := 2166136261
	for i in range(text.length()):
		h = ((h ^ text.unicode_at(i)) * 16777619) & 0x7fffffff
	return h


func _build_ambient_battle_plan() -> Array:
	_ambient_battle_plan.clear()
	_ambient_battle_index = 0
	_ambient_battle_time = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = _ambient_battle_seed()
	var t := 2.6
	var wall_dist := _map_half_extent
	for i in range(AMBIENT_BATTLE_EVENT_COUNT):
		t += rng.randf_range(2.8, 6.2)
		var kind := "shell" if i % 3 == 0 else ("tracer" if i % 3 == 1 else "flash")
		_ambient_battle_plan.append({
			"t": t,
			"angle": rng.randf_range(0.0, TAU),
			"dist": wall_dist + rng.randf_range(36.0, 150.0),
			"y": rng.randf_range(0.8, 3.4),
			"kind": kind,
			"scale": rng.randf_range(1.8, 3.2),
			"yaw": rng.randf_range(0.0, TAU),
		})
	_ambient_battle_cycle = t + 6.0
	return _ambient_battle_plan


func _spawn_ambient_battle_event(event: Dictionary) -> Node3D:
	if _ambient_fx.size() >= AMBIENT_FX_CAP:
		return null
	var kind := str(event.get("kind", "flash"))
	var scale_v := float(event.get("scale", 1.0))
	var angle := float(event.get("angle", 0.0))
	var dist := float(event.get("dist", 78.0))
	var root := Node3D.new()
	root.name = "AmbientBattle_%s" % kind
	var world_x := sin(angle) * dist
	var world_z := cos(angle) * dist
	root.position = Vector3(world_x, _outer_terrain_height(world_x, world_z) + float(event.get("y", 1.2)), world_z)
	root.rotation.y = float(event.get("yaw", 0.0))
	add_child(root)

	var fx_scale := clampf(_map_half_extent / 160.0, 1.0, 3.0)
	var base_color := Color(1.0, 0.72, 0.40, 0.0)
	if kind == "shell":
		base_color = Color(1.0, 0.62, 0.30, 0.0)
	elif kind == "tracer":
		base_color = Color(1.0, 0.80, 0.48, 0.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = _load_texture("smoke_puff")
	mat.albedo_color = Color(base_color.r, base_color.g, base_color.b, 0.0)
	var flash_mesh := MeshInstance3D.new()
	flash_mesh.name = "Flash"
	var quad := QuadMesh.new()
	var base_size := 2.4 * scale_v * fx_scale * (1.8 if kind == "shell" else 1.0)
	quad.size = Vector2(base_size, base_size)
	flash_mesh.mesh = quad
	flash_mesh.material_override = mat
	flash_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flash_mesh.position = Vector3(0.0, 1.0, 0.0)
	root.add_child(flash_mesh)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.68, 0.38, 1.0) if kind == "shell" else Color(1.0, 0.78, 0.48, 1.0)
	light.omni_range = (28.0 if kind == "shell" else 14.0) * scale_v * fx_scale
	light.light_energy = 0.0
	light.omni_attenuation = 1.4
	light.shadow_enabled = false
	light.light_volumetric_fog_energy = 2.0
	light.position = Vector3(0.0, 1.4, 0.0)
	root.add_child(light)

	var streak: MeshInstance3D = null
	if kind == "tracer":
		streak = MeshInstance3D.new()
		streak.name = "Streak"
		var streak_mat := StandardMaterial3D.new()
		streak_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		streak_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		streak_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		streak_mat.albedo_color = Color(1.0, 0.78, 0.45, 0.0)
		var sq := QuadMesh.new()
		sq.size = Vector2(0.18 * scale_v * fx_scale, 3.4 * scale_v * fx_scale)
		streak.mesh = sq
		streak.material_override = streak_mat
		streak.position = Vector3(0.0, 2.4, 0.0)
		streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(streak)

	var smoke_mesh: MeshInstance3D = null
	var smoke_mat: StandardMaterial3D = null
	if kind == "shell":
		smoke_mesh = MeshInstance3D.new()
		smoke_mesh.name = "ShellSmoke"
		var sq_smoke := QuadMesh.new()
		sq_smoke.size = Vector2(3.6 * scale_v * fx_scale, 3.6 * scale_v * fx_scale)
		smoke_mesh.mesh = sq_smoke
		smoke_mat = StandardMaterial3D.new()
		smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smoke_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		smoke_mat.billboard_keep_scale = true
		smoke_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		smoke_mat.albedo_texture = _load_texture("smoke_puff")
		smoke_mat.albedo_color = Color(0.42, 0.40, 0.37, 0.0)
		smoke_mesh.material_override = smoke_mat
		smoke_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smoke_mesh.position = Vector3(0.0, 1.7, 0.0)
		root.add_child(smoke_mesh)

	var entry := {
		"node": root,
		"light": light,
		"mesh": flash_mesh,
		"material": mat,
		"streak": streak,
		"smoke": smoke_mesh,
		"smoke_material": smoke_mat,
		"age": 0.0,
		"life": 3.6 if kind == "shell" else (0.5 if kind == "tracer" else 0.24),
		"kind": kind,
		"scale": scale_v,
		"base_color": base_color,
		"peak_energy": (7.0 if kind == "shell" else 2.4) * scale_v,
	}
	_ambient_fx.append(entry)
	var variant := _ambient_events_fired % 2
	_ambient_events_fired += 1
	if kind == "shell":
		_play_audio_at("event_artillery_%d" % (variant + 1), root.position, 0.0)
	else:
		_play_audio_at("event_remote_gunfire_%d" % (variant + 1), root.position, 0.0)
	return root


func _update_ambient_fx(delta: float) -> void:
	var i := 0
	while i < _ambient_fx.size():
		var fx: Dictionary = _ambient_fx[i]
		fx["age"] = float(fx.get("age", 0.0)) + maxf(0.0, delta)
		_ambient_fx[i] = fx
		var node := fx.get("node") as Node3D
		var life := maxf(0.05, float(fx.get("life", 0.3)))
		if node == null or not is_instance_valid(node) or float(fx["age"]) >= life:
			if node != null and is_instance_valid(node):
				if node.is_inside_tree():
					node.queue_free()
				else:
					node.free()
			_ambient_fx.remove_at(i)
			continue
		var t := clampf(float(fx["age"]) / life, 0.0, 1.0)
		var fade := sin(clampf(t, 0.0, 1.0) * PI)
		var kind := str(fx.get("kind", "flash"))
		var light := fx.get("light") as OmniLight3D
		if light != null:
			light.light_energy = float(fx.get("peak_energy", 2.0)) * fade
		var mat := fx.get("material") as StandardMaterial3D
		var base_color: Color = fx.get("base_color", Color(1.0, 0.75, 0.42, 1.0))
		var mesh := fx.get("mesh") as MeshInstance3D
		if kind == "shell" and mesh != null:
			mesh.scale = Vector3.ONE * (1.0 + t * 2.4)
			mesh.position.y = 1.0 + t * 2.8
			if t > 0.12:
				base_color = Color(0.62, 0.60, 0.56, 0.0)
				fx["base_color"] = base_color
		elif kind == "tracer":
			var streak := fx.get("streak") as MeshInstance3D
			if streak != null:
				streak.position.y += delta * 14.0
				var streak_mat := streak.material_override as StandardMaterial3D
				if streak_mat != null:
					streak_mat.albedo_color = Color(1.0, 0.78, 0.45, clampf(0.75 * (1.0 - t), 0.0, 0.75))
				if light != null:
					light.position.y = streak.position.y
					light.light_energy = float(fx.get("peak_energy", 2.0)) * (1.0 - t)
		if mat != null:
			var alpha := 0.0
			if kind == "shell":
				alpha = 0.78 * (1.0 - t)
			elif kind == "flash":
				alpha = 0.85 * fade
			mat.albedo_color = Color(base_color.r, base_color.g, base_color.b, clampf(alpha, 0.0, 0.9))
		if kind == "shell":
			var smoke := fx.get("smoke") as MeshInstance3D
			var smoke_mat := fx.get("smoke_material") as StandardMaterial3D
			if smoke != null:
				smoke.position.y = 1.7 + t * 5.2
				smoke.scale = Vector3.ONE * (0.85 + t * 1.7)
			if smoke_mat != null:
				var smoke_alpha := clampf(sin(t * PI) * 0.55, 0.0, 0.6)
				smoke_mat.albedo_color = Color(0.42, 0.40, 0.37, smoke_alpha)
		i += 1


func _update_ambient_battle(delta: float) -> void:
	if _ambient_battle_plan.is_empty():
		_build_ambient_battle_plan()
	_update_ambient_fx(delta)
	_ambient_battle_time += maxf(0.0, delta)
	while _ambient_battle_index < _ambient_battle_plan.size() and _ambient_battle_time >= float(_ambient_battle_plan[_ambient_battle_index].get("t", 0.0)):
		var event: Dictionary = _ambient_battle_plan[_ambient_battle_index]
		_ambient_battle_index += 1
		if _ambient_fx.size() < AMBIENT_FX_CAP:
			_spawn_ambient_battle_event(event)
	if _ambient_battle_index >= _ambient_battle_plan.size() and _ambient_battle_time >= _ambient_battle_cycle:
		_ambient_battle_time = 0.0
		_ambient_battle_index = 0


func _audio() -> Node:
	var loop := Engine.get_main_loop()
	var tree := loop as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("AudioManager")


func _play_audio(sound_name: String, volume_db: float = 0.0) -> void:
	var manager := _audio()
	if manager == null:
		return
	manager.call("play", sound_name, {"volume_db": volume_db})


func _play_audio_at(sound_name: String, pos: Vector3, volume_db: float = 0.0) -> void:
	var manager := _audio()
	if manager == null:
		return
	manager.call("play_3d", sound_name, pos, {"volume_db": volume_db})


func _stop_mission_audio() -> void:
	var manager := _audio()
	if manager == null:
		return
	if manager.has_method("set_music_state"):
		manager.call("set_music_state", "debrief", true)
	if manager.has_method("stop_ambient"):
		manager.call("stop_ambient")


func _setup_audio() -> void:
	_play_audio("briefing_cue")
	_update_mission_audio(0.0)


func _subtitles_enabled() -> bool:
	var settings := GameState.runtime_settings()
	return bool(settings.get("subtitles", true))


func _radio_message(text_value: String, color: Color = Color(0.90, 0.89, 0.82, 0.95)) -> void:
	_play_audio("radio_beep")
	if not _subtitles_enabled():
		return
	if _hud != null and _hud.has_method("push_event"):
		_hud.push_event("RADIO: %s" % text_value, color)


func _play_footstep_audio() -> void:
	if _player == null:
		return
	var sound := AudioRules.footstep_sound(_player_is_crouched(), _sprinting, _footstep_variant)
	_footstep_variant += 1
	var pos := _player.global_position if _player.is_inside_tree() else _player.position
	_play_audio_at(sound, pos)


func _update_mission_audio(delta: float) -> void:
	_combat_audio_timer = maxf(0.0, _combat_audio_timer - delta)
	var manager := _audio()
	if manager == null:
		return
	var weather := _current_weather()
	var rain := clampf(float(weather.get("rain_amount", 0.0)) / 360.0, 0.0, 1.0)
	var wetness := _weather_wetness()
	var defense_active := _defense_initialized and _defense_phase == "active"
	var extract_ready := false
	for obj in GameState.objectives:
		if obj.kind == "extract" and not obj.is_completed():
			extract_ready = _near_extraction or _defense_completed or _defense_phase == "repelled"
			break
	var music_state := "travel"
	if _leaving:
		music_state = "debrief"
	elif defense_active:
		music_state = "defense"
	elif _combat_audio_timer > 0.0:
		music_state = "combat"
	elif extract_ready:
		music_state = "extract"
	elif _briefing_active:
		music_state = "briefing"
	if manager.has_method("set_music_state"):
		manager.call("set_music_state", music_state, false)
	var battle := 0.25 + 0.55 * clampf(_combat_audio_timer / 4.0, 0.0, 1.0)
	if defense_active:
		battle = 1.0
	var fire_amount := 0.35 if str(weather.get("id", "")) == "dusk_ember" else 0.2
	if manager.has_method("update_ambient"):
		manager.call("update_ambient", {
			"wind": 0.6 + 0.25 * wetness,
			"rain": rain,
			"mud": 0.25 + 0.55 * wetness,
			"fire": fire_amount,
			"artillery": 0.55 if _combat_audio_timer > 0.0 or defense_active else 0.32,
			"battle": battle,
		}, false)


func _update_weather_fx(delta: float) -> void:
	if _weather_rain != null and _camera != null:
		var cam := _node_world_pos(_camera)
		_weather_rain.position = Vector3(cam.x, cam.y + 6.0, cam.z)
	if _weather_dust != null and _player != null:
		var dp := _node_world_pos(_player)
		_weather_dust.position = Vector3(dp.x, dp.y + 5.0, dp.z)
	if _weather_mist != null and _player != null:
		var p := _node_world_pos(_player)
		_weather_mist.position = Vector3(p.x, _terrain_height(p.x, p.z) + 0.8, p.z)
	if _weather_leaves != null and _player != null:
		var lp := _node_world_pos(_player)
		_weather_leaves.position = Vector3(lp.x, lp.y + 2.6, lp.z)
	if _player != null and not _flicker_lights.is_empty():
		var player_pos: Vector3 = _player.position
		if _player.is_inside_tree():
			player_pos = _player.global_position
		var moved := Vector2(player_pos.x - _light_visibility_pos.x, player_pos.z - _light_visibility_pos.z).length()
		_light_visibility_timer = maxf(0.0, _light_visibility_timer - maxf(0.0, delta))
		if _light_visibility_timer <= 0.0 or moved > 10.0:
			_light_visibility_timer = 0.2
			_light_visibility_pos = player_pos
			for item in _flicker_lights:
				var light := item.get("light") as Light3D
				if light == null or not is_instance_valid(light):
					continue
				var light_range := float(item.get("range", 9.0))
				var cull_radius := maxf(LIGHT_CULL_MIN_RADIUS, light_range * 4.2)
				var light_pos: Vector3 = light.position
				if light.is_inside_tree():
					light_pos = light.global_position
				var flat_dist := Vector2(light_pos.x - player_pos.x, light_pos.z - player_pos.z).length()
				light.visible = flat_dist <= cull_radius
	for item in _flicker_lights:
		if bool(item.get("steady", false)):
			continue
		var light_node := item.get("light") as Light3D
		if light_node == null or not is_instance_valid(light_node) or not light_node.visible:
			continue
		var phase := float(item.get("phase", 0.0))
		var speed := float(item.get("speed", 8.5))
		var base_energy := float(item.get("base_energy", 0.6))
		var flicker := 0.9 + 0.07 * sin(_world_anim_t * speed + phase) + 0.035 * sin(_world_anim_t * speed * 2.3 + phase * 1.9)
		light_node.light_energy = base_energy * clampf(flicker, 0.78, 1.02)


func _rigged_foregrip_offset(gun_id: String) -> float:
	match gun_id:
		"mg_browning":
			return 0.31
		"shotgun_12ga":
			return 0.27
		"pistol_1911":
			return 0.06
		_:
			return 0.24


func _pose_character_rig(root: Node3D, torso: Node3D, legs: Variant, arms: Variant, gun: Node3D, gun_base: Vector3, leg_base_y: float, root_base_y: float, anim_t: float, speed: float, hit_t: float, recoil: float, aim: float = 0.0, delta: float = 0.0, stride_distance: float = -1.0) -> void:
	var aim_blend := clampf(aim, 0.0, 1.0)
	if root != null and bool(root.get_meta("rigged_character", false)):
		_pose_rigged_character(root, gun, gun_base, root_base_y, anim_t, speed, hit_t, recoil, aim_blend, delta, stride_distance)
		return
	var move_blend := clampf(speed / 2.2, 0.0, 1.0)
	var phase := anim_t * 8.0
	var stride := 0.52 * move_blend
	var leg_l: Node3D = null
	var leg_r: Node3D = null
	if legs is Array and (legs as Array).size() >= 2:
		leg_l = (legs as Array)[0] as Node3D
		leg_r = (legs as Array)[1] as Node3D
	if leg_l != null:
		leg_l.rotation.x = sin(phase) * stride
		leg_l.position.y = leg_base_y + maxf(0.0, sin(phase)) * 0.035 * move_blend
	if leg_r != null:
		leg_r.rotation.x = -sin(phase) * stride
		leg_r.position.y = leg_base_y + maxf(0.0, -sin(phase)) * 0.035 * move_blend
	var flinch := clampf(hit_t / 0.18, 0.0, 1.0)
	if root != null:
		var breathe := sin(anim_t * 1.7) * 0.008 * (1.0 - move_blend * 0.6)
		root.position.y = root_base_y + absf(sin(phase)) * 0.035 * move_blend + breathe
		root.rotation.x = deg_to_rad(3.0) * move_blend - flinch * 0.22 + aim_blend * 0.05
		root.rotation.z = sin(phase * 0.5) * 0.025 * move_blend
	if torso != null:
		torso.rotation.x = lerpf(torso.rotation.x, deg_to_rad(4.0) * move_blend - flinch * 0.16 - aim_blend * 0.08, 0.4)
		torso.rotation.z = sin(phase) * 0.035 * move_blend
		torso.position.z = -flinch * 0.03
	var arm_swing := 0.10 * move_blend
	if arms is Array and (arms as Array).size() >= 2:
		var arm_l := (arms as Array)[0] as Node3D
		var arm_r := (arms as Array)[1] as Node3D
		if arm_l != null:
			arm_l.rotation.x = -arm_swing * sin(phase) + sin(anim_t * 1.5) * 0.01 - aim_blend * 0.35
			arm_l.rotation.z = 0.04 + flinch * 0.12
		if arm_r != null:
			arm_r.rotation.x = arm_swing * sin(phase) - recoil * 0.22 + cos(anim_t * 1.4) * 0.008 - aim_blend * 0.40
			arm_r.rotation.z = -0.05 - flinch * 0.10
	if gun != null:
		gun.position = gun_base + Vector3(-0.10 * aim_blend, sin(anim_t * 1.7 + 0.6) * 0.006 + 0.04 * aim_blend, -recoil * 0.10 - 0.04 * aim_blend)
		gun.rotation_degrees = Vector3(-recoil * 6.0 - flinch * 4.0 - aim_blend * 8.0, 180.0, 0.0)


func _pose_rigged_character(root: Node3D, gun: Node3D, gun_base: Vector3, root_base_y: float, anim_t: float, speed: float, hit_t: float, recoil: float, aim: float = 0.0, delta: float = 0.0, stride_distance: float = -1.0) -> void:
	var aim_blend := clampf(aim, 0.0, 1.0)
	var move_blend := clampf(speed / 2.6, 0.0, 1.0)
	var flinch := clampf(hit_t / 0.18, 0.0, 1.0)
	var actor := root.get_meta("character_actor") as CharacterActor
	var phase := anim_t * 8.0
	if actor != null and actor.is_valid_actor() and delta > 0.0 and stride_distance >= 0.0:
		phase = actor.get_stride_distance() * 3.7
	if actor != null and actor.is_valid_actor():
		if delta > 0.0 and stride_distance >= 0.0:
			actor.advance_locomotion(delta, speed, stride_distance)
		else:
			actor.pose_locomotion(anim_t, speed)
		# Rigs are authored facing +Z and carrying the weapon in the right hand.
		# Keep the weapon body-relative and solve both arms to its grips so hand
		# swing in the walk/run clips cannot fling or flicker the firearm.
		var low_pos := Vector3(-0.16, 0.42, 0.15)
		var aim_pos := Vector3(-0.13, 0.58, 0.22)
		var base_pos := low_pos.lerp(aim_pos, aim_blend)
		var breathe := sin(anim_t * 1.7 + 0.6) * 0.003 * (1.0 - move_blend * 0.55)
		var kick_z := -recoil * 0.07 - flinch * 0.025 * (1.0 - aim_blend * 0.3)
		gun.position = base_pos + Vector3(0.0, breathe - flinch * 0.015, kick_z)
		gun.rotation_degrees = Vector3(
			lerpf(-13.0, 1.0, aim_blend) - recoil * 5.0 - flinch * 4.0,
			180.0 + lerpf(-5.0, 0.0, aim_blend),
			0.0
		)
		var foregrip := float(gun.get_meta("foregrip_offset", _rigged_foregrip_offset(str(gun.get_meta("gun_id", "")))))
		var right_grip := gun.position + gun.transform.basis * Vector3(0.0, -0.02, 0.01)
		var left_grip := gun.position + gun.transform.basis * Vector3(0.0, -0.015, -foregrip)
		actor.apply_weapon_hold(
			root,
			right_grip,
			left_grip,
			Vector3(-0.85, -0.45, -0.15),
			Vector3(0.85, -0.45, -0.15)
		)
	var breathe2 := sin(anim_t * 1.7) * 0.006 * (1.0 - move_blend * 0.6)
	root.position.y = root_base_y + absf(sin(phase)) * 0.03 * move_blend + breathe2
	root.rotation.x = deg_to_rad(2.5) * move_blend - flinch * 0.20 + aim_blend * 0.05
	root.rotation.z = sin(phase * 0.5) * 0.02 * move_blend
	if gun != null and (actor == null or not actor.is_valid_actor()):
		gun.position = gun_base + Vector3(-0.10 * aim_blend, sin(anim_t * 1.7 + 0.6) * 0.006 + 0.05 * aim_blend, -recoil * 0.10 - 0.05 * aim_blend)
		gun.rotation_degrees = Vector3(-recoil * 6.0 - flinch * 4.0 - aim_blend * 9.0, 180.0, 0.0)


func _on_session_error(message: String) -> void:
	# Host disconnect / transport failure: return to hub (mission state remains local-only for now).
	push_warning("Session error: %s" % message)
	GameState.last_result = "aborted"
	GameState.mission_started = false
	_mark_leaving()
	get_tree().change_scene_to_file("res://game/src/ui/hub.tscn")


func _add_box(pos: Vector3, size: Vector3, color: Color, with_collision: bool) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	add_child(body)
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	var mat := _shared_material(color, 0.95)
	mesh_instance.material_override = mat
	body.add_child(mesh_instance)
	if with_collision:
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		body.add_child(col)


func _add_prop(model_name: String, ground_pos: Vector3, size: Vector3, yaw_deg: float = 0.0, color: Color = Color(0.38, 0.34, 0.28, 1.0), with_collision: bool = true, scale_v: Vector3 = Vector3.ONE) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = Vector3(ground_pos.x, ground_pos.y + _terrain_height(ground_pos.x, ground_pos.z), ground_pos.z)
	body.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	add_child(body)
	var mesh := _prepared_model_mesh(model_name)
	var prop_visibility := PROP_VISIBILITY_RANGE
	if maxf(size.x, maxf(size.y, size.z)) >= 2.2:
		prop_visibility = STRUCTURE_VISIBILITY_RANGE
	if mesh != null:
		var inst := MeshInstance3D.new()
		inst.mesh = mesh
		inst.scale = scale_v
		inst.visibility_range_end = prop_visibility
		if maxf(size.x, maxf(size.y, size.z)) < 0.9:
			inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(inst)
	else:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mi.material_override = mat
		mi.position = Vector3(0.0, size.y * 0.5, 0.0)
		mi.visibility_range_end = prop_visibility
		body.add_child(mi)
	if with_collision:
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		col.position = Vector3(0.0, size.y * 0.5, 0.0)
		body.add_child(col)
	return body

func _add_liveliness_ground_patch(center: Vector3, footprint: float, yaw_deg: float, id: String) -> void:
	var radii := Vector2(footprint * 0.82, footprint * 0.64)
	var patch := MeshInstance3D.new()
	patch.name = "ClusterGround_%s" % id
	patch.mesh = _conform_ellipse_mesh(center, radii, yaw_deg, 0.017, 16, 2)
	var base_color := Color(0.33, 0.29, 0.22, 1.0)
	if not _world_palette.is_empty() and _world_palette.has("ground_color"):
		base_color = (_world_palette["ground_color"] as Color).lerp(Color(0.30, 0.26, 0.19, 1.0), 0.52)
	patch.material_override = _ground_patch_material("ground_dirt", base_color)
	patch.position = Vector3(center.x, 0.0, center.z)
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	patch.visibility_range_end = LivelinessRules.CLUSTER_VISIBILITY_RANGE
	_liveliness_root.add_child(patch)


func _liveliness_triangle_count(mesh: Mesh) -> int:
	if mesh == null:
		return 0
	var tris := 0
	for surf in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(surf)
		if arrays.size() <= Mesh.ARRAY_INDEX:
			continue
		var indices: Variant = arrays[Mesh.ARRAY_INDEX]
		if indices is PackedInt32Array:
			tris += (indices as PackedInt32Array).size() / 3
	return tris


func _liveliness_mesh_from_builder(builder: Variant) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for raw_surf in builder.finalize_surfaces():
		var surf: Dictionary = raw_surf
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = surf.get("verts", PackedVector3Array())
		arrays[Mesh.ARRAY_NORMAL] = surf.get("normals", PackedVector3Array())
		arrays[Mesh.ARRAY_TEX_UV] = surf.get("uvs", PackedVector2Array())
		arrays[Mesh.ARRAY_INDEX] = surf.get("indices", PackedInt32Array())
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mat := _triplanar_environment_material(
			str(surf.get("kind", "wood")),
			surf.get("color", Color(0.4, 0.35, 0.27, 1.0)) as Color,
			0.55,
			float(surf.get("roughness", 0.92)),
			float(surf.get("metallic", 0.0)),
			0.85,
			0.26
		)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	return mesh


func _liveliness_anchor_allowed(layout: Dictionary, zones: Array, used: Dictionary, terrain: TerrainHeight, x: float, z: float, footprint: float) -> bool:
	var half := float(layout.get("half_extent", _map_half_extent))
	if absf(x) > half - 10.0 or absf(z) > half - 10.0:
		return false
	if terrain.slope_degrees_at(x, z, 1.5) > 18.0:
		return false
	if _road_clearance(Vector3(x, 0.0, z), layout) < footprint + 1.35:
		return false
	if _inside_pond(x, z, footprint + 0.8, layout):
		return false
	if _creek_distance(x, z, layout) < footprint + 2.4:
		return false
	if _placement_blocked(Vector3(x, 0.0, z), zones, footprint + 0.35):
		return false
	if not _rural_grid_free(used, x, z, footprint + 0.75):
		return false
	_rural_grid_add(used, x, z, footprint + 0.75)
	return true


func _place_liveliness_cluster(id: String, kind: String, index: int, x: float, z: float, yaw_deg: float, footprint: float) -> Variant:
	var terrain := _ensure_terrain()
	var anchor_y := terrain.height_at(x, z)
	var builder = MapLivelinessBuilderScript.new()
	builder.setup(terrain, Vector3(x, anchor_y, z), deg_to_rad(yaw_deg), index)
	builder.build_kind(kind)
	var mesh := _liveliness_mesh_from_builder(builder)
	if mesh.get_surface_count() <= 0:
		return null
	var body := StaticBody3D.new()
	body.name = "LivelyCluster_%s" % id
	body.position = Vector3(x, anchor_y, z)
	body.rotation.y = deg_to_rad(yaw_deg)
	body.collision_layer = 1
	body.collision_mask = 1
	_liveliness_root.add_child(body)
	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = "ClusterMesh"
	mesh_inst.mesh = mesh
	mesh_inst.visibility_range_end = LivelinessRules.CLUSTER_VISIBILITY_RANGE
	body.add_child(mesh_inst)
	_add_liveliness_ground_patch(Vector3(x, 0.0, z), footprint, yaw_deg, id)
	for raw_col in builder.colliders:
		if typeof(raw_col) != TYPE_DICTIONARY:
			continue
		var col_def: Dictionary = raw_col
		var col := CollisionShape3D.new()
		if str(col_def.get("shape", "box")) == "cyl":
			var cyl := CylinderShape3D.new()
			cyl.radius = float(col_def.get("radius", 0.5))
			cyl.height = float(col_def.get("height", 1.0))
			col.shape = cyl
		else:
			var box := BoxShape3D.new()
			box.size = col_def.get("size", Vector3.ONE) as Vector3
			col.shape = box
		col.position = col_def.get("pos", Vector3.ZERO) as Vector3
		col.rotation.y = float(col_def.get("yaw", 0.0))
		body.add_child(col)
	var record := {
		"id": id,
		"kind": kind,
		"body": body,
		"mesh": mesh_inst,
		"anchor": Vector3(x, anchor_y, z),
		"yaw": yaw_deg,
		"footprint": footprint,
		"surface_count": mesh.get_surface_count(),
		"triangles": _liveliness_triangle_count(mesh),
		"collider_count": builder.colliders.size(),
	}
	_liveliness_clusters.append(record)
	_liveliness_zones.append([Vector3(x, 0.0, z), footprint + 0.45])
	return builder


func _liveliness_observer_pos() -> Vector3:
	if _player != null and is_instance_valid(_player):
		return _player.global_position if _player.is_inside_tree() else _player.position
	if _camera != null and is_instance_valid(_camera):
		return _camera.global_position if _camera.is_inside_tree() else _camera.position
	return Vector3.ZERO


func _liveliness_faction_for_pos(x: float, z: float) -> String:
	if z < 0.0:
		return "enemy"
	return "allies"


func _attach_liveliness_soldier(parent: Node3D, faction: String, local_pos: Vector3, gun_id: String, name_suffix: String) -> Node3D:
	var root := Node3D.new()
	root.name = "LivelinessSoldier_%s" % name_suffix
	root.position = local_pos
	parent.add_child(root)
	var ally := faction == "allies"
	var model_name := "soldier_ally" if ally else "soldier_enemy"
	var mesh := _prepared_model_mesh(model_name)
	if mesh != null:
		var mi := MeshInstance3D.new()
		mi.name = "Soldier"
		mi.mesh = mesh
		mi.position = Vector3(0.0, 0.823, 0.0)
		mi.visibility_range_end = LivelinessRules.AMBIENT_VISIBILITY_RANGE
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	var gun_mesh := _prepared_model_mesh(gun_id)
	if gun_mesh != null:
		var gi := MeshInstance3D.new()
		gi.name = "Rifle"
		gi.mesh = gun_mesh
		gi.position = Vector3(0.21, 1.07, 0.18)
		gi.rotation_degrees = Vector3(0.0, 180.0, -14.0)
		gi.visibility_range_end = LivelinessRules.AMBIENT_VISIBILITY_RANGE
		gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(gi)
	return root


func _liveliness_flag_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var cols := [0.0, 0.58, 1.16]
	for ci in range(cols.size()):
		var px := float(cols[ci])
		var pz := sin(float(ci) * 1.4) * 0.05
		verts.append(Vector3(px, -0.32, pz))
		verts.append(Vector3(px, 0.32, pz))
		normals.append(Vector3(0.0, 0.0, 1.0))
		normals.append(Vector3(0.0, 0.0, 1.0))
		uvs.append(Vector2(float(ci) / 2.0, 1.0))
		uvs.append(Vector2(float(ci) / 2.0, 0.0))
	for ci in range(cols.size() - 1):
		var i0 := ci * 2
		indices.append_array([i0, i0 + 1, i0 + 3, i0, i0 + 3, i0 + 2])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _add_liveliness_flag(root: Node3D, world_pos: Vector3, yaw_rad: float, color: Color, phase: float, kind: String) -> Node3D:
	var flag := MeshInstance3D.new()
	flag.name = "LivelinessFlag_%d" % _liveliness_flags.size()
	flag.mesh = _liveliness_flag_mesh()
	flag.material_override = _triplanar_environment_material("fabric", color, 1.4, 0.94, 0.0, 0.4, 0.26)
	flag.position = world_pos
	flag.rotation.y = yaw_rad
	flag.visibility_range_end = LivelinessRules.AMBIENT_VISIBILITY_RANGE
	flag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(flag)
	_animated_props.append({
		"node": flag,
		"kind": "liveliness_flag",
		"base_pos": world_pos,
		"base_yaw": yaw_rad,
		"phase": phase,
	})
	_liveliness_flags.append({"node": flag, "pos": world_pos, "kind": kind})
	return flag


func _add_liveliness_smoke(root: Node3D, base_pos: Vector3, amount: int, scale_v: float) -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.name = "LivelinessSmoke_%d" % _liveliness_smokes.size()
	particles.amount = clampi(amount, 6, 16)
	particles.lifetime = 6.6 * maxf(0.7, scale_v)
	particles.preprocess = 4.5
	particles.local_coords = false
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	particles.emission_sphere_radius = 0.32 + 0.2 * scale_v
	particles.direction = Vector3(0.28, 1.0, 0.10)
	particles.spread = 16.0
	particles.gravity = Vector3(0.26, 0.30, 0.10)
	particles.initial_velocity_min = 0.30 + 0.25 * scale_v
	particles.initial_velocity_max = 0.75 + 0.55 * scale_v
	particles.scale_amount_min = 0.88
	particles.scale_amount_max = 2.15
	particles.angle_min = -180.0
	particles.angle_max = 180.0
	particles.color = Color(1.0, 1.0, 1.0, 1.0)
	particles.color_ramp = _make_smoke_gradient(
		Color(0.34, 0.31, 0.29, 0.50),
		Color(0.53, 0.51, 0.49, 0.32),
		Color(0.64, 0.63, 0.61, 0.0)
	)
	particles.mesh = _particle_quad_mesh(1.0)
	particles.position = base_pos
	particles.visibility_range_end = LivelinessRules.CLUSTER_VISIBILITY_RANGE
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(particles)
	return particles


func _add_liveliness_light(world_pos: Vector3, energy: float, light_range: float, phase: float) -> OmniLight3D:
	var idx := _liveliness_lights.size()
	var light := OmniLight3D.new()
	light.name = "LivelinessLight_%d" % idx
	light.light_color = Color(1.0, 0.65, 0.36, 1.0)
	light.light_energy = energy
	light.omni_range = light_range
	light.omni_attenuation = 1.9
	light.shadow_enabled = false
	light.light_volumetric_fog_energy = 1.25
	light.position = world_pos
	_liveliness_root.add_child(light)
	_flicker_lights.append({
		"light": light,
		"base_energy": energy,
		"phase": phase,
		"speed": 8.8 + float(idx % 3) * 1.15,
		"range": light_range,
	})
	_liveliness_lights.append({"node": light, "pos": world_pos})
	return light


func _place_liveliness_sentry(world_pos: Vector3, base_yaw: float, faction: String, index: int) -> void:
	if _liveliness_sentries.size() >= LivelinessRules.MAX_SENTRIES:
		return
	var gun_id := "rifle_m24" if faction == "allies" else "rifle_30cal"
	var node := _attach_liveliness_soldier(_liveliness_root, faction, world_pos, gun_id, "Sentry_%d" % index)
	node.rotation.y = base_yaw
	_animated_props.append({
		"node": node,
		"kind": "liveliness_sentry",
		"base_pos": world_pos,
		"base_yaw": base_yaw,
		"phase": float(index) * 0.61,
	})
	_liveliness_sentries.append({"node": node, "pos": world_pos, "faction": faction})


func _apply_liveliness_meta(builder: Variant, x: float, z: float, yaw_deg: float, index: int, kind: String) -> void:
	var meta: Dictionary = builder.meta
	var yaw_rad := deg_to_rad(yaw_deg)
	if meta.get("flag", null) != null and _liveliness_flags.size() < LivelinessRules.MAX_AMBIENT_FLAGS:
		var flag_anchor: Vector2 = meta["flag"] as Vector2
		var local_flag := Vector3(flag_anchor.x, float(builder.ground(flag_anchor.x, flag_anchor.y)) + 3.42, flag_anchor.y)
		var world_flag: Vector3 = builder.local_to_world(local_flag)
		var flag_color := Color(0.26, 0.26, 0.22, 1.0) if kind == "aid_post" else Color(0.07, 0.10, 0.05, 1.0)
		_add_liveliness_flag(_liveliness_root, world_flag, yaw_rad, flag_color, float(index) * 0.73, kind)
	for raw_fire in meta.get("fires", []):
		if _liveliness_fire_glows.size() >= LivelinessRules.MAX_LIVELINESS_GLOWS:
			break
		var fire_def: Dictionary = raw_fire
		var fire_pos: Vector3 = builder.local_to_world(fire_def.get("pos", Vector3.ZERO) as Vector3)
		var fire_scale := float(fire_def.get("scale", 0.45))
		var glow := _add_fire_glow(_liveliness_root, fire_pos, 1.9 * fire_scale, Color(1.0, 0.57, 0.26, 1.0), 0.55)
		_liveliness_fire_glows.append({"node": glow, "pos": fire_pos})
	for raw_light in meta.get("lights", []):
		if _liveliness_lights.size() >= LivelinessRules.MAX_AMBIENT_FIRE_LIGHTS:
			break
		var light_def: Dictionary = raw_light
		var light_pos: Vector3 = builder.local_to_world(light_def.get("pos", Vector3.ZERO) as Vector3)
		_add_liveliness_light(light_pos, float(light_def.get("energy", 0.8)), float(light_def.get("range", 8.0)), float(index) * 1.31)
	for raw_smoke in meta.get("smokes", []):
		if _liveliness_smokes.size() >= LivelinessRules.MAX_AMBIENT_SMOKE_EMITTERS:
			break
		var smoke_def: Dictionary = raw_smoke
		var smoke_pos: Vector3 = builder.local_to_world(smoke_def.get("pos", Vector3.ZERO) as Vector3)
		var emitter := _add_liveliness_smoke(_liveliness_root, smoke_pos, int(smoke_def.get("amount", 10)), float(smoke_def.get("scale", 0.5)))
		_liveliness_smokes.append({"node": emitter, "pos": smoke_pos})
	if meta.get("sentry", null) != null and _liveliness_sentries.size() < LivelinessRules.MAX_SENTRIES:
		var sentry_anchor: Vector2 = meta["sentry"] as Vector2
		var local_sentry := Vector3(sentry_anchor.x, float(builder.ground(sentry_anchor.x, sentry_anchor.y)), sentry_anchor.y)
		var world_sentry: Vector3 = builder.local_to_world(local_sentry)
		var faction := _liveliness_faction_for_pos(world_sentry.x, world_sentry.z)
		var base_yaw := yaw_rad + atan2(-sentry_anchor.x, -sentry_anchor.y)
		_place_liveliness_sentry(world_sentry, base_yaw, faction, _liveliness_sentries.size())


func _build_liveliness_patrols(layout: Dictionary) -> void:
	var routes := LivelinessRules.patrol_routes(layout)
	for i in range(routes.size()):
		if _liveliness_patrols.size() >= LivelinessRules.MAX_PATROL_ROUTES:
			break
		var route: Dictionary = routes[i]
		var guard := Node3D.new()
		guard.name = "LivelinessPatrol_%d" % i
		_liveliness_root.add_child(guard)
		var faction := str(route.get("faction", "allies"))
		var gun_id := "rifle_m24" if faction == "allies" else "rifle_30cal"
		var soldiers := 0
		for slot in range(2):
			if _liveliness_patrols.size() * 2 + soldiers >= LivelinessRules.MAX_PATROL_SOLDIERS:
				break
			var side := -0.42 if slot == 0 else 0.42
			var back := 0.0 if slot == 0 else -1.15
			_attach_liveliness_soldier(guard, faction, Vector3(side, 0.0, back), gun_id, "Patrol_%d_%d" % [i, slot])
			soldiers += 1
		if soldiers <= 0:
			_liveliness_root.remove_child(guard)
			guard.free()
			continue
		var route_a: Vector3 = route.get("a", Vector3.ZERO)
		var route_b: Vector3 = route.get("b", Vector3.ZERO)
		var route_mid := (route_a + route_b) * 0.5
		var sample := LivelinessRules.patrol_sample(route, 0.0)
		var sample_pos: Vector3 = sample.get("pos", route_a)
		guard.position = Vector3(sample_pos.x, _terrain_height(sample_pos.x, sample_pos.z) + 0.03, sample_pos.z)
		guard.rotation.y = float(sample.get("yaw", 0.0))
		_animated_props.append({
			"node": guard,
			"kind": "liveliness_patrol",
			"route": route,
			"mid": route_mid,
		})
		_liveliness_patrols.append({"node": guard, "route": route, "soldiers": soldiers})


func _build_liveliness_birds() -> void:
	var bird_mesh := _build_bird_mesh()
	if bird_mesh == null:
		return
	var bird_mat := StandardMaterial3D.new()
	bird_mat.albedo_color = Color(0.14, 0.13, 0.12, 1.0)
	bird_mat.roughness = 1.0
	bird_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var defs: Array = LivelinessRules.BIRD_FLOCK_DEFS
	for i in range(defs.size()):
		if _liveliness_bird_flocks.size() >= LivelinessRules.MAX_BIRD_FLOCKS:
			break
		var def: Dictionary = defs[i]
		var center2: Vector2 = def.get("center", Vector2.ZERO)
		var center := Vector3(center2.x, _terrain_height(center2.x, center2.y) + float(def.get("height", 34.0)), center2.y)
		var flock := Node3D.new()
		flock.name = "LivelinessBirds_%s" % str(def.get("id", "flock"))
		flock.position = center
		_liveliness_root.add_child(flock)
		var rng := RandomNumberGenerator.new()
		rng.seed = 64021 + i * 977
		var children: Array[MeshInstance3D] = []
		for b in range(5):
			var bird := MeshInstance3D.new()
			bird.name = "Bird_%d" % b
			bird.mesh = bird_mesh
			bird.material_override = bird_mat
			bird.position = Vector3(rng.randf_range(-13.0, 13.0), rng.randf_range(-2.5, 2.5), rng.randf_range(-10.0, 10.0))
			bird.rotation_degrees = Vector3(rng.randf_range(-8.0, 8.0), rng.randf_range(0.0, 360.0), rng.randf_range(-12.0, 12.0))
			bird.scale = Vector3.ONE * rng.randf_range(1.0, 1.5)
			bird.visibility_range_end = LivelinessRules.CLUSTER_VISIBILITY_RANGE + 120.0
			bird.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			flock.add_child(bird)
			children.append(bird)
		_animated_props.append({
			"node": flock,
			"kind": "birds",
			"base_pos": center,
			"phase": float(def.get("phase", 0.0)),
			"children": children,
		})
		_liveliness_bird_flocks.append({"node": flock, "pos": center})


func _build_map_liveliness(_palette: Dictionary, layout: Dictionary) -> void:
	var resolved := _layout_or_resolve(layout)
	_liveliness_ready = false
	_liveliness_clusters.clear()
	_liveliness_zones.clear()
	_liveliness_sentries.clear()
	_liveliness_patrols.clear()
	_liveliness_flags.clear()
	_liveliness_lights.clear()
	_liveliness_fire_glows.clear()
	_liveliness_smokes.clear()
	_liveliness_bird_flocks.clear()
	if _liveliness_root != null and is_instance_valid(_liveliness_root):
		if _liveliness_root.get_parent() == self:
			remove_child(_liveliness_root)
		_liveliness_root.free()
	_liveliness_root = Node3D.new()
	_liveliness_root.name = "MapLiveliness"
	add_child(_liveliness_root)
	if not WorldAssetLibraryScript.manifest_loaded():
		_liveliness_ready = true
		return
	var terrain := _ensure_terrain()
	var landmarks: Array = resolved.get("landmarks", [])
	# Cluster placement must ignore its own footprint exclusion zones.
	var zones: Array = _environment_avoid_zones(resolved, true, false)
	zones.append_array(_layout_key_anchor_zones(resolved))
	zones.append_array(_existing_static_obstacle_zones(resolved, true))
	var used: Dictionary = {}
	var placed_index := 0
	for raw_landmark in landmarks:
		if _liveliness_clusters.size() >= LivelinessRules.MAX_LANDMARKS:
			break
		if typeof(raw_landmark) != TYPE_DICTIONARY:
			continue
		var landmark: Dictionary = raw_landmark
		var kind := str(landmark.get("kind", ""))
		if not LivelinessRules.kind_is_valid(kind):
			continue
		var center: Vector3 = landmark.get("center", Vector3.ZERO)
		var yaw_deg := float(landmark.get("yaw", 0.0))
		var footprint := LivelinessRules.footprint_for_kind(kind)
		if not _liveliness_anchor_allowed(resolved, zones, used, terrain, center.x, center.z, footprint):
			continue
		var id := str(landmark.get("id", "landmark_%d" % placed_index))
		var builder = _place_liveliness_cluster(id, kind, placed_index, center.x, center.z, yaw_deg, footprint)
		if builder == null:
			continue
		_apply_liveliness_meta(builder, center.x, center.z, yaw_deg, placed_index, kind)
		placed_index += 1
	_build_liveliness_patrols(resolved)
	_build_liveliness_birds()
	_liveliness_ready = true


func _merc_role_key(merc: MercenaryData) -> String:
	if merc == null:
		return "line"
	var key := str(merc.kit.pattern_id) if merc.kit != null else "line"
	if merc.traits.has("stretcher_bearer"):
		key += "+stretcher_bearer"
	return key


func _valid_role_key(key: String) -> bool:
	var text_value := key.strip_edges()
	if text_value == "":
		return false
	for part in text_value.split("+"):
		if part == "stretcher_bearer":
			continue
		if KitRules.PATTERN_IDS.has(part):
			continue
		if part == "support" or part == "vanguard":
			continue
		return false
	return true


func _weapon_dict_for_merc(merc: MercenaryData, side: String = "", era: String = "") -> Dictionary:
	var weapon_era := era
	if weapon_era == "":
		weapon_era = GameState.active_era_id()
	var weapon_side := side
	if weapon_side == "":
		weapon_side = EraContext.default_side(weapon_era)
	var merc_uuid := merc.merc_uuid if merc != null else GameState.selected_merc_uuid
	var weapon := GameState.primary_weapon_dict_for_merc(merc_uuid, weapon_era, weapon_side)
	if weapon.is_empty():
		weapon = _content.get_weapon("rifle_m24" if weapon_era == "wwii" else "smle_no1_mk3")
	return weapon


func _weapon_id_for_merc(merc: MercenaryData) -> String:
	var weapon_era := GameState.active_era_id()
	var weapon_side := EraContext.default_side(weapon_era)
	if GameState.active_contract != null:
		weapon_era = str(GameState.active_contract.era)
		weapon_side = str(GameState.active_contract.player_side)
	return str(_weapon_dict_for_merc(merc, weapon_side, weapon_era).get("id", "smle_no1_mk3"))
