class_name MercenaryShowroom3D
extends Control

## High-resolution static 3D mercenary showroom used as a page centerpiece.
##
## Renders the real committed WW1 soldier LOD0 GLB and side-correct rifle in a
## transparent embedded SubViewport at 2x display resolution (hero targets are
## >= 900 px tall, capped at 1440 px), MSAA 4x + FXAA + debanding, anisotropic
## linear filtering and weather/light colour matched to the overcast mission
## world. It renders on change only (UPDATE_ONCE), reuses cached GLB scenes via
## WW1CharacterLibrary/WW1SoldierPoser presents, and never runs per-frame 3D
## processing. No flat 2D character cards, studio-gray backdrop or stretched
## low-resolution thumbnails are used.

const CHARACTER_LIBRARY = preload("res://game/src/ui/ww1_character_library.gd")
const SOLDIER_POSER = preload("res://game/src/ui/ww1_soldier_poser.gd")

const RENDER_SUPERSAMPLE := 2.0
const RENDER_MAX_EDGE := 1440
const HERO_MIN_RENDER_HEIGHT := 960
const BUST_MIN_RENDER_HEIGHT := 480
const DEFAULT_DISPLAY_SIZE := Vector2(420.0, 620.0)

enum Framing { FULL, BUST }

var framing: Framing = Framing.FULL
var pose_style: String = "guard"
var player_side: String = ""
var force_fallback: bool = false
var _merc: MercenaryData = null
var _merc_dict: Dictionary = {}
var _era: String = ""
var _built: bool = false
var _use_ww1_rig: bool = false
var _character_faction: String = ""
var _character_asset_id: String = ""
var _character_lod: int = 0
var _weapon_id: String = ""
var _container: SubViewportContainer = null
var _viewport: SubViewport = null
var _environment: WorldEnvironment = null
var _camera: Camera3D = null
var _stage: Node3D = null
var _model_root: Node3D = null
var _ww1_root: Node3D = null
var _ww1_skeleton: Skeleton3D = null
var _ww1_mesh: MeshInstance3D = null
var _weapon_node: Node3D = null
var _lights: Array[Light3D] = []
var _override_materials: Array[Material] = []
var _shadow_plane: MeshInstance3D = null
var _model_yaw_deg: float = -10.0
var _render_active: bool = true
var _last_render_size: Vector2i = Vector2i.ZERO
static var _shadow_texture_cache: ImageTexture = null


func _ready() -> void:
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = DEFAULT_DISPLAY_SIZE
	clip_contents = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_built()
	if _model_root == null:
		_rebuild_model()
	_update_render_size()
	_update_processing()
	_request_render()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_update_render_size()
		return
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		if _viewport == null:
			return
		if is_inside_tree() and not is_visible_in_tree():
			_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		elif _render_active:
			_request_render()


func _request_render() -> void:
	if _viewport == null or not _render_active:
		return
	if is_inside_tree() and not is_visible_in_tree():
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _update_processing() -> void:
	set_process(false)


func set_render_active(active: bool) -> void:
	_render_active = active
	if _viewport == null:
		return
	if not active:
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	elif not is_inside_tree() or is_visible_in_tree():
		_request_render()


func is_render_active() -> bool:
	return _render_active


func _build() -> void:
	if _built:
		return
	_built = true
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = DEFAULT_DISPLAY_SIZE
	clip_contents = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_container = SubViewportContainer.new()
	_container.name = "ShowroomContainer"
	_container.stretch = true
	_container.stretch_shrink = 1
	_container.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_container)

	_viewport = SubViewport.new()
	_viewport.name = "ShowroomViewport"
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	_viewport.use_debanding = true
	_viewport.scaling_3d_scale = 1.0
	_viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	_viewport.gui_disable_input = true
	_viewport.handle_input_locally = false
	_viewport.positional_shadow_atlas_size = 2048
	_container.size = Vector2(960, 1200)
	_container.add_child(_viewport)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.background_color = Color(0.0, 0.0, 0.0, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.56, 0.62, 0.65, 1.0)
	env.ambient_light_energy = 0.66
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.98
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.14
	env.glow_strength = 0.8
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.25
	env.ssao_enabled = false
	env.ssr_enabled = false
	env.fog_enabled = false
	_environment = WorldEnvironment.new()
	_environment.name = "ShowroomEnvironment"
	_environment.environment = env
	_viewport.add_child(_environment)

	# Overcast mission-matching key/fill/rim rig over the transparent plate.
	var key := DirectionalLight3D.new()
	key.name = "ShowroomKeySun"
	key.rotation_degrees = Vector3(-38.0, -34.0, 0.0)
	key.light_color = Color(1.0, 0.90, 0.78, 1.0)
	key.light_energy = 1.55
	key.light_angular_distance = 4.0
	key.shadow_enabled = true
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	key.directional_shadow_split_1 = 0.35
	key.directional_shadow_max_distance = 7.0
	key.shadow_bias = 0.04
	key.shadow_normal_bias = 1.2
	key.shadow_blur = 1.6
	key.shadow_opacity = 0.78
	_viewport.add_child(key)
	_lights.append(key)

	var sky_fill := DirectionalLight3D.new()
	sky_fill.name = "ShowroomSkyFill"
	sky_fill.rotation_degrees = Vector3(-28.0, 132.0, 0.0)
	sky_fill.light_color = Color(0.62, 0.74, 0.87, 1.0)
	sky_fill.light_energy = 0.62
	sky_fill.shadow_enabled = false
	_viewport.add_child(sky_fill)
	_lights.append(sky_fill)

	var rim := DirectionalLight3D.new()
	rim.name = "ShowroomRimSun"
	rim.rotation_degrees = Vector3(-18.0, -152.0, 0.0)
	rim.light_color = Color(1.0, 0.74, 0.45, 1.0)
	rim.light_energy = 0.95
	rim.shadow_enabled = false
	_viewport.add_child(rim)
	_lights.append(rim)

	var face_fill := OmniLight3D.new()
	face_fill.name = "ShowroomFaceFill"
	face_fill.position = Vector3(-0.55, 1.65, 1.55)
	face_fill.light_color = Color(1.0, 0.86, 0.70, 1.0)
	face_fill.light_energy = 0.42
	face_fill.omni_range = 4.5
	face_fill.omni_attenuation = 1.4
	face_fill.shadow_enabled = false
	_viewport.add_child(face_fill)
	_lights.append(face_fill)

	var cool_fill := OmniLight3D.new()
	cool_fill.name = "ShowroomCoolFill"
	cool_fill.position = Vector3(1.35, 1.15, 1.25)
	cool_fill.light_color = Color(0.64, 0.76, 0.92, 1.0)
	cool_fill.light_energy = 0.38
	cool_fill.omni_range = 4.0
	cool_fill.omni_attenuation = 1.5
	cool_fill.shadow_enabled = false
	_viewport.add_child(cool_fill)
	_lights.append(cool_fill)

	_stage = Node3D.new()
	_stage.name = "ShowroomStage"
	_viewport.add_child(_stage)

	_shadow_plane = MeshInstance3D.new()
	_shadow_plane.name = "ContactShadow"
	var shadow_mesh := PlaneMesh.new()
	shadow_mesh.size = Vector2(1.35, 1.05)
	_shadow_plane.mesh = shadow_mesh
	_shadow_plane.position = Vector3(0.02, 0.012, 0.02)
	var shadow_mat := StandardMaterial3D.new()
	shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow_mat.albedo_texture = _contact_shadow_texture()
	shadow_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.72)
	shadow_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	shadow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	shadow_mat.no_depth_test = false
	_shadow_plane.material_override = shadow_mat
	_shadow_plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stage.add_child(_shadow_plane)

	_camera = Camera3D.new()
	_camera.name = "ShowroomCamera"
	_camera.near = 0.05
	_camera.far = 40.0
	_camera.fov = 30.0
	_viewport.add_child(_camera)
	_camera.current = true
	_update_camera()


static func _contact_shadow_texture() -> ImageTexture:
	if _shadow_texture_cache != null:
		return _shadow_texture_cache
	var size_px := 128
	var img := Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
	for y in range(size_px):
		for x in range(size_px):
			var fx := (float(x) + 0.5) / float(size_px) * 2.0 - 1.0
			var fy := (float(y) + 0.5) / float(size_px) * 2.0 - 1.0
			var d := sqrt(fx * fx * 1.05 + fy * fy * 1.30)
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			a *= 0.72
			img.set_pixel(x, y, Color(0.015, 0.014, 0.010, a))
	_shadow_texture_cache = ImageTexture.create_from_image(img)
	return _shadow_texture_cache


func _display_size_for_render() -> Vector2:
	if size.x >= 2.0 and size.y >= 2.0:
		return size
	if custom_minimum_size.x >= 2.0 and custom_minimum_size.y >= 2.0:
		return custom_minimum_size
	return DEFAULT_DISPLAY_SIZE


func get_render_scale() -> float:
	return RENDER_SUPERSAMPLE


func _render_target_size(display: Vector2) -> Vector2i:
	var aspect := clampf(display.x / maxf(display.y, 1.0), 0.35, 2.5)
	var target_h := int(round(maxf(display.y * RENDER_SUPERSAMPLE, float(BUST_MIN_RENDER_HEIGHT if framing == Framing.BUST else HERO_MIN_RENDER_HEIGHT))))
	target_h = clampi(target_h, 256, RENDER_MAX_EDGE)
	var target_w := int(round(float(target_h) * aspect))
	if target_w > RENDER_MAX_EDGE:
		target_w = RENDER_MAX_EDGE
		target_h = int(round(float(target_w) / aspect))
	return Vector2i(maxi(64, target_w), maxi(64, target_h))


func _update_render_size() -> void:
	if _container == null or _viewport == null:
		return
	var display := _display_size_for_render()
	var target := _render_target_size(display)
	if target != _last_render_size:
		_last_render_size = target
	_update_camera()
	_container.position = Vector2.ZERO
	_container.size = Vector2(target)
	_container.scale = Vector2(display.x / float(maxi(1, target.x)), display.y / float(maxi(1, target.y)))
	if is_inside_tree():
		_request_render()


func _camera_offset_dir() -> Vector3:
	if framing == Framing.BUST:
		return Vector3(0.24, 0.06, 0.97).normalized()
	return Vector3(0.17, 0.075, 0.98).normalized()


func _update_camera() -> void:
	if _camera == null:
		return
	var display := _display_size_for_render()
	var aspect := clampf(display.x / maxf(display.y, 1.0), 0.35, 2.5)
	var fov := 30.0
	if framing == Framing.BUST:
		fov = 30.0
	else:
		fov = 30.0
	_camera.fov = fov
	var tan_half := tan(deg_to_rad(fov * 0.5))
	var target := Vector3(0.0, 1.46, 0.0) if framing == Framing.BUST else Vector3(0.0, 0.94, 0.0)
	var fit_h := 0.78 if framing == Framing.BUST else 2.08
	var fit_w := 0.66 if framing == Framing.BUST else 1.16
	var dist_h := (fit_h * 0.5) / tan_half
	var dist_w := (fit_w * 0.5) / (tan_half * aspect)
	var dist := maxf(dist_h, dist_w)
	_camera.look_at_from_position(target + _camera_offset_dir() * dist, target, Vector3.UP)


func _update_shadow_for_framing() -> void:
	if _shadow_plane == null:
		return
	_shadow_plane.visible = _merc != null and not force_fallback
	if framing == Framing.BUST:
		_shadow_plane.visible = false
	else:
		_shadow_plane.position = Vector3(0.0, 0.014, 0.0)


func set_merc_dict(person: Dictionary, side: String = "", era: String = "", p_framing: String = "", p_pose: String = "") -> void:
	_merc_dict = person.duplicate(true)
	_era = era
	player_side = side.strip_edges()
	if p_framing != "":
		set_framing(p_framing)
	if p_pose != "":
		pose_style = p_pose
	var parsed := MercenaryData.from_dict(person) if not person.is_empty() else null
	set_merc(parsed, player_side)


func set_merc(merc: MercenaryData, side: String = "") -> void:
	_merc = merc
	if side.strip_edges() != "":
		player_side = side.strip_edges()
	_ensure_built()
	_rebuild_model()
	if _container != null:
		_container.visible = merc != null
	_update_shadow_for_framing()
	_update_render_size()
	_update_processing()
	_request_render()


func _ensure_built() -> void:
	if not _built:
		_build()


func clear_merc() -> void:
	_merc = null
	_merc_dict = {}
	_release_model_root()
	if _container != null:
		_container.visible = false
	if _shadow_plane != null:
		_shadow_plane.visible = false
	_request_render()


func set_player_side(side: String) -> void:
	var clean := side.strip_edges()
	if clean == player_side:
		return
	player_side = clean
	if _merc != null:
		_rebuild_model()
		_request_render()


func get_player_side() -> String:
	return player_side


func set_framing(value: String) -> void:
	var next := Framing.BUST if value == "bust" else Framing.FULL
	if framing == next:
		return
	framing = next
	if _built:
		_update_render_size()
		_update_shadow_for_framing()
		_request_render()


func get_framing_name() -> String:
	return "bust" if framing == Framing.BUST else "full"


func get_merc() -> MercenaryData:
	return _merc


func get_character_faction() -> String:
	return _character_faction


func get_character_lod() -> int:
	return _character_lod


func get_character_asset_id() -> String:
	return _character_asset_id


func get_character_asset_path() -> String:
	if _character_faction == "":
		return ""
	return CHARACTER_LIBRARY.asset_path(_character_faction, _character_lod)


func get_weapon_id() -> String:
	return _weapon_id


func get_weapon_node() -> Node3D:
	return _weapon_node


func is_using_ww1_rig() -> bool:
	return _use_ww1_rig and _ww1_root != null and _ww1_skeleton != null


func get_character_mesh() -> MeshInstance3D:
	return _ww1_mesh


func get_character_skeleton() -> Skeleton3D:
	return _ww1_skeleton


func get_viewport_node() -> SubViewport:
	return _viewport


func get_container() -> SubViewportContainer:
	return _container


func get_camera() -> Camera3D:
	return _camera


func get_world_environment() -> WorldEnvironment:
	return _environment


func get_light_nodes() -> Array[Light3D]:
	return _lights.duplicate()


func get_render_target_size() -> Vector2i:
	if _last_render_size != Vector2i.ZERO:
		return _last_render_size
	return _viewport.size if _viewport != null else Vector2i.ZERO


func get_pose_style() -> String:
	return pose_style


func _release_model_root() -> void:
	if _model_root != null:
		if _model_root.get_parent() != null:
			_model_root.get_parent().remove_child(_model_root)
		_model_root.free()
	_model_root = null
	_ww1_root = null
	_ww1_skeleton = null
	_ww1_mesh = null
	_weapon_node = null
	_use_ww1_rig = false
	_character_faction = ""
	_character_asset_id = ""
	_character_lod = 0
	_weapon_id = ""


func _rebuild_model() -> void:
	_release_model_root()
	_override_materials.clear()
	if _model_root != null:
		return
	if _stage == null:
		return
	_model_root = Node3D.new()
	_model_root.name = "ShowroomCharacter"
	_model_root.rotation_degrees = Vector3(0.0, _model_yaw_deg, 0.0)
	_stage.add_child(_model_root)
	if _merc == null or force_fallback:
		return
	var faction := CHARACTER_LIBRARY.faction_for_merc(_merc, player_side)
	if not CHARACTER_LIBRARY.asset_exists(faction, 0):
		return
	var rig := CHARACTER_LIBRARY.load_character(faction, 0)
	if rig.is_empty():
		return
	var node := rig.get("root") as Node3D
	var skeleton := rig.get("skeleton") as Skeleton3D
	var mesh := rig.get("mesh") as MeshInstance3D
	if node == null or skeleton == null or mesh == null:
		if node != null:
			node.free()
		return
	_character_faction = faction
	_character_asset_id = str(rig.get("asset_id", ""))
	_character_lod = int(rig.get("lod", 0))
	node.name = "CharacterRig"
	node.position = Vector3(0.0, -float(rig.get("feet_offset_y", 0.0)), 0.0)
	_model_root.add_child(node)
	_ww1_root = node
	_ww1_skeleton = skeleton
	_ww1_mesh = mesh
	_use_ww1_rig = true
	_apply_material(rig)
	_attach_weapon(faction, skeleton, node)
	_pose_soldier(skeleton)


func _apply_material(_rig: Dictionary) -> void:
	if _ww1_mesh == null or _ww1_mesh.mesh == null or _merc == null:
		return
	var tint := CHARACTER_LIBRARY.identity_tint(_merc, _character_faction)
	for surface_index in range(_ww1_mesh.mesh.get_surface_count()):
		var source := _ww1_mesh.mesh.surface_get_material(surface_index)
		if source is StandardMaterial3D:
			var mat := (source as StandardMaterial3D).duplicate() as StandardMaterial3D
			if mat == null:
				continue
			mat.resource_name = "ww1_showroom_character"
			mat.albedo_color = tint
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			mat.texture_repeat = true
			mat.normal_scale = 1.0
			_ww1_mesh.set_surface_override_material(surface_index, mat)
			_override_materials.append(mat)
		elif source != null:
			_ww1_mesh.set_surface_override_material(surface_index, source)
	_ww1_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _attach_weapon(faction: String, skeleton: Skeleton3D, root: Node3D) -> void:
	if skeleton == null or root == null:
		return
	_weapon_id = CHARACTER_LIBRARY.weapon_id_for_faction(faction)
	var weapon: Node3D = CHARACTER_LIBRARY.load_weapon(_weapon_id)
	if weapon == null:
		return
	weapon.name = "Gun"
	var sling := weapon.find_child("Sling", true, false)
	if sling is Node3D:
		(sling as Node3D).visible = false
	var poser = SOLDIER_POSER.new()
	poser.setup(skeleton)
	var xf := _pose_rifle_and_get_weapon(poser, _weapon_id)
	weapon.transform = xf
	root.add_child(weapon)
	_weapon_node = weapon


static func _weapon_basis(aim: Vector3, up_hint: Vector3) -> Basis:
	var a := aim.normalized()
	var x := a.cross(up_hint)
	if x.length_squared() < 0.0001:
		x = a.cross(Vector3.RIGHT)
	x = x.normalized()
	var z := -a
	var y := z.cross(x).normalized()
	return Basis(x, y, z)


func _pose_rifle_and_get_weapon(poser, weapon_id: String) -> Transform3D:
	var grip_doc: Dictionary = CHARACTER_LIBRARY.load_grip_poses()
	var butt := Vector3(0.0, -0.070, 0.352)
	if weapon_id == "gewehr_98":
		butt = Vector3(0.0, -0.074, 0.352)
	poser.reset()
	if pose_style == "weary":
		poser.add_world_offset("pelvis", Vector3(0.0, -0.055, 0.0))
		poser.rotate_world("spine_01", Vector3.RIGHT, 6.0)
		poser.rotate_world("neck_01", Vector3.RIGHT, 4.0)
		poser.rotate_world("head", Vector3.RIGHT, 5.0)
	else:
		poser.add_world_offset("pelvis", Vector3(0.0, -0.025, 0.0))
	poser.rotate_world("pelvis", Vector3.UP, -8.0)
	poser.rotate_world("spine_01", Vector3.UP, -6.0)
	poser.rotate_world("spine_01", Vector3.RIGHT, 3.0)
	poser.rotate_world("spine_02", Vector3.UP, -8.0)
	poser.rotate_world("spine_02", Vector3.RIGHT, 3.0)
	poser.rotate_world("spine_03", Vector3.UP, -6.0)
	poser.rotate_world("spine_03", Vector3.RIGHT, 2.0)
	poser.rotate_world("neck_01", Vector3.UP, 8.0)
	poser.rotate_world("head", Vector3.UP, 10.0)
	poser.rotate_world("clavicle_l", Vector3.UP, -14.0)
	poser.solve_fk()
	poser.ik_leg("l", Vector3(0.17, 0.07, 0.15), Vector3(0.15, 0.35, 1.0), 8.0)
	poser.ik_leg("r", Vector3(-0.17, 0.07, -0.10), Vector3(-0.15, 0.35, 1.0), -22.0)
	poser.solve_fk()
	var aim := Vector3(0.50, -0.02, 1.0).normalized()
	if pose_style == "weary":
		aim = Vector3(0.42, -0.22, 1.0).normalized()
	var wb := _weapon_basis(aim, Vector3.UP)
	var anchor: Vector3 = poser.bone_pos("upperarm_r")
	var butt_world: Vector3 = anchor + Vector3(0.060, -0.045, 0.055)
	var xf := Transform3D(wb, butt_world - wb * butt)
	if not grip_doc.is_empty():
		poser.apply_weapon_fit_arm(grip_doc, weapon_id, "r", xf, Vector3(-0.62, -0.78, -0.55))
		poser.apply_weapon_fit_arm(grip_doc, weapon_id, "l", xf, Vector3(0.45, -0.95, -0.20))
	poser.solve_fk()
	poser.apply()
	return xf


func _pose_soldier(skeleton: Skeleton3D) -> void:
	if skeleton == null:
		return
	var poser = SOLDIER_POSER.new()
	poser.setup(skeleton)
	# Run the same pose recipe (also arms/hands for the grip). We only need the
	# side-effect on the skeleton here.
	_pose_rifle_and_get_weapon(poser, _weapon_id if _weapon_id != "" else CHARACTER_LIBRARY.weapon_id_for_faction(_character_faction))


func get_support_surface_grade() -> String:
	return "overcast_world"
