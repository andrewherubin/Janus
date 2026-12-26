class_name MercenaryPortrait
extends Control

## Generated head-and-shoulders portrait preview for a mercenary.

var _merc: MercenaryData = null


func _ready() -> void:
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(120, 120)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_merc(merc: MercenaryData) -> void:
	_merc = merc
	queue_redraw()


func get_merc() -> MercenaryData:
	return _merc


static func colors_for(merc: MercenaryData) -> Dictionary:
	if merc == null:
		return {
			"background": Color(0.12, 0.14, 0.12, 1.0),
			"uniform": Color(0.28, 0.31, 0.19, 1.0),
			"helmet": Color(0.23, 0.26, 0.18, 1.0),
			"skin": Color(0.57, 0.42, 0.29, 1.0),
			"accent": Color(0.91, 0.84, 0.58, 1.0),
		}
	var accent := IdentityRules.class_accent(merc.class_type)
	return {
		"background": accent.darkened(0.72),
		"uniform": IdentityRules.uniform_color(merc.uniform_palette),
		"helmet": IdentityRules.helmet_color(merc.helmet_variant, merc.uniform_palette),
		"skin": IdentityRules.skin_color(merc.skin_tone),
		"accent": accent,
	}


func _draw() -> void:
	if _merc == null:
		return
	var colors := colors_for(_merc)
	var w := size.x
	var h := size.y
	draw_rect(Rect2(Vector2.ZERO, size), colors["background"], true)
	draw_rect(Rect2(Vector2.ZERO, size), colors["accent"], false, 2.0)
	draw_rect(Rect2(w * 0.14, h * 0.70, w * 0.72, h * 0.30), colors["uniform"], true)
	var center := Vector2(w * 0.5, h * 0.46)
	var radius := minf(w, h) * 0.17
	var skin: Color = colors["skin"]
	draw_rect(Rect2(w * 0.42, h * 0.55, w * 0.16, h * 0.16), skin.darkened(0.12), true)
	draw_circle(center, radius, skin)
	var helmet: Color = colors["helmet"]
	match _merc.helmet_variant:
		"field_cap":
			draw_circle(Vector2(center.x, center.y - radius * 0.72), radius * 1.02, helmet)
			draw_rect(Rect2(w * 0.31, h * 0.36, w * 0.38, h * 0.035), helmet.darkened(0.2), true)
		"netted":
			draw_circle(Vector2(center.x, center.y - radius * 0.45), radius * 1.18, helmet)
			draw_line(Vector2(w * 0.30, h * 0.36), Vector2(w * 0.70, h * 0.48), helmet.lightened(0.25), 1.5)
			draw_line(Vector2(w * 0.70, h * 0.36), Vector2(w * 0.30, h * 0.48), helmet.lightened(0.25), 1.5)
		_:
			draw_circle(Vector2(center.x, center.y - radius * 0.42), radius * 1.16, helmet)
			draw_rect(Rect2(w * 0.36, h * 0.305, w * 0.28, h * 0.014), helmet.lightened(0.25), true)
	draw_circle(Vector2(w * 0.43, h * 0.47), maxf(1.5, w * 0.012), Color(0.12, 0.10, 0.08, 1.0))
	draw_circle(Vector2(w * 0.57, h * 0.47), maxf(1.5, w * 0.012), Color(0.12, 0.10, 0.08, 1.0))
	_draw_gear_marker(w, h, colors["accent"])
	draw_rect(Rect2(w * 0.14, h * 0.92, w * 0.72, h * 0.05), colors["accent"], true)


func _draw_gear_marker(w: float, h: float, accent: Color) -> void:
	match _merc.gear_variant:
		"ammo_bandolier":
			draw_line(Vector2(w * 0.27, h * 0.72), Vector2(w * 0.68, h * 0.94), Color(0.29, 0.19, 0.10, 1.0), 4.0)
			for i in range(3):
				draw_circle(Vector2(w * (0.40 + 0.08 * i), h * (0.79 + 0.05 * i)), maxf(2.0, w * 0.018), Color(0.86, 0.68, 0.28, 1.0))
		"armor_plate":
			draw_rect(Rect2(w * 0.34, h * 0.72, w * 0.32, h * 0.18), Color(0.31, 0.33, 0.35, 1.0), true)
		"medic_satchel":
			draw_rect(Rect2(w * 0.60, h * 0.76, w * 0.22, h * 0.15), Color(0.48, 0.44, 0.30, 1.0), true)
			draw_rect(Rect2(w * 0.665, h * 0.78, w * 0.09, h * 0.09), Color(0.86, 0.85, 0.79, 1.0), true)
			draw_line(Vector2(w * 0.71, h * 0.79), Vector2(w * 0.71, h * 0.86), Color(0.74, 0.14, 0.12, 1.0), 2.0)
			draw_line(Vector2(w * 0.68, h * 0.825), Vector2(w * 0.74, h * 0.825), Color(0.74, 0.14, 0.12, 1.0), 2.0)
		"radio_pack":
			draw_rect(Rect2(w * 0.60, h * 0.72, w * 0.16, h * 0.19), Color(0.20, 0.22, 0.18, 1.0), true)
			draw_line(Vector2(w * 0.73, h * 0.73), Vector2(w * 0.79, h * 0.56), Color(0.12, 0.13, 0.12, 1.0), 2.0)
		"binoculars":
			draw_circle(Vector2(w * 0.40, h * 0.82), maxf(3.0, w * 0.035), Color(0.20, 0.22, 0.24, 1.0))
			draw_circle(Vector2(w * 0.50, h * 0.82), maxf(3.0, w * 0.035), Color(0.20, 0.22, 0.24, 1.0))
		"camo_veil":
			draw_rect(Rect2(w * 0.20, h * 0.73, w * 0.14, h * 0.10), Color(0.22, 0.29, 0.15, 1.0), true)
			draw_rect(Rect2(w * 0.66, h * 0.74, w * 0.13, h * 0.11), Color(0.20, 0.27, 0.14, 1.0), true)
		"tool_pack":
			draw_rect(Rect2(w * 0.62, h * 0.76, w * 0.16, h * 0.13), Color(0.29, 0.19, 0.10, 1.0), true)
			draw_line(Vector2(w * 0.68, h * 0.72), Vector2(w * 0.72, h * 0.90), Color(0.55, 0.57, 0.58, 1.0), 2.5)
		"demo_charges":
			for i in range(3):
				draw_rect(Rect2(w * (0.28 + 0.12 * i), h * 0.78, w * 0.08, h * 0.11), Color(0.38, 0.16, 0.12, 1.0), true)
		_:
			draw_rect(Rect2(w * 0.44, h * 0.78, w * 0.12, h * 0.07), accent, true)
