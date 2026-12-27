extends Node3D

const DEFAULT_SHOTS := "user://shots"

var env: Environment
var sun: DirectionalLight3D
var fill: DirectionalLight3D
var camera: Camera3D
var ground: MeshInstance3D
var models_root: Node3D
var loaded: Dictionary = {}
var shot_dir := DEFAULT_SHOTS
var out_w := 1920
var out_h := 1080
var results := {"shots": [], "stats": {}, "models": {}}
var branch_slug := "british_rifleman"
var german_slug := "german_rifleman"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	for i in range(args.size()):
		if args[i] == "--shots" and i + 1 < args.size():
			shot_dir = args[i + 1]
		elif args[i] == "--width" and i + 1 < args.size():
			out_w = int(args[i + 1])
		elif args[i] == "--height" and i + 1 < args.size():
			out_h = int(args[i + 1])
		elif args[i] == "--slug" and i + 1 < args.size():
			branch_slug = args[i + 1]
		elif args[i] == "--german-slug" and i + 1 < args.size():
			german_slug = args[i + 1]
	DirAccess.make_dir_recursive_absolute(shot_dir)
	DisplayServer.window_set_size(Vector2i(out_w, out_h))
	get_window().size = Vector2i(out_w, out_h)
	await get_tree().process_frame
	await get_tree().process_frame
	_setup_world()
	models_root = Node3D.new()
	models_root.name = "Models"
	add_child(models_root)
	await _run()
	_write_results()
	print("PROBE_DONE")
	get_tree().quit(0)


func _setup_world() -> void:
	# Project settings override equivalent
	RenderingServer.directional_shadow_atlas_set_size(2048, true)
	get_viewport().msaa_3d = Viewport.MSAA_2X
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	get_viewport().use_taa = false

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.38, 0.42, 0.47)
	sm.sky_horizon_color = Color(0.66, 0.67, 0.64)
	sm.sky_curve = 0.12
	sm.ground_bottom_color = Color(0.19, 0.17, 0.15)
	sm.ground_horizon_color = Color(0.52, 0.52, 0.48)
	sm.ground_curve = 0.06
	sm.sun_angle_max = 28.0
	sm.sun_curve = 0.12
	sm.sky_energy_multiplier = 0.85
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.72, 0.76, 0.80)
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 0.85
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.25
	env.glow_strength = 0.9
	env.ssao_enabled = false
	env.ssil_enabled = false
	env.ssr_enabled = false
	env.sdfgi_enabled = false
	env.volumetric_fog_enabled = false
	env.fog_enabled = true
	env.fog_light_color = Color(0.57, 0.60, 0.61)
	env.fog_light_energy = 0.8
	env.fog_density = 0.0022
	env.fog_sky_affect = 0.25
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.96, 0.89)
	sun.light_energy = 1.45
	sun.rotation_degrees = Vector3(-50.0, 34.0, 0.0)
	sun.shadow_enabled = true
	sun.light_angular_distance = 0.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 60.0
	sun.directional_shadow_split_1 = 0.32
	sun.directional_shadow_fade_start = 0.85
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 1.8
	add_child(sun)

	fill = DirectionalLight3D.new()
	fill.light_color = Color(0.72, 0.80, 0.95)
	fill.light_energy = 0.34
	fill.rotation_degrees = Vector3(-28.0, -150.0, 0.0)
	fill.shadow_enabled = false
	add_child(fill)

	var pm := PlaneMesh.new()
	pm.size = Vector2(240.0, 240.0)
	pm.subdivide_width = 0
	pm.subdivide_depth = 0
	ground = MeshInstance3D.new()
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.215, 0.195, 0.165)
	gm.roughness = 0.94
	gm.metallic = 0.0
	ground.material_override = gm
	add_child(ground)

	camera = Camera3D.new()
	camera.fov = 45.0
	camera.near = 0.03
	camera.far = 400.0
	camera.current = true
	add_child(camera)


func _load_glb(path: String) -> Node3D:
	if loaded.has(path):
		var cached: Node3D = loaded[path]
		return cached.duplicate()
	if not ResourceLoader.exists(path):
		print("PROBE_MISSING ", path)
		return null
	var res = load(path)
	if res == null:
		print("PROBE_LOAD_FAIL ", path)
		return null
	var inst: Node3D = res.instantiate()
	loaded[path] = inst
	return inst.duplicate()


func _describe(node: Node3D) -> Dictionary:
	var info := {"meshes": [], "skeletons": [], "materials": []}
	var stack: Array = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is Skeleton3D:
			info["skeletons"].append({"name": n.name, "bones": n.get_bone_count()})
		if n is MeshInstance3D:
			var mi: MeshInstance3D = n
			var surfaces := 0
			var tris := 0
			var mats: Array = []
			if mi.mesh != null:
				surfaces = mi.mesh.get_surface_count()
				for s in range(surfaces):
					var arr = mi.mesh.surface_get_arrays(s)
					if arr.size() > Mesh.ARRAY_INDEX and arr[Mesh.ARRAY_INDEX] != null:
						tris += int(arr[Mesh.ARRAY_INDEX].size()) / 3
					var m = mi.mesh.surface_get_material(s)
					if m != null:
						mats.append(m.resource_name)
			var skinned := 0
			if mi.skin != null:
				skinned = mi.skin.get_bind_count()
			info["meshes"].append({"name": mi.name, "surfaces": surfaces, "tris": tris, "skin_binds": skinned, "materials": mats})
			info["materials"].append_array(mats)
	return info


func _clear_models() -> void:
	for c in models_root.get_children():
		c.queue_free()
	await get_tree().process_frame


func _place_model(glb_name: String, pos: Vector3, rot_y_deg: float = 0.0, label: String = "") -> Node3D:
	var inst := _load_glb("res://assets/" + glb_name)
	if inst == null:
		return null
	var wrap := Node3D.new()
	wrap.name = label if label != "" else glb_name
	wrap.position = pos
	wrap.rotation_degrees = Vector3(0.0, rot_y_deg, 0.0)
	wrap.add_child(inst)
	models_root.add_child(wrap)
	return wrap


func _aim(pos: Vector3, target: Vector3, fov: float) -> void:
	camera.fov = fov
	camera.look_at_from_position(pos, target, Vector3.UP)


func _snap(name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := shot_dir.path_join(name + ".png")
	img.save_png(path)
	var info := {"file": path, "w": img.get_width(), "h": img.get_height(),
		"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		"objects": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)}
	results["shots"].append(info)
	print("PROBE_SHOT ", name, " ", img.get_width(), "x", img.get_height(), " draws=", info["draw_calls"], " prims=", info["primitives"])


func _scene_draws() -> Dictionary:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	return {
		"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		"objects": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
	}


func _run() -> void:
	var sizes: Array[Vector2i] = [Vector2i(1920, 1080), Vector2i(1600, 900)]
	for sz: Vector2i in sizes:
		out_w = sz.x
		out_h = sz.y
		DisplayServer.window_set_size(Vector2i(out_w, out_h))
		get_window().size = Vector2i(out_w, out_h)
		await get_tree().process_frame
		await get_tree().process_frame
		var prefix := "%dx%d_" % [out_w, out_h]
		await _render_all(prefix)
	_write_results()


func _render_all(prefix: String) -> void:
	# inspect models once (LOD0)
	for slug_v in [branch_slug, german_slug]:
		var slug: String = str(slug_v)
		var path: String = "res://assets/" + slug + "_lod0.glb"
		if not results["models"].has(slug):
			var probe := _load_glb(path)
			if probe != null:
				var wrap := Node3D.new()
				wrap.add_child(probe)
				add_child(wrap)
				results["models"][slug] = _describe(wrap)
				wrap.queue_free()
	# per-faction renders
	for faction_v in ["british", "german"]:
		var faction: String = str(faction_v)
		var slug: String = branch_slug if faction == "british" else german_slug
		await _clear_models()
		var lod0 := _place_model(slug + "_lod0.glb", Vector3.ZERO, 0.0, "soldier_lod0")
		# full front 3.4 m
		_aim(Vector3(0.35, 1.08, 3.35), Vector3(0.0, 0.93, 0.0), 38.0)
		await _snap(prefix + faction + "_front_close")
		# close upper-body 1.9 m
		_aim(Vector3(0.55, 1.50, 1.80), Vector3(0.0, 1.37, 0.0), 40.0)
		await _snap(prefix + faction + "_closeup")
		# face / helmet close 1.05 m
		_aim(Vector3(0.33, 1.63, 0.98), Vector3(0.0, 1.56, 0.0), 34.0)
		await _snap(prefix + faction + "_face")
		# side
		_aim(Vector3(3.35, 1.08, 0.25), Vector3(0.0, 0.93, 0.0), 38.0)
		await _snap(prefix + faction + "_side")
		# back
		_aim(Vector3(-0.35, 1.10, -3.35), Vector3(0.0, 0.93, 0.0), 38.0)
		await _snap(prefix + faction + "_back")
		# gameplay distance 10 m
		_aim(Vector3(0.9, 1.42, 10.0), Vector3(0.0, 0.95, 0.0), 55.0)
		await _snap(prefix + faction + "_gameplay_10m")
		# mid 20 m LOD1
		await _clear_models()
		_place_model(slug + "_lod1.glb", Vector3.ZERO, 0.0, "soldier_lod1")
		_aim(Vector3(1.4, 1.45, 20.0), Vector3(0.0, 0.95, 0.0), 50.0)
		await _snap(prefix + faction + "_mid_20m_lod1")
		# far 40 m LOD2
		await _clear_models()
		_place_model(slug + "_lod2.glb", Vector3.ZERO, 0.0, "soldier_lod2")
		_aim(Vector3(2.5, 1.50, 40.0), Vector3(0.0, 0.95, 0.0), 42.0)
		await _snap(prefix + faction + "_far_40m_lod2")
		_aim(Vector3(2.5, 1.50, 40.0), Vector3(0.0, 0.95, 0.0), 16.0)
		await _snap(prefix + faction + "_far_40m_lod2_zoom")
		# far 40 m LOD0 for comparison (not standard path, visual check)
		await _clear_models()
		_place_model(slug + "_lod0.glb", Vector3.ZERO, 0.0, "soldier_lod0")
		_aim(Vector3(2.5, 1.50, 40.0), Vector3(0.0, 0.95, 0.0), 42.0)
		await _snap(prefix + faction + "_far_40m_lod0ref")

	# duo shot at 5.0 m
	await _clear_models()
	_place_model(branch_slug + "_lod0.glb", Vector3(-0.62, 0.0, 0.0), 0.0, "british")
	_place_model(german_slug + "_lod0.glb", Vector3(0.62, 0.0, 0.0), 0.0, "german")
	_aim(Vector3(0.55, 1.28, 5.0), Vector3(0.0, 0.95, 0.0), 42.0)
	await _snap(prefix + "duo_front_5m")
	_aim(Vector3(0.45, 1.48, 2.75), Vector3(0.0, 1.30, 0.0), 40.0)
	await _snap(prefix + "duo_closeup")
	_aim(Vector3(0.95, 1.42, 10.0), Vector3(0.0, 0.95, 0.0), 50.0)
	await _snap(prefix + "duo_gameplay_10m")
	_aim(Vector3(-3.6, 1.55, -3.9), Vector3(0.0, 0.95, 0.0), 42.0)
	await _snap(prefix + "duo_back_3q")

	# LOD draw-call / primitive sweep at 1920x1080 only
	if prefix == "1920x1080_" and not results["stats"].has("draw_sweep"):
		await _clear_models()
		_aim(Vector3(0.5, 1.1, 3.4), Vector3(0.0, 0.95, 0.0), 38.0)
		var base := await _scene_draws()
		var sweep := {"baseline": base, "cases": {}}
		for slug_v in [branch_slug, german_slug]:
			var slug: String = str(slug_v)
			for lod_v in ["lod0", "lod1", "lod2"]:
				var lod: String = str(lod_v)
				await _clear_models()
				_place_model(slug + "_" + lod + ".glb", Vector3.ZERO, 0.0, "soldier")
				var st := await _scene_draws()
				sweep["cases"][slug + "_" + lod] = {
					"draw_delta": int(st["draw_calls"]) - int(base["draw_calls"]),
					"prim_delta": int(st["primitives"]) - int(base["primitives"]),
					"draws_total": st["draw_calls"], "prims_total": st["primitives"],
				}
		# 10 LOD0 copies at 3.4 m spacing to show per-instance draw scaling
		await _clear_models()
		for k in range(10):
			_place_model(branch_slug + "_lod0.glb", Vector3(-3.0 + k * 0.66, 0.0, 0.0), 0.0, "soldier%d" % k)
		_aim(Vector3(0.0, 1.25, 6.2), Vector3(0.0, 0.95, 0.0), 52.0)
		var st10 := await _scene_draws()
		sweep["cases"]["british_lod0_x10"] = {
			"draw_delta": int(st10["draw_calls"]) - int(base["draw_calls"]),
			"prim_delta": int(st10["primitives"]) - int(base["primitives"]),
		}
		await _snap("1920x1080_draw_sweep_10x_british")
		results["stats"]["draw_sweep"] = sweep
		await _clear_models()


func _write_results() -> void:
	var f := FileAccess.open(shot_dir.path_join("probe_results.json"), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(results, "  "))
		f.close()

