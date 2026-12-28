class_name CommandBackdrop
extends Control

## Atmospheric WW1 operations-table backdrop drawn procedurally: faint Ancre
## sector trench map (opposing lines, No Man's Land craters and wire, sunken
## road, landmarks), drafting grid, warm lamp pools, paper grain, emblem and
## compass watermarks, registration marks and a soft vignette. Headless-safe;
## low-rate lamp flicker is skipped in reduced motion.

const GRID_MINOR := 52.0
const GRID_MAJOR := 208.0
const GRAIN_COUNT := 170
const MOTION_TICK := 0.16

const FIELD_PATCHES: Array = [
	[Vector2(0.08, 0.06), Vector2(0.30, 0.04), Vector2(0.33, 0.20), Vector2(0.10, 0.23)],
	[Vector2(0.40, 0.08), Vector2(0.64, 0.06), Vector2(0.62, 0.22), Vector2(0.38, 0.20)],
	[Vector2(0.72, 0.05), Vector2(0.96, 0.09), Vector2(0.93, 0.24), Vector2(0.70, 0.21)],
	[Vector2(0.08, 0.77), Vector2(0.32, 0.74), Vector2(0.36, 0.94), Vector2(0.10, 0.97)],
	[Vector2(0.44, 0.79), Vector2(0.68, 0.76), Vector2(0.70, 0.95), Vector2(0.42, 0.97)],
	[Vector2(0.77, 0.80), Vector2(0.96, 0.78), Vector2(0.95, 0.95), Vector2(0.75, 0.97)],
]

var _motion_tick := 0.0
var _phase := 0.35
var _flicker := 1.0
var _motion_enabled := false


func _ready() -> void:
	name = "BackdropArt"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_motion_enabled = DisplayServer.get_name() != "headless" and not UITheme.reduced_motion_active()
	set_process(_motion_enabled)
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _process(delta: float) -> void:
	if not _motion_enabled:
		return
	_motion_tick += delta
	if _motion_tick < MOTION_TICK:
		return
	_motion_tick = 0.0
	_phase += MOTION_TICK
	var target := 0.935 + 0.045 * sin(_phase * 2.7) + 0.020 * sin(_phase * 7.3 + 1.1)
	if absf(target - _flicker) > 0.004:
		_flicker = target
		queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 0.0 or h <= 0.0:
		return
	_draw_sector_table(w, h)
	_draw_grid(w, h)
	_draw_lighting(w, h)
	_draw_grain(w, h)
	_draw_dust(w, h)
	_draw_registration_marks(w, h)
	_draw_compass_watermark(w, h)
	_draw_emblem_watermark(w, h)
	_draw_vignette(w, h)


func _pt(w: float, h: float, normalized: Vector2) -> Vector2:
	return Vector2(normalized.x * w, normalized.y * h)


func _map_points(w: float, h: float, points: Array, scale_factor: float = 1.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for raw in points:
		var p: Vector2 = raw
		out.append(_pt(w, h, Vector2(0.12 + p.x * 0.84 * scale_factor, 0.06 + p.y * 0.88 * scale_factor)))
	return out


func _draw_sector_table(w: float, h: float) -> void:
	# Field patches and faint contour arcs across the Ancre sector.
	for raw_patch in FIELD_PATCHES:
		var patch := PackedVector2Array()
		for raw_point in raw_patch:
			var p: Vector2 = raw_point
			patch.append(_pt(w, h, Vector2(0.10 + p.x * 0.84, 0.06 + p.y * 0.88)))
		draw_colored_polygon(patch, Color(0.30, 0.33, 0.21, 0.055))
		var outline := PackedVector2Array()
		outline.append_array(patch)
		outline.append(patch[0])
		draw_polyline(outline, Color(0.68, 0.64, 0.40, 0.075), 1.0, true)
	for i in range(8):
		var center := _pt(w, h, Vector2(0.18 + float(i % 4) * 0.21, 0.16 + float(i / 4) * 0.58))
		var radius := minf(w, h) * (0.05 + float(i % 3) * 0.02)
		draw_arc(center, radius, PI * 0.10, PI * 1.10, 18, Color(0.74, 0.68, 0.44, 0.075), 1.0, true)
		draw_arc(center, radius * 1.55, PI * 0.20, PI * 1.0, 20, Color(0.74, 0.68, 0.44, 0.045), 1.0, true)

	# No Man's Land shading band.
	var nml_top := 0.06 + StrategicMapRules.NO_MANS_LAND_TOP_Y * 0.88
	var nml_bottom := 0.06 + StrategicMapRules.NO_MANS_LAND_BOTTOM_Y * 0.88
	draw_rect(
		Rect2(w * 0.10, h * nml_top, w * 0.84, h * (nml_bottom - nml_top)),
		Color(0.22, 0.21, 0.14, 0.075),
		true
	)
	var hatch := Color(0.60, 0.52, 0.34, 0.045)
	for i in range(18):
		var hy := h * (nml_top + 0.015 + float(i) * (nml_bottom - nml_top - 0.02) / 18.0)
		draw_line(Vector2(w * 0.12, hy), Vector2(w * 0.92, hy), hatch, 1.0)

	# Sunken road.
	var road := _map_points(w, h, StrategicMapRules.SUNKEN_ROAD)
	if road.size() >= 2:
		draw_polyline(road, Color(0.0, 0.0, 0.0, 0.10), 4.0, true)
		draw_polyline(road, Color(0.68, 0.58, 0.36, 0.10), 1.6, true)

	# Front lines and support trenches.
	_draw_backdrop_line(w, h, StrategicMapRules.GERMAN_SUPPORT_LINE, Color(0.60, 0.66, 0.62, 0.10), 1.2, true)
	_draw_backdrop_line(w, h, StrategicMapRules.BRITISH_SUPPORT_LINE, Color(0.82, 0.70, 0.42, 0.10), 1.2, true)
	_draw_backdrop_line(w, h, StrategicMapRules.GERMAN_FRONT_LINE, Color(0.62, 0.70, 0.66, 0.20), 2.2, false)
	_draw_backdrop_line(w, h, StrategicMapRules.BRITISH_FRONT_LINE, Color(0.86, 0.72, 0.40, 0.22), 2.2, false)
	for raw_comm in StrategicMapRules.COMMUNICATION_TRENCHES:
		_draw_backdrop_line(w, h, raw_comm as Array, Color(0.72, 0.66, 0.46, 0.10), 1.2, true)
	for raw_wire in StrategicMapRules.WIRE_BELTS:
		_draw_backdrop_line(w, h, raw_wire as Array, Color(0.74, 0.70, 0.52, 0.12), 1.0, true)

	# Crater belt dots.
	for raw_crater in StrategicMapRules.CRATER_MARKS:
		var c: Vector2 = raw_crater
		var pos := _pt(w, h, Vector2(0.12 + c.x * 0.84, 0.06 + c.y * 0.88))
		draw_circle(pos, 2.2, Color(0.02, 0.03, 0.02, 0.18))
		draw_arc(pos, 2.6, 0.0, TAU, 10, Color(0.64, 0.58, 0.40, 0.11), 1.0, true)

	# Sector landmarks as quiet marks.
	for raw_landmark in StrategicMapRules.SECTOR_LANDMARKS:
		var landmark: Dictionary = raw_landmark
		var pos := _pt(w, h, Vector2(0.12 + float(landmark.get("x", 0.5)) * 0.84, 0.06 + float(landmark.get("y", 0.5)) * 0.88))
		var tone := Color(0.82, 0.72, 0.44, 0.12)
		match str(landmark.get("kind", "")):
			"crater":
				draw_set_transform(pos, 0.0, Vector2(1.5, 0.75))
				draw_circle(Vector2.ZERO, 6.0, Color(0.12, 0.24, 0.28, 0.16))
				draw_arc(Vector2.ZERO, 6.0, 0.0, TAU, 16, Color(0.48, 0.66, 0.70, 0.18), 1.0, true)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			"pillbox":
				draw_rect(Rect2(pos.x - 4.0, pos.y - 3.0, 8.0, 6.0), tone, true)
			"ruin", "mill":
				draw_rect(Rect2(pos.x - 5.0, pos.y - 1.0, 10.0, 4.0), Color(tone.r, tone.g, tone.b, 0.09), true)
				draw_line(pos + Vector2(-5.0, -4.0), pos + Vector2(5.0, 2.0), tone, 1.0, true)
			"aid_post":
				draw_rect(Rect2(pos.x - 4.0, pos.y - 3.0, 8.0, 6.0), tone, true)
				draw_line(pos + Vector2(0.0, -2.0), pos + Vector2(0.0, 2.0), Color(0.86, 0.36, 0.30, 0.26), 1.2, true)
				draw_line(pos + Vector2(-2.0, 0.0), pos + Vector2(2.0, 0.0), Color(0.86, 0.36, 0.30, 0.26), 1.2, true)
			_:
				draw_circle(pos, 2.0, tone)


func _draw_backdrop_line(w: float, h: float, points: Array, color: Color, width: float, dashed: bool) -> void:
	var line := _map_points(w, h, points)
	if line.size() < 2:
		return
	if not dashed:
		draw_polyline(line, color, width, true)
		return
	for i in range(line.size() - 1):
		var a := line[i]
		var b := line[i + 1]
		var length := a.distance_to(b)
		var dir := (b - a) / maxf(length, 0.001)
		var traveled := 0.0
		while traveled < length:
			var seg_end := minf(traveled + 8.0, length)
			draw_line(a + dir * traveled, a + dir * seg_end, color, width, true)
			traveled += 14.0


func _draw_grid(w: float, h: float) -> void:
	var minor := Color(0.62, 0.60, 0.44, 0.028)
	var major := Color(0.68, 0.60, 0.40, 0.060)
	var x := GRID_MINOR
	while x < w:
		var major_line := int(round(x / GRID_MAJOR)) * int(GRID_MAJOR) == int(round(x))
		draw_line(Vector2(x, 0.0), Vector2(x, h), major if major_line else minor, 1.0)
		x += GRID_MINOR
	var y := GRID_MINOR
	while y < h:
		var major_line_y := int(round(y / GRID_MAJOR)) * int(GRID_MAJOR) == int(round(y))
		draw_line(Vector2(0.0, y), Vector2(w, y), major if major_line_y else minor, 1.0)
		y += GRID_MINOR
	var hatch := Color(0.74, 0.66, 0.42, 0.032)
	for i in range(10):
		var offset := float(i) * 18.0
		draw_line(Vector2(0.0, h - offset), Vector2(offset * 1.6, h), hatch, 1.0)
		draw_line(Vector2(w - offset * 1.6, h), Vector2(w, h - offset), hatch, 1.0)


func _soft_pool(center: Vector2, radius: float, color: Color, strength: float) -> void:
	var steps := 12
	for i in range(steps):
		var t := float(i + 1) / float(steps)
		var r := radius * t
		var alpha := strength * (1.0 - t * 0.72) / float(steps) * 2.2
		draw_circle(center, r, Color(color.r, color.g, color.b, alpha))


func _draw_lighting(w: float, h: float) -> void:
	var flicker := _flicker if _motion_enabled else 1.0
	_soft_pool(Vector2(w * 0.20, h * 0.04), minf(w, h) * 0.76, Color(0.96, 0.76, 0.40), 0.13 * flicker)
	_soft_pool(Vector2(w * 0.82, h * 0.10), minf(w, h) * 0.56, Color(0.92, 0.70, 0.36), 0.085 * flicker)
	# Cool overcast window shaft raking down the left side.
	var shaft := PackedVector2Array([
		Vector2(w * 0.02, 0.0), Vector2(w * 0.20, 0.0),
		Vector2(w * 0.34, h), Vector2(w * 0.10, h),
	])
	draw_colored_polygon(shaft, Color(0.52, 0.66, 0.72, 0.028))
	# Warm lamp fixture glints.
	var glint := Vector2(w * 0.20, h * 0.045)
	draw_circle(glint, 5.0, Color(1.0, 0.86, 0.54, 0.20 * flicker))
	draw_arc(glint, 13.0, 0.0, TAU, 20, Color(0.98, 0.80, 0.44, 0.16 * flicker), 1.2, true)
	var glint2 := Vector2(w * 0.82, h * 0.105)
	draw_circle(glint2, 4.0, Color(1.0, 0.84, 0.50, 0.16 * flicker))
	draw_arc(glint2, 11.0, 0.0, TAU, 18, Color(0.98, 0.78, 0.42, 0.12 * flicker), 1.1, true)


func _hash_unit(index: int, salt: int) -> float:
	var value := (index * 73856093) ^ (salt * 19349663)
	value = (value ^ (value >> 13)) * 1274126177
	value = value ^ (value >> 16)
	return float(value & 0xFFFF) / 65535.0


func _draw_grain(w: float, h: float) -> void:
	for i in range(GRAIN_COUNT):
		var px := _hash_unit(i, 11) * w
		var py := _hash_unit(i, 29) * h
		var light := i % 3 != 0
		var alpha := 0.010 + 0.024 * _hash_unit(i, 47)
		var color := Color(0.86, 0.82, 0.66, alpha) if light else Color(0.0, 0.0, 0.0, alpha * 1.5)
		draw_circle(Vector2(px, py), 0.9 + _hash_unit(i, 71) * 1.4, color)
	for i in range(14):
		var sx := _hash_unit(i, 101) * w
		var sy := _hash_unit(i, 131) * h
		var length := 16.0 + _hash_unit(i, 151) * 54.0
		var slope := (_hash_unit(i, 173) - 0.5) * 0.35
		draw_line(Vector2(sx, sy), Vector2(sx + length, sy + length * slope), Color(0.86, 0.80, 0.60, 0.020), 1.0)


func _draw_dust(w: float, h: float) -> void:
	var phase := _phase if _motion_enabled else 0.4
	for i in range(7):
		var bx := (_hash_unit(i, 911) + sin(phase * 0.21 + float(i)) * 0.012) * w
		var by := (_hash_unit(i, 937) - fmod(phase * 0.006 * (0.5 + _hash_unit(i, 953)), 1.0))
		if by < 0.0:
			by += 1.0
		var py := by * h
		var alpha := 0.028 + 0.026 * _hash_unit(i, 971)
		draw_circle(Vector2(bx, py), 1.2 + _hash_unit(i, 991) * 1.2, Color(0.98, 0.86, 0.58, alpha))


func _draw_registration_marks(w: float, h: float) -> void:
	var brass := Color(0.80, 0.68, 0.38, 0.16)
	var inset := 22.0
	var arm := 16.0
	var corners := [
		Vector2(inset, inset),
		Vector2(w - inset, inset),
		Vector2(inset, h - inset),
		Vector2(w - inset, h - inset),
	]
	for corner in corners:
		var p: Vector2 = corner
		var dx := arm if p.x < w * 0.5 else -arm
		var dy := arm if p.y < h * 0.5 else -arm
		draw_line(p, p + Vector2(dx, 0.0), brass, 1.0)
		draw_line(p, p + Vector2(0.0, dy), brass, 1.0)
	var center_x := w * 0.5
	for i in range(-8, 9):
		var tick_x := center_x + float(i) * 14.0
		var tick_h := 6.0 if i % 3 != 0 else 11.0
		draw_line(Vector2(tick_x, 7.0), Vector2(tick_x, 7.0 + tick_h), brass, 1.0)
	var side_ruler := Color(0.80, 0.68, 0.38, 0.10)
	for i in range(15):
		var tick_y := h * 0.5 + float(i - 7) * 18.0
		var tick_w := 5.0 if i % 3 != 0 else 9.0
		draw_line(Vector2(7.0, tick_y), Vector2(7.0 + tick_w, tick_y), side_ruler, 1.0)
		draw_line(Vector2(w - 7.0, tick_y), Vector2(w - 7.0 - tick_w, tick_y), side_ruler, 1.0)


func _draw_compass_watermark(w: float, h: float) -> void:
	var center := Vector2(w * 0.855, h * 0.56)
	var radius := minf(w, h) * 0.27
	var brass := Color(0.82, 0.70, 0.40, 0.055)
	draw_circle(center, radius * 1.03, Color(0.74, 0.64, 0.38, 0.018))
	draw_arc(center, radius, 0.0, TAU, 72, brass, 1.5, true)
	draw_arc(center, radius * 0.86, 0.0, TAU, 60, brass, 1.0, true)
	draw_arc(center, radius * 0.42, 0.0, TAU, 40, brass, 1.0, true)
	for i in range(32):
		var angle := float(i) * TAU / 32.0
		var outer := center + Vector2(cos(angle), sin(angle)) * radius
		var inner_r := radius * (0.78 if i % 4 == 0 else 0.83)
		var inner := center + Vector2(cos(angle), sin(angle)) * inner_r
		draw_line(inner, outer, brass, 1.0)
	for i in range(4):
		var angle := float(i) * TAU / 4.0 + PI * 0.25
		var tip := center + Vector2(cos(angle), sin(angle)) * radius * 0.74
		var left := center + Vector2(cos(angle + 0.38), sin(angle + 0.38)) * radius * 0.24
		var right := center + Vector2(cos(angle - 0.38), sin(angle - 0.38)) * radius * 0.24
		draw_colored_polygon(PackedVector2Array([tip, left, right]), brass)
		draw_line(center, center + Vector2(cos(angle), sin(angle)) * radius * 0.84, brass, 1.0)
	draw_line(center + Vector2(-radius * 0.32, 0.0), center + Vector2(radius * 0.32, 0.0), brass, 1.0)
	draw_line(center + Vector2(0.0, -radius * 0.32), center + Vector2(0.0, radius * 0.32), brass, 1.0)


func _draw_emblem_watermark(w: float, h: float) -> void:
	var center := Vector2(w * 0.155, h * 0.78)
	var radius := minf(w, h) * 0.17
	var faint := Color(0.86, 0.74, 0.44, 0.050)
	var fainter := Color(0.86, 0.74, 0.44, 0.030)
	draw_arc(center, radius, 0.0, TAU, 56, faint, 1.4, true)
	draw_arc(center, radius * 0.78, 0.0, TAU, 44, fainter, 1.0, true)
	for i in range(8):
		var angle := float(i) * TAU / 8.0
		var tip := center + Vector2(cos(angle), sin(angle)) * radius * 0.92
		var left := center + Vector2(cos(angle + 0.55), sin(angle + 0.55)) * radius * 0.18
		var right := center + Vector2(cos(angle - 0.55), sin(angle - 0.55)) * radius * 0.18
		draw_colored_polygon(PackedVector2Array([tip, left, right]), faint if i % 2 == 0 else fainter)
	draw_circle(center, radius * 0.09, faint)
	var diamond := PackedVector2Array([
		center + Vector2(0.0, -radius * 0.34),
		center + Vector2(radius * 0.34, 0.0),
		center + Vector2(0.0, radius * 0.34),
		center + Vector2(-radius * 0.34, 0.0),
		center + Vector2(0.0, -radius * 0.34),
	])
	draw_polyline(diamond, faint, 1.3, true)


func _draw_vignette(w: float, h: float) -> void:
	for i in range(6):
		var inset := float(i) * 30.0
		var alpha := 0.040 * (1.0 - float(i) * 0.13)
		var rect := Rect2(inset, inset, w - inset * 2.0, h - inset * 2.0)
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			continue
		draw_rect(rect, Color(0.0, 0.0, 0.0, alpha), false, 30.0)
	for i in range(5):
		var strength := 0.030 * float(5 - i)
		draw_rect(Rect2(0.0, 0.0, w, 16.0), Color(0.0, 0.0, 0.0, strength), true)
		draw_rect(Rect2(0.0, h - 16.0, w, 16.0), Color(0.0, 0.0, 0.0, strength), true)
		draw_rect(Rect2(0.0, 0.0, 16.0, h), Color(0.0, 0.0, 0.0, strength), true)
		draw_rect(Rect2(w - 16.0, 0.0, 16.0, h), Color(0.0, 0.0, 0.0, strength), true)
	var corner := minf(w, h) * 0.20
	for raw in [
		[Vector2(0.0, 0.0), Vector2(corner, 0.0), Vector2(0.0, corner)],
		[Vector2(w, 0.0), Vector2(w - corner, 0.0), Vector2(w, corner)],
		[Vector2(0.0, h), Vector2(corner, h), Vector2(0.0, h - corner)],
		[Vector2(w, h), Vector2(w - corner, h), Vector2(w, h - corner)],
	]:
		var tri: Array = raw
		draw_colored_polygon(PackedVector2Array([tri[0], tri[1], tri[2]]), Color(0.0, 0.0, 0.0, 0.16))
