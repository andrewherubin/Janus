extends SceneTree

## Compose 2560x1440 contact sheets for the Rifle Animation Lab from 1920x1080
## stills. Run windowed (SubViewport texture readback is unavailable headless):
##   godot --path . -s res://lookdev/rifle_anim_lab/render_sheets.gd -- \
##     --shots=<1920x1080 render dir> --out=<sheet output dir>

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

var _jobs: Array = []
var _job_index: int = 0
var _wait_frames: int = 0
var _sub: SubViewport
var _canvas: SheetCanvas


func _initialize() -> void:
	var shots := ""
	var out := ""
	for raw in OS.get_cmdline_user_args():
		var s: String = String(raw)
		if s.begins_with("--shots="):
			shots = s.substr(8)
		elif s.begins_with("--out="):
			out = s.substr(6)
	if shots.is_empty() or out.is_empty():
		push_error("usage: --shots=<1920x1080 dir> --out=<sheet dir>")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	_build_jobs(shots, out)
	_sub = SubViewport.new()
	_sub.size = Vector2i(2560, 1440)
	_sub.transparent_bg = false
	_sub.disable_3d = true
	_sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_sub)
	_canvas = SheetCanvas.new()
	_canvas.size = Vector2(2560, 1440)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.font = ThemeDB.fallback_font
	_sub.add_child(_canvas)
	_prepare_job(0)


func _cell(shots: String, shot: String, label: String) -> Dictionary:
	return {"path": shots.path_join("%s.png" % shot), "label": label}


func _sheet(shots: String, out: String, file: String, title: String, subtitle: String, items: Array) -> void:
	var cells: Array = []
	for item in items:
		var arr: Array = item as Array
		cells.append(_cell(shots, str(arr[0]), str(arr[1])))
	_jobs.append({"output": out.path_join(file), "title": title, "subtitle": subtitle, "cols": 3, "cells": cells})


func _build_jobs(shots: String, out: String) -> void:
	var sub := "Project-authored two-handed SMLE / Gewehr 98 clips on 53-bone rigs - 30 fps - 56 tracks/clip - Godot 4.8 Forward+ 1920x1080"
	_sheet(shots, out, "sheet_british_aim_loco.png",
		"Rifle combat animations - British SMLE aim & aim-locomotion",
		sub,
		[
			["british_rifle_aim_idle", "rifle_aim_idle @ 0.6 s (breathing/sway)"],
			["british_aim_idle_full", "rifle_aim_idle full body - shouldered, cheek weld"],
			["british_rifle_aim_crouch", "rifle_aim_crouch @ 0.8 s"],
			["british_rifle_aim_walk_p1", "rifle_aim_walk @ 0.25 s (UAL lower body + aim upper)"],
			["british_rifle_aim_walk_p2", "rifle_aim_walk @ 0.55 s"],
			["british_rifle_aim_jog_p1", "rifle_aim_jog @ 0.20 s"],
			["british_rifle_aim_jog_p2", "rifle_aim_jog @ 0.50 s"],
			["british_diag_aim_side", "diag aim side - shoulder pocket / cheek / hand grip"],
			["british_diag_aim_front", "diag aim front - sight line / support hand"],
		])
	_sheet(shots, out, "sheet_british_bolt_reload.png",
		"Rifle combat animations - British SMLE bolt cycle & magazine reload",
		sub + " - bolt/trigger/magazine tracks from WW1ActionTimeline snapshots",
		[
			["british_rifle_bolt_cycle_p1", "bolt_cycle @ 0.15 s unlock"],
			["british_rifle_bolt_cycle_p2", "bolt_cycle @ 0.34 s pull back"],
			["british_rifle_bolt_cycle_p3", "bolt_cycle @ 0.52 s push forward"],
			["british_rifle_bolt_cycle_p4", "bolt_cycle @ 0.66 s lock / return"],
			["british_rifle_reload_p1", "reload_smle @ 0.40 s bolt open / mag release"],
			["british_rifle_reload_p2", "reload_smle @ 0.72 s magazine drop"],
			["british_rifle_reload_p3", "reload_smle @ 1.02 s fresh mag from pouch"],
			["british_rifle_reload_p4", "reload_smle @ 1.42 s magazine insert"],
			["british_rifle_reload_p5", "reload_smle @ 1.95 s bolt close"],
		])
	_sheet(shots, out, "sheet_british_reactions_hands.png",
		"Rifle combat animations - British SMLE fire, flinch, bayonet, death & hand diagnostics",
		sub,
		[
			["british_rifle_fire_recoil", "fire_recoil @ 0.10 s (muzzle event 0.04 s)"],
			["british_rifle_hit_flinch", "hit_flinch @ 0.07 s peak"],
			["british_rifle_bayonet_thrust", "bayonet_thrust @ 0.20 s lunge"],
			["british_rifle_death_fall_p1", "death_fall @ 0.55 s buckle"],
			["british_rifle_death_fall_p2", "death_fall @ 1.15 s collapse"],
			["british_rifle_death_fall_p3", "death_fall @ 2.40 s ground"],
			["british_diag_right_hand", "diag right hand - thumb-up stock grip, index trigger"],
			["british_diag_left_hand", "diag left support hand under fore-end"],
			["british_diag_aim_rear", "diag aim rear - shoulder/cheek (lab skin cut visible)"],
		])
	_sheet(shots, out, "sheet_german_aim_loco.png",
		"Rifle combat animations - German Gewehr 98 aim & aim-locomotion",
		sub,
		[
			["german_rifle_aim_idle", "rifle_aim_idle_g98 @ 0.6 s"],
			["german_aim_idle_full", "rifle_aim_idle_g98 full body"],
			["german_rifle_aim_crouch", "rifle_aim_crouch_g98 @ 0.8 s"],
			["german_rifle_aim_walk_p1", "rifle_aim_walk_g98 @ 0.25 s"],
			["german_rifle_aim_walk_p2", "rifle_aim_walk_g98 @ 0.55 s"],
			["german_rifle_aim_jog_p1", "rifle_aim_jog_g98 @ 0.20 s"],
			["german_rifle_aim_jog_p2", "rifle_aim_jog_g98 @ 0.50 s"],
			["german_diag_aim_side", "diag aim side - Gewehr 98 shoulder/cheek"],
			["german_diag_aim_front", "diag aim front - Gewehr 98 sight line"],
		])
	_sheet(shots, out, "sheet_german_bolt_reload.png",
		"Rifle combat animations - German Gewehr 98 bolt cycle & stripper-clip reload",
		sub + " - bolt/clip tracks from WW1ActionTimeline snapshots",
		[
			["german_rifle_bolt_cycle_p1", "bolt_cycle_g98 @ 0.15 s unlock"],
			["german_rifle_bolt_cycle_p2", "bolt_cycle_g98 @ 0.34 s pull back"],
			["german_rifle_bolt_cycle_p3", "bolt_cycle_g98 @ 0.52 s push forward"],
			["german_rifle_bolt_cycle_p4", "bolt_cycle_g98 @ 0.66 s lock / return"],
			["german_rifle_reload_p1", "reload_g98 @ 0.40 s bolt open"],
			["german_rifle_reload_p2", "reload_g98 @ 0.72 s clip guide"],
			["german_rifle_reload_p3", "reload_g98 @ 1.02 s clip insert"],
			["german_rifle_reload_p4", "reload_g98 @ 1.42 s round push (x5 events)"],
			["german_rifle_reload_p5", "reload_g98 @ 1.95 s clip eject / bolt close"],
		])
	_sheet(shots, out, "sheet_german_reactions_hands.png",
		"Rifle combat animations - German Gewehr 98 fire, flinch, bayonet, death & hand diagnostics",
		sub,
		[
			["german_rifle_fire_recoil", "fire_recoil_g98 @ 0.10 s"],
			["german_rifle_hit_flinch", "hit_flinch_g98 @ 0.07 s"],
			["german_rifle_bayonet_thrust", "bayonet_thrust_g98 @ 0.20 s"],
			["german_rifle_death_fall_p1", "death_fall_g98 @ 0.55 s"],
			["german_rifle_death_fall_p2", "death_fall_g98 @ 1.15 s"],
			["german_rifle_death_fall_p3", "death_fall_g98 @ 2.40 s"],
			["german_diag_right_hand", "diag right hand - thumb-up stock grip"],
			["german_diag_left_hand", "diag left support hand"],
			["german_diag_aim_rear", "diag aim rear - shoulder/cheek"],
		])
	_sheet(shots, out, "sheet_diagnostics_squad_lod1.png",
		"Rifle combat animations - bolt/clip/reload hand closeups, 8-actor range & LOD1 rigs",
		sub,
		[
			["british_diag_bolt_hand", "SMLE bolt hand @ 0.36 s (bolt open)"],
			["british_diag_reload_hand", "SMLE fresh magazine hand @ 0.72 s"],
			["german_diag_bolt_hand", "G98 bolt hand @ 0.36 s (bolt open)"],
			["german_diag_reload_hand", "G98 stripper clip hand @ 1.02 s"],
			["squad_range", "8-actor trench range: aim walk/jog/crouch, bolt, reload"],
			["british_lod1_aim_idle", "British LOD1 aim idle"],
			["german_lod1_aim_idle", "German LOD1 aim idle"],
			["british_lod1_bolt_cycle", "British LOD1 bolt cycle @ 0.36 s"],
			["german_lod1_reload", "German LOD1 reload @ 1.27 s"],
		])


func _prepare_job(index: int) -> void:
	_job_index = index
	var job: Dictionary = _jobs[index] as Dictionary
	_canvas.textures.clear()
	for cell_v in (job["cells"] as Array):
		var cell: Dictionary = cell_v as Dictionary
		var path: String = str(cell["path"])
		if _canvas.textures.has(path):
			continue
		var img := Image.load_from_file(path)
		if img == null:
			push_error("failed to load sheet cell image " + path)
			continue
		img.convert(Image.FORMAT_RGBA8)
		img.resize(720, 405, Image.INTERPOLATE_LANCZOS)
		_canvas.textures[path] = ImageTexture.create_from_image(img)
	_canvas.sheet_data = job
	_canvas.queue_redraw()
	_wait_frames = 5


func _process(_delta: float) -> bool:
	_wait_frames -= 1
	if _wait_frames <= 0:
		var job: Dictionary = _jobs[_job_index] as Dictionary
		var out_path: String = str(job["output"])
		var tex: ViewportTexture = _sub.get_texture()
		var img: Image = tex.get_image() if tex != null else null
		if img == null:
			push_error("contact sheet viewport image unavailable for " + out_path)
			quit(1)
			return true
		img.save_png(out_path)
		print("SHEET|" + out_path + "|" + str(img.get_width()) + "|" + str(img.get_height()))
		_job_index += 1
		if _job_index >= _jobs.size():
			print("SHEETS_DONE")
			quit(0)
			return true
		_prepare_job(_job_index)
	return false
