extends SceneTree

const ATLAS_SIZE := 2048
const CELL := 1024
const BORDER := 16
const CORE := CELL - BORDER * 2

var _fetched: Dictionary = {}


func _init() -> void:
	var args := _parse_args()
	var cache := String(args.get("cache", ""))
	var out_dir := String(args.get("out", ""))
	if cache == "" or out_dir == "":
		push_error("usage: --cache=<dir> --out=<dir> [--preview=<dir>]")
		quit(2)
		return
	var spec_path := "res://tools/ww1_art/terrain_sources.json"
	var spec = JSON.parse_string(FileAccess.get_file_as_string(spec_path))
	if typeof(spec) != TYPE_DICTIONARY:
		push_error("cannot parse %s" % spec_path)
		quit(2)
		return
	var report_path := cache.path_join("fetch_report.json")
	var report = JSON.parse_string(FileAccess.get_file_as_string(report_path))
	if typeof(report) != TYPE_DICTIONARY:
		push_error("cannot parse %s" % report_path)
		quit(2)
		return
	_fetched = report["layers"]
	DirAccess.make_dir_recursive_absolute(out_dir)

	var started := Time.get_ticks_msec()
	var hero_layers: Array = []
	var sec_layers: Array = []
	for layer in spec["layers"]:
		if layer["role"] == "hero":
			hero_layers.append(layer)
		else:
			sec_layers.append(layer)
	hero_layers.sort_custom(func(a, b): return int(a["slot"]) < int(b["slot"]))
	sec_layers.sort_custom(func(a, b): return int(a["slot"]) < int(b["slot"]))

	var hero_albedo := Image.create(ATLAS_SIZE, ATLAS_SIZE, false, Image.FORMAT_RGBA8)
	var hero_normal := Image.create(ATLAS_SIZE, ATLAS_SIZE, false, Image.FORMAT_RGBA8)
	for layer in hero_layers:
		var slot := int(layer["slot"])
		var files: Dictionary = _fetched[layer["id"]]["files"]
		var albedo := _load_core(String(files["albedo"]["path"]))
		var normal := _load_core(String(files["normal"]["path"]))
		var height := _load_core(String(files["height"]["path"]))
		var rough := Image.new()
		var ao := Image.new()
		if files.has("arm"):
			var arm := _load_core(String(files["arm"]["path"]))
			rough = arm
			ao = arm
		else:
			rough = _load_core(String(files["roughness"]["path"]))
			ao = _load_core(String(files["ao"]["path"]))
		var alb_rgba := _combine_rgb_alpha(albedo, rough, false, layer.get("pack_tint", [1.0, 1.0, 1.0]), float(layer.get("pack_desaturate", 0.0)))
		var nrm_rgba := _combine_normal_height_ao(normal, height, ao, files.has("arm"))
		var origin := Vector2i((slot % 2) * CELL, (slot / 2) * CELL)
		hero_albedo.blit_rect(_wrap_cell(alb_rgba), Rect2i(0, 0, CELL, CELL), origin)
		hero_normal.blit_rect(_wrap_cell(nrm_rgba), Rect2i(0, 0, CELL, CELL), origin)
		print("packed hero ", layer["id"], " slot ", slot)

	var sec_albedo := Image.create(ATLAS_SIZE, ATLAS_SIZE, false, Image.FORMAT_RGBA8)
	for layer in sec_layers:
		var slot := int(layer["slot"])
		var files: Dictionary = _fetched[layer["id"]]["files"]
		var albedo := _load_core(String(files["albedo"]["path"]))
		var arm := _load_core(String(files["arm"]["path"]))
		var alb_rgba := _combine_rgb_alpha(albedo, arm, true, layer.get("pack_tint", [1.0, 1.0, 1.0]), float(layer.get("pack_desaturate", 0.0)))
		var origin := Vector2i((slot % 2) * CELL, (slot / 2) * CELL)
		sec_albedo.blit_rect(_wrap_cell(alb_rgba), Rect2i(0, 0, CELL, CELL), origin)
		print("packed secondary ", layer["id"], " slot ", slot)

	var saved := _save_atlas(hero_albedo, out_dir.path_join("hero_albedo_rough.png"))
	saved = _save_atlas(hero_normal, out_dir.path_join("hero_normal_height_ao.png")) and saved
	saved = _save_atlas(sec_albedo, out_dir.path_join("sec_albedo_rough.png")) and saved
	if not saved:
		quit(1)
		return
	var preview_dir := String(args.get("preview", ""))
	if preview_dir != "":
		DirAccess.make_dir_recursive_absolute(preview_dir)
		_write_preview(hero_albedo, preview_dir.path_join("hero_albedo_rough_preview.png"))
		_write_preview(hero_normal, preview_dir.path_join("hero_normal_height_ao_preview.png"))
		_write_preview(sec_albedo, preview_dir.path_join("sec_albedo_rough_preview.png"))
	print("atlas pack complete in ", Time.get_ticks_msec() - started, " ms")
	quit(0)


func _parse_args() -> Dictionary:
	var out := {}
	for raw in OS.get_cmdline_user_args():
		if raw.begins_with("--") and raw.find("=") > 0:
			var idx := raw.find("=")
			out[raw.substr(2, idx - 2)] = raw.substr(idx + 1)
	return out


func _load_core(path: String) -> Image:
	var img := Image.new()
	var err := img.load(path)
	if err != OK:
		push_error("failed to load source %s (%d)" % [path, err])
		return Image.create(CORE, CORE, false, Image.FORMAT_RGBA8)
	img.convert(Image.FORMAT_RGBA8)
	img.resize(CORE, CORE, Image.INTERPOLATE_LANCZOS)
	return img


func _combine_rgb_alpha(rgb: Image, data: Image, bake_ao_from_arm: bool, tint: Array, desat: float) -> Image:
	var size := rgb.get_width()
	var rgb_bytes := rgb.get_data()
	var data_bytes := data.get_data()
	var count := size * size
	var out := PackedByteArray()
	out.resize(count * 4)
	var tint_r := float(tint[0])
	var tint_g := float(tint[1])
	var tint_b := float(tint[2])
	for i in range(count):
		var o := i * 4
		var r := float(rgb_bytes[o])
		var g := float(rgb_bytes[o + 1])
		var b := float(rgb_bytes[o + 2])
		if desat > 0.0:
			var luma := r * 0.299 + g * 0.587 + b * 0.114
			r = lerp(r, luma, desat)
			g = lerp(g, luma, desat)
			b = lerp(b, luma, desat)
		r *= tint_r
		g *= tint_g
		b *= tint_b
		if bake_ao_from_arm:
			var shade := 0.58 + 0.42 * (float(data_bytes[o]) / 255.0)
			r *= shade
			g *= shade
			b *= shade
		out[o] = int(clamp(round(r), 0.0, 255.0))
		out[o + 1] = int(clamp(round(g), 0.0, 255.0))
		out[o + 2] = int(clamp(round(b), 0.0, 255.0))
		out[o + 3] = data_bytes[o + 1]
	return Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, out)


func _combine_normal_height_ao(normal: Image, height: Image, ao: Image, ao_from_arm: bool) -> Image:
	var size := normal.get_width()
	var n_bytes := normal.get_data()
	var h_bytes := height.get_data()
	var a_bytes := ao.get_data()
	var count := size * size
	var h_min := 255
	var h_max := 0
	for i in range(count):
		var v := h_bytes[i * 4]
		if v < h_min:
			h_min = v
		if v > h_max:
			h_max = v
	var span := float(max(h_max - h_min, 1))
	var out := PackedByteArray()
	out.resize(count * 4)
	for i in range(count):
		var o := i * 4
		out[o] = n_bytes[o]
		out[o + 1] = n_bytes[o + 1]
		out[o + 2] = int(clamp(float(h_bytes[o] - h_min) / span * 255.0, 0.0, 255.0))
		out[o + 3] = a_bytes[o] if ao_from_arm else a_bytes[o]
	return Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, out)


func _wrap_cell(core: Image) -> Image:
	var cell := Image.create(CELL, CELL, false, Image.FORMAT_RGBA8)
	cell.blit_rect(core, Rect2i(0, 0, CORE, CORE), Vector2i(BORDER, BORDER))
	cell.blit_rect(core, Rect2i(CORE - BORDER, 0, BORDER, CORE), Vector2i(0, BORDER))
	cell.blit_rect(core, Rect2i(0, 0, BORDER, CORE), Vector2i(BORDER + CORE, BORDER))
	cell.blit_rect(core, Rect2i(0, CORE - BORDER, CORE, BORDER), Vector2i(BORDER, 0))
	cell.blit_rect(core, Rect2i(0, 0, CORE, BORDER), Vector2i(BORDER, BORDER + CORE))
	cell.blit_rect(core, Rect2i(CORE - BORDER, CORE - BORDER, BORDER, BORDER), Vector2i(0, 0))
	cell.blit_rect(core, Rect2i(0, CORE - BORDER, BORDER, BORDER), Vector2i(BORDER + CORE, 0))
	cell.blit_rect(core, Rect2i(CORE - BORDER, 0, BORDER, BORDER), Vector2i(0, BORDER + CORE))
	cell.blit_rect(core, Rect2i(0, 0, BORDER, BORDER), Vector2i(BORDER + CORE, BORDER + CORE))
	return cell


func _save_atlas(atlas: Image, path: String) -> bool:
	var err := atlas.save_png(path)
	if err != OK:
		push_error("failed to save %s (%d)" % [path, err])
		return false
	print("saved ", path)
	return true


func _write_preview(atlas: Image, path: String) -> void:
	var img := atlas.duplicate() as Image
	img.resize(1024, 1024, Image.INTERPOLATE_BILINEAR)
	img.save_png(path)
