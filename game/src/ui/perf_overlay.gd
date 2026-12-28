extends CanvasLayer

## Reusable production-friendly F3 debug performance overlay.
## Hidden by default, no gameplay HUD, headless-safe, throttled label updates.
## Shows FPS, avg/p95 frame ms, process/physics ms, draw calls, primitives,
## objects, video/texture/buffer MB, active nodes, tier/render scale/renderer.

const SAMPLE_WINDOW: int = 120
const UPDATE_INTERVAL_DEFAULT: float = 0.25
const OVERLAY_LAYER: int = 120

var _tier: String = "High"
var _render_scale: float = 1.0
var _update_interval: float = UPDATE_INTERVAL_DEFAULT
var _panel: PanelContainer
var _label: Label
var _samples: PackedFloat32Array = PackedFloat32Array()
var _sample_index: int = 0
var _sample_count: int = 0
var _elapsed: float = 0.0
var _frames_drawn_last: int = 0
var _refresh_count: int = 0
var _built: bool = false
var _metrics: Dictionary = {}


func _init() -> void:
	layer = OVERLAY_LAYER
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


func _ready() -> void:
	_ensure_built()
	_frames_drawn_last = Engine.get_frames_drawn()
	set_process(visible)
	if visible:
		_reset_samples()
		_refresh_label()


func _process(delta: float) -> void:
	if not visible:
		return
	_frames_drawn_last = Engine.get_frames_drawn()
	_record_sample(delta)
	_elapsed += delta
	if _elapsed >= _update_interval:
		_elapsed = 0.0
		_refresh_label()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if key_event.keycode == KEY_F3 or key_event.physical_keycode == KEY_F3:
		toggle()
		if is_inside_tree():
			get_viewport().set_input_as_handled()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_samples.resize(SAMPLE_WINDOW)
	_samples.fill(0.0)
	_panel = PanelContainer.new()
	_panel.name = "PerfPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.position = Vector2(12.0, 12.0)
	_panel.custom_minimum_size = Vector2(560.0, 0.0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.032, 0.038, 0.82)
	style.border_color = Color(0.45, 0.48, 0.42, 0.55)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.set_content_margin_all(8)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)
	_label = Label.new()
	_label.name = "PerfLabel"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray([
		"Cascadia Mono", "Consolas", "DejaVu Sans Mono", "Liberation Mono", "monospace",
	])
	mono.font_weight = 400
	_label.add_theme_font_override("font", mono)
	_label.add_theme_font_size_override("font_size", 12)
	_label.add_theme_color_override("font_color", Color(0.88, 0.92, 0.84, 0.96))
	_panel.add_child(_label)
	_refresh_label()


func toggle() -> void:
	set_overlay_visible(not visible)


func set_overlay_visible(value: bool) -> void:
	_ensure_built()
	visible = value
	set_process(value)
	if value:
		_reset_samples()
		_frames_drawn_last = Engine.get_frames_drawn()
		_refresh_label()


func is_overlay_visible() -> bool:
	return visible


func set_tier(tier: String) -> void:
	_tier = tier if not tier.is_empty() else "High"
	if _built:
		_refresh_label()


func set_render_scale(scale: float) -> void:
	_render_scale = maxf(0.01, scale)
	if _built:
		_refresh_label()


func set_update_interval(seconds: float) -> void:
	_update_interval = maxf(0.1, seconds)


func get_update_interval() -> float:
	return _update_interval


func get_refresh_count() -> int:
	return _refresh_count


func get_text() -> String:
	_ensure_built()
	return _label.text if _label != null else ""


func get_metrics() -> Dictionary:
	return _metrics.duplicate()


func _reset_samples() -> void:
	_samples.fill(0.0)
	_sample_index = 0
	_sample_count = 0
	_elapsed = 0.0


func _record_sample(delta: float) -> void:
	var frame_ms: float = maxf(0.0, delta * 1000.0)
	_samples[_sample_index] = frame_ms
	_sample_index = (_sample_index + 1) % SAMPLE_WINDOW
	_sample_count = mini(_sample_count + 1, SAMPLE_WINDOW)


func _frame_stats() -> Dictionary:
	if _sample_count <= 0:
		var fallback_ms: float = maxf(0.0, float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0)
		return {"avg_ms": fallback_ms, "p95_ms": fallback_ms}
	var total: float = 0.0
	var sorted: Array[float] = []
	sorted.resize(_sample_count)
	for i in range(_sample_count):
		var value: float = _samples[i]
		total += value
		sorted[i] = value
	sorted.sort()
	var avg_ms: float = total / float(_sample_count)
	var p95_index: int = clampi(int(floor(float(_sample_count - 1) * 0.95)), 0, _sample_count - 1)
	return {"avg_ms": avg_ms, "p95_ms": sorted[p95_index]}


func _refresh_label() -> void:
	_refresh_count += 1
	var stats: Dictionary = _frame_stats()
	var avg_ms: float = float(stats["avg_ms"])
	var p95_ms: float = float(stats["p95_ms"])
	var fps: float = 1000.0 / maxf(avg_ms, 0.001)
	var process_ms: float = float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0
	var physics_ms: float = float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0
	var draw_calls: int = int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	var primitives: int = int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	var objects: int = int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME))
	var video_mb: float = float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / 1048576.0
	var texture_mb: float = float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) / 1048576.0
	var buffer_mb: float = float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED)) / 1048576.0
	var active_nodes: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var frames_drawn: int = Engine.get_frames_drawn()
	var renderer: String = RenderingServer.get_current_rendering_method()
	var adapter: String = RenderingServer.get_video_adapter_name()
	_metrics = {
		"fps": fps,
		"avg_ms": avg_ms,
		"p95_ms": p95_ms,
		"process_ms": process_ms,
		"physics_ms": physics_ms,
		"draw_calls": draw_calls,
		"primitives": primitives,
		"objects": objects,
		"video_mem_mb": video_mb,
		"texture_mem_mb": texture_mb,
		"buffer_mem_mb": buffer_mb,
		"active_nodes": active_nodes,
		"frames_drawn": frames_drawn,
		"tier": _tier,
		"render_scale": _render_scale,
		"renderer": renderer,
		"gpu": adapter,
	}
	var lines: Array[String] = [
		"PERF F3 | tier %s | scale %.2f | renderer %s" % [_tier, _render_scale, renderer],
		"FPS %5.1f | avg %6.2f ms | p95 %6.2f ms | proc %5.2f ms | phys %5.2f ms" % [fps, avg_ms, p95_ms, process_ms, physics_ms],
		"draw %d | prims %d | objs %d" % [draw_calls, primitives, objects],
		"video %.1f MB | tex %.1f MB | buf %.1f MB | nodes %d | frames %d" % [video_mb, texture_mb, buffer_mb, active_nodes, frames_drawn],
	]
	if not adapter.is_empty():
		lines.append("gpu %s" % adapter)
	if _label != null:
		_label.text = "\n".join(lines)
