extends Node

## Runtime capture of real era-map views for the shared UI backdrop.
##
## Shared UI reads the active era profile's `map.backdrop` descriptor (world
## script path, world build options, camera/view/lighting list) and asks this
## helper for plates. One hidden SubViewport loads the real mission world once,
## renders each configured view from its camera/environment settings and caches
## the captured ImageTextures in memory. The world is freed after capture, so
## menu screens pay a small one-time generation cost instead of carrying a
## live 3D world or committed backdrop art. Headless runs and eras without a
## backdrop descriptor use the neutral fallback and never build a world.

const SELF_PATH := "res://game/src/ui/world_backdrop_capture.gd"

static var _plates: Dictionary = {}
static var _capturing: Dictionary = {}
static var _failed: Dictionary = {}

var _era_key: String = ""
var _cfg: Dictionary = {}


static func cache_key(era_key: String, view: String) -> String:
	return "%s|%s" % [era_key, view]


static func get_plate(era_key: String, view: String) -> Texture2D:
	var raw: Variant = _plates.get(cache_key(era_key, view), null)
	return raw as Texture2D if raw is Texture2D else null


static func has_plate(era_key: String, view: String) -> bool:
	return get_plate(era_key, view) != null


static func is_failed(era_key: String) -> bool:
	return _failed.has(era_key)


static func is_capturing(era_key: String) -> bool:
	return _capturing.has(era_key)


static func clear_cache_for_tests() -> void:
	_plates.clear()
	_capturing.clear()
	_failed.clear()


static func _valid_cfg(cfg: Dictionary) -> bool:
	if str(cfg.get("kind", "")) != "world_plates":
		return false
	var views_raw: Variant = cfg.get("views", {})
	if typeof(views_raw) != TYPE_DICTIONARY or (views_raw as Dictionary).is_empty():
		return false
	var world_path := str(cfg.get("world_script", ""))
	if world_path == "" or not ResourceLoader.exists(world_path):
		return false
	return true


static func request_plate(tree: SceneTree, era_key: String, cfg: Dictionary, view: String) -> Texture2D:
	if era_key == "" or view == "":
		return null
	var existing := get_plate(era_key, view)
	if existing != null:
		return existing
	if is_failed(era_key) or is_capturing(era_key):
		return null
	if DisplayServer.get_name() == "headless":
		_failed[era_key] = "headless"
		return null
	if tree == null or tree.root == null:
		return null
	if not _valid_cfg(cfg):
		_failed[era_key] = "no_backdrop_config"
		return null
	var views: Dictionary = cfg.get("views", {}) as Dictionary
	if not views.has(view):
		return null
	_capturing[era_key] = true
	var script_res: Script = load(SELF_PATH) as Script
	if script_res == null:
		_failed[era_key] = "capture_script_missing"
		_capturing.erase(era_key)
		return null
	var node: Node = script_res.new()
	node.name = "WorldBackdropCapture"
	node.set("_era_key", era_key)
	node.set("_cfg", cfg.duplicate(true))
	attach_capture_node(tree, node)
	return null


static func attach_capture_node(tree: SceneTree, node: Node) -> void:
	if tree == null or tree.root == null or node == null:
		return
	# _ready()/CommandBackdrop may run while a screen parent is still busy
	# setting up children; deferred add_child is safe from that timing and the
	# capture node starts its coroutine from _ready() only once inside the tree.
	tree.root.call_deferred("add_child", node)


func _ready() -> void:
	_run.call_deferred()


func _exit_tree() -> void:
	if _era_key != "" and _capturing.has(_era_key):
		_failed[_era_key] = "capture_aborted"
		_capturing.erase(_era_key)


func _finish_fail(reason: String) -> void:
	if DisplayServer.get_name() != "headless":
		push_warning("WorldBackdropCapture failed: %s (%s)" % [_era_key, reason])
	if _era_key != "":
		_failed[_era_key] = reason
		_capturing.erase(_era_key)
		if DisplayServer.get_name() != "headless":
			push_warning("World backdrop capture failed (%s): %s" % [_era_key, reason])
	if is_inside_tree():
		queue_free()


func _finish_ok() -> void:
	if _era_key != "":
		_capturing.erase(_era_key)
	if is_inside_tree():
		queue_free()


func _ground_point(terrain: Variant, raw_pos: Array) -> Vector3:
	var x := float(raw_pos[0]) if raw_pos.size() > 0 else 0.0
	var z := float(raw_pos[1]) if raw_pos.size() > 1 else 0.0
	var offset := float(raw_pos[2]) if raw_pos.size() > 2 else 0.0
	var gy := 4.0
	if terrain != null and terrain.has_method("ground_height"):
		gy = float(terrain.call("ground_height", x, z))
	return Vector3(x, gy + offset, z)


func _run() -> void:
	if not is_inside_tree() or get_tree() == null:
		_finish_fail("not_in_tree")
		return
	var world_path := str(_cfg.get("world_script", ""))
	var script_res: Resource = load(world_path)
	if script_res == null or not (script_res is Script):
		_finish_fail("world_script_load_failed")
		return
	var views: Dictionary = (_cfg.get("views", {}) as Dictionary) if typeof(_cfg.get("views", {})) == TYPE_DICTIONARY else {}
	if views.is_empty():
		_finish_fail("no_views")
		return
	var size_raw: Variant = _cfg.get("capture_size", [1280, 720])
	var cap_w := 1280
	var cap_h := 720
	if typeof(size_raw) == TYPE_ARRAY and (size_raw as Array).size() >= 2:
		cap_w = clampi(int((size_raw as Array)[0]), 640, 2560)
		cap_h = clampi(int((size_raw as Array)[1]), 360, 1440)
	var viewport := SubViewport.new()
	viewport.name = "WorldPlateViewport"
	viewport.size = Vector2i(cap_w, cap_h)
	viewport.own_world_3d = true
	viewport.transparent_bg = false
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	viewport.gui_disable_input = true
	add_child(viewport)

	var world: Node3D = (script_res as Script).new() as Node3D
	if world == null:
		_finish_fail("world_instantiate_failed")
		return
	world.name = "MissionWorldPlate"
	viewport.add_child(world)
	var opts_raw: Variant = _cfg.get("world_options", {})
	var opts: Dictionary = opts_raw as Dictionary if typeof(opts_raw) == TYPE_DICTIONARY else {}
	world.call("build_async", opts)
	var started := Time.get_ticks_msec()
	var timeout_ms := int(_cfg.get("timeout_ms", 60000))
	while not bool(world.get("is_ready")):
		if not is_inside_tree():
			return
		if Time.get_ticks_msec() - started > timeout_ms:
			_finish_fail("world_timeout")
			return
		await get_tree().process_frame
	if not is_inside_tree():
		return
	var terrain: Variant = world.get("terrain")
	var cam := Camera3D.new()
	cam.name = "PlateCamera"
	cam.near = 0.08
	cam.far = 900.0
	viewport.add_child(cam)
	cam.current = true

	var env: Environment = null
	var env_node: Variant = world.get("environment_node")
	if env_node is WorldEnvironment:
		env = (env_node as WorldEnvironment).environment
	var base_exposure := env.tonemap_exposure if env != null else 0.88
	var base_fog := env.fog_density if env != null else 0.001
	var base_vol_fog := env.volumetric_fog_density if env != null else 0.0017
	var base_ambient := env.ambient_light_energy if env != null else 0.48
	var base_sun_rot := Vector3(-22.0, -78.0, 0.0)
	var base_sun_energy := 1.38
	var base_fill_energy := 0.14
	var sun := world.get("sun") as DirectionalLight3D
	if sun != null:
		base_sun_rot = sun.rotation_degrees
		base_sun_energy = sun.light_energy
	var fill := world.get("fill") as DirectionalLight3D
	if fill != null:
		base_fill_energy = fill.light_energy
	var warm := OmniLight3D.new()
	warm.name = "PlateWarmLight"
	warm.shadow_enabled = false
	warm.visible = false
	viewport.add_child(warm)

	var settle_frames := clampi(int(_cfg.get("settle_frames", 3)), 1, 8)
	var first_frames := clampi(int(_cfg.get("first_settle_frames", 5)), 1, 12)
	var first_view := true
	var captured := 0
	for view_name_v in views.keys():
		if not is_inside_tree():
			return
		var view_name := str(view_name_v)
		var vd_raw: Variant = views[view_name_v]
		if typeof(vd_raw) != TYPE_DICTIONARY:
			continue
		var vd: Dictionary = vd_raw as Dictionary
		var pos_raw: Variant = vd.get("position", null)
		var look_raw: Variant = vd.get("look_at", null)
		if typeof(pos_raw) != TYPE_ARRAY or typeof(look_raw) != TYPE_ARRAY:
			continue
		if (pos_raw as Array).size() < 2 or (look_raw as Array).size() < 2:
			continue
		var pos := _ground_point(terrain, pos_raw as Array)
		var target := _ground_point(terrain, look_raw as Array)
		if pos.distance_to(target) < 0.5:
			continue
		cam.fov = clampf(float(vd.get("fov", 54.0)), 20.0, 100.0)
		cam.position = pos
		cam.look_at(target, Vector3.UP)
		if env != null:
			env.tonemap_exposure = base_exposure * float(vd.get("exposure_scale", 1.0))
			env.fog_density = base_fog * float(vd.get("fog_scale", 1.0))
			env.volumetric_fog_density = base_vol_fog * float(vd.get("fog_scale", 1.0)) * float(vd.get("volumetric_scale", 1.0))
			env.ambient_light_energy = base_ambient * float(vd.get("ambient_scale", 1.0))
		if sun != null:
			sun.rotation_degrees = base_sun_rot
			var sun_rot_raw: Variant = vd.get("sun_rotation", null)
			if typeof(sun_rot_raw) == TYPE_ARRAY and (sun_rot_raw as Array).size() >= 3:
				sun.rotation_degrees = Vector3(float((sun_rot_raw as Array)[0]), float((sun_rot_raw as Array)[1]), float((sun_rot_raw as Array)[2]))
			sun.light_energy = base_sun_energy * float(vd.get("sun_energy_scale", 1.0))
		if fill != null:
			fill.light_energy = base_fill_energy * float(vd.get("fill_energy_scale", 1.0))
		var warm_raw: Variant = vd.get("warm_light", null)
		if typeof(warm_raw) == TYPE_DICTIONARY:
			var wd: Dictionary = warm_raw as Dictionary
			var wp_raw: Variant = wd.get("position", null)
			if typeof(wp_raw) == TYPE_ARRAY and (wp_raw as Array).size() >= 2:
				warm.position = _ground_point(terrain, wp_raw as Array)
				var wc_raw: Variant = wd.get("color", [1.0, 0.62, 0.32])
				var wc := Color(1.0, 0.62, 0.32)
				if typeof(wc_raw) == TYPE_ARRAY and (wc_raw as Array).size() >= 3:
					wc = Color(float((wc_raw as Array)[0]), float((wc_raw as Array)[1]), float((wc_raw as Array)[2]), 1.0)
				warm.light_color = wc
				warm.light_energy = float(wd.get("energy", 2.4))
				warm.omni_range = float(wd.get("range", 14.0))
				warm.omni_attenuation = float(wd.get("attenuation", 1.4))
				warm.visible = true
		else:
			warm.visible = false
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		var frames := first_frames if first_view else settle_frames
		first_view = false
		for i in range(frames):
			await RenderingServer.frame_post_draw
		if not is_inside_tree():
			return
		var img: Image = viewport.get_texture().get_image()
		if img == null or img.is_empty():
			continue
		img.convert(Image.FORMAT_RGB8)
		var tex := ImageTexture.create_from_image(img)
		if tex != null:
			_plates[cache_key(_era_key, view_name)] = tex
			captured += 1
	if captured == 0:
		_finish_fail("no_plates_captured")
		return
	_finish_ok()
