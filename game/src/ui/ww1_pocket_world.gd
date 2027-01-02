class_name WW1PocketWorld
extends Node3D

## Reusable WW1 Juniper Trench 256 m pocket world loader.
##
## Loads the compiled terrain heightfield, corridor strip, chunked render mesh,
## shadow proxy, apron, water and the deterministically placed 42-module trench
## kit (MultiMesh per module sharing the 9-material palette). Heavy work is
## spread across frames (`build_async`) and reports load timings in `load_stats`.
## The 8-layer terrain shader, 2K atlases, 512 detail LUT and overcast HDRI sky
## are shared with the 128 m look-dev patch under `res://game/assets/eras/ww1/terrain/`.

signal progress(stage: String, fraction: float)
signal world_ready

const POCKET_DIR := "res://game/assets/eras/ww1/pocket/"
const TERRAIN_DIR := "res://game/assets/eras/ww1/terrain/"
const KIT_DIR := "res://game/assets/eras/ww1/trench_kit/"
const SHADER_TERRAIN := "res://game/shaders/ww1/terrain_ww1.gdshader"
const SHADER_WATER := "res://game/shaders/ww1/water_puddle.gdshader"
const SHADER_SKY_FALLBACK := "res://game/shaders/overcast_sky.gdshader"
const PATCH_MIN := Vector2(-128.0, -160.0)
const PATCH_EXTENT := Vector2(256.0, 320.0)
const PATCH_HALF_EXTENT := Vector2(128.0, 160.0)
const SPLAT_W := 512
const SPLAT_H := 640
const CHUNK_SIZE := 64.0
const CHUNK_X := 4
const CHUNK_Z := 5

var terrain: WW1TerrainField
var meta: Dictionary = {}
var kit_manifest: Dictionary = {}
var kit_layout: Dictionary = {}
var options: Dictionary = {}

var terrain_root: Node3D
var kit_root: Node3D
var water_root: Node3D
var environment_node: WorldEnvironment
var sun: DirectionalLight3D
var fill: DirectionalLight3D
var terrain_material: ShaderMaterial
var water_material: ShaderMaterial

var terrain_chunks: Array[MeshInstance3D] = []
var strip_instance: MeshInstance3D
var shadow_instance: MeshInstance3D
var apron_instance: MeshInstance3D
var water_instance: MeshInstance3D
var kit_multimeshes: Array[MultiMeshInstance3D] = []
var kit_palette: Dictionary = {}

var kit_instance_count: int = 0
var kit_triangle_total: int = 0
var kit_module_count: int = 0
var is_ready: bool = false
var load_stats: Dictionary = {}

var _tex_cache: Dictionary = {}
var _commit_worst_ms: float = 0.0


func build_async(build_options: Dictionary = {}) -> void:
	options = build_options.duplicate()
	load_stats = {
		"started_ms": Time.get_ticks_msec(),
		"timings_ms": {},
		"max_step_ms": 0.0,
		"steps": [],
	}
	is_ready = false
	await get_tree().process_frame
	await _build_environment_and_lighting()
	await _load_data_and_textures()
	await _build_terrain()
	await _build_water()
	if bool(options.get("use_kit", true)):
		await _build_kit()
	else:
		kit_root = Node3D.new()
		kit_root.name = "Kit"
		add_child(kit_root)
	await get_tree().process_frame
	load_stats["total_ms"] = Time.get_ticks_msec() - int(load_stats["started_ms"])
	load_stats["max_step_ms"] = snappedf(_commit_worst_ms, 0.01)
	is_ready = true
	progress.emit("ready", 1.0)
	world_ready.emit()


func ground_height(x: float, z: float) -> float:
	return terrain.ground_height(x, z)


func _begin_step(stage: String) -> int:
	return Time.get_ticks_msec()


func _end_step(stage: String, t0: int, record: bool = true) -> void:
	var dt: float = float(Time.get_ticks_msec() - t0)
	if record:
		_commit_worst_ms = maxf(_commit_worst_ms, dt)
		var steps: Array = load_stats["steps"]
		if steps.size() < 24:
			steps.append({"stage": stage, "ms": snappedf(dt, 0.01)})


func _build_environment_and_lighting() -> void:
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_SKY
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
		var fallback_mat: ShaderMaterial = ShaderMaterial.new()
		fallback_mat.shader = load(SHADER_SKY_FALLBACK) as Shader
		sky.sky_material = fallback_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_AUTOMATIC
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 0.56
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	# Slightly lifted exposure for trench readability while keeping the dull,
	# overcast WW1 mood (avoid washed-out highlights via white/contrast balance).
	env.tonemap_exposure = 0.94
	env.tonemap_white = 6.2
	env.ssao_enabled = false
	env.ssr_enabled = false
	env.ssil_enabled = false
	env.sdfgi_enabled = false
	env.glow_enabled = true
	env.glow_intensity = 0.18
	env.glow_strength = 0.82
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.35
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.fog_enabled = true
	env.fog_light_color = Color(0.52, 0.56, 0.58)
	env.fog_light_energy = 0.88
	env.fog_sun_scatter = 0.08
	env.fog_density = 0.00075
	env.fog_sky_affect = 0.32
	# Aerial perspective separates far ridge/smoke layers without milking the mid-ground.
	env.fog_aerial_perspective = 0.38
	env.fog_height = 1.2
	env.fog_height_density = 0.012
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0014
	env.volumetric_fog_albedo = Color(0.62, 0.66, 0.68)
	env.volumetric_fog_emission = Color(0.008, 0.010, 0.013)
	env.volumetric_fog_anisotropy = 0.32
	env.volumetric_fog_length = 120.0
	env.volumetric_fog_detail_spread = 1.7
	env.volumetric_fog_ambient_inject = 0.30
	env.volumetric_fog_sky_affect = 0.30
	env.volumetric_fog_temporal_reprojection_enabled = true
	env.volumetric_fog_temporal_reprojection_amount = 0.85
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.01
	env.adjustment_contrast = 1.10
	env.adjustment_saturation = 0.84
	environment_node = WorldEnvironment.new()
	environment_node.name = "WorldEnvironment"
	environment_node.environment = env
	add_child(environment_node)

	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-22.0, -78.0, 0.0)
	sun.light_color = Color(1.0, 0.90, 0.80)
	sun.light_energy = 1.18
	sun.light_angular_distance = 5.5
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.26
	sun.directional_shadow_max_distance = 90.0
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.6
	sun.shadow_blur = 1.2
	sun.shadow_opacity = 0.74
	add_child(sun)
	fill = DirectionalLight3D.new()
	fill.name = "SkyFill"
	fill.rotation_degrees = Vector3(-58.0, 52.0, 0.0)
	fill.light_color = Color(0.74, 0.81, 0.92)
	fill.light_energy = 0.22
	fill.shadow_enabled = false
	add_child(fill)
	await get_tree().process_frame


func _load_data_and_textures() -> void:
	var t0: int = _begin_step("meta")
	var meta_text: String = FileAccess.get_file_as_string(POCKET_DIR + "pocket.meta.json")
	var parsed_meta: Variant = JSON.parse_string(meta_text)
	if parsed_meta is Dictionary:
		meta = parsed_meta
	var kit_text: String = FileAccess.get_file_as_string(POCKET_DIR + "pocket_kit.json")
	var parsed_kit: Variant = JSON.parse_string(kit_text)
	if parsed_kit is Dictionary:
		kit_layout = parsed_kit
	var manifest_text: String = FileAccess.get_file_as_string(KIT_DIR + "manifest.json")
	var parsed_manifest: Variant = JSON.parse_string(manifest_text)
	if parsed_manifest is Dictionary:
		kit_manifest = parsed_manifest
	_end_step("meta", t0)
	await get_tree().process_frame

	# terrain sampler (heightfield + strip triangle buckets)
	t0 = Time.get_ticks_msec()
	terrain = WW1TerrainField.new()
	var ferr: int = terrain.load_from_dir(POCKET_DIR)
	if ferr != OK:
		push_error("pocket terrain field load failed: %d" % ferr)
	_end_step("terrain_field", t0)
	load_stats["timings_ms"]["terrain_field"] = Time.get_ticks_msec() - t0
	await get_tree().process_frame

	# shared terrain textures (chunked per image so frame commits stay bounded)
	var compress: bool = bool(options.get("compress_textures", false))
	var shared: Dictionary = meta.get("splat", {}).get("shared_assets", {})
	t0 = Time.get_ticks_msec()
	var hero_albedo: Texture2D = _load_png_texture(String(shared.get("hero_albedo", TERRAIN_DIR + "hero_albedo_rough.png")), compress)
	_end_texture_step(t0)
	await get_tree().process_frame
	t0 = Time.get_ticks_msec()
	var hero_normal: Texture2D = _load_png_texture(String(shared.get("hero_normal", TERRAIN_DIR + "hero_normal_height_ao.png")), compress)
	_end_texture_step(t0)
	await get_tree().process_frame
	t0 = Time.get_ticks_msec()
	var sec_albedo: Texture2D = _load_png_texture(String(shared.get("sec_albedo", TERRAIN_DIR + "sec_albedo_rough.png")), compress)
	_end_texture_step(t0)
	await get_tree().process_frame
	t0 = Time.get_ticks_msec()
	var noise_tex: ImageTexture = _load_raw_texture(TERRAIN_DIR + "terrain_patch_128m.noise.bin", 512, 512, true)
	var splat_hero: ImageTexture = _load_raw_texture(POCKET_DIR + "pocket.splat_hero.bin", SPLAT_W, SPLAT_H, true)
	var splat_extra: ImageTexture = _load_raw_texture(POCKET_DIR + "pocket.splat_extra.bin", SPLAT_W, SPLAT_H, true)
	_end_texture_step(t0)
	await get_tree().process_frame

	terrain_material = ShaderMaterial.new()
	terrain_material.shader = load(SHADER_TERRAIN) as Shader
	terrain_material.set_shader_parameter("splat_hero", splat_hero)
	terrain_material.set_shader_parameter("splat_extra", splat_extra)
	terrain_material.set_shader_parameter("noise_lut", noise_tex)
	terrain_material.set_shader_parameter("hero_albedo", hero_albedo)
	terrain_material.set_shader_parameter("hero_normal", hero_normal)
	terrain_material.set_shader_parameter("sec_albedo", sec_albedo)
	terrain_material.set_shader_parameter("patch_min", PATCH_MIN)
	terrain_material.set_shader_parameter("patch_extent", PATCH_EXTENT)
	terrain_material.set_shader_parameter("patch_half_extent", PATCH_HALF_EXTENT)
	terrain_material.set_shader_parameter("haze_start", 140.0)
	terrain_material.set_shader_parameter("haze_end", 430.0)
	terrain_material.set_shader_parameter("wetness_bias", -0.05)
	terrain_material.set_shader_parameter("specular_scale", 0.42)

	# kit material palette (shared 9-material CC0 ORM set)
	if bool(options.get("use_kit", true)):
		t0 = Time.get_ticks_msec()
		_load_kit_palette(compress)
		load_stats["timings_ms"]["kit_palette"] = Time.get_ticks_msec() - t0
		_end_step("kit_palette", t0)


func _end_texture_step(t0: int) -> void:
	_end_step("texture", t0)


func _load_kit_palette(compress: bool) -> void:
	var mats: Dictionary = kit_manifest.get("materials", {})
	for mname in mats.keys():
		var md: Dictionary = mats[mname]
		var outs: Dictionary = md.get("outputs", {})
		var mat: ORMMaterial3D = ORMMaterial3D.new()
		mat.resource_name = String(mname)
		mat.albedo_texture = _load_png_texture(KIT_DIR + String(outs["albedo"]["file"]), compress)
		mat.normal_enabled = true
		mat.normal_texture = _load_png_texture(KIT_DIR + String(outs["normal"]["file"]), compress)
		mat.orm_texture = _load_png_texture(KIT_DIR + String(outs["orm"]["file"]), compress)
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 1.0
		mat.metallic = 1.0
		mat.ao_enabled = true
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		if bool(md.get("double_sided", false)):
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		kit_palette[String(mname)] = mat
	if kit_palette.has("steel"):
		(kit_palette["steel"] as ORMMaterial3D).albedo_color = Color(0.60, 0.63, 0.66)


func _load_png_texture(res_path: String, compress: bool) -> ImageTexture:
	var key: String = "%s|%s" % [res_path, str(compress)]
	if _tex_cache.has(key):
		return _tex_cache[key]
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
	_tex_cache[key] = tex
	return tex


func _load_raw_texture(res_path: String, width: int, height: int, mipmaps: bool) -> ImageTexture:
	var key: String = "raw|%s" % res_path
	if _tex_cache.has(key):
		return _tex_cache[key]
	var data: PackedByteArray = FileAccess.get_file_as_bytes(res_path)
	if data.size() != width * height * 4:
		push_error("raw texture size mismatch %s: %d" % [res_path, data.size()])
		return ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))
	var img: Image = Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, data)
	if mipmaps:
		img.generate_mipmaps()
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_tex_cache[key] = tex
	return tex


func _mesh_from_bytes(data: PackedByteArray, with_colors: bool) -> ArrayMesh:
	if data.size() < 12:
		push_error("mesh file too small")
		return null
	var magic: String = data.slice(0, 4).get_string_from_ascii()
	var vcount: int = data.decode_u32(4)
	var icount: int = data.decode_u32(8)
	var offset: int = 12
	var pos_f: PackedFloat32Array = data.slice(offset, offset + vcount * 12).to_float32_array()
	offset += vcount * 12
	var nor_f: PackedFloat32Array = data.slice(offset, offset + vcount * 12).to_float32_array()
	offset += vcount * 12
	var colors: PackedColorArray = PackedColorArray()
	if magic == "JTM1" and with_colors:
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
	return _arrays_to_mesh(verts, normals, colors, idx)


func _arrays_to_mesh(verts: PackedVector3Array, normals: PackedVector3Array,
		colors: PackedColorArray, idx: PackedInt32Array) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	if not colors.is_empty():
		arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _build_terrain() -> void:
	terrain_root = Node3D.new()
	terrain_root.name = "Terrain"
	add_child(terrain_root)
	# chunked terrain render mesh (JPT1 container, 4 x 5 x 64 m chunks)
	var t0: int = _begin_step("terrain_load")
	var data: PackedByteArray = FileAccess.get_file_as_bytes(POCKET_DIR + "pocket.terrain.bin")
	var nchunks: int = data.decode_u32(4)
	var offset: int = 12
	var total_v: int = 0
	var total_t: int = 0
	# parse chunk byte ranges first, build meshes one per frame
	var chunks: Array = []
	for c in range(nchunks):
		var ix: int = data.decode_u16(offset)
		var iz: int = data.decode_u16(offset + 2)
		var vcount: int = data.decode_u32(offset + 4)
		var icount: int = data.decode_u32(offset + 8)
		var start: int = offset + 12
		var end: int = start + vcount * 40 + icount * 4
		chunks.append({"ix": ix, "iz": iz, "vcount": vcount, "icount": icount, "start": start, "end": end})
		offset = end
		total_v += vcount
		total_t += icount / 3
	load_stats["timings_ms"]["terrain_parse"] = Time.get_ticks_msec() - t0
	_end_step("terrain_parse", t0)
	for ch in chunks:
		var t1: int = Time.get_ticks_msec()
		var chunk: Dictionary = ch
		var start: int = int(chunk["start"])
		var vcount: int = int(chunk["vcount"])
		var icount: int = int(chunk["icount"])
		var pos_f: PackedFloat32Array = data.slice(start, start + vcount * 12).to_float32_array()
		var nor_f: PackedFloat32Array = data.slice(start + vcount * 12, start + vcount * 24).to_float32_array()
		var col_f: PackedFloat32Array = data.slice(start + vcount * 24, start + vcount * 40).to_float32_array()
		var idx: PackedInt32Array = data.slice(start + vcount * 40, start + vcount * 40 + icount * 4).to_int32_array()
		var verts: PackedVector3Array = PackedVector3Array()
		verts.resize(vcount)
		var normals: PackedVector3Array = PackedVector3Array()
		normals.resize(vcount)
		var colors: PackedColorArray = PackedColorArray()
		colors.resize(vcount)
		for i in range(vcount):
			verts[i] = Vector3(pos_f[i * 3], pos_f[i * 3 + 1], pos_f[i * 3 + 2])
			normals[i] = Vector3(nor_f[i * 3], nor_f[i * 3 + 1], nor_f[i * 3 + 2])
			colors[i] = Color(col_f[i * 4], col_f[i * 4 + 1], col_f[i * 4 + 2], col_f[i * 4 + 3])
		var mesh: ArrayMesh = _arrays_to_mesh(verts, normals, colors, idx)
		mesh.surface_set_material(0, terrain_material)
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = "TerrainChunk_%d_%d" % [int(chunk["ix"]), int(chunk["iz"])]
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		terrain_root.add_child(mi)
		terrain_chunks.append(mi)
		_end_step("terrain_chunk", t1)
		progress.emit("terrain", 0.25 + 0.35 * float(chunks.find(ch) + 1) / float(maxi(chunks.size(), 1)))
		await get_tree().process_frame
	# corridor strip (0.25 m across / 0.55 m along + junction patches)
	var t2: int = Time.get_ticks_msec()
	var strip_data: PackedByteArray = FileAccess.get_file_as_bytes(POCKET_DIR + "pocket.strip.bin")
	var strip_mesh: ArrayMesh = _mesh_from_bytes(strip_data, true)
	strip_mesh.surface_set_material(0, terrain_material)
	strip_instance = MeshInstance3D.new()
	strip_instance.name = "TrenchCorridorStrip"
	strip_instance.mesh = strip_mesh
	strip_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	terrain_root.add_child(strip_instance)
	_end_step("strip", t2)
	load_stats["timings_ms"]["strip"] = Time.get_ticks_msec() - t2
	await get_tree().process_frame
	# shadow proxy
	t2 = Time.get_ticks_msec()
	var shadow_data: PackedByteArray = FileAccess.get_file_as_bytes(POCKET_DIR + "pocket.shadow.bin")
	var shadow_mesh: ArrayMesh = _mesh_from_bytes(shadow_data, true)
	shadow_mesh.surface_set_material(0, terrain_material)
	shadow_instance = MeshInstance3D.new()
	shadow_instance.name = "TerrainShadowProxy"
	shadow_instance.mesh = shadow_mesh
	shadow_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	terrain_root.add_child(shadow_instance)
	# outer apron
	var apron_data: PackedByteArray = FileAccess.get_file_as_bytes(POCKET_DIR + "pocket.apron.bin")
	var apron_mesh: ArrayMesh = _mesh_from_bytes(apron_data, true)
	apron_mesh.surface_set_material(0, terrain_material)
	apron_instance = MeshInstance3D.new()
	apron_instance.name = "DistantApron"
	apron_instance.mesh = apron_mesh
	apron_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	terrain_root.add_child(apron_instance)
	_end_step("shadow_apron", t2)
	load_stats["timings_ms"]["shadow_apron"] = Time.get_ticks_msec() - t2
	load_stats["terrain_chunks"] = terrain_chunks.size()
	load_stats["terrain_vertices"] = total_v
	load_stats["terrain_triangles"] = total_t
	await get_tree().process_frame


func _build_water() -> void:
	water_root = Node3D.new()
	water_root.name = "Water"
	add_child(water_root)
	var t0: int = Time.get_ticks_msec()
	water_material = ShaderMaterial.new()
	water_material.shader = load(SHADER_WATER) as Shader
	if terrain_material != null:
		water_material.set_shader_parameter("noise_lut", terrain_material.get_shader_parameter("noise_lut"))
	water_material.set_shader_parameter("deep_color", Color(0.030, 0.035, 0.028))
	water_material.set_shader_parameter("shallow_color", Color(0.085, 0.078, 0.058))
	water_material.set_shader_parameter("sheen_tint", Color(0.12, 0.14, 0.16))
	water_material.set_shader_parameter("water_opacity", 0.90)
	water_material.set_shader_parameter("shore_fade_m", 0.06)
	water_material.set_shader_parameter("depth_tint_m", 0.45)
	water_material.set_shader_parameter("ripple_strength", 0.035)
	water_material.set_shader_parameter("fresnel_boost", 0.14)
	water_material.render_priority = 1
	var wdata: PackedByteArray = FileAccess.get_file_as_bytes(POCKET_DIR + "pocket.water.bin")
	var wmesh: ArrayMesh = _mesh_from_bytes(wdata, false)
	wmesh.surface_set_material(0, water_material)
	water_instance = MeshInstance3D.new()
	water_instance.name = "WaterBodies"
	water_instance.mesh = wmesh
	water_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water_root.add_child(water_instance)
	_end_step("water", t0)
	await get_tree().process_frame


func _build_kit() -> void:
	kit_root = Node3D.new()
	kit_root.name = "Kit"
	add_child(kit_root)
	var t0: int = Time.get_ticks_msec()
	var modules: Dictionary = {}
	for mod in kit_manifest.get("modules", []):
		modules[String(mod["id"])] = mod
	var grouped: Dictionary = {}
	var shadow_for: Dictionary = {}
	for inst in kit_layout.get("instances", []):
		var mid: String = String(inst["m"])
		if not grouped.has(mid):
			grouped[mid] = []
			shadow_for[mid] = false
		var group: Array = grouped[mid]
		group.append(inst)
		if bool(inst.get("sh", false)):
			shadow_for[mid] = true
	var module_ids: Array = grouped.keys()
	module_ids.sort()
	kit_module_count = module_ids.size()
	kit_instance_count = 0
	kit_triangle_total = 0
	var chunk_margin: float = 0.35
	for idx in range(module_ids.size()):
		var mid: String = String(module_ids[idx])
		if not modules.has(mid):
			continue
		var mod: Dictionary = modules[mid]
		var t1: int = Time.get_ticks_msec()
		var mesh: ArrayMesh = _load_glb_mesh(KIT_DIR + String(mod["glb"]), mod)
		if mesh == null:
			continue
		var inst_list: Array = grouped[mid]
		var mm: MultiMesh = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = inst_list.size()
		var min_p: Vector3 = Vector3(1e9, 1e9, 1e9)
		var max_p: Vector3 = Vector3(-1e9, -1e9, -1e9)
		for i in range(inst_list.size()):
			var inst: Dictionary = inst_list[i]
			var p: Array = inst["p"]
			var b: Array = inst["b"]
			var basis: Basis = Basis(
				Vector3(float(b[0]), float(b[1]), float(b[2])),
				Vector3(float(b[3]), float(b[4]), float(b[5])),
				Vector3(float(b[6]), float(b[7]), float(b[8]))
			)
			var origin: Vector3 = Vector3(float(p[0]), float(p[1]), float(p[2]))
			mm.set_instance_transform(i, Transform3D(basis, origin))
			min_p = min_p.min(origin)
			max_p = max_p.max(origin)
		var ext: Vector3 = Vector3(6.0, 4.0, 6.0)
		mm.custom_aabb = AABB(min_p - ext, (max_p - min_p) + ext * 2.0)
		var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		mmi.name = "Kit_" + mid
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(shadow_for[mid]) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		kit_root.add_child(mmi)
		kit_multimeshes.append(mmi)
		kit_instance_count += inst_list.size()
		kit_triangle_total += int(mod.get("tris", 0)) * inst_list.size()
		_end_step("kit_" + mid, t1)
		progress.emit("kit", 0.6 + 0.4 * float(idx + 1) / float(maxi(module_ids.size(), 1)))
		await get_tree().process_frame
	load_stats["timings_ms"]["kit_total"] = Time.get_ticks_msec() - t0
	load_stats["kit_modules"] = kit_module_count
	load_stats["kit_instances"] = kit_instance_count
	load_stats["kit_triangles"] = kit_triangle_total
	load_stats["max_step_ms"] = snappedf(_commit_worst_ms, 0.01)
	await get_tree().process_frame


func _load_glb_mesh(res_path: String, mod: Dictionary) -> ArrayMesh:
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	var doc: GLTFDocument = GLTFDocument.new()
	var state: GLTFState = GLTFState.new()
	var err: int = doc.append_from_file(abs_path, state)
	if err != OK:
		push_error("GLB load failed %s err=%d" % [res_path, err])
		return null
	var scene: Node = doc.generate_scene(state)
	var mi: MeshInstance3D = _find_mesh_instance(scene)
	if mi == null or mi.mesh == null:
		push_error("GLB has no mesh: %s" % res_path)
		if scene != null:
			scene.free()
		return null
	var mesh: ArrayMesh = mi.mesh as ArrayMesh
	var mod_mats: Array = mod.get("materials", [])
	for s in range(mesh.get_surface_count()):
		var src: Material = mesh.surface_get_material(s)
		var mname: String = src.resource_name if src != null else ""
		if not kit_palette.has(mname) and s < mod_mats.size():
			mname = String(mod_mats[s])
		if kit_palette.has(mname):
			mesh.surface_set_material(s, kit_palette[mname] as Material)
		else:
			push_error("kit material missing %s on %s" % [mname, res_path])
	if scene != null:
		scene.free()
	return mesh


func _find_mesh_instance(node: Node) -> MeshInstance3D:
	if node == null:
		return null
	if node is MeshInstance3D:
		return node as MeshInstance3D
	for child in node.get_children():
		var found: MeshInstance3D = _find_mesh_instance(child)
		if found != null:
			return found
	return null


func create_collision_chunks(parent: Node3D, chunk_m: float = 64.0, res_m: float = 1.0) -> int:
	## Optional per-chunk HeightMapShape3D collision generated from the sampler.
	if terrain == null or parent == null:
		return 0
	var created: int = 0
	for iz in range(CHUNK_Z):
		for ix in range(CHUNK_X):
			var info: Dictionary = terrain.build_chunk_heightmap(ix, iz, chunk_m, res_m)
			var shape: HeightMapShape3D = HeightMapShape3D.new()
			shape.map_width = int(info["width"])
			shape.map_depth = int(info["depth"])
			shape.map_data = info["heights"]
			var body: StaticBody3D = StaticBody3D.new()
			body.name = "TerrainCollision_%d_%d" % [ix, iz]
			var cs: CollisionShape3D = CollisionShape3D.new()
			cs.shape = shape
			var origin: Vector3 = info["origin"]
			cs.position = Vector3(origin.x + chunk_m * 0.5, 0.0, origin.z + chunk_m * 0.5)
			cs.scale = Vector3(res_m, 1.0, res_m)
			body.add_child(cs)
			parent.add_child(body)
			created += 1
	return created
