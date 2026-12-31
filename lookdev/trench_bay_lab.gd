extends Node3D

## Gate 1 WW1 terrain look-dev lab (trench bay + approach, overcast Somme dawn).
##
## Loads the committed compiled terrain patch (0.5 m / 16-bit heightfield,
## baked splat maps, corridor strip mesh, separate water mesh, packed CC0 PBR
## atlases and overcast HDRI) and renders fixed camera stations with Forward+.
##
## Modes (user args after "--"):
##   --station=over_top|trench_level|approach|no_mans_land
##   --shot=<png path outside repo>         capture one frame and quit
##   --bench=<json path outside repo>       warmed 150-frame probe and quit
##   --width=1920 --height=1080
##   --frames=150 --warmup=24
##   --ablate=shadows,strip,water,terrain,volfog,fog,glow   perf ablations
## With no args: interactive window, keys 1-4 switch stations, Esc quits.

const TERRAIN_DIR := "res://game/assets/eras/ww1/terrain/"
const SHADER_TERRAIN := "res://game/shaders/ww1/terrain_ww1.gdshader"
const SHADER_WATER := "res://game/shaders/ww1/water_puddle.gdshader"
const SHADER_SKY_FALLBACK := "res://game/shaders/overcast_sky.gdshader"
const PATCH_MIN := Vector2(-64.0, -64.0)
const PATCH_SIZE := 128.0
const GRID_N := 257
const GRID_CELL := 0.5

var _args: Dictionary = {}
var _mode: String = ""
var _station_name: String = "over_top"
var _ablate: Dictionary = {}

var _env: Environment
var _world_env: WorldEnvironment
var _sun: DirectionalLight3D
var _fill: DirectionalLight3D
var _camera: Camera3D
var _terrain_mi: MeshInstance3D
var _strip_mi: MeshInstance3D
var _apron_mi: MeshInstance3D
var _shadow_mi: MeshInstance3D
var _water_mi: MeshInstance3D
var _terrain_mat: ShaderMaterial
var _water_mat: ShaderMaterial
var _height_q: PackedByteArray
var _stations: Dictionary = {}
var _frame_counter: int = 0


func _ready() -> void:
	_args = _parse_args()
	_mode = String(_args.get("mode", ""))
	_station_name = String(_args.get("station", "over_top"))
	_ablate = _parse_csv_set(String(_args.get("ablate", "")))
	if _ablate.is_empty() and _args.has("ablate") and String(_args.get("ablate")) == "none":
		_ablate = {}
	var width := int(_args.get("width", "1920"))
	var height := int(_args.get("height", "1080"))
	_configure_window(width, height)
	_configure_render_server()
	_load_height_field()
	_build_stations()
	_build_environment()
	_build_lights()
	_build_terrain()
	_build_water()
	_build_camera()
	_apply_station(_station_name)
	_print_banner(width, height)
	if _mode == "shot":
		await _run_shot()
	elif _mode == "bench":
		await _run_bench()
	# interactive mode stays open until Esc.


func _parse_args() -> Dictionary:
	var out := {}
	for raw in OS.get_cmdline_user_args():
		if not raw.begins_with("--"):
			continue
		var stripped := raw.substr(2)
		var idx := stripped.find("=")
		if idx >= 0:
			out[stripped.substr(0, idx)] = stripped.substr(idx + 1)
		else:
			out[stripped] = "1"
	if out.has("shot"):
		out["mode"] = "shot"
	elif out.has("bench"):
		out["mode"] = "bench"
	return out


func _parse_csv_set(csv: String) -> Dictionary:
	var out := {}
	for part in csv.split(",", false):
		var key := part.strip_edges().to_lower()
		if key != "":
			out[key] = true
	return out


func _configure_window(width: int, height: int) -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var window := get_window()
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	window.content_scale_factor = 1.0
	window.size = Vector2i(width, height)
	DisplayServer.window_set_size(Vector2i(width, height))
	var screen := DisplayServer.screen_get_size()
	if screen.x > width + 60 and screen.y > height + 80:
		DisplayServer.window_set_position(Vector2i(20, 40))
	if _mode == "bench":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0


func _configure_render_server() -> void:
	# Standards: 2048 atlas, 2 splits, 90 m, filter quality 2 (High preset).
	RenderingServer.directional_shadow_atlas_set_size(2048, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(2)


func _load_height_field() -> void:
	_height_q = FileAccess.get_file_as_bytes(TERRAIN_DIR + "terrain_patch_128m.height16.bin")
	if _height_q.size() != GRID_N * GRID_N * 2:
		push_error("heightfield size mismatch: %d" % _height_q.size())


func _height_at(x: float, z: float) -> float:
	var fx: float = clampf((x - PATCH_MIN.x) / GRID_CELL, 0.0, float(GRID_N - 1) - 0.001)
	var fz: float = clampf((z - PATCH_MIN.y) / GRID_CELL, 0.0, float(GRID_N - 1) - 0.001)
	var ix: int = int(floor(fx))
	var iz: int = int(floor(fz))
	var tx: float = fx - float(ix)
	var tz: float = fz - float(iz)
	var q00 := _height_q.decode_u16((iz * GRID_N + ix) * 2)
	var q10 := _height_q.decode_u16((iz * GRID_N + ix + 1) * 2)
	var q01 := _height_q.decode_u16(((iz + 1) * GRID_N + ix) * 2)
	var q11 := _height_q.decode_u16(((iz + 1) * GRID_N + ix + 1) * 2)
	var h00 := -4.0 + float(q00) / 65535.0 * 10.0
	var h10 := -4.0 + float(q10) / 65535.0 * 10.0
	var h01 := -4.0 + float(q01) / 65535.0 * 10.0
	var h11 := -4.0 + float(q11) / 65535.0 * 10.0
	return lerp(lerp(h00, h10, tx), lerp(h01, h11, tx), tz)


func _build_stations() -> void:
	var floor_bay := _height_at(-4.0, 1.45)
	var over_y := _height_at(9.8, -7.0) + 5.7
	var approach_y := _height_at(-10.9, -19.6) + 1.90
	var nml_y := _height_at(12.2, 7.6) + 2.25
	_stations = {
		"over_top": {
			"pos": Vector3(9.8, over_y, -7.0),
			"target": Vector3(-1.3, 0.30, 1.5),
			"fov": 55.0,
		},
		"trench_level": {
			"pos": Vector3(-4.15, floor_bay + 1.62, 1.42),
			"target": Vector3(2.4, floor_bay + 1.10, 1.30),
			"fov": 68.0,
		},
		"approach": {
			"pos": Vector3(-10.9, approach_y, -19.6),
			"target": Vector3(-7.0, 1.55, -2.6),
			"fov": 58.0,
		},
		"no_mans_land": {
			"pos": Vector3(12.2, nml_y, 7.6),
			"target": Vector3(1.6, 1.05, 18.8),
			"fov": 60.0,
		},
	}


func _build_environment() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var hdr_texture: Texture2D = null
	if not _ablate.has("sky_import_missing"):
		hdr_texture = load(TERRAIN_DIR + "sky_overcast_soil_2k.hdr") as Texture2D
	if hdr_texture != null:
		var sky_mat := PanoramaSkyMaterial.new()
		sky_mat.panorama = hdr_texture
		sky_mat.energy_multiplier = 0.74
		sky.sky_material = sky_mat
	else:
		var fallback_mat := ShaderMaterial.new()
		fallback_mat.shader = load(SHADER_SKY_FALLBACK) as Shader
		sky.sky_material = fallback_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_AUTOMATIC
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_sky_contribution = 1.0
	_env.ambient_light_energy = 0.44
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_exposure = 0.88
	_env.tonemap_white = 6.0
	_env.ssao_enabled = false
	_env.ssr_enabled = false
	_env.ssil_enabled = false
	_env.sdfgi_enabled = false
	_env.glow_enabled = not _ablate.has("glow")
	_env.glow_intensity = 0.20
	_env.glow_strength = 0.85
	_env.glow_bloom = 0.03
	_env.glow_hdr_threshold = 1.30
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	_env.fog_enabled = not _ablate.has("fog")
	_env.fog_light_color = Color(0.50, 0.54, 0.56)
	_env.fog_light_energy = 0.90
	_env.fog_sun_scatter = 0.10
	_env.fog_density = 0.0034
	_env.fog_sky_affect = 0.50
	_env.fog_aerial_perspective = 0.35
	_env.fog_height = 1.4
	_env.fog_height_density = 0.075
	_env.volumetric_fog_enabled = not _ablate.has("volfog")
	_env.volumetric_fog_density = 0.0052
	_env.volumetric_fog_albedo = Color(0.68, 0.72, 0.74)
	_env.volumetric_fog_emission = Color(0.01, 0.013, 0.016)
	_env.volumetric_fog_anisotropy = 0.35
	_env.volumetric_fog_length = 72.0
	_env.volumetric_fog_detail_spread = 1.6
	_env.volumetric_fog_ambient_inject = 0.35
	_env.volumetric_fog_sky_affect = 0.35
	_env.volumetric_fog_temporal_reprojection_enabled = true
	_env.volumetric_fog_temporal_reprojection_amount = 0.85
	_env.adjustment_enabled = true
	_env.adjustment_brightness = 1.0
	_env.adjustment_contrast = 1.15
	_env.adjustment_saturation = 0.90

	_world_env = WorldEnvironment.new()
	_world_env.name = "WorldEnvironment"
	_world_env.environment = _env
	add_child(_world_env)


func _build_lights() -> void:
	_sun = DirectionalLight3D.new()
	_sun.name = "Sun"
	_sun.rotation_degrees = Vector3(-20.0, -128.0, 0.0)
	_sun.light_color = Color(1.0, 0.85, 0.72)
	_sun.light_energy = 1.58
	_sun.light_angular_distance = 5.5
	_sun.shadow_enabled = not _ablate.has("shadows")
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_split_1 = 0.26
	_sun.directional_shadow_max_distance = 90.0
	_sun.directional_shadow_blend_splits = true
	_sun.shadow_bias = 0.05
	_sun.shadow_normal_bias = 1.6
	_sun.shadow_blur = 1.2
	_sun.shadow_opacity = 0.82
	add_child(_sun)

	_fill = DirectionalLight3D.new()
	_fill.name = "SkyFill"
	_fill.rotation_degrees = Vector3(-58.0, 52.0, 0.0)
	_fill.light_color = Color(0.72, 0.80, 0.92)
	_fill.light_energy = 0.14
	_fill.shadow_enabled = false
	add_child(_fill)


func _read_bytes(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(path)


func _load_mesh_bin(path: String, with_colors: bool) -> ArrayMesh:
	var data := _read_bytes(path)
	if data.size() < 12:
		push_error("mesh bytes missing: %s" % path)
		return null
	var vcount := data.decode_u32(4)
	var icount := data.decode_u32(8)
	var offset := 12
	var pos_f := data.slice(offset, offset + vcount * 12).to_float32_array()
	offset += vcount * 12
	var nor_f := data.slice(offset, offset + vcount * 12).to_float32_array()
	offset += vcount * 12
	var colors := PackedColorArray()
	if with_colors:
		var col_f := data.slice(offset, offset + vcount * 16).to_float32_array()
		offset += vcount * 16
		colors.resize(vcount)
		for i in range(vcount):
			colors[i] = Color(col_f[i * 4], col_f[i * 4 + 1], col_f[i * 4 + 2], col_f[i * 4 + 3])
	var idx := data.slice(offset, offset + icount * 4).to_int32_array()
	var verts := PackedVector3Array()
	verts.resize(vcount)
	var normals := PackedVector3Array()
	normals.resize(vcount)
	for i in range(vcount):
		verts[i] = Vector3(pos_f[i * 3], pos_f[i * 3 + 1], pos_f[i * 3 + 2])
		normals[i] = Vector3(nor_f[i * 3], nor_f[i * 3 + 1], nor_f[i * 3 + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	if with_colors:
		arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _load_raw_texture(path: String, res: int, mipmaps: bool) -> ImageTexture:
	var data := _read_bytes(path)
	if data.size() != res * res * 4:
		push_error("raw texture size mismatch %s: %d" % [path, data.size()])
	var img := Image.create_from_data(res, res, false, Image.FORMAT_RGBA8, data)
	if mipmaps:
		img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _load_png_texture(path: String, compress_bptc: bool) -> ImageTexture:
	var img := Image.new()
	var err := img.load(ProjectSettings.globalize_path(path))
	if err != OK:
		push_error("failed to load %s (%d)" % [path, err])
		return ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))
	img.convert(Image.FORMAT_RGBA8)
	img.generate_mipmaps()
	if compress_bptc:
		var cerr := img.compress(Image.COMPRESS_BPTC, Image.COMPRESS_SOURCE_GENERIC)
		if cerr != OK:
			push_error("BPTC compress failed for %s (%d)" % [path, cerr])
	return ImageTexture.create_from_image(img)


func _build_terrain() -> void:
	_terrain_mat = ShaderMaterial.new()
	_terrain_mat.shader = load(SHADER_TERRAIN) as Shader
	_terrain_mat.set_shader_parameter("splat_hero", _load_raw_texture(TERRAIN_DIR + "terrain_patch_128m.splat_hero.bin", 512, true))
	_terrain_mat.set_shader_parameter("splat_extra", _load_raw_texture(TERRAIN_DIR + "terrain_patch_128m.splat_extra.bin", 512, true))
	_terrain_mat.set_shader_parameter("noise_lut", _load_raw_texture(TERRAIN_DIR + "terrain_patch_128m.noise.bin", 512, true))
	_terrain_mat.set_shader_parameter("hero_albedo", _load_png_texture(TERRAIN_DIR + "hero_albedo_rough.png", true))
	_terrain_mat.set_shader_parameter("hero_normal", _load_png_texture(TERRAIN_DIR + "hero_normal_height_ao.png", true))
	_terrain_mat.set_shader_parameter("sec_albedo", _load_png_texture(TERRAIN_DIR + "sec_albedo_rough.png", true))
	_terrain_mat.set_shader_parameter("patch_origin", PATCH_MIN)
	_terrain_mat.set_shader_parameter("patch_size", PATCH_SIZE)

	var surf_mat: Material = _terrain_mat
	if _ablate.has("stdmat"):
		var std := StandardMaterial3D.new()
		std.albedo_color = Color(0.5, 0.42, 0.34)
		std.roughness = 0.9
		if _ablate.has("stdenv"):
			std.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		surf_mat = std
	var terrain_mesh := _load_mesh_bin(TERRAIN_DIR + "terrain_patch_128m.mesh.bin", true)
	terrain_mesh.surface_set_material(0, surf_mat)
	_terrain_mi = MeshInstance3D.new()
	_terrain_mi.name = "TerrainField"
	_terrain_mi.mesh = terrain_mesh
	_terrain_mi.visible = not _ablate.has("terrain")
	# Shadows come from the 1 m reduced-LOD proxy below plus the strip; the 0.5 m render
	# mesh only receives shadows (standards: shadow triangles <= 250k).
	_terrain_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_terrain_mi)

	var shadow_mesh := _load_mesh_bin(TERRAIN_DIR + "terrain_patch_128m.shadow.bin", true)
	shadow_mesh.surface_set_material(0, surf_mat)
	_shadow_mi = MeshInstance3D.new()
	_shadow_mi.name = "TerrainShadowProxy"
	_shadow_mi.mesh = shadow_mesh
	_shadow_mi.visible = not _ablate.has("terrain")
	_shadow_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	add_child(_shadow_mi)

	var strip_mesh := _load_mesh_bin(TERRAIN_DIR + "terrain_patch_128m.strip.bin", true)
	strip_mesh.surface_set_material(0, surf_mat)
	_strip_mi = MeshInstance3D.new()
	_strip_mi.name = "TrenchCorridorStrip"
	_strip_mi.mesh = strip_mesh
	_strip_mi.visible = not _ablate.has("strip")
	_strip_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(_strip_mi)

	var apron_mesh := _load_mesh_bin(TERRAIN_DIR + "terrain_patch_128m.apron.bin", true)
	apron_mesh.surface_set_material(0, surf_mat)
	_apron_mi = MeshInstance3D.new()
	_apron_mi.name = "DistantApron"
	_apron_mi.mesh = apron_mesh
	_apron_mi.visible = not _ablate.has("terrain")
	_apron_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_apron_mi)


func _build_water() -> void:
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = load(SHADER_WATER) as Shader
	_water_mat.set_shader_parameter("noise_lut", _terrain_mat.get_shader_parameter("noise_lut"))
	_water_mat.set_shader_parameter("deep_color", Color(0.045, 0.050, 0.038))
	_water_mat.set_shader_parameter("shallow_color", Color(0.12, 0.105, 0.075))
	_water_mat.set_shader_parameter("sheen_tint", Color(0.17, 0.19, 0.21))
	_water_mat.set_shader_parameter("water_opacity", 0.86)
	_water_mat.set_shader_parameter("shore_fade_m", 0.06)
	_water_mat.set_shader_parameter("depth_tint_m", 0.45)
	_water_mat.set_shader_parameter("ripple_strength", 0.035)
	_water_mat.set_shader_parameter("fresnel_boost", 0.14)
	_water_mat.render_priority = 1
	var water_mesh := _load_mesh_bin(TERRAIN_DIR + "terrain_patch_128m.water.bin", false)
	water_mesh.surface_set_material(0, _water_mat)
	_water_mi = MeshInstance3D.new()
	_water_mi.name = "WaterPuddles"
	_water_mi.mesh = water_mesh
	_water_mi.visible = not _ablate.has("water")
	_water_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_water_mi)


func _build_camera() -> void:
	_camera = Camera3D.new()
	_camera.name = "LabCamera"
	_camera.near = 0.08
	_camera.far = 420.0
	_camera.current = true
	add_child(_camera)


func _apply_station(station: String) -> void:
	if not _stations.has(station):
		push_error("unknown station %s" % station)
		station = "over_top"
	var def: Dictionary = _stations[station]
	_station_name = station
	_camera.fov = float(def["fov"])
	_camera.position = def["pos"]
	_camera.look_at(def["target"], Vector3.UP)
	if _args.has("cam"):
		var parts: PackedStringArray = String(_args.get("cam")).split(",")
		if parts.size() >= 6:
			var cp := Vector3(float(parts[0]), float(parts[1]), float(parts[2]))
			var ct := Vector3(float(parts[3]), float(parts[4]), float(parts[5]))
			_camera.position = cp
			_camera.look_at(ct, Vector3.UP)
			if _args.has("fov"):
				_camera.fov = float(_args.get("fov"))


func _print_banner(width: int, height: int) -> void:
	print("LOOKDEV_TERRAIN station=%s mode=%s size=%dx%d renderer=%s gpu=%s" % [
		_station_name,
		_mode if _mode != "" else "interactive",
		width,
		height,
		RenderingServer.get_current_rendering_method(),
		RenderingServer.get_video_adapter_name(),
	])


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.keycode
		if key == KEY_ESCAPE:
			get_tree().quit(0)
		elif key >= KEY_1 and key <= KEY_4:
			var names := ["over_top", "trench_level", "approach", "no_mans_land"]
			_apply_station(names[key - KEY_1])
			print("LOOKDEV_TERRAIN station=%s" % _station_name)


func _wait_frames(count: int) -> void:
	for i in range(count):
		await get_tree().process_frame


func _run_shot() -> void:
	var out_path := String(_args.get("shot"))
	await _wait_frames(6)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(out_path)
	print("LOOKDEV_SHOT station=%s path=%s size=%dx%d err=%d" % [_station_name, out_path, img.get_width(), img.get_height(), err])
	get_tree().quit(0 if err == OK else 1)


func _run_bench() -> void:
	var out_path := String(_args.get("bench"))
	var warmup := int(_args.get("warmup", "24"))
	var frames := int(_args.get("frames", "150"))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	# Warm-up: shader/pipeline compilation and texture upload
	for i in range(warmup):
		await RenderingServer.frame_post_draw
	var deltas: Array[float] = []
	var draws: Array[float] = []
	var prims: Array[float] = []
	var objs: Array[float] = []
	var last_usec := Time.get_ticks_usec()
	for i in range(frames):
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		deltas.append(float(now - last_usec) / 1000.0)
		last_usec = now
		draws.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
		prims.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)))
		objs.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)))
	var sorted := deltas.duplicate()
	sorted.sort()
	var sum := 0.0
	for v in deltas:
		sum += v
	var avg := sum / float(deltas.size())
	var p50: float = sorted[int(float(sorted.size() - 1) * 0.50)]
	var p95: float = sorted[int(float(sorted.size() - 1) * 0.95)]
	var p99: float = sorted[int(float(sorted.size() - 1) * 0.99)]
	var vmax: float = sorted[sorted.size() - 1]
	var result := {
		"station": _station_name,
		"size": "%dx%d" % [int(_args.get("width", "1920")), int(_args.get("height", "1080"))],
		"frames": frames,
		"warmup_frames": warmup,
		"gpu": RenderingServer.get_video_adapter_name(),
		"renderer": RenderingServer.get_current_rendering_method(),
		"avg_ms": snapped(avg, 0.001),
		"median_ms": snapped(p50, 0.001),
		"p95_ms": snapped(p95, 0.001),
		"p99_ms": snapped(p99, 0.001),
		"max_ms": snapped(vmax, 0.001),
		"avg_fps": snapped(1000.0 / max(avg, 0.001), 0.01),
		"draw_calls_avg": snapped(_mean(draws), 0.1),
		"draw_calls_max": int(_max(draws)),
		"primitives_avg": int(round(_mean(prims))),
		"primitives_max": int(_max(prims)),
		"objects_avg": snapped(_mean(objs), 0.1),
		"video_mem_mb": snapped(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / 1048576.0, 0.1),
		"texture_mem_mb": snapped(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) / 1048576.0, 0.1),
		"buffer_mem_mb": snapped(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED)) / 1048576.0, 0.1),
		"ablate": _ablate.keys(),
	}
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(result, "  ") + "\n")
		f.close()
	print("LOOKDEV_BENCH %s" % JSON.stringify(result))
	get_tree().quit(0)


func _mean(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var s := 0.0
	for v in values:
		s += v
	return s / float(values.size())


func _max(values: Array[float]) -> float:
	var m := 0.0
	for v in values:
		if v > m:
			m = v
	return m
