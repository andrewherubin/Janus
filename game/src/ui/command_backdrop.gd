class_name CommandBackdrop
extends Control

## Full-bleed UI backdrop over the real mission world.
##
## Shared screens never ship separate backdrop scenes/art. The active era
## profile's `map.backdrop` descriptor names the world script and camera/
## environment views (per UI mode); `WorldBackdropCapture` renders those views
## from the actual mission world at runtime once and caches the plates. This
## node cover-fits the selected plate and applies a light post-grade/atmosphere
## shader (muted grade, drifting haze, rain/embers, vignette, grain) so text
## stays legible. Headless runs and eras without backdrop metadata show a
## neutral era-token gradient fallback. Subtle motion freezes under reduced
## motion or headless.

const SHADER_PATH := "res://game/shaders/ui/backdrop_grade.gdshader"
const CaptureScript = preload("res://game/src/ui/world_backdrop_capture.gd")
const TICK := 0.085
const POLL_INTERVAL := 0.12

const MODES: Dictionary = {
	"default": {
		"glow": Color(0.930, 0.790, 0.540), "lamp": Color(1.000, 0.690, 0.350),
		"glow_strength": 0.44, "lamp_strength": 0.36, "darkness": 0.16,
		"fog": 0.56, "rain": 0.26, "smoke": 0.45, "embers": 0.0, "paper": 0.04,
		"saturation": 0.90, "grade_warmth": 0.34, "vignette": 0.58,
	},
	"boot": {
		"glow": Color(0.960, 0.820, 0.580), "lamp": Color(1.000, 0.680, 0.340),
		"glow_strength": 0.56, "lamp_strength": 0.42, "darkness": 0.10,
		"fog": 0.60, "rain": 0.24, "smoke": 0.52, "embers": 0.0, "paper": 0.0,
		"saturation": 0.92, "grade_warmth": 0.36, "vignette": 0.55,
	},
	"deploy": {
		"glow": Color(0.900, 0.740, 0.470), "lamp": Color(1.000, 0.670, 0.330),
		"glow_strength": 0.34, "lamp_strength": 0.44, "darkness": 0.30,
		"fog": 0.44, "rain": 0.18, "smoke": 0.36, "embers": 0.0, "paper": 0.10,
		"saturation": 0.88, "grade_warmth": 0.34, "vignette": 0.62,
	},
	"section": {
		"glow": Color(0.920, 0.760, 0.490), "lamp": Color(1.000, 0.680, 0.340),
		"glow_strength": 0.36, "lamp_strength": 0.42, "darkness": 0.30,
		"fog": 0.48, "rain": 0.22, "smoke": 0.38, "embers": 0.0, "paper": 0.12,
		"saturation": 0.88, "grade_warmth": 0.36, "vignette": 0.60,
	},
	"hall": {
		"glow": Color(0.950, 0.700, 0.380), "lamp": Color(1.000, 0.670, 0.320),
		"glow_strength": 0.24, "lamp_strength": 0.84, "darkness": 0.52,
		"fog": 0.28, "rain": 0.04, "smoke": 0.12, "embers": 0.0, "paper": 0.18,
		"saturation": 0.82, "grade_warmth": 0.46, "vignette": 0.68,
	},
	"results_success": {
		"glow": Color(0.970, 0.850, 0.610), "lamp": Color(1.000, 0.700, 0.360),
		"glow_strength": 0.55, "lamp_strength": 0.32, "darkness": 0.16,
		"fog": 0.58, "rain": 0.14, "smoke": 0.36, "embers": 0.0, "paper": 0.05,
		"saturation": 0.92, "grade_warmth": 0.34, "vignette": 0.56,
	},
	"results_fail": {
		"glow": Color(0.880, 0.520, 0.300), "lamp": Color(1.000, 0.520, 0.220),
		"glow_strength": 0.24, "lamp_strength": 0.38, "darkness": 0.36,
		"fog": 0.52, "rain": 0.32, "smoke": 0.70, "embers": 0.62, "paper": 0.03,
		"saturation": 0.82, "grade_warmth": 0.34, "vignette": 0.64,
	},
	"lan": {
		"glow": Color(0.880, 0.750, 0.500), "lamp": Color(1.000, 0.660, 0.340),
		"glow_strength": 0.32, "lamp_strength": 0.52, "darkness": 0.34,
		"fog": 0.52, "rain": 0.22, "smoke": 0.32, "embers": 0.0, "paper": 0.08,
		"saturation": 0.88, "grade_warmth": 0.36, "vignette": 0.60,
	},
	"loading": {
		"glow": Color(0.900, 0.640, 0.350), "lamp": Color(1.000, 0.600, 0.280),
		"glow_strength": 0.30, "lamp_strength": 0.44, "darkness": 0.40,
		"fog": 0.68, "rain": 0.30, "smoke": 0.60, "embers": 0.18, "paper": 0.02,
		"saturation": 0.86, "grade_warmth": 0.34, "vignette": 0.64,
	},
	"utility": {
		"glow": Color(0.920, 0.760, 0.490), "lamp": Color(1.000, 0.680, 0.340),
		"glow_strength": 0.34, "lamp_strength": 0.44, "darkness": 0.36,
		"fog": 0.48, "rain": 0.20, "smoke": 0.36, "embers": 0.0, "paper": 0.08,
		"saturation": 0.86, "grade_warmth": 0.34, "vignette": 0.62,
	},
}

var mode: String = "default"
var _shader_rect: ColorRect = null
var _meta: ShaderMaterial = null
var _era_key: String = ""
var _backdrop_cfg: Dictionary = {}
var _view_key: String = ""
var _plate: Texture2D = null
var _time: float = 3.2
var _tick_accum: float = 0.0
var _poll_accum: float = 0.0
var _motion_enabled: bool = false
var _waiting_for_plate: bool = false
var _profile_resolved: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_resolve_profile()
	_build_layers()
	_apply_mode()
	_update_resolution()
	_motion_enabled = DisplayServer.get_name() != "headless" and not UITheme.reduced_motion_active()
	_apply_plate(_plate, false)
	_request_plate()
	_sync_processing()


func _resolve_profile() -> void:
	if _profile_resolved:
		return
	_profile_resolved = true
	var profile := EraContext.profile_for("")
	if profile == null:
		return
	_era_key = profile.era_id()
	var map_cfg := profile.map_config()
	var raw: Variant = map_cfg.get("backdrop", {})
	_backdrop_cfg = raw as Dictionary if typeof(raw) == TYPE_DICTIONARY else {}


func _view_for_mode() -> String:
	if _backdrop_cfg.is_empty():
		return ""
	var views_raw: Variant = _backdrop_cfg.get("views", {})
	if typeof(views_raw) != TYPE_DICTIONARY:
		return ""
	var views: Dictionary = views_raw as Dictionary
	if views.has(mode):
		return mode
	if views.has("default"):
		return "default"
	if views.has("boot"):
		return "boot"
	return ""


func _build_layers() -> void:
	if _shader_rect != null:
		return
	_shader_rect = ColorRect.new()
	_shader_rect.name = "WorldPlateGrade"
	_shader_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shader_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shader_rect.color = Color.WHITE
	var shader_res: Resource = load(SHADER_PATH)
	if shader_res is Shader:
		_meta = ShaderMaterial.new()
		_meta.shader = shader_res as Shader
		_shader_rect.material = _meta
	add_child(_shader_rect)
	if _meta != null:
		var tokens := EraContext.theme_for(_era_key)
		var top := tokens.color("panel_alt", Color(0.09, 0.11, 0.10, 1.0))
		var mid := tokens.color("mud", Color(0.25, 0.22, 0.16, 1.0))
		var bottom := tokens.color("bg_deep", Color(0.03, 0.04, 0.03, 1.0))
		_meta.set_shader_parameter("fallback_top", top.lightened(0.10))
		_meta.set_shader_parameter("fallback_horizon", mid.lightened(0.18))
		_meta.set_shader_parameter("fallback_bottom", bottom)
		_meta.set_shader_parameter("has_plate", 0.0)


func _request_plate() -> void:
	_resolve_profile()
	var wanted := _view_for_mode()
	if wanted != _view_key:
		_view_key = wanted
		_plate = null
		_apply_plate(null, false)
	if _view_key == "" or not is_inside_tree():
		_waiting_for_plate = false
		return
	var cached := CaptureScript.request_plate(get_tree(), _era_key, _backdrop_cfg, _view_key)
	if cached != null:
		_apply_plate(cached, true)
		_waiting_for_plate = false
	else:
		_waiting_for_plate = not CaptureScript.has_plate(_era_key, _view_key) and not CaptureScript.is_failed(_era_key) and CaptureScript.is_capturing(_era_key)


func _apply_plate(tex: Texture2D, redraw: bool) -> void:
	_plate = tex
	if _meta == null:
		return
	if _plate != null:
		_meta.set_shader_parameter("plate_texture", _plate)
		_meta.set_shader_parameter("has_plate", 1.0)
		var h := maxf(float(_plate.get_height()), 1.0)
		_meta.set_shader_parameter("plate_aspect", float(_plate.get_width()) / h)
	else:
		_meta.set_shader_parameter("has_plate", 0.0)
	if redraw:
		_meta.set_shader_parameter("time", _time)
		_update_resolution()


func set_mode(value: String) -> void:
	if not MODES.has(value):
		value = "default"
	if mode == value and _shader_rect != null:
		return
	mode = value
	if is_inside_tree():
		_resolve_profile()
		_build_layers()
	_apply_mode()
	_request_plate()
	_sync_processing()


func get_mode() -> String:
	return mode


func get_backdrop_source() -> String:
	if _plate != null:
		return "world_plate"
	if _view_key != "" and _waiting_for_plate:
		return "world_plate_pending"
	return "fallback"


func has_world_plate() -> bool:
	return _plate != null


func is_world_ready() -> bool:
	if _view_key == "":
		return true
	if _plate != null:
		return true
	if CaptureScript.is_failed(_era_key):
		return true
	if not _waiting_for_plate:
		return true
	if not CaptureScript.has_plate(_era_key, _view_key) and not CaptureScript.is_capturing(_era_key):
		var cached := CaptureScript.get_plate(_era_key, _view_key)
		if cached != null:
			_apply_plate(cached, true)
			return true
		return CaptureScript.is_failed(_era_key)
	return false


func _sync_processing() -> void:
	# Stay active at a tiny per-frame cost so reduced-motion toggles from the
	# settings screen freeze/resume the overlay while this backdrop is open.
	set_process(true)


func _mode_data() -> Dictionary:
	return MODES.get(mode, MODES["default"]) as Dictionary


func _apply_mode() -> void:
	if _meta == null:
		return
	var data := _mode_data()
	_meta.set_shader_parameter("glow", data.get("glow", Color(0.93, 0.79, 0.54)))
	_meta.set_shader_parameter("lamp", data.get("lamp", Color(1.0, 0.69, 0.35)))
	_meta.set_shader_parameter("glow_strength", float(data.get("glow_strength", 0.42)))
	_meta.set_shader_parameter("lamp_strength", float(data.get("lamp_strength", 0.42)))
	_meta.set_shader_parameter("darkness", float(data.get("darkness", 0.10)))
	_meta.set_shader_parameter("fog", float(data.get("fog", 0.55)))
	_meta.set_shader_parameter("rain", float(data.get("rain", 0.25)))
	_meta.set_shader_parameter("smoke", float(data.get("smoke", 0.45)))
	_meta.set_shader_parameter("embers", float(data.get("embers", 0.0)))
	_meta.set_shader_parameter("paper_warm", float(data.get("paper", 0.0)))
	_meta.set_shader_parameter("saturation", float(data.get("saturation", 0.90)))
	_meta.set_shader_parameter("grade_warmth", float(data.get("grade_warmth", 0.32)))
	_meta.set_shader_parameter("vignette", float(data.get("vignette", 0.58)))
	_meta.set_shader_parameter("motion", 1.0 if _motion_enabled else 0.0)
	_meta.set_shader_parameter("time", _time)


func _update_resolution() -> void:
	if _meta == null:
		return
	var resolved := size
	if resolved.x < 1.0 or resolved.y < 1.0:
		var loop := Engine.get_main_loop()
		var tree := loop as SceneTree
		if tree != null and tree.root != null:
			resolved = Vector2(tree.root.size)
	if resolved.x < 1.0 or resolved.y < 1.0:
		resolved = Vector2(1600.0, 900.0)
	_meta.set_shader_parameter("resolution", resolved)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_update_resolution()


func _process(delta: float) -> void:
	if DisplayServer.get_name() != "headless":
		var motion_now := not UITheme.reduced_motion_active()
		if motion_now != _motion_enabled:
			_motion_enabled = motion_now
			if _meta != null:
				_meta.set_shader_parameter("motion", 1.0 if _motion_enabled else 0.0)
				_meta.set_shader_parameter("time", _time)
	if _waiting_for_plate:
		_poll_accum += delta
		if _poll_accum >= POLL_INTERVAL:
			_poll_accum = 0.0
			var cached := CaptureScript.get_plate(_era_key, _view_key)
			if cached != null:
				_apply_plate(cached, true)
				_waiting_for_plate = false
			elif CaptureScript.is_failed(_era_key):
				_waiting_for_plate = false
	if not _motion_enabled:
		return
	_tick_accum += delta
	if _tick_accum < TICK:
		return
	_tick_accum = 0.0
	_time += TICK
	if _meta != null:
		_meta.set_shader_parameter("time", _time)
