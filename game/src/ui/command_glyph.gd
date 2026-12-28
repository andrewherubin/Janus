class_name CommandGlyph
extends Control

## Procedural line/silhouette glyph set for command-shell iconography.
## Drawn in code so screens stay lightweight and headless-safe.

var glyph: String = "diamond"
var glyph_color: Color = Color(0.90, 0.78, 0.45, 1.0)
var line_alpha: float = 0.9


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(24.0, 24.0)
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func set_glyph(name_value: String, color: Color = Color(0.90, 0.78, 0.45, 1.0), alpha: float = 0.9) -> void:
	glyph = name_value
	glyph_color = color
	line_alpha = clampf(alpha, 0.0, 1.0)
	queue_redraw()


func _pt(x: float, y: float) -> Vector2:
	var s := minf(size.x, size.y)
	var origin := Vector2((size.x - s) * 0.5, (size.y - s) * 0.5)
	return origin + Vector2(x, y) * s


func _poly(points: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for raw in points:
		var pair: Array = raw
		out.append(_pt(float(pair[0]), float(pair[1])))
	return out


func _line(a: Array, b: Array, color: Color, width: float) -> void:
	draw_line(_pt(float(a[0]), float(a[1])), _pt(float(b[0]), float(b[1])), color, width, true)


func _outline(points: Array, color: Color, width: float, closed: bool = false) -> void:
	if points.is_empty():
		return
	var packed := _poly(points)
	if closed:
		var closed_points := PackedVector2Array()
		closed_points.append_array(packed)
		closed_points.append(packed[0])
		draw_polyline(closed_points, color, width, true)
	else:
		draw_polyline(packed, color, width, true)


func _fill(points: Array, color: Color) -> void:
	draw_colored_polygon(_poly(points), color)


func _bust(cx: float, color: Color, fill: Color, width: float, scale: float = 1.0) -> void:
	var head_c := _pt(cx, 0.34)
	var head_r := 0.13 * scale * minf(size.x, size.y)
	draw_circle(head_c, head_r, fill)
	draw_arc(head_c, head_r, 0.0, TAU, 24, color, width, true)
	var shoulder := _poly([
		[cx - 0.24 * scale, 0.84],
		[cx - 0.20 * scale, 0.58],
		[cx - 0.10 * scale, 0.50],
		[cx + 0.10 * scale, 0.50],
		[cx + 0.20 * scale, 0.58],
		[cx + 0.24 * scale, 0.84],
	])
	draw_colored_polygon(shoulder, fill)
	var closed := PackedVector2Array()
	closed.append_array(shoulder)
	closed.append(shoulder[0])
	draw_polyline(closed, color, width, true)


func _draw() -> void:
	var s := minf(size.x, size.y)
	if s <= 2.0:
		return
	var main := Color(glyph_color.r, glyph_color.g, glyph_color.b, line_alpha)
	var faint := Color(glyph_color.r, glyph_color.g, glyph_color.b, line_alpha * 0.45)
	var fill := Color(glyph_color.r, glyph_color.g, glyph_color.b, line_alpha * 0.16)
	var w := maxf(1.3, s * 0.075)
	match glyph:
		"deploy", "flag":
			_line([0.32, 0.16], [0.32, 0.86], main, w)
			_fill([[0.34, 0.20], [0.78, 0.34], [0.34, 0.48]], fill)
			_outline([[0.34, 0.20], [0.78, 0.34], [0.34, 0.48]], main, w, true)
			_line([0.16, 0.86], [0.58, 0.86], faint, w * 0.8)
		"mercenaries":
			_bust(0.5, main, fill, w, 1.0)
			_line([0.24, 0.30], [0.76, 0.30], main, w)
			_line([0.38, 0.30], [0.44, 0.18], faint, w * 0.8)
			_line([0.62, 0.30], [0.56, 0.18], faint, w * 0.8)
		"recruit":
			_bust(0.42, main, fill, w, 0.86)
			_line([0.72, 0.28], [0.72, 0.56], main, w)
			_line([0.58, 0.42], [0.86, 0.42], main, w)
		"contracts", "pin":
			var c := _pt(0.5, 0.38)
			var r := 0.19 * s
			draw_circle(c, r, fill)
			draw_arc(c, r, 0.0, TAU, 28, main, w, true)
			_line([0.34, 0.50], [0.5, 0.88], main, w)
			_line([0.66, 0.50], [0.5, 0.88], main, w)
			draw_circle(_pt(0.5, 0.38), 0.065 * s, main)
		"armory", "crate":
			_outline([[0.18, 0.30], [0.82, 0.30], [0.82, 0.82], [0.18, 0.82]], main, w, true)
			_fill([[0.18, 0.30], [0.82, 0.30], [0.82, 0.42], [0.18, 0.42]], fill)
			_line([0.18, 0.44], [0.82, 0.44], faint, w * 0.8)
			_line([0.5, 0.44], [0.5, 0.82], faint, w * 0.8)
			_line([0.34, 0.56], [0.66, 0.56], faint, w * 0.7)
		"multiplayer", "radio":
			draw_circle(_pt(0.34, 0.38), 0.10 * s, fill)
			draw_arc(_pt(0.34, 0.38), 0.10 * s, 0.0, TAU, 20, main, w, true)
			_outline([[0.16, 0.82], [0.20, 0.64], [0.34, 0.56], [0.48, 0.64], [0.52, 0.82]], main, w, false)
			draw_circle(_pt(0.68, 0.38), 0.10 * s, fill)
			draw_arc(_pt(0.68, 0.38), 0.10 * s, 0.0, TAU, 20, main, w, true)
			_outline([[0.54, 0.82], [0.58, 0.64], [0.68, 0.56], [0.80, 0.64], [0.84, 0.82]], main, w, false)
		"signal":
			draw_circle(_pt(0.5, 0.72), 0.09 * s, main)
			_line([0.5, 0.70], [0.5, 0.30], main, w)
			draw_arc(_pt(0.5, 0.66), 0.22 * s, -PI * 0.75, -PI * 0.25, 14, main, w * 0.9, true)
			draw_arc(_pt(0.5, 0.66), 0.36 * s, -PI * 0.75, -PI * 0.25, 18, faint, w * 0.9, true)
		"settings":
			_line([0.18, 0.30], [0.82, 0.30], main, w)
			_line([0.18, 0.50], [0.82, 0.50], main, w)
			_line([0.18, 0.70], [0.82, 0.70], main, w)
			for item in [[0.36, 0.30], [0.64, 0.50], [0.44, 0.70]]:
				draw_circle(_pt(float(item[0]), float(item[1])), 0.075 * s, fill)
				draw_arc(_pt(float(item[0]), float(item[1])), 0.075 * s, 0.0, TAU, 16, main, w * 0.9, true)
		"profile":
			_outline([[0.24, 0.16], [0.62, 0.16], [0.76, 0.30], [0.76, 0.84], [0.24, 0.84]], main, w, true)
			_line([0.62, 0.16], [0.62, 0.30], faint, w * 0.8)
			_line([0.62, 0.30], [0.76, 0.30], faint, w * 0.8)
			_line([0.34, 0.46], [0.66, 0.46], main, w * 0.75)
			_line([0.34, 0.58], [0.66, 0.58], faint, w * 0.75)
			_line([0.34, 0.70], [0.54, 0.70], faint, w * 0.75)
		"manual":
			_outline([[0.14, 0.28], [0.44, 0.24], [0.44, 0.78], [0.14, 0.82]], main, w, true)
			_outline([[0.86, 0.28], [0.56, 0.24], [0.56, 0.78], [0.86, 0.82]], main, w, true)
			_line([0.50, 0.22], [0.50, 0.80], faint, w * 0.8)
			_line([0.22, 0.42], [0.36, 0.40], faint, w * 0.7)
			_line([0.64, 0.40], [0.78, 0.42], faint, w * 0.7)
		"menu":
			_line([0.22, 0.30], [0.78, 0.30], main, w)
			_line([0.22, 0.50], [0.78, 0.50], main, w)
			_line([0.22, 0.70], [0.78, 0.70], main, w)
		"quit", "exit":
			_outline([[0.26, 0.18], [0.56, 0.18], [0.56, 0.82], [0.26, 0.82]], main, w, false)
			_line([0.42, 0.50], [0.80, 0.50], main, w)
			_line([0.66, 0.36], [0.80, 0.50], main, w)
			_line([0.66, 0.64], [0.80, 0.50], main, w)
		"lock":
			_outline([[0.28, 0.46], [0.72, 0.46], [0.72, 0.84], [0.28, 0.84]], main, w, true)
			_fill([[0.28, 0.46], [0.72, 0.46], [0.72, 0.60], [0.28, 0.60]], fill)
			draw_arc(_pt(0.5, 0.46), 0.16 * s, PI, TAU, 18, main, w, true)
			draw_circle(_pt(0.5, 0.64), 0.052 * s, main)
			_line([0.5, 0.66], [0.5, 0.76], main, w * 0.8)
		"unlock":
			_outline([[0.28, 0.46], [0.72, 0.46], [0.72, 0.84], [0.28, 0.84]], main, w, true)
			draw_arc(_pt(0.68, 0.46), 0.16 * s, PI, TAU * 0.86, 16, main, w, true)
			draw_circle(_pt(0.5, 0.64), 0.052 * s, main)
		"check":
			_outline([[0.18, 0.52], [0.40, 0.74], [0.82, 0.24]], main, w * 1.15, false)
		"cross":
			_line([0.24, 0.24], [0.76, 0.76], main, w)
			_line([0.76, 0.24], [0.24, 0.76], main, w)
		"plus":
			_line([0.5, 0.20], [0.5, 0.80], main, w)
			_line([0.20, 0.5], [0.80, 0.5], main, w)
		"minus":
			_line([0.22, 0.5], [0.78, 0.5], main, w)
		"dot":
			draw_circle(_pt(0.5, 0.5), 0.18 * s, main)
		"skull":
			draw_circle(_pt(0.5, 0.40), 0.24 * s, fill)
			draw_arc(_pt(0.5, 0.40), 0.24 * s, 0.0, TAU, 28, main, w, true)
			_fill([[0.36, 0.58], [0.64, 0.58], [0.60, 0.82], [0.40, 0.82]], fill)
			_outline([[0.36, 0.58], [0.64, 0.58], [0.60, 0.82], [0.40, 0.82]], main, w, true)
			draw_circle(_pt(0.40, 0.38), 0.055 * s, main)
			draw_circle(_pt(0.60, 0.38), 0.055 * s, main)
			_line([0.5, 0.46], [0.5, 0.56], main, w * 0.8)
			_line([0.44, 0.72], [0.44, 0.80], faint, w * 0.7)
			_line([0.50, 0.72], [0.50, 0.80], faint, w * 0.7)
			_line([0.56, 0.72], [0.56, 0.80], faint, w * 0.7)
		"target":
			draw_arc(_pt(0.5, 0.5), 0.30 * s, 0.0, TAU, 32, main, w, true)
			draw_arc(_pt(0.5, 0.5), 0.14 * s, 0.0, TAU, 20, faint, w, true)
			_line([0.5, 0.10], [0.5, 0.30], main, w * 0.85)
			_line([0.5, 0.70], [0.5, 0.90], main, w * 0.85)
			_line([0.10, 0.5], [0.30, 0.5], main, w * 0.85)
			_line([0.70, 0.5], [0.90, 0.5], main, w * 0.85)
		"extract":
			_line([0.18, 0.82], [0.82, 0.82], faint, w * 0.85)
			_line([0.5, 0.78], [0.5, 0.26], main, w)
			_line([0.30, 0.46], [0.5, 0.26], main, w)
			_line([0.70, 0.46], [0.5, 0.26], main, w)
		"shield":
			_outline([[0.5, 0.14], [0.78, 0.26], [0.76, 0.58], [0.5, 0.86], [0.24, 0.58], [0.22, 0.26]], main, w, true)
			_outline([[0.34, 0.50], [0.46, 0.62], [0.68, 0.36]], main, w * 0.9, false)
		"weapon":
			_line([0.14, 0.42], [0.86, 0.42], main, w)
			_fill([[0.56, 0.42], [0.86, 0.48], [0.82, 0.62], [0.54, 0.52]], fill)
			_outline([[0.56, 0.42], [0.86, 0.48], [0.82, 0.62], [0.54, 0.52]], main, w, true)
			_line([0.46, 0.42], [0.42, 0.64], main, w * 0.85)
			_line([0.62, 0.54], [0.58, 0.72], main, w * 0.8)
			_line([0.30, 0.42], [0.30, 0.52], faint, w * 0.8)
		"gear", "kit_a":
			_outline([[0.22, 0.36], [0.78, 0.36], [0.82, 0.80], [0.18, 0.80]], main, w, true)
			_fill([[0.22, 0.36], [0.78, 0.36], [0.78, 0.50], [0.22, 0.50]], fill)
			_line([0.26, 0.52], [0.74, 0.52], faint, w * 0.8)
			draw_arc(_pt(0.5, 0.40), 0.16 * s, PI, TAU, 16, main, w * 0.8, true)
			draw_circle(_pt(0.5, 0.62), 0.05 * s, main)
		"kit_b":
			_outline([[0.26, 0.28], [0.74, 0.28], [0.78, 0.84], [0.22, 0.84]], main, w, true)
			_fill([[0.26, 0.28], [0.74, 0.28], [0.74, 0.42], [0.26, 0.42]], fill)
			_line([0.36, 0.28], [0.36, 0.16], faint, w * 0.8)
			_line([0.64, 0.28], [0.64, 0.16], faint, w * 0.8)
			_line([0.26, 0.50], [0.74, 0.50], faint, w * 0.8)
			_outline([[0.34, 0.58], [0.66, 0.58], [0.66, 0.74], [0.34, 0.74]], main, w * 0.75, true)
		"kit_ammo", "ammo":
			for bx in [0.28, 0.44, 0.60]:
				_outline([[bx, 0.74], [bx, 0.38], [bx + 0.08, 0.28], [bx + 0.16, 0.38], [bx + 0.16, 0.74]], main, w * 0.8, true)
				_fill([[bx, 0.74], [bx, 0.38], [bx + 0.08, 0.28], [bx + 0.16, 0.38], [bx + 0.16, 0.74]], fill)
		"kit_optics":
			draw_arc(_pt(0.34, 0.5), 0.18 * s, 0.0, TAU, 20, main, w, true)
			draw_arc(_pt(0.66, 0.5), 0.18 * s, 0.0, TAU, 20, main, w, true)
			_line([0.44, 0.48], [0.56, 0.48], main, w)
			_line([0.30, 0.34], [0.30, 0.26], faint, w * 0.8)
			_line([0.70, 0.34], [0.70, 0.26], faint, w * 0.8)
		"kit_medic":
			_outline([[0.20, 0.26], [0.80, 0.26], [0.80, 0.78], [0.20, 0.78]], main, w, true)
			_line([0.5, 0.36], [0.5, 0.68], main, w)
			_line([0.34, 0.52], [0.66, 0.52], main, w)
		"kit_radio":
			_outline([[0.30, 0.34], [0.70, 0.34], [0.70, 0.82], [0.30, 0.82]], main, w, true)
			_line([0.64, 0.34], [0.64, 0.14], main, w)
			draw_circle(_pt(0.5, 0.62), 0.09 * s, fill)
			draw_arc(_pt(0.5, 0.62), 0.09 * s, 0.0, TAU, 16, main, w * 0.8, true)
			_line([0.38, 0.74], [0.62, 0.74], faint, w * 0.7)
		"kit_tools":
			_line([0.24, 0.76], [0.72, 0.28], main, w)
			draw_arc(_pt(0.76, 0.24), 0.10 * s, 0.0, TAU, 16, main, w, true)
			_outline([[0.22, 0.24], [0.34, 0.36], [0.26, 0.44], [0.14, 0.32]], main, w * 0.8, true)
		"kit_demo":
			_outline([[0.24, 0.38], [0.74, 0.38], [0.78, 0.80], [0.20, 0.80]], main, w, true)
			_fill([[0.24, 0.38], [0.74, 0.38], [0.78, 0.80], [0.20, 0.80]], fill)
			_line([0.36, 0.38], [0.36, 0.26], faint, w * 0.8)
			_line([0.50, 0.38], [0.50, 0.24], faint, w * 0.8)
			_line([0.64, 0.38], [0.64, 0.26], faint, w * 0.8)
			_line([0.50, 0.24], [0.66, 0.14], main, w * 0.8)
		"helmet_steel":
			draw_arc(_pt(0.5, 0.56), 0.27 * s, PI, TAU, 24, main, w, true)
			_fill([[0.23, 0.56], [0.50, 0.29], [0.77, 0.56]], fill)
			_line([0.18, 0.56], [0.82, 0.56], main, w)
			_line([0.26, 0.66], [0.74, 0.66], faint, w * 0.8)
		"helmet_netted":
			draw_arc(_pt(0.5, 0.56), 0.27 * s, PI, TAU, 24, main, w, true)
			_fill([[0.23, 0.56], [0.50, 0.29], [0.77, 0.56]], fill)
			_line([0.18, 0.56], [0.82, 0.56], main, w)
			for i in range(3):
				var t := float(i + 1) / 4.0
				_line([0.27 + t * 0.10, 0.34 + t * 0.08], [0.50 + t * 0.20, 0.54], faint, w * 0.65)
				_line([0.73 - t * 0.10, 0.34 + t * 0.08], [0.50 - t * 0.20, 0.54], faint, w * 0.65)
		"helmet_cap":
			_outline([[0.24, 0.48], [0.28, 0.30], [0.66, 0.24], [0.76, 0.42], [0.76, 0.52]], main, w, false)
			_fill([[0.24, 0.48], [0.28, 0.30], [0.66, 0.24], [0.76, 0.42], [0.76, 0.52]], fill)
			_fill([[0.30, 0.52], [0.84, 0.56], [0.78, 0.66], [0.26, 0.62]], fill)
			_outline([[0.30, 0.52], [0.84, 0.56], [0.78, 0.66], [0.26, 0.62]], main, w, true)
			draw_circle(_pt(0.44, 0.38), 0.035 * s, main)
		"brodie", "brodie_netted":
			# Wide shallow Brodie bowl with a flat brim.
			_fill([[0.18, 0.58], [0.50, 0.36], [0.82, 0.58], [0.50, 0.64]], fill)
			draw_arc(_pt(0.5, 0.58), 0.32 * s, PI, TAU, 24, main, w, true)
			_line([0.14, 0.60], [0.86, 0.60], main, w)
			_line([0.30, 0.66], [0.70, 0.66], faint, w * 0.8)
			draw_arc(_pt(0.5, 0.60), 0.16 * s, PI * 0.15, PI * 0.85, 12, faint, w * 0.7, true)
			if glyph == "brodie_netted":
				_line([0.32, 0.44], [0.68, 0.58], faint, w * 0.6)
				_line([0.68, 0.44], [0.32, 0.58], faint, w * 0.6)
		"stahlhelm", "stahlhelm_netted":
			# Deeper German helmet with flared neck guard and visor.
			_fill([[0.24, 0.58], [0.32, 0.34], [0.68, 0.34], [0.76, 0.58], [0.62, 0.64], [0.38, 0.64]], fill)
			_outline([[0.24, 0.58], [0.32, 0.34], [0.68, 0.34], [0.76, 0.58]], main, w, true)
			_line([0.20, 0.60], [0.80, 0.60], main, w)
			_line([0.29, 0.62], [0.71, 0.62], main, w * 0.85)
			draw_circle(_pt(0.40, 0.44), 0.025 * s, main)
			draw_circle(_pt(0.60, 0.44), 0.025 * s, main)
			if glyph == "stahlhelm_netted":
				_line([0.30, 0.38], [0.70, 0.55], faint, w * 0.6)
				_line([0.70, 0.38], [0.30, 0.55], faint, w * 0.6)
		"trench":
			_outline([[0.08, 0.62], [0.20, 0.62], [0.26, 0.46], [0.34, 0.62], [0.44, 0.62], [0.50, 0.46], [0.58, 0.62], [0.68, 0.62], [0.74, 0.46], [0.82, 0.62], [0.92, 0.62]], main, w, true)
			_outline([[0.12, 0.74], [0.88, 0.74]], faint, w * 0.8, false)
			_line([0.24, 0.58], [0.24, 0.68], faint, w * 0.6)
			_line([0.50, 0.58], [0.50, 0.68], faint, w * 0.6)
			_line([0.76, 0.58], [0.76, 0.68], faint, w * 0.6)
		"crater":
			draw_set_transform(_pt(0.5, 0.56), 0.0, Vector2(1.4, 0.72))
			draw_arc(Vector2.ZERO, 0.26 * s, 0.0, TAU, 26, main, w, true)
			draw_arc(Vector2.ZERO, 0.17 * s, 0.0, TAU, 20, faint, w * 0.8, true)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			_line([0.22, 0.34], [0.32, 0.26], faint, w * 0.7)
			_line([0.68, 0.34], [0.78, 0.28], faint, w * 0.7)
		"pillbox":
			_outline([[0.22, 0.70], [0.28, 0.42], [0.40, 0.34], [0.60, 0.34], [0.72, 0.42], [0.78, 0.70]], main, w, true)
			_fill([[0.22, 0.70], [0.28, 0.42], [0.40, 0.34], [0.60, 0.34], [0.72, 0.42], [0.78, 0.70]], fill)
			_line([0.30, 0.58], [0.70, 0.58], main, w * 0.8)
			_line([0.24, 0.70], [0.76, 0.70], main, w)
		"ruin":
			_outline([[0.18, 0.74], [0.18, 0.42], [0.32, 0.42], [0.32, 0.52], [0.46, 0.52], [0.46, 0.34], [0.58, 0.34], [0.58, 0.48], [0.72, 0.48], [0.72, 0.60], [0.84, 0.60], [0.84, 0.74]], main, w, true)
			_line([0.14, 0.74], [0.88, 0.74], faint, w * 0.8)
			_line([0.22, 0.56], [0.30, 0.56], faint, w * 0.6)
		"aid_post":
			_outline([[0.20, 0.28], [0.80, 0.28], [0.80, 0.78], [0.20, 0.78]], main, w, true)
			_line([0.5, 0.38], [0.5, 0.68], main, w)
			_line([0.35, 0.53], [0.65, 0.53], main, w)
		"barbed_wire":
			_line([0.10, 0.58], [0.30, 0.50], main, w)
			_line([0.30, 0.50], [0.50, 0.58], main, w)
			_line([0.50, 0.58], [0.70, 0.50], main, w)
			_line([0.70, 0.50], [0.90, 0.58], main, w)
			for pt in [0.24, 0.44, 0.58, 0.78]:
				_line([pt, 0.40], [pt + 0.04, 0.62], faint, w * 0.65)
				_line([pt + 0.04, 0.40], [pt, 0.62], faint, w * 0.65)
		"dugout":
			_outline([[0.14, 0.78], [0.14, 0.40], [0.30, 0.26], [0.50, 0.20], [0.70, 0.26], [0.86, 0.40], [0.86, 0.78]], main, w, true)
			_fill([[0.24, 0.78], [0.24, 0.50], [0.50, 0.36], [0.76, 0.50], [0.76, 0.78]], fill)
			_line([0.22, 0.42], [0.50, 0.28], faint, w * 0.7)
			_line([0.50, 0.28], [0.78, 0.42], faint, w * 0.7)
		"compass":
			draw_arc(_pt(0.5, 0.5), 0.32 * s, 0.0, TAU, 32, main, w, true)
			draw_arc(_pt(0.5, 0.5), 0.24 * s, 0.0, TAU, 28, faint, w * 0.8, true)
			for i in range(4):
				var angle := float(i) * PI * 0.5
				var tip := [0.5 + cos(angle) * 0.32, 0.5 + sin(angle) * 0.32]
				var left := [0.5 + cos(angle + 2.2) * 0.10, 0.5 + sin(angle + 2.2) * 0.10]
				var right := [0.5 + cos(angle - 2.2) * 0.10, 0.5 + sin(angle - 2.2) * 0.10]
				_fill([tip, left, right], main if i == 0 else fill)
			draw_circle(_pt(0.5, 0.5), 0.045 * s, main)
		"move":
			_line([0.5, 0.16], [0.5, 0.84], main, w * 0.9)
			_line([0.16, 0.5], [0.84, 0.5], main, w * 0.9)
			_line([0.38, 0.28], [0.5, 0.16], main, w * 0.8)
			_line([0.62, 0.28], [0.5, 0.16], main, w * 0.8)
			_line([0.38, 0.72], [0.5, 0.84], main, w * 0.8)
			_line([0.62, 0.72], [0.5, 0.84], main, w * 0.8)
			_line([0.28, 0.38], [0.16, 0.5], main, w * 0.8)
			_line([0.28, 0.62], [0.16, 0.5], main, w * 0.8)
			_line([0.72, 0.38], [0.84, 0.5], main, w * 0.8)
			_line([0.72, 0.62], [0.84, 0.5], main, w * 0.8)
		"medic":
			draw_circle(_pt(0.5, 0.5), 0.32 * s, fill)
			draw_arc(_pt(0.5, 0.5), 0.32 * s, 0.0, TAU, 32, main, w, true)
			_line([0.5, 0.30], [0.5, 0.70], main, w * 1.05)
			_line([0.30, 0.5], [0.70, 0.5], main, w * 1.05)
		"map":
			_outline([[0.16, 0.30], [0.40, 0.20], [0.62, 0.32], [0.84, 0.22], [0.84, 0.72], [0.62, 0.82], [0.40, 0.70], [0.16, 0.80]], main, w, true)
			_line([0.40, 0.20], [0.40, 0.70], faint, w * 0.7)
			_line([0.62, 0.32], [0.62, 0.82], faint, w * 0.7)
			draw_circle(_pt(0.60, 0.44), 0.045 * s, main)
		"arrow_right", "chevron_right":
			_line([0.24, 0.5], [0.76, 0.5], main, w)
			_line([0.56, 0.30], [0.78, 0.5], main, w)
			_line([0.56, 0.70], [0.78, 0.5], main, w)
		"arrow_up":
			_line([0.5, 0.80], [0.5, 0.22], main, w)
			_line([0.30, 0.42], [0.5, 0.22], main, w)
			_line([0.70, 0.42], [0.5, 0.22], main, w)
		"star":
			var center := _pt(0.5, 0.52)
			var pts := PackedVector2Array()
			for i in range(10):
				var angle := -PI * 0.5 + float(i) * TAU / 10.0
				var radius := (0.34 if i % 2 == 0 else 0.15) * s
				pts.append(center + Vector2(cos(angle), sin(angle)) * radius)
			draw_colored_polygon(pts, fill)
			var closed := PackedVector2Array()
			closed.append_array(pts)
			closed.append(pts[0])
			draw_polyline(closed, main, w * 0.85, true)
		"clock":
			draw_arc(_pt(0.5, 0.5), 0.32 * s, 0.0, TAU, 30, main, w, true)
			_line([0.5, 0.5], [0.5, 0.28], main, w * 0.9)
			_line([0.5, 0.5], [0.68, 0.58], main, w * 0.9)
		"cloud":
			draw_arc(_pt(0.38, 0.46), 0.16 * s, PI * 0.5, PI * 2.1, 18, main, w, true)
			draw_arc(_pt(0.58, 0.42), 0.18 * s, PI * 0.9, PI * 3.4, 18, main, w, true)
			_line([0.22, 0.62], [0.82, 0.62], main, w)
			_line([0.34, 0.74], [0.36, 0.84], faint, w * 0.7)
			_line([0.50, 0.74], [0.52, 0.84], faint, w * 0.7)
			_line([0.66, 0.74], [0.68, 0.84], faint, w * 0.7)
		"chevrons_up":
			_outline([[0.28, 0.56], [0.5, 0.34], [0.72, 0.56]], main, w, false)
			_outline([[0.28, 0.76], [0.5, 0.54], [0.72, 0.76]], faint, w, false)
		"rotate":
			draw_arc(_pt(0.5, 0.5), 0.26 * s, -PI * 0.85, PI * 0.65, 22, main, w, true)
			_outline([[0.64, 0.26], [0.80, 0.42], [0.62, 0.52]], main, w * 0.9, false)
			draw_circle(_pt(0.5, 0.5), 0.055 * s, faint)
		_:
			_outline([[0.5, 0.18], [0.82, 0.5], [0.5, 0.82], [0.18, 0.5]], main, w, true)
			draw_circle(_pt(0.5, 0.5), 0.07 * s, main)
