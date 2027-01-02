extends Node3D

## Gate 1 integrated look-dev bay: compiled terrain + trench kit + posed
## British/German soldiers + SMLE/Gewehr 98/Mills in one Forward+ scene.
##
## Modes after "--":
##   --station=<name> | --stations=a,b,c | --list
##   --shot=<png>                 capture one station and quit
##   --shots=<dir>                capture all (or --stations) at --width/--height
##   --bench=<json>               warmed N-frame probe for one station and quit
##   --width=1920 --height=1080 --frames=150 --warmup=24
##   --overlay=1                  start with the F3 debug performance overlay visible
##   --chars=0 --kit=0 --fp=0 --verbose   debug toggles
## With no args: interactive window, keys 1-8 switch stations, F3 toggles the
## debug performance overlay, Esc quits.

const TERRAIN_DIR := "res://game/assets/eras/ww1/terrain/"
const KIT_DIR := "res://game/assets/eras/ww1/trench_kit/"
const CHAR_DIR := "res://game/assets/eras/ww1/characters/"
const WEAPON_DIR := "res://game/assets/eras/ww1/weapons/"
const GRIP_POSES_PATH := "res://game/assets/eras/ww1/characters/grip_poses.json"
const SHADER_TERRAIN := "res://game/shaders/ww1/terrain_ww1.gdshader"
const SHADER_WATER := "res://game/shaders/ww1/water_puddle.gdshader"
const SHADER_SKY_FALLBACK := "res://game/shaders/overcast_sky.gdshader"
const PoserScript := preload("res://lookdev/integrated_bay/soldier_poser.gd")
const PerfOverlayScript := preload("res://game/src/ui/perf_overlay.gd")
const BENCH_MONITOR_SETTLE_MS := 1200
const PATCH_MIN := Vector2(-64.0, -64.0)
const PATCH_SIZE := 128.0
const GRID_N := 257
const GRID_CELL := 0.5

var _args: Dictionary = {}
var _mode: String = ""
var _station_name: String = "overview_bay"
var _verbose: bool = false
var _skip_chars: bool = false
var _skip_kit: bool = false
var _skip_fp: bool = false

var _env: Environment
var _world_env: WorldEnvironment
var _sun: DirectionalLight3D
var _fill: DirectionalLight3D
var _camera: Camera3D
var _fp_camera: Camera3D
var _fp_rig: Node3D
var _fp_inner: Node3D
var _fp_rig_base_pos: Vector3 = Vector3.ZERO
var _terrain_mi: MeshInstance3D
var _strip_mi: MeshInstance3D
var _apron_mi: MeshInstance3D
var _shadow_mi: MeshInstance3D
var _water_mi: MeshInstance3D
var _terrain_mat: ShaderMaterial
var _water_mat: ShaderMaterial
var _height_q: PackedByteArray
var _stations: Dictionary = {}
var _station_order: Array[String] = [
	"inside_trench_bay", "over_the_top", "nml_combat", "duo_closeup",
	"weapons_gear", "first_person_trench", "bay1_dugout", "overview_bay",
]

var _kit_root: Node3D
var _actors_root: Node3D
var _props_root: Node3D
var _kit_manifest: Dictionary = {}
var _kit_modules: Dictionary = {}
var _kit_mats: Dictionary = {}
var _kit_scene_cache: Dictionary = {}
var _tex_cache: Dictionary = {}
var _character_cache: Dictionary = {}
var _character_arms_cache: Dictionary = {}
var _weapon_cache: Dictionary = {}
var _grip_poses: Dictionary = {}
var _soldier_count: int = 0
var _roles: Dictionary = {}
var _diag_jobs: Array = []
var _perf_overlay: CanvasLayer

var _strip_pos: PackedVector3Array = PackedVector3Array()
var _strip_idx: PackedInt32Array = PackedInt32Array()
var _strip_buckets: Dictionary = {}

var _platform_top_y: float = 0.0
var _platform_x: float = -1.8
var _platform_z: float = 2.32
var _crate_stack_x: float = -3.55
var _crate_stack_z: float = 2.28
var _ammo_top_y: float = 0.0
var _grenade_top_y: float = 0.0
var _crate_base_y: float = 0.0
var _step_deck_top_y: float = 0.0


func _ready() -> void:
	_args = _parse_args()
	_mode = String(_args.get("mode", ""))
	_station_name = String(_args.get("station", "overview_bay"))
	_verbose = _args.has("verbose")
	_skip_chars = String(_args.get("chars", "1")) == "0"
	_skip_kit = String(_args.get("kit", "1")) == "0"
	_skip_fp = String(_args.get("fp", "1")) == "0"
	var width: int = int(_args.get("width", "1920"))
	var height: int = int(_args.get("height", "1080"))
	if _args.has("list"):
		print("STATIONS " + ",".join(_station_order))
		get_tree().quit(0)
		return
	_configure_window(width, height)
	_configure_render_server()
	_load_height_field()
	_load_strip_lookup()
	_load_kit_manifest()
	_build_environment()
	_build_lights()
	_build_terrain()
	_build_water()
	_build_world()
	_build_cameras()
	_build_stations()
	_apply_station(_station_name)
	_build_perf_overlay()
	_print_banner(width, height)
	if _mode == "shot":
		await _run_shot()
	elif _mode == "shots":
		await _run_shots()
	elif _mode == "bench":
		await _run_bench()
	elif _mode == "diagnostics":
		await _run_diagnostics(String(_args.get("diagnostics")))


func _vec_arg(key: String, def: Vector3) -> Vector3:
	if not _args.has(key):
		return def
	var parts: PackedStringArray = String(_args.get(key)).split(",")
	if parts.size() < 3:
		return def
	return Vector3(float(parts[0]), float(parts[1]), float(parts[2]))


func _parse_args() -> Dictionary:
	var out: Dictionary = {}
	for raw in OS.get_cmdline_user_args():
		var s: String = String(raw)
		if not s.begins_with("--"):
			continue
		var stripped: String = s.substr(2)
		var idx: int = stripped.find("=")
		if idx >= 0:
			out[stripped.substr(0, idx)] = stripped.substr(idx + 1)
		else:
			out[stripped] = "1"
	if out.has("shot"):
		out["mode"] = "shot"
	elif out.has("shots"):
		out["mode"] = "shots"
	elif out.has("bench"):
		out["mode"] = "bench"
	elif out.has("diagnostics"):
		out["mode"] = "diagnostics"
	return out


func _configure_window(width: int, height: int) -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var window: Window = get_window()
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	window.content_scale_factor = 1.0
	window.size = Vector2i(width, height)
	DisplayServer.window_set_size(Vector2i(width, height))
	var screen: Vector2i = DisplayServer.screen_get_size()
	if screen.x > width + 60 and screen.y > height + 80:
		DisplayServer.window_set_position(Vector2i(20, 40))
	if _mode == "bench":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0


func _configure_render_server() -> void:
	RenderingServer.directional_shadow_atlas_set_size(2048, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(2)
	get_viewport().msaa_3d = Viewport.MSAA_2X
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	get_viewport().use_taa = false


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
	var q00: int = _height_q.decode_u16((iz * GRID_N + ix) * 2)
	var q10: int = _height_q.decode_u16((iz * GRID_N + ix + 1) * 2)
	var q01: int = _height_q.decode_u16(((iz + 1) * GRID_N + ix) * 2)
	var q11: int = _height_q.decode_u16(((iz + 1) * GRID_N + ix + 1) * 2)
	var h00: float = -4.0 + float(q00) / 65535.0 * 10.0
	var h10: float = -4.0 + float(q10) / 65535.0 * 10.0
	var h01: float = -4.0 + float(q01) / 65535.0 * 10.0
	var h11: float = -4.0 + float(q11) / 65535.0 * 10.0
	return lerp(lerp(h00, h10, tx), lerp(h01, h11, tx), tz)


func _load_strip_lookup() -> void:
	var data: PackedByteArray = FileAccess.get_file_as_bytes(TERRAIN_DIR + "terrain_patch_128m.strip.bin")
	var vcount: int = data.decode_u32(4)
	var icount: int = data.decode_u32(8)
	var offset: int = 12
	var pos_f: PackedFloat32Array = data.slice(offset, offset + vcount * 12).to_float32_array()
	offset += vcount * 12 + vcount * 12 + vcount * 16
	_strip_idx = data.slice(offset, offset + icount * 4).to_int32_array()
	_strip_pos.resize(vcount)
	for i in range(vcount):
		_strip_pos[i] = Vector3(pos_f[i * 3], pos_f[i * 3 + 1], pos_f[i * 3 + 2])
	_strip_buckets.clear()
	var tri_count: int = icount / 3
	for t in range(tri_count):
		var a: Vector3 = _strip_pos[_strip_idx[t * 3]]
		var b: Vector3 = _strip_pos[_strip_idx[t * 3 + 1]]
		var c: Vector3 = _strip_pos[_strip_idx[t * 3 + 2]]
		var minx: int = int(floor(minf(a.x, minf(b.x, c.x)) - 0.001))
		var maxx: int = int(floor(maxf(a.x, maxf(b.x, c.x)) + 0.001))
		var minz: int = int(floor(minf(a.z, minf(b.z, c.z)) - 0.001))
		var maxz: int = int(floor(maxf(a.z, maxf(b.z, c.z)) + 0.001))
		for cx in range(minx, maxx + 1):
			for cz in range(minz, maxz + 1):
				var key: Vector2i = Vector2i(cx, cz)
				if not _strip_buckets.has(key):
					_strip_buckets[key] = []
				var bucket: Array = _strip_buckets[key]
				bucket.append(t)


func _strip_height(x: float, z: float) -> float:
	var key: Vector2i = Vector2i(int(floor(x)), int(floor(z)))
	if not _strip_buckets.has(key):
		return NAN
	var bucket: Array = _strip_buckets[key]
	var best: float = -1e9
	var found: bool = false
	for item in bucket:
		var t: int = int(item)
		var a: Vector3 = _strip_pos[_strip_idx[t * 3]]
		var b: Vector3 = _strip_pos[_strip_idx[t * 3 + 1]]
		var c: Vector3 = _strip_pos[_strip_idx[t * 3 + 2]]
		var det: float = (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
		if absf(det) < 1e-9:
			continue
		var u: float = ((b.z - c.z) * (x - c.x) + (c.x - b.x) * (z - c.z)) / det
		var v: float = ((c.z - a.z) * (x - c.x) + (a.x - c.x) * (z - c.z)) / det
		var w: float = 1.0 - u - v
		if u < -1e-4 or v < -1e-4 or w < -1e-4:
			continue
		var y: float = u * a.y + v * b.y + w * c.y
		if not found or y > best:
			best = y
			found = true
	return best if found else NAN


func _ground_h(x: float, z: float) -> float:
	var s: float = _strip_height(x, z)
	if not is_nan(s):
		return s
	return _height_at(x, z)


func _ground_basis_fit(x: float, z: float, yaw_deg: float, half_x: float, half_z: float) -> Transform3D:
	var b: Basis = Basis(Vector3.UP, deg_to_rad(yaw_deg))
	var dx: Vector3 = b.x
	var dz: Vector3 = b.z
	var hc: float = _ground_h(x, z)
	var hx1: float = _ground_h(x + dx.x * half_x, z + dx.z * half_x)
	var hx0: float = _ground_h(x - dx.x * half_x, z - dx.z * half_x)
	var hz1: float = _ground_h(x + dz.x * half_z, z + dz.z * half_z)
	var hz0: float = _ground_h(x - dz.x * half_z, z - dz.z * half_z)
	var sx: float = (hx1 - hx0) / (2.0 * maxf(half_x, 0.01))
	var sz: float = (hz1 - hz0) / (2.0 * maxf(half_z, 0.01))
	var xw: Vector3 = (dx + Vector3.UP * sx).normalized()
	var zw: Vector3 = (dz + Vector3.UP * sz).normalized()
	zw = (zw - xw * zw.dot(xw)).normalized()
	var yw: Vector3 = zw.cross(xw).normalized()
	return Transform3D(Basis(xw, yw, zw), Vector3(x, hc, z))


func _load_kit_manifest() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(KIT_DIR + "manifest.json"))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("cannot parse trench kit manifest")
		return
	_kit_manifest = parsed
	for mod in parsed["modules"]:
		var md: Dictionary = mod
		_kit_modules[String(md["id"])] = md
	var mats: Dictionary = parsed["materials"]
	for mname in mats.keys():
		var md2: Dictionary = mats[mname]
		var outs: Dictionary = md2["outputs"]
		var mat: ORMMaterial3D = ORMMaterial3D.new()
		mat.resource_name = String(mname)
		mat.albedo_texture = _load_ext_tex(KIT_DIR + String(outs["albedo"]["file"]), true)
		mat.normal_enabled = true
		mat.normal_texture = _load_ext_tex(KIT_DIR + String(outs["normal"]["file"]), true)
		mat.orm_texture = _load_ext_tex(KIT_DIR + String(outs["orm"]["file"]), true)
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 1.0
		mat.metallic = 1.0
		mat.ao_enabled = true
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		if bool(md2.get("double_sided", false)):
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_kit_mats[String(mname)] = mat
	# Cool/darken the wire steel slightly so it reads as iron under the warm sun.
	if _kit_mats.has("steel"):
		(_kit_mats["steel"] as ORMMaterial3D).albedo_color = Color(0.60, 0.63, 0.66)


func _load_ext_tex(res_path: String, compress: bool) -> ImageTexture:
	if _tex_cache.has(res_path):
		return _tex_cache[res_path]
	var img: Image = Image.new()
	var err: int = img.load(ProjectSettings.globalize_path(res_path))
	if err != OK:
		push_error("failed to load texture %s (%d)" % [res_path, err])
		return ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))
	img.convert(Image.FORMAT_RGBA8)
	img.generate_mipmaps()
	if compress:
		var cerr: int = img.compress(Image.COMPRESS_BPTC, Image.COMPRESS_SOURCE_GENERIC)
		if cerr != OK:
			push_error("BPTC compress failed for %s (%d)" % [res_path, cerr])
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_tex_cache[res_path] = tex
	return tex


func _load_glb_res(res_path: String) -> Node3D:
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	var doc: GLTFDocument = GLTFDocument.new()
	var st: GLTFState = GLTFState.new()
	var err: int = doc.append_from_file(abs_path, st)
	if err != OK:
		push_error("GLB load failed %s err=%d" % [res_path, err])
		return null
	var scene: Node = doc.generate_scene(st)
	return scene as Node3D


func _build_environment() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	var sky: Sky = Sky.new()
	var hdr_texture: Texture2D = null
	if ResourceLoader.exists(TERRAIN_DIR + "sky_overcast_soil_2k.hdr"):
		hdr_texture = load(TERRAIN_DIR + "sky_overcast_soil_2k.hdr") as Texture2D
	if hdr_texture != null:
		var sky_mat: PanoramaSkyMaterial = PanoramaSkyMaterial.new()
		sky_mat.panorama = hdr_texture
		sky_mat.energy_multiplier = 0.74
		sky.sky_material = sky_mat
	else:
		print("INTEGRATED_SKY fallback procedural (run godot --import for HDRI)")
		var fallback_mat: ShaderMaterial = ShaderMaterial.new()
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
	_env.glow_enabled = true
	_env.glow_intensity = 0.20
	_env.glow_strength = 0.85
	_env.glow_bloom = 0.03
	_env.glow_hdr_threshold = 1.30
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	_env.fog_enabled = true
	_env.fog_light_color = Color(0.50, 0.54, 0.56)
	_env.fog_light_energy = 0.90
	_env.fog_sun_scatter = 0.10
	_env.fog_density = 0.0034
	_env.fog_sky_affect = 0.50
	_env.fog_aerial_perspective = 0.35
	_env.fog_height = 1.4
	_env.fog_height_density = 0.075
	_env.volumetric_fog_enabled = true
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
	_sun.shadow_enabled = true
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


func _load_mesh_bin(path: String, with_colors: bool) -> ArrayMesh:
	var data: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if data.size() < 12:
		push_error("mesh bytes missing: %s" % path)
		return null
	var vcount: int = data.decode_u32(4)
	var icount: int = data.decode_u32(8)
	var offset: int = 12
	var pos_f: PackedFloat32Array = data.slice(offset, offset + vcount * 12).to_float32_array()
	offset += vcount * 12
	var nor_f: PackedFloat32Array = data.slice(offset, offset + vcount * 12).to_float32_array()
	offset += vcount * 12
	var colors: PackedColorArray = PackedColorArray()
	if with_colors:
		var col_f: PackedFloat32Array = data.slice(offset, offset + vcount * 16).to_float32_array()
		offset += vcount * 16
		colors.resize(vcount)
		for i in range(vcount):
			colors[i] = Color(col_f[i * 4], col_f[i * 4 + 1], col_f[i * 4 + 2], col_f[i * 4 + 3])
	var idx: PackedInt32Array = data.slice(offset, offset + icount * 4).to_int32_array()
	var verts: PackedVector3Array = PackedVector3Array()
	verts.resize(vcount)
	var normals: PackedVector3Array = PackedVector3Array()
	normals.resize(vcount)
	for i in range(vcount):
		verts[i] = Vector3(pos_f[i * 3], pos_f[i * 3 + 1], pos_f[i * 3 + 2])
		normals[i] = Vector3(nor_f[i * 3], nor_f[i * 3 + 1], nor_f[i * 3 + 2])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	if with_colors:
		arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _load_raw_texture(path: String, res: int, mipmaps: bool) -> ImageTexture:
	var data: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if data.size() != res * res * 4:
		push_error("raw texture size mismatch %s: %d" % [path, data.size()])
	var img: Image = Image.create_from_data(res, res, false, Image.FORMAT_RGBA8, data)
	if mipmaps:
		img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _load_png_texture(path: String, compress_bptc: bool) -> ImageTexture:
	var img: Image = Image.new()
	var err: int = img.load(ProjectSettings.globalize_path(path))
	if err != OK:
		push_error("failed to load %s (%d)" % [path, err])
		return ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))
	img.convert(Image.FORMAT_RGBA8)
	img.generate_mipmaps()
	if compress_bptc:
		var cerr: int = img.compress(Image.COMPRESS_BPTC, Image.COMPRESS_SOURCE_GENERIC)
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

	var terrain_mesh: ArrayMesh = _load_mesh_bin(TERRAIN_DIR + "terrain_patch_128m.mesh.bin", true)
	terrain_mesh.surface_set_material(0, surf_mat)
	_terrain_mi = MeshInstance3D.new()
	_terrain_mi.name = "TerrainField"
	_terrain_mi.mesh = terrain_mesh
	_terrain_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_terrain_mi)

	var shadow_mesh: ArrayMesh = _load_mesh_bin(TERRAIN_DIR + "terrain_patch_128m.shadow.bin", true)
	shadow_mesh.surface_set_material(0, surf_mat)
	_shadow_mi = MeshInstance3D.new()
	_shadow_mi.name = "TerrainShadowProxy"
	_shadow_mi.mesh = shadow_mesh
	_shadow_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	add_child(_shadow_mi)

	var strip_mesh: ArrayMesh = _load_mesh_bin(TERRAIN_DIR + "terrain_patch_128m.strip.bin", true)
	strip_mesh.surface_set_material(0, surf_mat)
	_strip_mi = MeshInstance3D.new()
	_strip_mi.name = "TrenchCorridorStrip"
	_strip_mi.mesh = strip_mesh
	_strip_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(_strip_mi)

	var apron_mesh: ArrayMesh = _load_mesh_bin(TERRAIN_DIR + "terrain_patch_128m.apron.bin", true)
	apron_mesh.surface_set_material(0, surf_mat)
	_apron_mi = MeshInstance3D.new()
	_apron_mi.name = "DistantApron"
	_apron_mi.mesh = apron_mesh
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
	var water_mesh: ArrayMesh = _load_mesh_bin(TERRAIN_DIR + "terrain_patch_128m.water.bin", false)
	water_mesh.surface_set_material(0, _water_mat)
	_water_mi = MeshInstance3D.new()
	_water_mi.name = "WaterPuddles"
	_water_mi.mesh = water_mesh
	_water_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_water_mi)


func _kit_base(id: String) -> Node3D:
	if _kit_scene_cache.has(id):
		return _kit_scene_cache[id] as Node3D
	if not _kit_modules.has(id):
		push_error("unknown kit module %s" % id)
		return null
	var mod: Dictionary = _kit_modules[id]
	var scene: Node3D = _load_glb_res(KIT_DIR + String(mod["glb"]))
	if scene == null:
		return null
	var stack: Array = [scene]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		for c in nd.get_children():
			stack.append(c)
		if nd is MeshInstance3D:
			var mi: MeshInstance3D = nd
			if mi.mesh != null:
				for s in range(mi.mesh.get_surface_count()):
					var src: Material = mi.mesh.surface_get_material(s)
					var mname: String = src.resource_name if src != null else ""
					if not _kit_mats.has(mname):
						var mlist: Array = mod.get("materials", [])
						if s < mlist.size():
							mname = String(mlist[s])
					if _kit_mats.has(mname):
						mi.set_surface_override_material(s, _kit_mats[mname] as Material)
					else:
						push_error("kit material missing %s on %s" % [mname, id])
	_kit_scene_cache[id] = scene
	return scene


func _spawn_kit(id: String, xf: Transform3D) -> Node3D:
	var base: Node3D = _kit_base(id)
	if base == null:
		return null
	var inst: Node3D = base.duplicate() as Node3D
	inst.transform = xf
	_kit_root.add_child(inst)
	return inst


func _kit_at(id: String, pos: Vector3, yaw_deg: float = 0.0, tilt_x_deg: float = 0.0, roll_z_deg: float = 0.0, scale: float = 1.0) -> Node3D:
	var b: Basis = Basis(Vector3.RIGHT, deg_to_rad(tilt_x_deg)) * Basis(Vector3.BACK, deg_to_rad(roll_z_deg)) * Basis(Vector3.UP, deg_to_rad(yaw_deg))
	if scale != 1.0:
		b = b.scaled(Vector3(scale, scale, scale))
	return _spawn_kit(id, Transform3D(b, pos))


func _kit_flat(id: String, x: float, z: float, yaw_deg: float = 0.0, y_off: float = 0.0, tilt_x: float = 0.0) -> Node3D:
	return _kit_at(id, Vector3(x, _ground_h(x, z) + y_off, z), yaw_deg, tilt_x)


func _kit_fit(id: String, x: float, z: float, yaw_deg: float = 0.0, half_x: float = 1.0, half_z: float = 0.3, y_off: float = 0.0) -> Node3D:
	var xf: Transform3D = _ground_basis_fit(x, z, yaw_deg, half_x, half_z)
	xf.origin.y += y_off
	return _spawn_kit(id, xf)


func _min_h_at_ends(x: float, z: float, yaw_deg: float, half_len: float) -> float:
	var dir: Vector3 = Basis(Vector3.UP, deg_to_rad(yaw_deg)).x
	var h0: float = _ground_h(x - dir.x * half_len, z - dir.z * half_len)
	var h1: float = _ground_h(x + dir.x * half_len, z + dir.z * half_len)
	return minf(h0, h1)


func _crater_ring_y(x: float, z: float, radius: float) -> float:
	var vals: Array[float] = []
	for i in range(12):
		var a: float = float(i) * TAU / 12.0
		vals.append(_ground_h(x + cos(a) * radius, z + sin(a) * radius))
	vals.sort()
	return vals[5]


func _build_world() -> void:
	_kit_root = Node3D.new()
	_kit_root.name = "Kit"
	add_child(_kit_root)
	_actors_root = Node3D.new()
	_actors_root.name = "Actors"
	add_child(_actors_root)
	_props_root = Node3D.new()
	_props_root.name = "Props"
	add_child(_props_root)
	_load_grip_poses()
	if not _skip_kit:
		_build_kit_dressing()
	if not _skip_chars:
		_build_characters()
	if not _skip_fp:
		_build_fp_rig()
	_build_props()
	if not _skip_chars:
		_build_diag_jobs()


func _build_kit_dressing() -> void:
	# ---------------- Bay 2 hero bay (x -4.5..0.6, floor z ~0.9..2.0) ----------------
	_kit_fit("duckboard_2p4_a", -3.22, 1.40, 0.0, 1.15, 0.40, 0.015)
	_kit_fit("duckboard_2p4_b_broken", -0.72, 1.42, 0.0, 1.15, 0.40, 0.03)

	# Rear and front revetments (leaned to match the chalk wall slope).
	var y_rear: float = _min_h_at_ends(-2.15, 1.05, 0.0, 1.9) - 0.06
	_kit_at("revet_corrugated_4m", Vector3(-2.15, y_rear, 0.86), 0.0, -17.0)
	var y_front: float = _min_h_at_ends(-2.15, 2.38, 0.0, 1.9) - 0.06
	_kit_at("revet_timber_4m", Vector3(-2.15, y_front, 2.52), 180.0, 17.0)

	# Timber-faced fire step on the bay floor in front of the soil step.
	var y_step: float = _ground_h(-2.9, 1.95) - 0.03
	_kit_at("firestep_boards_3m", Vector3(-2.9, y_step, 2.24), 180.0)
	_step_deck_top_y = y_step + 0.425

	# Improvised raised firing platform: three staggered sandbag courses + duckboard deck.
	var step_y: float = _ground_h(-1.8, 2.36)
	var y0: float = step_y - 0.02
	for c in range(3):
		var yy: float = y0 + float(c) * 0.325
		var id_l: String = "sandbag_cluster_parapet_a" if c % 2 == 0 else "sandbag_cluster_parapet_b"
		var id_r: String = "sandbag_cluster_parapet_b" if c % 2 == 0 else "sandbag_cluster_parapet_a"
		_kit_at(id_l, Vector3(-2.37 - 0.02 * float(c), yy, 2.32 + 0.01 * float(c)), 4.0 - 3.0 * float(c))
		_kit_at(id_r, Vector3(-1.22 + 0.02 * float(c), yy, 2.30), -3.0 + 2.0 * float(c))
	var deck_y: float = y0 + 0.972
	_kit_at("duckboard_2p4_a", Vector3(_platform_x, deck_y, _platform_z), 0.0)
	_platform_top_y = deck_y + 0.11

	# Parapet sandbag clusters flanking the firing gap (single course on the left so it does not block the firing view).
	var left_gy: float = _ground_h(-3.90, 3.52) - 0.04
	_kit_at("sandbag_cluster_parapet_b", Vector3(-3.90, left_gy, 3.52), 3.0)
	_kit_at("sandbag_single_a", Vector3(-3.86, left_gy + 0.37, 3.53), 20.0)
	var right_gy: float = _ground_h(-0.06, 3.55) - 0.04
	_kit_at("sandbag_cluster_parapet_b", Vector3(-0.06, right_gy, 3.55), -2.0)
	_kit_at("sandbag_single_a", Vector3(0.38, right_gy + 0.01, 3.56), 23.0)
	# Parados sandbags behind the bay.
	_kit_fit("sandbag_parados_3m", -2.0, -0.12, 0.0, 1.5, 0.3, -0.08)

	# Ladder against the front wall at the right end of the bay.
	var lad_y: float = _ground_h(-0.18, 2.38) - 0.03
	_kit_at("trench_ladder_2p4m", Vector3(-0.18, lad_y, 2.40), 0.0, 14.0)

	# Supply stack on the fire step left of the platform.
	_crate_base_y = _ground_h(_crate_stack_x, 2.34) - 0.01
	_kit_at("crate_grenade_b", Vector3(_crate_stack_x, _crate_base_y, _crate_stack_z), 3.0)
	_grenade_top_y = _crate_base_y + 0.356
	_kit_at("crate_ammo_a", Vector3(_crate_stack_x + 0.01, _grenade_top_y - 0.004, _crate_stack_z), 11.0)
	_ammo_top_y = _grenade_top_y - 0.004 + 0.336

	# ---------------- Bay 1 (x -14.3..-9.2) ----------------
	_kit_fit("duckboard_2p4_a", -10.7, 1.62, 0.0, 1.15, 0.35, 0.015)
	var y_front1: float = _min_h_at_ends(-10.8, 2.38, 0.0, 1.9) - 0.06
	_kit_at("revet_corrugated_4m", Vector3(-10.8, y_front1, 2.52), 180.0, 17.0)
	_kit_fit("sandbag_parapet_4m", -10.8, 3.56, 0.0, 1.8, 0.3, -0.10)
	_kit_fit("sandbag_parados_3m", -10.8, -0.12, 0.0, 1.5, 0.3, -0.08)
	var dug_y: float = _ground_h(-10.7, 1.45) - 0.02
	_kit_at("dugout_entrance_a", Vector3(-10.7, dug_y, 0.06), 0.0)
	_kit_at("trench_ladder_2p4m", Vector3(-9.55, _ground_h(-9.55, 2.38) - 0.03, 2.40), 0.0, 14.0)
	_kit_flat("barrel_a", -12.1, 1.45, 25.0, -0.04)

	# Traverse 1->2 dressing: sandbag pile and scattered bags.
	_kit_fit("sandbag_pile_a", -6.85, -2.02, 8.0, 0.9, 0.45, -0.06)
	_kit_fit("sandbag_cluster_low_a", -7.05, -1.35, 12.0, 0.5, 0.2, -0.02)
	_kit_fit("sandbag_single_a", -5.75, 0.55, 40.0, 0.2, 0.15, 0.0)

	# ---------------- Bay 3 (x 5.3..12.4) ----------------
	_kit_fit("duckboard_2p4_a", 6.85, 1.42, 0.0, 1.15, 0.40, 0.015)
	_kit_fit("duckboard_2p4_b_broken", 9.15, 1.42, 0.0, 1.15, 0.40, 0.03)
	var y_rear3: float = _min_h_at_ends(7.35, 1.05, 0.0, 1.9) - 0.06
	_kit_at("revet_corrugated_broken_4m", Vector3(7.35, y_rear3, 0.86), 0.0, -17.0)
	var y_front3: float = _min_h_at_ends(7.25, 2.38, 0.0, 1.9) - 0.06
	_kit_at("revet_timber_4m", Vector3(7.25, y_front3, 2.52), 180.0, 17.0)
	var y_fs3: float = _ground_h(7.55, 1.95) - 0.03
	_kit_at("firestep_boards_3m", Vector3(7.55, y_fs3, 2.24), 180.0)
	_kit_fit("sandbag_parapet_4m", 7.6, 3.60, 0.0, 1.8, 0.3, -0.10)
	_kit_fit("sandbag_parados_3m", 7.7, -0.12, 0.0, 1.5, 0.3, -0.08)
	_kit_at("trench_ladder_2p4m", Vector3(9.35, _ground_h(9.35, 2.38) - 0.03, 2.40), 0.0, 14.0)
	_kit_flat("barrel_a", 8.45, 2.28, 20.0, -0.02)
	_kit_flat("crate_ammo_a", 5.95, 2.25, -8.0, -0.02)

	# ---------------- No Man's Land wire belts ----------------
	var wire_a: Array = [
		["wire_belt_concertina_4m", -11.0, 5.9, 0.0],
		["wire_belt_straight_4m", -7.1, 5.6, 1.0],
		["wire_belt_broken_4m", -3.4, 5.4, -2.0],
		["wire_belt_straight_4m", 3.8, 5.35, -1.0],
		["wire_belt_broken_4m", 11.2, 6.5, 3.0],
	]
	for w in wire_a:
		_kit_fit(String(w[0]), float(w[1]), float(w[2]), float(w[3]), 1.8, 0.35, -0.07)
	var wire_b: Array = [
		["wire_belt_straight_4m", -9.3, 9.4, 2.0],
		["wire_belt_concertina_4m", -5.2, 9.5, 0.0],
		["wire_belt_broken_4m", -1.1, 9.6, -3.0],
		["wire_belt_concertina_4m", 4.9, 10.0, 1.0],
		["wire_belt_broken_4m", 9.2, 10.0, 5.0],
		["wire_belt_concertina_4m", 13.3, 9.6, -2.0],
	]
	for w2 in wire_b:
		_kit_fit(String(w2[0]), float(w2[1]), float(w2[2]), float(w2[3]), 1.8, 0.38, -0.07)
	var pickets: Array = [
		[-9.4, 7.5, 20.0], [-5.4, 7.6, -15.0], [-1.5, 7.6, 8.0], [2.6, 7.5, -25.0],
		[6.5, 7.7, 15.0], [10.6, 8.0, 0.0], [-7.3, 11.6, 10.0], [-3.0, 11.5, -18.0],
		[1.4, 12.2, 22.0], [5.1, 12.0, -8.0],
	]
	for p in pickets:
		_kit_at("wire_picket_screw", Vector3(float(p[0]), _ground_h(float(p[0]), float(p[1])) - 0.06, float(p[1])), float(p[2]), 4.0)

	# ---------------- Crater rim debris and orchard wreckage ----------------
	var ring_a_y: float = _crater_ring_y(3.5, 8.5, 1.3) - 0.06
	_kit_at("crater_rim_debris_a", Vector3(3.5, ring_a_y, 8.5), 35.0)
	var ring_b_y: float = _crater_ring_y(-3.0, 6.5, 1.3) - 0.06
	_kit_at("crater_rim_debris_b", Vector3(-3.0, ring_b_y, 6.5), -15.0)
	var ring_c_y: float = _crater_ring_y(2.5, 19.0, 1.3) - 0.06
	_kit_at("crater_rim_debris_b", Vector3(2.5, ring_c_y, 19.0), 20.0)
	var ring_d_y: float = _crater_ring_y(4.0, 21.5, 1.4) - 0.06
	_kit_at("crater_rim_rubble_a", Vector3(4.0, ring_d_y, 21.5), -25.0, 0.0, 0.0, 1.0)

	_kit_fit("tree_trunk_shattered_a", 8.9, 8.4, 20.0, 0.35, 0.35, -0.08)
	_kit_fit("tree_trunk_leaning_b", -6.6, 8.1, -25.0, 0.3, 0.3, -0.08)
	_kit_fit("tree_stump_a", -7.9, 11.0, 40.0, 0.4, 0.4, -0.08)
	_kit_fit("tree_log_fallen_a", -11.2, 10.8, 22.0, 1.6, 0.3, -0.04)
	_kit_fit("tree_branches_a", 1.8, 7.6, 35.0, 0.9, 0.9, -0.04)
	_kit_fit("tree_stump_a", 11.9, 9.2, -30.0, 0.4, 0.4, -0.08)
	_kit_fit("tree_trunk_shattered_a", 6.2, 25.6, -15.0, 0.35, 0.35, -0.08)

	# British outpost cover in NML.
	_kit_fit("sandbag_pile_a", -1.15, 20.85, 112.0, 0.9, 0.45, -0.05)
	_kit_fit("sandbag_cluster_low_a", -0.2, 21.4, 105.0, 0.5, 0.2, -0.02)
	_kit_fit("wire_belt_broken_4m", 1.3, 17.1, 18.0, 1.8, 0.38, -0.06)

	# Half-buried debris scatter on crater rims, trench floor and ruin feet.
	_kit_fit("debris_scatter_a", -11.55, 1.05, 25.0, 0.45, 0.35, 0.0)
	_kit_fit("debris_scatter_a", 5.3, 6.7, 30.0, 0.45, 0.35, 0.0)
	_kit_fit("debris_scatter_b", 9.7, 7.3, -35.0, 0.45, 0.35, 0.0)
	_kit_fit("debris_scatter_a", 2.1, 8.9, 10.0, 0.45, 0.35, 0.0)
	_kit_fit("debris_scatter_b", 4.9, 9.2, -15.0, 0.45, 0.35, 0.0)
	_kit_fit("debris_scatter_a", -4.5, 7.3, 55.0, 0.45, 0.35, 0.0)
	_kit_fit("debris_scatter_b", 3.4, 21.4, 12.0, 0.45, 0.35, 0.0)
	_kit_fit("debris_scatter_b", 11.6, 26.2, -10.0, 0.45, 0.35, 0.0)
	_kit_fit("debris_scatter_b", 14.6, 27.3, 35.0, 0.45, 0.35, 0.0)
	_kit_fit("debris_scatter_a", 13.9, 28.6, 70.0, 0.45, 0.35, 0.0)
	_kit_fit("debris_scatter_b", 15.7, 28.0, -20.0, 0.45, 0.35, 0.0)

	# ---------------- Ruined farm strongpoint at the German outpost line (~28 m) ----------------
	_kit_fit("sandbag_parapet_4m", 12.2, 26.9, 195.0, 1.8, 0.3, -0.09)
	_kit_fit("sandbag_parapet_4m", 16.2, 27.0, 192.0, 1.8, 0.3, -0.09)
	_kit_flat("ruin_wall_brick_a", 14.1, 30.0, 180.0, -0.06)
	_kit_flat("ruin_wall_brick_a", 12.6, 30.7, 166.0, -0.06)
	_kit_flat("ruin_wall_corner_b", 16.1, 29.1, 195.0, -0.06)
	_kit_flat("ruin_wall_low_c", 11.0, 27.2, 205.0, -0.06)
	_kit_flat("ruin_rubble_pile_a", 12.0, 27.6, 25.0, -0.04)
	_kit_flat("ruin_rubble_pile_a", 15.4, 27.8, 110.0, -0.04)
	_kit_flat("pillbox_embrasure_a", 16.8, 28.0, 172.0, -0.25)
	_kit_fit("tree_trunk_shattered_a", 15.9, 31.2, -30.0, 0.35, 0.35, -0.08)
	_kit_fit("tree_branches_a", 10.6, 30.6, 15.0, 0.9, 0.9, -0.04)
	_kit_fit("wire_belt_broken_4m", 10.2, 24.8, 12.0, 1.8, 0.38, -0.06)
	_kit_fit("wire_belt_straight_4m", 13.6, 24.6, -8.0, 1.8, 0.35, -0.06)
	_kit_fit("wire_belt_broken_4m", 17.0, 24.8, 6.0, 1.8, 0.38, -0.06)


func _get_weapon_data(weapon_id: String) -> Dictionary:
	if weapon_id == "smle_no1_mk3":
		return {
			"id": "smle_no1_mk3",
			"grip_r": Vector3(0.0, -0.026, 0.060),
			"support": Vector3(0.0, -0.030, -0.165),
			"butt": Vector3(0.0, -0.070, 0.352),
			"grip_contact": Vector3(0.017, -0.037, 0.070),
			"fore_contact": Vector3(-0.004, -0.039, -0.205),
		}
	return {
		"id": "gewehr_98",
		"grip_r": Vector3(0.0, -0.028, 0.052),
		"support": Vector3(0.0, -0.032, -0.175),
		"butt": Vector3(0.0, -0.074, 0.352),
		"grip_contact": Vector3(0.016, -0.038, 0.064),
		"fore_contact": Vector3(-0.004, -0.039, -0.215),
	}


func _weapon_base(weapon_id: String) -> Node3D:
	if _weapon_cache.has(weapon_id):
		return _weapon_cache[weapon_id] as Node3D
	var path: String = WEAPON_DIR + weapon_id + "/" + weapon_id + "_lod0.glb"
	var scene: Node3D = _load_glb_res(path)
	_weapon_cache[weapon_id] = scene
	return scene


func _character_base(faction: String) -> Node3D:
	if _character_cache.has(faction):
		return _character_cache[faction] as Node3D
	var path: String = CHAR_DIR + faction + "/" + faction + "_rifleman_lod0.glb"
	var scene: Node3D = _load_glb_res(path)
	_sanitize_character_gear_weights(scene)
	_character_cache[faction] = scene
	return scene


func _sanitize_character_gear_weights(scene: Node3D) -> void:
	# Integration-side runtime workaround for two skinning defects in the
	# polished character GLBs, applied only in this lab:
	# 1. Gear (webbing/pack) vertices partly weighted to arm bones stretch into
	#    fins when the arms are raised; remap those influences to the torso.
	# 2. Uniform triangles that bridge torso-weighted and arm-weighted
	#    vertices stretch into sheets when the arms lift; cut those bridge
	#    faces (the sleeve/torso shells overlap underneath).
	if scene == null:
		return
	var skel: Skeleton3D = _find_skeleton(scene)
	if skel == null:
		return
	var arm_chain: Dictionary = {}
	for nm in ["clavicle_l", "clavicle_r", "upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r", "hand_l", "hand_r"]:
		var bi: int = skel.find_bone(nm)
		if bi >= 0:
			arm_chain[bi] = true
	for bn in ["thumb", "index", "middle", "ring", "pinky"]:
		for seg in ["01", "02", "03"]:
			for side in ["l", "r"]:
				var fi: int = skel.find_bone("%s_%s_%s" % [bn, seg, side])
				if fi >= 0:
					arm_chain[fi] = true
	var gear_arm_bones: Dictionary = arm_chain.duplicate()
	for cl in ["clavicle_l", "clavicle_r"]:
		var ci: int = skel.find_bone(cl)
		if ci >= 0:
			gear_arm_bones.erase(ci)
	var spine_03: int = skel.find_bone("spine_03")
	var spine_02: int = skel.find_bone("spine_02")
	var spine_01: int = skel.find_bone("spine_01")
	if spine_03 < 0 or spine_02 < 0 or spine_01 < 0:
		return
	var stack: Array = [scene]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		for c in nd.get_children():
			stack.append(c)
		if not (nd is MeshInstance3D):
			continue
		var mi: MeshInstance3D = nd as MeshInstance3D
		if mi.mesh == null:
			continue
		var changed_surfaces: Dictionary = {}
		for s in range(mi.mesh.get_surface_count()):
			var mat: Material = mi.mesh.surface_get_material(s)
			var mname: String = mat.resource_name.to_lower() if mat != null else ""
			if mname.contains("gear"):
				var arr: Array = mi.mesh.surface_get_arrays(s)
				var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
				var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
				var any_change: bool = false
				for i in range(verts.size()):
					var arm_total: float = 0.0
					var non_arm_total: float = 0.0
					for k in range(4):
						var b: int = bones[i * 4 + k]
						var w: float = weights[i * 4 + k]
						if w <= 0.0:
							continue
						if gear_arm_bones.has(b):
							arm_total += w
						else:
							non_arm_total += w
					if arm_total <= 0.0:
						continue
					any_change = true
					if non_arm_total <= 0.0:
						var y: float = verts[i].y
						var target: int = spine_03 if y > 1.05 else (spine_01 if y > 0.90 else spine_01)
						bones[i * 4] = target
						bones[i * 4 + 1] = 0
						bones[i * 4 + 2] = 0
						bones[i * 4 + 3] = 0
						weights[i * 4] = 1.0
						weights[i * 4 + 1] = 0.0
						weights[i * 4 + 2] = 0.0
						weights[i * 4 + 3] = 0.0
						continue
					var scale: float = 1.0 / non_arm_total
					for k in range(4):
						var b2: int = bones[i * 4 + k]
						var w2: float = weights[i * 4 + k]
						if w2 <= 0.0:
							continue
						if gear_arm_bones.has(b2):
							weights[i * 4 + k] = 0.0
						else:
							weights[i * 4 + k] = w2 * scale
					var best_k: int = 0
					var best_w: float = -1.0
					for k in range(4):
						if weights[i * 4 + k] > best_w:
							best_w = weights[i * 4 + k]
							best_k = k
					if best_w <= 0.0:
						bones[i * 4] = spine_03
						weights[i * 4] = 1.0
					else:
						weights[i * 4 + best_k] = minf(1.0, best_w + arm_total)
					var tot: float = 0.0
					for k in range(4):
						tot += weights[i * 4 + k]
					if tot > 0.0:
						for k in range(4):
							weights[i * 4 + k] /= tot
				if any_change:
					arr[Mesh.ARRAY_BONES] = bones
					arr[Mesh.ARRAY_WEIGHTS] = weights
					changed_surfaces[s] = arr
			elif mname.contains("uniform"):
				var arru: Array = mi.mesh.surface_get_arrays(s)
				var vertsu: PackedVector3Array = arru[Mesh.ARRAY_VERTEX]
				var bonesu: PackedInt32Array = arru[Mesh.ARRAY_BONES]
				var weightsu: PackedFloat32Array = arru[Mesh.ARRAY_WEIGHTS]
				var arm_dom: Array = []
				arm_dom.resize(vertsu.size())
				for i in range(vertsu.size()):
					var best_wu: float = -1.0
					var best_bu: int = -1
					for k in range(4):
						var wu: float = weightsu[i * 4 + k]
						if wu > best_wu:
							best_wu = wu
							best_bu = bonesu[i * 4 + k]
					arm_dom[i] = arm_chain.has(best_bu)
				var idx: PackedInt32Array = arru[Mesh.ARRAY_INDEX]
				if idx.is_empty():
					continue
				var out_idx: PackedInt32Array = PackedInt32Array()
				for t in range(0, idx.size(), 3):
					var ia: int = idx[t]
					var ib: int = idx[t + 1]
					var ic: int = idx[t + 2]
					var da: bool = bool(arm_dom[ia])
					var db: bool = bool(arm_dom[ib])
					var dc: bool = bool(arm_dom[ic])
					if da == db and da == dc:
						out_idx.append(ia)
						out_idx.append(ib)
						out_idx.append(ic)
				if out_idx.size() != idx.size():
					arru[Mesh.ARRAY_INDEX] = out_idx
					changed_surfaces[s] = arru
		if not changed_surfaces.is_empty():
			var new_mesh: ArrayMesh = ArrayMesh.new()
			for s2 in range(mi.mesh.get_surface_count()):
				var src_mat: Material = mi.mesh.surface_get_material(s2)
				var arrays2: Array = changed_surfaces.get(s2, mi.mesh.surface_get_arrays(s2))
				new_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays2)
				new_mesh.surface_set_material(new_mesh.get_surface_count() - 1, src_mat)
			mi.mesh = new_mesh


func _character_arms_base(faction: String) -> Node3D:
	if _character_arms_cache.has(faction):
		return _character_arms_cache[faction] as Node3D
	var path: String = CHAR_DIR + faction + "/" + faction + "_rifleman_fp_arms.glb"
	var scene: Node3D = _load_glb_res(path)
	_character_arms_cache[faction] = scene
	return scene


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for c in node.get_children():
		var r: Skeleton3D = _find_skeleton(c)
		if r != null:
			return r
	return null


func _weapon_basis(aim: Vector3, up_hint: Vector3) -> Basis:
	var a: Vector3 = aim.normalized()
	var x: Vector3 = a.cross(up_hint).normalized()
	var z: Vector3 = -a
	var y: Vector3 = z.cross(x).normalized()
	return Basis(x, y, z)


func _body_pose(poser: RefCounted, drop: float, lean: float, twist: float, pelvis_yaw: float, head_yaw_extra: float, head_nod: float, protract_l: float = -12.0, head_roll: float = 0.0, protract_r: float = 0.0, shrug_r: float = 0.0, head_tilt: float = 0.0) -> void:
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
	if absf(head_roll) > 0.01:
		poser.rotate_world("neck_01", Vector3(0.0, 0.0, 1.0), head_roll * 0.42)
		poser.rotate_world("head", Vector3(0.0, 0.0, 1.0), head_roll * 0.58)
	if absf(protract_l) > 0.01:
		poser.rotate_world("clavicle_l", Vector3.UP, protract_l)
	if absf(protract_r) > 0.01:
		poser.rotate_world("clavicle_r", Vector3.UP, protract_r)
	if absf(shrug_r) > 0.01:
		poser.rotate_world("clavicle_r", Vector3(0.0, 0.0, 1.0), -shrug_r)
	if absf(head_tilt) > 0.01:
		poser.rotate_world("head", Vector3(0.0, 0.0, 1.0), head_tilt)


func _legs_pose(poser: RefCounted, left_ankle: Vector3, right_ankle: Vector3, left_yaw: float, right_yaw: float) -> void:
	poser.solve_fk()
	poser.ik_leg("l", left_ankle, Vector3(0.15, 0.35, 1.0), left_yaw)
	poser.ik_leg("r", right_ankle, Vector3(-0.15, 0.35, 1.0), right_yaw)
	poser.solve_fk()


func _hand_grip_offsets(wd: Dictionary, fp_support: bool = false) -> Dictionary:
	# Legacy weapon-local hand frames used for weapons without a weapon_fit entry.
	var nr: Vector3 = Vector3(-0.88, 0.42, 0.10).normalized()
	var fr: Vector3 = Vector3(-0.33, 0.12, -0.94).normalized()
	fr = (fr - nr * fr.dot(nr)).normalized()
	var nl: Vector3 = Vector3(0.18, 0.96, 0.20).normalized()
	var fl: Vector3 = Vector3(0.22, 0.10, -0.97).normalized()
	fl = (fl - nl * fl.dot(nl)).normalized()
	var palm_y: float = 0.055
	var palm_z: float = 0.014
	var grip_contact: Vector3 = wd["grip_contact"] as Vector3
	var fore_contact: Vector3 = wd["fore_contact"] as Vector3
	if fp_support:
		fore_contact = Vector3(-0.004, -0.038, -0.235)
	var wrist_r_local: Vector3 = grip_contact - fr * palm_y - nr * palm_z
	var wrist_l_local: Vector3 = fore_contact - fl * palm_y - nl * palm_z
	return {
		"wrist_r": wrist_r_local, "finger_r": fr, "palm_r": nr,
		"wrist_l": wrist_l_local, "finger_l": fl, "palm_l": nl,
	}


func _weapon_fit_entry(weapon_id: String, side: String) -> Dictionary:
	var wf: Variant = _grip_poses.get("weapon_fit", {})
	if not (wf is Dictionary):
		return {}
	var wd: Variant = (wf as Dictionary).get(weapon_id, {})
	if not (wd is Dictionary):
		return {}
	var key: String = side
	if side == "r":
		key = "right"
	elif side == "l":
		key = "left"
	var e: Variant = (wd as Dictionary).get(key, {})
	return e if e is Dictionary else {}


func _weapon_fit_wrist_local(weapon_id: String, side: String) -> Vector3:
	var entry: Dictionary = _weapon_fit_entry(weapon_id, side)
	var wp: Variant = entry.get("wrist_pos_m", [])
	if wp is Array and (wp as Array).size() == 3:
		return Vector3(float(wp[0]), float(wp[1]), float(wp[2]))
	return Vector3.ZERO


func _solve_arms_for_weapon(poser: RefCounted, wd: Dictionary, xf: Transform3D, opts: Dictionary) -> void:
	var pole_r: Vector3 = opts.get("pole_r", Vector3(-0.62, -0.78, -0.55)) as Vector3
	var pole_l: Vector3 = opts.get("pole_l", Vector3(0.45, -0.95, -0.20)) as Vector3
	var wid: String = str(wd.get("id", ""))
	poser.solve_fk()
	var fit_r: Dictionary = _weapon_fit_entry(wid, "r")
	var fit_l: Dictionary = _weapon_fit_entry(wid, "l")
	if not fit_r.is_empty() and not fit_l.is_empty():
		# Weapon-local fitted grips from grip_poses.json v2: wrist transforms +
		# authoritative hand rotations + solved finger poses for both hands.
		poser.apply_weapon_fit_arm(_grip_poses, wid, "r", xf, pole_r)
		poser.apply_weapon_fit_arm(_grip_poses, wid, "l", xf, pole_l)
		poser.solve_fk()
		if _verbose:
			var target_r: Vector3 = xf * _weapon_fit_wrist_local(wid, "r")
			var target_l: Vector3 = xf * _weapon_fit_wrist_local(wid, "l")
			var err_r: float = (poser.bone_pos("hand_r") as Vector3).distance_to(target_r)
			var err_l: float = (poser.bone_pos("hand_l") as Vector3).distance_to(target_l)
			print("HAND_REACH %s fit=%s right_wrist_err_mm=%.2f left_wrist_err_mm=%.2f" % [poser.tag, wid, err_r * 1000.0, err_l * 1000.0])
		return
	# Fallback for weapons without weapon_fit entries: oriented palm/finger IK.
	var offs: Dictionary = _hand_grip_offsets(wd)
	var wrist_r: Vector3 = xf * (offs["wrist_r"] as Vector3)
	var wrist_l: Vector3 = xf * (offs["wrist_l"] as Vector3)
	var fr: Vector3 = (xf.basis * (offs["finger_r"] as Vector3)).normalized()
	var nr: Vector3 = (xf.basis * (offs["palm_r"] as Vector3)).normalized()
	var fl: Vector3 = (xf.basis * (offs["finger_l"] as Vector3)).normalized()
	var nl: Vector3 = (xf.basis * (offs["palm_l"] as Vector3)).normalized()
	poser.solve_fk()
	poser.ik_arm_oriented("r", wrist_r, fr, nr, pole_r)
	poser.ik_arm_oriented("l", wrist_l, fl, nl, pole_l)
	poser.solve_fk()
	if not _grip_poses.is_empty():
		var poses: Variant = _grip_poses.get("poses", {})
		if poses is Dictionary:
			var pd: Dictionary = poses
			var g_r: String = str(opts.get("grip_r", "rifle_right_grip"))
			var g_l: String = str(opts.get("grip_l", "rifle_left_support"))
			if pd.has(g_r):
				poser.apply_grip_pose(_grip_poses, "r", g_r)
			if pd.has(g_l):
				poser.apply_grip_pose(_grip_poses, "l", g_l)
			poser.solve_fk()
	if _verbose:
		var err_r: float = (poser.bone_pos("hand_r") as Vector3).distance_to(wrist_r)
		var err_l: float = (poser.bone_pos("hand_l") as Vector3).distance_to(wrist_l)
		print("HAND_REACH %s right_wrist_err_mm=%.2f left_wrist_err_mm=%.2f" % [poser.tag, err_r * 1000.0, err_l * 1000.0])


func _load_grip_poses() -> void:
	if not _grip_poses.is_empty():
		return
	if not FileAccess.file_exists(GRIP_POSES_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(GRIP_POSES_PATH))
	if parsed is Dictionary:
		_grip_poses = parsed


func _pose_rifle(poser: RefCounted, wd: Dictionary, opts: Dictionary) -> Transform3D:
	var drop: float = float(opts.get("drop", 0.06))
	var lean: float = float(opts.get("lean", 6.0))
	var twist: float = float(opts.get("twist", -26.0))
	var pelvis_yaw: float = float(opts.get("pelvis_yaw", -8.0))
	var head_nod: float = float(opts.get("head_nod", 2.0))
	var head_yaw_extra: float = float(opts.get("head_yaw_extra", 0.0))
	var head_roll: float = float(opts.get("head_roll", 0.0))
	var protract_l: float = float(opts.get("protract_l", -12.0))
	var protract_r: float = float(opts.get("protract_r", 0.0))
	var shrug_r: float = float(opts.get("shrug_r", 0.0))
	var head_tilt: float = float(opts.get("head_tilt", 0.0))
	_body_pose(poser, drop, lean, twist, pelvis_yaw, head_yaw_extra, head_nod, protract_l, head_roll, protract_r, shrug_r, head_tilt)
	var lank: Vector3 = opts.get("left_ankle", Vector3(0.17, 0.07, 0.16)) as Vector3
	var rank: Vector3 = opts.get("right_ankle", Vector3(-0.16, 0.07, -0.08)) as Vector3
	_legs_pose(poser, lank, rank, float(opts.get("left_yaw", 6.0)), float(opts.get("right_yaw", -20.0)))
	poser.solve_fk()
	var aim: Vector3 = (opts.get("aim", Vector3(0.0, 0.0, 1.0)) as Vector3).normalized()
	var up_hint: Vector3 = opts.get("up", Vector3.UP) as Vector3
	var wb: Basis = _weapon_basis(aim, up_hint)
	var xf: Transform3D
	if str(opts.get("mount", "anchor")) == "eye":
		var eye_rest: Vector3 = opts.get("eye_rest", Vector3(-0.030, 1.558, 0.121)) as Vector3
		var eye_world: Vector3 = poser.attached_point("head", eye_rest)
		var sy: float = float(opts.get("sight_y", 0.044 if str(wd.get("id", "")) == "smle_no1_mk3" else 0.041))
		var z_eye: float = float(opts.get("z_eye", 0.16))
		xf = Transform3D(wb, eye_world - wb * Vector3(0.0, sy, z_eye))
	else:
		var anchor_bone: String = String(opts.get("anchor_bone", "upperarm_r"))
		var anchor: Vector3 = poser.bone_pos(anchor_bone)
		var butt_off: Vector3 = opts.get("butt_offset", Vector3(0.055, 0.035, 0.065)) as Vector3
		var butt_world: Vector3 = anchor + butt_off
		xf = Transform3D(wb, butt_world - wb * (wd["butt"] as Vector3))
	_solve_arms_for_weapon(poser, wd, xf, opts)
	if _verbose:
		var inv_xf: Transform3D = xf.affine_inverse()
		var head_m: Vector3 = poser.bone_pos("head") as Vector3
		var head_r: Quaternion = poser.bone_rot("head") as Quaternion
		var eye_m: Vector3 = head_m + head_r * Vector3(0.0, 0.085, 0.095)
		var head_l: Vector3 = inv_xf * head_m
		var eye_l: Vector3 = inv_xf * eye_m
		print("HEAD_WEAPON %s head=(%.3f,%.3f,%.3f) eye=(%.3f,%.3f,%.3f)" % [poser.tag, head_l.x, head_l.y, head_l.z, eye_l.x, eye_l.y, eye_l.z])
	return xf


func _attach_weapon(wrapper: Node3D, weapon_id: String, xf: Transform3D, hide_sling: bool = true) -> Node3D:
	var base: Node3D = _weapon_base(weapon_id)
	if base == null:
		return null
	var w: Node3D = base.duplicate() as Node3D
	w.transform = xf
	wrapper.add_child(w)
	if hide_sling:
		var sl: Node = w.find_child("Sling", true, false)
		if sl is Node3D:
			(sl as Node3D).visible = false
	return w


func _spawn_soldier(faction: String, x: float, z: float, yaw_deg: float, y_abs: float = NAN, y_off: float = 0.0) -> Dictionary:
	var base: Node3D = _character_base(faction)
	var wrapper: Node3D = Node3D.new()
	_soldier_count += 1
	wrapper.name = "%s_soldier_%02d" % [faction, _soldier_count]
	var gy: float = y_abs if not is_nan(y_abs) else _ground_h(x, z) + y_off
	wrapper.position = Vector3(x, gy, z)
	wrapper.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	_actors_root.add_child(wrapper)
	if base != null:
		var inst: Node3D = base.duplicate() as Node3D
		wrapper.add_child(inst)
	var skel: Skeleton3D = _find_skeleton(wrapper)
	var poser: RefCounted = PoserScript.new()
	poser.verbose = _verbose
	poser.tag = wrapper.name
	if skel != null:
		poser.setup(skel)
	return {"wrapper": wrapper, "skel": skel, "poser": poser, "faction": faction}


func _finish_soldier(soldier: Dictionary, weapon_id: String) -> void:
	var poser: RefCounted = soldier["poser"]
	if poser == null or soldier["skel"] == null:
		return
	poser.solve_fk()
	poser.apply()


func _yaw_to(x: float, z: float, tx: float, tz: float) -> float:
	return rad_to_deg(atan2(tx - x, tz - z))


func _build_characters() -> void:
	# British A: on the raised firing platform, aiming over the parapet at the ruin.
	var bx: float = _platform_x
	var bz: float = _platform_z
	var ruin_x: float = 13.3
	var ruin_z: float = 27.9
	var br_yaw: float = _yaw_to(bx, bz, ruin_x, ruin_z)
	var b_a: Dictionary = _spawn_soldier("british", bx, bz, br_yaw, _platform_top_y + 0.01)
	var wd_smle: Dictionary = _get_weapon_data("smle_no1_mk3")
	var xf_a: Transform3D = _pose_rifle(b_a["poser"], wd_smle, {
		"drop": 0.075, "lean": 7.0, "twist": -30.0, "pelvis_yaw": -10.0, "head_nod": 5.0, "head_roll": 13.0,
		"protract_l": -16.0,
		"left_ankle": Vector3(0.17, 0.07, 0.15), "right_ankle": Vector3(-0.17, 0.07, -0.13),
		"left_yaw": 8.0, "right_yaw": -32.0,
		"mount": "eye", "eye_rest": Vector3(-0.030, 1.558, 0.121), "sight_y": 0.044, "z_eye": 0.16,
		"aim": Vector3(0.0, 0.018, 1.0),
	})
	_finish_soldier(b_a, "smle_no1_mk3")
	_attach_weapon(b_a["wrapper"] as Node3D, "smle_no1_mk3", xf_a)
	_roles["british_a"] = {"wrapper": b_a["wrapper"], "xf": xf_a}

	# British B: crouched on the duckboards in bay 2, rifle at high port, facing the camera side.
	var b_x: float = -2.35
	var b_z: float = 1.28
	var b_yaw: float = _yaw_to(b_x, b_z, -4.3, 1.10)
	var b_b: Dictionary = _spawn_soldier("british", b_x, b_z, b_yaw, NAN, 0.13)
	var xf_b: Transform3D = _pose_rifle(b_b["poser"], wd_smle, {
		"drop": 0.20, "lean": 15.0, "twist": -12.0, "pelvis_yaw": -5.0, "head_nod": -9.0,
		"head_yaw_extra": 0.0,
		"left_ankle": Vector3(0.17, 0.07, 0.14), "right_ankle": Vector3(-0.17, 0.07, -0.08),
		"left_yaw": 4.0, "right_yaw": -12.0,
		"anchor_bone": "upperarm_r", "butt_offset": Vector3(0.075, -0.035, 0.025),
		"aim": Vector3(0.30, 0.64, 0.71), "protract_l": -16.0,
	})
	_finish_soldier(b_b, "smle_no1_mk3")
	_attach_weapon(b_b["wrapper"] as Node3D, "smle_no1_mk3", xf_b)
	_roles["british_b"] = {"wrapper": b_b["wrapper"], "xf": xf_b}

	# British C: NML outpost behind sandbag cover, aiming at German B.
	var c_x: float = -0.55
	var c_z: float = 20.25
	var gb_x: float = 3.0
	var gb_z: float = 19.35
	var c_yaw: float = _yaw_to(c_x, c_z, gb_x, gb_z)
	var b_c: Dictionary = _spawn_soldier("british", c_x, c_z, c_yaw)
	var xf_c: Transform3D = _pose_rifle(b_c["poser"], wd_smle, {
		"drop": 0.24, "lean": 13.0, "twist": -27.0, "pelvis_yaw": -10.0, "head_nod": 4.0, "head_roll": 12.0,
		"protract_l": -14.0,
		"left_ankle": Vector3(0.17, 0.07, 0.20), "right_ankle": Vector3(-0.17, 0.07, -0.12),
		"left_yaw": 8.0, "right_yaw": -26.0,
		"mount": "eye", "eye_rest": Vector3(-0.030, 1.558, 0.121), "sight_y": 0.044, "z_eye": 0.16,
		"aim": Vector3(0.0, -0.01, 1.0),
	})
	_finish_soldier(b_c, "smle_no1_mk3")
	_attach_weapon(b_c["wrapper"] as Node3D, "smle_no1_mk3", xf_c)
	_roles["british_c"] = {"wrapper": b_c["wrapper"], "xf": xf_c}

	# German A: standing at the outpost line just ahead of the ruin wall (~24 m).
	var g_x: float = 11.8
	var g_z: float = 25.5
	var g_yaw: float = _yaw_to(g_x, g_z, -1.8, 2.32)
	var g_a: Dictionary = _spawn_soldier("german", g_x, g_z, g_yaw)
	var wd_g98: Dictionary = _get_weapon_data("gewehr_98")
	var xf_ga: Transform3D = _pose_rifle(g_a["poser"], wd_g98, {
		"drop": 0.09, "lean": 8.0, "twist": -30.0, "pelvis_yaw": -10.0, "head_nod": 5.0, "head_roll": 12.0,
		"protract_l": -16.0,
		"left_ankle": Vector3(0.17, 0.07, 0.15), "right_ankle": Vector3(-0.17, 0.07, -0.12),
		"left_yaw": 8.0, "right_yaw": -30.0,
		"mount": "eye", "eye_rest": Vector3(-0.029, 1.537, 0.112), "sight_y": 0.041, "z_eye": 0.16,
		"aim": Vector3(0.0, 0.01, 1.0),
	})
	_finish_soldier(g_a, "gewehr_98")
	_attach_weapon(g_a["wrapper"] as Node3D, "gewehr_98", xf_ga)
	_roles["german_a"] = {"wrapper": g_a["wrapper"], "xf": xf_ga}

	# German B: crouched behind the crater-rim debris at the dry shell hole, aiming at British C.
	var g_yaw_b: float = _yaw_to(gb_x, gb_z, c_x, c_z)
	var g_b: Dictionary = _spawn_soldier("german", gb_x, gb_z, g_yaw_b)
	var xf_gb: Transform3D = _pose_rifle(g_b["poser"], wd_g98, {
		"drop": 0.28, "lean": 13.0, "twist": -27.0, "pelvis_yaw": -10.0, "head_nod": 4.0, "head_roll": 12.0,
		"protract_l": -14.0,
		"left_ankle": Vector3(0.18, 0.07, 0.17), "right_ankle": Vector3(-0.18, 0.07, -0.15),
		"left_yaw": 8.0, "right_yaw": -28.0,
		"mount": "eye", "eye_rest": Vector3(-0.029, 1.537, 0.112), "sight_y": 0.041, "z_eye": 0.16,
		"aim": Vector3(0.0, -0.01, 1.0),
	})
	_finish_soldier(g_b, "gewehr_98")
	_attach_weapon(g_b["wrapper"] as Node3D, "gewehr_98", xf_gb)
	_roles["german_b"] = {"wrapper": g_b["wrapper"], "xf": xf_gb}


func _build_diag_jobs() -> void:
	_diag_jobs.clear()
	var specs: Array = [
		["british_c", "british_aim", "smle_no1_mk3"],
		["german_b", "german_aim", "gewehr_98"],
		["british_b", "british_port", "smle_no1_mk3"],
	]
	for sp in specs:
		var role: String = String(sp[0])
		var tag: String = String(sp[1])
		var wid: String = String(sp[2])
		if not _roles.has(role):
			continue
		var entry: Dictionary = _roles[role]
		var wrap: Node3D = entry["wrapper"] as Node3D
		var xf: Transform3D = entry["xf"] as Transform3D
		var wd: Dictionary = _get_weapon_data(wid)
		var wxf: Transform3D = wrap.transform * xf
		var wb: Basis = wxf.basis
		var up: Vector3 = wrap.transform.basis.y.normalized()
		var grip_local: Vector3 = wd["grip_contact"] as Vector3
		var fore_local: Vector3 = wd["fore_contact"] as Vector3
		if not _weapon_fit_entry(wid, "r").is_empty():
			grip_local = _weapon_fit_wrist_local(wid, "r") + Vector3(0.0, -0.012, -0.015)
		if not _weapon_fit_entry(wid, "l").is_empty():
			fore_local = _weapon_fit_wrist_local(wid, "l") + Vector3(0.0, -0.010, -0.015)
		var grip: Vector3 = wxf * grip_local
		var fore: Vector3 = wxf * fore_local
		var mid: Vector3 = (grip + fore) * 0.5
		var trig: Vector3 = wxf * Vector3(0.0048, -0.054, -0.014)
		if tag == "british_port":
			_diag_jobs.append({
				"name": "diag_%s_right_hand_side" % tag,
				"pos": grip + wb * Vector3(0.34, 0.04, -0.12), "target": grip, "up": up, "fov": 30.0, "fp": false,
			})
			_diag_jobs.append({
				"name": "diag_%s_right_hand_top" % tag,
				"pos": grip + wb * Vector3(0.12, 0.36, 0.10), "target": grip, "up": up, "fov": 30.0, "fp": false,
			})
			_diag_jobs.append({
				"name": "diag_%s_support_hand_left" % tag,
				"pos": fore + wb * Vector3(-0.34, -0.06, -0.16), "target": fore, "up": up, "fov": 30.0, "fp": false,
			})
			var wt: Transform3D = wrap.transform
			var mid_local: Vector3 = wt.affine_inverse() * mid
			wt = wt.rotated_local(Vector3.UP, 0.0)
			_diag_jobs.append({
				"name": "diag_%s_both_hands_top" % tag,
				"pos": (wrap.transform as Transform3D) * (mid_local + Vector3(0.38, 0.06, 0.78)), "target": mid, "up": up, "fov": 40.0, "fp": false,
			})
			continue
		_diag_jobs.append({
			"name": "diag_%s_right_hand_side" % tag,
			"pos": grip + wb * Vector3(0.44, 0.06, -0.05), "target": grip, "up": up, "fov": 30.0, "fp": false,
		})
		_diag_jobs.append({
			"name": "diag_%s_right_hand_shooter3q" % tag,
			"pos": grip + wb * Vector3(0.36, 0.26, 0.40), "target": grip + wb * Vector3(0.0, -0.02, 0.03), "up": up, "fov": 34.0, "fp": false,
		})
		_diag_jobs.append({
			"name": "diag_%s_right_hand_rear" % tag,
			"pos": grip + wb * Vector3(0.24, 0.18, 0.48), "target": grip + wb * Vector3(0.0, -0.02, 0.0), "up": up, "fov": 32.0, "fp": false,
		})
		_diag_jobs.append({
			"name": "diag_%s_right_hand_top" % tag,
			"pos": grip + wb * Vector3(0.24, 0.34, -0.10), "target": grip, "up": up, "fov": 28.0, "fp": false,
		})
		_diag_jobs.append({
			"name": "diag_%s_trigger_closeup" % tag,
			"pos": trig + wb * Vector3(0.30, -0.10, -0.06), "target": trig + wb * Vector3(0.0, 0.015, 0.03), "up": up, "fov": 26.0, "fp": false,
		})
		_diag_jobs.append({
			"name": "diag_%s_support_hand_left" % tag,
			"pos": fore + wb * Vector3(-0.24, -0.20, -0.14), "target": fore + wb * Vector3(0.0, -0.02, 0.0), "up": up, "fov": 30.0, "fp": false,
		})
		_diag_jobs.append({
			"name": "diag_%s_both_hands_top" % tag,
			"pos": mid + wb * Vector3(0.14, 0.46, 0.22), "target": mid, "up": up, "fov": 40.0, "fp": false,
		})
		_diag_jobs.append({
			"name": "diag_%s_stance_side" % tag,
			"pos": grip + wb * Vector3(1.15, 0.16, 0.22), "target": grip + wb * Vector3(0.0, 0.14, 0.28), "up": up, "fov": 34.0, "fp": false,
		})
	if _fp_inner != null and _fp_camera != null and not _skip_fp:
		var fpwid: String = "smle_no1_mk3"
		var fwx: Transform3D = _fp_inner.transform
		var r_cam: Vector3 = fwx * _weapon_fit_wrist_local(fpwid, "r")
		var l_cam: Vector3 = fwx * _weapon_fit_wrist_local(fpwid, "l")
		var trig_cam: Vector3 = fwx * Vector3(0.0048, -0.054, -0.014)
		var mid_cam: Vector3 = (r_cam + l_cam) * 0.5
		_diag_jobs.append({
			"name": "diag_fp_view_wide", "pos": Vector3.ZERO, "target": Vector3.ZERO, "up": Vector3.UP,
			"fov": 72.0, "fp": true, "rig_offset": Vector3.ZERO,
		})
		_diag_jobs.append({
			"name": "diag_fp_both_hands", "pos": Vector3.ZERO, "target": Vector3.ZERO, "up": Vector3.UP,
			"fov": 48.0, "fp": true, "rig_offset": Vector3(-mid_cam.x, -mid_cam.y, 0.0),
		})
		_diag_jobs.append({
			"name": "diag_fp_right_hand", "pos": Vector3.ZERO, "target": Vector3.ZERO, "up": Vector3.UP,
			"fov": 26.0, "fp": true, "fp_world": true,
			"fp_look_from": r_cam + Vector3(0.22, 0.09, -0.10), "fp_look_at": trig_cam + Vector3(0.0, 0.015, 0.01),
		})
		_diag_jobs.append({
			"name": "diag_fp_support_hand", "pos": Vector3.ZERO, "target": Vector3.ZERO, "up": Vector3.UP,
			"fov": 34.0, "fp": true, "rig_offset": Vector3(-l_cam.x, -l_cam.y, 0.0),
		})
		_diag_jobs.append({
			"name": "diag_fp_trigger_closeup", "pos": Vector3.ZERO, "target": Vector3.ZERO, "up": Vector3.UP,
			"fov": 28.0, "fp": true, "fp_world": true,
			"fp_look_from": trig_cam + Vector3(0.12, -0.22, -0.05), "fp_look_at": trig_cam + Vector3(0.0, 0.0, 0.01),
		})


func _spawn_prop_weapon(weapon_id: String, xf: Transform3D, hide_sling: bool = true) -> Node3D:
	var base: Node3D = _weapon_base(weapon_id)
	if base == null:
		return null
	var w: Node3D = base.duplicate() as Node3D
	w.transform = xf
	_props_root.add_child(w)
	if hide_sling:
		var sl: Node = w.find_child("Sling", true, false)
		if sl is Node3D:
			(sl as Node3D).visible = false
	return w


func _diagonal_rifle_xf(weapon_id: String, butt_world: Vector3, muzzle_dir_xy: Vector3, lean_z_deg: float = 8.0) -> Transform3D:
	# Side-on rifle lying in the image plane (camera at -Z looks at the weapon's left side),
	# leaning back by lean_z_deg so its upper end rests on the crates behind it.
	var wd: Dictionary = _get_weapon_data(weapon_id)
	var d: Vector3 = Vector3(muzzle_dir_xy.x, muzzle_dir_xy.y, 0.0).normalized()
	var x_axis: Vector3 = Vector3(0.0, 0.0, 1.0)
	var z_axis: Vector3 = -d
	var y_axis: Vector3 = z_axis.cross(x_axis).normalized()
	var b: Basis = Basis(Vector3.RIGHT, deg_to_rad(lean_z_deg)) * Basis(x_axis, y_axis, z_axis)
	var butt_local: Vector3 = wd["butt"] as Vector3
	return Transform3D(b, butt_world - b * butt_local)


func _spawn_mills(x: float, top_y: float, z: float, yaw_deg: float, lying: bool) -> void:
	var base: Node3D = _weapon_base("mills_no5")
	if base == null:
		return
	var w: Node3D = base.duplicate() as Node3D
	if lying:
		var b: Basis = Basis(Vector3.UP, deg_to_rad(yaw_deg)) * Basis(Vector3.RIGHT, deg_to_rad(90.0))
		w.transform = Transform3D(b, Vector3(x, top_y + 0.043, z))
	else:
		var b2: Basis = Basis(Vector3.UP, deg_to_rad(yaw_deg)) * Basis(Vector3.RIGHT, deg_to_rad(7.0))
		w.transform = Transform3D(b2, Vector3(x, top_y + 0.060, z))
	_props_root.add_child(w)


func _build_props() -> void:
	_spawn_mills(-3.70, _ammo_top_y, 2.20, 25.0, false)
	_spawn_mills(-3.42, _ammo_top_y, 2.31, 150.0, false)
	_spawn_mills(-3.27, _ammo_top_y, 2.24, 35.0, true)
	_spawn_mills(-2.78, _platform_top_y, 2.62, 10.0, false)
	_spawn_mills(-3.53, _step_deck_top_y, 1.99, 15.0, false)
	var step_y: float = _step_deck_top_y + 0.012
	var smle_butt: Vector3 = Vector3(-4.04, step_y, 2.00)
	_spawn_prop_weapon("smle_no1_mk3", _diagonal_rifle_xf("smle_no1_mk3", smle_butt, Vector3(0.80, 0.60, 0.0), 9.0))
	var g98_butt: Vector3 = Vector3(-3.06, step_y, 2.00)
	_spawn_prop_weapon("gewehr_98", _diagonal_rifle_xf("gewehr_98", g98_butt, Vector3(-0.80, 0.60, 0.0), 9.0))


func _build_fp_rig() -> void:
	_fp_camera = Camera3D.new()
	_fp_camera.name = "FPCamera"
	_fp_camera.near = 0.02
	_fp_camera.far = 420.0
	_fp_camera.fov = float(_args.get("fp_fov", "74"))
	add_child(_fp_camera)
	_fp_rig = Node3D.new()
	_fp_rig.name = "FPRig"
	_fp_camera.add_child(_fp_rig)
	_fp_rig_base_pos = Vector3.ZERO
	_fp_rig.position = _fp_rig_base_pos
	var weapon_id: String = "smle_no1_mk3"
	var wbase: Node3D = _weapon_base(weapon_id)
	var abase: Node3D = _character_arms_base("british")
	if wbase == null or abase == null:
		return
	if _weapon_fit_entry(weapon_id, "r").is_empty() or _weapon_fit_entry(weapon_id, "l").is_empty():
		return
	var w: Node3D = wbase.duplicate() as Node3D
	_fp_rig.add_child(w)
	var inner: Node3D = w.get_child(0) as Node3D
	var arms: Node3D = abase.duplicate() as Node3D
	_apply_fp_presentation(inner, arms)
	var skel: Skeleton3D = _find_skeleton(arms)
	if skel == null:
		return
	var poser: RefCounted = PoserScript.new()
	poser.verbose = _verbose
	poser.tag = "FP"
	poser.setup(skel)
	var model_xf: Transform3D = poser.fp_model_xf()
	var weapon_xf: Transform3D = poser.fp_weapon_form(_grip_poses, weapon_id, model_xf)
	inner.transform = weapon_xf
	_fp_inner = inner
	arms.transform = model_xf
	_fp_rig.add_child(arms)
	var fp_res: Dictionary = poser.apply_fp_grips(_grip_poses, weapon_id, model_xf, weapon_xf)
	if not (bool(fp_res.get("ok_r", false)) and bool(fp_res.get("ok_l", false))):
		return
	if _verbose:
		var fit_xf: Transform3D = fp_res["fit_xf"] as Transform3D
		var ferr_r: float = (poser.bone_pos("hand_r") as Vector3).distance_to(fit_xf * _weapon_fit_wrist_local(weapon_id, "r"))
		var ferr_l: float = (poser.bone_pos("hand_l") as Vector3).distance_to(fit_xf * _weapon_fit_wrist_local(weapon_id, "l"))
		print("HAND_REACH FP fit=%s right_wrist_err_mm=%.2f left_wrist_err_mm=%.2f" % [weapon_id, ferr_r * 1000.0, ferr_l * 1000.0])
	var sl: Node = w.find_child("Sling", true, false)
	if sl is Node3D:
		(sl as Node3D).visible = false
	_fp_rig.visible = false


## Presentation-only transform for the FP weapon inner node (shared with probe).
func _apply_fp_presentation(inner: Node3D, _arms: Node3D) -> void:
	inner.rotation_degrees = Vector3(2.0, 7.0, -7.0)


func _build_stations() -> void:
	var bay2_floor: float = _ground_h(-4.15, 1.35)
	var bay3_eye: float = _ground_h(5.9, 1.5) + 1.66
	_stations = {
		"inside_trench_bay": {
			"pos": Vector3(-4.42, bay2_floor + 1.84, 1.10),
			"target": Vector3(0.55, bay2_floor + 1.30, 1.65),
			"fov": 78.0,
		},
		"over_the_top": {
			"pos": Vector3(-3.05, _platform_top_y + 1.72, 1.42),
			"target": Vector3(13.3, 2.45, 27.9),
			"fov": 35.5,
		},
		"nml_combat": {
			"pos": Vector3(-3.1, _ground_h(-3.1, 15.7) + 1.12, 15.7),
			"target": Vector3(9.8, 2.65, 23.6),
			"fov": 53.0,
		},
		"duo_closeup": {
			"pos": Vector3(1.05, _ground_h(1.05, 23.6) + 1.40, 23.6),
			"target": Vector3(1.22, _ground_h(1.22, 20.0) + 0.98, 20.0),
			"fov": 45.0,
		},
		"weapons_gear": {
			"pos": Vector3(-3.42, _crate_base_y + 0.90, 0.84),
			"target": Vector3(-3.53, _crate_base_y + 0.50, 2.20),
			"fov": 62.0,
		},
		"first_person_trench": {
			"pos": Vector3(5.85, bay3_eye, 1.48),
			"target": Vector3(9.4, bay3_eye - 0.10, 1.55),
			"fov": float(_args.get("fp_fov", "74")),
			"fp": true,
		},
		"bay1_dugout": {
			"pos": Vector3(-8.62, _ground_h(-10.7, 1.45) + 2.04, 1.42),
			"target": Vector3(-10.70, _ground_h(-10.7, 1.45) + 1.02, 0.88),
			"fov": 64.0,
		},
		"overview_bay": {
			"pos": Vector3(3.8, _ground_h(3.8, -8.8) + 6.4, -8.8),
			"target": Vector3(-0.4, 1.0, 8.5),
			"fov": 50.0,
		},
	}


func _apply_station(station: String) -> void:
	if not _stations.has(station):
		push_error("unknown station %s" % station)
		station = "overview_bay"
	var def: Dictionary = _stations[station]
	_station_name = station
	var use_fp: bool = bool(def.get("fp", false)) and _fp_camera != null and _fp_rig != null
	var cam: Camera3D = _fp_camera if use_fp else _camera
	if _fp_rig != null:
		_fp_rig.visible = use_fp
	if _camera != null:
		_camera.current = not use_fp
	if _fp_camera != null:
		_fp_camera.current = use_fp
	cam.fov = float(def["fov"])
	cam.position = def["pos"]
	cam.look_at(def["target"], Vector3.UP)
	if use_fp and _args.has("fp_cam"):
		var fp_parts: PackedStringArray = String(_args.get("fp_cam")).split(",")
		if fp_parts.size() >= 6:
			cam.position = Vector3(float(fp_parts[0]), float(fp_parts[1]), float(fp_parts[2]))
			cam.look_at(Vector3(float(fp_parts[3]), float(fp_parts[4]), float(fp_parts[5])), Vector3.UP)
	if _args.has("cam"):
		var parts: PackedStringArray = String(_args.get("cam")).split(",")
		if parts.size() >= 6:
			var cp: Vector3 = Vector3(float(parts[0]), float(parts[1]), float(parts[2]))
			var ct: Vector3 = Vector3(float(parts[3]), float(parts[4]), float(parts[5]))
			cam.position = cp
			cam.look_at(ct, Vector3.UP)
			if _args.has("fov"):
				cam.fov = float(_args.get("fov"))


func _build_cameras() -> void:
	_camera = Camera3D.new()
	_camera.name = "LabCamera"
	_camera.near = 0.06
	_camera.far = 420.0
	_camera.current = true
	add_child(_camera)


func _build_perf_overlay() -> void:
	_perf_overlay = PerfOverlayScript.new()
	_perf_overlay.name = "PerfOverlay"
	_perf_overlay.call("set_tier", String(_args.get("tier", "High")))
	_perf_overlay.call("set_render_scale", get_viewport().scaling_3d_scale)
	add_child(_perf_overlay)
	if String(_args.get("overlay", "0")) == "1":
		_perf_overlay.call("set_overlay_visible", true)


func _wait_frames(count: int) -> void:
	for i in range(count):
		await get_tree().process_frame


func _image_stats(img: Image) -> Dictionary:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var step: int = maxi(1, int(w / 160))
	var count: int = 0
	var total: float = 0.0
	var total_sq: float = 0.0
	var y: int = 0
	while y < h:
		var x: int = 0
		while x < w:
			var c: Color = img.get_pixel(x, y)
			var lum: float = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			total += lum
			total_sq += lum * lum
			count += 1
			x += step
		y += step
	var mean: float = total / float(maxi(count, 1))
	var var_v: float = maxf(0.0, total_sq / float(maxi(count, 1)) - mean * mean)
	return {"w": w, "h": h, "mean_lum": snapped(mean, 0.001), "std_lum": snapped(sqrt(var_v), 0.001)}


func _run_shot() -> void:
	var out_path: String = String(_args.get("shot"))
	await _wait_frames(10)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var err: int = img.save_png(out_path)
	var st: Dictionary = _image_stats(img)
	print("INTEGRATED_SHOT station=%s path=%s size=%dx%d err=%d mean=%.3f std=%.3f" % [_station_name, out_path, img.get_width(), img.get_height(), err, float(st["mean_lum"]), float(st["std_lum"])])
	get_tree().quit(0 if err == OK else 1)


func _run_diagnostics(out_dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	var summary: Array = []
	var width: int = int(_args.get("width", "1920"))
	var height: int = int(_args.get("height", "1080"))
	for job in _diag_jobs:
		var use_fp: bool = bool(job.get("fp", false))
		if use_fp:
			if _fp_camera == null or _fp_rig == null:
				continue
			var fdef: Dictionary = _stations["first_person_trench"]
			var fpos: Vector3 = fdef["pos"] as Vector3
			var ftarget: Vector3 = fdef["target"] as Vector3
			_fp_rig.visible = true
			_fp_camera.position = fpos
			_fp_camera.look_at(ftarget, Vector3.UP)
			_fp_camera.fov = float(job["fov"])
			if bool(job.get("fp_world", false)):
				var fp_xf: Transform3D = Transform3D(Basis.IDENTITY, fpos).looking_at(ftarget, Vector3.UP)
				_fp_rig.position = _fp_rig_base_pos
				_fp_camera.current = false
				_camera.current = true
				_camera.fov = float(job["fov"])
				_camera.look_at_from_position(fp_xf * (job["fp_look_from"] as Vector3), fp_xf * (job["fp_look_at"] as Vector3), Vector3.UP)
			else:
				_camera.current = false
				_fp_camera.current = true
				_fp_rig.position = _fp_rig_base_pos + (job.get("rig_offset", Vector3.ZERO) as Vector3)
		else:
			if _fp_rig != null:
				_fp_rig.visible = false
			if _fp_camera != null:
				_fp_camera.current = false
			_camera.current = true
			_camera.fov = float(job["fov"])
			_camera.position = job["pos"] as Vector3
			_camera.look_at(job["target"] as Vector3, job["up"] as Vector3)
		await _wait_frames(8)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img: Image = get_viewport().get_texture().get_image()
		var nm: String = String(job["name"])
		var out_path: String = out_dir.path_join("%s_%dx%d.png" % [nm, width, height])
		var err: int = img.save_png(out_path)
		var st: Dictionary = _image_stats(img)
		summary.append({"name": nm, "path": out_path, "w": img.get_width(), "h": img.get_height(), "err": err, "mean_lum": st["mean_lum"], "std_lum": st["std_lum"]})
		print("INTEGRATED_DIAG %s" % JSON.stringify(summary[summary.size() - 1]))
	if _fp_rig != null:
		_fp_rig.position = _fp_rig_base_pos
	_apply_station(_station_name)
	var f: FileAccess = FileAccess.open(out_dir.path_join("diagnostics_%dx%d.json" % [width, height]), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"diagnostics": summary, "size": "%dx%d" % [width, height]}, "  ") + "\n")
		f.close()
	get_tree().quit(0)


func _run_shots() -> void:
	var out_dir: String = String(_args.get("shots"))
	DirAccess.make_dir_recursive_absolute(out_dir)
	var list: Array[String] = []
	if _args.has("stations"):
		for s in String(_args.get("stations")).split(",", false):
			list.append(s.strip_edges())
	else:
		list = _station_order.duplicate()
	var width: int = int(_args.get("width", "1920"))
	var height: int = int(_args.get("height", "1080"))
	var summary: Array = []
	for st_name in list:
		if not _stations.has(st_name):
			push_error("unknown station %s" % st_name)
			continue
		_apply_station(st_name)
		await _wait_frames(8)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img: Image = get_viewport().get_texture().get_image()
		var out_path: String = out_dir.path_join("%s_%dx%d.png" % [st_name, width, height])
		var err: int = img.save_png(out_path)
		var st: Dictionary = _image_stats(img)
		var draws: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var prims: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		var rec: Dictionary = {"station": st_name, "path": out_path, "w": img.get_width(), "h": img.get_height(), "err": err, "mean_lum": st["mean_lum"], "std_lum": st["std_lum"], "draw_calls": draws, "primitives": prims}
		summary.append(rec)
		print("INTEGRATED_SHOT %s" % JSON.stringify(rec))
	await _wait_frames(2)
	var f: FileAccess = FileAccess.open(out_dir.path_join("shots_%dx%d.json" % [width, height]), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"shots": summary, "station": _station_name, "size": "%dx%d" % [width, height], "gpu": RenderingServer.get_video_adapter_name()}, "  ") + "\n")
		f.close()
	get_tree().quit(0)


func _run_bench() -> void:
	var out_path: String = String(_args.get("bench"))
	var warmup: int = int(_args.get("warmup", "24"))
	var frames: int = int(_args.get("frames", "150"))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var warmup_start_ms: int = Time.get_ticks_msec()
	for i in range(warmup):
		await RenderingServer.frame_post_draw
	# Performance monitors refresh at most about once per second; hold the
	# warm-up for at least 1.2 s so process/physics monitors leave load values.
	while Time.get_ticks_msec() - warmup_start_ms < BENCH_MONITOR_SETTLE_MS:
		await RenderingServer.frame_post_draw
	var deltas: Array[float] = []
	var draws: Array[float] = []
	var prims: Array[float] = []
	var objs: Array[float] = []
	var proc_ms: Array[float] = []
	var phys_ms: Array[float] = []
	var last_usec: int = Time.get_ticks_usec()
	for i in range(frames):
		await RenderingServer.frame_post_draw
		var now: int = Time.get_ticks_usec()
		deltas.append(float(now - last_usec) / 1000.0)
		last_usec = now
		draws.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
		prims.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)))
		objs.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)))
		proc_ms.append(float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0)
		phys_ms.append(float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0)
	var sorted: Array[float] = deltas.duplicate()
	sorted.sort()
	var sum: float = 0.0
	for v in deltas:
		sum += v
	var avg: float = sum / float(deltas.size())
	var p50: float = sorted[int(float(sorted.size() - 1) * 0.50)]
	var p95: float = sorted[int(float(sorted.size() - 1) * 0.95)]
	var p99: float = sorted[int(float(sorted.size() - 1) * 0.99)]
	var vmax: float = sorted[sorted.size() - 1]
	var worst_count: int = maxi(1, int(ceil(float(sorted.size()) * 0.01)))
	var worst_sum: float = 0.0
	for i in range(sorted.size() - worst_count, sorted.size()):
		worst_sum += sorted[i]
	var low1_ms: float = worst_sum / float(worst_count)
	var result: Dictionary = {
		"station": _station_name,
		"size": "%dx%d" % [int(_args.get("width", "1920")), int(_args.get("height", "1080"))],
		"width": int(_args.get("width", "1920")),
		"height": int(_args.get("height", "1080")),
		"frames": frames,
		"warmup_frames": warmup,
		"tier": String(_args.get("tier", "High")),
		"vsync": false,
		"render_scale": snapped(get_viewport().scaling_3d_scale, 0.001),
		"gpu": RenderingServer.get_video_adapter_name(),
		"renderer": RenderingServer.get_current_rendering_method(),
		"avg_ms": snapped(avg, 0.001),
		"median_ms": snapped(p50, 0.001),
		"p95_ms": snapped(p95, 0.001),
		"p99_ms": snapped(p99, 0.001),
		"max_ms": snapped(vmax, 0.001),
		"one_percent_low_ms": snapped(low1_ms, 0.001),
		"one_percent_low_fps": snapped(1000.0 / maxf(low1_ms, 0.001), 0.01),
		"avg_fps": snapped(1000.0 / maxf(avg, 0.001), 0.01),
		"draw_calls_avg": snapped(_mean(draws), 0.1),
		"draw_calls_max": int(_max(draws)),
		"primitives_avg": int(round(_mean(prims))),
		"primitives_max": int(_max(prims)),
		"objects_avg": snapped(_mean(objs), 0.1),
		"objects_max": int(_max(objs)),
		"process_ms_avg": snapped(_mean(proc_ms), 0.001),
		"physics_ms_avg": snapped(_mean(phys_ms), 0.001),
		"active_nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"video_mem_mb": snapped(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / 1048576.0, 0.1),
		"texture_mem_mb": snapped(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) / 1048576.0, 0.1),
		"buffer_mem_mb": snapped(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED)) / 1048576.0, 0.1),
		"kit_instances": _kit_root.get_child_count() if _kit_root != null else 0,
		"characters": _actors_root.get_child_count() if _actors_root != null else 0,
		"props": _props_root.get_child_count() if _props_root != null else 0,
	}
	var f: FileAccess = FileAccess.open(out_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(result, "  ") + "\n")
		f.close()
	print("INTEGRATED_BENCH %s" % JSON.stringify(result))
	get_tree().quit(0)


func _mean(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var s: float = 0.0
	for v in values:
		s += v
	return s / float(values.size())


func _max(values: Array[float]) -> float:
	var m: float = 0.0
	for v in values:
		if v > m:
			m = v
	return m


func _print_banner(width: int, height: int) -> void:
	print("INTEGRATED_BAY station=%s mode=%s size=%dx%d renderer=%s gpu=%s chars=%s kit=%s" % [
		_station_name,
		_mode if _mode != "" else "interactive",
		width,
		height,
		RenderingServer.get_current_rendering_method(),
		RenderingServer.get_video_adapter_name(),
		str(not _skip_chars),
		str(not _skip_kit),
	])


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int = (event as InputEventKey).keycode
		if key == KEY_ESCAPE:
			get_tree().quit(0)
		elif key >= KEY_1 and key <= KEY_8:
			var i: int = key - KEY_1
			if i < _station_order.size():
				_apply_station(_station_order[i])
				print("INTEGRATED_BAY station=%s" % _station_name)

