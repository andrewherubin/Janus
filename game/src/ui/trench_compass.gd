extends Control

## Minimal tactical compass strip: heading ticks/cardinals + objective bearings.

var bearing_deg: float = 0.0
var objective_bearings: Array = []
var range_m: Array = []
var font: Font = null
var strip_width: float = 320.0
var strip_height: float = 34.0
var fov_deg: float = 120.0


func _ready() -> void:
	custom_minimum_size = Vector2(strip_width, strip_height)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(strip_width, strip_height)


func update_bearings(p_bearing_deg: float, p_objectives: Array, p_ranges: Array) -> void:
	bearing_deg = fposmod(p_bearing_deg, 360.0)
	objective_bearings = p_objectives
	range_m = p_ranges
	queue_redraw()


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	var cx: float = w * 0.5
	var cy: float = h * 0.5
	var px_per_deg: float = w / fov_deg
	draw_line(Vector2(0.0, cy + 11.0), Vector2(w, cy + 11.0), Color(0.85, 0.82, 0.72, 0.35), 1.0)
	var start_deg: int = int(floor((bearing_deg - fov_deg * 0.5) / 5.0)) * 5
	for d in range(start_deg, start_deg + int(fov_deg) + 10, 5):
		var rel: float = wrapf(float(d) - bearing_deg, -180.0, 180.0)
		if absf(rel) > fov_deg * 0.5:
			continue
		var x: float = cx + rel * px_per_deg
		var major: bool = posmod(d, 15) == 0
		var tick_h: float = 8.0 if major else 4.0
		draw_line(Vector2(x, cy + 11.0 - tick_h), Vector2(x, cy + 11.0), Color(0.86, 0.84, 0.76, 0.55 if major else 0.32), 1.0)
		if posmod(d, 90) == 0:
			var card: String = "N"
			var nd: int = posmod(d, 360)
			if nd == 90:
				card = "E"
			elif nd == 180:
				card = "S"
			elif nd == 270:
				card = "W"
			draw_string(font, Vector2(x - 5.0, cy - 1.0), card, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, Color(0.93, 0.90, 0.80, 0.92))
		elif posmod(d, 45) == 0:
			draw_line(Vector2(x, cy + 11.0), Vector2(x, cy - 2.0), Color(0.90, 0.86, 0.74, 0.6), 1.0)
	# centre marker
	draw_colored_polygon(PackedVector2Array([Vector2(cx, cy + 13.0), Vector2(cx - 4.0, cy + 20.0), Vector2(cx + 4.0, cy + 20.0)]), Color(0.93, 0.90, 0.80, 0.9))
	for i in range(objective_bearings.size()):
		var ob: float = float(objective_bearings[i])
		var rel_o: float = wrapf(ob - bearing_deg, -180.0, 180.0)
		var clamped: float = clampf(rel_o, -fov_deg * 0.48, fov_deg * 0.48)
		var ox: float = cx + clamped * px_per_deg
		var col: Color = Color(0.95, 0.78, 0.34, 0.95)
		draw_colored_polygon(PackedVector2Array([Vector2(ox, cy - 12.0), Vector2(ox + 5.0, cy - 7.0), Vector2(ox, cy - 2.0), Vector2(ox - 5.0, cy - 7.0)]), col)
		if i < range_m.size():
			var rtxt: String = "%dm" % int(round(float(range_m[i])))
			draw_string(font, Vector2(ox - 14.0, cy + 33.0), rtxt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, Color(0.93, 0.88, 0.74, 0.86))
