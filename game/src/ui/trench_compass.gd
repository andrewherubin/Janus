extends Control

## Minimal tactical compass strip: heading ticks/cardinals, objective diamond
## markers with index/range (active marker highlighted), and rust contact
## markers for nearby hostiles.

const COL_CARDINAL := Color(0.96, 0.90, 0.74, 0.98)
const COL_TICK := Color(0.90, 0.82, 0.60, 0.62)
const COL_TICK_MINOR := Color(0.88, 0.79, 0.56, 0.28)
const COL_ACTIVE := Color(1.0, 0.84, 0.46, 1.0)
const COL_SECONDARY := Color(0.90, 0.84, 0.68, 0.62)
const COL_CONTACT := Color(0.96, 0.52, 0.34, 0.98)
const COL_SHADOW := Color(0.0, 0.0, 0.0, 0.82)
const COL_ACTIVE_TEXT := Color(1.0, 0.93, 0.72, 0.99)

var bearing_deg: float = 0.0
var objective_bearings: Array = []
var objective_ranges: Array = []
var objective_indices: Array = []
var active_index: int = 0
var contact_bearings: Array = []
var font: Font = null
var strip_width: float = 420.0
var strip_height: float = 66.0
var fov_deg: float = 130.0
var font_size_main: int = 15
var font_size_small: int = 11
var font_size_tiny: int = 9


func _ready() -> void:
	custom_minimum_size = Vector2(strip_width, strip_height)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(strip_width, strip_height)


func update_bearings(
	p_bearing_deg: float,
	p_objectives: Array,
	p_ranges: Array,
	p_active_index: int = 0,
	p_contacts: Array = [],
	p_indices: Array = []
) -> void:
	bearing_deg = fposmod(p_bearing_deg, 360.0)
	objective_bearings = p_objectives
	objective_ranges = p_ranges
	active_index = p_active_index
	contact_bearings = p_contacts
	objective_indices = p_indices
	queue_redraw()


func _draw_text(f: Font, pos: Vector2, text: String, align: int, width: float, font_size: int, color: Color) -> void:
	draw_string(f, pos + Vector2(1.0, 2.0), text, align, width, font_size, COL_SHADOW)
	draw_string(f, pos, text, align, width, font_size, color)


func _draw_diamond(center: Vector2, half: float, color: Color, filled: bool) -> void:
	var pts: PackedVector2Array = PackedVector2Array([
		center + Vector2(0.0, -half), center + Vector2(half, 0.0),
		center + Vector2(0.0, half), center + Vector2(-half, 0.0),
	])
	if filled:
		draw_colored_polygon(pts, color)
		pts.append(pts[0])
		draw_polyline(pts, Color(0.05, 0.05, 0.04, 0.85), 1.0, true)
	else:
		pts.append(pts[0])
		draw_polyline(pts, color, 1.5, true)


func _draw() -> void:
	var f: Font = font if font != null else ThemeDB.fallback_font
	var w: float = size.x
	var h: float = size.y
	var cx: float = w * 0.5
	var px_per_deg: float = w / fov_deg
	var line_y: float = h - 13.0
	# Subtle field strip backdrop and brass hairlines.
	draw_rect(Rect2(0.0, 0.0, w, h), Color(0.030, 0.034, 0.030, 0.52))
	draw_line(Vector2(0.0, 1.0), Vector2(w, 1.0), Color(0.86, 0.76, 0.52, 0.24), 1.0)
	draw_line(Vector2(0.0, h - 1.0), Vector2(w, h - 1.0), Color(0.86, 0.76, 0.52, 0.24), 1.0)
	# Heading strip.
	draw_line(Vector2(0.0, line_y), Vector2(w, line_y), Color(0.86, 0.76, 0.52, 0.54), 1.0)
	var start_deg: int = int(floor((bearing_deg - fov_deg * 0.5) / 5.0)) * 5
	for d in range(start_deg, start_deg + int(fov_deg) + 10, 5):
		var rel: float = wrapf(float(d) - bearing_deg, -180.0, 180.0)
		if absf(rel) > fov_deg * 0.5:
			continue
		var x: float = cx + rel * px_per_deg
		var major: bool = posmod(d, 15) == 0
		var tick_h: float = 9.0 if major else 4.0
		draw_line(Vector2(x, line_y - tick_h), Vector2(x, line_y), COL_TICK if major else COL_TICK_MINOR, 1.0)
		var nd: int = posmod(d, 360)
		if posmod(d, 90) == 0:
			var card: String = "N"
			if nd == 90:
				card = "E"
			elif nd == 180:
				card = "S"
			elif nd == 270:
				card = "W"
			_draw_text(f, Vector2(x - 10.0, line_y - 14.0), card, HORIZONTAL_ALIGNMENT_CENTER, 20.0, font_size_main, COL_CARDINAL)
		elif posmod(d, 45) == 0:
			var inter: String = "NE"
			if nd == 135:
				inter = "SE"
			elif nd == 225:
				inter = "SW"
			elif nd == 315:
				inter = "NW"
			_draw_text(f, Vector2(x - 12.0, line_y - 12.0), inter, HORIZONTAL_ALIGNMENT_CENTER, 24.0, font_size_tiny, Color(0.86, 0.80, 0.64, 0.68))
	# Centre heading caret + active guide line.
	draw_line(Vector2(cx, 2.0), Vector2(cx, line_y + 1.0), Color(0.96, 0.90, 0.74, 0.10), 1.0)
	draw_colored_polygon(PackedVector2Array([
		Vector2(cx, line_y + 1.0), Vector2(cx - 5.0, line_y + 10.0), Vector2(cx + 5.0, line_y + 10.0),
	]), COL_CARDINAL)
	# Contact markers (rust triangles under the strip).
	for i in range(contact_bearings.size()):
		var cb: float = float(contact_bearings[i])
		var rel_c: float = wrapf(cb - bearing_deg, -180.0, 180.0)
		var clamped_c: float = clampf(rel_c, -fov_deg * 0.47, fov_deg * 0.47)
		var ex: float = cx + clamped_c * px_per_deg
		draw_colored_polygon(PackedVector2Array([
			Vector2(ex, line_y + 2.0), Vector2(ex + 4.0, line_y + 10.0), Vector2(ex - 4.0, line_y + 10.0),
		]), COL_CONTACT)
	# Objective marker row above the strip. Secondary markers are drawn first
	# and edge-clamped markers stagger inward so the active marker stays legible.
	var marker_order: Array = []
	var left_clamped: int = 0
	var right_clamped: int = 0
	var clamp_limit: float = fov_deg * 0.46
	var marker_ox: Array = []
	var marker_off: Array = []
	for i in range(objective_bearings.size()):
		var rel_p: float = wrapf(float(objective_bearings[i]) - bearing_deg, -180.0, 180.0)
		var clamped_p: float = clampf(rel_p, -clamp_limit, clamp_limit)
		var ox_p: float = cx + clamped_p * px_per_deg
		var off_p: bool = absf(rel_p) > clamp_limit
		if off_p:
			if rel_p < 0.0:
				ox_p = 12.0 + float(left_clamped) * 86.0
				left_clamped += 1
			else:
				ox_p = w - 12.0 - float(right_clamped) * 86.0
				right_clamped += 1
		ox_p = clampf(ox_p, 10.0, w - 10.0)
		marker_ox.append(ox_p)
		marker_off.append(off_p)
		if i != active_index:
			marker_order.append(i)
	if active_index >= 0 and active_index < objective_bearings.size():
		marker_order.append(active_index)
	for i in marker_order:
		var ob: float = float(objective_bearings[i])
		var rel_o: float = wrapf(ob - bearing_deg, -180.0, 180.0)
		var is_active: bool = i == active_index
		var off_edge: bool = bool(marker_off[i])
		var ox: float = float(marker_ox[i])
		var col: Color = COL_ACTIVE if is_active else COL_SECONDARY
		var marker_y: float = 12.0
		# Active objective gets a stronger stem so it reads at a glance.
		if is_active:
			draw_line(Vector2(ox, marker_y + 7.0), Vector2(ox, line_y - 10.0), Color(1.0, 0.84, 0.46, 0.30), 1.0)
		_draw_diamond(Vector2(ox, marker_y), 7.5 if is_active else 4.0, col, is_active)
		if off_edge:
			var dir_x: float = 1.0 if rel_o > 0.0 else -1.0
			draw_colored_polygon(PackedVector2Array([
				Vector2(ox + dir_x * 12.0, marker_y), Vector2(ox + dir_x * 6.0, marker_y - 4.5), Vector2(ox + dir_x * 6.0, marker_y + 4.5),
			]), col)
		if i < objective_ranges.size():
			var idx_txt: String = str(objective_indices[i]) if i < objective_indices.size() else ""
			var dist_txt: String = "%dm" % maxi(0, int(round(float(objective_ranges[i]))))
			var rtxt: String = dist_txt
			if idx_txt != "":
				rtxt = "%s %s" % [idx_txt, dist_txt] if is_active else idx_txt
			var tx: float = clampf(ox - 46.0, 2.0, w - 94.0)
			var ty: float = 28.0
			var fsize: int = font_size_small if is_active else font_size_tiny
			var tcol: Color = COL_ACTIVE_TEXT if is_active else Color(0.86, 0.80, 0.64, 0.66)
			_draw_text(f, Vector2(tx, ty), rtxt, HORIZONTAL_ALIGNMENT_CENTER, 92.0, fsize, tcol)
			# For active marker, show distance on a second line only when index exists.
			if is_active and idx_txt != "" and idx_txt != dist_txt:
				_draw_text(f, Vector2(tx, ty + 12.0), dist_txt, HORIZONTAL_ALIGNMENT_CENTER, 92.0, font_size_tiny, Color(0.96, 0.89, 0.72, 0.90))
