class_name MissionHud
extends RefCounted

## Compact grounded-realism mission HUD: edge-hugging corner clusters, a tiny
## reticle, contextual prompt/progress, transient feed and restrained damage
## feedback. All layout tokens are defined against a 1080p reference; anchors keep
## the clusters pinned to the screen corners at 1280x720 and wider.

const LAYER := 2
const REFERENCE_HEIGHT := 1080.0
const MARGIN := 20
const TOP_MARGIN := 18

const OBJECTIVE_WIDTH := 268.0
const EVENT_WIDTH := 292.0
const WAYPOINT_WIDTH := 320.0
const BANNER_WIDTH := 420.0
const VITALS_WIDTH := 260.0
const WEAPON_WIDTH := 240.0
const PROMPT_WIDTH := 460.0
const DAMAGE_DIR_WIDTH := 280.0
const PROMPT_ANCHOR_Y := 0.70
const DAMAGE_DIR_ANCHOR_Y := 0.58
const MAX_HUD_SCALE := 1.15
const MIN_HUD_SCALE := 0.85

const FONT_MICRO := 11
const FONT_SMALL := 12
const FONT_BODY := 14
const FONT_AMMO := 22
const FONT_HP := 20
const FONT_BANNER := 17
const FONT_WAYPOINT := 13
const OUTLINE_SIZE := 3
const RETICLE_FONT_SIZE := 13
const SCOPE_OVERLAY_FADE_START := 0.55
const SCOPE_OVERLAY_FADE_END := 0.85
const SCOPE_APERTURE_RADIUS := 0.44
const SCOPE_SHADER_CODE := """
shader_type canvas_item;
uniform vec2 viewport_size = vec2(1280.0, 720.0);
uniform float alpha : hint_range(0.0, 1.0) = 0.0;
uniform float aperture_radius = 0.44;
uniform vec4 mask_color : source_color = vec4(0.012, 0.014, 0.011, 0.97);
uniform vec4 reticle_color : source_color = vec4(0.78, 0.74, 0.58, 0.64);
void fragment() {
	float min_dim = max(1.0, min(viewport_size.x, viewport_size.y));
	vec2 offset = (UV - vec2(0.5)) * viewport_size;
	float radius = min_dim * aperture_radius;
	float r = length(offset) / radius;
	float mask = smoothstep(0.965, 1.025, r) * alpha;
	float line = max(1.0, min_dim * 0.00105);
	float gap = min_dim * 0.012;
	float span = radius * 0.78;
	float h = (1.0 - smoothstep(0.0, line, abs(offset.y))) * step(gap, abs(offset.x)) * step(abs(offset.x), span);
	float v = (1.0 - smoothstep(0.0, line, abs(offset.x))) * step(gap, abs(offset.y)) * step(abs(offset.y), span);
	float reticle_a = clamp(max(h, v), 0.0, 1.0) * reticle_color.a * alpha * (1.0 - smoothstep(0.90, 1.0, r));
	float out_a = max(mask, reticle_a);
	vec3 col = mix(reticle_color.rgb, mask_color.rgb, smoothstep(0.0, 0.35, mask));
	COLOR = vec4(col, out_a);
}
"""

const HEALTH_BAR_SIZE := Vector2(148.0, 5.0)
const PROGRESS_BAR_SIZE := Vector2(160.0, 5.0)
const RETICLE_SIZE := Vector2(28.0, 28.0)
const MARKER_FONT_SIZE := 12
const MARKER_WIDTH := 78.0
const MARKER_MARGIN := 26.0
const MARKER_LABEL_OFFSET := Vector2(39.0, 9.0)
const MARKER_SAFE_TOP := 104.0
const MARKER_SAFE_BOTTOM := 166.0
const MARKER_EDGE_PAD := 6.0

const ENEMY_LABEL_HOLD := 2.8
const ENEMY_LABEL_FADE := 0.7
const ENEMY_LABEL_AIM_RANGE := 48.0
const ENEMY_LABEL_AIM_DOT := 0.985
const ENEMY_LABEL_NEAR_RANGE := 5.5
const ENEMY_LABEL_FADE_START := 34.0
const ENEMY_LABEL_HIDE_RANGE := 54.0
const ENEMY_LABEL_MIN_SCALE := 0.62
const ENEMY_LABEL_MAX_SCALE := 1.0

const LOW_HEALTH_THRESHOLD := 30
const LOW_HEALTH_VIGNETTE_ALPHA := 0.20
const LOW_HEALTH_PULSE_SPEED := 3.6
const DAMAGE_FLASH_ALPHA := 0.18
const EVENT_LIFETIME := 3.0
const EVENT_FADE_TIME := 0.7
const MAX_EVENTS := 3
const BANNER_LIFETIME := 2.5
const BANNER_FADE_TIME := 0.8
const MAX_TEAMMATE_ROWS := 6
const KEY_GLYPH := "E"

# Muted WWII HUD palette aligned with the shared UITheme command-post tokens.
const COLOR_BONE := Color(0.90, 0.89, 0.82, 0.95)
const COLOR_MUTED := Color(0.68, 0.70, 0.62, 0.84)
const COLOR_DIM := Color(0.50, 0.52, 0.47, 0.72)
const COLOR_AMBER := Color(0.82, 0.70, 0.42, 0.95)
const COLOR_OLIVE := Color(0.62, 0.70, 0.48, 0.95)
const COLOR_RUST := Color(0.74, 0.46, 0.38, 0.95)
const COLOR_HEADSHOT := Color(1.0, 0.78, 0.32, 1.0)
const COLOR_HEALTH_OK := Color(0.62, 0.70, 0.48, 0.95)
const COLOR_HEALTH_WARN := Color(0.82, 0.70, 0.42, 0.95)
const COLOR_HEALTH_LOW := Color(0.74, 0.46, 0.38, 0.95)
const COLOR_BAR_BG := Color(0.04, 0.045, 0.04, 0.55)
const COLOR_KEY_BORDER := Color(0.78, 0.74, 0.58, 0.72)
const COLOR_DAMAGE_FLASH := Color(0.55, 0.06, 0.04, 1.0)

var layer: CanvasLayer
var root: Control
var damage_flash_rect: ColorRect
var low_health_vignette: TextureRect
var scope_overlay: ColorRect
var scope_material: ShaderMaterial
var waypoint_layer: Control
var crosshair_label: Label
var objective_box: VBoxContainer
var objective_heading: Label
var objective_label: Label
var objective_detail: Label
var waypoint_label: Label
var banner_label: Label
var hp_value_label: Label
var hp_max_label: Label
var health_bar: ProgressBar
var stance_label: Label
var vitals_status_label: Label
var teammate_container: VBoxContainer
var teammate_rows: Array[Label] = []
var weapon_name_label: Label
var fire_mode_label: Label
var ammo_label: Label
var reserve_ammo_label: Label
var ammo_state_label: Label
var prompt_root: VBoxContainer
var prompt_row: HBoxContainer
var prompt_key_panel: PanelContainer
var prompt_key_label: Label
var prompt_label: Label
var interact_progress: ProgressBar
var damage_dir_label: Label
var event_box: VBoxContainer
var event_labels: Array[Label] = []
var event_entries: Array[Dictionary] = []


static func hud_scale_for_height(viewport_height: float) -> float:
	if viewport_height <= 0.0:
		return 1.0
	return clampf(viewport_height / REFERENCE_HEIGHT, MIN_HUD_SCALE, MAX_HUD_SCALE)


static func outline_color() -> Color:
	return Color(UITheme.COLOR_BG_DEEP.r, UITheme.COLOR_BG_DEEP.g, UITheme.COLOR_BG_DEEP.b, 0.78)


static func key_background_color() -> Color:
	return Color(UITheme.COLOR_BG_DEEP.r, UITheme.COLOR_BG_DEEP.g, UITheme.COLOR_BG_DEEP.b, 0.58)


static func _make_label(text_value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", outline_color())
	label.add_theme_constant_override("outline_size", OUTLINE_SIZE)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


static func _make_bar(size: Vector2, fill_color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = size
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = 0.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = COLOR_BAR_BG
	bg.set_border_width_all(0)
	bg.set_corner_radius_all(2)
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_border_width_all(0)
	fill.set_corner_radius_all(2)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	bar.set_meta("fill_color", fill_color)
	return bar


static func _style_bar_fill(bar: ProgressBar, fill_color: Color) -> void:
	if bar == null:
		return
	var current: Variant = bar.get_meta("fill_color", Color(0.0, 0.0, 0.0, 0.0))
	if typeof(current) == TYPE_COLOR and current == fill_color:
		return
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_border_width_all(0)
	fill.set_corner_radius_all(2)
	bar.add_theme_stylebox_override("fill", fill)
	bar.set_meta("fill_color", fill_color)


static func _set_label_color(label: Label, color: Color) -> void:
	if label == null:
		return
	if label.has_meta("hud_color") and label.get_meta("hud_color") == color:
		return
	label.add_theme_color_override("font_color", color)
	label.set_meta("hud_color", color)


static func _anchor_corner(
	control: Control,
	anchor_x: float,
	anchor_y: float,
	width: float,
	height: float,
	grow_horizontal: int,
	grow_vertical: int,
	margin_x: float = MARGIN,
	margin_y: float = TOP_MARGIN
) -> void:
	control.anchor_left = anchor_x
	control.anchor_right = anchor_x
	control.anchor_top = anchor_y
	control.anchor_bottom = anchor_y
	var left := margin_x
	var right := margin_x + width
	var top := margin_y
	var bottom := margin_y + height
	if anchor_x >= 1.0:
		right = -margin_x
		left = -margin_x - width
	elif anchor_x > 0.0:
		left = -width * 0.5
		right = width * 0.5
	if anchor_y >= 1.0:
		bottom = -margin_y
		top = -margin_y - height
	control.offset_left = left
	control.offset_right = right
	control.offset_top = top
	control.offset_bottom = bottom
	control.grow_horizontal = grow_horizontal
	control.grow_vertical = grow_vertical
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE


static func _anchor_center_band(control: Control, anchor_y: float, width: float, height: float) -> void:
	control.anchor_left = 0.5
	control.anchor_right = 0.5
	control.anchor_top = anchor_y
	control.anchor_bottom = anchor_y
	control.offset_left = -width * 0.5
	control.offset_right = width * 0.5
	control.offset_top = 0.0
	control.offset_bottom = height
	control.grow_horizontal = Control.GROW_DIRECTION_BOTH
	control.grow_vertical = Control.GROW_DIRECTION_END
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE


static func _make_vignette() -> TextureRect:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.58, 1.0])
	gradient.colors = PackedColorArray([
		Color(0.30, 0.03, 0.02, 0.0),
		Color(0.30, 0.03, 0.02, 0.0),
		Color(0.34, 0.04, 0.03, 0.9),
	])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 128
	texture.height = 128
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	var rect := TextureRect.new()
	rect.name = "LowHealthVignette"
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.modulate = Color(1.0, 1.0, 1.0, 0.0)
	return rect


func build(host: Node) -> void:
	if layer != null:
		return
	layer = CanvasLayer.new()
	layer.name = "HudLayer"
	layer.layer = LAYER
	host.add_child(layer)

	root = Control.new()
	root.name = "HudRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)

	damage_flash_rect = ColorRect.new()
	damage_flash_rect.name = "DamageFlash"
	damage_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	damage_flash_rect.color = Color(COLOR_DAMAGE_FLASH.r, COLOR_DAMAGE_FLASH.g, COLOR_DAMAGE_FLASH.b, 0.0)
	damage_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(damage_flash_rect)

	low_health_vignette = _make_vignette()
	root.add_child(low_health_vignette)
	_build_scope_overlay()

	waypoint_layer = Control.new()
	waypoint_layer.name = "WaypointLayer"
	waypoint_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	waypoint_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(waypoint_layer)

	_build_objective_tracker()
	_build_waypoint_and_banner()
	_build_event_feed()
	_build_vitals()
	_build_weapon_cluster()
	_build_reticle()
	_build_prompt()
	_build_damage_direction()
	MissionInput.allow_gameplay_mouse(layer)


func _build_objective_tracker() -> void:
	objective_box = VBoxContainer.new()
	objective_box.name = "ObjectiveTracker"
	objective_box.add_theme_constant_override("separation", 1)
	_anchor_corner(
		objective_box, 0.0, 0.0, OBJECTIVE_WIDTH, 54.0,
		Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_END, MARGIN, TOP_MARGIN
	)
	root.add_child(objective_box)

	objective_heading = _make_label("OBJ", FONT_MICRO, COLOR_AMBER)
	objective_heading.name = "ObjectiveHeading"
	objective_box.add_child(objective_heading)

	objective_label = _make_label("", FONT_BODY, COLOR_BONE)
	objective_label.name = "ObjectiveText"
	objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective_label.custom_minimum_size = Vector2(OBJECTIVE_WIDTH, 0.0)
	objective_box.add_child(objective_label)

	objective_detail = _make_label("", FONT_MICRO, COLOR_MUTED)
	objective_detail.name = "ObjectiveDetail"
	objective_box.add_child(objective_detail)


func _build_waypoint_and_banner() -> void:
	waypoint_label = _make_label("", FONT_WAYPOINT, COLOR_BONE)
	waypoint_label.name = "WaypointLine"
	waypoint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	waypoint_label.custom_minimum_size = Vector2(WAYPOINT_WIDTH, 0.0)
	_anchor_corner(
		waypoint_label, 0.5, 0.0, WAYPOINT_WIDTH, 20.0,
		Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_END, 0.0, TOP_MARGIN
	)
	root.add_child(waypoint_label)

	banner_label = _make_label("", FONT_BANNER, COLOR_BONE)
	banner_label.name = "BannerLabel"
	banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_label.custom_minimum_size = Vector2(BANNER_WIDTH, 0.0)
	_anchor_corner(
		banner_label, 0.5, 0.0, BANNER_WIDTH, 24.0,
		Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_END, 0.0, TOP_MARGIN + 24.0
	)
	root.add_child(banner_label)


func _build_event_feed() -> void:
	event_box = VBoxContainer.new()
	event_box.name = "EventFeed"
	event_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	event_box.add_theme_constant_override("separation", 1)
	_anchor_corner(
		event_box, 1.0, 0.0, EVENT_WIDTH, 64.0,
		Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_END, MARGIN, TOP_MARGIN
	)
	event_box.visible = false
	root.add_child(event_box)

	event_labels.clear()
	for i in range(MAX_EVENTS):
		var label := _make_label("", FONT_SMALL, COLOR_BONE)
		label.name = "Event%d" % i
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		label.custom_minimum_size = Vector2(EVENT_WIDTH, 0.0)
		label.visible = false
		event_box.add_child(label)
		event_labels.append(label)


func _build_vitals() -> void:
	var vitals_box := VBoxContainer.new()
	vitals_box.name = "VitalsCluster"
	vitals_box.add_theme_constant_override("separation", 2)
	_anchor_corner(
		vitals_box, 0.0, 1.0, VITALS_WIDTH, 76.0,
		Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BEGIN, MARGIN, MARGIN
	)
	root.add_child(vitals_box)

	var hp_row := HBoxContainer.new()
	hp_row.name = "HealthRow"
	hp_row.add_theme_constant_override("separation", 5)
	hp_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vitals_box.add_child(hp_row)

	hp_value_label = _make_label("100", FONT_HP, COLOR_BONE)
	hp_value_label.name = "HealthValue"
	hp_row.add_child(hp_value_label)

	hp_max_label = _make_label("/ 100", FONT_SMALL, COLOR_MUTED)
	hp_max_label.name = "HealthMax"
	hp_max_label.size_flags_vertical = Control.SIZE_SHRINK_END
	hp_row.add_child(hp_max_label)

	health_bar = _make_bar(HEALTH_BAR_SIZE, COLOR_HEALTH_OK)
	health_bar.name = "HealthBar"
	health_bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	vitals_box.add_child(health_bar)

	stance_label = _make_label("", FONT_MICRO, COLOR_MUTED)
	stance_label.name = "Stance"
	stance_label.visible = false
	vitals_box.add_child(stance_label)

	vitals_status_label = _make_label("", FONT_MICRO, COLOR_AMBER)
	vitals_status_label.name = "VitalsStatus"
	vitals_status_label.visible = false
	vitals_box.add_child(vitals_status_label)

	teammate_container = VBoxContainer.new()
	teammate_container.name = "TeammateRows"
	teammate_container.add_theme_constant_override("separation", 0)
	vitals_box.add_child(teammate_container)

	teammate_rows.clear()
	for i in range(MAX_TEAMMATE_ROWS):
		var row := _make_label("", FONT_MICRO, COLOR_MUTED)
		row.name = "Teammate%d" % i
		row.visible = false
		teammate_container.add_child(row)
		teammate_rows.append(row)


func _build_weapon_cluster() -> void:
	var weapon_box := VBoxContainer.new()
	weapon_box.name = "WeaponCluster"
	weapon_box.alignment = BoxContainer.ALIGNMENT_END
	weapon_box.add_theme_constant_override("separation", 0)
	_anchor_corner(
		weapon_box, 1.0, 1.0, WEAPON_WIDTH, 82.0,
		Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BEGIN, MARGIN, MARGIN
	)
	root.add_child(weapon_box)

	weapon_name_label = _make_label("", FONT_MICRO, COLOR_MUTED)
	weapon_name_label.name = "WeaponName"
	weapon_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	weapon_box.add_child(weapon_name_label)

	fire_mode_label = _make_label("", FONT_MICRO, COLOR_MUTED)
	fire_mode_label.name = "FireMode"
	fire_mode_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fire_mode_label.visible = false
	weapon_box.add_child(fire_mode_label)

	ammo_label = _make_label("0 / 0", FONT_AMMO, COLOR_BONE)
	ammo_label.name = "AmmoLabel"
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	weapon_box.add_child(ammo_label)

	reserve_ammo_label = _make_label("", FONT_MICRO, COLOR_MUTED)
	reserve_ammo_label.name = "ReserveAmmo"
	reserve_ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	reserve_ammo_label.visible = false
	weapon_box.add_child(reserve_ammo_label)

	ammo_state_label = _make_label("", FONT_MICRO, COLOR_AMBER)
	ammo_state_label.name = "AmmoState"
	ammo_state_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_state_label.visible = false
	weapon_box.add_child(ammo_state_label)


func _build_scope_overlay() -> void:
	scope_overlay = ColorRect.new()
	scope_overlay.name = "ScopeOverlay"
	scope_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	scope_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scope_overlay.color = Color(1.0, 1.0, 1.0, 1.0)
	scope_overlay.visible = false
	var shader := Shader.new()
	shader.code = SCOPE_SHADER_CODE
	scope_material = ShaderMaterial.new()
	scope_material.shader = shader
	scope_material.set_shader_parameter("viewport_size", Vector2(1280.0, 720.0))
	scope_material.set_shader_parameter("aperture_radius", SCOPE_APERTURE_RADIUS)
	scope_material.set_shader_parameter("alpha", 0.0)
	scope_overlay.material = scope_material
	root.add_child(scope_overlay)


func _build_reticle() -> void:
	crosshair_label = _make_label("", RETICLE_FONT_SIZE, COLOR_BONE)
	crosshair_label.name = "Crosshair"
	crosshair_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crosshair_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	crosshair_label.add_theme_constant_override("outline_size", 2)
	crosshair_label.anchor_left = 0.5
	crosshair_label.anchor_right = 0.5
	crosshair_label.anchor_top = 0.5
	crosshair_label.anchor_bottom = 0.5
	crosshair_label.offset_left = -RETICLE_SIZE.x * 0.5
	crosshair_label.offset_right = RETICLE_SIZE.x * 0.5
	crosshair_label.offset_top = -RETICLE_SIZE.y * 0.5
	crosshair_label.offset_bottom = RETICLE_SIZE.y * 0.5
	crosshair_label.pivot_offset = RETICLE_SIZE * 0.5
	crosshair_label.visible = false
	root.add_child(crosshair_label)


func set_scope_overlay(amount: float, viewport_size: Vector2 = Vector2.ZERO) -> void:
	var alpha := clampf(amount, 0.0, 1.0)
	if scope_overlay != null:
		scope_overlay.visible = alpha > 0.001
	if scope_material != null:
		scope_material.set_shader_parameter("alpha", alpha)
		if viewport_size.x > 0.0 and viewport_size.y > 0.0:
			scope_material.set_shader_parameter("viewport_size", viewport_size)


static func scope_overlay_alpha(aim_blend: float, scoped: bool, dead: bool) -> float:
	if not scoped or dead:
		return 0.0
	return smoothstep(SCOPE_OVERLAY_FADE_START, SCOPE_OVERLAY_FADE_END, clampf(aim_blend, 0.0, 1.0))


func _build_prompt() -> void:
	prompt_root = VBoxContainer.new()
	prompt_root.name = "ContextPrompt"
	prompt_root.alignment = BoxContainer.ALIGNMENT_CENTER
	prompt_root.add_theme_constant_override("separation", 5)
	prompt_root.visible = false
	_anchor_center_band(prompt_root, PROMPT_ANCHOR_Y, PROMPT_WIDTH, 34.0)
	root.add_child(prompt_root)

	prompt_row = HBoxContainer.new()
	prompt_row.name = "PromptRow"
	prompt_row.alignment = BoxContainer.ALIGNMENT_CENTER
	prompt_row.add_theme_constant_override("separation", 6)
	prompt_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_root.add_child(prompt_row)

	prompt_key_panel = PanelContainer.new()
	prompt_key_panel.name = "PromptKey"
	prompt_key_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var key_style := StyleBoxFlat.new()
	key_style.bg_color = key_background_color()
	key_style.border_color = COLOR_KEY_BORDER
	key_style.set_border_width_all(1)
	key_style.set_corner_radius_all(2)
	key_style.content_margin_left = 6.0
	key_style.content_margin_right = 6.0
	key_style.content_margin_top = 1.0
	key_style.content_margin_bottom = 1.0
	prompt_key_panel.add_theme_stylebox_override("panel", key_style)
	prompt_key_panel.visible = false
	prompt_row.add_child(prompt_key_panel)

	prompt_key_label = _make_label(KEY_GLYPH, FONT_SMALL, COLOR_BONE)
	prompt_key_label.name = "PromptKeyGlyph"
	prompt_key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_key_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	prompt_key_label.add_theme_constant_override("outline_size", 0)
	prompt_key_panel.add_child(prompt_key_label)

	prompt_label = _make_label("", FONT_BODY, COLOR_BONE)
	prompt_label.name = "PromptLabel"
	prompt_row.add_child(prompt_label)

	interact_progress = _make_bar(PROGRESS_BAR_SIZE, COLOR_AMBER)
	interact_progress.name = "InteractProgress"
	interact_progress.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	interact_progress.visible = false
	prompt_root.add_child(interact_progress)


func _build_damage_direction() -> void:
	damage_dir_label = _make_label("", FONT_SMALL, COLOR_RUST)
	damage_dir_label.name = "DamageDirection"
	damage_dir_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_anchor_center_band(damage_dir_label, DAMAGE_DIR_ANCHOR_Y, DAMAGE_DIR_WIDTH, 18.0)
	root.add_child(damage_dir_label)


func refresh(state: Dictionary) -> void:
	if root == null:
		return
	var objectives: Array = state.get("objectives", [])
	var alive_enemies := int(state.get("alive_enemies", 0))
	var can_extract := bool(state.get("can_extract", false))
	var defense_hint := str(state.get("defense_hint", ""))
	_refresh_objectives(objectives, alive_enemies, can_extract, defense_hint)
	_refresh_vitals(
		int(state.get("local_hp", 0)),
		int(state.get("local_max_hp", 100)),
		str(state.get("local_state", "alive")),
		float(state.get("local_bleedout", 0.0))
	)
	var teammates: Array = state.get("teammates", [])
	_refresh_teammates(teammates)
	var stance := str(state.get("stance", ""))
	_set_label_text(stance_label, stance)
	if stance_label != null:
		stance_label.visible = not stance.is_empty()
	_refresh_weapon(
		str(state.get("weapon_name", "")),
		int(state.get("ammo", 0)),
		int(state.get("magazine", 0)),
		float(state.get("reload_remaining", 0.0)),
		str(state.get("fire_mode", "")),
		int(state.get("reserve_ammo", -1))
	)
	var prompt_value: Variant = state.get("prompt", {})
	if typeof(prompt_value) == TYPE_DICTIONARY:
		apply_prompt(prompt_value as Dictionary)


static func objective_status(objectives: Array, alive_enemies: int, can_extract: bool, defense_hint: String = "") -> Dictionary:
	var total := objectives.size()
	if total == 0:
		return {"visible": false, "heading": "", "text": "", "detail": "", "accent": COLOR_MUTED}
	var active := -1
	var required_total := 0
	var required_done := 0
	var optional_open := 0
	for i in range(total):
		var raw: Variant = objectives[i]
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw as Dictionary
		var is_optional := bool(entry.get("optional", false))
		var completed := bool(entry.get("completed", false))
		if is_optional:
			if not completed:
				optional_open += 1
			continue
		required_total += 1
		if completed:
			required_done += 1
		elif active < 0:
			active = i
	var side_suffix := ""
	if optional_open > 0:
		side_suffix = " · %d SIDE" % optional_open
	if active < 0:
		var detail_all := "%d/%d" % [required_done, required_total] + side_suffix
		if can_extract:
			return {
				"visible": true,
				"heading": "EXTRACT",
				"text": "Extraction ready - reach the beacon",
				"detail": detail_all,
				"accent": COLOR_OLIVE,
			}
		return {
			"visible": true,
			"heading": "OBJECTIVES COMPLETE",
			"text": "All objectives complete",
			"detail": detail_all,
			"accent": COLOR_OLIVE,
		}
	var obj: Dictionary = objectives[active] as Dictionary
	var kind := str(obj.get("kind", ""))
	var description := str(obj.get("description", "")).strip_edges()
	var heading := "OBJ %d/%d" % [active + 1, total]
	var detail := ""
	var accent := COLOR_AMBER
	if kind == "eliminate":
		var remaining := maxi(0, alive_enemies)
		detail = "%d HOSTILE%s LEFT" % [remaining, "" if remaining == 1 else "S"]
		if description.is_empty():
			description = "Eliminate hostiles"
	elif kind == "extract":
		heading = "EXTRACT"
		if can_extract:
			detail = "READY"
			accent = COLOR_OLIVE
		elif not defense_hint.is_empty():
			detail = defense_hint
	else:
		var gate_remaining := int(obj.get("gate_remaining", -1))
		if gate_remaining > 0 and (kind == "capture" or kind == "secure" or kind == "clear"):
			detail = "%d HOSTILE%s LEFT" % [gate_remaining, "" if gate_remaining == 1 else "S"]
		elif kind == "defend" or kind == "hold":
			detail = "TIMED HOLD"
		elif active > 0:
			detail = "%d COMPLETE" % required_done
	if description.is_empty():
		description = "Objective %d" % (active + 1)
	return {
		"visible": true,
		"heading": heading,
		"text": description,
		"detail": detail,
		"accent": accent,
	}


func _refresh_objectives(objectives: Array, alive_enemies: int, can_extract: bool, defense_hint: String = "") -> void:
	var status := objective_status(objectives, alive_enemies, can_extract, defense_hint)
	if objective_box != null:
		objective_box.visible = bool(status.get("visible", false))
	_set_label_text(objective_heading, str(status.get("heading", "")))
	_set_label_text(objective_label, str(status.get("text", "")))
	_set_label_text(objective_detail, str(status.get("detail", "")))
	if objective_detail != null:
		objective_detail.visible = not objective_detail.text.is_empty()
	_set_label_color(objective_heading, status.get("accent", COLOR_AMBER) as Color)
	_set_label_color(objective_label, COLOR_BONE)
	_set_label_color(objective_detail, COLOR_MUTED)


static func _set_label_text(label: Label, value: String) -> void:
	if label != null and label.text != value:
		label.text = value


static func stance_text(crouch_blend: float, sprinting: bool) -> String:
	if crouch_blend >= 0.5:
		return "CROUCH"
	if sprinting:
		return "SPRINT"
	return ""


static func health_ratio(hp: int, max_hp: int) -> float:
	var safe_max := maxi(1, max_hp)
	return clampf(float(hp) / float(safe_max), 0.0, 1.0)


static func health_color(ratio: float, state: String) -> Color:
	if state == "dead":
		return COLOR_DIM
	if state == "downed":
		return COLOR_RUST
	if ratio <= 0.30:
		return COLOR_HEALTH_LOW
	if ratio <= 0.55:
		return COLOR_HEALTH_WARN
	return COLOR_HEALTH_OK


static func vitals_status_text(state: String, hp: int, _bleedout: float = 0.0) -> String:
	if state == "downed":
		return "DOWNED"
	if state == "dead":
		return "KIA"
	if hp <= LOW_HEALTH_THRESHOLD:
		return "LOW HEALTH"
	return ""


func _refresh_vitals(hp: int, max_hp: int, state: String, bleedout: float) -> void:
	var safe_max := maxi(1, max_hp)
	var clamped := clampi(hp, 0, safe_max)
	_set_label_text(hp_value_label, str(clamped))
	_set_label_text(hp_max_label, "/ %d" % safe_max)
	var ratio := health_ratio(clamped, safe_max)
	if health_bar != null:
		health_bar.value = ratio * 100.0
		_style_bar_fill(health_bar, health_color(ratio, state))
	var status_text := vitals_status_text(state, clamped, bleedout)
	_set_label_text(vitals_status_label, status_text)
	if vitals_status_label != null:
		vitals_status_label.visible = not status_text.is_empty()
		_set_label_color(vitals_status_label, COLOR_RUST if state != "alive" else COLOR_AMBER)
	var hp_color := COLOR_BONE
	if state == "dead" or state == "downed":
		hp_color = COLOR_RUST
	elif clamped <= LOW_HEALTH_THRESHOLD:
		hp_color = COLOR_AMBER
	_set_label_color(hp_value_label, hp_color)


static func teammate_text(entry: Dictionary) -> String:
	var peer_name := str(entry.get("name", "Teammate"))
	var state := str(entry.get("state", "alive"))
	if state == "dead":
		return "%s  KIA" % peer_name
	if state == "downed":
		var bleed := maxf(0.0, float(entry.get("bleedout", 0.0)))
		return "%s  DOWNED %.0fs" % [peer_name, bleed]
	return "%s  %d HP" % [peer_name, maxi(0, int(entry.get("hp", 0)))]


static func teammate_color(entry: Dictionary) -> Color:
	var state := str(entry.get("state", "alive"))
	if state != "alive":
		return COLOR_RUST
	if int(entry.get("hp", 0)) <= LOW_HEALTH_THRESHOLD:
		return COLOR_AMBER
	return COLOR_MUTED


func _refresh_teammates(teammates: Array) -> void:
	for i in range(teammate_rows.size()):
		var row := teammate_rows[i]
		if row == null:
			continue
		if i < teammates.size() and typeof(teammates[i]) == TYPE_DICTIONARY:
			var entry: Dictionary = teammates[i] as Dictionary
			_set_label_text(row, teammate_text(entry))
			_set_label_color(row, teammate_color(entry))
			row.visible = true
		else:
			_set_label_text(row, "")
			row.visible = false
	if teammate_container != null:
		teammate_container.visible = not teammates.is_empty()


static func ammo_state(ammo: int, magazine: int, reload_remaining: float, reserve_ammo: int = -1) -> Dictionary:
	if reload_remaining > 0.0:
		return {"text": "RELOADING", "color": COLOR_AMBER}
	if ammo <= 0:
		if reserve_ammo == 0:
			return {"text": "NO AMMO", "color": COLOR_RUST}
		return {"text": "EMPTY · R", "color": COLOR_RUST}
	var low_mark := maxi(1, int(magazine / 4))
	if magazine > 0 and ammo <= low_mark:
		return {"text": "LOW AMMO", "color": COLOR_AMBER}
	return {"text": "", "color": COLOR_MUTED}


static func fire_mode_text(mode: String) -> String:
	match mode:
		"single":
			return "SEMI"
		"burst":
			return "BURST"
		"auto":
			return "AUTO"
		_:
			return mode.to_upper()


static func reserve_text(reserve_ammo: int) -> String:
	if reserve_ammo < 0:
		return ""
	if reserve_ammo == 0:
		return "NO RESERVE"
	return "RESERVE %d" % reserve_ammo


func _refresh_weapon(
	weapon_name: String,
	ammo: int,
	magazine: int,
	reload_remaining: float,
	fire_mode: String = "",
	reserve_ammo: int = -1
) -> void:
	_set_label_text(weapon_name_label, weapon_name)
	_set_label_text(fire_mode_label, fire_mode_text(fire_mode))
	if fire_mode_label != null:
		fire_mode_label.visible = not fire_mode.is_empty()
	_set_label_text(ammo_label, "%d / %d" % [maxi(0, ammo), maxi(0, magazine)])
	var reserve_value := reserve_text(reserve_ammo)
	_set_label_text(reserve_ammo_label, reserve_value)
	if reserve_ammo_label != null:
		reserve_ammo_label.visible = not reserve_value.is_empty()
		_set_label_color(reserve_ammo_label, COLOR_RUST if reserve_ammo == 0 else COLOR_MUTED)
	var state := ammo_state(ammo, magazine, reload_remaining, reserve_ammo)
	var state_text := str(state.get("text", ""))
	var state_color: Color = state.get("color", COLOR_MUTED) as Color
	_set_label_text(ammo_state_label, state_text)
	if ammo_state_label != null:
		ammo_state_label.visible = not state_text.is_empty()
		_set_label_color(ammo_state_label, state_color)
	_set_label_color(ammo_label, state_color if not state_text.is_empty() else COLOR_BONE)


static func _prompt_result(text_value: String, key_value: String, visible: bool, color: Color) -> Dictionary:
	return {
		"text": text_value,
		"key": key_value,
		"visible": visible and not text_value.is_empty(),
		"color": color,
	}


static func format_prompt(context: Dictionary) -> Dictionary:
	var local_state := str(context.get("local_state", "alive"))
	if local_state == "downed":
		var bleed := maxf(0.0, float(context.get("bleedout", 0.0)))
		return _prompt_result("DOWNED - wait for revive (%.0fs)" % bleed, "", true, COLOR_RUST)
	if local_state == "dead":
		return _prompt_result("KIA - waiting for mission end...", "", true, COLOR_RUST)
	var revive_target := int(context.get("revive_target", -1))
	if revive_target >= 0:
		var revive_name := str(context.get("revive_name", "")).strip_edges()
		if revive_name.is_empty():
			revive_name = "teammate"
		return _prompt_result("Revive %s (p%d)" % [revive_name, revive_target], KEY_GLYPH, true, COLOR_BONE)
	var defense_phase := str(context.get("defense_phase", "none"))
	var defense_bonus := int(context.get("defense_bonus_percent", 0))
	if bool(context.get("near_extraction", false)):
		var can_extract_now := bool(context.get("can_extract", false))
		if bool(context.get("extraction_holding", false)):
			var pct2 := clampi(int(context.get("extraction_percent", 0)), 0, 100)
			return _prompt_result("Extracting... (%d%%)" % pct2, KEY_GLYPH, true, COLOR_BONE)
		if defense_phase == "active":
			return _prompt_result("Hold to extract early (forfeits defense bonus)", KEY_GLYPH, true, COLOR_AMBER)
		if defense_phase == "available" or defense_phase == "repelled" or can_extract_now:
			return _prompt_result("Hold to extract", KEY_GLYPH, true, COLOR_BONE)
		return _prompt_result("Extraction locked - complete all objectives", "", true, COLOR_AMBER)
	if defense_phase == "active":
		var wave_num := maxi(1, int(context.get("defense_wave", 1)))
		var wave_total := maxi(wave_num, int(context.get("defense_waves", wave_num)))
		var wave_remaining := maxi(0, int(context.get("defense_remaining", 0)))
		if wave_remaining > 0:
			return _prompt_result("Defending wave %d/%d - %d hostiles left" % [wave_num, wave_total, wave_remaining], "", true, COLOR_AMBER)
		return _prompt_result("Wave %d/%d repelled - hold the position" % [wave_num, wave_total], "", true, COLOR_OLIVE)
	if bool(context.get("defense_offer", false)) and defense_phase == "available":
		return _prompt_result("Hold to defend position (+%d%% XP bonus, optional)" % defense_bonus, KEY_GLYPH, true, COLOR_AMBER)
	if defense_phase == "available":
		return _prompt_result("Position seized - extract now, or hold E at the position to defend (+%d%% XP)" % defense_bonus, "", true, COLOR_OLIVE)
	if defense_phase == "repelled":
		return _prompt_result("Position held (+%d%% XP bonus) - reach extraction" % defense_bonus, "", true, COLOR_OLIVE)
	if bool(context.get("near_objective", false)):
		var description := str(context.get("objective_description", "")).strip_edges()
		if description.is_empty():
			description = "objective"
		if bool(context.get("objective_completed", false)):
			return _prompt_result("Objective already completed", "", true, COLOR_MUTED)
		var kind := str(context.get("objective_kind", ""))
		var remaining := maxi(0, int(context.get("eliminate_remaining", 0)))
		if kind == "eliminate" and remaining > 0:
			return _prompt_result("Eliminate all enemies first (%d left)" % remaining, "", true, COLOR_MUTED)
		if kind == "eliminate":
			return _prompt_result("Confirm objective: %s" % description, KEY_GLYPH, true, COLOR_BONE)
		if kind == "defend" or kind == "hold":
			var duration := maxf(1.0, float(context.get("defend_duration", 8.0)))
			var progress := clampf(float(context.get("defend_progress", 0.0)), 0.0, duration)
			if progress > 0.0:
				return _prompt_result("Holding position: %.0fs / %.0fs" % [progress, duration], "", true, COLOR_AMBER)
			return _prompt_result("Hold the position for %.0fs" % duration, "", true, COLOR_BONE)
		var gate_remaining := maxi(0, int(context.get("objective_gate_remaining", context.get("assault_remaining", 0))))
		if gate_remaining > 0 and (kind == "capture" or kind == "secure" or kind == "clear"):
			if kind == "capture":
				return _prompt_result("Clear the position garrison first (%d left)" % gate_remaining, "", true, COLOR_MUTED)
			if kind == "clear":
				return _prompt_result("Clear the objective area first (%d left)" % gate_remaining, "", true, COLOR_MUTED)
			return _prompt_result("Clear the area defenders first (%d left)" % gate_remaining, "", true, COLOR_MUTED)
		var verb_ing := "Securing"
		var verb_hold := "secure"
		if kind == "capture":
			verb_ing = "Securing"
			verb_hold = "seize"
		elif kind == "clear":
			verb_ing = "Confirming clear"
			verb_hold = "confirm clear"
		elif kind == "destroy":
			verb_ing = "Planting charge"
			verb_hold = "plant charge on"
		elif kind == "recon":
			verb_ing = "Signalling"
			verb_hold = "signal from"
		elif kind == "retrieve":
			verb_ing = "Recovering intel"
			verb_hold = "recover"
		if bool(context.get("holding_objective", false)):
			var pct := clampi(int(context.get("hold_percent", 0)), 0, 100)
			return _prompt_result("%s: %s (%d%%)" % [verb_ing, description, pct], KEY_GLYPH, true, COLOR_BONE)
		return _prompt_result("Hold to %s: %s" % [verb_hold, description], KEY_GLYPH, true, COLOR_BONE)
	if bool(context.get("can_extract", false)):
		return _prompt_result("All objectives complete - reach the extraction beacon", "", true, COLOR_OLIVE)
	return _prompt_result("", "", false, COLOR_BONE)


func apply_prompt(prompt: Dictionary) -> void:
	var text_value := str(prompt.get("text", ""))
	var key_value := str(prompt.get("key", ""))
	var color: Color = prompt.get("color", COLOR_BONE) as Color
	_set_label_text(prompt_label, text_value)
	_set_label_color(prompt_label, color)
	_set_label_text(prompt_key_label, key_value if not key_value.is_empty() else KEY_GLYPH)
	if prompt_key_panel != null:
		prompt_key_panel.visible = (not key_value.is_empty()) and (not text_value.is_empty())
	if prompt_row != null:
		prompt_row.visible = not text_value.is_empty()
	sync_prompt_visibility()


func sync_prompt_visibility() -> void:
	if prompt_root == null:
		return
	var has_prompt := prompt_label != null and not prompt_label.text.is_empty()
	var progress_visible := interact_progress != null and interact_progress.visible
	prompt_root.visible = has_prompt or progress_visible


static func reticle_state(
	_aim_blend: float,
	hit_marker_timer: float,
	_reload_remaining: float,
	dead: bool,
	hit_marker_headshot: bool = false,
	spread_ratio: float = 0.0
) -> Dictionary:
	var spread := clampf(spread_ratio, 0.0, 1.0)
	if dead:
		return {"text": "", "color": COLOR_RUST, "visible": false, "headshot": false, "spread": spread, "hit_marker": false}
	if hit_marker_timer > 0.0:
		if hit_marker_headshot:
			return {"text": "X", "color": COLOR_HEADSHOT, "visible": true, "headshot": true, "spread": spread, "hit_marker": true}
		return {"text": "X", "color": COLOR_RUST, "visible": true, "headshot": false, "spread": spread, "hit_marker": true}
	return {"text": "", "color": COLOR_DIM, "visible": false, "headshot": false, "spread": spread, "hit_marker": false}


static func format_waypoint(label: String, distance: float, direction: String) -> String:
	var text_value := "%s · %dm" % [label, int(round(maxf(0.0, distance)))]
	if not direction.is_empty():
		text_value += " %s" % direction
	return text_value


static func marker_plan(objectives: Array, next_obj: int, can_extract: bool) -> Dictionary:
	var plan: Dictionary = {}
	var active_kind := ""
	for i in range(objectives.size()):
		var completed := false
		var raw: Variant = objectives[i]
		var kind := ""
		var optional_flag := false
		if typeof(raw) == TYPE_DICTIONARY:
			var entry: Dictionary = raw as Dictionary
			completed = bool(entry.get("completed", false))
			kind = str(entry.get("kind", ""))
			optional_flag = bool(entry.get("optional", false))
		var active := i == next_obj and not completed and not optional_flag
		if active:
			active_kind = kind
		var show := false
		var text_value := "OBJ %d" % (i + 1)
		var color_value := COLOR_DIM
		if optional_flag and not completed:
			show = true
			text_value = "SIDE"
			color_value = COLOR_MUTED
		elif active and kind != "extract":
			show = true
			color_value = COLOR_AMBER
		plan["obj_%d" % i] = {
			"show": show,
			"text": text_value,
			"color": color_value,
		}
	var extract_available := can_extract or active_kind == "extract"
	plan["extract"] = {
		"show": extract_available,
		"text": "EXTRACT",
		"color": COLOR_OLIVE if can_extract else COLOR_AMBER,
	}
	return plan


static func clamp_marker_position(pos: Vector2, viewport_size: Vector2) -> Vector2:
	if viewport_size.x <= 1.0 or viewport_size.y <= 1.0:
		return pos
	var half_w := MARKER_WIDTH * 0.5 + MARKER_EDGE_PAD
	var half_h := 12.0
	var min_x := half_w
	var max_x := maxf(min_x, viewport_size.x - half_w)
	var min_y := MARKER_SAFE_TOP + half_h
	var max_y := maxf(min_y, viewport_size.y - MARKER_SAFE_BOTTOM - half_h)
	return Vector2(clampf(pos.x, min_x, max_x), clampf(pos.y, min_y, max_y))


static func enemy_label_state(
	alive: bool,
	damage_timer: float,
	aimed: bool,
	distance: float,
	line_of_sight: bool
) -> Dictionary:
	if not alive or not line_of_sight:
		return {"visible": false, "alpha": 0.0, "scale": ENEMY_LABEL_MIN_SCALE}
	var timer := maxf(0.0, damage_timer)
	var in_aim := aimed and distance <= ENEMY_LABEL_AIM_RANGE
	var nearby := distance <= ENEMY_LABEL_NEAR_RANGE
	if not (timer > 0.0 or in_aim or nearby):
		return {"visible": false, "alpha": 0.0, "scale": ENEMY_LABEL_MIN_SCALE}
	if distance > ENEMY_LABEL_HIDE_RANGE:
		return {"visible": false, "alpha": 0.0, "scale": ENEMY_LABEL_MIN_SCALE}
	var alpha := 1.0
	if timer > 0.0:
		alpha = minf(alpha, clampf(timer / ENEMY_LABEL_FADE, 0.0, 1.0))
	if distance > ENEMY_LABEL_FADE_START:
		var far_t := clampf(
			(distance - ENEMY_LABEL_FADE_START) / maxf(0.01, ENEMY_LABEL_HIDE_RANGE - ENEMY_LABEL_FADE_START),
			0.0,
			1.0
		)
		alpha = minf(alpha, 1.0 - far_t)
	var scale := clampf(1.05 - distance * 0.008, ENEMY_LABEL_MIN_SCALE, ENEMY_LABEL_MAX_SCALE)
	return {"visible": alpha > 0.01, "alpha": clampf(alpha, 0.0, 1.0), "scale": scale}


static func enemy_aimed_at(camera_forward: Vector3, to_enemy: Vector3, distance: float) -> bool:
	if distance <= 0.05 or distance > ENEMY_LABEL_AIM_RANGE:
		return false
	if camera_forward.length() < 0.5 or to_enemy.length() < 0.0001:
		return false
	return camera_forward.normalized().dot(to_enemy.normalized()) >= ENEMY_LABEL_AIM_DOT


static func damage_direction_text(forward_dot: float, right_dot: float) -> String:
	if forward_dot > 0.5:
		return "HIT - FRONT"
	if forward_dot < -0.5:
		return "HIT - BEHIND"
	if right_dot > 0.0:
		return "HIT - RIGHT"
	return "HIT - LEFT"


static func banner_alpha(timer: float) -> float:
	return clampf(timer / BANNER_FADE_TIME, 0.0, 1.0)


func set_damage_flash(amount: float) -> void:
	if damage_flash_rect == null:
		return
	var alpha := clampf(amount, 0.0, 1.0) * DAMAGE_FLASH_ALPHA
	damage_flash_rect.color = Color(COLOR_DAMAGE_FLASH.r, COLOR_DAMAGE_FLASH.g, COLOR_DAMAGE_FLASH.b, alpha)


static func low_health_vignette_alpha(hp: int, state: String, pulse_time: float) -> float:
	if state != "alive" or hp <= 0 or hp > LOW_HEALTH_THRESHOLD:
		return 0.0
	var pulse := 0.65 + 0.35 * sin(pulse_time * LOW_HEALTH_PULSE_SPEED)
	return LOW_HEALTH_VIGNETTE_ALPHA * clampf(pulse, 0.0, 1.0)


func set_low_health_vignette(alpha: float) -> void:
	if low_health_vignette == null:
		return
	low_health_vignette.modulate = Color(1.0, 1.0, 1.0, clampf(alpha, 0.0, LOW_HEALTH_VIGNETTE_ALPHA))


func push_event(text_value: String, color: Color = COLOR_BONE) -> void:
	var trimmed := text_value.strip_edges()
	if trimmed.is_empty():
		return
	for entry in event_entries:
		if str(entry.get("text", "")) == trimmed:
			entry["time_left"] = EVENT_LIFETIME
			entry["color"] = color
			_refresh_event_labels()
			return
	event_entries.insert(0, {"text": trimmed, "color": color, "time_left": EVENT_LIFETIME})
	while event_entries.size() > MAX_EVENTS:
		event_entries.pop_back()
	_refresh_event_labels()


func tick_events(delta: float) -> void:
	if event_entries.is_empty():
		return
	var index := 0
	while index < event_entries.size():
		var entry: Dictionary = event_entries[index]
		entry["time_left"] = maxf(0.0, float(entry.get("time_left", 0.0)) - delta)
		if float(entry.get("time_left", 0.0)) <= 0.0:
			event_entries.remove_at(index)
		else:
			index += 1
	_refresh_event_labels()


func _refresh_event_labels() -> void:
	if event_box != null:
		event_box.visible = not event_entries.is_empty()
	for i in range(event_labels.size()):
		var label := event_labels[i]
		if label == null:
			continue
		if i < event_entries.size():
			var entry: Dictionary = event_entries[i]
			_set_label_text(label, str(entry.get("text", "")))
			_set_label_color(label, entry.get("color", COLOR_BONE) as Color)
			var time_left := float(entry.get("time_left", 0.0))
			label.modulate = Color(1.0, 1.0, 1.0, clampf(time_left / EVENT_FADE_TIME, 0.0, 1.0))
			label.visible = true
		else:
			_set_label_text(label, "")
			label.visible = false


func active_event_texts() -> Array[String]:
	var out: Array[String] = []
	for entry in event_entries:
		out.append(str(entry.get("text", "")))
	return out


func set_hidden(hidden: bool) -> void:
	if root != null:
		root.visible = not hidden


func is_hidden() -> bool:
	return root != null and not root.visible
