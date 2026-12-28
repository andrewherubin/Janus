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
	var accent: Color = colors["accent"]
	draw_rect(Rect2(Vector2.ZERO, size), colors["background"], true)
	_draw_backdrop_detail(w, h, accent)
	# Shoulders, collar and uniform block.
	draw_rect(Rect2(w * 0.12, h * 0.69, w * 0.76, h * 0.31), colors["uniform"], true)
	draw_rect(Rect2(w * 0.12, h * 0.69, w * 0.76, h * 0.035), colors["uniform"].lightened(0.16), true)
	draw_rect(Rect2(w * 0.43, h * 0.60, w * 0.14, h * 0.14), colors["skin"].darkened(0.18), true)
	draw_rect(Rect2(w * 0.39, h * 0.71, w * 0.22, h * 0.035), colors["uniform"].darkened(0.30), true)
	draw_line(Vector2(w * 0.26, h * 0.72), Vector2(w * 0.34, h * 0.94), colors["uniform"].darkened(0.28), 2.0)
	draw_line(Vector2(w * 0.74, h * 0.72), Vector2(w * 0.66, h * 0.94), colors["uniform"].darkened(0.28), 2.0)
	var center := Vector2(w * 0.5, h * 0.46)
	var radius := minf(w, h) * 0.17
	var skin: Color = colors["skin"]
	draw_circle(center, radius, skin)
	draw_arc(center, radius, 0.25, 1.35, 12, skin.lightened(0.16), maxf(1.0, w * 0.015))
	var helmet: Color = colors["helmet"]
	match _merc.helmet_variant:
		"brodie", "brodie_netted":
			# Wide shallow Brodie bowl and flat brim.
			draw_circle(Vector2(center.x, center.y - radius * 0.42), radius * 1.04, helmet)
			draw_rect(Rect2(w * 0.31, h * 0.405, w * 0.38, h * 0.018), helmet.darkened(0.14), true)
			draw_rect(Rect2(w * 0.30, h * 0.395, w * 0.40, h * 0.018), helmet.lightened(0.08), true)
			draw_arc(Vector2(center.x, center.y - radius * 0.42), radius * 1.0, PI * 1.10, PI * 1.90, 12, helmet.lightened(0.28), 1.2)
			if _merc.helmet_variant == "brodie_netted":
				draw_line(Vector2(w * 0.33, h * 0.34), Vector2(w * 0.67, h * 0.44), helmet.lightened(0.25), 1.2)
				draw_line(Vector2(w * 0.67, h * 0.34), Vector2(w * 0.33, h * 0.44), helmet.lightened(0.25), 1.2)
		"stahlhelm", "stahlhelm_netted":
			# Deeper German helmet with flared neck guard, visor and vents.
			draw_circle(Vector2(center.x, center.y - radius * 0.46), radius * 1.10, helmet)
			draw_rect(Rect2(w * 0.31, h * 0.395, w * 0.38, h * 0.032), helmet.darkened(0.16), true)
			draw_rect(Rect2(w * 0.35, h * 0.355, w * 0.30, h * 0.020), helmet.lightened(0.12), true)
			draw_circle(Vector2(w * 0.39, h * 0.355), maxf(1.2, w * 0.008), helmet.darkened(0.32))
			draw_circle(Vector2(w * 0.61, h * 0.355), maxf(1.2, w * 0.008), helmet.darkened(0.32))
			if _merc.helmet_variant == "stahlhelm_netted":
				draw_line(Vector2(w * 0.34, h * 0.33), Vector2(w * 0.66, h * 0.43), helmet.lightened(0.25), 1.2)
				draw_line(Vector2(w * 0.66, h * 0.33), Vector2(w * 0.34, h * 0.43), helmet.lightened(0.25), 1.2)
		"field_cap":
			draw_circle(Vector2(center.x, center.y - radius * 0.72), radius * 1.02, helmet)
			draw_rect(Rect2(w * 0.31, h * 0.36, w * 0.38, h * 0.035), helmet.darkened(0.2), true)
			draw_rect(Rect2(w * 0.36, h * 0.415, w * 0.28, h * 0.016), helmet.lightened(0.18), true)
		"netted":
			draw_circle(Vector2(center.x, center.y - radius * 0.45), radius * 1.18, helmet)
			draw_line(Vector2(w * 0.30, h * 0.36), Vector2(w * 0.70, h * 0.48), helmet.lightened(0.25), 1.5)
			draw_line(Vector2(w * 0.70, h * 0.36), Vector2(w * 0.30, h * 0.48), helmet.lightened(0.25), 1.5)
			draw_arc(Vector2(center.x, center.y - radius * 0.45), radius * 1.16, PI * 1.1, PI * 1.9, 12, helmet.lightened(0.30), 1.2)
		_:
			draw_circle(Vector2(center.x, center.y - radius * 0.44), radius * 1.08, helmet)
			draw_rect(Rect2(w * 0.31, h * 0.405, w * 0.38, h * 0.020), helmet.darkened(0.14), true)
	draw_circle(Vector2(w * 0.43, h * 0.47), maxf(1.5, w * 0.012), Color(0.12, 0.10, 0.08, 1.0))
	draw_circle(Vector2(w * 0.57, h * 0.47), maxf(1.5, w * 0.012), Color(0.12, 0.10, 0.08, 1.0))
	draw_line(Vector2(w * 0.44, h * 0.535), Vector2(w * 0.56, h * 0.535), skin.darkened(0.34), maxf(1.0, w * 0.01))
	_draw_gear_marker(w, h, accent)
	draw_rect(Rect2(w * 0.12, h * 0.93, w * 0.76, h * 0.045), accent, true)
	_draw_corner_brackets(w, h, accent)


func _draw_backdrop_detail(w: float, h: float, accent: Color) -> void:
	# Subtle filing-card grid, diagonal corner stripes and inner vignette.
	for i in range(1, 4):
		var x := w * float(i) / 4.0
		draw_line(Vector2(x, 0.0), Vector2(x, h), Color(1.0, 1.0, 1.0, 0.028), 1.0)
	for i in range(1, 4):
		var y := h * float(i) / 4.0
		draw_line(Vector2(0.0, y), Vector2(w, y), Color(1.0, 1.0, 1.0, 0.028), 1.0)
	var stripe := Color(accent.r, accent.g, accent.b, 0.16)
	for i in range(4):
		var offset := float(i) * w * 0.06
		draw_line(Vector2(0.0, h * 0.12 + offset), Vector2(w * 0.14 + offset, 0.0), stripe, 1.0)
		draw_line(Vector2(w - w * 0.14 - offset, h), Vector2(w - offset, h - h * 0.12), stripe, 1.0)
	draw_rect(Rect2(0.0, 0.0, w, h * 0.08), Color(0.0, 0.0, 0.0, 0.18), true)
	draw_rect(Rect2(0.0, 0.0, w * 0.07, h), Color(0.0, 0.0, 0.0, 0.16), true)
	draw_rect(Rect2(w * 0.93, 0.0, w * 0.07, h), Color(0.0, 0.0, 0.0, 0.16), true)


func _draw_corner_brackets(w: float, h: float, accent: Color) -> void:
	var color := Color(accent.r, accent.g, accent.b, 0.85)
	var inset := 2.5
	var arm := minf(w, h) * 0.16
	draw_line(Vector2(inset, inset), Vector2(inset + arm, inset), color, 1.6)
	draw_line(Vector2(inset, inset), Vector2(inset, inset + arm), color, 1.6)
	draw_line(Vector2(w - inset, inset), Vector2(w - inset - arm, inset), color, 1.6)
	draw_line(Vector2(w - inset, inset), Vector2(w - inset, inset + arm), color, 1.6)
	draw_line(Vector2(inset, h - inset), Vector2(inset + arm, h - inset), color, 1.6)
	draw_line(Vector2(inset, h - inset), Vector2(inset, h - inset - arm), color, 1.6)
	draw_line(Vector2(w - inset, h - inset), Vector2(w - inset - arm, h - inset), color, 1.6)
	draw_line(Vector2(w - inset, h - inset), Vector2(w - inset, h - inset - arm), color, 1.6)
	draw_rect(Rect2(0.0, 0.0, w, h), accent, false, 2.0)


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
		"demo_charges", "demolition_satchel":
			for i in range(3):
				draw_rect(Rect2(w * (0.28 + 0.12 * i), h * 0.78, w * 0.08, h * 0.11), Color(0.38, 0.16, 0.12, 1.0), true)
		"wire_cutters", "entrenching_tool":
			draw_line(Vector2(w * 0.62, h * 0.74), Vector2(w * 0.74, h * 0.95), Color(0.34, 0.24, 0.14, 1.0), 4.0)
			draw_line(Vector2(w * 0.60, h * 0.85), Vector2(w * 0.76, h * 0.82), Color(0.42, 0.44, 0.46, 1.0), 3.0)
		"field_telephone":
			draw_rect(Rect2(w * 0.60, h * 0.72, w * 0.16, h * 0.19), Color(0.20, 0.22, 0.18, 1.0), true)
			draw_line(Vector2(w * 0.73, h * 0.73), Vector2(w * 0.79, h * 0.56), Color(0.12, 0.13, 0.12, 1.0), 2.0)
		"first_aid_satchel":
			draw_rect(Rect2(w * 0.60, h * 0.76, w * 0.22, h * 0.15), Color(0.42, 0.38, 0.25, 1.0), true)
			draw_rect(Rect2(w * 0.665, h * 0.78, w * 0.09, h * 0.09), Color(0.86, 0.85, 0.79, 1.0), true)
			draw_line(Vector2(w * 0.71, h * 0.79), Vector2(w * 0.71, h * 0.86), Color(0.74, 0.14, 0.12, 1.0), 2.0)
			draw_line(Vector2(w * 0.68, h * 0.825), Vector2(w * 0.74, h * 0.825), Color(0.74, 0.14, 0.12, 1.0), 2.0)
		"smoke_bomb":
			draw_rect(Rect2(w * 0.41, h * 0.78, w * 0.07, h * 0.12), Color(0.40, 0.42, 0.40, 1.0), true)
			draw_rect(Rect2(w * 0.52, h * 0.78, w * 0.07, h * 0.12), Color(0.34, 0.36, 0.34, 1.0), true)
		_:
			draw_rect(Rect2(w * 0.44, h * 0.78, w * 0.12, h * 0.07), accent, true)
