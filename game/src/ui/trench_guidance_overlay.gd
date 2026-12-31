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

## Marker alpha: a gentle brass pulse in normal motion, a static value under the
## reduced-motion accessibility setting. Pure and headless-safe for tests.
static func pulse_alpha(pulse: float, reduced: bool) -> float:
	if reduced:
		return 0.82
	return 0.82 + 0.18 * sin(pulse * 4.0)

## On-screen chevron vertical bob; zero under reduced motion.
static func chevron_bob(pulse: float, reduced: bool) -> float:
	if reduced:
		return 0.0
	return sin(pulse * 3.6) * 2.0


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
	var reduced: bool = UITheme.reduced_motion_active()
	var a: float = pulse_alpha(pulse, reduced)
	var main := Color(col.r, col.g, col.b, col.a * a)
	var view_size: Vector2 = size if size.x > 1.0 and size.y > 1.0 else get_viewport_rect().size
	if mode == "onscreen":
		# On-screen "go here": clear chevron above the objective point + compact distance label.
		var bob: float = chevron_bob(pulse, reduced)
		var apex: Vector2 = pos + Vector2(0.0, -28.0 + bob)
		var dark := Color(0.0, 0.0, 0.0, 0.68)
		var soft_main := Color(col.r, col.g, col.b, col.a * 0.90 * a)
		var c1: PackedVector2Array = PackedVector2Array([
			apex + Vector2(-9.0, -8.0), apex, apex + Vector2(9.0, -8.0),
		])
		draw_polyline(c1, dark, 4.0, true)
		draw_polyline(c1, soft_main, 2.2, true)
		# Small vertical stem makes the "go to this point" cue readable over clutter.
		draw_line(apex + Vector2(0.0, -10.0), apex + Vector2(0.0, -2.0), dark, 3.0)
		draw_line(apex + Vector2(0.0, -10.0), apex + Vector2(0.0, -2.0), soft_main, 1.4)
		var near: bool = distance_m <= 18.0
		var pill_text: String = ("HERE  " + distance_text) if (near and distance_text != "") else distance_text
		if pill_text == "":
			pill_text = "HERE"
		var tw: float = f.get_string_size(pill_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var pw: float = tw + 18.0
		var ph: float = 22.0
		var pill_rect: Rect2 = Rect2(pos.x - pw * 0.5, pos.y - 2.0, pw, ph)
		_pill.border_color = Color(col.r, col.g, col.b, 0.50)
		draw_style_box(_pill, pill_rect)
		_draw_text(f, Vector2(pill_rect.position.x, pill_rect.position.y + 16.0), pill_text, HORIZONTAL_ALIGNMENT_CENTER, pw, 14, COL_CREAM)
		return
	# Edge arrow: "go here" direction when objective is off-screen/behind.
	var angle: float = dir.angle()
	var arrow_local: PackedVector2Array = PackedVector2Array([
		Vector2(15.0, 0.0), Vector2(-8.0, -9.0), Vector2(-3.0, 0.0), Vector2(-8.0, 9.0),
	])
	var arrow: PackedVector2Array = PackedVector2Array()
	for p in arrow_local:
		arrow.append(pos + _rot(p, angle))
	var outline: PackedVector2Array = arrow.duplicate()
	outline.append(arrow[0])
	draw_polyline(outline, Color(0.0, 0.0, 0.0, 0.84), 5.0, true)
	draw_colored_polygon(arrow, main)
	# Distance / objective pill tucked inward from the arrow.
	var action: String = "THREAT" if danger else "GO"
	var text: String = label
	if distance_text != "":
		if label != "":
			text = "%s  %s  %s" % [action, label, distance_text]
		else:
			text = "%s  %s" % [action, distance_text]
	elif label != "":
		text = "%s  %s" % [action, label]
	else:
		text = action
	var tw2: float = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	var pw2: float = tw2 + 22.0
	var ph2: float = 27.0
	var margin: float = 14.0
	var center: Vector2 = pos - dir * (46.0 + (pw2 * 0.5 if absf(dir.x) > 0.75 else 0.0))
	center.x = clampf(center.x, margin + pw2 * 0.5, view_size.x - margin - pw2 * 0.5)
	center.y = clampf(center.y, margin + ph2 * 0.5 + 4.0, view_size.y - margin - ph2 * 0.5)
	var pill_rect2: Rect2 = Rect2(center.x - pw2 * 0.5, center.y - ph2 * 0.5, pw2, ph2)
	_pill.border_color = Color(col.r, col.g, col.b, 0.62)
	draw_style_box(_pill, pill_rect2)
	_draw_text(f, Vector2(pill_rect2.position.x, pill_rect2.position.y + 19.0), text, HORIZONTAL_ALIGNMENT_CENTER, pw2, 15, COL_CREAM)
