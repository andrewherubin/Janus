class_name CommandBackdrop
extends Control

## Layered command-post backdrop drawn procedurally (grid, paper grain,
## registration marks, compass watermark and vignette). Headless-safe.

const GRID_MINOR := 48.0
const GRID_MAJOR := 192.0
const GRAIN_COUNT := 150
const VIGNETTE_STEPS := 7


func _ready() -> void:
	name = "BackdropArt"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 0.0 or h <= 0.0:
		return
	_draw_grid(w, h)
	_draw_grain(w, h)
	_draw_registration_marks(w, h)
	_draw_compass_watermark(w, h)
	_draw_vignette(w, h)


func _draw_grid(w: float, h: float) -> void:
	var minor := Color(0.62, 0.60, 0.44, 0.032)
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
	# Faint diagonal hatching in the two lower corners.
	var hatch := Color(0.74, 0.66, 0.42, 0.035)
	for i in range(9):
		var offset := float(i) * 18.0
		draw_line(Vector2(0.0, h - offset), Vector2(offset * 1.6, h), hatch, 1.0)
		draw_line(Vector2(w - offset * 1.6, h), Vector2(w, h - offset), hatch, 1.0)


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
		var alpha := 0.012 + 0.026 * _hash_unit(i, 47)
		var color := Color(0.86, 0.82, 0.66, alpha) if light else Color(0.0, 0.0, 0.0, alpha * 1.4)
		draw_circle(Vector2(px, py), 1.1 + _hash_unit(i, 71) * 1.2, color)


func _draw_registration_marks(w: float, h: float) -> void:
	var brass := Color(0.80, 0.68, 0.38, 0.16)
	var inset := 26.0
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
	# Top-centre ruler ticks.
	var center_x := w * 0.5
	for i in range(-6, 7):
		var tick_x := center_x + float(i) * 14.0
		var tick_h := 6.0 if i % 3 != 0 else 10.0
		draw_line(Vector2(tick_x, 8.0), Vector2(tick_x, 8.0 + tick_h), brass, 1.0)


func _draw_compass_watermark(w: float, h: float) -> void:
	var center := Vector2(w * 0.86, h * 0.54)
	var radius := minf(w, h) * 0.23
	var brass := Color(0.82, 0.70, 0.40, 0.055)
	draw_arc(center, radius, 0.0, TAU, 72, brass, 1.5)
	draw_arc(center, radius * 0.86, 0.0, TAU, 60, brass, 1.0)
	draw_arc(center, radius * 0.42, 0.0, TAU, 40, brass, 1.0)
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


func _draw_vignette(w: float, h: float) -> void:
	for i in range(VIGNETTE_STEPS):
		var t := float(i + 1) / float(VIGNETTE_STEPS)
		var alpha := 0.030 * (1.0 - t * 0.55)
		var inset := float(i) * 26.0
		var rect := Rect2(inset, inset, w - inset * 2.0, h - inset * 2.0)
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			continue
		draw_rect(rect, Color(0.0, 0.0, 0.0, alpha), false, 26.0)
	# Soft darkening bands along top and bottom edges.
	for i in range(4):
		var strength := 0.022 * float(4 - i)
		draw_rect(Rect2(0.0, 0.0, w, 14.0), Color(0.0, 0.0, 0.0, strength), true)
		draw_rect(Rect2(0.0, h - 14.0, w, 14.0), Color(0.0, 0.0, 0.0, strength), true)
		draw_rect(Rect2(0.0, 0.0, 14.0, h), Color(0.0, 0.0, 0.0, strength), true)
		draw_rect(Rect2(w - 14.0, 0.0, 14.0, h), Color(0.0, 0.0, 0.0, strength), true)
