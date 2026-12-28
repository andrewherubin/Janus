class_name PaperStyle
extends RefCounted

## Procedural material styles for the atmospheric UI: aged parchment field
## sheets, dark oilcloth/board, operations map paper and memorial plaques.
## Textures are generated once into a 9-slice ImageTexture cache (torn edges,
## stains, fibers, shadow) and drawn through StyleBoxTexture; no external
## assets or Markdown/copy. Headless-safe.

const TEXTURE_SIZE := 192
const EDGE_MARGIN := 22

const PALETTES: Dictionary = {
	"paper": {
		"base": Color(0.800, 0.756, 0.628, 1.0),
		"light": Color(0.875, 0.835, 0.720, 1.0),
		"dark": Color(0.555, 0.490, 0.345, 1.0),
		"stain": Color(0.320, 0.245, 0.130, 1.0),
		"line": Color(0.170, 0.150, 0.100, 1.0),
	},
	"ruled": {
		"base": Color(0.800, 0.756, 0.628, 1.0),
		"light": Color(0.875, 0.835, 0.720, 1.0),
		"dark": Color(0.555, 0.490, 0.345, 1.0),
		"stain": Color(0.320, 0.245, 0.130, 1.0),
		"line": Color(0.170, 0.150, 0.100, 1.0),
	},
	"map": {
		"base": Color(0.735, 0.675, 0.520, 1.0),
		"light": Color(0.825, 0.770, 0.615, 1.0),
		"dark": Color(0.455, 0.390, 0.260, 1.0),
		"stain": Color(0.300, 0.220, 0.110, 1.0),
		"line": Color(0.150, 0.135, 0.090, 1.0),
	},
	"board": {
		"base": Color(0.078, 0.090, 0.072, 0.955),
		"light": Color(0.125, 0.140, 0.112, 1.0),
		"dark": Color(0.038, 0.046, 0.036, 1.0),
		"stain": Color(0.015, 0.018, 0.014, 1.0),
		"line": Color(0.630, 0.535, 0.315, 1.0),
	},
	"ledger": {
		"base": Color(0.105, 0.095, 0.068, 0.965),
		"light": Color(0.170, 0.148, 0.098, 1.0),
		"dark": Color(0.045, 0.040, 0.028, 1.0),
		"stain": Color(0.020, 0.018, 0.012, 1.0),
		"line": Color(0.680, 0.575, 0.345, 1.0),
	},
	"plaque": {
		"base": Color(0.100, 0.106, 0.090, 0.975),
		"light": Color(0.185, 0.178, 0.130, 1.0),
		"dark": Color(0.040, 0.045, 0.038, 1.0),
		"stain": Color(0.012, 0.014, 0.012, 1.0),
		"line": Color(0.760, 0.625, 0.345, 1.0),
	},
}

static var _style_cache: Dictionary = {}
static var _texture_cache: Dictionary = {}


static func _hash(x: int, y: int, salt: int = 0) -> float:
	var v := (x * 73856093) ^ (y * 19349663) ^ (salt * 83492791)
	v = (v ^ (v >> 13)) * 1274126177
	v = v ^ (v >> 16)
	return float(v & 0xFFFF) / 65535.0


static func _smooth_noise(u: float, v: float, scale: float, salt: int) -> float:
	var x := u * scale
	var y := v * scale
	var x0 := int(floor(x))
	var y0 := int(floor(y))
	var fx := x - float(x0)
	var fy := y - float(y0)
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var a := _hash(x0, y0, salt)
	var b := _hash(x0 + 1, y0, salt)
	var c := _hash(x0, y0 + 1, salt)
	var d := _hash(x0 + 1, y0 + 1, salt)
	return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fy)


static func _make_texture(kind: String) -> ImageTexture:
	var key := kind if PALETTES.has(kind) else "paper"
	var pal: Dictionary = PALETTES[key]
	var base: Color = pal["base"]
	var light: Color = pal["light"]
	var dark: Color = pal["dark"]
	var stain: Color = pal["stain"]
	var line: Color = pal["line"]
	var size := TEXTURE_SIZE
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var is_dark := key in ["board", "ledger", "plaque"]
	var ruled_mode := key == "ruled"
	for y in range(size):
		for x in range(size):
			var u := float(x) / float(size - 1)
			var v := float(y) / float(size - 1)
			# Torn/deckled inner edge with soft alpha falloff and baked shadow.
			var torn_l := 3.2 + (_hash(0, y / 5, 43) * 2.2) + sin(float(y) * 0.09) * 0.8
			var torn_r := 3.2 + (_hash(1, y / 5, 47) * 2.2) + sin(float(y) * 0.08 + 1.7) * 0.8
			var torn_t := 3.2 + (_hash(2, x / 5, 53) * 2.0) + sin(float(x) * 0.09 + 0.6) * 0.7
			var torn_b := 3.2 + (_hash(3, x / 5, 59) * 2.2) + sin(float(x) * 0.10 + 2.3) * 0.8
			var edge_l := torn_l
			var edge_r := float(size - 1) - torn_r
			var edge_t := torn_t
			var edge_b := float(size - 1) - torn_b
			var dx := minf(float(x) - edge_l, edge_r - float(x))
			var dy := minf(float(y) - edge_t, edge_b - float(y))
			var inside := minf(dx, dy)
			var coverage := clampf((inside + 1.2) / 2.6, 0.0, 1.0)
			var shadow := 0.0
			if inside < 0.0:
				# Soft baked drop shadow just outside the deckled edge.
				var dist := -inside
				var offset_y := (v - 0.5) * 3.0
				shadow = clampf(1.0 - (dist + maxf(offset_y, 0.0) * 0.8) / 6.0, 0.0, 1.0) * 0.26
			if coverage <= 0.0 and shadow <= 0.0:
				image.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
				continue
			# Interior paper/material texture.
			var low := _smooth_noise(u, v, 3.2, 7) * 0.62 + _smooth_noise(u, v, 7.5, 13) * 0.38
			var fiber := _smooth_noise(u * 1.0, v * 3.4, 19.0, 23) * 0.55 + _smooth_noise(u * 2.8, v * 1.0, 24.0, 29) * 0.45
			var col := base.lerp(light if low > 0.52 else dark, absf(low - 0.52) * 0.62)
			col = col.lerp(dark if is_dark else light, (fiber - 0.5) * 0.10)
			# Age stains and edge burns.
			var stain_field := _smooth_noise(u, v, 2.3, 71) * _smooth_noise(u + 0.31, v + 0.17, 4.1, 83)
			col = col.lerp(stain, clampf((stain_field - 0.40) * 0.62, 0.0, 0.15))
			var edge_burn := clampf(1.0 - minf(minf(u, 1.0 - u) * 5.2, minf(v, 1.0 - v) * 4.8), 0.0, 1.0)
			col = col.lerp(dark, edge_burn * (0.20 if not is_dark else 0.32))
			if ruled_mode:
				var line_phase := fposmod(v * 17.0, 1.0)
				if line_phase > 0.948 or line_phase < 0.020:
					col = col.lerp(Color(0.22, 0.18, 0.11, 1.0), 0.14)
				if absf(u - 0.13) < 0.005:
					col = col.lerp(Color(0.45, 0.18, 0.12, 1.0), 0.20)
			if key == "map":
				var grid: float = 0.0
				if absf(fposmod(u * 6.0, 1.0) - 0.5) > 0.494 or absf(fposmod(v * 6.0, 1.0) - 0.5) > 0.494:
					grid = 1.0
				var contour := absf(fposmod((low + _smooth_noise(u, v, 5.0, 97)) * 5.0, 1.0) - 0.5)
				if contour > 0.472:
					grid = maxf(grid, 0.55)
				col = col.lerp(line, grid * 0.22)
			if key in ["board", "ledger", "plaque"]:
				var seam := absf(v - 0.5)
				if seam < 0.008:
					col = col.lerp(dark, 0.35)
				if key == "plaque":
					var border := maxf(maxf(absf(u - 0.5), absf(v - 0.5)), 0.0)
					if border > 0.468 and border < 0.482:
						col = col.lerp(line, 0.55)
				var grain := _smooth_noise(u * 0.9, v * 7.0, 26.0, 101)
				col = col.lerp(light, clampf((grain - 0.55) * 0.40, 0.0, 0.18))
			# Fine grain.
			col = col.lightened((_hash(x, y, 113) - 0.5) * 0.045) if not is_dark else col.lightened((_hash(x, y, 127) - 0.5) * 0.035)
			var out_alpha := coverage * (1.0 if is_dark else 0.985)
			var out_rgb := col.lerp(Color(0.0, 0.0, 0.0, 1.0), shadow)
			image.set_pixel(x, y, Color(out_rgb.r, out_rgb.g, out_rgb.b, maxf(out_alpha, shadow)))
	var tex := ImageTexture.create_from_image(image)
	_texture_cache[key] = tex
	return tex


static func texture(kind: String = "paper") -> ImageTexture:
	var key := kind if PALETTES.has(kind) else "paper"
	if _texture_cache.has(key):
		return _texture_cache[key] as ImageTexture
	return _make_texture(key)


static func stylebox(kind: String = "paper", content_margin: int = 18) -> StyleBoxTexture:
	var key := kind if PALETTES.has(kind) else "paper"
	var cache_key := "%s:%d" % [key, content_margin]
	if _style_cache.has(cache_key):
		return _style_cache[cache_key] as StyleBoxTexture
	var box := StyleBoxTexture.new()
	box.texture = texture(key)
	box.texture_margin_left = float(EDGE_MARGIN)
	box.texture_margin_right = float(EDGE_MARGIN)
	box.texture_margin_top = float(EDGE_MARGIN)
	box.texture_margin_bottom = float(EDGE_MARGIN)
	box.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	box.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	box.content_margin_left = float(content_margin)
	box.content_margin_right = float(content_margin)
	box.content_margin_top = float(content_margin)
	box.content_margin_bottom = float(content_margin)
	_style_cache[cache_key] = box
	return box


static func clear_cache() -> void:
	_style_cache.clear()
	_texture_cache.clear()
