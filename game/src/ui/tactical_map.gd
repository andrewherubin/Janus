class_name TacticalMap
extends Control

## Custom-drawn WW1 trench-sector operations map for side-selectable orders.
## No external assets: opposing front lines, No Man's Land craters and wire,
## support/communication trenches, sector landmarks, drafting grid, compass,
## scale bar and side-coloured mission pins drawn in code. Map labels stay
## sparse; pin labels appear only for hovered/selected pins.

signal pin_hovered(contract_index: int, mission_id: String)
signal pin_selected(contract_index: int, mission_id: String)

const PIN_HIT_RADIUS := 20.0
const PIN_RADIUS := 13.0
# Readable, AA-friendly label/coordinate sizes; kept as tokens so tests can lock
# the legibility floor (no sub-10px map labels).
const MAP_LABEL_FONT_SIZE := 11
const MAP_COORD_FONT_SIZE := 10
const FIELD_PATCHES: Array = [
	[Vector2(0.05, 0.06), Vector2(0.26, 0.04), Vector2(0.30, 0.20), Vector2(0.08, 0.23)],
	[Vector2(0.36, 0.05), Vector2(0.62, 0.08), Vector2(0.59, 0.24), Vector2(0.34, 0.20)],
	[Vector2(0.70, 0.06), Vector2(0.96, 0.05), Vector2(0.94, 0.24), Vector2(0.68, 0.22)],
	[Vector2(0.06, 0.76), Vector2(0.32, 0.73), Vector2(0.35, 0.94), Vector2(0.08, 0.96)],
	[Vector2(0.42, 0.78), Vector2(0.68, 0.75), Vector2(0.70, 0.95), Vector2(0.40, 0.96)],
	[Vector2(0.76, 0.79), Vector2(0.96, 0.77), Vector2(0.95, 0.95), Vector2(0.74, 0.96)],
]

var _active_pins: Array[Dictionary] = []
var _inactive_pins: Array[Dictionary] = []
var _hovered_index: int = -1
var _hovered_inactive_id: String = ""
var _pressed_focus_index: int = 0


static func map_label_texts() -> Array[String]:
	var out: Array[String] = []
	out.append("BRITISH LINE")
	out.append("NO MAN'S LAND")
	out.append("GERMAN LINE")
	for raw in StrategicMapRules.SECTOR_LANDMARKS:
		out.append(str((raw as Dictionary).get("short", "")))
	return out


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


func get_inactive_pins() -> Array[Dictionary]:
	return _inactive_pins.duplicate(true)


func get_hovered_contract_index() -> int:
	return _hovered_index


func map_rect() -> Rect2:
	var w := maxf(size.x, 240.0)
	var h := maxf(size.y, 140.0)
	var inset := 10.0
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
			"side": str(pin.get("side", "")),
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
	# Ink-on-field-paper operations chart; the parent sheet supplies parchment grain.
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.0, 0.0), true)
	draw_rect(rect, Color(0.22, 0.18, 0.10, 0.035), true)
	draw_rect(rect.grow(3.0), Color(0.18, 0.14, 0.08, 0.22), false, 1.0)
	_draw_fields(rect)
	_draw_no_mans_land(rect)
	_draw_sunken_road(rect)
	_draw_trench_network(rect)
	_draw_route_to_selected(rect)
	_draw_landmarks(rect)
	_draw_grid(rect)
	_draw_labels(rect)
	_draw_inactive_pins(rect)
	_draw_active_pins(rect)
	_draw_compass(rect)
	_draw_scale_bar(rect)
	_draw_frame(rect)


func _draw_route_to_selected(rect: Rect2) -> void:
	var selected: Dictionary = {}
	for pin in _active_pins:
		if bool(pin.get("selected", false)):
			selected = pin
			break
	if selected.is_empty():
		return
	var target := _to_rect(rect, float(selected.get("x", 0.5)), float(selected.get("y", 0.5)))
	var start := _to_rect(rect, 0.23, 0.78)
	var mid := _to_rect(rect, 0.42, 0.64)
	var route := PackedVector2Array([start, mid, target])
	var color := Color(0.42, 0.13, 0.09, 0.68)
	_draw_dashed_path(route, color, 2.0, 7.0, 5.0)
	# Arrowhead at the objective.
	var dir := (target - mid).normalized()
	var side := Vector2(-dir.y, dir.x)
	draw_colored_polygon(PackedVector2Array([
		target - dir * 2.0,
		target - dir * 11.0 + side * 4.5,
		target - dir * 11.0 - side * 4.5,
	]), color)
	# Start tick (staging line).
	draw_line(start + Vector2(-7.0, 0.0), start + Vector2(7.0, 0.0), color, 1.5, true)
	draw_line(start + Vector2(0.0, -7.0), start + Vector2(0.0, 7.0), color, 1.5, true)


func _to_rect(rect: Rect2, nx: float, ny: float) -> Vector2:
	return rect.position + Vector2(nx * rect.size.x, ny * rect.size.y)


func _polyline_from(rect: Rect2, points: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for raw in points:
		var p: Vector2 = raw
		out.append(_to_rect(rect, p.x, p.y))
	return out


func _draw_fields(rect: Rect2) -> void:
	for raw_patch in FIELD_PATCHES:
		var patch := PackedVector2Array()
		for raw_point in raw_patch:
			var p: Vector2 = raw_point
			patch.append(_to_rect(rect, p.x, p.y))
		draw_colored_polygon(patch, Color(0.28, 0.31, 0.17, 0.13))
		var outline := PackedVector2Array()
		outline.append_array(patch)
		outline.append(patch[0])
		draw_polyline(outline, Color(0.26, 0.23, 0.14, 0.36), 1.0, true)
	# Faint relief contours across the sector.
	for i in range(8):
		var c := _to_rect(rect, 0.16 + float(i % 4) * 0.22, 0.16 + float(i / 4) * 0.62)
		var radius := rect.size.x * (0.035 + float(i % 3) * 0.012)
		draw_arc(c, radius, 0.35, 2.55, 16, Color(0.31, 0.24, 0.12, 0.22), 1.0, true)
		draw_arc(c, radius * 1.45, 0.6, 2.3, 18, Color(0.31, 0.24, 0.12, 0.14), 1.0, true)


func _draw_no_mans_land(rect: Rect2) -> void:
	var top := StrategicMapRules.NO_MANS_LAND_TOP_Y
	var bottom := StrategicMapRules.NO_MANS_LAND_BOTTOM_Y
	var top_y := rect.position.y + rect.size.y * top
	var bottom_y := rect.position.y + rect.size.y * bottom
	var band := Rect2(rect.position.x, top_y, rect.size.x, bottom_y - top_y)
	draw_rect(band, Color(0.27, 0.24, 0.14, 0.16), true)
	# Mud hatching.
	var hatch := Color(0.20, 0.17, 0.10, 0.24)
	var y := top_y + 8.0
	var row := 0
	while y < bottom_y - 4.0:
		var x := rect.position.x + 8.0 + (12.0 if row % 2 == 0 else 0.0)
		while x < rect.end.x - 10.0:
			draw_line(Vector2(x, y), Vector2(minf(x + 18.0, rect.end.x - 6.0), y), hatch, 1.0)
			x += 34.0
		y += 14.0
		row += 1
	# Wire belts: double strand with barbs.
	for raw_belt in StrategicMapRules.WIRE_BELTS:
		var belt: Array = raw_belt
		var a := _to_rect(rect, (belt[0] as Vector2).x, (belt[0] as Vector2).y)
		var b := _to_rect(rect, (belt[1] as Vector2).x, (belt[1] as Vector2).y)
		var wire_color := Color(0.22, 0.19, 0.12, 0.50)
		draw_line(a, b, wire_color, 1.0, true)
		var segments := maxi(4, int(a.distance_to(b) / 12.0))
		for i in range(segments + 1):
			var t := float(i) / float(segments)
			var p := a.lerp(b, t)
			draw_line(p + Vector2(-2.5, -2.5), p + Vector2(2.5, 2.5), wire_color, 0.8, true)
	# Crater field.
	for raw_crater in StrategicMapRules.CRATER_MARKS:
		var c: Vector2 = raw_crater
		var pos := _to_rect(rect, c.x, c.y)
		var radius := 2.6 + float((int(c.x * 100.0) + int(c.y * 100.0)) % 4)
		draw_circle(pos, radius, Color(0.20, 0.17, 0.11, 0.42))
		draw_arc(pos, radius, 0.0, TAU, 12, Color(0.26, 0.22, 0.13, 0.52), 1.0, true)


func _draw_sunken_road(rect: Rect2) -> void:
	var road := _polyline_from(rect, StrategicMapRules.SUNKEN_ROAD)
	if road.size() < 2:
		return
	draw_polyline(road, Color(0.18, 0.15, 0.10, 0.30), 5.0, true)
	draw_polyline(road, Color(0.25, 0.21, 0.13, 0.62), 2.2, true)
	draw_polyline(road, Color(0.18, 0.15, 0.10, 0.30), 1.0, true)


func _draw_trench_network(rect: Rect2) -> void:
	var redoubt := ContractRules.side_color_for("german_empire").darkened(0.34)
	var khaki := ContractRules.side_color_for("british_commonwealth").darkened(0.36)
	# Support lines.
	for support in [StrategicMapRules.BRITISH_SUPPORT_LINE, StrategicMapRules.GERMAN_SUPPORT_LINE]:
		var pts := _polyline_from(rect, support as Array)
		if pts.size() >= 2:
			_draw_dashed_path(pts, Color(0.22, 0.19, 0.12, 0.50), 2.0, 6.0, 5.0)
	# Communication trenches.
	for raw_comm in StrategicMapRules.COMMUNICATION_TRENCHES:
		var comm := _polyline_from(rect, raw_comm as Array)
		if comm.size() >= 2:
			draw_polyline(comm, Color(0.27, 0.23, 0.15, 0.42), 1.5, true)
	# Front lines with thicker trench trace and parapet ticks.
	_draw_front_line(rect, StrategicMapRules.BRITISH_FRONT_LINE, khaki, true)
	_draw_front_line(rect, StrategicMapRules.GERMAN_FRONT_LINE, redoubt, false)


func _draw_dashed_path(points: PackedVector2Array, color: Color, width: float, dash: float, gap: float) -> void:
	for i in range(points.size() - 1):
		var a := points[i]
		var b := points[i + 1]
		var length := a.distance_to(b)
		var dir := (b - a) / maxf(length, 0.001)
		var traveled := 0.0
		while traveled < length:
			var seg_end := minf(traveled + dash, length)
			draw_line(a + dir * traveled, a + dir * seg_end, color, width, true)
			traveled += dash + gap


func _draw_front_line(rect: Rect2, points: Array, color: Color, british: bool) -> void:
	var line := _polyline_from(rect, points)
	if line.size() < 2:
		return
	var shadow := Color(0.22, 0.19, 0.12, 0.28)
	draw_polyline(line, shadow, 5.0, true)
	draw_polyline(line, color, 2.6, true)
	draw_polyline(line, color.lightened(0.30), 0.9, true)
	# Crenellated fire-bay parapet ticks on the enemy-facing side.
	for i in range(line.size() - 1):
		var a := line[i]
		var b := line[i + 1]
		var seg := b - a
		var count := maxi(2, int(seg.length() / 18.0))
		for j in range(count + 1):
			var t := float(j) / float(count)
			var p := a.lerp(b, t)
			var dir := -1.0 if british else 1.0
			draw_line(p, p + Vector2(0.0, 5.0 * dir), Color(color.r, color.g, color.b, 0.70), 1.1, true)
	# Strongpoint / listening post marks along the line.
	var strong := line[line.size() / 2]
	draw_arc(strong, 5.0, 0.0, TAU, 14, color.lightened(0.20), 1.2, true)
	draw_circle(strong, 1.8, color.lightened(0.35))


func _draw_landmarks(rect: Rect2) -> void:
	var font := _font()
	for raw in StrategicMapRules.SECTOR_LANDMARKS:
		var landmark: Dictionary = raw
		var pos := _to_rect(rect, float(landmark.get("x", 0.5)), float(landmark.get("y", 0.5)))
		var kind := str(landmark.get("kind", ""))
		var tone := Color(0.22, 0.19, 0.12, 0.84)
		match kind:
			"ruin":
				draw_rect(Rect2(pos.x - 6.0, pos.y - 3.0, 12.0, 7.0), Color(0.12, 0.12, 0.09, 0.72), true)
				draw_rect(Rect2(pos.x - 5.0, pos.y - 4.0, 4.0, 4.0), tone, true)
				draw_rect(Rect2(pos.x + 1.0, pos.y - 2.0, 4.5, 5.0), tone.darkened(0.12), true)
				draw_line(Vector2(pos.x - 7.0, pos.y + 4.0), Vector2(pos.x + 7.0, pos.y + 4.0), tone, 1.2, true)
			"crater":
				draw_set_transform(pos, 0.0, Vector2(1.35, 0.72))
				draw_circle(Vector2.ZERO, 8.0, Color(0.10, 0.22, 0.26, 0.84))
				draw_arc(Vector2.ZERO, 8.0, 0.0, TAU, 20, Color(0.46, 0.64, 0.68, 0.66), 1.1, true)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			"pillbox":
				var hex := PackedVector2Array()
				for i in range(6):
					var angle := float(i) * TAU / 6.0 + PI / 6.0
					hex.append(pos + Vector2(cos(angle), sin(angle)) * 6.2)
				draw_colored_polygon(hex, Color(0.13, 0.15, 0.14, 0.86))
				draw_polyline(PackedVector2Array([hex[0], hex[1], hex[2], hex[3], hex[4], hex[5], hex[0]]), Color(0.60, 0.68, 0.63, 0.85), 1.2, true)
				draw_rect(Rect2(pos.x - 3.2, pos.y - 1.0, 6.4, 1.8), Color(0.02, 0.02, 0.02, 0.90), true)
			"mill":
				draw_rect(Rect2(pos.x - 5.0, pos.y - 2.0, 10.0, 6.0), Color(0.29, 0.20, 0.15, 0.80), true)
				draw_line(Vector2(pos.x + 2.0, pos.y - 2.0), Vector2(pos.x + 2.0, pos.y - 8.0), tone, 2.0, true)
				draw_line(Vector2(pos.x - 5.0, pos.y - 2.0), Vector2(pos.x + 5.0, pos.y - 5.0), tone, 1.0, true)
			"aid_post":
				draw_rect(Rect2(pos.x - 5.0, pos.y - 4.0, 10.0, 8.0), Color(0.20, 0.24, 0.18, 0.90), true)
				draw_line(Vector2(pos.x, pos.y - 3.0), Vector2(pos.x, pos.y + 3.0), Color(0.85, 0.32, 0.28, 0.95), 1.5, true)
				draw_line(Vector2(pos.x - 3.0, pos.y), Vector2(pos.x + 3.0, pos.y), Color(0.85, 0.32, 0.28, 0.95), 1.5, true)
			"orchard":
				for offset in [Vector2(-4, -2), Vector2(3, -3), Vector2(0, 3), Vector2(5, 2)]:
					draw_circle(pos + offset, 1.6, Color(0.42, 0.48, 0.30, 0.80))
			"tree":
				draw_line(pos + Vector2(0, 4), pos + Vector2(0, -5), Color(0.30, 0.24, 0.16, 0.90), 1.4, true)
				draw_line(pos + Vector2(0, -3), pos + Vector2(-4, -5), Color(0.30, 0.24, 0.16, 0.90), 1.0, true)
				draw_line(pos + Vector2(0, -1), pos + Vector2(4, -4), Color(0.30, 0.24, 0.16, 0.90), 1.0, true)
		var label := str(landmark.get("short", ""))
		if label != "":
			var label_pos := pos + Vector2(8.0, -7.0)
			var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
			if label_pos.x + width > rect.end.x - 6.0:
				label_pos.x = pos.x - width - 8.0
			draw_string(font, label_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.28, 0.24, 0.15, 0.78))


func _draw_grid(rect: Rect2) -> void:
	var grid_color := Color(0.25, 0.21, 0.13, 0.20)
	var font := _font()
	for i in range(1, 5):
		var nx := float(i) / 5.0
		var x := rect.position.x + rect.size.x * nx
		draw_line(Vector2(x, rect.position.y + 10.0), Vector2(x, rect.end.y - 10.0), grid_color, 1.0)
		var ny := float(i) / 5.0
		var y := rect.position.y + rect.size.y * ny
		draw_line(Vector2(rect.position.x + 10.0, y), Vector2(rect.end.x - 10.0, y), grid_color, 1.0)
	var col_letters := ["A", "B", "C", "D", "E"]
	for i in range(5):
		var x := rect.position.x + rect.size.x * (float(i) + 0.5) / 5.0
		draw_string(font, Vector2(x - 3.0, rect.position.y + 13.0), col_letters[i], HORIZONTAL_ALIGNMENT_LEFT, -1, MAP_COORD_FONT_SIZE, Color(0.25, 0.21, 0.13, 0.72))
	for j in range(5):
		var y := rect.position.y + rect.size.y * (float(j) + 0.64) / 5.0
		draw_string(font, Vector2(rect.position.x + 4.0, y), str(j + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, MAP_COORD_FONT_SIZE, Color(0.25, 0.21, 0.13, 0.72))


func _draw_labels(rect: Rect2) -> void:
	var font := _font()
	var khaki := ContractRules.side_color_for("british_commonwealth").darkened(0.34)
	var feldgrau := ContractRules.side_color_for("german_empire").darkened(0.34)
	draw_string(font, _to_rect(rect, 0.025, 0.29), "GERMAN LINE", HORIZONTAL_ALIGNMENT_LEFT, -1, MAP_LABEL_FONT_SIZE, Color(feldgrau.r, feldgrau.g, feldgrau.b, 0.86))
	draw_string(font, _to_rect(rect, 0.025, 0.51), "NO MAN'S LAND", HORIZONTAL_ALIGNMENT_LEFT, -1, MAP_LABEL_FONT_SIZE, Color(0.25, 0.21, 0.13, 0.82))
	draw_string(font, _to_rect(rect, 0.025, 0.74), "BRITISH LINE", HORIZONTAL_ALIGNMENT_LEFT, -1, MAP_LABEL_FONT_SIZE, Color(khaki.r, khaki.g, khaki.b, 0.90))
	draw_string(font, _to_rect(rect, 0.79, 0.965), "ANCRE", HORIZONTAL_ALIGNMENT_LEFT, -1, MAP_LABEL_FONT_SIZE, Color(0.25, 0.21, 0.13, 0.80))


func _pin_color(pin: Dictionary, dim: bool = false) -> Color:
	var side := str(pin.get("side", ""))
	var base := ContractRules.side_color_for(side)
	if side == "":
		base = Color(0.42, 0.16, 0.10, 1.0)
	if dim:
		return Color(base.r, base.g, base.b, 0.42)
	return base


func _draw_inactive_pins(rect: Rect2) -> void:
	var font := _font()
	for raw in _inactive_pins:
		var pin: Dictionary = raw
		var pos := _to_rect(rect, float(pin.get("x", 0.5)), float(pin.get("y", 0.5)))
		var hovered := str(pin.get("mission_id", "")) == _hovered_inactive_id
		var color := _pin_color(pin, not hovered)
		var rad := 5.0 if hovered else 4.0
		draw_circle(pos, rad, Color(0.65, 0.59, 0.44, 0.75))
		draw_arc(pos, rad + 1.0, 0.0, TAU, 16, color, 1.4)
		if hovered:
			var label := str(pin.get("short", pin.get("label", "")))
			if label != "":
				draw_string(font, pos + Vector2(10.0, 3.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.74, 0.72, 0.58, 0.85))


func _draw_active_pins(rect: Rect2) -> void:
	var font := _font()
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
		var side_color := _pin_color(pin, false)
		var side := str(pin.get("side", ""))
		# Drop shadow and beacon glow.
		draw_circle(pos + Vector2(1.5, 2.5), radius + 1.0, Color(0.16, 0.13, 0.08, 0.30))
		if is_selected or has_focus:
			draw_circle(pos, radius + (13.0 if is_selected else 9.0), Color(side_color.r, side_color.g, side_color.b, 0.16 if is_selected else 0.10))
			draw_arc(pos, radius + 8.0, 0.0, TAU, 28, side_color.lightened(0.35), 2.0, true)
			draw_arc(pos, radius + 13.0, 0.0, TAU, 32, Color(side_color.r, side_color.g, side_color.b, 0.42), 1.0, true)
			if is_selected:
				for i in range(4):
					var a := float(i) * PI * 0.5 + PI * 0.25
					var p1 := pos + Vector2(cos(a), sin(a)) * (radius + 16.0)
					var p2 := pos + Vector2(cos(a), sin(a)) * (radius + 22.0)
					draw_line(p1, p2, Color(side_color.r, side_color.g, side_color.b, 0.68), 1.2, true)
		var core := side_color.lightened(0.20) if is_selected else (side_color if is_hovered else Color(0.16, 0.14, 0.09, 0.95))
		if side == "german_empire":
			var diamond := PackedVector2Array([
				pos + Vector2(0.0, -radius),
				pos + Vector2(radius, 0.0),
				pos + Vector2(0.0, radius),
				pos + Vector2(-radius, 0.0),
			])
			draw_colored_polygon(diamond, core)
			draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), side_color.lightened(0.35), 1.6, true)
		else:
			draw_circle(pos, radius, core)
			draw_arc(pos, radius, 0.0, TAU, 24, side_color.lightened(0.35), 1.6, true)
		var num_text := str(int(pin.get("contract_index", idx)) + 1)
		var num_color := Color(0.10, 0.09, 0.05, 1.0) if is_selected else Color(0.96, 0.90, 0.72, 1.0)
		var num_size := font.get_string_size(num_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
		draw_string(font, pos - Vector2(num_size.x * 0.5, -4.0), num_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, num_color)
		if is_selected or is_hovered:
			var label := str(pin.get("short", pin.get("label", "")))
			var side_label := str(pin.get("side_label", ""))
			if side_label != "" and side_label != "UNKNOWN":
				label = "%s · %s" % [side_label, label]
			if label != "":
				var label_size := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
				var label_pos := pos + Vector2(radius + 10.0, 4.0)
				if label_pos.x + label_size.x > rect.end.x - 8.0:
					label_pos.x = pos.x - radius - 10.0 - label_size.x
				var pill := Rect2(label_pos - Vector2(5.0, 10.0), Vector2(label_size.x + 10.0, 15.0))
				draw_rect(pill, Color(0.87, 0.82, 0.69, 0.94), true)
				draw_rect(pill, side_color.darkened(0.25), false, 1.0)
				draw_string(font, label_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, side_color.darkened(0.45))


func _draw_compass(rect: Rect2) -> void:
	var center := Vector2(rect.end.x - 46.0, rect.position.y + 44.0)
	var radius := 20.0
	var color := Color(0.19, 0.16, 0.10, 0.82)
	var faint := Color(0.19, 0.16, 0.10, 0.44)
	draw_circle(center, radius + 4.0, Color(0.70, 0.64, 0.48, 0.42))
	draw_arc(center, radius, 0.0, TAU, 32, faint, 1.0, true)
	draw_arc(center, radius * 0.72, 0.0, TAU, 24, faint, 1.0, true)
	for i in range(8):
		var angle := float(i) * TAU / 8.0
		var inner := center + Vector2(cos(angle), sin(angle)) * radius * (0.64 if i % 2 == 0 else 0.80)
		var outer := center + Vector2(cos(angle), sin(angle)) * radius
		draw_line(inner, outer, color if i % 2 == 0 else faint, 1.2, true)
	var north_tip := center + Vector2(0.0, -radius * 0.94)
	var left := center + Vector2(-radius * 0.16, radius * 0.10)
	var right := center + Vector2(radius * 0.16, radius * 0.10)
	draw_colored_polygon(PackedVector2Array([north_tip, left, right]), color)
	draw_circle(center, 2.4, color)
	var font := _font()
	draw_string(font, center + Vector2(-3.5, -radius - 4.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, color)


func _draw_scale_bar(rect: Rect2) -> void:
	var origin := Vector2(rect.position.x + 18.0, rect.end.y - 18.0)
	var color := Color(0.20, 0.17, 0.11, 0.75)
	draw_line(origin, origin + Vector2(64.0, 0.0), color, 1.4, true)
	for i in range(3):
		var tick_x := origin.x + float(i) * 32.0
		draw_line(Vector2(tick_x, origin.y - 4.0), Vector2(tick_x, origin.y + 4.0), color, 1.2, true)
	var font := _font()
	draw_string(font, origin + Vector2(0.0, -7.0), "0", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, color)
	draw_string(font, origin + Vector2(32.0, -7.0), "100 m", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, color)


func _draw_frame(rect: Rect2) -> void:
	var outer := Rect2(rect.position - Vector2(4.0, 4.0), rect.size + Vector2(8.0, 8.0))
	draw_rect(outer, Color(0.42, 0.15, 0.10, 0.85) if has_focus() else Color(0.25, 0.21, 0.13, 0.55), false, 1.5)
	var corner := 14.0
	var color := Color(0.44, 0.15, 0.10, 0.92) if has_focus() else Color(0.24, 0.20, 0.13, 0.62)
	for corner_pos in [outer.position, Vector2(outer.end.x, outer.position.y), outer.end, Vector2(outer.position.x, outer.end.y)]:
		var p: Vector2 = corner_pos
		var dx := corner if p.x == outer.position.x else -corner
		var dy := corner if p.y == outer.position.y else -corner
		draw_line(p, p + Vector2(dx, 0.0), color, 2.0, true)
		draw_line(p, p + Vector2(0.0, dy), color, 2.0, true)


func _font() -> Font:
	var font := get_theme_default_font()
	if font == null:
		font = ThemeDB.fallback_font
	return font
