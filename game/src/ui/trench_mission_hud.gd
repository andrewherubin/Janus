extends CanvasLayer

## Minimal atmospheric HUD for the WW1 trench mission: objective tracker,
## tactical compass, phase clock, sparse banner/briefing, health/stamina,
## ammo/state, interaction prompt, hit marker, damage vignette and result card.

const CompassScript = preload("res://game/src/ui/trench_compass.gd")
const FONT_COLOR := Color(0.93, 0.90, 0.80, 0.95)
const FONT_DIM := Color(0.82, 0.79, 0.70, 0.72)
const FONT_DANGER := Color(0.95, 0.48, 0.36, 0.96)

var root: Control
var objective_label: Label
var phase_label: Label
var clock_label: Label
var wave_label: Label
var banner_label: Label
var banner_sub_label: Label
var prompt_label: Label
var ammo_label: Label
var reserve_label: Label
var weapon_state_label: Label
var status_label: Label
var compass: Control
var health_bar: ProgressBar
var stamina_bar: ProgressBar
var hit_marker: Label
var vignette: ColorRect
var vignette_mat: ShaderMaterial
var briefing_panel: Control
var briefing_title: Label
var briefing_body: Label
var briefing_keys: Label
var result_panel: Control
var result_title: Label
var result_reason: Label
var result_stats: Label
var result_hint: Label

var _banner_t: float = 0.0
var _banner_duration: float = 0.0
var _hit_t: float = 0.0
var _damage_flash: float = 0.0
var _low_health: float = 0.0
var _briefing_visible: bool = false
var _briefing_timer: float = 0.0
var _result_visible: bool = false
var _approved_style: StyleBoxFlat
var _bar_bg: StyleBoxFlat


func _ready() -> void:
	layer = 20
	_build()


func _make_label(text: String, font_size: int, color: Color = FONT_COLOR, shadow: bool = true) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	if shadow:
		l.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.65))
		l.add_theme_constant_override("shadow_offset_x", 1)
		l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _build() -> void:
	root = Control.new()
	root.name = "HudRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	vignette = ColorRect.new()
	vignette.name = "Vignette"
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette_mat = ShaderMaterial.new()
	var sh: Shader = Shader.new()
	sh.code = "shader_type canvas_item;\nuniform float damage = 0.0;\nuniform float low_health = 0.0;\nvoid fragment() {\n\tvec2 uv = UV - vec2(0.5);\n\tfloat d = smoothstep(0.22, 0.78, length(uv) * 1.35);\n\tfloat a = clamp(d * (damage * 0.9 + low_health * 0.55), 0.0, 0.92);\n\tCOLOR = vec4(0.26, 0.03, 0.02, a);\n}\n"
	vignette_mat.shader = sh
	vignette.material = vignette_mat
	root.add_child(vignette)

	objective_label = _make_label("", 15)
	objective_label.position = Vector2(26.0, 44.0)
	objective_label.size = Vector2(420.0, 150.0)
	root.add_child(objective_label)

	phase_label = _make_label("", 16, FONT_COLOR)
	phase_label.position = Vector2(26.0, 12.0)
	phase_label.size = Vector2(390.0, 22.0)
	root.add_child(phase_label)

	compass = CompassScript.new()
	compass.name = "Compass"
	compass.set_anchors_preset(Control.PRESET_CENTER_TOP)
	compass.position = Vector2(-160.0, 14.0)
	root.add_child(compass)
	compass.font = ThemeDB.fallback_font

	clock_label = _make_label("", 15, FONT_COLOR)
	clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clock_label.position = Vector2(-160.0, 66.0)
	clock_label.size = Vector2(320.0, 22.0)
	clock_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	clock_label.position = Vector2(-160.0, 66.0)
	root.add_child(clock_label)

	wave_label = _make_label("", 14, FONT_DANGER)
	wave_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wave_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	wave_label.position = Vector2(-240.0, 90.0)
	wave_label.size = Vector2(480.0, 22.0)
	root.add_child(wave_label)

	banner_label = _make_label("", 34, Color(0.96, 0.92, 0.80, 0.95))
	banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner_label.position = Vector2(-360.0, 138.0)
	banner_label.size = Vector2(720.0, 46.0)
	banner_label.modulate.a = 0.0
	root.add_child(banner_label)
	banner_sub_label = _make_label("", 15, FONT_DIM)
	banner_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_sub_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner_sub_label.position = Vector2(-360.0, 182.0)
	banner_sub_label.size = Vector2(720.0, 24.0)
	banner_sub_label.modulate.a = 0.0
	root.add_child(banner_sub_label)

	# bottom-left vitals
	health_bar = ProgressBar.new()
	health_bar.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	health_bar.position = Vector2(28.0, -76.0)
	health_bar.size = Vector2(210.0, 14.0)
	health_bar.show_percentage = false
	health_bar.max_value = 100.0
	health_bar.value = 100.0
	style_bar(health_bar, Color(0.62, 0.22, 0.18))
	root.add_child(health_bar)
	stamina_bar = ProgressBar.new()
	stamina_bar.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	stamina_bar.position = Vector2(28.0, -54.0)
	stamina_bar.size = Vector2(210.0, 9.0)
	stamina_bar.show_percentage = false
	stamina_bar.max_value = 100.0
	stamina_bar.value = 100.0
	style_bar(stamina_bar, Color(0.72, 0.66, 0.44))
	root.add_child(stamina_bar)
	status_label = _make_label("", 13, FONT_DIM)
	status_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	status_label.position = Vector2(28.0, -108.0)
	status_label.size = Vector2(320.0, 22.0)
	root.add_child(status_label)

	# bottom-right weapon
	ammo_label = _make_label("", 32, FONT_COLOR)
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ammo_label.position = Vector2(-260.0, -96.0)
	ammo_label.size = Vector2(232.0, 40.0)
	root.add_child(ammo_label)
	reserve_label = _make_label("", 15, FONT_DIM)
	reserve_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	reserve_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	reserve_label.position = Vector2(-260.0, -54.0)
	reserve_label.size = Vector2(232.0, 22.0)
	root.add_child(reserve_label)
	weapon_state_label = _make_label("", 13, FONT_DIM)
	weapon_state_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	weapon_state_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	weapon_state_label.position = Vector2(-300.0, -124.0)
	weapon_state_label.size = Vector2(272.0, 22.0)
	root.add_child(weapon_state_label)

	hit_marker = _make_label("×", 30, Color(0.98, 0.95, 0.86, 0.95))
	hit_marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hit_marker.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hit_marker.set_anchors_preset(Control.PRESET_CENTER)
	hit_marker.position = Vector2(-20.0, -24.0)
	hit_marker.size = Vector2(40.0, 40.0)
	hit_marker.modulate.a = 0.0
	root.add_child(hit_marker)

	prompt_label = _make_label("", 16, Color(0.96, 0.92, 0.80, 0.95))
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt_label.position = Vector2(-360.0, -148.0)
	prompt_label.size = Vector2(720.0, 26.0)
	root.add_child(prompt_label)

	_build_briefing()
	_build_result()


func style_bar(bar: ProgressBar, fill_color: Color) -> void:
	_bar_bg = StyleBoxFlat.new()
	_bar_bg.bg_color = Color(0.06, 0.06, 0.05, 0.62)
	_bar_bg.border_color = Color(0.72, 0.68, 0.56, 0.25)
	_bar_bg.set_border_width_all(1)
	bar.add_theme_stylebox_override("background", _bar_bg)
	_approved_style = StyleBoxFlat.new()
	_approved_style.bg_color = fill_color
	_approved_style.border_color = Color(0.0, 0.0, 0.0, 0.0)
	bar.add_theme_stylebox_override("fill", _approved_style)


func _build_briefing() -> void:
	briefing_panel = Control.new()
	briefing_panel.name = "Briefing"
	briefing_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	briefing_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(briefing_panel)
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(0.03, 0.035, 0.03, 0.58)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	briefing_panel.add_child(shade)
	briefing_title = _make_label("", 38, Color(0.96, 0.92, 0.80, 0.96))
	briefing_title.position = Vector2(84.0, 118.0)
	briefing_title.size = Vector2(1000.0, 48.0)
	briefing_panel.add_child(briefing_title)
	briefing_body = _make_label("", 18, FONT_COLOR)
	briefing_body.position = Vector2(84.0, 178.0)
	briefing_body.size = Vector2(820.0, 150.0)
	briefing_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	briefing_panel.add_child(briefing_body)
	briefing_keys = _make_label("", 15, FONT_DIM)
	briefing_keys.position = Vector2(84.0, 356.0)
	briefing_keys.size = Vector2(1080.0, 120.0)
	briefing_keys.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	briefing_panel.add_child(briefing_keys)
	briefing_panel.visible = false


func _build_result() -> void:
	result_panel = Control.new()
	result_panel.name = "Result"
	result_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	result_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(result_panel)
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(0.02, 0.025, 0.022, 0.72)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result_panel.add_child(shade)
	result_title = _make_label("", 42, FONT_COLOR)
	result_title.position = Vector2(84.0, 140.0)
	result_title.size = Vector2(1100.0, 54.0)
	result_panel.add_child(result_title)
	result_reason = _make_label("", 20, FONT_DIM)
	result_reason.position = Vector2(84.0, 202.0)
	result_reason.size = Vector2(1000.0, 30.0)
	result_panel.add_child(result_reason)
	result_stats = _make_label("", 17, FONT_COLOR)
	result_stats.position = Vector2(84.0, 252.0)
	result_stats.size = Vector2(900.0, 180.0)
	result_panel.add_child(result_stats)
	result_hint = _make_label("", 15, FONT_DIM)
	result_hint.position = Vector2(84.0, 470.0)
	result_hint.size = Vector2(900.0, 24.0)
	result_panel.add_child(result_hint)
	result_panel.visible = false


func show_briefing(title: String, body: String, keys: String, duration: float = 7.0) -> void:
	briefing_title.text = title
	briefing_body.text = body
	briefing_keys.text = keys
	briefing_panel.visible = true
	_briefing_visible = true
	_briefing_timer = duration


func hide_briefing() -> void:
	briefing_panel.visible = false
	_briefing_visible = false
	_briefing_timer = 0.0


func show_banner(title: String, subtitle: String = "", duration: float = 3.6) -> void:
	banner_label.text = title
	banner_sub_label.text = subtitle
	_banner_t = 0.0
	_banner_duration = maxf(0.3, duration)
	banner_label.modulate.a = 0.0
	banner_sub_label.modulate.a = 0.0


func show_prompt(text: String) -> void:
	prompt_label.text = text


func show_hit_marker() -> void:
	_hit_t = 0.18
	hit_marker.modulate.a = 0.95


func flash_damage(amount: float = 1.0) -> void:
	_damage_flash = clampf(_damage_flash + amount, 0.0, 1.0)


func show_result(data: Dictionary) -> void:
	_result_visible = true
	result_panel.visible = true
	result_title.text = str(data.get("title", "MISSION COMPLETE"))
	result_title.add_theme_color_override("font_color", Color(0.95, 0.86, 0.62, 0.96) if bool(data.get("victory", false)) else Color(0.92, 0.55, 0.44, 0.96))
	result_reason.text = str(data.get("reason_text", ""))
	result_stats.text = str(data.get("stats_text", ""))
	result_hint.text = str(data.get("hint", "Esc / click to leave"))
	hide_briefing()


func result_visible() -> bool:
	return _result_visible


func hide_result() -> void:
	_result_visible = false
	result_panel.visible = false


func refresh(s: Dictionary) -> void:
	objective_label.text = str(s.get("objectives_text", ""))
	phase_label.text = str(s.get("phase_label", ""))
	clock_label.text = str(s.get("clock_text", ""))
	wave_label.text = str(s.get("wave_text", ""))
	ammo_label.text = str(s.get("ammo_text", ""))
	reserve_label.text = str(s.get("reserve_text", ""))
	weapon_state_label.text = str(s.get("weapon_state_text", ""))
	status_label.text = str(s.get("status_text", ""))
	health_bar.value = float(s.get("health", 100.0))
	health_bar.max_value = maxf(1.0, float(s.get("max_health", 100.0)))
	stamina_bar.value = float(s.get("stamina", 100.0))
	compass.update_bearings(
		float(s.get("bearing_deg", 0.0)),
		s.get("objective_bearings", []) as Array,
		s.get("objective_ranges", []) as Array
	)
	_low_health = clampf(1.0 - float(s.get("health", 100.0)) / maxf(1.0, float(s.get("max_health", 100.0))) * 2.2, 0.0, 1.0)
	if bool(s.get("downed", false)):
		_low_health = 1.0


func advance(dt: float) -> void:
	var delta: float = maxf(0.0, dt)
	if _banner_duration > 0.0:
		_banner_t += delta
		var tin: float = clampf(_banner_t / 0.35, 0.0, 1.0)
		var tout: float = clampf((_banner_duration - _banner_t) / 0.6, 0.0, 1.0)
		var a: float = minf(tin, tout)
		banner_label.modulate.a = a
		banner_sub_label.modulate.a = a
		if _banner_t >= _banner_duration:
			_banner_duration = 0.0
			banner_label.modulate.a = 0.0
			banner_sub_label.modulate.a = 0.0
	if _hit_t > 0.0:
		_hit_t = maxf(0.0, _hit_t - delta)
		hit_marker.modulate.a = clampf(_hit_t / 0.18, 0.0, 1.0)
	_damage_flash = maxf(0.0, _damage_flash - delta * 1.9)
	vignette_mat.set_shader_parameter("damage", clampf(_damage_flash, 0.0, 1.0))
	vignette_mat.set_shader_parameter("low_health", _low_health)
	if _briefing_visible:
		_briefing_timer -= delta
		if _briefing_timer <= 0.0:
			hide_briefing()
