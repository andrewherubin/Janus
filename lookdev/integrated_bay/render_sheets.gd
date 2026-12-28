extends SceneTree

## Composes labelled contact sheets from the integrated-bay station renders.
## Usage:
##   godot --path . -s res://lookdev/integrated_bay/render_sheets.gd -- \
##     --shots=<1920x1080 render dir> --out=<sheet output dir> --res=1920x1080 [--diag=<diag dir>]
##   Run windowed (not --headless): SubViewport image reads are null in headless mode.

const STATIONS: Array[String] = [
	"inside_trench_bay", "over_the_top", "nml_combat", "duo_closeup",
	"weapons_gear", "first_person_trench", "bay1_dugout", "overview_bay",
]

const LABELS: Dictionary = {
	"inside_trench_bay": "inside_trench_bay — bay 2 fire-step, revetment, duckboards, British A/B, crates, Mills",
	"over_the_top": "over_the_top — British A shoulder view: wire lane, NML, British C vs German B, ruin + German A (~24 m)",
	"nml_combat": "nml_combat — British C vs German B at crater debris, ruin strongpoint beyond",
	"duo_closeup": "duo_closeup — British C (SMLE) and German B (Gewehr 98) 3.5 m apart in NML",
	"weapons_gear": "weapons_gear — SMLE, Gewehr 98, Mills No.5 on crates with sandbag/revet context",
	"first_person_trench": "first_person_trench — bay 3: British FP arms + SMLE viewmodel inside the trench",
	"bay1_dugout": "bay1_dugout — bay 1: dugout entrance, wet floor, duckboards, corrugated revetment",
	"overview_bay": "overview_bay — 30 m trench line, wire belts, NML and ruin strongpoint establishing view",
}

var _jobs: Array = []
var _job_index: int = 0
var _wait: int = 0
var _sub: SubViewport
var _canvas: Control


class SheetCanvas extends Control:
	var sheet_data: Dictionary = {}
	var textures: Dictionary = {}
	var font: Font

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		draw_rect(Rect2(0, 0, w, h), Color("#121417"))
		draw_rect(Rect2(0, 0, w, 6), Color("#8c7a4e"))
		draw_string(font, Vector2(56, 58), str(sheet_data.get("title", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 36, Color("#f1f3f5"))
		draw_string(font, Vector2(58, 88), str(sheet_data.get("subtitle", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("#a9b0b8"))
		var cols: int = int(sheet_data.get("cols", 3))
		var rows: int = int(sheet_data.get("rows", 2))
		var cell_w: float = float(sheet_data.get("cell_w", 800))
		var cell_h: float = float(sheet_data.get("cell_h", 450))
		var label_h: float = float(sheet_data.get("label_h", 30))
		var gap_x: float = float(sheet_data.get("gap_x", 30))
		var gap_y: float = float(sheet_data.get("gap_y", 14))
		var start_y: float = float(sheet_data.get("start_y", 112))
		var total_w: float = float(cols) * cell_w + float(cols - 1) * gap_x
		var start_x: float = (w - total_w) * 0.5
		var cells: Array = sheet_data.get("cells", [])
		for i in range(cells.size()):
			var cell: Dictionary = cells[i]
			var cx: float = start_x + float(i % cols) * (cell_w + gap_x)
			var cy: float = start_y + float(int(i / cols)) * (cell_h + label_h + gap_y)
			var kind: String = str(cell.get("kind", "image"))
			if kind == "info":
				draw_rect(Rect2(cx, cy, cell_w, cell_h + label_h), Color("#1c2127"))
				draw_rect(Rect2(cx, cy, 6, cell_h + label_h), Color("#8c7a4e"))
				draw_string(font, Vector2(cx + 28, cy + 52), str(cell.get("head", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color("#f1f3f5"))
				var lines: Array = cell.get("lines", [])
				var step_y: float = maxf(26.0, float(cell_h) / float(maxi(lines.size(), 1) + 1))
				for j in range(lines.size()):
					draw_string(font, Vector2(cx + 28, cy + 86 + float(j) * step_y), str(lines[j]), HORIZONTAL_ALIGNMENT_LEFT, cell_w - 50, 17, Color("#cfd5db"))
			else:
				draw_rect(Rect2(cx, cy, cell_w, cell_h), Color("#1c1f23"))
				var key: String = str(cell.get("path", ""))
				if textures.has(key):
					draw_texture_rect(textures[key], Rect2(cx, cy, cell_w, cell_h), false)
				draw_rect(Rect2(cx, cy + cell_h, cell_w, label_h), Color("#1a1e22"))
				draw_string(font, Vector2(cx + 10, cy + cell_h + 21), str(cell.get("label", "")), HORIZONTAL_ALIGNMENT_LEFT, cell_w - 20, 16, Color("#e3e8ec"))
		var footer: Array = sheet_data.get("footer", [])
		var fy: float = float(sheet_data.get("footer_y", h - 120))
		for i in range(footer.size()):
			draw_string(font, Vector2(58, fy + float(i) * 24), str(footer[i]), HORIZONTAL_ALIGNMENT_LEFT, w - 116, 16, Color("#a9b0b8"))


func _initialize() -> void:
	var shots_dir: String = ""
	var out_dir: String = ""
	var diag_dir: String = ""
	var res: String = "1920x1080"
	for raw in OS.get_cmdline_user_args():
		var s: String = String(raw)
		if s.begins_with("--shots="):
			shots_dir = s.substr(8)
		elif s.begins_with("--out="):
			out_dir = s.substr(6)
		elif s.begins_with("--res="):
			res = s.substr(6)
		elif s.begins_with("--diag="):
			diag_dir = s.substr(7)
	if shots_dir == "" or out_dir == "":
		push_error("usage: --shots=<render dir> --out=<sheet dir> [--res=1920x1080]")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out_dir)
	_build_jobs(shots_dir, out_dir, res, diag_dir)
	_sub = SubViewport.new()
	_sub.size = Vector2i(int(_jobs[0]["w"]), int(_jobs[0]["h"]))
	_sub.transparent_bg = false
	_sub.disable_3d = true
	_sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_sub)
	_canvas = SheetCanvas.new()
	_canvas.size = Vector2(_sub.size)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.font = ThemeDB.fallback_font
	_sub.add_child(_canvas)
	_prepare_job(0)


func _build_jobs(shots_dir: String, out_dir: String, res: String, diag_dir: String = "") -> void:
	var _unused: String = res
	var key_order: Array[String] = [
		"inside_trench_bay", "over_the_top", "nml_combat",
		"duo_closeup", "weapons_gear", "first_person_trench",
	]
	var key_cells: Array = []
	for st in key_order:
		key_cells.append({
			"kind": "image",
			"path": shots_dir.path_join("%s_1920x1080.png" % st),
			"label": String(LABELS[st]),
		})
	_jobs.append({
		"output": out_dir.path_join("sheet_key_6_stations_2560x1440.png"),
		"w": 2560, "h": 1440, "cols": 3, "rows": 2,
		"cell_w": 800, "cell_h": 450, "label_h": 30, "gap_x": 30, "gap_y": 16, "start_y": 116,
		"title": "Gate 1 Integrated Bay — key stations (1920x1080 renders)",
		"subtitle": "Compiled 128 m terrain patch + trench kit + posed British/German LOD0 soldiers + SMLE / Gewehr 98 / Mills + British FP arms · Godot 4.8 Forward+",
		"cells": key_cells,
		"footer_y": 1155,
		"footer": [
			"All four Gate 1 look-dev streams + polish passes combined in one Forward+ scene under the terrain lab's overcast HDRI, fog, ACES exposure 0.88 and grade.",
			"3 British + 2 German posed figures (weapon-fit IK arms/legs), 8 stations at 1920x1080 and 1600x900; see docs/lookdev/INTEGRATED_BAY.md.",
			"This sheet is a look-dev review aid, not Gate 1 sign-off; weakest points remain static poses, stylised faces/hands, sandbag silhouettes and the dark dugout interior.",
		],
	})
	var all_cells: Array = []
	for st in STATIONS:
		all_cells.append({
			"kind": "image",
			"path": shots_dir.path_join("%s_1920x1080.png" % st),
			"label": String(LABELS[st]),
		})
	all_cells.append({
		"kind": "info",
		"head": "Scene inventory",
		"lines": [
			"Terrain: 128 m compiled patch — 0.5 m heightfield, baked splat, strip, water.",
			"Kit: 42 modules — revetments, duckboards, fire-step, sandbags, wire, debris,",
			"trees, ruins, dugout, pillbox, crates, barrel, ladder.",
			"Figures: British A (fire step, aiming), B (crouched, high port), C (NML aim);",
			"German A (ruin ~24 m), B (crater outpost).",
			"Weapons: held SMLE/G98, crossing gear vignette, 5 Mills No.5, FP SMLE/arms.",
			"Outputs (outside repo): C:/Users/Andrew/AppData/Local/Temp/opencode/",
			"lookdev-shots/integrated/ · details in docs/lookdev/INTEGRATED_BAY.md",
		],
	})
	_jobs.append({
		"output": out_dir.path_join("sheet_all_8_stations_2560x1440.png"),
		"w": 2560, "h": 1440, "cols": 3, "rows": 3,
		"cell_w": 720, "cell_h": 405, "label_h": 30, "gap_x": 40, "gap_y": 14, "start_y": 104,
		"title": "Gate 1 Integrated Bay — all 8 stations (1920x1080 renders)",
		"subtitle": "Terrain + trench kit + British/German characters + SMLE / Gewehr 98 / Mills together · contact sheet 2560x1440",
		"cells": all_cells,
		"footer": [],
	})
	var small_cells: Array = []
	for st in key_order:
		small_cells.append({
			"kind": "image",
			"path": shots_dir.path_join("%s_1920x1080.png" % st),
			"label": String(LABELS[st]),
		})
	_jobs.append({
		"output": out_dir.path_join("sheet_key_6_stations_1920x1080.png"),
		"w": 1920, "h": 1080, "cols": 3, "rows": 2,
		"cell_w": 600, "cell_h": 337.5, "label_h": 26, "gap_x": 22, "gap_y": 12, "start_y": 92,
		"title": "Gate 1 Integrated Bay — key stations",
		"subtitle": "Terrain + kit + British/German soldiers + SMLE / Gewehr 98 / Mills + FP arms · Godot 4.8 Forward+ · 1920x1080 sheet",
		"cells": small_cells,
		"footer": [],
	})
	if diag_dir != "":
		var diag_order: Array = [
			["diag_british_aim_right_hand_side", "British aim — trigger hand right side"],
			["diag_british_aim_trigger_closeup", "British aim — trigger hand close-up"],
			["diag_british_aim_both_hands_top", "British aim — both hands top / 3q"],
			["diag_british_aim_stance_side", "British aim — stance / shoulder / cheek weld"],
			["diag_german_aim_right_hand_side", "German aim — trigger hand right side"],
			["diag_german_aim_trigger_closeup", "German aim — trigger hand close-up"],
			["diag_german_aim_both_hands_top", "German aim — both hands top / 3q"],
			["diag_german_aim_stance_side", "German aim — stance / shoulder / cheek weld"],
			["diag_british_port_both_hands_top", "British high-port — both hands"],
			["diag_fp_view_wide", "First-person trench — full FP viewmodel"],
			["diag_fp_both_hands", "First-person — both hands / fore-end"],
		]
		var diag_cells: Array = []
		for d in diag_order:
			diag_cells.append({
				"kind": "image",
				"path": diag_dir.path_join("%s_1920x1080.png" % String(d[0])),
				"label": String(d[1]),
			})
		diag_cells.append({
			"kind": "info",
			"head": "Hand / arm contact diagnostics",
			"lines": [
				"1920x1080 close-ups from the live scene; FP views show the camera-local SMLE rig.",
				"grip_poses.json weapon_fit: wrist_pos_m + hand_rot_quat_xyzw per weapon/hand.",
				"Right hand: thumb up/over stock wrist, palm inward, fingers wrapped, index on trigger.",
				"Left hand: cupped under the fore-end ahead of the magazine, fingers up far side.",
				"All five soldiers + FP arms use weapon-fit IK; verbose HAND_REACH error 0.00 mm.",
				"Extra views in diagnostics/: right-hand top/rear/shooter 3/4, support, FP right/support/trigger.",
				"Outputs outside repo: lookdev-shots/integrated/final_v2/ (see INTEGRATED_BAY.md).",
			],
		})
		_jobs.append({
			"output": out_dir.path_join("sheet_hand_diagnostics_2560x1440.png"),
			"w": 2560, "h": 1440, "cols": 4, "rows": 3,
			"cell_w": 608, "cell_h": 342, "label_h": 28, "gap_x": 20, "gap_y": 12, "start_y": 104,
			"title": "Gate 1 Integrated Bay — hand / arm / weapon contact diagnostics (v2)",
			"subtitle": "Weapon-fit right-hand and left-hand IK on SMLE / Gewehr 98 + two-arm FP rig · Godot 4.8 Forward+ · 2560x1440",
			"cells": diag_cells,
			"footer_y": 1330,
			"footer": [
				"Weapon-fit wrist transforms and orientations come from game/assets/ww1/characters/grip_poses.json; see docs/lookdev/INTEGRATED_BAY.md for contact offsets, reach diagnostics and known gaps.",
			],
		})


func _prepare_job(index: int) -> void:
	_job_index = index
	var job: Dictionary = _jobs[index]
	_canvas.textures.clear()
	var cells: Array = job["cells"]
	for cell in cells:
		if str(cell.get("kind", "image")) != "image":
			continue
		var path: String = str(cell["path"])
		if _canvas.textures.has(path):
			continue
		var img: Image = Image.load_from_file(path)
		if img == null:
			push_error("failed to load sheet cell image " + path)
			continue
		img.convert(Image.FORMAT_RGBA8)
		img.resize(int(job["cell_w"]), int(job["cell_h"]), Image.INTERPOLATE_LANCZOS)
		_canvas.textures[path] = ImageTexture.create_from_image(img)
	_canvas.sheet_data = job
	_sub.size = Vector2i(int(job["w"]), int(job["h"]))
	_canvas.size = Vector2(float(job["w"]), float(job["h"]))
	_canvas.queue_redraw()
	_wait = 6


func _process(_delta: float) -> bool:
	if _wait > 0:
		_wait -= 1
		if _wait == 0:
			var job: Dictionary = _jobs[_job_index]
			var out_path: String = str(job["output"])
			var img: Image = _sub.get_texture().get_image()
			var err: int = img.save_png(out_path)
			print("INTEGRATED_SHEET path=%s w=%d h=%d err=%d" % [out_path, img.get_width(), img.get_height(), err])
			_job_index += 1
			if _job_index >= _jobs.size():
				quit(0)
				return true
			_prepare_job(_job_index)
	return false
