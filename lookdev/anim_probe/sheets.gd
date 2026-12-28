extends SceneTree

## Compose 2560x1440 contact sheets for the animation probe from 1920x1080 renders.

class SheetCanvas extends Control:
	var sheet_data: Dictionary = {}
	var textures: Dictionary = {}
	var font: Font

	func _draw() -> void:
		draw_rect(Rect2(0, 0, 2560, 1440), Color("#121417"))
		draw_rect(Rect2(0, 0, 2560, 6), Color("#8c7a4e"))
		draw_string(font, Vector2(160, 58), str(sheet_data.get("title", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color("#f1f3f5"))
		draw_string(font, Vector2(160, 86), str(sheet_data.get("subtitle", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color("#a9b0b8"))
		var cols: int = int(sheet_data.get("cols", 3))
		var cell_w: float = 720.0
		var img_h: float = 405.0
		var label_h: float = 30.0
		var gap_x: float = 40.0
		var gap_y: float = 14.0
		var total_w: float = cols * cell_w + (cols - 1) * gap_x
		var start_x: float = (2560.0 - total_w) * 0.5
		var start_y: float = 100.0
		var cells: Array = sheet_data.get("cells", [])
		for i in range(cells.size()):
			var cell: Dictionary = cells[i]
			var cx: float = start_x + (i % cols) * (cell_w + gap_x)
			var cy: float = start_y + int(i / cols) * (img_h + label_h + gap_y)
			draw_rect(Rect2(cx - 1, cy - 1, cell_w + 2, img_h + label_h + 2), Color("#383e46"))
			draw_rect(Rect2(cx, cy, cell_w, img_h), Color("#1c1f23"))
			var key: String = str(cell.get("path", ""))
			if textures.has(key):
				draw_texture_rect(textures[key], Rect2(cx, cy, cell_w, img_h), false)
			draw_rect(Rect2(cx, cy + img_h, cell_w, label_h), Color("#1a1e22"))
			draw_string(font, Vector2(cx + 10, cy + img_h + 21), str(cell.get("label", "")), HORIZONTAL_ALIGNMENT_LEFT, cell_w - 20, 19, Color("#e3e8ec"))

var sub: SubViewport
var canvas: SheetCanvas
var jobs: Array = []
var job_index: int = 0
var wait_frames: int = 0

func _initialize() -> void:
	var f := FileAccess.open("res://sheets_job.json", FileAccess.READ)
	if f == null:
		push_error("missing sheets_job.json")
		quit(1)
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if not (parsed is Dictionary):
		push_error("bad sheets_job.json")
		quit(1)
		return
	jobs = (parsed as Dictionary)["sheets"]
	sub = SubViewport.new()
	sub.size = Vector2i(2560, 1440)
	sub.transparent_bg = false
	sub.disable_3d = true
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sub)
	canvas = SheetCanvas.new()
	canvas.size = Vector2(2560, 1440)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.font = ThemeDB.fallback_font
	sub.add_child(canvas)
	_prepare_job(0)

func _prepare_job(index: int) -> void:
	job_index = index
	var job: Dictionary = jobs[index]
	canvas.textures.clear()
	var cells: Array = job["cells"]
	for cell_v in cells:
		var cell: Dictionary = cell_v
		var path: String = str(cell["path"])
		if canvas.textures.has(path):
			continue
		var img := Image.load_from_file(path)
		if img == null:
			push_error("failed to load sheet cell image " + path)
			continue
		img.convert(Image.FORMAT_RGBA8)
		img.resize(720, 405, Image.INTERPOLATE_LANCZOS)
		canvas.textures[path] = ImageTexture.create_from_image(img)
	canvas.sheet_data = job
	canvas.queue_redraw()
	wait_frames = 5

func _process(_delta: float) -> bool:
	wait_frames -= 1
	if wait_frames <= 0:
		var job: Dictionary = jobs[job_index]
		var out_path: String = str(job["output"])
		var tex: ViewportTexture = sub.get_texture()
		var img: Image = tex.get_image() if tex != null else null
		if img == null:
			push_error("contact sheet viewport image unavailable for " + out_path)
			quit(1)
			return true
		img.save_png(out_path)
		print("SHEET|" + out_path + "|" + str(img.get_width()) + "|" + str(img.get_height()))
		job_index += 1
		if job_index >= jobs.size():
			print("SHEETS_DONE")
			quit(0)
			return true
		_prepare_job(job_index)
	return false
