extends CanvasLayer

## Minimal atmospheric HUD for the WW1 trench mission: khaki/brass palette,
## objective tracker, tactical compass, phase clock, sparse banner/briefing,
## health/stamina, ammo/state, interaction prompt, transient hit marker, damage
## vignette and an atmospheric debrief card. Gameplay HUD is hidden while the
## briefing or result card is visible.

const CompassScript = preload("res://game/src/ui/trench_compass.gd")
const MovementRules = preload("res://game/src/rules/ww1_movement_rules.gd")
const FONT_COLOR := Color(0.92, 0.87, 0.74, 0.97)
const FONT_BRASS := Color(0.89, 0.73, 0.42, 0.98)
const FONT_DIM := Color(0.76, 0.72, 0.60, 0.80)
const FONT_DANGER := Color(0.93, 0.49, 0.34, 0.97)
const SHADE_COLOR := Color(0.030, 0.034, 0.030, 0.62)

var root: Control
var gameplay_root: Control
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
var briefing_kicker: Label
var briefing_title: Label
var briefing_body: Label
var briefing_keys: Label
var result_panel: Control
var result_kicker: Label
var result_title: Label
var result_subtitle: Label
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


func _ready() -> void:
	layer = 20
	_build()


func _make_label(text: String, font_size: int, color: Color = FONT_COLOR, shadow: bool = true) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	if shadow:
		l.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.70))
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

	gameplay_root = Control.new()
	gameplay_root.name = "GameplayHud"
	gameplay_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	gameplay_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(gameplay_root)

	vignette = ColorRect.new()
	vignette.name = "Vignette"
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette_mat = ShaderMaterial.new()
	var sh: Shader = Shader.new()
	sh.code = "shader_type canvas_item;\nuniform float damage = 0.0;\nuniform float low_health = 0.0;\nvoid fragment() {\n\tvec2 uv = UV - vec2(0.5);\n\tfloat d = smoothstep(0.22, 0.78, length(uv) * 1.35);\n\tfloat a = clamp(d * (damage * 0.9 + low_health * 0.55), 0.0, 0.92);\n\tCOLOR = vec4(0.26, 0.03, 0.02, a);\n}\n"
	vignette_mat.shader = sh
	vignette.material = vignette_mat
	gameplay_root.add_child(vignette)

	phase_label = _make_label("", 18, FONT_BRASS)
	phase_label.position = Vector2(26.0, 14.0)
	phase_label.size = Vector2(380.0, 26.0)
	gameplay_root.add_child(phase_label)

	objective_label = _make_label("", 17, FONT_COLOR)
	objective_label.position = Vector2(26.0, 46.0)
	objective_label.size = Vector2(390.0, 140.0)
	objective_label.add_theme_constant_override("line_spacing", 4)
	gameplay_root.add_child(objective_label)

	compass = CompassScript.new()
	compass.name = "Compass"
	compass.set_anchors_preset(Control.PRESET_CENTER_TOP)
	compass.position = Vector2(-170.0, 12.0)
	compass.size = Vector2(340.0, 38.0)
	compass.strip_width = 340.0
	compass.strip_height = 38.0
	compass.font_size_main = 14
	compass.font_size_small = 12
	gameplay_root.add_child(compass)
	compass.font = ThemeDB.fallback_font

	clock_label = _make_label("", 16, FONT_COLOR)
	clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clock_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	clock_label.position = Vector2(-210.0, 72.0)
	clock_label.size = Vector2(420.0, 22.0)
	gameplay_root.add_child(clock_label)

	wave_label = _make_label("", 15, FONT_BRASS)
	wave_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wave_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	wave_label.position = Vector2(-260.0, 98.0)
	wave_label.size = Vector2(520.0, 22.0)
	gameplay_root.add_child(wave_label)

	banner_label = _make_label("", 32, Color(0.93, 0.87, 0.72, 0.97))
	banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner_label.position = Vector2(-360.0, 142.0)
	banner_label.size = Vector2(720.0, 44.0)
	banner_label.modulate.a = 0.0
	gameplay_root.add_child(banner_label)
	banner_sub_label = _make_label("", 17, FONT_DIM)
	banner_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_sub_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner_sub_label.position = Vector2(-360.0, 186.0)
	banner_sub_label.size = Vector2(720.0, 26.0)
	banner_sub_label.modulate.a = 0.0
	gameplay_root.add_child(banner_sub_label)

	# bottom-left vitals
	health_bar = ProgressBar.new()
	health_bar.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	health_bar.position = Vector2(28.0, -78.0)
	health_bar.size = Vector2(224.0, 15.0)
	health_bar.show_percentage = false
	health_bar.max_value = 100.0
	health_bar.value = 100.0
	style_bar(health_bar, Color(0.55, 0.20, 0.16))
	gameplay_root.add_child(health_bar)
	stamina_bar = ProgressBar.new()
	stamina_bar.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	stamina_bar.position = Vector2(28.0, -55.0)
	stamina_bar.size = Vector2(224.0, 10.0)
	stamina_bar.show_percentage = false
	stamina_bar.max_value = MovementRules.MAX_STAMINA
	stamina_bar.value = MovementRules.MAX_STAMINA
	style_bar(stamina_bar, Color(0.62, 0.54, 0.34))
	gameplay_root.add_child(stamina_bar)
	status_label = _make_label("", 15, FONT_DIM)
	status_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	status_label.position = Vector2(28.0, -112.0)
	status_label.size = Vector2(340.0, 24.0)
	gameplay_root.add_child(status_label)

	# bottom-right weapon
	ammo_label = _make_label("", 38, FONT_COLOR)
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ammo_label.position = Vector2(-300.0, -104.0)
	ammo_label.size = Vector2(272.0, 46.0)
	gameplay_root.add_child(ammo_label)
	reserve_label = _make_label("", 16, FONT_DIM)
	reserve_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	reserve_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	reserve_label.position = Vector2(-300.0, -56.0)
	reserve_label.size = Vector2(272.0, 24.0)
	gameplay_root.add_child(reserve_label)
	weapon_state_label = _make_label("", 14, FONT_BRASS)
	weapon_state_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	weapon_state_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	weapon_state_label.position = Vector2(-340.0, -134.0)
	weapon_state_label.size = Vector2(312.0, 24.0)
	gameplay_root.add_child(weapon_state_label)

	hit_marker = _make_label("×", 32, Color(0.98, 0.93, 0.80, 0.95))
	hit_marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hit_marker.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hit_marker.set_anchors_preset(Control.PRESET_CENTER)
	hit_marker.position = Vector2(-20.0, -24.0)
	hit_marker.size = Vector2(40.0, 40.0)
	hit_marker.modulate.a = 0.0
	gameplay_root.add_child(hit_marker)

	prompt_label = _make_label("", 18, Color(0.94, 0.88, 0.72, 0.97))
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt_label.position = Vector2(-360.0, -154.0)
	prompt_label.size = Vector2(720.0, 28.0)
	gameplay_root.add_child(prompt_label)

	_build_briefing()
	_build_result()


func style_bar(bar: ProgressBar, fill_color: Color) -> void:
	var bg: StyleBoxFlat = StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.05, 0.04, 0.66)
	bg.border_color = Color(0.72, 0.66, 0.48, 0.30)
	bg.set_border_width_all(1)
	bar.add_theme_stylebox_override("background", bg)
	var fill: StyleBoxFlat = StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.border_color = Color(0.0, 0.0, 0.0, 0.0)
	bar.add_theme_stylebox_override("fill", fill)


func _build_briefing() -> void:
	briefing_panel = Control.new()
	briefing_panel.name = "Briefing"
	briefing_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	briefing_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(briefing_panel)
	var shade: ColorRect = ColorRect.new()
	shade.color = SHADE_COLOR
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	briefing_panel.add_child(shade)
	var rule: ColorRect = ColorRect.new()
	rule.color = FONT_BRASS
	rule.position = Vector2(84.0, 118.0)
	rule.size = Vector2(76.0, 3.0)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	briefing_panel.add_child(rule)
	briefing_kicker = _make_label("JUNIPER TRENCH  ·  SEPTEMBER 1916", 14, FONT_BRASS)
	briefing_kicker.position = Vector2(84.0, 82.0)
	briefing_kicker.size = Vector2(900.0, 24.0)
	briefing_panel.add_child(briefing_kicker)
	briefing_title = _make_label("", 40, Color(0.94, 0.88, 0.72, 0.97))
	briefing_title.position = Vector2(84.0, 134.0)
	briefing_title.size = Vector2(1100.0, 52.0)
	briefing_panel.add_child(briefing_title)
	briefing_body = _make_label("", 20, FONT_COLOR)
	briefing_body.position = Vector2(84.0, 204.0)
	briefing_body.size = Vector2(840.0, 130.0)
	briefing_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	briefing_body.add_theme_constant_override("line_spacing", 5)
	briefing_panel.add_child(briefing_body)
	briefing_keys = _make_label("", 16, FONT_DIM)
	briefing_keys.position = Vector2(84.0, 368.0)
	briefing_keys.size = Vector2(1060.0, 110.0)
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
	shade.color = SHADE_COLOR
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result_panel.add_child(shade)
	var rule: ColorRect = ColorRect.new()
	rule.color = FONT_BRASS
	rule.position = Vector2(84.0, 146.0)
	rule.size = Vector2(76.0, 3.0)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result_panel.add_child(rule)
	result_kicker = _make_label("DEBRIEF  ·  JUNIPER TRENCH", 14, FONT_BRASS)
	result_kicker.position = Vector2(84.0, 108.0)
	result_kicker.size = Vector2(900.0, 24.0)
	result_panel.add_child(result_kicker)
	result_title = _make_label("", 44, FONT_COLOR)
	result_title.position = Vector2(84.0, 162.0)
	result_title.size = Vector2(1100.0, 56.0)
	result_panel.add_child(result_title)
	result_subtitle = _make_label("", 16, FONT_BRASS)
	result_subtitle.position = Vector2(84.0, 224.0)
	result_subtitle.size = Vector2(1100.0, 26.0)
	result_panel.add_child(result_subtitle)
	result_reason = _make_label("", 21, FONT_COLOR)
	result_reason.position = Vector2(84.0, 262.0)
	result_reason.size = Vector2(1000.0, 32.0)
	result_panel.add_child(result_reason)
	result_stats = _make_label("", 18, FONT_DIM)
	result_stats.position = Vector2(84.0, 322.0)
	result_stats.size = Vector2(900.0, 220.0)
	result_stats.add_theme_constant_override("line_spacing", 7)
	result_panel.add_child(result_stats)
	result_hint = _make_label("", 15, FONT_DIM)
	result_hint.position = Vector2(84.0, 560.0)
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
	gameplay_root.visible = false


func hide_briefing() -> void:
	briefing_panel.visible = false
	_briefing_visible = false
	_briefing_timer = 0.0
	if not _result_visible:
		gameplay_root.visible = true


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
	gameplay_root.visible = false
	briefing_panel.visible = false
	_briefing_visible = false
	result_title.text = str(data.get("title", "MISSION COMPLETE"))
	result_title.add_theme_color_override("font_color", Color(0.94, 0.88, 0.72, 0.97) if bool(data.get("victory", false)) else Color(0.93, 0.55, 0.42, 0.97))
	result_subtitle.text = str(data.get("subtitle", ""))
	result_reason.text = str(data.get("reason_text", ""))
	result_stats.text = str(data.get("stats_text", ""))
	result_hint.text = str(data.get("hint", "Esc / click - leave the line"))


func hide_result() -> void:
	_result_visible = false
	result_panel.visible = false
	gameplay_root.visible = true


func result_visible() -> bool:
	return _result_visible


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
	stamina_bar.max_value = maxf(1.0, float(s.get("max_stamina", MovementRules.MAX_STAMINA)))
	stamina_bar.value = float(s.get("stamina", MovementRules.MAX_STAMINA))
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
