class_name TacticalMap
extends Control

## Custom-drawn stylized Cotentin operations map for contract selection.
## No external assets: coastline, land, water, grid, roads, river, compass
## rose, scale bar and clickable/hoverable mission pins are all drawn in code.

signal pin_hovered(contract_index: int, mission_id: String)
signal pin_selected(contract_index: int, mission_id: String)

const PIN_HIT_RADIUS := 20.0
const PIN_RADIUS := 13.0
const LAND_POINTS: Array = [
	Vector2(0.30, 0.02), Vector2(0.37, 0.06), Vector2(0.47, 0.09),
	Vector2(0.56, 0.15), Vector2(0.63, 0.24), Vector2(0.68, 0.36),
	Vector2(0.72, 0.50), Vector2(0.80, 0.64), Vector2(0.88, 0.78),
	Vector2(0.92, 0.95), Vector2(0.86, 1.0), Vector2(0.25, 1.0),
	Vector2(0.18, 0.88), Vector2(0.14, 0.72), Vector2(0.12, 0.58),
	Vector2(0.16, 0.50), Vector2(0.18, 0.42), Vector2(0.22, 0.31),
	Vector2(0.22, 0.20), Vector2(0.25, 0.10),
]
const RIVER_POINTS: Array = [
	Vector2(0.27, 0.63), Vector2(0.32, 0.60), Vector2(0.37, 0.62),
	Vector2(0.43, 0.58), Vector2(0.50, 0.60), Vector2(0.58, 0.57),
	Vector2(0.66, 0.59), Vector2(0.74, 0.54), Vector2(0.82, 0.50),
]
const MARSH_CENTER := Vector2(0.385, 0.625)
const ROAD_LINKS: Array = [
	[Vector2(0.52, 0.34), Vector2(0.20, 0.48)],
	[Vector2(0.52, 0.34), Vector2(0.44, 0.58)],
	[Vector2(0.44, 0.58), Vector2(0.74, 0.78)],
	[Vector2(0.52, 0.34), Vector2(0.66, 0.14)],
	[Vector2(0.44, 0.58), Vector2(0.34, 0.86)],
	[Vector2(0.20, 0.48), Vector2(0.14, 0.40)],
]

var _active_pins: Array[Dictionary] = []
var _inactive_pins: Array[Dictionary] = []
var _hovered_index: int = -1
var _hovered_inactive_id: String = ""
var _pressed_focus_index: int = 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	clip_contents = true
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if not mouse_exited.is_connected(_on_mouse_exited):
		mouse_exited.connect(_on_mouse_exited)
	if not focus_entered.is_connected(_on_focus_changed):
		focus_entered.connect(_on_focus_changed)
	if not focus_exited.is_connected(_on_focus_changed):
		focus_exited.connect(_on_focus_changed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _on_focus_changed() -> void:
	queue_redraw()


func _on_mouse_exited() -> void:
	if _hovered_index != -1 or _hovered_inactive_id != "":
		_hovered_index = -1
		_hovered_inactive_id = ""
		pin_hovered.emit(-1, "")
		queue_redraw()


func set_pins(active_pins: Array, inactive_pins: Array = []) -> void:
	_active_pins.clear()
	_inactive_pins.clear()
	for raw in active_pins:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = (raw as Dictionary).duplicate(true)
		entry["x"] = clampf(float(entry.get("x", 0.5)), 0.0, 1.0)
		entry["y"] = clampf(float(entry.get("y", 0.5)), 0.0, 1.0)
		_active_pins.append(entry)
	for raw in inactive_pins:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry_off: Dictionary = (raw as Dictionary).duplicate(true)
		entry_off["x"] = clampf(float(entry_off.get("x", 0.5)), 0.0, 1.0)
		entry_off["y"] = clampf(float(entry_off.get("y", 0.5)), 0.0, 1.0)
		_inactive_pins.append(entry_off)
	if _hovered_index >= _active_pins.size():
		_hovered_index = -1
	_pressed_focus_index = clampi(_pressed_focus_index, 0, maxi(0, _active_pins.size() - 1))
	queue_redraw()


func get_active_pin_count() -> int:
	return _active_pins.size()


func get_active_pins() -> Array[Dictionary]:
	return _active_pins.duplicate(true)


func get_hovered_contract_index() -> int:
	return _hovered_index


func map_rect() -> Rect2:
	var w := maxf(size.x, 240.0)
	var h := maxf(size.y, 140.0)
	var inset := 12.0
	return Rect2(inset, inset, maxf(10.0, w - inset * 2.0), maxf(10.0, h - inset * 2.0))


func normalized_to_local(nx: float, ny: float) -> Vector2:
	var rect := map_rect()
	return rect.position + Vector2(clampf(nx, 0.0, 1.0) * rect.size.x, clampf(ny, 0.0, 1.0) * rect.size.y)


func get_pin_positions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in range(_active_pins.size()):
		var pin: Dictionary = _active_pins[i]
		out.append({
			"contract_index": int(pin.get("contract_index", i)),
			"mission_id": str(pin.get("mission_id", "")),
			"position": normalized_to_local(float(pin.get("x", 0.5)), float(pin.get("y", 0.5))),
		})
	return out


func select_pin_for_test(contract_index: int) -> bool:
	for i in range(_active_pins.size()):
		var pin: Dictionary = _active_pins[i]
		if int(pin.get("contract_index", i)) == contract_index:
			_hovered_index = i
			pin_selected.emit(int(pin.get("contract_index", i)), str(pin.get("mission_id", "")))
			queue_redraw()
			return true
	return false


func _find_active_pin_at(local_pos: Vector2) -> int:
	var best := -1
	var best_dist := PIN_HIT_RADIUS + 1.0
	for i in range(_active_pins.size()):
		var pin: Dictionary = _active_pins[i]
		var pos := normalized_to_local(float(pin.get("x", 0.5)), float(pin.get("y", 0.5)))
		var distance := pos.distance_to(local_pos)
		if distance <= PIN_HIT_RADIUS and distance < best_dist:
			best_dist = distance
			best = i
	return best


func _find_inactive_pin_at(local_pos: Vector2) -> String:
	for i in range(_inactive_pins.size()):
		var pin: Dictionary = _inactive_pins[i]
		var pos := normalized_to_local(float(pin.get("x", 0.5)), float(pin.get("y", 0.5)))
		if pos.distance_to(local_pos) <= PIN_HIT_RADIUS - 4.0:
			return str(pin.get("mission_id", ""))
	return ""


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		var pin_local := _find_active_pin_at(mm.position)
		var inactive_id := "" if pin_local >= 0 else _find_inactive_pin_at(mm.position)
		if pin_local != _hovered_index or inactive_id != _hovered_inactive_id:
			_hovered_index = pin_local
			_hovered_inactive_id = inactive_id
			if pin_local >= 0:
				var pin: Dictionary = _active_pins[pin_local]
				pin_hovered.emit(int(pin.get("contract_index", pin_local)), str(pin.get("mission_id", "")))
			else:
				pin_hovered.emit(-1, inactive_id)
			queue_redraw()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var hit := _find_active_pin_at(mb.position)
			if hit >= 0:
				var pin_entry: Dictionary = _active_pins[hit]
				_hovered_index = hit
				pin_selected.emit(int(pin_entry.get("contract_index", hit)), str(pin_entry.get("mission_id", "")))
				queue_redraw()
				accept_event()
	elif event is InputEventKey:
		var key := event as InputEventKey
		if not key.pressed or key.echo or _active_pins.is_empty():
			return
		var direction := 0
		if key.keycode == KEY_LEFT or key.keycode == KEY_UP:
			direction = -1
		elif key.keycode == KEY_RIGHT or key.keycode == KEY_DOWN:
			direction = 1
		if direction != 0:
			_pressed_focus_index = posmod(_pressed_focus_index + direction, _active_pins.size())
			var chosen: Dictionary = _active_pins[_pressed_focus_index]
			_hovered_index = _pressed_focus_index
			pin_selected.emit(int(chosen.get("contract_index", _pressed_focus_index)), str(chosen.get("mission_id", "")))
			queue_redraw()
			accept_event()


func _draw() -> void:
	var rect := map_rect()
	var w := rect.size.x
	var h := rect.size.y
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.045, 0.058, 0.050, 0.96), true)
	draw_rect(rect, Color(0.078, 0.122, 0.140, 1.0), true)
	_draw_water_lines(rect)
	_draw_land(rect)
	_draw_marsh_and_river(rect)
	_draw_grid(rect)
	_draw_roads(rect)
	_draw_labels(rect)
	_draw_inactive_pins(rect)
	_draw_active_pins(rect)
	_draw_compass(rect)
	_draw_scale_bar(rect)
	_draw_frame(rect)


func _to_rect(rect: Rect2, nx: float, ny: float) -> Vector2:
	return rect.position + Vector2(nx * rect.size.x, ny * rect.size.y)


func _draw_water_lines(rect: Rect2) -> void:
	var wave_color := Color(0.42, 0.60, 0.66, 0.16)
	var y := rect.position.y + 18.0
	var row := 0
	while y < rect.end.y:
		var x := rect.position.x + (28.0 if row % 2 == 0 else 54.0)
		while x < rect.end.x - 14.0:
			draw_line(Vector2(x, y), Vector2(minf(x + 26.0, rect.end.x - 6.0), y), wave_color, 1.0)
			x += 78.0
		y += 34.0
		row += 1


func _draw_land(rect: Rect2) -> void:
	var points := PackedVector2Array()
	for raw in LAND_POINTS:
		var p: Vector2 = raw
		points.append(_to_rect(rect, p.x, p.y))
	draw_colored_polygon(points, Color(0.205, 0.235, 0.170, 1.0))
	var closed := PackedVector2Array()
	closed.append_array(points)
	closed.append(points[0])
	draw_polyline(closed, Color(0.74, 0.65, 0.42, 0.80), 2.0, true)
	# Inner shaded coastal band.
	draw_polyline(closed, Color(0.50, 0.52, 0.34, 0.30), 5.0, true)
	# Subtle hill/bocage marks across the interior.
	var marks := [
		[0.32, 0.24], [0.40, 0.30], [0.46, 0.42], [0.34, 0.46],
		[0.56, 0.46], [0.60, 0.64], [0.50, 0.72], [0.66, 0.86],
		[0.38, 0.80], [0.28, 0.70], [0.78, 0.88],
	]
	for raw in marks:
		var p := _to_rect(rect, float(raw[0]), float(raw[1]))
		draw_arc(p, 6.0, 0.2, 2.2, 8, Color(0.48, 0.52, 0.34, 0.36), 1.0)


func _draw_marsh_and_river(rect: Rect2) -> void:
	var marsh := _to_rect(rect, MARSH_CENTER.x, MARSH_CENTER.y)
	draw_set_transform(marsh, 0.0, Vector2(1.0, 0.48))
	draw_circle(Vector2.ZERO, 26.0, Color(0.16, 0.28, 0.31, 0.70))
	draw_arc(Vector2.ZERO, 26.0, 0.0, TAU, 24, Color(0.42, 0.60, 0.64, 0.45), 1.2)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var river := PackedVector2Array()
	for raw in RIVER_POINTS:
		var p: Vector2 = raw
		river.append(_to_rect(rect, p.x, p.y))
	draw_polyline(river, Color(0.25, 0.42, 0.48, 0.90), 2.8, true)
	draw_polyline(river, Color(0.52, 0.70, 0.74, 0.35), 1.0, true)
	draw_line(_to_rect(rect, 0.14, 0.56), _to_rect(rect, 0.27, 0.63), Color(0.25, 0.42, 0.48, 0.75), 2.2, true)


func _draw_grid(rect: Rect2) -> void:
	var grid_color := Color(0.78, 0.72, 0.50, 0.10)
	var font := _font()
	for i in range(1, 4):
		var nx := float(i) / 4.0
		var x := rect.position.x + rect.size.x * nx
		draw_line(Vector2(x, rect.position.y + 12.0), Vector2(x, rect.end.y - 12.0), grid_color, 1.0)
		var ny := float(i) / 4.0
		var y := rect.position.y + rect.size.y * ny
		draw_line(Vector2(rect.position.x + 12.0, y), Vector2(rect.end.x - 12.0, y), grid_color, 1.0)
	var col_letters := ["A", "B", "C", "D", "E"]
	for i in range(5):
		var x := rect.position.x + rect.size.x * (float(i) + 0.5) / 5.0
		draw_string(font, Vector2(x - 3.0, rect.position.y + 13.0), col_letters[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.78, 0.74, 0.56, 0.42))
	for j in range(4):
		var y := rect.position.y + rect.size.y * (float(j) + 0.64) / 4.0
		draw_string(font, Vector2(rect.position.x + 4.0, y), str(j + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.78, 0.74, 0.56, 0.42))


func _draw_roads(rect: Rect2) -> void:
	for raw in ROAD_LINKS:
		var a: Vector2 = raw[0]
		var b: Vector2 = raw[1]
		var pa := _to_rect(rect, a.x, a.y)
		var pb := _to_rect(rect, b.x, b.y)
		var mid := Vector2((pa.x + pb.x) * 0.5 + (pb.y - pa.y) * 0.06, (pa.y + pb.y) * 0.5 - (pb.x - pa.x) * 0.05)
		var curve := PackedVector2Array([pa, mid, pb])
		draw_polyline(curve, Color(0.62, 0.55, 0.39, 0.46), 2.0, true)
		draw_polyline(curve, Color(0.82, 0.74, 0.52, 0.30), 1.0, true)


func _draw_labels(rect: Rect2) -> void:
	var font := _font()
	draw_string(font, _to_rect(rect, 0.02, 0.15), "ENGLISH CHANNEL", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.55, 0.73, 0.78, 0.58))
	draw_string(font, _to_rect(rect, 0.03, 0.38), "UTAH", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.55, 0.73, 0.78, 0.42))
	draw_string(font, _to_rect(rect, 0.31, 0.20), "COTENTIN", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.86, 0.80, 0.58, 0.42))
	draw_string(font, _to_rect(rect, 0.81, 0.90), "VIRE", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.86, 0.80, 0.58, 0.22))


func _draw_inactive_pins(rect: Rect2) -> void:
	var font := _font()
	for raw in _inactive_pins:
		var pin: Dictionary = raw
		var pos := _to_rect(rect, float(pin.get("x", 0.5)), float(pin.get("y", 0.5)))
		var hovered := str(pin.get("mission_id", "")) == _hovered_inactive_id
		var color := Color(0.62, 0.60, 0.48, 0.75 if hovered else 0.42)
		draw_circle(pos, 5.0 if hovered else 4.0, Color(0.03, 0.04, 0.035, 0.75))
		draw_arc(pos, 6.0, 0.0, TAU, 18, color, 1.3)
		var label := str(pin.get("short", pin.get("label", "")))
		if label != "":
			draw_string(font, pos + Vector2(10.0, 3.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.66, 0.65, 0.55, 0.50 if not hovered else 0.75))


func _draw_active_pins(rect: Rect2) -> void:
	var font := _font()
	# Draw unselected first, then hovered, then selected so highlights win.
	var order: Array[int] = []
	for want_selected in [false, true]:
		for i in range(_active_pins.size()):
			if bool(_active_pins[i].get("selected", false)) == want_selected and i != _hovered_index:
				order.append(i)
	if _hovered_index >= 0 and _hovered_index < _active_pins.size():
		order.append(_hovered_index)
	for idx in order:
		var pin: Dictionary = _active_pins[idx]
		var pos := _to_rect(rect, float(pin.get("x", 0.5)), float(pin.get("y", 0.5)))
		var is_selected := bool(pin.get("selected", false))
		var is_hovered := idx == _hovered_index
		var has_focus := has_focus() and _pressed_focus_index == idx
		var radius := PIN_RADIUS + (2.0 if is_hovered else 0.0)
		if is_selected or has_focus:
			draw_circle(pos, radius + 8.0 if is_selected else radius + 5.0, Color(0.90, 0.78, 0.45, 0.16 if is_selected else 0.12))
			draw_arc(pos, radius + 6.0, 0.0, TAU, 28, Color(0.98, 0.88, 0.58, 0.95 if is_selected else 0.75), 2.0)
		var core := Color(0.86, 0.73, 0.38, 1.0) if is_selected else (Color(0.72, 0.61, 0.33, 1.0) if is_hovered else Color(0.16, 0.18, 0.14, 0.98))
		draw_circle(pos, radius, core)
		draw_arc(pos, radius, 0.0, TAU, 24, Color(0.98, 0.88, 0.58, 1.0), 1.8 if is_selected else 1.2)
		var num_text := str(int(pin.get("contract_index", idx)) + 1)
		var num_color := Color(0.10, 0.09, 0.05, 1.0) if is_selected else Color(0.96, 0.90, 0.72, 1.0)
		var num_size := font.get_string_size(num_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
		draw_string(font, pos - Vector2(num_size.x * 0.5, -4.0), num_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, num_color)
		var label := str(pin.get("short", pin.get("label", "")))
		if label != "":
			var label_size := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
			var label_pos := pos + Vector2(radius + 8.0, 4.0)
			if label_pos.x + label_size.x > rect.end.x - 8.0:
				label_pos.x = pos.x - radius - 8.0 - label_size.x
			var bg := Rect2(label_pos - Vector2(4.0, 10.0), Vector2(label_size.x + 8.0, 15.0))
			draw_rect(bg, Color(0.045, 0.055, 0.046, 0.82), true)
			if is_selected:
				draw_rect(bg, Color(0.86, 0.73, 0.38, 0.65), false, 1.0)
			var label_color := Color(0.98, 0.88, 0.58, 1.0) if is_selected else Color(0.86, 0.85, 0.78, 0.90 if is_hovered else 0.78)
			draw_string(font, label_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, label_color)
			if is_selected or is_hovered:
				var loc := str(pin.get("label", ""))
				if loc != "" and loc != label:
					draw_string(font, Vector2(bg.position.x, bg.position.y - 4.0), loc, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.88, 0.84, 0.70, 0.78))


func _draw_compass(rect: Rect2) -> void:
	var center := Vector2(rect.end.x - 46.0, rect.position.y + 44.0)
	var radius := 20.0
	var color := Color(0.86, 0.76, 0.48, 0.72)
	var faint := Color(0.86, 0.76, 0.48, 0.36)
	draw_arc(center, radius, 0.0, TAU, 32, faint, 1.0)
	draw_arc(center, radius * 0.72, 0.0, TAU, 24, faint, 1.0)
	for i in range(8):
		var angle := float(i) * TAU / 8.0
		var inner := center + Vector2(cos(angle), sin(angle)) * radius * (0.64 if i % 2 == 0 else 0.80)
		var outer := center + Vector2(cos(angle), sin(angle)) * radius
		draw_line(inner, outer, color if i % 2 == 0 else faint, 1.2)
	var north_tip := center + Vector2(0.0, -radius * 0.94)
	var left := center + Vector2(-radius * 0.16, radius * 0.10)
	var right := center + Vector2(radius * 0.16, radius * 0.10)
	draw_colored_polygon(PackedVector2Array([north_tip, left, right]), color)
	draw_circle(center, 2.4, color)
	var font := _font()
	draw_string(font, center + Vector2(-3.5, -radius - 4.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, color)


func _draw_scale_bar(rect: Rect2) -> void:
	var origin := Vector2(rect.position.x + 18.0, rect.end.y - 18.0)
	var color := Color(0.86, 0.80, 0.60, 0.65)
	draw_line(origin, origin + Vector2(64.0, 0.0), color, 1.4)
	for i in range(3):
		var tick_x := origin.x + float(i) * 32.0
		draw_line(Vector2(tick_x, origin.y - 4.0), Vector2(tick_x, origin.y + 4.0), color, 1.2)
	var font := _font()
	draw_string(font, origin + Vector2(0.0, -7.0), "0", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, color)
	draw_string(font, origin + Vector2(42.0, -7.0), "10 km", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, color)


func _draw_frame(rect: Rect2) -> void:
	var outer := Rect2(rect.position - Vector2(4.0, 4.0), rect.size + Vector2(8.0, 8.0))
	draw_rect(outer, UITheme.COLOR_BORDER_STRONG if has_focus() else UITheme.COLOR_BORDER, false, 1.5)
	var corner := 12.0
	var color := Color(0.88, 0.78, 0.48, 0.80 if has_focus() else 0.52)
	for corner_pos in [outer.position, Vector2(outer.end.x, outer.position.y), outer.end, Vector2(outer.position.x, outer.end.y)]:
		var p: Vector2 = corner_pos
		var dx := corner if p.x == outer.position.x else -corner
		var dy := corner if p.y == outer.position.y else -corner
		draw_line(p, p + Vector2(dx, 0.0), color, 2.0)
		draw_line(p, p + Vector2(0.0, dy), color, 2.0)


func _font() -> Font:
	var font := get_theme_default_font()
	if font == null:
		font = ThemeDB.fallback_font
	return font
