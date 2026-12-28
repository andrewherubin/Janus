extends Control

## Screen-space objective pointer: a brass chevron / diamond at the projected
## objective when it is on-screen, or a clamped edge arrow with a distance pill
## when the objective is off-screen or behind the player. No permanent reticle.

const COL_BRASS := Color(0.97, 0.82, 0.47, 0.98)
const COL_DANGER := Color(0.95, 0.52, 0.34, 0.98)
const COL_CREAM := Color(0.96, 0.90, 0.74, 0.98)
const COL_SHADOW := Color(0.0, 0.0, 0.0, 0.82)

var active: bool = false
var mode: String = "edge"
var pos: Vector2 = Vector2.ZERO
var dir: Vector2 = Vector2.RIGHT
var label: String = ""
var distance_m: float = 0.0
var distance_text: String = ""
var danger: bool = false
var pulse: float = 0.0
var _pill: StyleBoxFlat
var _arrow_bg: StyleBoxFlat


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_pill = StyleBoxFlat.new()
	_pill.bg_color = Color(0.030, 0.034, 0.030, 0.80)
	_pill.border_color = Color(0.86, 0.76, 0.52, 0.55)
	_pill.set_border_width_all(1)
	_pill.set_corner_radius_all(4)
	_arrow_bg = _pill


func set_guidance(data: Dictionary) -> void:
	var was_active: bool = active
	active = bool(data.get("active", false))
	if not active:
		if was_active:
			queue_redraw()
		return
	mode = str(data.get("mode", "edge"))
	pos = data.get("pos", Vector2.ZERO) as Vector2
	dir = data.get("dir", Vector2.RIGHT) as Vector2
	if dir.length() < 0.0001:
		dir = Vector2.RIGHT
	dir = dir.normalized()
	label = str(data.get("label", ""))
	distance_m = float(data.get("distance_m", 0.0))
	distance_text = str(data.get("distance_text", "%d m" % int(round(distance_m))))
	danger = bool(data.get("danger", false))
	queue_redraw()


func advance(dt: float) -> void:
	if not active:
		return
	pulse += maxf(0.0, dt)
	queue_redraw()


func _rot(p: Vector2, angle: float) -> Vector2:
	return p.rotated(angle)


func _draw_text(f: Font, pos_v: Vector2, text: String, align: int, width: float, size_px: int, color: Color) -> void:
	draw_string(f, pos_v + Vector2(1.0, 2.0), text, align, width, size_px, COL_SHADOW)
	draw_string(f, pos_v, text, align, width, size_px, color)


func _draw() -> void:
	if not active:
		return
	var f: Font = ThemeDB.fallback_font
	var col: Color = COL_DANGER if danger else COL_BRASS
	var a: float = 0.80 + 0.20 * sin(pulse * 4.0)
	var main := Color(col.r, col.g, col.b, col.a * a)
	var view_size: Vector2 = size if size.x > 1.0 and size.y > 1.0 else get_viewport_rect().size
	if mode == "onscreen":
		var bob: float = sin(pulse * 3.6) * 2.0
		var apex: Vector2 = pos + Vector2(0.0, -24.0 + bob)
		var dark := Color(0.0, 0.0, 0.0, 0.62)
		var soft_main := Color(col.r, col.g, col.b, col.a * 0.82 * a)
		# Single small downward chevron over the objective, no heavy pill.
		var c1: PackedVector2Array = PackedVector2Array([
			apex + Vector2(-7.0, -6.0), apex, apex + Vector2(7.0, -6.0),
		])
		draw_polyline(c1, dark, 3.5, true)
		draw_polyline(c1, soft_main, 1.8, true)
		var pill_text: String = distance_text
		var tw: float = f.get_string_size(pill_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		_draw_text(f, Vector2(pos.x - tw * 0.5, pos.y + 2.0), pill_text, HORIZONTAL_ALIGNMENT_LEFT, tw, 14, Color(COL_CREAM.r, COL_CREAM.g, COL_CREAM.b, 0.86 * a))
		return
	# Edge arrow.
	var angle: float = dir.angle()
	var arrow_local: PackedVector2Array = PackedVector2Array([
		Vector2(14.0, 0.0), Vector2(-8.0, -9.0), Vector2(-3.0, 0.0), Vector2(-8.0, 9.0),
	])
	var arrow: PackedVector2Array = PackedVector2Array()
	for p in arrow_local:
		arrow.append(pos + _rot(p, angle))
	var outline: PackedVector2Array = arrow.duplicate()
	outline.append(arrow[0])
	draw_polyline(outline, Color(0.0, 0.0, 0.0, 0.80), 5.0, true)
	draw_colored_polygon(arrow, main)
	# Distance / objective pill tucked inward from the arrow.
	var text: String = label
	if distance_text != "":
		text = "%s  ·  %s" % [label, distance_text] if label != "" else distance_text
	var tw2: float = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	var pw: float = tw2 + 22.0
	var ph: float = 27.0
	var margin: float = 14.0
	var center: Vector2 = pos - dir * (44.0 + (pw * 0.5 if absf(dir.x) > 0.75 else 0.0))
	center.x = clampf(center.x, margin + pw * 0.5, view_size.x - margin - pw * 0.5)
	center.y = clampf(center.y, margin + ph * 0.5 + 4.0, view_size.y - margin - ph * 0.5)
	var pill_rect: Rect2 = Rect2(center.x - pw * 0.5, center.y - ph * 0.5, pw, ph)
	_pill.border_color = Color(col.r, col.g, col.b, 0.58)
	draw_style_box(_pill, pill_rect)
	_draw_text(f, Vector2(pill_rect.position.x, pill_rect.position.y + 19.0), text, HORIZONTAL_ALIGNMENT_CENTER, pw, 15, COL_CREAM)
