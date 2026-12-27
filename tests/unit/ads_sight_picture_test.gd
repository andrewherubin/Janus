extends "res://tests/framework/test_case.gd"

## ADS sight-picture and no-HUD-dot checks: per-weapon sight anchors align the
## rear/front sights (or scope ocular axis) with the camera centerline, hip/reload
## never show a permanent crosshair dot, hit markers are transient, and the scoped
## rifle swaps to a clipped optical overlay only at full ADS.

const MissionScript = preload("res://game/src/ui/mission.gd")
const MissionHudScript = preload("res://game/src/ui/mission_hud.gd")

const WEAPON_IDS := ["rifle_m24", "pistol_1911", "mg_browning", "shotgun_12ga", "rifle_30cal"]


func _basis_from_pose_rot(rot_deg: Vector3) -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))


func _new_armed_mission(weapon_id: String) -> Dictionary:
	var mission: Variant = MissionScript.new()
	var camera := Camera3D.new()
	camera.near = MissionScript.CAMERA_NEAR_PLANE
	mission.add_child(camera)
	mission._camera = camera
	mission._weapon_id = weapon_id
	mission._weapon_pose = {}
	mission._weapon_params = {}
	mission._player_state_by_peer[1] = "alive"
	mission._build_weapon_view()
	mission._build_hud()
	return {"mission": mission, "camera": camera}


func _settle_feedback(mission: Variant, steps: int = 24, delta: float = 0.05) -> void:
	for i in range(steps):
		mission._update_feedback_fx(delta)


func test_every_weapon_ads_pose_aligns_its_real_sight_line_to_camera_center() -> void:
	var mission: Variant = MissionScript.new()
	for weapon_id in WEAPON_IDS:
		var pose: Dictionary = mission._weapon_view_pose(weapon_id)
		for key in ["pos", "rot", "ads_pos", "ads_rot", "ads_fov", "kick", "sight_rear", "sight_front", "ads_eye_relief", "scoped", "ads_near", "ads_hide_materials"]:
			assert_true(pose.has(key), "%s pose missing %s" % [weapon_id, key])
		var hip_pos: Vector3 = pose["pos"]
		var rear: Vector3 = pose["sight_rear"]
		var front: Vector3 = pose["sight_front"]
		var ads_pos: Vector3 = pose["ads_pos"]
		var ads_rot: Vector3 = pose["ads_rot"]
		var eye_relief := float(pose["ads_eye_relief"])
		var ads_fov := float(pose["ads_fov"])
		var scoped := bool(pose["scoped"])
		var ads_near := float(pose["ads_near"])
		var hide_materials: Array = pose["ads_hide_materials"]
		assert_greater_equal(ads_near, MissionScript.CAMERA_NEAR_PLANE)
		assert_less(ads_near, eye_relief, "%s near plane must stay ahead of the rear sight anchor" % weapon_id)

		# Model convention: muzzle -Z, stock +Z, centered sight x=0; front sight ahead of rear.
		assert_less(front.z, rear.z - 0.15, "%s front sight must sit forward of rear sight" % weapon_id)
		assert_in_delta(rear.x, 0.0, 0.0001)
		assert_in_delta(front.x, 0.0, 0.0001)
		assert_in_delta(ads_rot.y, 0.0, 0.0001)
		assert_in_delta(ads_rot.z, 0.0, 0.0001)
		assert_greater(eye_relief, MissionScript.CAMERA_NEAR_PLANE + 0.02, "%s sight should clear the near plane" % weapon_id)

		var basis := _basis_from_pose_rot(ads_rot)
		var rear_world := ads_pos + basis * rear
		var front_world := ads_pos + basis * front
		assert_in_delta(rear_world.x, 0.0, 0.0005, "%s rear sight should center horizontally" % weapon_id)
		assert_in_delta(rear_world.y, 0.0, 0.0005, "%s rear sight should sit on the camera axis" % weapon_id)
		assert_in_delta(front_world.x, 0.0, 0.0005, "%s front sight should center horizontally" % weapon_id)
		assert_in_delta(front_world.y, 0.0, 0.0005, "%s front sight should line up through the rear sight" % weapon_id)
		assert_in_delta(rear_world.z, -eye_relief, 0.0005, "%s rear sight should hold eye relief" % weapon_id)
		assert_less(front_world.z, rear_world.z - 0.15, "%s sight axis should point down-range (-Z)" % weapon_id)
		assert_in_delta(ads_pos.x, 0.0, 0.0005, "%s ADS pose should center the weapon" % weapon_id)
		assert_greater(hip_pos.x, 0.1, "%s hip pose should stay lower-right" % weapon_id)
		assert_greater(hip_pos.distance_to(ads_pos), 0.15, "%s ADS should visibly bring the sights to the eye" % weapon_id)
		assert_less(absf(ads_rot.x), 6.0, "%s sight pitch should stay small/upright" % weapon_id)

		var recomputed: Dictionary = MissionScript.ads_pose_from_sights(rear, front, eye_relief)
		assert_eq(ads_pos, recomputed["ads_pos"] as Vector3)
		assert_eq(ads_rot, recomputed["ads_rot"] as Vector3)

		var view_mesh: Mesh = mission._prepared_model_mesh(mission._weapon_model_name(weapon_id))
		assert_is_not_null(view_mesh, "%s view mesh should be available" % weapon_id)
		if view_mesh != null:
			var bounds := view_mesh.get_aabb()
			assert_true(bounds.has_point(rear), "%s rear sight anchor should lie in the view mesh bounds" % weapon_id)
			assert_true(bounds.has_point(front), "%s front sight anchor should lie in the view mesh bounds" % weapon_id)

		if scoped:
			assert_eq(weapon_id, "rifle_30cal", "only the marksman rifle carries the magnified scope")
			assert_true(scoped)
			assert_less_equal(ads_fov, 30.0, "scoped ADS should magnify the sight picture")
			var scope_axis_rear := absf(rear.y - front.y) < 0.0005 and absf(ads_rot.x) < 0.0005
			assert_true(scope_axis_rear, "scope ocular/front lens axis should be parallel to camera view")
			assert_in_delta(ads_near, MissionScript.CAMERA_NEAR_PLANE, 0.0001)
		else:
			assert_false(scoped)
			assert_greater_equal(ads_fov, 45.0)
			assert_less_equal(ads_fov, 65.0)
		if weapon_id == "pistol_1911":
			assert_greater(ads_near, MissionScript.CAMERA_NEAR_PLANE + 0.1, "pistol ADS clears the hammer behind the rear sight")
			assert_greater(eye_relief - ads_near, 0.005, "rear sight must sit beyond the raised near plane")
			assert_eq(hide_materials.size(), 0)
		elif weapon_id == "mg_browning":
			assert_true(hide_materials.has("wood_dark"), "MG ADS hides the carry-handle wood surface for sight clearance")
		else:
			assert_eq(hide_materials.size(), 0)
	mission.free()


func test_runtime_ads_converges_sights_to_center_and_preserves_hip_pose() -> void:
	var pair := _new_armed_mission("rifle_m24")
	var mission: Variant = pair["mission"]
	var camera := pair["camera"] as Camera3D
	var pose: Dictionary = mission._weapon_pose
	var base_pos: Vector3 = mission._weapon_holder.position
	assert_eq(base_pos, pose["pos"] as Vector3)

	_settle_feedback(mission, 4)
	assert_false(mission._crosshair_label.visible, "hip-fire must not show a HUD aim dot")
	assert_eq(mission._crosshair_label.text, "")
	assert_false(mission._hud.scope_overlay.visible, "iron-sight hip-fire must not show a scope mask")

	var aim_press := InputEventMouseButton.new()
	aim_press.button_index = MOUSE_BUTTON_RIGHT
	aim_press.pressed = true
	mission._input(aim_press)
	assert_true(mission._aiming)
	_settle_feedback(mission, 24)
	assert_in_delta(float(mission._aim_blend), 1.0, 0.0001)
	assert_in_delta(camera.fov, float(pose["ads_fov"]), 0.05, "ADS should converge to the weapon ads FOV")
	assert_in_delta(camera.near, float(pose["ads_near"]), 0.001)
	assert_less(mission._weapon_holder.position.distance_to(pose["ads_pos"] as Vector3), 0.003)
	assert_in_delta(mission._weapon_holder.rotation_degrees.x, (pose["ads_rot"] as Vector3).x, 0.25)
	assert_true(mission._weapon_holder.visible, "iron-sight weapon must remain visible in ADS")
	assert_false(mission._hud.scope_overlay.visible, "iron sights do not display the optical scope mask")
	assert_false(mission._crosshair_label.visible, "iron-sight ADS shows the real sights, not a HUD dot")
	assert_eq(mission._crosshair_label.text, "")

	var holder_xform: Transform3D = mission._weapon_holder.transform
	var rear: Vector3 = pose["sight_rear"]
	var front: Vector3 = pose["sight_front"]
	var rear_world: Vector3 = holder_xform * rear
	var front_world: Vector3 = holder_xform * front
	assert_less(absf(rear_world.x), 0.003, "converged rear sight should stay centered horizontally")
	assert_less(absf(rear_world.y), 0.003, "converged rear sight should stay on the camera axis")
	assert_less(absf(front_world.x), 0.003, "converged front sight should stay centered horizontally")
	assert_less(absf(front_world.y), 0.003, "converged front sight should line up through the rear sight")

	# Spread bloom must not conjure or scale a HUD reticle anymore.
	mission._spread_bloom = 3.0
	mission._update_feedback_fx(0.016)
	assert_false(mission._crosshair_label.visible)
	assert_eq(mission._crosshair_label.scale, Vector2.ONE)

	var aim_release := InputEventMouseButton.new()
	aim_release.button_index = MOUSE_BUTTON_RIGHT
	aim_release.pressed = false
	mission._input(aim_release)
	assert_false(mission._aiming)
	_settle_feedback(mission, 24)
	assert_less(float(mission._aim_blend), 0.001)
	assert_less(mission._weapon_holder.position.distance_to(base_pos), 0.004, "releasing ADS should lower back to hip pose")
	assert_false(mission._crosshair_label.visible)
	mission.free()


func test_scoped_rifle_swaps_to_optical_overlay_only_at_full_ads_and_restores() -> void:
	assert_eq(MissionHudScript.scope_overlay_alpha(0.0, true, false), 0.0)
	assert_eq(MissionHudScript.scope_overlay_alpha(1.0, false, false), 0.0, "iron sights never use the scope mask")
	assert_eq(MissionHudScript.scope_overlay_alpha(1.0, true, true), 0.0, "dead/downed players never see the scope mask")
	var mid_alpha := MissionHudScript.scope_overlay_alpha(0.7, true, false)
	assert_greater(mid_alpha, 0.0)
	assert_less(mid_alpha, 1.0)
	assert_in_delta(MissionHudScript.scope_overlay_alpha(1.0, true, false), 1.0, 0.0001)

	var pair := _new_armed_mission("rifle_30cal")
	var mission: Variant = pair["mission"]
	var camera := pair["camera"] as Camera3D
	var pose: Dictionary = mission._weapon_pose
	assert_true(bool(pose["scoped"]))
	assert_false(mission._hud.scope_overlay.visible)
	assert_true(mission._weapon_holder.visible)

	mission._aiming = true
	mission._aim_blend = 0.5
	mission._update_feedback_fx(0.0)
	assert_false(mission._hud.scope_overlay.visible, "scope mask should not open on partial ADS")
	assert_true(mission._weapon_holder.visible, "view model stays visible during ADS raise")

	mission._aim_blend = MissionScript.SCOPED_VIEW_HIDE_BLEND
	mission._update_feedback_fx(0.0)
	assert_true(mission._hud.scope_overlay.visible, "scope mask should show at full ADS")
	assert_in_delta(float(mission._hud.scope_material.get_shader_parameter("alpha")), 1.0, 0.05)
	assert_false(mission._weapon_holder.visible, "opaque scope lens/view model hides behind the optical overlay")
	assert_false(mission._crosshair_label.visible, "scoped ADS has no generic HUD dot")

	_settle_feedback(mission, 12)
	assert_in_delta(float(mission._aim_blend), 1.0, 0.0001)
	assert_in_delta(camera.fov, float(pose["ads_fov"]), 0.05)
	assert_true(mission._hud.scope_overlay.visible)
	assert_false(mission._weapon_holder.visible)
	assert_false(mission._crosshair_label.visible)

	# Reloading drops ADS and restores the view model/hip view.
	mission._reload_time = 1.5
	mission._reload_remaining = 1.2
	_settle_feedback(mission, 8)
	assert_less(float(mission._aim_blend), 0.01, "reload should drop ADS")
	assert_false(mission._hud.scope_overlay.visible, "scope overlay should hide when ADS drops")
	assert_true(mission._weapon_holder.visible, "view model should return during reload")
	assert_greater(camera.fov, 60.0, "FOV should return toward base hip FOV")
	assert_false(mission._crosshair_label.visible)
	mission.free()


func test_hit_marker_is_transient_only_on_confirmed_hits_and_fades() -> void:
	assert_greater_equal(MissionScript.HIT_MARKER_TIME, 0.15)
	assert_less_equal(MissionScript.HIT_MARKER_TIME, 0.25)
	assert_greater_equal(MissionScript.HIT_MARKER_HEADSHOT_TIME, 0.15)
	assert_less_equal(MissionScript.HIT_MARKER_HEADSHOT_TIME, 0.25)

	var pair := _new_armed_mission("rifle_m24")
	var mission: Variant = pair["mission"]
	_settle_feedback(mission, 2)
	assert_false(mission._crosshair_label.visible)

	mission._hit_marker_timer = MissionScript.HIT_MARKER_TIME
	mission._hit_marker_headshot = false
	mission._update_feedback_fx(0.01)
	assert_true(mission._crosshair_label.visible, "confirmed body hit should flash a brief hit marker")
	assert_eq(mission._crosshair_label.text, "X")
	assert_eq(mission._crosshair_label.get_theme_color("font_color"), MissionHudScript.COLOR_RUST)
	assert_eq(mission._crosshair_label.scale, Vector2.ONE)

	mission._update_feedback_fx(MissionScript.HIT_MARKER_TIME + 0.02)
	assert_false(mission._crosshair_label.visible, "hit marker should disappear after its brief lifetime")
	assert_eq(mission._crosshair_label.text, "")

	mission._hit_marker_timer = MissionScript.HIT_MARKER_HEADSHOT_TIME
	mission._hit_marker_headshot = true
	mission._update_feedback_fx(0.01)
	assert_true(mission._crosshair_label.visible)
	assert_eq(mission._crosshair_label.text, "X")
	assert_eq(mission._crosshair_label.get_theme_color("font_color"), MissionHudScript.COLOR_HEADSHOT)
	mission._update_feedback_fx(MissionScript.HIT_MARKER_HEADSHOT_TIME + 0.02)
	assert_false(mission._crosshair_label.visible)

	# Reload reads from the weapon cluster, never the center reticle.
	mission._reload_remaining = 0.8
	mission._update_feedback_fx(0.0)
	assert_false(mission._crosshair_label.visible)
	assert_eq(mission._crosshair_label.text, "")
	mission.free()


func test_pistol_near_clearance_and_mg_handle_hide_restore_cleanly() -> void:
	# Pistol: raise the near plane only during ADS so the hammer behind the rear sight is clipped.
	var pistol_pair := _new_armed_mission("pistol_1911")
	var pistol_mission: Variant = pistol_pair["mission"]
	var pistol_camera := pistol_pair["camera"] as Camera3D
	var pistol_pose: Dictionary = pistol_mission._weapon_pose
	assert_in_delta(pistol_camera.near, MissionScript.CAMERA_NEAR_PLANE, 0.0001)
	pistol_mission._aiming = true
	_settle_feedback(pistol_mission, 24)
	assert_in_delta(float(pistol_mission._aim_blend), 1.0, 0.0001)
	assert_in_delta(pistol_camera.near, float(pistol_pose["ads_near"]), 0.0001)
	assert_greater(pistol_camera.near, MissionScript.CAMERA_NEAR_PLANE + 0.1)
	assert_true(pistol_mission._weapon_holder.visible)
	assert_false(pistol_mission._crosshair_label.visible)
	pistol_mission._aiming = false
	_settle_feedback(pistol_mission, 24)
	assert_in_delta(pistol_camera.near, MissionScript.CAMERA_NEAR_PLANE, 0.0001, "near plane should restore after ADS")
	pistol_mission.free()

	# MG: hide the carry-handle wood surface only during ADS; restore the hip surface unchanged.
	var mg_pair := _new_armed_mission("mg_browning")
	var mg_mission: Variant = mg_pair["mission"]
	var mg_pose: Dictionary = mg_mission._weapon_pose
	assert_true((mg_pose["ads_hide_materials"] as Array).has("wood_dark"))
	var mesh: Mesh = mg_mission._weapon_mesh.mesh
	var wood_surface := -1
	for i in range(mesh.get_surface_count()):
		var source := mesh.surface_get_material(i)
		if source != null and str(source.resource_name) == "wood_dark":
			wood_surface = i
			break
	assert_greater_equal(wood_surface, 0, "MG view model should carry the wood_dark carry handle surface")
	if wood_surface >= 0:
		assert_is_null(mg_mission._weapon_mesh.get_surface_override_material(wood_surface))
		mg_mission._aiming = true
		_settle_feedback(mg_mission, 24)
		assert_in_delta(float(mg_mission._aim_blend), 1.0, 0.0001)
		var hidden: Material = mg_mission._weapon_mesh.get_surface_override_material(wood_surface)
		assert_true(hidden is StandardMaterial3D, "MG carry-handle wood surface should be overridden during ADS")
		if hidden is StandardMaterial3D:
			assert_in_delta((hidden as StandardMaterial3D).albedo_color.a, 0.0, 0.0001)
			assert_eq((hidden as StandardMaterial3D).transparency, BaseMaterial3D.TRANSPARENCY_ALPHA)
		assert_true(mg_mission._weapon_holder.visible)
		mg_mission._aiming = false
		_settle_feedback(mg_mission, 24)
		assert_is_null(mg_mission._weapon_mesh.get_surface_override_material(wood_surface), "hip fire should restore the carry handle")
	mg_mission.free()


func test_no_permanent_center_reticle_in_any_non_hit_state() -> void:
	for aim_blend in [0.0, 0.25, 0.5, 0.75, 1.0]:
		for reload_remaining in [0.0, 0.6]:
			for dead in [false, true]:
				for headshot in [false, true]:
					for spread in [0.0, 0.4, 1.0]:
						var state: Dictionary = MissionHudScript.reticle_state(
							aim_blend, 0.0, reload_remaining, dead, headshot, spread
						)
						assert_false(bool(state["visible"]), "non-hit reticle state must stay hidden")
						assert_eq(str(state["text"]), "", "non-hit reticle state must stay empty")
						assert_false(bool(state["hit_marker"]))
		if aim_blend >= 0.0:
			var hit_state: Dictionary = MissionHudScript.reticle_state(aim_blend, 0.2, 0.0, false, false, 0.5)
			assert_true(bool(hit_state["visible"]))
			assert_eq(str(hit_state["text"]), "X")
			assert_true(bool(hit_state["hit_marker"]))
			var dead_hit: Dictionary = MissionHudScript.reticle_state(aim_blend, 0.2, 0.0, true, true, 0.5)
			assert_false(bool(dead_hit["visible"]))
