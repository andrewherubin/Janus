class_name MercenaryModelPreview
extends Control

## Reusable headless-safe 3D mercenary portrait preview (SubViewport + static
## rigged character model, unarmed showroom stance).

const MODEL_DIR := "res://game/assets/models/"
const CATEGORY_LIBRARY = preload("res://game/src/ui/ww1_character_library.gd")
const SOLDIER_POSER = preload("res://game/src/ui/ww1_soldier_poser.gd")
const FALLBACK_UNIFORM := Color(0.28, 0.31, 0.19, 1.0)
const FALLBACK_SKIN := Color(0.57, 0.42, 0.29, 1.0)
const FALLBACK_HELMET := Color(0.23, 0.26, 0.18, 1.0)
const RENDER_SUPERSAMPLE := 2.0
const RENDER_MAX_EDGE := 1280
const FALLBACK_RENDER_SIZE := Vector2i(640, 760)
const COMPACT_FALLBACK_RENDER_SIZE := Vector2i(192, 224)

var compact: bool = false
var force_fallback: bool = false
var use_rigged_assets: bool = true
var use_ww1_assets: bool = true
var armed: bool = false
var player_side: String = ""
var showroom_style: String = "studio"
var interactive: bool = true
var mesh_loader: Callable = Callable()
var _merc: MercenaryData = null
var _built: bool = false
var _use_models: bool = false
var _use_ww1_rig: bool = false
var _container: SubViewportContainer = null
var _viewport: SubViewport = null
var _environment: WorldEnvironment = null
var _camera: Camera3D = null
var _stage: Node3D = null
var _model_root: Node3D = null
var _character_actor: CharacterActor = null
var _character_asset_id: String = ""
var _character_faction: String = ""
var _character_lod: int = 0
var _ww1_root: Node3D = null
var _ww1_skeleton: Skeleton3D = null
var _ww1_mesh: MeshInstance3D = null
var _weapon_node: Node3D = null
var _showcase_animation: String = "idle"
var _frame: Panel = null
var _lights: Array[Light3D] = []
var _override_materials: Array[Material] = []
var _yaw_deg: float = 18.0
var _dragging: bool = false
var _last_mouse_x: float = 0.0
var _auto_rotate: bool = false
var _spin_speed: float = 20.0
var _render_active: bool = true

static var _backdrop_cache: Dictionary = {}


func _ready() -> void:
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(96.0, 120.0) if compact else Vector2(300.0, 320.0)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP if (interactive and not compact) else Control.MOUSE_FILTER_IGNORE
	ensure_built()
	_rebuild_model()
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


func _request_render() -> void:
	if _viewport == null or not _render_active:
		return
	if is_inside_tree() and not is_visible_in_tree():
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _update_processing() -> void:
	var keep_running := _merc != null and _auto_rotate
	set_process(keep_running)


func ensure_built() -> void:
	if _built:
		return
	_built = true
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(96.0, 120.0) if compact else Vector2(300.0, 320.0)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP if (interactive and not compact) else Control.MOUSE_FILTER_IGNORE
	_container = SubViewportContainer.new()
	_container.name = "PreviewContainer"
	_container.stretch = true
	_container.stretch_shrink = 1
	_container.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_container)

	_viewport = SubViewport.new()
	_viewport.name = "PreviewViewport"
	_viewport.own_world_3d = true
	_viewport.transparent_bg = false
	_viewport.size = COMPACT_FALLBACK_RENDER_SIZE if compact else FALLBACK_RENDER_SIZE
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_viewport.msaa_3d = Viewport.MSAA_2X if compact else Viewport.MSAA_4X
	_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	_viewport.use_debanding = true
	_viewport.scaling_3d_scale = 1.0
	_viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	_viewport.gui_disable_input = true
	_viewport.handle_input_locally = false
	_container.add_child(_viewport)

	var hall := _is_hall_style()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.030, 0.028, 0.022, 1.0) if hall else Color(0.032, 0.041, 0.036, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.58, 0.50, 0.38, 1.0) if hall else Color(0.52, 0.58, 0.55, 1.0)
	env.ambient_light_energy = 0.62 if hall else 0.68
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.06 if hall else 1.10
	env.tonemap_white = 1.36
	env.glow_enabled = not compact
	env.glow_intensity = 0.24 if hall else 0.20
	env.glow_bloom = 0.05 if hall else 0.035
	env.glow_hdr_threshold = 1.12
	env.ssao_enabled = not compact
	env.ssao_radius = 0.48
	env.ssao_intensity = 1.45
	env.ssao_power = 1.45
	_environment = WorldEnvironment.new()
	_environment.name = "PreviewEnvironment"
	_environment.environment = env
	_viewport.add_child(_environment)

	_build_showroom_backdrop()

	var key := DirectionalLight3D.new()
	key.name = "KeyLight"
	key.light_color = Color(1.0, 0.89, 0.72, 1.0) if hall else Color(0.98, 0.95, 0.88, 1.0)
	key.light_energy = 1.72 if hall else 1.58
	key.rotation_degrees = Vector3(-42.0, -34.0, 0.0)
	key.shadow_enabled = not compact
	key.directional_shadow_max_distance = 6.0
	key.shadow_blur = 2.2
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_viewport.add_child(key)
	_lights.append(key)

	var fill := OmniLight3D.new()
	fill.name = "FillLight"
	fill.position = Vector3(1.55, 1.05, 2.05)
	fill.light_color = Color(0.72, 0.76, 0.84, 1.0) if hall else Color(0.64, 0.74, 0.86, 1.0)
	fill.light_energy = 0.72 if hall else 0.85
	fill.omni_range = 6.5
	fill.omni_attenuation = 1.35
	_viewport.add_child(fill)
	_lights.append(fill)

	var rim := OmniLight3D.new()
	rim.name = "RimLight"
	rim.position = Vector3(-1.30, 1.35, -1.15)
	rim.light_color = Color(1.0, 0.76, 0.46, 1.0) if hall else Color(0.94, 0.84, 0.64, 1.0)
	rim.light_energy = 1.75 if hall else 1.45
	rim.omni_range = 5.5
	rim.omni_attenuation = 1.2
	_viewport.add_child(rim)
	_lights.append(rim)

	var face_fill := OmniLight3D.new()
	face_fill.name = "FaceFillLight"
	face_fill.position = Vector3(-0.45, 0.75, 2.65)
	face_fill.light_color = Color(0.96, 0.90, 0.82, 1.0) if hall else Color(0.86, 0.90, 0.94, 1.0)
	face_fill.light_energy = 0.32 if hall else 0.38
	face_fill.omni_range = 4.5
	face_fill.omni_attenuation = 1.5
	_viewport.add_child(face_fill)
	_lights.append(face_fill)

	var rim_cool := OmniLight3D.new()
	rim_cool.name = "RimFillLight"
	rim_cool.position = Vector3(1.20, 1.15, -1.25)
	rim_cool.light_color = Color(0.58, 0.72, 0.88, 1.0) if not hall else Color(0.66, 0.58, 0.46, 1.0)
	rim_cool.light_energy = 0.65 if not hall else 0.42
	rim_cool.omni_range = 5.0
	rim_cool.omni_attenuation = 1.3
	_viewport.add_child(rim_cool)
	_lights.append(rim_cool)

	if hall and not compact:
		var spotlight := SpotLight3D.new()
		spotlight.name = "HallSpotlight"
		spotlight.position = Vector3(0.0, 2.55, 0.35)
		spotlight.rotation_degrees = Vector3(-62.0, 0.0, 0.0)
		spotlight.light_color = Color(1.0, 0.84, 0.58, 1.0)
		spotlight.light_energy = 2.2
		spotlight.spot_range = 6.5
		spotlight.spot_angle = 28.0
		spotlight.spot_attenuation = 1.2
		spotlight.shadow_enabled = true
		_viewport.add_child(spotlight)
		_lights.append(spotlight)

	_stage = Node3D.new()
	_stage.name = "Stage"
	_viewport.add_child(_stage)
	_build_pedestal()

	_camera = Camera3D.new()
	_camera.name = "PreviewCamera"
	_camera.fov = 30.0
	_camera.near = 0.05
	_camera.far = 30.0
	_camera.position = Vector3(0.0, 0.12, 3.72)
	_camera.rotation_degrees = Vector3(-0.6, 0.0, 0.0)
	_viewport.add_child(_camera)
	_camera.current = true

	_frame = Panel.new()
	_frame.name = "PreviewFrame"
	_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame_style := StyleBoxFlat.new()
	frame_style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	frame_style.border_color = Color(0.74, 0.62, 0.36, 0.55) if hall else Color(0.46, 0.42, 0.26, 0.62)
	frame_style.set_border_width_all(1)
	frame_style.set_corner_radius_all(4)
	frame_style.draw_center = false
	_frame.add_theme_stylebox_override("panel", frame_style)
	add_child(_frame)

	if not compact and interactive:
		var hint_glyph := UITheme.make_glyph("rotate", 15.0, Color(0.74, 0.72, 0.58, 1.0), 0.68)
		hint_glyph.name = "DragHint"
		hint_glyph.tooltip_text = "Drag to rotate"
		hint_glyph.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		hint_glyph.offset_left = -26.0
		hint_glyph.offset_top = -24.0
		hint_glyph.offset_right = -6.0
		hint_glyph.offset_bottom = -4.0
		add_child(hint_glyph)

	_update_render_size()


func _is_hall_style() -> bool:
	return showroom_style == "hall"


func _display_size_for_render() -> Vector2:
	if size.x >= 1.0 and size.y >= 1.0:
		return size
	if custom_minimum_size.x >= 1.0 and custom_minimum_size.y >= 1.0:
		return custom_minimum_size
	return Vector2(96.0, 120.0) if compact else Vector2(300.0, 320.0)


func get_render_scale() -> float:
	return RENDER_SUPERSAMPLE


func _render_target_size(display: Vector2) -> Vector2i:
	var target := Vector2i(
		maxi(1, int(round(display.x * RENDER_SUPERSAMPLE))),
		maxi(1, int(round(display.y * RENDER_SUPERSAMPLE)))
	)
	var max_edge := 512 if compact else RENDER_MAX_EDGE
	var long_edge := maxi(target.x, target.y)
	if long_edge > max_edge:
		var shrink := float(max_edge) / float(long_edge)
		target = Vector2i(maxi(1, int(round(float(target.x) * shrink))), maxi(1, int(round(float(target.y) * shrink))))
	return target


func _update_render_size() -> void:
	if _container == null or _viewport == null:
		return
	var display := _display_size_for_render()
	var target := _render_target_size(display)
	_container.position = Vector2.ZERO
	_container.size = Vector2(target)
	_container.scale = Vector2(display.x / float(maxi(1, target.x)), display.y / float(maxi(1, target.y)))
	if not _container.is_inside_tree():
		_container.notification(Control.NOTIFICATION_RESIZED)


static func _create_backdrop_texture(hall: bool) -> ImageTexture:
	var cache_key := "hall" if hall else "studio"
	if _backdrop_cache.has(cache_key):
		return _backdrop_cache[cache_key] as ImageTexture
	var width := 220
	var height := 300
	var image := Image.create(width, height, false, Image.FORMAT_RGBA8)
	for y in range(height):
		var fy := float(y) / float(height - 1)
		for x in range(width):
			var fx := float(x) / float(width - 1)
			var dx := (fx - 0.5) * 1.34
			var dy := (fy - 0.43) * 1.02
			var dist := sqrt(dx * dx + dy * dy)
			var glow := clampf(1.0 - dist / 0.78, 0.0, 1.0)
			glow = glow * glow * (3.0 - 2.0 * glow)
			var base: Color
			if hall:
				base = Color(0.052, 0.042, 0.031, 1.0).lerp(Color(0.34, 0.25, 0.145, 1.0), glow * 0.72)
			else:
				base = Color(0.030, 0.039, 0.034, 1.0).lerp(Color(0.19, 0.22, 0.18, 1.0), glow * 0.62)
			var floor_dark := clampf((fy - 0.68) / 0.32, 0.0, 1.0)
			base = base.darkened(floor_dark * 0.32)
			var noise := fposmod(sin(float(x * 12.9898 + y * 78.233)) * 43758.5453, 1.0) - 0.5
			var grain := noise * 0.024
			var value := Color(
				clampf(base.r + grain, 0.0, 1.0),
				clampf(base.g + grain, 0.0, 1.0),
				clampf(base.b + grain, 0.0, 1.0),
				1.0
			)
			image.set_pixel(x, y, value)
	var texture := ImageTexture.create_from_image(image)
	_backdrop_cache[cache_key] = texture
	return texture


func _build_showroom_backdrop() -> void:
	var hall := _is_hall_style()
	var backdrop := MeshInstance3D.new()
	backdrop.name = "ShowroomBackdrop"
	var wall_mesh := QuadMesh.new()
	wall_mesh.size = Vector2(7.8, 4.8)
	backdrop.mesh = wall_mesh
	backdrop.position = Vector3(0.0, 0.72, -1.65)
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_texture = _create_backdrop_texture(hall)
	wall_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wall_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	backdrop.material_override = wall_mat
	backdrop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_viewport.add_child(backdrop)

	var floor_plane := MeshInstance3D.new()
	floor_plane.name = "ShowroomFloor"
	var plane_mesh := PlaneMesh.new()
	plane_mesh.size = Vector2(9.0, 9.0)
	floor_plane.mesh = plane_mesh
	floor_plane.position = Vector3(0.0, -0.86, 0.0)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.090, 0.080, 0.064, 1.0) if hall else Color(0.062, 0.072, 0.066, 1.0)
	floor_mat.roughness = 0.88
	floor_mat.metallic = 0.07
	floor_plane.material_override = floor_mat
	floor_plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_viewport.add_child(floor_plane)

	# Framed wall panels / pilasters give the studio depth without external art.
	var trim_color := Color(0.24, 0.19, 0.11, 1.0) if hall else Color(0.14, 0.17, 0.14, 1.0)
	for side in [-1.0, 1.0]:
		var column := MeshInstance3D.new()
		column.name = "ShowroomPilaster%s" % ("L" if side < 0.0 else "R")
		var column_mesh := BoxMesh.new()
		column_mesh.size = Vector3(0.24, 3.9, 0.16)
		column.mesh = column_mesh
		column.position = Vector3(side * 1.52, 0.78, -1.48)
		var col_mat := StandardMaterial3D.new()
		col_mat.albedo_color = trim_color
		col_mat.roughness = 0.72
		col_mat.metallic = 0.18
		column.material_override = col_mat
		column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_viewport.add_child(column)
		var inlay := MeshInstance3D.new()
		inlay.name = "ShowroomInlay%s" % ("L" if side < 0.0 else "R")
		var inlay_mesh := BoxMesh.new()
		inlay_mesh.size = Vector3(0.022, 3.5, 0.03)
		inlay.mesh = inlay_mesh
		inlay.position = Vector3(side * 1.37, 0.78, -1.44)
		var inlay_mat := StandardMaterial3D.new()
		inlay_mat.albedo_color = Color(0.62, 0.50, 0.27, 1.0) if hall else Color(0.40, 0.36, 0.23, 1.0)
		inlay_mat.roughness = 0.42
		inlay_mat.metallic = 0.62
		inlay.material_override = inlay_mat
		inlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_viewport.add_child(inlay)
	if hall:
		var lintel := MeshInstance3D.new()
		lintel.name = "ShowroomLintel"
		var lintel_mesh := BoxMesh.new()
		lintel_mesh.size = Vector3(3.05, 0.075, 0.14)
		lintel.mesh = lintel_mesh
		lintel.position = Vector3(0.0, 1.24, -1.46)
		var lintel_mat := StandardMaterial3D.new()
		lintel_mat.albedo_color = Color(0.38, 0.29, 0.16, 1.0)
		lintel_mat.roughness = 0.55
		lintel_mat.metallic = 0.32
		lintel.material_override = lintel_mat
		lintel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_viewport.add_child(lintel)


func _build_pedestal() -> void:
	var hall := _is_hall_style()
	var base := MeshInstance3D.new()
	base.name = "Pedestal"
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = 0.68
	base_mesh.bottom_radius = 0.74
	base_mesh.height = 0.075
	base_mesh.radial_segments = 64
	base.mesh = base_mesh
	base.position = Vector3(0.0, -0.835, 0.0)
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.084, 0.076, 0.062, 1.0) if hall else Color(0.066, 0.077, 0.070, 1.0)
	base_mat.roughness = 0.85
	base_mat.metallic = 0.08
	base.material_override = base_mat
	_viewport.add_child(base)

	var rim := MeshInstance3D.new()
	rim.name = "PedestalRim"
	var rim_mesh := CylinderMesh.new()
	rim_mesh.top_radius = 0.70
	rim_mesh.bottom_radius = 0.715
	rim_mesh.height = 0.022
	rim_mesh.radial_segments = 64
	rim.mesh = rim_mesh
	rim.position = Vector3(0.0, -0.798, 0.0)
	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.68, 0.55, 0.29, 1.0) if hall else Color(0.52, 0.45, 0.27, 1.0)
	rim_mat.roughness = 0.36
	rim_mat.metallic = 0.62
	rim.material_override = rim_mat
	_viewport.add_child(rim)

	var inner := MeshInstance3D.new()
	inner.name = "PedestalInset"
	var inner_mesh := CylinderMesh.new()
	inner_mesh.top_radius = 0.50
	inner_mesh.bottom_radius = 0.50
	inner_mesh.height = 0.006
	inner_mesh.radial_segments = 64
	inner.mesh = inner_mesh
	inner.position = Vector3(0.0, -0.786, 0.0)
	var inner_mat := StandardMaterial3D.new()
	inner_mat.albedo_color = Color(0.050, 0.046, 0.038, 1.0) if hall else Color(0.046, 0.056, 0.050, 1.0)
	inner_mat.roughness = 0.82
	inner_mat.metallic = 0.06
	inner.material_override = inner_mat
	_viewport.add_child(inner)


func set_merc(merc: MercenaryData) -> void:
	_merc = merc
	ensure_built()
	_rebuild_model()
	if _container != null:
		_container.visible = merc != null
	_update_processing()
	_request_render()


func set_player_side(side: String) -> void:
	var clean := side.strip_edges()
	if clean == player_side:
		return
	player_side = clean
	if _merc != null:
		_rebuild_model()
		_request_render()


func set_showroom_style(style: String) -> void:
	showroom_style = "hall" if style == "hall" else "studio"


func get_showroom_style() -> String:
	return showroom_style


func set_interactive(value: bool) -> void:
	interactive = value
	if _built:
		mouse_filter = Control.MOUSE_FILTER_STOP if (interactive and not compact) else Control.MOUSE_FILTER_IGNORE
		var hint := get_node_or_null("DragHint") as Control
		if hint != null:
			hint.visible = interactive and not compact


func get_player_side() -> String:
	return player_side


func set_armed(value: bool) -> void:
	if armed == value:
		return
	armed = value
	if _merc != null:
		_rebuild_model()
		_request_render()


func is_armed() -> bool:
	return armed


func get_merc() -> MercenaryData:
	return _merc


func is_using_models() -> bool:
	return _use_models


func is_using_rigged_models() -> bool:
	if _use_ww1_rig and _ww1_root != null and _ww1_skeleton != null:
		return true
	return _character_actor != null and _character_actor.is_valid_actor()


func is_using_ww1_rig() -> bool:
	return _use_ww1_rig and _ww1_root != null and _ww1_skeleton != null


func get_character_asset_id() -> String:
	return _character_asset_id


func get_character_faction() -> String:
	return _character_faction


func get_character_lod() -> int:
	return _character_lod


func get_character_asset_path() -> String:
	if _character_faction == "":
		return ""
	return CATEGORY_LIBRARY.asset_path(_character_faction, _character_lod)


func get_character_skeleton() -> Skeleton3D:
	return _ww1_skeleton


func get_character_mesh() -> MeshInstance3D:
	return _ww1_mesh


func get_weapon_node() -> Node3D:
	return _weapon_node


func get_character_actor() -> CharacterActor:
	return _character_actor


func get_animation_player() -> AnimationPlayer:
	return _character_actor.animation_player if _character_actor != null else null


func get_showcase_animation() -> String:
	return _showcase_animation


func set_showcase_animation(anim_name: String) -> void:
	_showcase_animation = anim_name if anim_name in ["walk", "run", "idle"] else "idle"
	if _character_actor != null:
		_character_actor.advance_showcase(0.0, _showcase_animation)
	_update_processing()
	_request_render()


func get_viewport_node() -> SubViewport:
	return _viewport


func get_container() -> SubViewportContainer:
	return _container


func get_stage() -> Node3D:
	return _stage


func get_model_root() -> Node3D:
	return _model_root


func get_camera() -> Camera3D:
	return _camera


func get_world_environment() -> WorldEnvironment:
	return _environment


func get_light_nodes() -> Array[Light3D]:
	return _lights.duplicate()


func get_yaw_degrees() -> float:
	return _yaw_deg


func set_auto_rotate(enabled: bool) -> void:
	_auto_rotate = enabled
	_update_processing()


func rotate_by(delta_degrees: float) -> void:
	_yaw_deg = fmod(_yaw_deg + delta_degrees, 360.0)
	_apply_yaw()


func _apply_yaw() -> void:
	if _model_root != null:
		_model_root.rotation_degrees = Vector3(0.0, _yaw_deg, 0.0)
		if _render_active:
			_request_render()


func _retain_surface_overrides(mesh_instance: MeshInstance3D) -> void:
	if mesh_instance == null or mesh_instance.mesh == null:
		return
	for surface_index in range(mesh_instance.mesh.get_surface_count()):
		var mat := mesh_instance.get_surface_override_material(surface_index)
		if mat != null:
			_override_materials.append(mat)


func _process(delta: float) -> void:
	if _merc == null or _model_root == null or _dragging:
		return
	if _auto_rotate:
		_yaw_deg = fmod(_yaw_deg + _spin_speed * delta, 360.0)
		_apply_yaw()
	if _showcase_animation != "idle" and _character_actor != null and _character_actor.is_valid_actor():
		_character_actor.advance_showcase(delta, _showcase_animation)
		_request_render()


func _gui_input(event: InputEvent) -> void:
	if compact or not interactive:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			_last_mouse_x = mb.position.x
			if is_inside_tree():
				accept_event()
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		var dx := mm.position.x - _last_mouse_x
		_last_mouse_x = mm.position.x
		rotate_by(dx * 0.6)
		if is_inside_tree():
			accept_event()


func _release_model_root() -> void:
	if _model_root != null:
		if _character_actor != null and _character_actor.mesh_instance != null and _character_actor.mesh_instance.mesh != null:
			var rig_mesh := _character_actor.mesh_instance
			for surface_index in range(rig_mesh.mesh.get_surface_count()):
				rig_mesh.set_surface_override_material(surface_index, null)
		if _model_root.get_parent() != null:
			_model_root.get_parent().remove_child(_model_root)
		_model_root.free()
	_model_root = null
	_character_actor = null
	_ww1_root = null
	_ww1_skeleton = null
	_ww1_mesh = null
	_weapon_node = null
	_use_ww1_rig = false
	_character_faction = ""
	_character_lod = 0


func _rebuild_model() -> void:
	_release_model_root()
	_override_materials.clear()
	_use_models = false
	_use_ww1_rig = false
	_character_actor = null
	_character_asset_id = ""
	if _stage == null:
		return
	_model_root = Node3D.new()
	_model_root.name = "Character"
	_model_root.rotation_degrees = Vector3(0.0, _yaw_deg, 0.0)
	_stage.add_child(_model_root)
	if _merc == null:
		_request_render()
		return
	var rigged := _build_ww1_character(_model_root, _merc)
	if not rigged.is_empty():
		_use_models = true
		_request_render()
		return
	var result := _build_character(_model_root, _merc)
	_use_models = bool(result.get("use_models", false))
	_request_render()


func _build_ww1_character(parent: Node3D, merc: MercenaryData) -> Dictionary:
	if force_fallback or not use_rigged_assets or not use_ww1_assets or merc == null:
		return {}
	if not CATEGORY_LIBRARY.asset_exists(CATEGORY_LIBRARY.faction_for_merc(merc, player_side), 1 if compact else 0):
		var fallback_faction := CATEGORY_LIBRARY.faction_for_merc(merc, player_side)
		if not CATEGORY_LIBRARY.asset_exists(fallback_faction, 0):
			return {}
	var faction := CATEGORY_LIBRARY.faction_for_merc(merc, player_side)
	var lod := 1 if compact else 0
	var rig := CATEGORY_LIBRARY.load_character(faction, lod)
	if rig.is_empty() and lod != 0:
		faction = CATEGORY_LIBRARY.faction_for_merc(merc, player_side)
		rig = CATEGORY_LIBRARY.load_character(faction, 0)
		lod = 0
	if rig.is_empty():
		return {}
	var node := rig.get("root") as Node3D
	var skeleton := rig.get("skeleton") as Skeleton3D
	var mesh := rig.get("mesh") as MeshInstance3D
	if node == null or skeleton == null or mesh == null:
		if node != null:
			node.free()
		return {}
	node.name = "CharacterRig"
	node.position = Vector3(0.0, -0.80 - float(rig.get("feet_offset_y", 0.0)), 0.0)
	parent.add_child(node)
	_ww1_root = node
	_ww1_skeleton = skeleton
	_ww1_mesh = mesh
	_character_faction = faction
	_character_lod = lod
	_character_asset_id = str(rig.get("asset_id", ""))
	_use_ww1_rig = true
	_apply_ww1_material(merc, faction)
	if armed:
		_attach_armed_weapon(faction, skeleton, node)
	else:
		_pose_preview_idle(skeleton)
	return {"use_models": true, "faction": faction, "lod": lod, "asset_id": _character_asset_id}


func _apply_ww1_material(merc: MercenaryData, faction: String) -> void:
	if _ww1_mesh == null or _ww1_mesh.mesh == null:
		return
	var tint := CATEGORY_LIBRARY.identity_tint(merc, faction)
	for surface_index in range(_ww1_mesh.mesh.get_surface_count()):
		var source := _ww1_mesh.mesh.surface_get_material(surface_index)
		if source is StandardMaterial3D:
			var mat := (source as StandardMaterial3D).duplicate() as StandardMaterial3D
			if mat == null:
				continue
			mat.resource_name = "ww1_character"
			mat.albedo_color = tint
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			_ww1_mesh.set_surface_override_material(surface_index, mat)
			_override_materials.append(mat)


func _pose_preview_idle(skeleton: Skeleton3D) -> void:
	if skeleton == null:
		return
	var poser = SOLDIER_POSER.new()
	poser.setup(skeleton)
	var grip_doc: Dictionary = CATEGORY_LIBRARY.load_grip_poses()
	poser.reset()
	poser.rotate_world("spine_01", Vector3.RIGHT, 1.0)
	poser.rotate_world("head", Vector3.UP, -4.0)
	poser.solve_fk()
	poser.ik_leg("l", Vector3(0.15, 0.04, 0.02), Vector3(0.15, 0.35, 1.0), 6.0)
	poser.ik_leg("r", Vector3(-0.15, 0.04, -0.02), Vector3(-0.15, 0.35, 1.0), -8.0)
	poser.solve_fk()
	poser.ik_arm_oriented("l", Vector3(0.25, 0.84, 0.06), Vector3(0.04, -1.0, 0.02), Vector3(-1.0, 0.0, 0.0), Vector3(0.24, -0.80, -0.55))
	poser.ik_arm_oriented("r", Vector3(-0.25, 0.83, 0.06), Vector3(-0.04, -1.0, 0.02), Vector3(1.0, 0.0, 0.0), Vector3(-0.24, -0.80, -0.55))
	poser.solve_fk()
	if not grip_doc.is_empty():
		poser.apply_grip_pose(grip_doc, "", "relaxed")
		poser.solve_fk()
	poser.apply()


func _attach_armed_weapon(faction: String, skeleton: Skeleton3D, root: Node3D) -> void:
	if skeleton == null or root == null:
		return
	var weapon_id: String = CATEGORY_LIBRARY.weapon_id_for_faction(faction)
	var weapon: Node3D = CATEGORY_LIBRARY.load_weapon(weapon_id)
	if weapon == null:
		return
	weapon.name = "Gun"
	var sling := weapon.find_child("Sling", true, false)
	if sling is Node3D:
		(sling as Node3D).visible = false
	var poser = SOLDIER_POSER.new()
	poser.setup(skeleton)
	var xf := _pose_preview_rifle(poser, weapon_id)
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


func _pose_preview_rifle(poser, weapon_id: String) -> Transform3D:
	var grip_doc: Dictionary = CATEGORY_LIBRARY.load_grip_poses()
	var butt := Vector3(0.0, -0.070, 0.352)
	if weapon_id == "gewehr_98":
		butt = Vector3(0.0, -0.074, 0.352)
	poser.reset()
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


func _model_mesh(model_name: String) -> Mesh:
	if force_fallback or model_name == "":
		return null
	if mesh_loader.is_valid():
		var custom: Variant = mesh_loader.call(model_name)
		return custom as Mesh if custom is Mesh else null
	var path := MODEL_DIR + model_name + ".obj"
	if not ResourceLoader.exists(path):
		return null
	var res = load(path)
	if res is Mesh:
		return res as Mesh
	return null


func _build_character(parent: Node3D, merc: MercenaryData) -> Dictionary:
	if not force_fallback:
		var torso_mesh := _model_mesh("ally_torso")
		var leg_mesh := _model_mesh("ally_leg")
		var arm_l_mesh := _model_mesh("ally_arm_l")
		var arm_r_mesh := _model_mesh("ally_arm_r")
		if torso_mesh != null and leg_mesh != null and arm_l_mesh != null and arm_r_mesh != null:
			return _build_modular_character(parent, merc, torso_mesh, leg_mesh, arm_l_mesh, arm_r_mesh)
	return _build_primitive_character(parent, merc)


func _build_modular_character(
	parent: Node3D,
	merc: MercenaryData,
	torso_mesh: Mesh,
	leg_mesh: Mesh,
	arm_l_mesh: Mesh,
	arm_r_mesh: Mesh
) -> Dictionary:
	var torso := MeshInstance3D.new()
	torso.name = "Torso"
	torso.mesh = torso_mesh
	parent.add_child(torso)

	var leg_l := MeshInstance3D.new()
	leg_l.name = "LegL"
	leg_l.mesh = leg_mesh
	leg_l.position = Vector3(-0.125, 0.0, 0.0)
	parent.add_child(leg_l)

	var leg_r := MeshInstance3D.new()
	leg_r.name = "LegR"
	leg_r.mesh = leg_mesh
	leg_r.position = Vector3(0.125, 0.0, 0.0)
	parent.add_child(leg_r)

	var arm_l := MeshInstance3D.new()
	arm_l.name = "ArmL"
	arm_l.mesh = arm_l_mesh
	arm_l.position = Vector3(-0.245, 0.37, 0.0)
	parent.add_child(arm_l)

	var arm_r := MeshInstance3D.new()
	arm_r.name = "ArmR"
	arm_r.mesh = arm_r_mesh
	arm_r.position = Vector3(0.245, 0.37, 0.0)
	parent.add_child(arm_r)

	var meshes: Array[MeshInstance3D] = [torso, leg_l, leg_r, arm_l, arm_r]
	for item in meshes:
		apply_appearance_overrides(item, merc, player_side)
		_retain_surface_overrides(item)

	build_style_attachments(parent, merc, player_side)
	return {"use_models": true, "meshes": meshes}


func _build_primitive_character(parent: Node3D, merc: MercenaryData) -> Dictionary:
	var side := player_side if player_side.strip_edges() != "" else EraContext.default_side()
	var palette := IdentityRules.side_palette(side)
	var tier := str(merc.kit.tier) if merc != null and merc.kit != null else "issue"
	var helmet_variant := IdentityRules.helmet_variant_for_side(side, tier)
	var uniform := IdentityRules.uniform_color(palette)
	var uniform_dark := IdentityRules.uniform_dark_color(palette)
	var skin_tone := merc.look.skin_tone if merc != null and merc.look != null else "tan"
	var skin := IdentityRules.skin_color(skin_tone)
	var helmet := IdentityRules.helmet_color(helmet_variant, palette)
	var accent := IdentityRules.side_accent(side)

	var torso := _box_mesh(parent, "FallbackTorso", Vector3(0.48, 0.62, 0.28), Vector3(0.0, 0.10, 0.0), uniform)
	_box_mesh(parent, "FallbackBelt", Vector3(0.50, 0.07, 0.30), Vector3(0.0, -0.19, 0.0), Color(0.16, 0.12, 0.08, 1.0))
	_box_mesh(parent, "FallbackChestRig", Vector3(0.34, 0.18, 0.06), Vector3(0.0, 0.16, 0.17), uniform_dark)

	var head := MeshInstance3D.new()
	head.name = "FallbackHead"
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.16
	head_mesh.height = 0.32
	head_mesh.radial_segments = 16
	head_mesh.rings = 8
	head.mesh = head_mesh
	head.position = Vector3(0.0, 0.58, 0.0)
	head.material_override = _flat_material(skin)
	parent.add_child(head)

	var helmet_inst := MeshInstance3D.new()
	helmet_inst.name = "FallbackHelmet"
	var helmet_mesh := SphereMesh.new()
	helmet_mesh.radius = 0.195
	helmet_mesh.height = 0.26
	helmet_mesh.radial_segments = 16
	helmet_mesh.rings = 8
	helmet_inst.mesh = helmet_mesh
	helmet_inst.position = Vector3(0.0, 0.675, -0.01)
	helmet_inst.scale = Vector3(1.04, 0.86, 1.08)
	helmet_inst.material_override = _flat_material(helmet)
	parent.add_child(helmet_inst)

	for sx in [-0.12, 0.12]:
		_box_mesh(parent, "FallbackLeg", Vector3(0.17, 0.60, 0.20), Vector3(sx, -0.49, 0.0), uniform_dark)
		_box_mesh(parent, "FallbackBoot", Vector3(0.18, 0.12, 0.28), Vector3(sx, -0.74, 0.04), Color(0.12, 0.09, 0.07, 1.0))
	for sx2 in [-0.31, 0.31]:
		_box_mesh(parent, "FallbackArm", Vector3(0.13, 0.50, 0.16), Vector3(sx2, 0.10, 0.0), uniform)
	_box_mesh(parent, "FallbackAccent", Vector3(0.26, 0.05, 0.03), Vector3(0.0, 0.30, 0.155), accent)
	build_style_attachments(parent, merc, side)
	return {"use_models": false, "meshes": [torso]}


func _box_mesh(
	parent: Node3D,
	node_name: String,
	box_size: Vector3,
	pos: Vector3,
	color: Color
) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = box_size
	var inst := MeshInstance3D.new()
	inst.name = node_name
	inst.mesh = box
	inst.position = pos
	inst.material_override = _flat_material(color)
	parent.add_child(inst)
	return inst


static func _flat_material(color: Color, surface_kind: String = "cloth") -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	if surface_kind == "skin":
		mat.resource_name = "skin"
		mat.albedo_color = color
		mat.roughness = 0.62
		return mat
	if surface_kind == "metal":
		mat.resource_name = "brass"
		mat.albedo_color = color
		mat.roughness = 0.52
		mat.metallic = 0.45
		return mat
	mat.resource_name = "uniform_ally_dark"
	mat.albedo_color = color
	mat.roughness = 0.86
	return mat


static func appearance_tint_for_material(mat_name: String, merc: MercenaryData, side: String = "") -> Variant:
	if merc == null:
		return null
	var resolved_side := side if side.strip_edges() != "" else EraContext.default_side()
	var palette := IdentityRules.side_palette(resolved_side)
	var tier := str(merc.kit.tier) if merc.kit != null else "issue"
	var helmet_variant := IdentityRules.helmet_variant_for_side(resolved_side, tier)
	match mat_name:
		"uniform_ally", "sleeve_ally":
			return IdentityRules.uniform_color(palette)
		"uniform_ally_dark":
			return IdentityRules.uniform_dark_color(palette)
		"skin", "skin_dark":
			return IdentityRules.skin_color(merc.look.skin_tone if merc.look != null else "tan")
		"helmet_ally":
			return IdentityRules.helmet_color(helmet_variant, palette)
		_:
			return null


static func apply_appearance_overrides(mesh_instance: MeshInstance3D, merc: MercenaryData, side: String = "") -> int:
	if mesh_instance == null or mesh_instance.mesh == null or merc == null:
		return 0
	return CharacterMaterialLibrary.apply_to_mesh(mesh_instance, merc, 0.0, side)


static func build_style_attachments(root: Node3D, merc: MercenaryData, side: String = "") -> Node3D:
	if root == null or merc == null:
		return null
	var existing := root.get_node_or_null("AppearanceStyle")
	if existing is Node3D:
		return existing as Node3D
	var style_root := Node3D.new()
	style_root.name = "AppearanceStyle"
	root.add_child(style_root)
	_add_helmet_attachments(style_root, merc, side)
	_add_gear_attachments(style_root, merc)
	_add_pattern_attachments(style_root, merc, side)
	return style_root


static func _style_group(parent: Node3D, group_name: String) -> Node3D:
	var group := Node3D.new()
	group.name = group_name
	parent.add_child(group)
	return group


static func _style_mesh(
	parent: Node3D,
	mesh: Mesh,
	pos: Vector3,
	color: Color,
	rot_deg: Vector3 = Vector3.ZERO,
	scale_v: Vector3 = Vector3.ONE
) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = CharacterMaterialLibrary.build_material("canvas", color)
	instance.position = pos
	instance.rotation_degrees = rot_deg
	instance.scale = scale_v
	parent.add_child(instance)
	return instance


static func _style_box(
	parent: Node3D,
	box_size: Vector3,
	pos: Vector3,
	color: Color,
	rot_deg: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = box_size
	return _style_mesh(parent, box, pos, color, rot_deg)


static func _style_cylinder(
	parent: Node3D,
	radius: float,
	height: float,
	pos: Vector3,
	color: Color,
	rot_deg: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = height
	cylinder.radial_segments = 12
	return _style_mesh(parent, cylinder, pos, color, rot_deg)


static func _add_helmet_attachments(parent: Node3D, merc: MercenaryData, side: String = "") -> void:
	var resolved_side := side if side.strip_edges() != "" else EraContext.default_side()
	var palette := IdentityRules.side_palette(resolved_side)
	var tier := str(merc.kit.tier) if merc.kit != null else "issue"
	var helmet_variant := IdentityRules.helmet_variant_for_side(resolved_side, tier)
	match helmet_variant:
		"netted", "brodie_netted", "stahlhelm_netted":
			var netted_name := helmet_variant
			var group := _style_group(parent, "Helmet_%s" % netted_name)
			var band := TorusMesh.new()
			band.inner_radius = 0.165
			band.outer_radius = 0.198
			band.rings = 20
			band.ring_segments = 6
			_style_mesh(group, band, Vector3(0.0, 0.725, 0.0), Color(0.12, 0.14, 0.10, 1.0), Vector3.ZERO, Vector3(1.0, 1.0, 1.12))
			_style_box(group, Vector3(0.36, 0.02, 0.03), Vector3(0.0, 0.775, 0.03), Color(0.16, 0.18, 0.12, 1.0))
			_style_box(group, Vector3(0.03, 0.02, 0.40), Vector3(0.0, 0.775, 0.0), Color(0.16, 0.18, 0.12, 1.0))
			_style_box(group, Vector3(0.04, 0.07, 0.04), Vector3(-0.18, 0.69, -0.03), Color(0.10, 0.11, 0.08, 1.0))
		"field_cap":
			var cap_group := _style_group(parent, "Helmet_field_cap")
			var dark := IdentityRules.uniform_dark_color(palette)
			_style_cylinder(cap_group, 0.165, 0.09, Vector3(0.0, 0.80, 0.0), dark)
			_style_box(cap_group, Vector3(0.28, 0.028, 0.16), Vector3(0.0, 0.69, 0.19), dark)
			_style_box(cap_group, Vector3(0.04, 0.04, 0.02), Vector3(0.0, 0.79, 0.16), Color(0.78, 0.62, 0.24, 1.0))
		"brodie":
			var brodie_group := _style_group(parent, "Helmet_brodie")
			var brodie_color := IdentityRules.helmet_color("brodie", palette)
			var brodie_dome := SphereMesh.new()
			brodie_dome.radius = 0.19
			brodie_dome.height = 0.16
			_style_mesh(brodie_group, brodie_dome, Vector3(0.0, 0.74, 0.0), brodie_color)
			_style_cylinder(brodie_group, 0.23, 0.025, Vector3(0.0, 0.70, 0.0), brodie_color.darkened(0.12))
		"stahlhelm":
			var stahl_group := _style_group(parent, "Helmet_stahlhelm")
			var stahl_color := IdentityRules.helmet_color("stahlhelm", palette)
			var stahl_dome := SphereMesh.new()
			stahl_dome.radius = 0.19
			stahl_dome.height = 0.22
			_style_mesh(stahl_group, stahl_dome, Vector3(0.0, 0.73, 0.0), stahl_color)
			_style_box(stahl_group, Vector3(0.36, 0.035, 0.05), Vector3(0.0, 0.70, 0.17), stahl_color.darkened(0.12))
			_style_box(stahl_group, Vector3(0.05, 0.025, 0.22), Vector3(0.0, 0.78, 0.05), stahl_color.lightened(0.05))
		_:
			var standard_group := _style_group(parent, "Helmet_standard")
			_style_box(standard_group, Vector3(0.045, 0.04, 0.03), Vector3(0.0, 0.705, 0.205), Color(0.30, 0.31, 0.27, 1.0))


static func _add_gear_attachments(parent: Node3D, merc: MercenaryData) -> void:
	var marker := IdentityRules.pattern_gear_marker(str(merc.kit.pattern_id) if merc.kit != null else "line")
	var group := _style_group(parent, "Gear_%s" % marker)
	match marker:
		"ammo_bandolier":
			_style_box(group, Vector3(0.055, 0.46, 0.03), Vector3(0.0, 0.25, 0.165), Color(0.29, 0.19, 0.10, 1.0), Vector3(0.0, 0.0, -32.0))
			_style_box(group, Vector3(0.035, 0.06, 0.022), Vector3(-0.105, 0.36, 0.185), Color(0.78, 0.60, 0.22, 1.0), Vector3(0.0, 0.0, -32.0))
			_style_box(group, Vector3(0.035, 0.06, 0.022), Vector3(-0.015, 0.26, 0.19), Color(0.78, 0.60, 0.22, 1.0), Vector3(0.0, 0.0, -32.0))
			_style_box(group, Vector3(0.035, 0.06, 0.022), Vector3(0.075, 0.16, 0.185), Color(0.78, 0.60, 0.22, 1.0), Vector3(0.0, 0.0, -32.0))
		"armor_plate":
			_style_box(group, Vector3(0.30, 0.25, 0.05), Vector3(0.0, 0.27, 0.15), Color(0.30, 0.32, 0.34, 1.0))
			_style_box(group, Vector3(0.24, 0.03, 0.02), Vector3(0.0, 0.37, 0.18), Color(0.42, 0.44, 0.46, 1.0))
			_style_box(group, Vector3(0.05, 0.05, 0.02), Vector3(-0.11, 0.28, 0.185), Color(0.72, 0.62, 0.30, 1.0))
			_style_box(group, Vector3(0.05, 0.05, 0.02), Vector3(0.11, 0.28, 0.185), Color(0.72, 0.62, 0.30, 1.0))
		"binoculars":
			_style_box(group, Vector3(0.065, 0.09, 0.06), Vector3(-0.05, 0.30, 0.17), Color(0.18, 0.20, 0.22, 1.0))
			_style_box(group, Vector3(0.065, 0.09, 0.06), Vector3(0.05, 0.30, 0.17), Color(0.18, 0.20, 0.22, 1.0))
			_style_box(group, Vector3(0.05, 0.025, 0.02), Vector3(0.0, 0.31, 0.20), Color(0.26, 0.28, 0.30, 1.0))
			_style_box(group, Vector3(0.04, 0.05, 0.012), Vector3(-0.05, 0.30, 0.205), Color(0.25, 0.45, 0.55, 1.0))
			_style_box(group, Vector3(0.04, 0.05, 0.012), Vector3(0.05, 0.30, 0.205), Color(0.25, 0.45, 0.55, 1.0))
			_style_box(group, Vector3(0.24, 0.02, 0.02), Vector3(0.0, 0.40, 0.145), Color(0.29, 0.19, 0.10, 1.0))
		"camo_veil":
			_style_box(group, Vector3(0.13, 0.03, 0.27), Vector3(-0.18, 0.44, 0.02), Color(0.22, 0.29, 0.15, 1.0))
			_style_box(group, Vector3(0.13, 0.03, 0.27), Vector3(0.18, 0.44, 0.02), Color(0.20, 0.27, 0.14, 1.0))
			_style_box(group, Vector3(0.25, 0.03, 0.20), Vector3(0.0, 0.73, -0.08), Color(0.18, 0.24, 0.13, 1.0))
			_style_box(group, Vector3(0.05, 0.02, 0.38), Vector3(-0.10, 0.77, 0.0), Color(0.28, 0.34, 0.18, 1.0), Vector3(0.0, 0.0, 12.0))
			_style_box(group, Vector3(0.05, 0.02, 0.34), Vector3(0.12, 0.765, 0.02), Color(0.24, 0.30, 0.16, 1.0), Vector3(0.0, 0.0, -14.0))
		"medic_satchel":
			_style_box(group, Vector3(0.22, 0.16, 0.09), Vector3(0.0, 0.12, 0.17), Color(0.48, 0.44, 0.30, 1.0))
			_style_box(group, Vector3(0.10, 0.10, 0.015), Vector3(0.0, 0.13, 0.22), Color(0.86, 0.85, 0.79, 1.0))
			_style_box(group, Vector3(0.025, 0.075, 0.018), Vector3(0.0, 0.13, 0.23), Color(0.74, 0.14, 0.12, 1.0))
			_style_box(group, Vector3(0.075, 0.025, 0.018), Vector3(0.0, 0.13, 0.23), Color(0.74, 0.14, 0.12, 1.0))
		"radio_pack":
			_style_box(group, Vector3(0.18, 0.24, 0.09), Vector3(0.0, 0.32, -0.31), Color(0.20, 0.22, 0.18, 1.0))
			_style_cylinder(group, 0.012, 0.48, Vector3(0.07, 0.62, -0.31), Color(0.12, 0.13, 0.12, 1.0))
			_style_box(group, Vector3(0.035, 0.035, 0.02), Vector3(0.0, 0.36, -0.36), Color(0.30, 0.80, 0.40, 1.0))
		"tool_pack":
			_style_box(group, Vector3(0.10, 0.17, 0.15), Vector3(0.24, 0.12, 0.02), Color(0.29, 0.19, 0.10, 1.0))
			_style_box(group, Vector3(0.03, 0.22, 0.03), Vector3(0.24, 0.26, 0.02), Color(0.55, 0.57, 0.58, 1.0))
			_style_box(group, Vector3(0.08, 0.10, 0.12), Vector3(-0.235, 0.12, 0.02), Color(0.32, 0.27, 0.18, 1.0))
		"demo_charges", "demolition_satchel":
			for offset in [-0.10, 0.0, 0.10]:
				_style_box(group, Vector3(0.07, 0.13, 0.055), Vector3(float(offset), 0.10, 0.17), Color(0.38, 0.16, 0.12, 1.0))
			_style_box(group, Vector3(0.22, 0.025, 0.02), Vector3(0.0, 0.17, 0.20), Color(0.78, 0.60, 0.22, 1.0))
		"wire_cutters":
			_style_box(group, Vector3(0.04, 0.26, 0.03), Vector3(0.18, 0.16, 0.10), Color(0.28, 0.28, 0.30, 1.0), Vector3(0.0, 0.0, 18.0))
			_style_box(group, Vector3(0.04, 0.12, 0.035), Vector3(0.22, 0.06, 0.10), Color(0.35, 0.22, 0.12, 1.0))
		"entrenching_tool":
			_style_box(group, Vector3(0.06, 0.22, 0.04), Vector3(-0.19, 0.18, 0.06), Color(0.32, 0.23, 0.14, 1.0), Vector3(0.0, 0.0, -16.0))
			_style_box(group, Vector3(0.14, 0.10, 0.03), Vector3(-0.21, 0.33, 0.06), Color(0.38, 0.40, 0.42, 1.0))
		"scrim":
			_style_box(group, Vector3(0.20, 0.03, 0.16), Vector3(0.0, 0.73, -0.06), Color(0.20, 0.25, 0.16, 1.0))
			_style_box(group, Vector3(0.04, 0.02, 0.30), Vector3(-0.08, 0.76, 0.0), Color(0.26, 0.31, 0.20, 1.0))
		"field_telephone":
			_style_box(group, Vector3(0.20, 0.14, 0.09), Vector3(0.0, 0.13, 0.17), Color(0.32, 0.34, 0.27, 1.0))
			_style_cylinder(group, 0.012, 0.30, Vector3(0.0, 0.24, 0.22), Color(0.12, 0.13, 0.12, 1.0), Vector3(0.0, 0.0, 90.0))
		"first_aid_satchel":
			_style_box(group, Vector3(0.20, 0.15, 0.08), Vector3(0.0, 0.13, 0.17), Color(0.42, 0.38, 0.25, 1.0))
			_style_box(group, Vector3(0.08, 0.08, 0.015), Vector3(0.0, 0.13, 0.215), Color(0.86, 0.85, 0.79, 1.0))
			_style_box(group, Vector3(0.02, 0.06, 0.018), Vector3(0.0, 0.13, 0.225), Color(0.72, 0.16, 0.12, 1.0))
			_style_box(group, Vector3(0.06, 0.02, 0.018), Vector3(0.0, 0.13, 0.225), Color(0.72, 0.16, 0.12, 1.0))
		"smoke_bomb":
			_style_cylinder(group, 0.035, 0.16, Vector3(0.16, 0.12, 0.16), Color(0.30, 0.32, 0.30, 1.0))
			_style_cylinder(group, 0.03, 0.15, Vector3(0.24, 0.12, 0.16), Color(0.26, 0.28, 0.26, 1.0))
		_:
			_style_box(group, Vector3(0.06, 0.06, 0.02), Vector3(0.0, 0.28, 0.17), Color(0.60, 0.60, 0.56, 1.0))


static func _add_pattern_attachments(parent: Node3D, merc: MercenaryData, side: String = "") -> void:
	var resolved_side := side if side.strip_edges() != "" else EraContext.default_side()
	var palette := IdentityRules.side_palette(resolved_side)
	var accent := IdentityRules.side_accent(resolved_side)
	var pattern_id := str(merc.kit.pattern_id) if merc.kit != null else "line"
	var group := _style_group(parent, "Pattern_%s" % pattern_id)
	match pattern_id:
		"line", "heavy", "shield_anchor":
			_style_box(group, Vector3(0.17, 0.11, 0.25), Vector3(-0.24, 0.41, 0.0), IdentityRules.uniform_dark_color(palette))
			_style_box(group, Vector3(0.10, 0.025, 0.15), Vector3(-0.25, 0.47, 0.02), accent)
		"marksman", "skirmisher":
			_style_box(group, Vector3(0.16, 0.045, 0.22), Vector3(0.03, 0.44, -0.14), Color(0.24, 0.28, 0.18, 1.0), Vector3(18.0, 0.0, 0.0))
			_style_box(group, Vector3(0.10, 0.06, 0.14), Vector3(0.285, 0.22, 0.0), accent)
		"medic", "signaller":
			_style_box(group, Vector3(0.135, 0.065, 0.135), Vector3(-0.245, 0.22, 0.0), Color(0.86, 0.85, 0.79, 1.0))
			_style_box(group, Vector3(0.075, 0.022, 0.015), Vector3(-0.245, 0.22, 0.085), Color(0.74, 0.14, 0.12, 1.0))
			_style_box(group, Vector3(0.022, 0.075, 0.015), Vector3(-0.245, 0.22, 0.085), Color(0.74, 0.14, 0.12, 1.0))
		"sapper", "duelist", "reach":
			_style_box(group, Vector3(0.12, 0.055, 0.16), Vector3(0.02, 0.42, 0.12), accent)
			_style_cylinder(group, 0.02, 0.30, Vector3(-0.22, 0.20, -0.12), Color(0.24, 0.24, 0.24, 1.0), Vector3(0.0, 0.0, 12.0))
		_:
			_style_box(group, Vector3(0.08, 0.05, 0.12), Vector3(0.02, 0.42, 0.12), accent)
