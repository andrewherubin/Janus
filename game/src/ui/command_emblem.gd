class_name CommandEmblem
extends Control

## Procedural brass operations-compass/insignia motif for WW1 branding and
## section accents (trench-map drafting feel, no external assets).

var emblem_color: Color = Color(0.90, 0.78, 0.45, 1.0)
var line_alpha: float = 0.9


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(44.0, 44.0)
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func set_emblem_color(color: Color, alpha: float = 0.9) -> void:
	emblem_color = color
	line_alpha = clampf(alpha, 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	var radius := minf(w, h) * 0.46
	if radius <= 1.0:
		return
	var center := Vector2(w * 0.5, h * 0.5)
	var main := Color(emblem_color.r, emblem_color.g, emblem_color.b, line_alpha)
	var faint := Color(emblem_color.r, emblem_color.g, emblem_color.b, line_alpha * 0.55)
	draw_circle(center, radius, Color(emblem_color.r, emblem_color.g, emblem_color.b, 0.10 * line_alpha))
	draw_arc(center, radius, 0.0, TAU, 64, main, 1.6)
	draw_arc(center, radius * 0.82, 0.0, TAU, 48, faint, 1.0)
	draw_arc(center, radius * 0.64, 0.0, TAU, 40, faint, 0.9)
	for i in range(16):
		var angle := float(i) * TAU / 16.0
		var outer := center + Vector2(cos(angle), sin(angle)) * radius
		var inner := center + Vector2(cos(angle), sin(angle)) * radius * (0.70 if i % 4 == 0 else 0.78)
		draw_line(inner, outer, faint, 1.0)
		if i % 2 == 0:
			var tick_a := center + Vector2(cos(angle), sin(angle)) * radius * 0.82
			var tick_b := center + Vector2(cos(angle), sin(angle)) * radius * 0.64
			draw_line(tick_a, tick_b, Color(emblem_color.r, emblem_color.g, emblem_color.b, line_alpha * 0.24), 0.8)
	for i in range(4):
		var angle := float(i) * TAU / 4.0
		var tip := center + Vector2(cos(angle), sin(angle)) * radius * 0.92
		var left := center + Vector2(cos(angle + 0.62), sin(angle + 0.62)) * radius * 0.22
		var right := center + Vector2(cos(angle - 0.62), sin(angle - 0.62)) * radius * 0.22
		draw_colored_polygon(PackedVector2Array([tip, left, right]), Color(emblem_color.r, emblem_color.g, emblem_color.b, line_alpha * 0.72))
		var tail := center + Vector2(cos(angle + PI), sin(angle + PI)) * radius * 0.46
		draw_line(center, tail, faint, 1.2)
	draw_circle(center, radius * 0.11, main)
	var diamond := PackedVector2Array([
		center + Vector2(0.0, -radius * 0.28),
		center + Vector2(radius * 0.28, 0.0),
		center + Vector2(0.0, radius * 0.28),
		center + Vector2(-radius * 0.28, 0.0),
	])
	draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), main, 1.2)
