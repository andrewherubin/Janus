extends SceneTree

# Gate 1 look-dev probe for game/assets/eras/ww1/trench_kit.
# Run (from repo root):
#   Godot_v4.8-stable_win64_console.exe --path lookdev/trench_kit_lab -s res://render_kit.gd -- \
#       --shots-dir=C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/kit
# Assets are loaded at runtime through GLTFDocument and Image.load_from_file so
# no .import/.godot files are created inside the committed asset folder.

const SHEET_MAX_WIDTH := 15.5

var asset_root := ""
var shots_dir := ""
var scenes_filter := "all"
var manifest: Dictionary = {}
var kit_materials: Dictionary = {}
var scene_cache: Dictionary = {}
var world: Node3D
var camera: Camera3D
var ground_mat_plane: ORMMaterial3D
var ground_mat_mesh: ORMMaterial3D

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--asset-root="):
			asset_root = a.substr(13)
		elif a.begins_with("--shots-dir="):
			shots_dir = a.substr(12)
		elif a.begins_with("--scenes="):
			scenes_filter = a.substr(9)
	if asset_root == "":
		asset_root = ProjectSettings.globalize_path("res://../../game/assets/eras/ww1/trench_kit")
	if shots_dir == "":
		shots_dir = ProjectSettings.globalize_path("res://../../.lookdev_shots_unused")
	DirAccess.make_dir_recursive_absolute(shots_dir)
	root.size = Vector2i(1600, 900)
	call_deferred("_run")

func _load_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("cannot open " + path)
		return {}
	return JSON.parse_string(f.get_as_text())

func _load_tex(path: String) -> ImageTexture:
	var img := Image.load_from_file(path)
	if img == null:
		push_error("texture load failed: " + path)
		return null
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	tex.resource_name = path.get_file()
	return tex

func _make_materials() -> void:
	for mname in manifest["materials"].keys():
		var mdef: Dictionary = manifest["materials"][mname]
		var m := ORMMaterial3D.new()
		m.resource_name = mname
		m.albedo_texture = _load_tex(asset_root + "/" + mdef["outputs"]["albedo"]["file"])
		m.normal_enabled = true
		m.normal_texture = _load_tex(asset_root + "/" + mdef["outputs"]["normal"]["file"])
		m.normal_scale = 1.25 if mname == "burlap" else (1.15 if mname == "corrugated_iron" else 1.0)
		m.orm_texture = _load_tex(asset_root + "/" + mdef["outputs"]["orm"]["file"])
		m.ao_enabled = true
		m.vertex_color_use_as_albedo = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED if mdef["double_sided"] else BaseMaterial3D.CULL_BACK
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		kit_materials[mname] = m
	ground_mat_plane = (kit_materials["mud"] as ORMMaterial3D).duplicate() as ORMMaterial3D
	ground_mat_plane.resource_name = "probe_ground_plane"
	ground_mat_plane.vertex_color_use_as_albedo = false
	ground_mat_plane.cull_mode = BaseMaterial3D.CULL_DISABLED
	ground_mat_plane.albedo_color = Color(0.86, 0.85, 0.82)
	ground_mat_mesh = (kit_materials["mud"] as ORMMaterial3D).duplicate() as ORMMaterial3D
	ground_mat_mesh.resource_name = "probe_ground_mesh"
	ground_mat_mesh.vertex_color_use_as_albedo = false
	ground_mat_mesh.cull_mode = BaseMaterial3D.CULL_DISABLED
	ground_mat_mesh.albedo_color = Color(0.86, 0.85, 0.82)

func _match_material(src_name: String) -> String:
	var nm := src_name.strip_edges()
	if kit_materials.has(nm):
		return nm
	for key in kit_materials.keys():
		if nm.begins_with(key):
			return key
	return ""

func _load_kit_scene(id: String) -> Node3D:
	if scene_cache.has(id):
		return scene_cache[id]
	var path := asset_root + "/glb/" + id + ".glb"
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(path, state)
	if err != OK:
		push_error("GLB load failed (%d): %s" % [err, path])
		return null
	var node: Node3D = doc.generate_scene(state)
	var seen_mats := {}
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		for s in range(mesh.get_surface_count()):
			var src := mesh.surface_get_material(s)
			var nm: String = src.resource_name if src != null else ""
			var key := _match_material(nm)
			if key != "":
				mesh.surface_set_material(s, kit_materials[key])
				seen_mats[key] = true
			else:
				push_warning("unmatched material '%s' in %s" % [nm, id])
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	print("LOADED ", id, " mats=", seen_mats.keys())
	scene_cache[id] = node
	return node

func _module_meta(id: String) -> Dictionary:
	for m in manifest["modules"]:
		if m["id"] == id:
			return m
	push_error("module not in manifest: " + id)
	return {}

func _place(parent: Node3D, id: String, pos: Vector3, yaw_deg: float = 0.0, scale_f: float = 1.0, tilt: Vector3 = Vector3.ZERO) -> Node3D:
	var base := _load_kit_scene(id)
	if base == null:
		return null
	var inst: Node3D = base.duplicate()
	inst.position = pos
	inst.rotation = Vector3(deg_to_rad(tilt.x), deg_to_rad(yaw_deg), deg_to_rad(tilt.z))
	inst.scale = Vector3.ONE * scale_f
	parent.add_child(inst)
	return inst

func _setup_world() -> void:
	world = Node3D.new()
	world.name = "ProbeWorld"
	root.add_child(world)
	# --- environment: overcast dawn / mud ---
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.33, 0.37, 0.41)
	sm.sky_horizon_color = Color(0.68, 0.70, 0.71)
	sm.ground_horizon_color = Color(0.67, 0.69, 0.70)
	sm.ground_bottom_color = Color(0.62, 0.64, 0.65)
	sm.sun_angle_max = 16.0
	sm.sun_curve = 0.22
	sm.sky_energy_multiplier = 0.9
	sky.sky_material = sm
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.62, 0.66, 0.70)
	env.ambient_light_energy = 1.10
	env.ambient_light_sky_contribution = 0.85
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.06
	env.tonemap_white = 6.0
	env.ssao_enabled = false
	env.ssr_enabled = false
	env.sdfgi_enabled = false
	env.glow_enabled = true
	env.glow_intensity = 0.25
	env.glow_strength = 0.9
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.15
	env.fog_enabled = true
	env.fog_light_color = Color(0.57, 0.59, 0.60)
	env.fog_light_energy = 0.85
	env.fog_density = 0.0105
	env.fog_sky_affect = 0.55
	env.fog_aerial_perspective = 0.35
	env.fog_height = 1.5
	env.fog_height_density = 0.02
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0085
	env.volumetric_fog_albedo = Color(0.76, 0.79, 0.82)
	env.volumetric_fog_length = 52.0
	env.volumetric_fog_sky_affect = 0.35
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.05
	env.adjustment_saturation = 0.86
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	# --- lights: one soft low sun + one shadowless fill ---
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-44.0, 36.0, 0.0)
	sun.light_color = Color(0.97, 0.94, 0.88)
	sun.light_energy = 1.18
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 48.0
	sun.directional_shadow_split_1 = 0.22
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_fade_start = 0.85
	sun.shadow_bias = 0.045
	sun.shadow_normal_bias = 1.4
	sun.shadow_blur = 1.4
	sun.directional_shadow_pancake_size = 20.0
	sun.light_angular_distance = 2.0
	world.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-24.0, -142.0, 0.0)
	fill.light_color = Color(0.74, 0.82, 0.92)
	fill.light_energy = 0.40
	fill.shadow_enabled = false
	world.add_child(fill)
	camera = Camera3D.new()
	camera.near = 0.05
	camera.far = 180.0
	camera.fov = 42.0
	world.add_child(camera)
	camera.current = true

func _clear_world() -> void:
	if world != null:
		world.queue_free()
		world = null
	await process_frame

func _add_plane_ground(size_x: float, size_z: float, pos: Vector3 = Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(size_x, size_z)
	mi.mesh = pm
	var mat := ground_mat_plane.duplicate() as ORMMaterial3D
	mat.uv1_scale = Vector3(size_x / 2.0, size_z / 2.0, 1.0)
	mi.material_override = mat
	mi.position = pos
	world.add_child(mi)

func _set_camera(pos: Vector3, target: Vector3, fov: float) -> void:
	camera.position = pos
	camera.fov = fov
	camera.look_at(target, Vector3.UP)

func _capture_pair(base_name: String, sizes: Array) -> void:
	for sz in sizes:
		var w: int = sz[0]
		var h: int = sz[1]
		root.size = Vector2i(w, h)
		DisplayServer.window_set_size(Vector2i(w, h))
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		if img == null:
			push_error("capture failed: " + base_name)
			continue
		var path := shots_dir + "/" + base_name + "_%dx%d.png" % [w, h]
		img.save_png(path)
		print("CAPTURE ", path, " ", img.get_width(), "x", img.get_height())

# ---------------------------------------------------------------------------
# contact sheets
# ---------------------------------------------------------------------------

func _label_lines(id: String, meta: Dictionary) -> Array:
	var line2 := "%d tris | %d mat%s" % [int(meta["tris"]), int(meta["material_slots"]), "" if int(meta["material_slots"]) == 1 else "s"]
	if meta["lod1"] != null:
		line2 += " | LOD1 %d" % int(meta["lod1"]["tris"])
	return [id, line2]

func _label_width(lines: Array, size: float) -> float:
	var n := 0
	for l in lines:
		n = maxi(n, String(l).length())
	return float(n) * size * 0.62 + 0.30

func _make_label(text: String, pos: Vector3, size: float = 0.20) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font_size = 64
	lbl.pixel_size = size / 64.0
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = false
	lbl.fixed_size = false
	lbl.modulate = Color(0.96, 0.95, 0.9)
	lbl.outline_size = 14
	lbl.outline_modulate = Color(0.04, 0.04, 0.04)
	lbl.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	lbl.position = pos
	world.add_child(lbl)

func _build_sheet(title: String, ids: Array, max_width: float, item_gap: float = 0.45) -> void:
	print("BUILD_SHEET ", title)
	_add_plane_ground(90.0, 70.0)
	var label_size := 0.20
	# greedy rows using label-aware item widths
	var rows: Array = []
	var row: Array = []
	var row_w := 0.0
	var row_info: Dictionary = {}
	for id in ids:
		var meta := _module_meta(id)
		var lines := _label_lines(id, meta)
		var lw := _label_width(lines, label_size)
		var mw: float = float(meta["dimensions_m"][0])
		var iw: float = maxf(mw, lw)
		if row.size() > 0 and row_w + iw + item_gap > max_width:
			rows.append({"items": row, "width": row_w})
			row = []
			row_w = 0.0
		row.append({"id": id, "lines": lines, "iw": iw, "mw": mw})
		row_w += iw + item_gap
	if row.size() > 0:
		rows.append({"items": row, "width": row_w - item_gap})
	var z_cursor := 0.0
	var xmin := 1e9
	var xmax := -1e9
	var zmin := 1e9
	var zmax := -1e9
	var max_h := 0.0
	for r in rows:
		var items: Array = r["items"]
		var rw: float = r["width"]
		var row_depth := 0.0
		var row_h := 0.0
		for it in items:
			row_depth = maxf(row_depth, float(_module_meta(String(it["id"]))["dimensions_m"][2]))
			row_h = maxf(row_h, float(_module_meta(String(it["id"]))["dimensions_m"][1]))
		max_h = maxf(max_h, row_h)
		var x := -rw * 0.5
		for it in items:
			var id := String(it["id"])
			var meta := _module_meta(id)
			var mw: float = it["mw"]
			var iw: float = it["iw"]
			var md: float = meta["dimensions_m"][2]
			var cx := x + iw * 0.5
			var cz := z_cursor - md * 0.5
			_place(world, id, Vector3(cx, 0.0, cz), 0.0, 1.0)
			var lines: Array = it["lines"]
			_make_label(String(lines[0]) + "\n" + String(lines[1]), Vector3(cx, 0.13, z_cursor + 0.44), label_size)
			xmin = minf(xmin, cx - iw * 0.5)
			xmax = maxf(xmax, cx + iw * 0.5)
			zmin = minf(zmin, z_cursor - row_depth)
			zmax = maxf(zmax, z_cursor + 0.46)
			x += iw + item_gap
		z_cursor -= row_depth + row_h * 1.18 + 0.95
	# fit camera to actual extents (row spacing already accounts for projected height)
	var fov := 38.0
	var aspect := 16.0 / 9.0
	var half_h_tan := tan(deg_to_rad(fov * 0.5))
	var half_w_tan := half_h_tan * aspect
	var width := xmax - xmin
	var depth := zmax - zmin
	var center_x := (xmin + xmax) * 0.5
	var center_z := (zmin + zmax) * 0.5
	var elev := deg_to_rad(40.0)
	var target := Vector3(center_x, 0.16, center_z + depth * 0.08)
	var proj_h := depth * sin(elev) + max_h * cos(elev) + 0.75
	var dist_w := (width * 0.5 + 1.15) / (half_w_tan * 0.92)
	var dist_h := (proj_h * 0.5 + 0.60) / (half_h_tan * 0.86)
	var dist: float = maxf(dist_w, dist_h)
	_set_camera(target + Vector3(0.0, sin(elev), cos(elev)) * dist, target, fov)

func _run_sheets(sizes: Array) -> void:
	var sheets := {
		"sheet_revetments": {
			"ids": ["revet_timber_4m", "revet_timber_6m_sag", "revet_corrugated_4m", "revet_corrugated_broken_4m", "revet_hurdle_4m"],
			"width": 15.0,
		},
		"sheet_sandbags": {
			"ids": ["sandbag_parapet_4m", "sandbag_parados_3m", "sandbag_pile_a", "sandbag_cluster_parapet_a", "sandbag_cluster_parapet_b", "sandbag_cluster_low_a", "sandbag_single_a"],
			"width": 15.5,
		},
		"sheet_duckboards_fixtures": {
			"ids": ["duckboard_2p4_a", "duckboard_2p4_b_broken", "duckboard_2p4_c_sunk", "duckboard_stack_a", "firestep_boards_3m", "trench_ladder_2p4m", "dugout_entrance_a"],
			"width": 15.0,
		},
		"sheet_wire_supplies": {
			"ids": ["wire_picket_screw", "wire_belt_straight_4m", "wire_belt_concertina_4m", "wire_belt_broken_4m", "crate_ammo_a", "crate_grenade_b", "barrel_a", "petrol_can_a", "pillbox_embrasure_a"],
			"width": 14.5,
		},
		"sheet_crater_debris": {
			"ids": ["crater_rim_debris_a", "crater_rim_debris_b", "crater_rim_rubble_a", "debris_scatter_a", "debris_scatter_b"],
			"width": 12.0,
		},
		"sheet_trees": {
			"ids": ["tree_stump_a", "tree_trunk_shattered_a", "tree_trunk_leaning_b", "tree_log_fallen_a", "tree_branches_a"],
			"width": 12.5,
		},
		"sheet_ruins": {
			"ids": ["ruin_wall_brick_a", "ruin_wall_corner_b", "ruin_wall_low_c", "ruin_rubble_pile_a"],
			"width": 14.5,
		},
	}
	for key in sheets.keys():
		if scenes_filter != "all" and not scenes_filter.split(",").has(key):
			continue
		await _clear_world()
		_setup_world()
		var sheet: Dictionary = sheets[key]
		_build_sheet(key, sheet["ids"], float(sheet["width"]))
		await _capture_pair(key, sizes)

# ---------------------------------------------------------------------------
# 30 m assembled bay mockup (probe-only terrain cut + kit instances)
# ---------------------------------------------------------------------------

const CRATERS := [
	{"x": -7.5, "z": 6.6, "r": 1.50, "d": 0.54, "debris": "crater_rim_debris_a"},
	{"x": 1.5, "z": 7.2, "r": 1.40, "d": 0.48, "debris": "crater_rim_debris_b"},
	{"x": 8.2, "z": 5.9, "r": 1.55, "d": 0.56, "debris": "crater_rim_rubble_a"},
]

func _ground_height(x: float, z: float) -> float:
	var h := 0.0
	var in_trench := x >= -15.9 and x <= 17.8
	if in_trench:
		var floor := false
		if x > 15.55 and absf(z) <= 1.20:
			floor = true
		elif absf(z) <= 0.72:
			floor = true
		if floor:
			h = -1.55
	for c in CRATERS:
		var dx: float = x - float(c["x"])
		var dz: float = z - float(c["z"])
		var d := sqrt(dx * dx + dz * dz)
		var r: float = float(c["r"])
		var depth: float = float(c["d"])
		if d < r:
			var t := 1.0 - (d / r) * (d / r)
			h -= depth * pow(t, 1.35)
		elif d < r * 1.5:
			var u := (d - r) / (r * 0.5)
			h += 0.16 * depth * sin(PI * u)
	if not in_trench and (z > 10.2 or z < -3.2):
		h += 0.035 * sin(x * 0.8 + z * 0.35) * cos(z * 0.62 - x * 0.2)
	return h

func _ground_normal(x: float, z: float) -> Vector3:
	var e := 0.18
	var hx := _ground_height(x + e, z) - _ground_height(x - e, z)
	var hz := _ground_height(x, z + e) - _ground_height(x, z - e)
	return Vector3(-hx / (2.0 * e), 1.0, -hz / (2.0 * e)).normalized()

func _add_probe_terrain() -> void:
	var x0 := -36.0
	var x1 := 36.0
	var z0 := -19.0
	var z1 := 29.0
	var step := 0.5
	var nx := int(round((x1 - x0) / step))
	var nz := int(round((z1 - z0) / step))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in range(nz + 1):
		var z := z0 + iz * step
		for ix in range(nx + 1):
			var x := x0 + ix * step
			st.set_normal(_ground_normal(x, z))
			st.set_uv(Vector2(x / 2.0, z / 2.0))
			st.set_color(Color.WHITE)
			st.add_vertex(Vector3(x, _ground_height(x, z), z))
	for iz in range(nz):
		for ix in range(nx):
			var a := iz * (nx + 1) + ix
			var b := a + 1
			var c := a + (nx + 1)
			var d := c + 1
			st.add_index(a)
			st.add_index(b)
			st.add_index(c)
			st.add_index(b)
			st.add_index(d)
			st.add_index(c)
	st.generate_tangents()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mat := ground_mat_mesh.duplicate() as ORMMaterial3D
	mat.uv1_scale = Vector3.ONE
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	world.add_child(mi)

func _build_bay() -> void:
	_add_probe_terrain()
	var floor_y := -1.55
	var front_z := 0.77
	var rear_z := -0.74
	# revetments: front (parapet side) covers x -15..15
	_place(world, "revet_timber_6m_sag", Vector3(-12.0, floor_y, front_z), 180.0)
	_place(world, "revet_corrugated_4m", Vector3(-7.0, floor_y, front_z), 180.0)
	_place(world, "revet_hurdle_4m", Vector3(-3.0, floor_y, front_z - 0.02), 180.0)
	_place(world, "revet_timber_4m", Vector3(1.0, floor_y, front_z), 180.0)
	_place(world, "revet_corrugated_broken_4m", Vector3(5.0, floor_y, front_z + 0.02), 180.0)
	_place(world, "revet_corrugated_4m", Vector3(9.0, floor_y, front_z), 180.0)
	_place(world, "revet_timber_4m", Vector3(13.0, floor_y, front_z), 180.0)
	# revetments: rear (parados side) covers x -15..15, faces +Z
	_place(world, "revet_timber_4m", Vector3(-13.0, floor_y, rear_z), 0.0)
	_place(world, "revet_corrugated_4m", Vector3(-9.0, floor_y, rear_z), 0.0)
	_place(world, "revet_timber_6m_sag", Vector3(-4.0, floor_y, rear_z), 0.0)
	_place(world, "revet_hurdle_4m", Vector3(1.0, floor_y, rear_z + 0.02), 0.0)
	_place(world, "revet_corrugated_4m", Vector3(5.0, floor_y, rear_z), 0.0)
	_place(world, "revet_timber_4m", Vector3(9.0, floor_y, rear_z), 0.0)
	_place(world, "revet_corrugated_broken_4m", Vector3(13.0, floor_y, rear_z), 0.0)
	# duckboards along the floor
	var duck_variants := ["duckboard_2p4_a", "duckboard_2p4_c_sunk", "duckboard_2p4_a", "duckboard_2p4_b_broken", "duckboard_2p4_a", "duckboard_2p4_c_sunk", "duckboard_2p4_a", "duckboard_2p4_b_broken", "duckboard_2p4_a", "duckboard_2p4_a", "duckboard_2p4_c_sunk"]
	for i in range(11):
		var x := -12.0 + i * 2.4
		var yaw_jit := sin(i * 2.17) * 1.6
		_place(world, duck_variants[i], Vector3(x, floor_y + (0.012 if i % 3 == 2 else 0.0), -0.06), yaw_jit)
	# fire-step boards against the parapet wall
	for i in range(7):
		var x := -13.5 + i * 4.45
		if x > 14.5:
			break
		_place(world, "firestep_boards_3m", Vector3(x, floor_y, 0.61), 180.0, 1.0, Vector3(0.0, 0.0, sin(i * 1.7) * 0.8))
	# parapet sandbags on front lip, parados on rear lip
	for i in range(7):
		var x := -12.0 + i * 4.0
		_place(world, "sandbag_parapet_4m", Vector3(x, 0.0, 1.18), sin(i * 1.9) * 1.5)
	var top_spots := [[-6.2, -5.0, "a"], [1.6, 4.0, "b"], [9.4, -6.0, "a"]]
	for ts in top_spots:
		var cid := "sandbag_cluster_parapet_a" if String(ts[2]) == "a" else "sandbag_cluster_parapet_b"
		_place(world, cid, Vector3(float(ts[0]), 0.49, 1.16), float(ts[1]))
	for i in range(8):
		var x := -13.1 + i * 3.75
		_place(world, "sandbag_parados_3m", Vector3(x, 0.0, -1.16), 180.0 + sin(i * 2.3) * 2.0)
	for i in range(3):
		_place(world, "sandbag_cluster_low_a", Vector3(-9.8 + i * 8.2, 0.33, -1.14), 180.0 + i * 5.0)
	# ladder in the trench
	var ladder := _place(world, "trench_ladder_2p4m", Vector3(8.4, floor_y, -0.47), 0.0)
	if ladder != null:
		ladder.rotation.x = deg_to_rad(-10.0)
	# dugout at the far end of the bay, facing back down the trench (-X)
	_place(world, "dugout_entrance_a", Vector3(16.35, floor_y, 0.0), -90.0)
	_place(world, "sandbag_pile_a", Vector3(14.6, 0.0, -1.9), 12.0)
	_place(world, "sandbag_cluster_parapet_b", Vector3(16.3, -1.40, 1.15), 0.0)
	# wire belts in No Man's Land
	_place(world, "wire_belt_concertina_4m", Vector3(-11.0, 0.0, 3.35), 2.0)
	_place(world, "wire_belt_straight_4m", Vector3(-6.95, 0.0, 3.45), -3.0)
	_place(world, "wire_belt_concertina_4m", Vector3(-2.85, 0.0, 3.30), 1.5)
	_place(world, "wire_belt_broken_4m", Vector3(1.75, 0.0, 3.42), 0.0)
	_place(world, "wire_belt_straight_4m", Vector3(5.8, 0.0, 3.36), 2.0)
	_place(world, "wire_belt_concertina_4m", Vector3(9.95, 0.0, 3.45), -2.0)
	_place(world, "wire_belt_straight_4m", Vector3(-8.4, 0.0, 4.85), 4.0)
	_place(world, "wire_belt_concertina_4m", Vector3(-4.2, 0.0, 4.95), -1.5)
	_place(world, "wire_belt_straight_4m", Vector3(7.2, 0.0, 4.95), -3.5)
	# crater rim debris on the three probe bowls
	for c in CRATERS:
		_place(world, String(c["debris"]), Vector3(float(c["x"]), -0.03, float(c["z"])), 25.0 + float(c["r"]) * 40.0, 1.12)
	# shattered orchard
	_place(world, "tree_trunk_shattered_a", Vector3(-5.6, 0.0, 9.2), 25.0)
	_place(world, "tree_trunk_leaning_b", Vector3(4.9, 0.0, 10.1), 12.0)
	_place(world, "tree_stump_a", Vector3(-11.4, 0.0, 7.4), 40.0)
	_place(world, "tree_stump_a", Vector3(11.9, 0.0, 8.2), 130.0)
	_place(world, "tree_log_fallen_a", Vector3(10.9, 0.0, 9.4), 58.0)
	_place(world, "tree_branches_a", Vector3(-9.0, 0.0, 8.6), 15.0)
	_place(world, "tree_branches_a", Vector3(2.4, 0.0, 10.8), 110.0)
	_place(world, "tree_branches_a", Vector3(-1.6, 0.0, 5.2), 200.0)
	# ruined farmhouse fragments
	_place(world, "ruin_wall_brick_a", Vector3(13.4, 0.0, 2.2), -24.0)
	_place(world, "ruin_rubble_pile_a", Vector3(11.6, 0.0, 2.8), 20.0)
	_place(world, "ruin_wall_corner_b", Vector3(-14.1, 0.0, 2.2), 32.0)
	_place(world, "ruin_wall_low_c", Vector3(-11.8, 0.0, -2.9), 78.0)
	_place(world, "ruin_wall_brick_a", Vector3(-9.4, 0.0, -6.0), 165.0)
	# supply dump behind the parados, left rear
	_place(world, "barrel_a", Vector3(-13.6, 0.0, -2.25), 15.0)
	_place(world, "crate_ammo_a", Vector3(-12.85, 0.0, -2.0), 24.0)
	_place(world, "crate_ammo_a", Vector3(-12.9, 0.31, -2.02), -8.0)
	_place(world, "crate_grenade_b", Vector3(-12.05, 0.0, -2.55), -16.0)
	_place(world, "petrol_can_a", Vector3(-13.45, 0.0, -1.72), 42.0)
	_place(world, "petrol_can_a", Vector3(-13.15, 0.0, -1.62), 100.0)
	_place(world, "duckboard_stack_a", Vector3(-10.4, 0.0, -2.45), 8.0)
	# pillbox strongpoint in No Man's Land, right background
	_place(world, "pillbox_embrasure_a", Vector3(11.6, 0.0, 10.6), -142.0)

func _run_bay(sizes: Array) -> void:
	var tokens := scenes_filter.split(",")
	var bay_enabled := scenes_filter == "all" or tokens.has("bay")
	for t in tokens:
		if t.begins_with("bay_"):
			bay_enabled = true
	if not bay_enabled:
		return
	await _clear_world()
	_setup_world()
	_build_bay()
	var shots := [
		{"name": "bay_30m_inside_trench", "pos": Vector3(-11.2, 0.28, -0.10), "target": Vector3(5.5, -0.80, 0.15), "fov": 64.0},
		{"name": "bay_30m_nml_low", "pos": Vector3(-0.6, 1.65, 8.9), "target": Vector3(2.4, -0.35, 0.0), "fov": 50.0},
		{"name": "bay_30m_nml_threequarter", "pos": Vector3(-3.8, 4.2, 13.4), "target": Vector3(1.4, -0.45, 0.8), "fov": 46.0},
	]
	for s in shots:
		if scenes_filter != "all" and not tokens.has("bay") and not tokens.has(String(s["name"])):
			continue
		_set_camera(s["pos"] as Vector3, s["target"] as Vector3, float(s["fov"]))
		await _capture_pair(String(s["name"]), sizes)


# ---------------------------------------------------------------------------
# hero close-up captures (1-3 m review framing)
# ---------------------------------------------------------------------------

func _run_closeups(sizes: Array) -> void:
	var tokens := scenes_filter.split(",")
	if scenes_filter != "all" and not tokens.has("closeups") and not tokens.has("closeup"):
		var any_closeup := false
		for t in tokens:
			if t.begins_with("closeup_"):
				any_closeup = true
		if not any_closeup:
			return
	var closeups := {
		"closeup_sandbags": {
			"place": [["sandbag_parapet_4m", Vector3(0.0, 0.0, 0.0), 0.0]],
			"pos": Vector3(0.55, 0.66, 2.15), "target": Vector3(-0.05, 0.26, 0.05), "fov": 34.0,
		},
		"closeup_sandbag_clusters": {
			"place": [["sandbag_cluster_parapet_a", Vector3(-0.68, 0.0, 0.0), 4.0],
				["sandbag_cluster_parapet_b", Vector3(0.66, 0.0, 0.02), -3.0],
				["sandbag_single_a", Vector3(0.02, 0.0, 0.62), 22.0]],
			"pos": Vector3(0.14, 0.52, 1.55), "target": Vector3(0.0, 0.17, 0.15), "fov": 36.0,
		},
		"closeup_wire_concertina": {
			"place": [["wire_belt_concertina_4m", Vector3(0.0, 0.0, 0.0), 0.0],
				["wire_belt_broken_4m", Vector3(0.4, 0.0, -1.25), 4.0]],
			"pos": Vector3(1.5, 0.88, 2.15), "target": Vector3(0.2, 0.52, 0.0), "fov": 42.0,
		},
		"closeup_wire_picket": {
			"place": [["wire_picket_screw", Vector3(0.0, 0.0, 0.0), 0.0],
				["wire_belt_straight_4m", Vector3(1.9, 0.0, -0.5), 10.0]],
			"pos": Vector3(0.52, 0.82, 1.45), "target": Vector3(0.06, 0.62, 0.0), "fov": 40.0,
		},
		"closeup_revetments": {
			"place": [["revet_timber_4m", Vector3(-2.08, 0.0, 0.0), 0.0],
				["revet_corrugated_4m", Vector3(2.10, 0.0, 0.02), 0.0]],
			"pos": Vector3(1.25, 1.08, 2.75), "target": Vector3(0.15, 0.82, 0.0), "fov": 48.0,
		},
		"closeup_revet_broken_hurdle": {
			"place": [["revet_corrugated_broken_4m", Vector3(-2.08, 0.0, 0.0), 0.0],
				["revet_hurdle_4m", Vector3(2.10, 0.0, 0.0), 0.0]],
			"pos": Vector3(2.0, 1.05, 2.85), "target": Vector3(0.0, 0.82, 0.0), "fov": 50.0,
		},
		"closeup_dugout": {
			"place": [["dugout_entrance_a", Vector3(0.0, 0.0, 0.0), 0.0]],
			"pos": Vector3(0.35, 1.42, 4.35), "target": Vector3(0.0, 1.05, 0.0), "fov": 48.0,
		},
		"closeup_ruin_walls": {
			"place": [["ruin_wall_brick_a", Vector3(-2.25, 0.0, 0.0), 12.0],
				["ruin_wall_corner_b", Vector3(1.55, 0.0, -0.25), 24.0],
				["ruin_wall_low_c", Vector3(0.0, 0.0, 1.9), 4.0]],
			"pos": Vector3(0.35, 1.62, 5.35), "target": Vector3(0.1, 0.95, 0.0), "fov": 44.0,
		},
		"closeup_ruin_rubble": {
			"place": [["ruin_rubble_pile_a", Vector3(0.0, 0.0, 0.0), 6.0],
				["debris_scatter_b", Vector3(1.85, 0.0, 0.55), 30.0]],
			"pos": Vector3(0.75, 0.92, 2.85), "target": Vector3(0.35, 0.26, 0.0), "fov": 40.0,
		},
		"closeup_trees": {
			"place": [["tree_trunk_shattered_a", Vector3(-1.15, 0.0, 0.0), 15.0],
				["tree_trunk_leaning_b", Vector3(0.95, 0.0, -0.15), 10.0],
				["tree_stump_a", Vector3(0.12, 0.0, 1.15), 40.0],
				["tree_branches_a", Vector3(1.45, 0.0, 1.2), 60.0]],
			"pos": Vector3(0.3, 1.55, 4.95), "target": Vector3(0.05, 1.35, 0.0), "fov": 46.0,
		},
		"closeup_tree_log": {
			"place": [["tree_log_fallen_a", Vector3(0.0, 0.0, 0.0), 8.0]],
			"pos": Vector3(1.55, 0.85, 2.65), "target": Vector3(0.95, 0.35, 0.0), "fov": 42.0,
		},
		"closeup_crater_debris_a": {
			"place": [["crater_rim_debris_a", Vector3(0.0, 0.0, 0.0), 0.0]],
			"pos": Vector3(-0.9, 1.55, 4.25), "target": Vector3(-0.1, 0.16, 0.0), "fov": 40.0,
		},
		"closeup_crater_debris_b": {
			"place": [["crater_rim_debris_b", Vector3(-1.95, 0.0, 0.0), 0.0],
				["crater_rim_rubble_a", Vector3(2.0, 0.0, 0.15), 14.0],
				["debris_scatter_a", Vector3(0.05, 0.0, 1.55), 20.0]],
			"pos": Vector3(0.1, 1.6, 4.75), "target": Vector3(0.0, 0.14, 0.0), "fov": 44.0,
		},
		"closeup_duckboard_supplies": {
			"place": [["duckboard_2p4_a", Vector3(-1.55, 0.0, 0.0), 6.0],
				["duckboard_2p4_b_broken", Vector3(0.98, 0.0, 0.1), -4.0],
				["crate_ammo_a", Vector3(-0.25, 0.0, 1.22), 18.0],
				["crate_grenade_b", Vector3(0.85, 0.0, 1.42), -12.0],
				["barrel_a", Vector3(1.85, 0.0, 1.15), 24.0]],
			"pos": Vector3(0.45, 1.35, 3.75), "target": Vector3(0.25, 0.22, 0.55), "fov": 46.0,
		},
	}
	for key in closeups.keys():
		if scenes_filter != "all" and not tokens.has("closeups") and not tokens.has(key):
			continue
		await _clear_world()
		_setup_world()
		_add_plane_ground(40.0, 30.0)
		var cdef: Dictionary = closeups[key]
		for pl in cdef["place"]:
			_place(world, String(pl[0]), pl[1] as Vector3, float(pl[2]), 1.0)
		_set_camera(cdef["pos"] as Vector3, cdef["target"] as Vector3, float(cdef["fov"]))
		await _capture_pair(key, sizes)


func _cleanup_probe() -> void:
	await _clear_world()
	for k in scene_cache.keys():
		var n: Node = scene_cache[k]
		if is_instance_valid(n):
			n.free()
	scene_cache.clear()
	kit_materials.clear()
	ground_mat_plane = null
	ground_mat_mesh = null
	await process_frame
	await process_frame

func _run() -> void:
	manifest = _load_json(asset_root + "/manifest.json")
	if manifest.is_empty():
		push_error("manifest missing; aborting")
		quit(1)
		return
	_make_materials()
	var sizes := [[1600, 900], [1920, 1080]]
	await _run_sheets(sizes)
	await _run_bay(sizes)
	await _run_closeups(sizes)
	await _cleanup_probe()
	print("PROBE_DONE")
	quit(0)
