extends Node3D

const DEFAULT_SHOTS := "user://shots"

var env: Environment
var sun: DirectionalLight3D
var fill: DirectionalLight3D
var camera: Camera3D
var ground: MeshInstance3D
var models_root: Node3D
var kit_root: Node3D
var kit_materials: Dictionary = {}
var kit_available := false
var loaded: Dictionary = {}
var shot_dir := DEFAULT_SHOTS
var out_w := 1920
var out_h := 1080
var results := {"shots": [], "stats": {}, "models": {}}
var branch_slug := "british_rifleman"
var german_slug := "german_rifleman"
var grips_only := false
var grip_doc: Dictionary = {}
var _poser_script: Variant = null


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
		elif args[i] == "--grips-only":
			grips_only = true
	DirAccess.make_dir_recursive_absolute(shot_dir)
	DisplayServer.window_set_size(Vector2i(out_w, out_h))
	get_window().size = Vector2i(out_w, out_h)
	await get_tree().process_frame
	await get_tree().process_frame
	_setup_world()
	models_root = Node3D.new()
	models_root.name = "Models"
	add_child(models_root)
	kit_root = Node3D.new()
	kit_root.name = "Kit"
	add_child(kit_root)
	_load_kit()
	_load_grip_resources()
	if grips_only:
		await _render_grips()
		_write_results()
		print("PROBE_DONE")
		get_tree().quit(0)
		return
	await _run()
	_write_results()
	print("PROBE_DONE")
	get_tree().quit(0)


func _setup_world() -> void:
	# Matched to the terrain/trench-kit look-dev environment: overcast sky,
	# muted low sun, cool fill, ACES exposure 0.88, contrast 1.15, saturation 0.90.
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
	var shader_path := "res://mud_ground.gdshader"
	if ResourceLoader.exists(shader_path):
		var gm := ShaderMaterial.new()
		gm.shader = load(shader_path)
		ground.material_override = gm
	else:
		var gm2 := StandardMaterial3D.new()
		gm2.albedo_color = Color(0.145, 0.125, 0.102)
		gm2.roughness = 0.78
		gm2.metallic = 0.0
		ground.material_override = gm2
	add_child(ground)

	camera = Camera3D.new()
	camera.fov = 45.0
	camera.near = 0.03
	camera.far = 400.0
	camera.current = true
	add_child(camera)


func _kit_material(name: String) -> Material:
	if kit_materials.has(name):
		return kit_materials[name]
	var alb_path := "res://kit/textures/%s_albedo.jpg" % name
	var nor_path := "res://kit/textures/%s_normal.jpg" % name
	var orm_path := "res://kit/textures/%s_orm.jpg" % name
	var m := ORMMaterial3D.new()
	if ResourceLoader.exists(alb_path):
		m.albedo_texture = load(alb_path)
	if ResourceLoader.exists(nor_path):
		m.normal_enabled = true
		m.normal_texture = load(nor_path)
	if ResourceLoader.exists(orm_path):
		m.orm_texture = load(orm_path)
	m.vertex_color_use_as_albedo = true
	m.ao_enabled = true
	m.roughness = 1.0
	m.metallic = 1.0
	kit_materials[name] = m
	return m


func _load_kit() -> void:
	kit_available = ResourceLoader.exists("res://kit/glb/sandbag_parapet_4m.glb")
	if not kit_available:
		return
	var placements := [
		["sandbag_parapet_4m", Vector3(0.0, 0.0, -1.35), 0.0],
		["sandbag_pile_a", Vector3(2.05, 0.0, -0.55), -18.0],
		["crate_ammo_a", Vector3(-1.85, 0.0, -0.65), 14.0],
		["duckboard_2p4_a", Vector3(-2.45, 0.0, 0.35), 8.0],
		["barrel_a", Vector3(1.72, 0.0, -1.05), 20.0],
	]
	for item in placements:
		var id: String = item[0]
		var path := "res://kit/glb/%s.glb" % id
		if not ResourceLoader.exists(path):
			continue
		var scene = load(path)
		if scene == null:
			continue
		var inst: Node3D = scene.instantiate()
		inst.position = item[1]
		inst.rotation_degrees = Vector3(0.0, item[2], 0.0)
		var stack: Array = [inst]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			for c in n.get_children():
				stack.append(c)
			if n is MeshInstance3D:
				var mi: MeshInstance3D = n
				if mi.mesh != null:
					for si in range(mi.mesh.get_surface_count()):
						var src = mi.mesh.surface_get_material(si)
						if src != null and src.resource_name != "":
							mi.set_surface_override_material(si, _kit_material(src.resource_name))
		kit_root.add_child(inst)
	kit_root.visible = false
	print("PROBE_KIT loaded")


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


func _snap(name: String, check_points: Array = []) -> void:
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
	# Programmatic non-blank / foreground framing check (all shots; hard-gated for grip_* diagnostics)
	var small := Image.new()
	small.copy_from(img)
	small.resize(64, 36, Image.INTERPOLATE_BILINEAR)
	var sum := 0.0
	var sum2 := 0.0
	var uniq := {}
	var sw := small.get_width()
	var sh := small.get_height()
	for yy in range(sh):
		for xx in range(sw):
			var c := small.get_pixel(xx, yy)
			var l := 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
			sum += l
			sum2 += l * l
			uniq[(int(c.r * 15.0) * 256 + int(c.g * 15.0)) * 256 + int(c.b * 15.0)] = true
	var px := float(sw * sh)
	var mean_l := sum / px
	var std_l := sqrt(maxf(0.0, sum2 / px - mean_l * mean_l))
	var nonblank: bool = std_l > 0.012 and uniq.size() >= 12
	var in_frame := 0
	var behind := 0
	var min_margin := 1.0
	for pv in check_points:
		var wp: Vector3 = pv
		if camera.is_position_behind(wp):
			behind += 1
			continue
		var sp: Vector2 = camera.unproject_position(wp)
		if sp.x >= 0.0 and sp.x <= float(img.get_width()) and sp.y >= 0.0 and sp.y <= float(img.get_height()):
			in_frame += 1
		var mx: float = minf(sp.x, float(img.get_width()) - sp.x) / float(img.get_width())
		var my: float = minf(sp.y, float(img.get_height()) - sp.y) / float(img.get_height())
		min_margin = minf(min_margin, minf(mx, my))
	var framed := true
	if not check_points.is_empty():
		framed = in_frame >= max(1, int(ceil(float(check_points.size()) * 0.5)))
	var is_diag := name.contains("grip_")
	var diag_pass: bool = nonblank and framed
	info["diag"] = {
		"diagnostic": is_diag,
		"mean": snappedf(mean_l, 0.001),
		"std": snappedf(std_l, 0.001),
		"unique_colors": uniq.size(),
		"nonblank": nonblank,
		"check_points": check_points.size(),
		"in_frame": in_frame,
		"behind": behind,
		"min_margin": snappedf(min_margin, 0.001),
		"framed": framed,
		"pass": diag_pass,
	}
	results["shots"].append(info)
	print("PROBE_SHOT ", name, " ", img.get_width(), "x", img.get_height(), " draws=", info["draw_calls"], " prims=", info["primitives"])
	if is_diag:
		if diag_pass:
			print("PROBE_DIAG_OK ", name, " in=", in_frame, "/", check_points.size(), " mean=", info["diag"]["mean"], " std=", info["diag"]["std"], " uniq=", uniq.size(), " margin=", info["diag"]["min_margin"])
		else:
			print("PROBE_DIAG_FAIL ", name, " in=", in_frame, "/", check_points.size(), " nonblank=", nonblank, " framed=", framed, " std=", info["diag"]["std"], " uniq=", uniq.size(), " behind=", behind)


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
		# detail close-ups: collar/head, shoulder/chest, waist/belt, cuff/hand, legs/boots, back
		_aim(Vector3(0.36, 1.54, 1.02), Vector3(0.0, 1.49, 0.0), 32.0)
		await _snap(prefix + faction + "_detail_head_collar")
		_aim(Vector3(0.58, 1.38, 0.80), Vector3(0.0, 1.31, 0.0), 34.0)
		await _snap(prefix + faction + "_detail_shoulder_chest")
		_aim(Vector3(0.30, 1.06, 1.02), Vector3(0.0, 1.00, 0.0), 36.0)
		await _snap(prefix + faction + "_detail_waist_belt")
		_aim(Vector3(0.86, 1.13, 0.74), Vector3(0.44, 1.00, 0.15), 32.0)
		await _snap(prefix + faction + "_detail_cuff_hand")
		_aim(Vector3(0.36, 0.48, 1.16), Vector3(0.0, 0.36, 0.02), 36.0)
		await _snap(prefix + faction + "_detail_legs_boots")
		_aim(Vector3(-0.36, 1.42, -1.16), Vector3(0.0, 1.33, 0.0), 38.0)
		await _snap(prefix + faction + "_detail_back_upper")
		_aim(Vector3(-0.32, 1.06, -1.06), Vector3(0.0, 0.96, 0.0), 36.0)
		await _snap(prefix + faction + "_detail_back_hips")
		_aim(Vector3(0.56, 1.61, 0.38), Vector3(0.0, 1.58, 0.0), 30.0)
		await _snap(prefix + faction + "_detail_helmet_side")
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
		# LOD1 seam/decimation check at 8 m
		_aim(Vector3(0.55, 1.18, 8.0), Vector3(0.0, 0.95, 0.0), 42.0)
		await _snap(prefix + faction + "_lod1_8m_check")
		# far 40 m LOD2
		await _clear_models()
		_place_model(slug + "_lod2.glb", Vector3.ZERO, 0.0, "soldier_lod2")
		_aim(Vector3(2.5, 1.50, 40.0), Vector3(0.0, 0.95, 0.0), 42.0)
		await _snap(prefix + faction + "_far_40m_lod2")
		_aim(Vector3(2.5, 1.50, 40.0), Vector3(0.0, 0.95, 0.0), 16.0)
		await _snap(prefix + faction + "_far_40m_lod2_zoom")
		# LOD2 seam/decimation check at 8 m
		_aim(Vector3(0.55, 1.18, 8.0), Vector3(0.0, 0.95, 0.0), 42.0)
		await _snap(prefix + faction + "_lod2_8m_check")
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
	_aim(Vector3(0.8, 1.35, 20.0), Vector3(0.0, 0.95, 0.0), 44.0)
	await _snap(prefix + "duo_gameplay_20m")

	# posed grip-pose checks at 1920x1080 (soldier aiming SMLE / G98 with authored finger presets)
	if prefix == "1920x1080_":
		await _render_grips()
		await _clear_models()

	# side-by-side cohesion shots against the trench-kit palette/props (when --kit-dir supplied)
	if kit_available:
		await _clear_models()
		_place_model(branch_slug + "_lod0.glb", Vector3(-0.62, 0.0, 0.0), 0.0, "british")
		_place_model(german_slug + "_lod0.glb", Vector3(0.62, 0.0, 0.0), 0.0, "german")
		kit_root.visible = true
		_aim(Vector3(0.55, 1.24, 4.6), Vector3(0.0, 0.92, 0.0), 42.0)
		await _snap(prefix + "cohesion_duo_front_5m")
		_aim(Vector3(0.48, 1.42, 3.1), Vector3(0.0, 1.12, 0.0), 42.0)
		await _snap(prefix + "cohesion_duo_closeup_3m")
		_aim(Vector3(0.95, 1.42, 10.0), Vector3(0.0, 0.95, 0.0), 50.0)
		await _snap(prefix + "cohesion_duo_gameplay_10m")
		_aim(Vector3(-3.6, 1.55, -3.9), Vector3(0.0, 0.95, 0.0), 42.0)
		await _snap(prefix + "cohesion_duo_back_3q")
		# single-figure cohesion checks next to the sandbag parapet
		await _clear_models()
		_place_model(branch_slug + "_lod0.glb", Vector3(-0.55, 0.0, 0.0), 18.0, "british")
		_aim(Vector3(0.55, 1.16, 3.1), Vector3(-0.55, 0.92, 0.0), 40.0)
		await _snap(prefix + "cohesion_british_3m")
		await _clear_models()
		_place_model(german_slug + "_lod0.glb", Vector3(0.55, 0.0, 0.0), -18.0, "german")
		_aim(Vector3(-0.55, 1.16, 3.1), Vector3(0.55, 0.92, 0.0), 40.0)
		await _snap(prefix + "cohesion_german_3m")
		kit_root.visible = false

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



# ---------------------------------------------------------------------------
# Grip-pose checks: pose a soldier with the integrated-bay world-space poser,
# apply the authored grip_poses.json finger presets and render hand close-ups.
# ---------------------------------------------------------------------------

func _load_grip_resources() -> void:
	var poser_path := "res://soldier_poser.gd"
	if ResourceLoader.exists(poser_path):
		_poser_script = load(poser_path)
	var grip_path := "res://grip_poses.json"
	if FileAccess.file_exists(grip_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(grip_path))
		if parsed is Dictionary:
			grip_doc = parsed
	print("PROBE_GRIPS poser=", _poser_script != null, " poses=", grip_doc.get("poses", {}).keys())


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for c in node.get_children():
		var r: Skeleton3D = _find_skeleton(c)
		if r != null:
			return r
	return null


func _weapon_data(weapon_id: String) -> Dictionary:
	if weapon_id == "smle_no1_mk3":
		return {
			"id": "smle_no1_mk3",
			"grip_r": Vector3(0.0, -0.026, 0.060),
			"support": Vector3(0.0, -0.030, -0.312),
			"butt": Vector3(0.0, -0.070, 0.352),
		}
	return {
		"id": "gewehr_98",
		"grip_r": Vector3(0.0, -0.028, 0.052),
		"support": Vector3(0.0, -0.030, -0.222),
		"butt": Vector3(0.0, -0.074, 0.352),
	}


func _weapon_basis(aim: Vector3, up_hint: Vector3) -> Basis:
	var a: Vector3 = aim.normalized()
	var x: Vector3 = a.cross(up_hint).normalized()
	var z: Vector3 = -a
	var y: Vector3 = z.cross(x).normalized()
	return Basis(x, y, z)


func _body_pose(poser: RefCounted, drop: float, lean: float, twist: float, pelvis_yaw: float, head_yaw_extra: float, head_nod: float, protract_l: float = -12.0) -> void:
	poser.reset()
	poser.add_world_offset("pelvis", Vector3(0.0, -drop, 0.0))
	poser.rotate_world("pelvis", Vector3.UP, pelvis_yaw)
	poser.rotate_world("spine_01", Vector3.UP, twist * 0.25)
	poser.rotate_world("spine_01", Vector3.RIGHT, lean * 0.35)
	poser.rotate_world("spine_02", Vector3.UP, twist * 0.45)
	poser.rotate_world("spine_02", Vector3.RIGHT, lean * 0.35)
	poser.rotate_world("spine_03", Vector3.UP, twist * 0.30)
	poser.rotate_world("spine_03", Vector3.RIGHT, lean * 0.30)
	var total_yaw: float = pelvis_yaw + twist
	var counter: float = -total_yaw + head_yaw_extra
	poser.rotate_world("neck_01", Vector3.UP, counter * 0.4)
	poser.rotate_world("head", Vector3.UP, counter * 0.6)
	var nod: float = -lean * 0.55 + head_nod
	poser.rotate_world("neck_01", Vector3.RIGHT, nod * 0.4)
	poser.rotate_world("head", Vector3.RIGHT, nod * 0.6)
	if absf(protract_l) > 0.01:
		poser.rotate_world("clavicle_l", Vector3.UP, protract_l)


func _legs_pose(poser: RefCounted, left_ankle: Vector3, right_ankle: Vector3, left_yaw: float, right_yaw: float) -> void:
	poser.solve_fk()
	poser.ik_leg("l", left_ankle, Vector3(0.15, 0.35, 1.0), left_yaw)
	poser.ik_leg("r", right_ankle, Vector3(-0.15, 0.35, 1.0), right_yaw)
	poser.solve_fk()


func _pose_rifle_grip(poser: RefCounted, wd: Dictionary, opts: Dictionary) -> Transform3D:
	var drop: float = float(opts.get("drop", 0.06))
	var lean: float = float(opts.get("lean", 6.0))
	var twist: float = float(opts.get("twist", -26.0))
	var pelvis_yaw: float = float(opts.get("pelvis_yaw", -8.0))
	var head_nod: float = float(opts.get("head_nod", 2.0))
	var head_yaw_extra: float = float(opts.get("head_yaw_extra", 0.0))
	var protract_l: float = float(opts.get("protract_l", -12.0))
	_body_pose(poser, drop, lean, twist, pelvis_yaw, head_yaw_extra, head_nod, protract_l)
	_legs_pose(poser, opts.get("left_ankle", Vector3(0.17, 0.07, 0.16)), opts.get("right_ankle", Vector3(-0.16, 0.07, -0.08)), float(opts.get("left_yaw", 6.0)), float(opts.get("right_yaw", -20.0)))
	poser.solve_fk()
	var anchor: Vector3 = poser.bone_pos(str(opts.get("anchor_bone", "upperarm_r")))
	var butt_off: Vector3 = opts.get("butt_offset", Vector3(0.055, 0.035, 0.065))
	var butt_world: Vector3 = anchor + butt_off
	var aim: Vector3 = (opts.get("aim", Vector3(0.0, 0.0, 1.0)) as Vector3).normalized()
	var wb: Basis = _weapon_basis(aim, opts.get("up", Vector3.UP))
	var xf: Transform3D = Transform3D(wb, butt_world - wb * (wd["butt"] as Vector3))
	var grip_r: Vector3 = xf * (wd["grip_r"] as Vector3)
	var support: Vector3 = xf * (wd["support"] as Vector3)
	var hd_r: Vector3 = (xf.basis * Vector3(-0.2, 0.10, -1.0)).normalized()
	var hd_l: Vector3 = (xf.basis * Vector3(0.28, 0.12, -1.0)).normalized()
	var pole_r: Vector3 = Vector3(-0.70, -0.55, -0.45)
	var pole_l: Vector3 = Vector3(0.55, -0.75, 0.05)
	var wid: String = str(wd.get("id", ""))
	var fit_r: bool = false
	var fit_l: bool = false
	poser.solve_fk()
	if not grip_doc.is_empty():
		fit_r = poser.apply_weapon_fit_arm(grip_doc, wid, "r", xf, pole_r)
		fit_l = poser.apply_weapon_fit_arm(grip_doc, wid, "l", xf, pole_l)
	if fit_r and fit_l:
		poser.solve_fk()
		return xf
	if not fit_r:
		poser.ik_arm("r", grip_r - hd_r * 0.065, hd_r, pole_r)
	if not fit_l:
		poser.ik_arm("l", support - hd_l * 0.07, hd_l, pole_l)
	poser.solve_fk()
	if not grip_doc.is_empty():
		if not fit_r:
			poser.apply_grip_pose(grip_doc, "r", str(opts.get("grip_r", "rifle_right_grip")))
		if not fit_l:
			poser.apply_grip_pose(grip_doc, "l", str(opts.get("grip_l", "rifle_left_support")))
		poser.solve_fk()
	return xf


func _spawn_poser(faction: String, pos: Vector3) -> Dictionary:
	var inst := _load_glb("res://assets/" + faction + "_rifleman_lod0.glb")
	if inst == null:
		return {}
	var wrap := Node3D.new()
	wrap.name = faction + "_posed"
	wrap.position = pos
	wrap.add_child(inst)
	models_root.add_child(wrap)
	var skel: Skeleton3D = _find_skeleton(wrap)
	if skel == null or _poser_script == null:
		return {}
	var poser: RefCounted = _poser_script.new()
	poser.setup(skel)
	return {"wrap": wrap, "skel": skel, "poser": poser}


func _attach_weapon_grip(wrap: Node3D, weapon_id: String, xf: Transform3D) -> Node3D:
	var path := "res://weapons/%s/%s_lod0.glb" % [weapon_id, weapon_id]
	if not ResourceLoader.exists(path):
		return null
	var res = load(path)
	if res == null:
		return null
	var w: Node3D = res.instantiate() as Node3D
	w.transform = xf
	wrap.add_child(w)
	return w


func _aim_xf(xf: Transform3D, pos_local: Vector3, target_local: Vector3, fov: float) -> void:
	camera.fov = fov
	camera.look_at_from_position(xf * pos_local, xf * target_local, Vector3.UP)


func _render_grip_figure(faction: String, weapon_id: String, tag: String, prefix: String) -> void:
	await _clear_models()
	var s: Dictionary = _spawn_poser(faction, Vector3.ZERO)
	if s.is_empty():
		return
	var poser: RefCounted = s["poser"]
	var wd: Dictionary = _weapon_data(weapon_id)
	var xf: Transform3D = _pose_rifle_grip(poser, wd, {
		"drop": 0.05, "lean": 5.0, "twist": -26.0, "pelvis_yaw": -8.0, "head_nod": 3.0,
		"left_ankle": Vector3(0.17, 0.07, 0.15), "right_ankle": Vector3(-0.16, 0.07, -0.09),
		"left_yaw": 5.0, "right_yaw": -18.0,
		"anchor_bone": "upperarm_r", "butt_offset": Vector3(0.050, 0.030, 0.060),
		"aim": Vector3(0.0, 0.022, 1.0),
	})
	var wrap: Node3D = s["wrap"]
	_attach_weapon_grip(wrap, weapon_id, xf)
	poser.solve_fk()
	poser.apply()
	await get_tree().process_frame
	var sz: float = -0.312 if weapon_id == "smle_no1_mk3" else -0.222
	var trig_local := Vector3(0.0048, -0.054, -0.014) if weapon_id == "smle_no1_mk3" else Vector3(0.0040, -0.055, -0.007)
	var pts_r: Array = [poser.bone_pos("hand_r"), poser.bone_pos("index_03_r")]
	var pts_l: Array = [poser.bone_pos("hand_l"), poser.bone_pos("middle_03_l"), poser.bone_pos("thumb_03_l")]
	var pts_both: Array = pts_r + pts_l + [xf * trig_local]
	# right hand: view from in front of the sleeve so the cuff never blocks the hand
	_aim_xf(xf, Vector3(0.30, 0.15, -0.10), Vector3(0.0, -0.040, 0.060), 24.0)
	await _snap(prefix + "grip_" + tag + "_right_hand_outer", pts_r)
	_aim_xf(xf, Vector3(-0.28, 0.04, -0.05), Vector3(0.0, -0.045, 0.065), 24.0)
	await _snap(prefix + "grip_" + tag + "_right_hand_inner", pts_r)
	_aim_xf(xf, Vector3(0.08, -0.24, -0.12), Vector3(0.004, -0.052, 0.004), 22.0)
	await _snap(prefix + "grip_" + tag + "_trigger_close", [poser.bone_pos("index_03_r"), poser.bone_pos("hand_r"), xf * trig_local])
	_aim_xf(xf, Vector3(0.05, 0.42, -0.03), Vector3(0.0, -0.035, 0.068), 24.0)
	await _snap(prefix + "grip_" + tag + "_right_hand_top", pts_r)
	# left support hand: cameras centred on the fitted fore-end grip (front/side/top/under)
	_aim_xf(xf, Vector3(-0.28, 0.01, sz - 0.09), Vector3(0.0, -0.026, sz + 0.005), 24.0)
	await _snap(prefix + "grip_" + tag + "_left_hand_outer", pts_l)
	_aim_xf(xf, Vector3(0.30, 0.04, sz - 0.12), Vector3(0.0, -0.028, sz + 0.02), 24.0)
	await _snap(prefix + "grip_" + tag + "_left_hand_inner", pts_l)
	_aim_xf(xf, Vector3(0.0, 0.36, sz + 0.02), Vector3(0.0, -0.020, sz), 24.0)
	await _snap(prefix + "grip_" + tag + "_left_hand_top", pts_l)
	_aim_xf(xf, Vector3(0.16, -0.27, sz - 0.17), Vector3(0.0, -0.032, sz + 0.01), 26.0)
	await _snap(prefix + "grip_" + tag + "_left_hand_under", pts_l)
	_aim_xf(xf, Vector3(0.66, 0.34, 0.30), Vector3(0.0, -0.01, -0.11), 36.0)
	await _snap(prefix + "grip_" + tag + "_both_hands_3q", pts_both)
	_aim(Vector3(1.15, 1.45, 4.6), Vector3(0.0, 1.02, 0.0), 38.0)
	await _snap(prefix + "grip_" + tag + "_aim_5m", [poser.bone_pos("head"), poser.bone_pos("pelvis"), poser.bone_pos("hand_r"), poser.bone_pos("hand_l")])


func _render_grip_isolated(prefix: String) -> void:
	# relaxed hand and crate-rest hand on the A-pose soldier (no weapon)
	for pose_name in ["relaxed", "crate_rest"]:
		await _clear_models()
		var s: Dictionary = _spawn_poser("british", Vector3.ZERO)
		if s.is_empty():
			continue
		var poser: RefCounted = s["poser"]
		poser.reset()
		poser.solve_fk()
		poser.apply_grip_pose(grip_doc, "r", pose_name)
		poser.apply_grip_pose(grip_doc, "l", pose_name)
		poser.solve_fk()
		poser.apply()
		await get_tree().process_frame
		var rh: Vector3 = poser.bone_pos("hand_r")
		var lh: Vector3 = poser.bone_pos("hand_l")
		_aim(Vector3(-0.86, 1.07, 0.64), rh + (poser.bone_pos("middle_02_r") - rh) * 0.7, 28.0)
		await _snap(prefix + "grip_" + pose_name + "_right_hand", [rh, poser.bone_pos("middle_03_r")])
		_aim(Vector3(0.86, 1.07, 0.64), lh + (poser.bone_pos("middle_02_l") - lh) * 0.7, 28.0)
		await _snap(prefix + "grip_" + pose_name + "_left_hand", [lh, poser.bone_pos("middle_03_l")])

	# Mills No.5 hold: right hand gripping the bomb in front of the chest
	await _clear_models()
	var sm: Dictionary = _spawn_poser("british", Vector3.ZERO)
	if sm.is_empty():
		return
	var mposer: RefCounted = sm["poser"]
	_body_pose(mposer, 0.05, 4.0, -10.0, -4.0, 0.0, 4.0, -8.0)
	mposer.solve_fk()
	var bomb_xf: Transform3D = Transform3D(Basis(Vector3.UP, deg_to_rad(-18.0)) * Basis(Vector3.RIGHT, deg_to_rad(-12.0)), Vector3(-0.20, 1.14, 0.36))
	var sock: Vector3 = bomb_xf * Vector3(0.0, -0.012, 0.004)
	var hd: Vector3 = Vector3(0.15, 0.10, 1.0).normalized()
	mposer.ik_arm("r", sock - hd * 0.062, hd, Vector3(-0.75, -0.55, 0.1))
	mposer.solve_fk()
	if not grip_doc.is_empty():
		mposer.apply_grip_pose(grip_doc, "r", "mills_hold")
		mposer.solve_fk()
	mposer.apply()
	var wrap: Node3D = sm["wrap"]
	var bomb: Node3D = _attach_weapon_grip(wrap, "mills_no5", bomb_xf)
	if bomb != null:
		await get_tree().process_frame
		var mh: Vector3 = mposer.bone_pos("hand_r")
		_aim(bomb_xf * Vector3(0.30, 0.16, 0.34), bomb_xf * Vector3(0.0, 0.0, 0.0), 26.0)
		await _snap(prefix + "grip_mills_hold_right_hand", [bomb_xf * Vector3.ZERO, mh])
		_aim(bomb_xf * Vector3(-0.30, 0.14, 0.30), bomb_xf * Vector3(0.0, 0.0, 0.0), 26.0)
		await _snap(prefix + "grip_mills_hold_left_side", [bomb_xf * Vector3.ZERO, mh])


func _render_fp_grip(prefix: String) -> void:
	await _clear_models()
	var arms_path := "res://assets/british_rifleman_fp_arms.glb"
	var wpath := "res://weapons/smle_no1_mk3/smle_no1_mk3_lod0.glb"
	if not (ResourceLoader.exists(arms_path) and ResourceLoader.exists(wpath)):
		return
	if _poser_script == null or grip_doc.is_empty():
		return
	var wf: Dictionary = grip_doc.get("weapon_fit", {})
	var wfit: Variant = wf.get("smle_no1_mk3", {})
	if not (wfit is Dictionary) or not (wfit as Dictionary).has("right") or not (wfit as Dictionary).has("left"):
		return
	var wd_fit: Dictionary = wfit
	var r_wp: Array = (wd_fit["right"] as Dictionary)["wrist_pos_m"]
	var l_wp: Array = (wd_fit["left"] as Dictionary)["wrist_pos_m"]
	var r_local := Vector3(float(r_wp[0]), float(r_wp[1]), float(r_wp[2]))
	var l_local := Vector3(float(l_wp[0]), float(l_wp[1]), float(l_wp[2]))
	camera.fov = 72.0
	camera.look_at_from_position(Vector3.ZERO, Vector3(0.0, 0.0, -2.0), Vector3.UP)
	var rig_root := Node3D.new()
	rig_root.name = "fp_grip_rig"
	models_root.add_child(rig_root)
	var arms_inst: Node3D = (load(arms_path) as PackedScene).instantiate() as Node3D
	var model_xf := Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, -1.60, -0.085))
	arms_inst.transform = model_xf
	rig_root.add_child(arms_inst)
	var weapon_inst: Node3D = (load(wpath) as PackedScene).instantiate() as Node3D
	var inner: Node3D = weapon_inst.get_child(0) as Node3D
	inner.rotation_degrees = Vector3(1.5, 8.0, -8.0)
	inner.position = Vector3(0.100, -0.055, -0.145) - inner.transform.basis * r_local
	rig_root.add_child(weapon_inst)
	var sl: Node = weapon_inst.find_child("Sling", true, false)
	if sl is Node3D:
		(sl as Node3D).visible = false
	var skel: Skeleton3D = _find_skeleton(arms_inst)
	if skel == null:
		return
	var poser: RefCounted = _poser_script.new()
	poser.setup(skel)
	var fit_xf: Transform3D = model_xf.affine_inverse() * inner.transform
	var inv_basis: Basis = model_xf.basis.inverse()
	var pole_r: Vector3 = (inv_basis * Vector3(0.62, -0.86, 0.10)).normalized()
	var pole_l: Vector3 = (inv_basis * Vector3(-0.62, -0.86, 0.10)).normalized()
	poser.reset()
	poser.solve_fk()
	var ok_r: bool = poser.apply_weapon_fit_arm(grip_doc, "smle_no1_mk3", "r", fit_xf, pole_r)
	var ok_l: bool = poser.apply_weapon_fit_arm(grip_doc, "smle_no1_mk3", "l", fit_xf, pole_l)
	poser.solve_fk()
	poser.apply()
	var r_cam: Vector3 = inner.transform * r_local
	var l_cam: Vector3 = inner.transform * l_local
	var trig_cam: Vector3 = inner.transform * Vector3(0.0048, -0.054, -0.014)
	var mid_cam: Vector3 = (r_cam + l_cam) * 0.5
	print("PROBE_FP fit_r=", ok_r, " fit_l=", ok_l, " r_wrist_cam=", r_cam, " l_wrist_cam=", l_cam)
	await get_tree().process_frame
	await _snap(prefix + "grip_fp_british_smle_hip", [r_cam, l_cam, trig_cam])
	# diagnostic closeups of the posed FP rig using explicit camera-space world points;
	# hide the probe ground plane because the FP rig sits below y=0 around the eye origin
	var ground_was_visible: bool = ground != null and ground.visible
	if ground != null:
		ground.visible = false
	camera.fov = 26.0
	camera.look_at_from_position(r_cam + Vector3(0.24, 0.10, -0.11), trig_cam + Vector3(0.0, 0.02, 0.02), Vector3.UP)
	await _snap(prefix + "grip_fp_smle_right_close", [r_cam, trig_cam])
	camera.look_at_from_position(l_cam + Vector3(0.30, 0.12, 0.08), inner.transform * Vector3(0.0, -0.028, -0.292), Vector3.UP)
	await _snap(prefix + "grip_fp_smle_left_close", [l_cam, inner.transform * Vector3(0.0, -0.030, -0.292)])
	camera.fov = 31.0
	camera.look_at_from_position(mid_cam + Vector3(0.36, 0.17, -0.21), mid_cam + Vector3(0.0, -0.015, 0.015), Vector3.UP)
	await _snap(prefix + "grip_fp_smle_both_3q", [r_cam, l_cam, mid_cam])
	camera.fov = 28.0
	camera.look_at_from_position(trig_cam + Vector3(0.10, -0.24, -0.04), trig_cam + Vector3(0.00, 0.0, 0.01), Vector3.UP)
	await _snap(prefix + "grip_fp_smle_trigger_under", [r_cam, trig_cam])
	camera.look_at_from_position(r_cam + Vector3(0.16, 0.30, -0.04), r_cam + Vector3(-0.02, -0.03, -0.04), Vector3.UP)
	await _snap(prefix + "grip_fp_smle_right_top", [r_cam, trig_cam])
	camera.look_at_from_position(l_cam + Vector3(-0.24, 0.10, -0.12), l_cam + Vector3(0.04, -0.01, -0.02), Vector3.UP)
	await _snap(prefix + "grip_fp_smle_left_outer", [l_cam, inner.transform * Vector3(0.0, -0.030, -0.292)])
	if ground != null:
		ground.visible = ground_was_visible
	camera.fov = 72.0
	camera.look_at_from_position(Vector3.ZERO, Vector3(0.0, 0.0, -2.0), Vector3.UP)


func _render_grips() -> void:
	if grip_doc.is_empty() or _poser_script == null:
		print("GRIP_SKIP missing grip_poses.json or soldier_poser.gd")
		return
	var keep_w := out_w
	var keep_h := out_h
	out_w = 1920
	out_h = 1080
	DisplayServer.window_set_size(Vector2i(out_w, out_h))
	get_window().size = Vector2i(out_w, out_h)
	await get_tree().process_frame
	await get_tree().process_frame
	var prefix := "1920x1080_"
	await _render_grip_figure("british", "smle_no1_mk3", "british_smle", prefix)
	await _render_grip_figure("german", "gewehr_98", "german_g98", prefix)
	await _render_grip_isolated(prefix)
	await _render_fp_grip(prefix)
	await _clear_models()
	out_w = keep_w
	out_h = keep_h
