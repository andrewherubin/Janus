extends Control

## Minimal tactical compass strip: heading ticks/cardinals + objective bearings.

var bearing_deg: float = 0.0
var objective_bearings: Array = []
var range_m: Array = []
var font: Font = null
var strip_width: float = 340.0
var strip_height: float = 38.0
var fov_deg: float = 120.0
var font_size_main: int = 14
var font_size_small: int = 12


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
	var line_y: float = cy + 8.0
	draw_line(Vector2(0.0, line_y), Vector2(w, line_y), Color(0.86, 0.76, 0.52, 0.38), 1.0)
	var start_deg: int = int(floor((bearing_deg - fov_deg * 0.5) / 5.0)) * 5
	for d in range(start_deg, start_deg + int(fov_deg) + 10, 5):
		var rel: float = wrapf(float(d) - bearing_deg, -180.0, 180.0)
		if absf(rel) > fov_deg * 0.5:
			continue
		var x: float = cx + rel * px_per_deg
		var major: bool = posmod(d, 15) == 0
		var tick_h: float = 8.0 if major else 4.0
		draw_line(Vector2(x, line_y - tick_h), Vector2(x, line_y), Color(0.88, 0.79, 0.56, 0.58 if major else 0.32), 1.0)
		if posmod(d, 90) == 0:
			var card: String = "N"
			var nd: int = posmod(d, 360)
			if nd == 90:
				card = "E"
			elif nd == 180:
				card = "S"
			elif nd == 270:
				card = "W"
			draw_string(font, Vector2(x - 5.0, cy - 3.0), card, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size_main, Color(0.94, 0.87, 0.70, 0.95))
		elif posmod(d, 45) == 0:
			draw_line(Vector2(x, line_y), Vector2(x, cy - 4.0), Color(0.90, 0.80, 0.58, 0.62), 1.0)
	# centre marker
	draw_colored_polygon(PackedVector2Array([Vector2(cx, line_y + 1.0), Vector2(cx - 4.0, line_y + 8.0), Vector2(cx + 4.0, line_y + 8.0)]), Color(0.94, 0.87, 0.70, 0.92))
	for i in range(objective_bearings.size()):
		var ob: float = float(objective_bearings[i])
		var rel_o: float = wrapf(ob - bearing_deg, -180.0, 180.0)
		var clamped: float = clampf(rel_o, -fov_deg * 0.48, fov_deg * 0.48)
		var ox: float = cx + clamped * px_per_deg
		var col: Color = Color(0.92, 0.72, 0.34, 0.97)
		draw_colored_polygon(PackedVector2Array([Vector2(ox, cy - 14.0), Vector2(ox + 5.0, cy - 9.0), Vector2(ox, cy - 4.0), Vector2(ox - 5.0, cy - 9.0)]), col)
		if i < range_m.size():
			var rtxt: String = "%dm" % int(round(float(range_m[i])))
			draw_string(font, Vector2(ox - 15.0, cy + 28.0), rtxt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size_small, Color(0.92, 0.84, 0.66, 0.90))
