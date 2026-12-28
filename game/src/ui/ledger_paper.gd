class_name LedgerPaper
extends Control

## Faint ruled ledger page drawn behind Ledger/Journal lists. Keeps empty and
## sparse company books feeling like deliberate paper records rather than
## dead panels; text-first accessible content sits in front of it.

var accent: Color = UITheme.COLOR_BRASS_PALE


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(40.0, 40.0)
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 24.0 or h < 24.0:
		return
	var rule_color := Color(accent.r, accent.g, accent.b, 0.075)
	var margin_color := Color(accent.r, accent.g, accent.b, 0.16)
	draw_line(Vector2(26.0, 6.0), Vector2(26.0, h - 6.0), margin_color, 1.0)
	var y := 22.0
	while y < h - 8.0:
		draw_line(Vector2(10.0, y), Vector2(w - 10.0, y), rule_color, 1.0)
		y += 21.0
	var corner := Color(accent.r, accent.g, accent.b, 0.20)
	var arm := 10.0
	draw_line(Vector2(6.0, 6.0), Vector2(6.0 + arm, 6.0), corner, 1.0)
	draw_line(Vector2(6.0, 6.0), Vector2(6.0, 6.0 + arm), corner, 1.0)
	draw_line(Vector2(w - 6.0, h - 6.0), Vector2(w - 6.0 - arm, h - 6.0), corner, 1.0)
	draw_line(Vector2(w - 6.0, h - 6.0), Vector2(w - 6.0, h - 6.0 - arm), corner, 1.0)
	var center := Vector2(w - 28.0, h - 28.0)
	var diamond := PackedVector2Array([
		center + Vector2(0.0, -10.0),
		center + Vector2(10.0, 0.0),
		center + Vector2(0.0, 10.0),
		center + Vector2(-10.0, 0.0),
	])
	draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), Color(accent.r, accent.g, accent.b, 0.10), 1.0, true)
