class_name InkStamp
extends Control

## Slightly rotated double-rule ink/rubber stamp used on dossier, result and
## memorial sheets. Purely typographic/vector, no image assets, headless-safe.

var stamp_text: String = "FILED"
var ink_color: Color = Color(0.455, 0.155, 0.110, 0.86)
var angle_degrees: float = -5.0
var stamp_size: int = 13
var filled: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_refresh_size()
	queue_redraw()


func configure(text: String, color: Color = Color(0.455, 0.155, 0.110, 0.86), size_px: int = 13, angle: float = -5.0, is_filled: bool = false) -> void:
	stamp_text = text
	ink_color = color
	stamp_size = size_px
	angle_degrees = angle
	filled = is_filled
	_refresh_size()
	queue_redraw()


func _refresh_size() -> void:
	var font := UITheme.display_font()
	if font == null:
		font = ThemeDB.fallback_font
	var text_size := font.get_string_size(stamp_text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, stamp_size)
	custom_minimum_size = Vector2(text_size.x + 22.0, float(stamp_size) + 14.0)


func _draw() -> void:
	if stamp_text.strip_edges() == "":
		return
	var font := UITheme.display_font()
	if font == null:
		font = ThemeDB.fallback_font
	var upper := stamp_text.to_upper()
	var text_size := font.get_string_size(upper, HORIZONTAL_ALIGNMENT_LEFT, -1, stamp_size)
	var center := size * 0.5
	draw_set_transform(center, deg_to_rad(angle_degrees), Vector2.ONE)
	var rect := Rect2(-text_size.x * 0.5 - 9.0, -text_size.y * 0.5 - 4.0, text_size.x + 18.0, text_size.y + 8.0)
	if filled:
		draw_rect(rect, Color(ink_color.r, ink_color.g, ink_color.b, 0.88), true)
		draw_string(font, Vector2(-text_size.x * 0.5, text_size.y * 0.30), upper, HORIZONTAL_ALIGNMENT_LEFT, -1, stamp_size, Color(0.96, 0.92, 0.82, 1.0))
	else:
		draw_rect(rect, Color(ink_color.r, ink_color.g, ink_color.b, 0.055), true)
		draw_rect(rect, Color(ink_color.r, ink_color.g, ink_color.b, 0.78), false, 1.8)
		draw_rect(rect.grow(-3.0), Color(ink_color.r, ink_color.g, ink_color.b, 0.34), false, 1.0)
		draw_string(font, Vector2(-text_size.x * 0.5, text_size.y * 0.30), upper, HORIZONTAL_ALIGNMENT_LEFT, -1, stamp_size, ink_color)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
