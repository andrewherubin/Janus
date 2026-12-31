extends CanvasLayer

## Atmospheric WW1 trench mission HUD: khaki/brass palette, clear objective
## card (headline + distance + action hint + numbered checklist), tactical
## compass with objective/contact markers, phase/wave clock, screen-space
## objective pointer, health/stamina, ammo/state, interaction prompt pill,
## hit marker, damage vignette, structured briefing and result debrief card.
## Gameplay HUD is hidden while the briefing or result card is visible.

const CompassScript = preload("res://game/src/ui/trench_compass.gd")
const GuidanceOverlayScript = preload("res://game/src/ui/trench_guidance_overlay.gd")
const MovementRules = preload("res://game/src/rules/ww1_movement_rules.gd")
const FONT_COLOR := Color(0.94, 0.90, 0.79, 0.98)
const FONT_BRASS := Color(0.92, 0.76, 0.44, 0.99)
const FONT_DIM := Color(0.79, 0.75, 0.64, 0.86)
const FONT_DANGER := Color(0.97, 0.56, 0.38, 0.99)
const FONT_DONE := Color(0.72, 0.84, 0.56, 0.94)
const SHADE_COLOR := Color(0.030, 0.034, 0.030, 0.62)
const PANEL_BG := Color(0.028, 0.032, 0.028, 0.60)
const PANEL_BG_DANGER := Color(0.09, 0.04, 0.03, 0.64)
const PANEL_BORDER := Color(0.86, 0.76, 0.52, 0.36)
const PANEL_BORDER_DANGER := Color(0.96, 0.52, 0.34, 0.58)
const MAX_CHECK_ROWS := 6

const BAR_HEALTH_NORMAL := Color(0.72, 0.22, 0.18)
const BAR_HEALTH_CRITICAL := Color(0.95, 0.45, 0.30)
const BAR_HEALTH_BG := Color(0.20, 0.06, 0.05)
const BAR_STAMINA_NORMAL := Color(0.78, 0.66, 0.42)
const BAR_STAMINA_LOW := Color(0.92, 0.72, 0.30)
const BAR_STAMINA_BG := Color(0.18, 0.16, 0.10)
const BAR_BORDER := Color(0.72, 0.66, 0.48, 0.40)
const BAR_LOW_HEALTH: float = 0.30
const BAR_LOW_STAMINA: float = 0.25

## Deterministic pulse value for time-based HUD motion. Under the reduced-motion
## accessibility setting the animated value freezes to its base (no flicker/bob),
## keeping the HUD relaxed for motion-sensitive players; otherwise it oscillates
## in `base ± amp` at `speed` rad/ms. Pure and headless-safe.
static func motion_pulse(base: float, amp: float, speed: float, reduced: bool) -> float:
	if reduced:
		return base
	return base + amp * sin(Time.get_ticks_msec() * speed)

var root: Control
var gameplay_root: Control
var objective_panel: Panel
var phase_label: Label
var objective_headline: Label
var objective_sub: Label
var objective_hint: Label
var objective_sep: ColorRect
var checklist_labels: Array[Label] = []
var optional_label: Label
var clock_label: Label
var wave_label: Label
var banner_label: Label
var banner_sub_label: Label
var prompt_panel: Panel
var prompt_label: Label
var prompt_hold_ring: ProgressBar
var zone_panel: Panel
var zone_label: Label
var ammo_label: Label
var reserve_label: Label
var weapon_state_label: Label
var status_label: Label
var kills_label: Label
var compass: Control
var guide_overlay: Control
var health_bar: ProgressBar
var stamina_bar: ProgressBar
var health_fill: StyleBoxFlat
var stamina_fill: StyleBoxFlat
var hit_marker: Control
var kill_marker: Label
var downed_label: Label
var damage_dir_markers: Array[Label] = []
var vignette: ColorRect
var vignette_mat: ShaderMaterial
var briefing_panel: Control
var briefing_kicker: Label
var briefing_title: Label
var briefing_body: Label
var briefing_steps: Label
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
var _kill_t: float = 0.0
var _damage_flash: float = 0.0
var _low_health: float = 0.0
var _briefing_visible: bool = false
var _briefing_timer: float = 0.0
var _result_visible: bool = false
var _zone_blend: float = 0.0
var _zone_target: float = 0.0
var _zone_danger: float = 0.0
var _objective_danger: bool = false
var _pressure_flash: float = 0.0
var _damage_dir_t: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _checklist_tone: Dictionary = {
	"active": FONT_BRASS,
	"done": FONT_DONE,
	"pending": FONT_DIM,
	"danger": FONT_DANGER,
	"muted": Color(0.70, 0.67, 0.58, 0.68),
}


func _ready() -> void:
	layer = 20
	_build()


func _make_label(text: String, font_size: int, color: Color = FONT_COLOR, shadow: bool = true) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", UITheme.accessibility_text_color(color))
	if shadow:
		l.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.74))
		l.add_theme_constant_override("shadow_offset_x", 1)
		l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _make_panel_style(bg: Color, border: Color, radius: int = 3) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.border_width_left = 3
	sb.set_corner_radius_all(radius)
	_hc_strengthen(sb)
	return sb


## High-contrast accessibility: brighten the panel border and thicken the accent
## rail so card edges stay readable without the muted alpha.
func _hc_strengthen(sb: StyleBoxFlat) -> void:
	if sb == null or not UITheme.high_contrast_active():
		return
	sb.border_color = Color(sb.border_color.r, sb.border_color.g, sb.border_color.b, minf(1.0, sb.border_color.a + 0.3))
	sb.border_width_left = maxi(sb.border_width_left, 4)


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
	sh.code = "shader_type canvas_item;\nuniform float damage = 0.0;\nuniform float low_health = 0.0;\nuniform float zone_alpha = 0.0;\nuniform float zone_danger = 0.0;\nvoid fragment() {\n\tvec2 uv = UV - vec2(0.5);\n\tfloat d = smoothstep(0.22, 0.78, length(uv) * 1.35);\n\tfloat da = clamp(d * (damage * 0.9 + low_health * 0.55), 0.0, 0.92);\n\tfloat frame = smoothstep(0.34, 0.495, abs(uv.x)) + smoothstep(0.34, 0.495, abs(uv.y));\n\tfloat za = clamp(frame * zone_alpha * 0.16, 0.0, 0.28);\n\tvec3 zcol = mix(vec3(0.80, 0.68, 0.36), vec3(0.82, 0.42, 0.26), zone_danger);\n\tfloat a = da + za * (1.0 - da);\n\tvec3 col = mix(zcol, vec3(0.26, 0.03, 0.02), clamp(da / max(a, 0.001), 0.0, 1.0));\n\tCOLOR = vec4(col, a);\n}\n"
	vignette_mat.shader = sh
	vignette.material = vignette_mat
	gameplay_root.add_child(vignette)

	guide_overlay = GuidanceOverlayScript.new()
	guide_overlay.name = "ObjectivePointer"
	guide_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	guide_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gameplay_root.add_child(guide_overlay)

	# Top-left objective card: compact hierarchy (phase kicker -> headline -> action/sub -> hint -> checklist).
	objective_panel = Panel.new()
	objective_panel.name = "ObjectiveCard"
	objective_panel.position = Vector2(18.0, 14.0)
	objective_panel.size = Vector2(378.0, 236.0)
	objective_panel.add_theme_stylebox_override("panel", _make_panel_style(PANEL_BG, PANEL_BORDER))
	objective_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gameplay_root.add_child(objective_panel)

	phase_label = _make_label("", 12, FONT_DIM)
	phase_label.position = Vector2(32.0, 22.0)
	phase_label.size = Vector2(350.0, 18.0)
	phase_label.clip_text = true
	gameplay_root.add_child(phase_label)

	objective_headline = _make_label("", 24, FONT_COLOR)
	objective_headline.position = Vector2(32.0, 40.0)
	objective_headline.size = Vector2(350.0, 32.0)
	objective_headline.clip_text = true
	gameplay_root.add_child(objective_headline)

	objective_sub = _make_label("", 16, FONT_BRASS)
	objective_sub.position = Vector2(32.0, 72.0)
	objective_sub.size = Vector2(350.0, 22.0)
	objective_sub.clip_text = true
	gameplay_root.add_child(objective_sub)

	objective_hint = _make_label("", 14, FONT_DIM)
	objective_hint.position = Vector2(32.0, 96.0)
	objective_hint.size = Vector2(350.0, 34.0)
	objective_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective_hint.clip_text = true
	objective_hint.max_lines_visible = 2
	objective_hint.add_theme_constant_override("line_spacing", 1)
	gameplay_root.add_child(objective_hint)

	objective_sep = ColorRect.new()
	objective_sep.color = Color(0.86, 0.76, 0.52, 0.26)
	objective_sep.position = Vector2(32.0, 136.0)
	objective_sep.size = Vector2(350.0, 1.0)
	objective_sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gameplay_root.add_child(objective_sep)

	for i in range(MAX_CHECK_ROWS):
		var row: Label = _make_label("", 15, FONT_COLOR)
		row.position = Vector2(32.0, 142.0 + float(i) * 20.0)
		row.size = Vector2(350.0, 20.0)
		row.clip_text = true
		row.visible = false
		gameplay_root.add_child(row)
		checklist_labels.append(row)

	optional_label = _make_label("", 12, Color(0.72, 0.69, 0.60, 0.82))
	optional_label.position = Vector2(32.0, 264.0)
	optional_label.size = Vector2(350.0, 18.0)
	optional_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	optional_label.clip_text = true
	optional_label.max_lines_visible = 1
	gameplay_root.add_child(optional_label)

	# Top-centre compass + phase clock.
	compass = CompassScript.new()
	compass.name = "Compass"
	compass.set_anchors_preset(Control.PRESET_CENTER_TOP)
	compass.position = Vector2(-210.0, 8.0)
	compass.size = Vector2(420.0, 66.0)
	compass.strip_width = 420.0
	compass.strip_height = 66.0
	compass.font_size_main = 15
	compass.font_size_small = 11
	gameplay_root.add_child(compass)
	compass.font = ThemeDB.fallback_font

	clock_label = _make_label("", 17, FONT_COLOR)
	clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clock_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	clock_label.position = Vector2(-320.0, 78.0)
	clock_label.size = Vector2(640.0, 23.0)
	gameplay_root.add_child(clock_label)

	wave_label = _make_label("", 15, FONT_BRASS)
	wave_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wave_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	wave_label.position = Vector2(-340.0, 102.0)
	wave_label.size = Vector2(680.0, 22.0)
	gameplay_root.add_child(wave_label)

	banner_label = _make_label("", 28, Color(0.95, 0.89, 0.74, 0.98))
	banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner_label.position = Vector2(-390.0, 132.0)
	banner_label.size = Vector2(780.0, 40.0)
	banner_label.modulate.a = 0.0
	gameplay_root.add_child(banner_label)
	banner_sub_label = _make_label("", 16, FONT_DIM)
	banner_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_sub_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner_sub_label.position = Vector2(-390.0, 174.0)
	banner_sub_label.size = Vector2(780.0, 24.0)
	banner_sub_label.modulate.a = 0.0
	gameplay_root.add_child(banner_sub_label)

	# Bottom-left vitals.
	# Health glyph label.
	var health_glyph: Label = _make_label("H", 14, BAR_HEALTH_NORMAL)
	health_glyph.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	health_glyph.position = Vector2(4.0, -78.0)
	health_glyph.size = Vector2(22.0, 15.0)
	health_glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gameplay_root.add_child(health_glyph)

	health_bar = ProgressBar.new()
	health_bar.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	health_bar.position = Vector2(28.0, -78.0)
	health_bar.size = Vector2(224.0, 15.0)
	health_bar.show_percentage = false
	health_bar.max_value = 100.0
	health_bar.value = 100.0
	health_fill = style_bar(health_bar, BAR_HEALTH_NORMAL, BAR_HEALTH_BG)
	gameplay_root.add_child(health_bar)
	# Stamina glyph label.
	var stamina_glyph: Label = _make_label("S", 14, BAR_STAMINA_NORMAL)
	stamina_glyph.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	stamina_glyph.position = Vector2(4.0, -55.0)
	stamina_glyph.size = Vector2(22.0, 10.0)
	stamina_glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gameplay_root.add_child(stamina_glyph)

	stamina_bar = ProgressBar.new()
	stamina_bar.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	stamina_bar.position = Vector2(28.0, -55.0)
	stamina_bar.size = Vector2(224.0, 10.0)
	stamina_bar.show_percentage = false
	stamina_bar.max_value = MovementRules.MAX_STAMINA
	stamina_bar.value = MovementRules.MAX_STAMINA
	stamina_fill = style_bar(stamina_bar, BAR_STAMINA_NORMAL, BAR_STAMINA_BG)
	gameplay_root.add_child(stamina_bar)
	status_label = _make_label("", 15, FONT_DIM)
	status_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	status_label.position = Vector2(28.0, -110.0)
	status_label.size = Vector2(380.0, 24.0)
	gameplay_root.add_child(status_label)

	kills_label = _make_label("", 14, FONT_DIM)
	kills_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	kills_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	kills_label.position = Vector2(-240.0, 16.0)
	kills_label.size = Vector2(216.0, 20.0)
	gameplay_root.add_child(kills_label)

	# Bottom-right weapon readout.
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
	weapon_state_label.position = Vector2(-340.0, -132.0)
	weapon_state_label.size = Vector2(312.0, 24.0)
	gameplay_root.add_child(weapon_state_label)

	hit_marker = Control.new()
	hit_marker.name = "HitMarker"
	hit_marker.set_anchors_preset(Control.PRESET_CENTER)
	hit_marker.position = Vector2(-20.0, -24.0)
	hit_marker.size = Vector2(40.0, 40.0)
	hit_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hit_marker.visible = false
	var hm_line1: Line2D = Line2D.new()
	hm_line1.name = "Line1"
	hm_line1.points = PackedVector2Array([Vector2(-16.0, -16.0), Vector2(16.0, 16.0)])
	hm_line1.width = 2.0
	hm_line1.default_color = Color(0.98, 0.30, 0.30, 0.95)
	hm_line1.begin_cap_mode = Line2D.LINE_CAP_ROUND
	hm_line1.end_cap_mode = Line2D.LINE_CAP_ROUND
	hit_marker.add_child(hm_line1)
	var hm_line2: Line2D = Line2D.new()
	hm_line2.name = "Line2"
	hm_line2.points = PackedVector2Array([Vector2(-16.0, 16.0), Vector2(16.0, -16.0)])
	hm_line2.width = 2.0
	hm_line2.default_color = Color(0.98, 0.30, 0.30, 0.95)
	hm_line2.begin_cap_mode = Line2D.LINE_CAP_ROUND
	hm_line2.end_cap_mode = Line2D.LINE_CAP_ROUND
	hit_marker.add_child(hm_line2)
	gameplay_root.add_child(hit_marker)

	kill_marker = _make_label("×", 44, Color(1.0, 0.82, 0.34, 0.98))
	kill_marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kill_marker.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	kill_marker.set_anchors_preset(Control.PRESET_CENTER)
	kill_marker.position = Vector2(-28.0, -34.0)
	kill_marker.size = Vector2(56.0, 56.0)
	kill_marker.modulate.a = 0.0
	gameplay_root.add_child(kill_marker)

	# Directional damage indicators (0=up,1=right,2=down,3=left).
	var dir_specs: Array = [
		{"text": "˄", "pos": Vector2(-18.0, -92.0), "size": Vector2(36.0, 28.0)},
		{"text": "˃", "pos": Vector2(56.0, -20.0), "size": Vector2(28.0, 36.0)},
		{"text": "˅", "pos": Vector2(-18.0, 56.0), "size": Vector2(36.0, 28.0)},
		{"text": "˂", "pos": Vector2(-84.0, -20.0), "size": Vector2(28.0, 36.0)},
	]
	for spec_v in dir_specs:
		var spec: Dictionary = spec_v as Dictionary
		var dlab: Label = _make_label(str(spec["text"]), 30, Color(0.95, 0.35, 0.24, 0.98))
		dlab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		dlab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		dlab.set_anchors_preset(Control.PRESET_CENTER)
		dlab.position = spec["pos"] as Vector2
		dlab.size = spec["size"] as Vector2
		dlab.modulate.a = 0.0
		gameplay_root.add_child(dlab)
		damage_dir_markers.append(dlab)

	downed_label = _make_label("", 26, Color(0.96, 0.48, 0.36, 0.98))
	downed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	downed_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	downed_label.position = Vector2(-260.0, -250.0)
	downed_label.size = Vector2(520.0, 36.0)
	downed_label.visible = false
	gameplay_root.add_child(downed_label)

	# Bottom-centre interaction prompt pill.
	prompt_panel = Panel.new()
	prompt_panel.name = "PromptPill"
	prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt_panel.position = Vector2(-350.0, -156.0)
	prompt_panel.size = Vector2(700.0, 42.0)
	var pill_style: StyleBoxFlat = StyleBoxFlat.new()
	pill_style.bg_color = Color(0.030, 0.034, 0.030, 0.74)
	pill_style.border_color = Color(0.86, 0.76, 0.52, 0.50)
	pill_style.set_border_width_all(1)
	pill_style.set_corner_radius_all(4)
	_hc_strengthen(pill_style)
	prompt_panel.add_theme_stylebox_override("panel", pill_style)
	prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_panel.visible = false
	gameplay_root.add_child(prompt_panel)
	prompt_label = _make_label("", 18, Color(0.97, 0.91, 0.75, 0.99))
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	prompt_label.position = Vector2(0.0, 0.0)
	prompt_label.size = Vector2(700.0, 42.0)
	prompt_label.clip_text = true
	prompt_panel.add_child(prompt_label)
	prompt_label.text = ""
	# Hold-progress ring around the keycap area.
	prompt_hold_ring = ProgressBar.new()
	prompt_hold_ring.name = "HoldRing"
	prompt_hold_ring.position = Vector2(20.0, 6.0)
	prompt_hold_ring.size = Vector2(30.0, 30.0)
	prompt_hold_ring.show_percentage = false
	prompt_hold_ring.max_value = 1.0
	prompt_hold_ring.value = 0.0
	prompt_hold_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_panel.add_child(prompt_hold_ring)

	zone_panel = Panel.new()
	zone_panel.name = "ZoneBadge"
	zone_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	zone_panel.position = Vector2(-260.0, -200.0)
	zone_panel.size = Vector2(520.0, 30.0)
	var zone_style: StyleBoxFlat = StyleBoxFlat.new()
	zone_style.bg_color = Color(0.045, 0.045, 0.035, 0.60)
	zone_style.border_color = Color(0.86, 0.76, 0.52, 0.55)
	zone_style.set_border_width_all(1)
	zone_style.set_corner_radius_all(3)
	_hc_strengthen(zone_style)
	zone_panel.add_theme_stylebox_override("panel", zone_style)
	zone_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	zone_panel.visible = false
	gameplay_root.add_child(zone_panel)
	zone_label = _make_label("", 15, FONT_BRASS)
	zone_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	zone_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	zone_label.position = Vector2(0.0, 0.0)
	zone_label.size = Vector2(520.0, 30.0)
	zone_label.clip_text = true
	zone_panel.add_child(zone_label)

	_build_briefing()
	_build_result()



func style_bar(bar: ProgressBar, fill_color: Color, bg_color: Color) -> StyleBoxFlat:
	var bg: StyleBoxFlat = StyleBoxFlat.new()
	bg.bg_color = bg_color
	bg.border_color = BAR_BORDER
	bg.set_border_width_all(1)
	bar.add_theme_stylebox_override("background", bg)
	var fill: StyleBoxFlat = StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.border_color = Color(0.0, 0.0, 0.0, 0.0)
	bar.add_theme_stylebox_override("fill", fill)
	return fill


func set_bar_fill(fill: StyleBoxFlat, color: Color) -> void:
	if fill == null:
		return
	fill.bg_color = color


func _format_zone_label(text: String, danger: bool, inside: bool) -> String:
	var upper: String = text.to_upper()
	if danger:
		return "! " + text
	if "NO MAN" in upper:
		# Crossing/warning zones: make the action readable but not alarmist.
		return "> " + text
	if inside:
		if "IN OBJECTIVE" in upper or "EXTRACTION" in upper:
			return "HOLD  " + text
		return "v " + text
	return "> " + text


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
	rule.position = Vector2(84.0, 94.0)
	rule.size = Vector2(76.0, 3.0)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	briefing_panel.add_child(rule)
	briefing_kicker = _make_label("JUNIPER TRENCH  .  SEPTEMBER 1916", 14, FONT_BRASS)
	briefing_kicker.position = Vector2(84.0, 58.0)
	briefing_kicker.size = Vector2(1100.0, 24.0)
	briefing_panel.add_child(briefing_kicker)
	briefing_title = _make_label("", 38, Color(0.95, 0.89, 0.74, 0.98))
	briefing_title.position = Vector2(84.0, 106.0)
	briefing_title.size = Vector2(1500.0, 50.0)
	briefing_panel.add_child(briefing_title)
	briefing_body = _make_label("", 20, FONT_COLOR)
	briefing_body.position = Vector2(84.0, 168.0)
	briefing_body.size = Vector2(1240.0, 96.0)
	briefing_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	briefing_body.add_theme_constant_override("line_spacing", 5)
	briefing_panel.add_child(briefing_body)
	briefing_steps = _make_label("", 18, Color(0.96, 0.90, 0.75, 0.97))
	briefing_steps.position = Vector2(84.0, 278.0)
	briefing_steps.size = Vector2(1320.0, 290.0)
	briefing_steps.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	briefing_steps.add_theme_constant_override("line_spacing", 9)
	briefing_steps.visible = false
	briefing_panel.add_child(briefing_steps)
	briefing_keys = _make_label("", 15, FONT_DIM)
	briefing_keys.position = Vector2(84.0, 590.0)
	briefing_keys.size = Vector2(1500.0, 80.0)
	briefing_keys.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	briefing_keys.add_theme_constant_override("line_spacing", 4)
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
	result_kicker = _make_label("DEBRIEF  .  JUNIPER TRENCH", 14, FONT_BRASS)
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


func show_briefing(title: String, body: String, keys: String, duration: float = 7.0, steps_text: String = "") -> void:
	briefing_title.text = title
	briefing_body.text = body
	briefing_keys.text = keys
	briefing_steps.text = steps_text
	briefing_steps.visible = steps_text != ""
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


func show_prompt(text: String, hold_progress: float = 0.0) -> void:
	prompt_label.text = text
	prompt_panel.visible = text != ""
	if prompt_hold_ring != null:
		prompt_hold_ring.value = clampf(hold_progress, 0.0, 1.0)
		prompt_hold_ring.visible = hold_progress > 0.0


func show_hit_marker() -> void:
	_hit_t = 0.16
	hit_marker.visible = true
	hit_marker.scale = Vector2(0.3, 0.3)
	hit_marker.modulate.a = 0.95


func _process(_delta: float) -> void:
	# Hit marker scale-in + fade-out animation.
	if hit_marker.visible:
		_hit_t = maxf(0.0, _hit_t - _delta)
		var progress: float = clampf(1.0 - _hit_t / 0.16, 0.0, 1.0)
		var scale_val: float = lerpf(0.3, 1.0, progress)
		hit_marker.scale = Vector2(scale_val, scale_val)
		hit_marker.modulate.a = lerpf(0.95, 0.0, progress)
		if _hit_t <= 0.0:
			hit_marker.visible = false


func show_kill_marker() -> void:
	_kill_t = 0.28
	kill_marker.modulate.a = 0.98
	kill_marker.scale = Vector2(1.15, 1.15)


func flash_damage(amount: float = 1.0) -> void:
	_damage_flash = clampf(_damage_flash + amount, 0.0, 1.0)


func show_damage_direction(angle_rad: float, amount: float = 1.0) -> void:
	# angle_rad: 0 = from above screen/up, PI/2 = from right, PI = from below, -PI/2 = from left
	# Map to 4 cardinal indicators.
	var a: float = wrapf(angle_rad, -PI, PI)
	var up_w: float = maxf(0.0, cos(a))
	var down_w: float = maxf(0.0, -cos(a))
	var right_w: float = maxf(0.0, sin(a))
	var left_w: float = maxf(0.0, -sin(a))
	var strength: float = clampf(0.35 + amount * 0.35, 0.25, 1.0)
	if up_w > 0.35:
		_damage_dir_t[0] = maxf(_damage_dir_t[0], strength * up_w)
	if right_w > 0.35:
		_damage_dir_t[1] = maxf(_damage_dir_t[1], strength * right_w)
	if down_w > 0.35:
		_damage_dir_t[2] = maxf(_damage_dir_t[2], strength * down_w)
	if left_w > 0.35:
		_damage_dir_t[3] = maxf(_damage_dir_t[3], strength * left_w)


func show_result(data: Dictionary) -> void:
	_result_visible = true
	result_panel.visible = true
	gameplay_root.visible = false
	briefing_panel.visible = false
	_briefing_visible = false
	result_title.text = str(data.get("title", "MISSION COMPLETE"))
	result_title.add_theme_color_override("font_color", UITheme.accessibility_text_color(Color(0.94, 0.88, 0.72, 0.97) if bool(data.get("victory", false)) else Color(0.93, 0.55, 0.42, 0.97)))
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


func _apply_checklist(rows: Array) -> void:
	var count: int = mini(rows.size(), MAX_CHECK_ROWS)
	for i in range(MAX_CHECK_ROWS):
		var row: Label = checklist_labels[i]
		if i >= count:
			row.visible = false
			continue
		var item: Dictionary = rows[i] as Dictionary
		row.visible = true
		var tone: String = str(item.get("tone", "pending"))
		# The mission already provides each row's status glyph (✓/▸/·/×/!) and a
		# text label (— DONE / HELD / UNDER ATTACK / LOST); render it verbatim so
		# the symbol is never doubled. Tone still colours the row for scannability.
		row.text = str(item.get("text", ""))
		row.add_theme_color_override("font_color", UITheme.accessibility_text_color(_checklist_tone.get(tone, FONT_DIM) as Color))
	var list_top: float = 142.0
	var row_h: float = 20.0
	var y: float = list_top + float(maxi(count, 1)) * row_h
	var opt_text: String = optional_label.text.strip_edges()
	if optional_label.visible and opt_text != "":
		optional_label.position = Vector2(32.0, y + 2.0)
		y += 20.0
	var panel_h: float = maxf(132.0, y + 10.0)
	objective_panel.size = Vector2(378.0, panel_h)
	# Keep separator aligned even when checklist is short.
	objective_sep.position.y = 136.0


func refresh(s: Dictionary) -> void:
	var danger: bool = bool(s.get("objective_danger", false))
	_objective_danger = danger
	phase_label.text = str(s.get("phase_label", ""))
	phase_label.add_theme_color_override("font_color", UITheme.accessibility_text_color(FONT_DANGER if danger else FONT_DIM))
	objective_headline.text = str(s.get("objective_headline", ""))
	objective_headline.add_theme_color_override("font_color", UITheme.accessibility_text_color(FONT_DANGER if danger else FONT_COLOR))
	objective_sub.text = str(s.get("objective_sub", ""))
	objective_sub.add_theme_color_override("font_color", UITheme.accessibility_text_color(FONT_DANGER if danger else FONT_BRASS))
	objective_hint.text = str(s.get("objective_hint", ""))
	objective_hint.add_theme_color_override("font_color", UITheme.accessibility_text_color(Color(0.92, 0.79, 0.68, 0.94) if danger else FONT_DIM))
	optional_label.text = str(s.get("optional_text", ""))
	optional_label.visible = optional_label.text != ""
	optional_label.add_theme_color_override("font_color", UITheme.accessibility_text_color(FONT_DONE if bool(s.get("optional_done", false)) else Color(0.72, 0.69, 0.60, 0.82)))
	var rows: Array = s.get("checklist_rows", []) as Array
	_apply_checklist(rows)
	# Pressure styling: keep it readable but unmistakable under counterattack/defense pressure.
	objective_panel.add_theme_stylebox_override("panel", _make_panel_style(PANEL_BG_DANGER if danger else PANEL_BG, PANEL_BORDER_DANGER if danger else PANEL_BORDER))
	objective_sep.color = Color(0.96, 0.56, 0.38, 0.42) if danger else Color(0.86, 0.76, 0.52, 0.26)
	clock_label.text = str(s.get("clock_text", ""))
	wave_label.text = str(s.get("wave_text", ""))
	var wave_upper: String = wave_label.text.to_upper()
	var wave_danger: bool = danger or ("COUNTERATTACK" in wave_upper) or ("UNDER ATTACK" in wave_upper) or ("PROBE ATTACK" in wave_upper) or ("WAVE" in wave_upper and "REPELLED" not in wave_upper and "BROKEN" not in wave_upper)
	wave_label.add_theme_color_override("font_color", UITheme.accessibility_text_color(FONT_DANGER if wave_danger else FONT_BRASS))
	clock_label.add_theme_color_override("font_color", UITheme.accessibility_text_color(Color(0.95, 0.90, 0.78, 0.96) if not wave_danger else Color(0.96, 0.84, 0.72, 0.96)))
	var ammo_text: String = str(s.get("ammo_text", ""))
	ammo_label.text = "# " + ammo_text if ammo_text != "" else ""
	reserve_label.text = str(s.get("reserve_text", ""))
	var weapon_state_text: String = str(s.get("weapon_state_text", ""))
	var weapon_glyph: String = ""
	if "RELOAD" in weapon_state_text.to_upper():
		weapon_glyph = "R "
	elif "BOLT" in weapon_state_text.to_upper():
		weapon_glyph = "B "
	elif "SPRINT" in weapon_state_text.to_upper() or "DOUBLE" in weapon_state_text.to_upper():
		weapon_glyph = ">> "
	elif "BAYONET" in weapon_state_text.to_upper():
		weapon_glyph = "+ "
	elif "DRY" in weapon_state_text.to_upper() or "EMPTY" in weapon_state_text.to_upper():
		weapon_glyph = "0 "
	elif "AIM" in weapon_state_text.to_upper():
		weapon_glyph = "@ "
	weapon_state_label.text = weapon_glyph + weapon_state_text
	weapon_state_label.add_theme_color_override("font_color", UITheme.accessibility_text_color(FONT_DANGER if ("EMPTY" in weapon_state_text.to_upper() or "RELOAD" in weapon_state_text.to_upper()) else FONT_BRASS))
	var status_text: String = str(s.get("status_text", ""))
	var status_glyph: String = ""
	if "DOWN" in status_text.to_upper() or "BLEED" in status_text.to_upper():
		status_glyph = "! "
	elif "CROUCH" in status_text.to_upper():
		status_glyph = "v "
	elif "DOUBLE" in status_text.to_upper() or "SPRINT" in status_text.to_upper():
		status_glyph = "> "
	elif "WALK" in status_text.to_upper():
		status_glyph = "-> "
	elif "STAND" in status_text.to_upper():
		status_glyph = "^ "
	status_label.text = status_glyph + status_text
	status_label.add_theme_color_override("font_color", UITheme.accessibility_text_color(FONT_DANGER if ("DOWN" in status_text.to_upper() or "BLEED" in status_text.to_upper() or "WINDED" in status_text.to_upper()) else FONT_DIM))
	var kills: int = int(s.get("kills", -1))
	kills_label.text = "Kills %d" % kills if kills >= 0 else ""
	var low_ammo: bool = bool(s.get("low_ammo", false))
	var empty_ammo: bool = bool(s.get("empty_ammo", false))
	ammo_label.add_theme_color_override("font_color", UITheme.accessibility_text_color(FONT_DANGER if empty_ammo else (FONT_BRASS if low_ammo else FONT_COLOR)))
	health_bar.value = float(s.get("health", 100.0))
	health_bar.max_value = maxf(1.0, float(s.get("max_health", 100.0)))
	stamina_bar.max_value = maxf(1.0, float(s.get("max_stamina", MovementRules.MAX_STAMINA)))
	stamina_bar.value = float(s.get("stamina", MovementRules.MAX_STAMINA))
	# Dynamic bar fill colour: health deepens toward critical when low; stamina
	# shifts to amber when exhausted, so vitals read at a glance without text.
	var health_ratio: float = clampf(float(s.get("health", 100.0)) / maxf(1.0, float(s.get("max_health", 100.0))), 0.0, 1.0)
	if health_ratio <= BAR_LOW_HEALTH:
		var crit: float = clampf(1.0 - health_ratio / BAR_LOW_HEALTH, 0.0, 1.0)
		var crit_color: Color = BAR_HEALTH_NORMAL.lerp(BAR_HEALTH_CRITICAL, crit)
		if UITheme.reduced_motion_active():
			# Keep the critical fill colour constant; no per-frame flicker.
			set_bar_fill(health_fill, crit_color)
		else:
			set_bar_fill(health_fill, crit_color * motion_pulse(0.85, 0.15, 0.006, false))
	else:
		set_bar_fill(health_fill, BAR_HEALTH_NORMAL)
	var stamina_ratio: float = clampf(float(s.get("stamina", MovementRules.MAX_STAMINA)) / maxf(1.0, float(s.get("max_stamina", MovementRules.MAX_STAMINA))), 0.0, 1.0)
	if stamina_ratio <= BAR_LOW_STAMINA:
		set_bar_fill(stamina_fill, BAR_STAMINA_LOW)
	else:
		set_bar_fill(stamina_fill, BAR_STAMINA_NORMAL)
	var downed: bool = bool(s.get("downed", false))
	var bleed: float = maxf(0.0, float(s.get("bleed_timer", 0.0)))
	downed_label.visible = downed and not _result_visible and not _briefing_visible
	downed_label.text = "BLEEDING OUT  %.1fs" % bleed if downed else ""
	compass.update_bearings(
		float(s.get("bearing_deg", 0.0)),
		s.get("objective_bearings", []) as Array,
		s.get("objective_ranges", []) as Array,
		int(s.get("compass_active_index", 0)),
		s.get("contact_bearings", []) as Array,
		s.get("objective_indices", []) as Array
	)
	guide_overlay.call("set_guidance", s.get("guide", {}) as Dictionary)
	var z_txt: String = str(s.get("zone_label", ""))
	var z_inside: bool = bool(s.get("zone_inside", false))
	_zone_target = 1.0 if z_inside and z_txt != "" else 0.0
	_zone_danger = 1.0 if bool(s.get("zone_danger", false)) else 0.0
	if z_txt != "":
		zone_label.text = _format_zone_label(z_txt, bool(s.get("zone_danger", false)), z_inside)
	zone_label.add_theme_color_override("font_color", UITheme.accessibility_text_color(FONT_DANGER if bool(s.get("zone_danger", false)) else (Color(0.86, 0.92, 0.72, 0.96) if z_inside else FONT_BRASS)))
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
	if _kill_t > 0.0:
		_kill_t = maxf(0.0, _kill_t - delta)
		var ka: float = clampf(_kill_t / 0.28, 0.0, 1.0)
		kill_marker.modulate.a = ka
		kill_marker.scale = Vector2.ONE * (1.0 + (1.0 - ka) * 0.35)
	_damage_flash = maxf(0.0, _damage_flash - delta * 1.9)
	for i in range(_damage_dir_t.size()):
		_damage_dir_t[i] = maxf(0.0, float(_damage_dir_t[i]) - delta * 1.7)
		if i < damage_dir_markers.size():
			damage_dir_markers[i].modulate.a = clampf(float(_damage_dir_t[i]), 0.0, 1.0)
	_zone_blend = move_toward(_zone_blend, _zone_target, delta * 5.0)
	var reduced: bool = UITheme.reduced_motion_active()
	var zone_pulse: float = motion_pulse(0.78, 0.22, 0.003, reduced)
	var low_pulse: float = _low_health * motion_pulse(0.85, 0.15, 0.006, reduced)
	vignette_mat.set_shader_parameter("damage", clampf(_damage_flash, 0.0, 1.0))
	vignette_mat.set_shader_parameter("low_health", clampf(low_pulse, 0.0, 1.0))
	vignette_mat.set_shader_parameter("zone_alpha", _zone_blend * zone_pulse)
	vignette_mat.set_shader_parameter("zone_danger", _zone_danger)
	zone_panel.visible = _zone_blend > 0.02 and zone_label.text != ""
	zone_panel.modulate.a = _zone_blend
	if downed_label.visible:
		downed_label.modulate.a = motion_pulse(0.72, 0.28, 0.005, reduced)
	guide_overlay.call("advance", delta)
	if _briefing_visible:
		_briefing_timer -= delta
		if _briefing_timer <= 0.0:
			hide_briefing()
