"""Render Godot 4.8 Forward+ look-dev probes and contact sheets for WW1 weapons.

A throw-away Godot project is created outside the repository (default
%TEMP%/opencode/lookdev-shots/weapons/probe) with the weapon asset folders
copied in; screenshots, reports and contact sheets are written outside the
repository. No Godot project or import cache is ever created inside the repo.

Shot sets (exactly 9 per weapon per resolution, 27 per resolution):
  rifles (smle_no1_mk3, gewehr_98):
    side_right, side_left, three_quarter, closeup_action, hip, ads,
    reload_bolt_open, side_lod1, side_world
  mills_no5 (grenade; no shoulder/ADS shots):
    side_right, side_left, three_quarter, inspect_close, inspect_held,
    lever_detail, pin_pulled, side_lod1, side_world

Usage:
    python tools/ww1_art/render_probe.py --res 1920x1080
    python tools/ww1_art/render_probe.py --res 1600x900
    python tools/ww1_art/render_probe.py --sheets
    python tools/ww1_art/render_probe.py --verify
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import shutil
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_GODOT = r"C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe"
DEFAULT_ASSETS = REPO_ROOT / "game" / "assets" / "eras" / "ww1" / "weapons"
WEAPONS = ("smle_no1_mk3", "gewehr_98", "mills_no5")
RIFLES = ("smle_no1_mk3", "gewehr_98")
RESOLUTIONS = ("1600x900", "1920x1080")

SHOT_ORDER = {
    "smle_no1_mk3": [
        "side_right", "side_left", "three_quarter", "closeup_action", "hip", "ads",
        "reload_bolt_open", "side_lod1", "side_world",
    ],
    "gewehr_98": [
        "side_right", "side_left", "three_quarter", "closeup_action", "hip", "ads",
        "reload_bolt_open", "side_lod1", "side_world",
    ],
    "mills_no5": [
        "side_right", "side_left", "three_quarter", "inspect_close", "inspect_held",
        "lever_detail", "pin_pulled", "side_lod1", "side_world",
    ],
}

SHOT_LABELS = {
    "side_right": "right profile (LOD0)",
    "side_left": "left profile (LOD0)",
    "three_quarter": "full product, three-quarter",
    "closeup_action": "receiver / action / magazine close-up",
    "hip": "first-person hip composition (FOV 74, sling hidden)",
    "ads": "iron-sight alignment (FOV 48, 0.20 m eye relief, sling hidden)",
    "reload_bolt_open": "bolt handle lifted 62 deg, retracted 85 mm",
    "inspect_close": "primed close-up: top plug, lever, split-ring",
    "inspect_held": "held / priming angle (top-right three-quarter)",
    "lever_detail": "lever hinge, striker lever and safety ring detail",
    "pin_pulled": "safety pin pulled out (primed state)",
    "side_lod1": "LOD1 profile (downsampled 1K / 512 maps)",
    "side_world": "world profile (downsampled 512 maps)",
}

MIN_BYTES = 20000
MIN_STD = 0.03
MIN_FG_FRAC = 0.02

PROJECT_GODOT = """config_version=5

[application]
config/name="ww1-weapon-probe"
run/max_fps=0

[display]
window/size/viewport_width={W}
window/size/viewport_height={H}
window/stretch/mode="disabled"

[rendering]
renderer/rendering_method="forward_plus"
anti_aliasing/quality/msaa_3d=2
anti_aliasing/quality/screen_space_aa=1
textures/default_filters/anisotropic_filtering_level=4
lights_and_shadows/directional_shadow/size=4096
lights_and_shadows/directional_shadow/soft_shadow_filter_quality=3
environment/defaults/default_clear_color=Color(0.36, 0.38, 0.40, 1)
"""

GD_SCRIPT = r'''extends SceneTree

const BACKGROUND := Color(0.36, 0.38, 0.40)

var stage: Node3D
var camera: Camera3D
var sun: DirectionalLight3D
var fill: DirectionalLight3D
var rim: DirectionalLight3D
var current_gun: Node3D = null
var lod_extras: Dictionary = {}
var current_id: String = ""
var initial_xforms: Dictionary = {}
var shots: Array = []
var shot_index: int = 0
var wait_frames: int = 0
var out_dir: String = ""
var weapons: Array = []
var phase: String = "load"

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.substr(6)
		elif arg.begins_with("--weapons="):
			weapons = Array(arg.substr(10).split(","))
	_build_stage()
	_start_weapon(0)

func _build_stage() -> void:
	stage = Node3D.new()
	stage.name = "Stage"
	root.add_child(stage)

	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = BACKGROUND
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.50, 0.54, 0.60)
	sm.sky_horizon_color = Color(0.78, 0.79, 0.80)
	sm.ground_bottom_color = Color(0.20, 0.20, 0.21)
	sm.ground_horizon_color = Color(0.55, 0.56, 0.58)
	sm.sun_angle_max = 65.0
	sm.sun_curve = 0.25
	sm.sky_energy_multiplier = 1.0
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.85
	env.ambient_light_sky_contribution = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.tonemap_white = 1.2
	we.environment = env
	stage.add_child(we)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46.0, 38.0, 0.0)
	sun.light_color = Color(1.0, 0.97, 0.92)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.shadow_blur = 2.0
	sun.directional_shadow_max_distance = 8.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	stage.add_child(sun)

	fill = DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-18.0, -125.0, 0.0)
	fill.light_color = Color(0.80, 0.86, 1.0)
	fill.light_energy = 0.45
	fill.shadow_enabled = false
	stage.add_child(fill)

	rim = DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-28.0, -150.0, 0.0)
	rim.light_color = Color(0.95, 0.97, 1.0)
	rim.light_energy = 0.65
	rim.shadow_enabled = false
	stage.add_child(rim)

	camera = Camera3D.new()
	camera.near = 0.02
	camera.far = 30.0
	camera.fov = 40.0
	stage.add_child(camera)
	camera.current = true

func _load_glb(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_file(path, st)
	if err != 0:
		push_error("failed to load " + path + " err=" + str(err))
		return null
	var scene := doc.generate_scene(st)
	return scene

func _start_weapon(index: int) -> void:
	if index >= weapons.size():
		print("PROBE_DONE")
		quit()
		return
	current_id = weapons[index]
	var path := "res://assets/" + current_id + "/" + current_id + "_lod0.glb"
	current_gun = _load_glb(path)
	initial_xforms.clear()
	if current_gun != null:
		stage.add_child(current_gun)
		_record_xforms(current_gun)
	lod_extras.clear()
	for lod_name in ["lod1", "world"]:
		var lp: String = "res://assets/" + current_id + "/" + current_id + "_" + lod_name + ".glb"
		var extra: Node3D = _load_glb(lp)
		if extra != null:
			stage.add_child(extra)
			_record_xforms(extra)
			extra.visible = false
			lod_extras[lod_name] = extra
	shots = _build_shots(current_id)
	shot_index = 0
	phase = "next"

func _build_shots(id: String) -> Array:
	var names: Array = []
	if id == "mills_no5":
		names = ["side_right", "side_left", "three_quarter", "inspect_close", "inspect_held",
			"lever_detail", "pin_pulled", "side_lod1", "side_world"]
	else:
		names = ["side_right", "side_left", "three_quarter", "closeup_action", "hip", "ads",
			"reload_bolt_open", "side_lod1", "side_world"]
	var list: Array = []
	for nm in names:
		list.append({"name": nm})
	return list

func _record_xforms(node: Node) -> void:
	if node is Node3D:
		initial_xforms[node] = (node as Node3D).transform
	for child in node.get_children():
		_record_xforms(child)

func _set_visible_all(node: Node, shown: bool) -> void:
	if node is Node3D:
		(node as Node3D).visible = shown
	for child in node.get_children():
		_set_visible_all(child, shown)

func _socket_pos(name: String) -> Vector3:
	if current_gun == null:
		return Vector3.ZERO
	var n := current_gun.find_child(name, true, false)
	if n == null:
		return Vector3.ZERO
	return (n as Node3D).global_position

func _hide_node(node_name: String) -> void:
	if current_gun == null:
		return
	var n := current_gun.find_child(node_name, true, false)
	if n != null and n is Node3D:
		(n as Node3D).visible = false

func _apply_rifle_side(side_sign: float) -> void:
	camera.fov = 22.0
	camera.position = Vector3(1.95 * side_sign, 0.0, -0.28)
	camera.look_at(Vector3(0.0, -0.038, -0.28), Vector3.UP)

func _apply_mills_side(side_sign: float) -> void:
	camera.fov = 22.0
	camera.position = Vector3(0.42 * side_sign, 0.0, 0.0)
	camera.look_at(Vector3(0.0, -0.004, 0.0), Vector3.UP)

func _apply_shot(shot: Dictionary) -> void:
	var nm: String = shot["name"]
	var is_mills: bool = current_id == "mills_no5"
	if current_gun != null:
		current_gun.transform = Transform3D.IDENTITY
		current_gun.visible = true
		_set_visible_all(current_gun, true)
		for node in initial_xforms:
			(node as Node3D).transform = initial_xforms[node]
	for lod_name in lod_extras:
		(lod_extras[lod_name] as Node3D).visible = false

	if nm == "side_lod1" or nm == "side_world":
		current_gun.visible = false
		(lod_extras["lod1" if nm == "side_lod1" else "world"] as Node3D).visible = true
		if is_mills:
			_apply_mills_side(1.0)
		else:
			_apply_rifle_side(1.0)
	elif nm == "side_right":
		if is_mills:
			_apply_mills_side(1.0)
		else:
			_apply_rifle_side(1.0)
	elif nm == "side_left":
		if is_mills:
			_apply_mills_side(-1.0)
		else:
			_apply_rifle_side(-1.0)
	elif nm == "three_quarter":
		if is_mills:
			camera.fov = 26.0
			camera.position = Vector3(0.23, 0.15, 0.21)
			camera.look_at(Vector3(0.0, -0.002, 0.0), Vector3.UP)
		else:
			camera.fov = 30.0
			camera.position = Vector3(0.95, 0.42, 0.52)
			camera.look_at(Vector3(0.0, -0.03, -0.24), Vector3.UP)
	elif nm == "closeup_action":
		camera.fov = 28.0
		camera.position = Vector3(0.52, 0.20, 0.38 if current_id == "gewehr_98" else 0.34)
		camera.look_at(Vector3(0.0, -0.01, -0.10), Vector3.UP)
	elif nm == "hip":
		_hide_node("Sling")
		camera.fov = 74.0
		camera.position = Vector3.ZERO
		camera.look_at(Vector3(0.0, 0.0, -1.0), Vector3.UP)
		var root_node := current_gun.get_child(0) as Node3D
		var grip := _socket_pos("right_hand_grip")
		var local_grip: Vector3 = root_node.to_local(grip)
		root_node.rotation_degrees = Vector3(2.0, 8.5, -8.5)
		root_node.position = Vector3(0.152, -0.132, -0.242) - root_node.transform.basis * local_grip
	elif nm == "ads":
		_hide_node("Sling")
		camera.fov = 48.0
		var rear := _socket_pos("sight_rear")
		var front := _socket_pos("sight_front")
		var dir := (front - rear).normalized()
		camera.position = rear - dir * 0.20
		camera.look_at(front, Vector3.UP)
	elif nm == "reload_bolt_open":
		var bolt := current_gun.find_child("Bolt", true, false) as Node3D
		if bolt != null:
			bolt.rotation_degrees.z = 62.0
			bolt.position.z += 0.085
		camera.fov = 28.0
		camera.position = Vector3(0.42, 0.12, 0.28)
		camera.look_at(Vector3(0.0, -0.02, -0.15), Vector3.UP)
	elif nm == "inspect_close":
		camera.fov = 26.0
		camera.position = Vector3(0.14, 0.105, 0.15)
		camera.look_at(Vector3(0.0, 0.022, 0.008), Vector3.UP)
	elif nm == "inspect_held":
		camera.fov = 28.0
		camera.position = Vector3(0.19, 0.17, 0.17)
		camera.look_at(Vector3(0.0, 0.004, 0.0), Vector3.UP)
	elif nm == "lever_detail":
		camera.fov = 26.0
		camera.position = Vector3(0.085, 0.14, 0.115)
		camera.look_at(Vector3(0.0, 0.045, 0.006), Vector3.UP)
	elif nm == "pin_pulled":
		var pin := current_gun.find_child("SafetyPin", true, false) as Node3D
		if pin != null:
			pin.position.x -= 0.032
			pin.rotation_degrees = Vector3(0.0, 0.0, 15.0)
		camera.fov = 26.0
		camera.position = Vector3(0.18, 0.12, 0.17)
		camera.look_at(Vector3(-0.006, 0.032, 0.0), Vector3.UP)

func _vmin3(a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	return Vector3(min(a.x, min(b.x, c.x)), min(a.y, min(b.y, c.y)), min(a.z, min(b.z, c.z)))

func _vmax3(a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	return Vector3(max(a.x, max(b.x, c.x)), max(a.y, max(b.y, c.y)), max(a.z, max(b.z, c.z)))

func _dist_point_seg(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var denom: float = max(ab.length_squared(), 1e-12)
	var t: float = clamp((p - a).dot(ab) / denom, 0.0, 1.0)
	return p.distance_to(a + ab * t)

func _ray_tri(o: Vector3, d: Vector3, v0: Vector3, v1: Vector3, v2: Vector3) -> float:
	var e1 := v1 - v0
	var e2 := v2 - v0
	var pv := d.cross(e2)
	var det := e1.dot(pv)
	if abs(det) < 1e-10:
		return -1.0
	var inv := 1.0 / det
	var tv := o - v0
	var u := tv.dot(pv) * inv
	if u < 0.0 or u > 1.0:
		return -1.0
	var qv := tv.cross(e1)
	var v := d.dot(qv) * inv
	if v < 0.0 or u + v > 1.0:
		return -1.0
	return e2.dot(qv) * inv

func _collect_triangles(node: Node, tris: Array) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.is_visible_in_tree() and mi.mesh != null:
			var xf := mi.global_transform
			var nm := String(mi.name)
			for s in range(mi.mesh.get_surface_count()):
				var arrays := mi.mesh.surface_get_arrays(s)
				var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var indices = arrays[Mesh.ARRAY_INDEX]
				var idx_count: int = indices.size() if indices != null else 0
				if idx_count > 0:
					var i: int = 0
					while i + 2 < idx_count:
						tris.append([xf * verts[indices[i]], xf * verts[indices[i + 1]], xf * verts[indices[i + 2]], nm])
						i += 3
				else:
					var j: int = 0
					while j + 2 < verts.size():
						tris.append([xf * verts[j], xf * verts[j + 1], xf * verts[j + 2], nm])
						j += 3
	for ch in node.get_children():
		_collect_triangles(ch, tris)

func _sightline_check() -> Dictionary:
	var rear := _socket_pos("sight_rear")
	var front := _socket_pos("sight_front")
	var dir := (front - rear).normalized()
	var eye := camera.global_position
	var target := front + dir * 0.45
	var ray := target - eye
	var ray_len := ray.length()
	var d := ray / ray_len
	var tris: Array = []
	_collect_triangles(current_gun, tris)
	var pad := Vector3(0.012, 0.012, 0.012)
	var bmin := Vector3(min(eye.x, target.x), min(eye.y, target.y), min(eye.z, target.z)) - pad
	var bmax := Vector3(max(eye.x, target.x), max(eye.y, target.y), max(eye.z, target.z)) + pad
	var hits: int = 0
	var hit_nodes: Dictionary = {}
	var min_dist: float = 1e9
	var tested: int = 0
	for tri in tris:
		var a: Vector3 = tri[0]
		var b: Vector3 = tri[1]
		var c: Vector3 = tri[2]
		var lo := _vmin3(a, b, c)
		var hi := _vmax3(a, b, c)
		if hi.x < bmin.x or lo.x > bmax.x or hi.y < bmin.y or lo.y > bmax.y or hi.z < bmin.z or lo.z > bmax.z:
			continue
		tested += 1
		var th := _ray_tri(eye, d, a, b, c)
		if th > 0.0002 and th < ray_len - 0.0002:
			hits += 1
			var nm: String = tri[3]
			hit_nodes[nm] = int(hit_nodes.get(nm, 0)) + 1
		var dd: float = min(_dist_point_seg(a, eye, target), min(_dist_point_seg(b, eye, target), _dist_point_seg(c, eye, target)))
		if dd < min_dist:
			min_dist = dd
	var vp_size: Vector2 = Vector2(camera.get_viewport().get_visible_rect().size)
	var p_rear: Vector2 = camera.unproject_position(rear)
	var p_front: Vector2 = camera.unproject_position(front)
	var center: Vector2 = vp_size * 0.5
	var align_px: float = max(p_rear.distance_to(center), p_front.distance_to(center))
	var right: Vector3 = camera.global_transform.basis.x
	var p_b1: Vector2 = camera.unproject_position(front - right * 0.0015 - dir * 0.002)
	var p_b2: Vector2 = camera.unproject_position(front + right * 0.0015 - dir * 0.002)
	var blade_px: float = abs(p_b2.x - p_b1.x)
	var behind_m: float = -((eye - rear).dot(dir))
	return {
		"clear": hits == 0, "hits": hits, "hit_nodes": str(hit_nodes),
		"clearance_mm": min_dist * 1000.0, "tris_tested": tested,
		"rear_px": str(snapped(p_rear.x, 0.1)) + "," + str(snapped(p_rear.y, 0.1)),
		"front_px": str(snapped(p_front.x, 0.1)) + "," + str(snapped(p_front.y, 0.1)),
		"align_px": align_px, "blade_px": blade_px, "behind_m": behind_m, "ray_len_m": ray_len,
		"eye": str(eye), "rear": str(rear), "front": str(front), "target": str(target),
	}

func _image_stats(img: Image) -> Dictionary:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var bgc: Color = img.get_pixel(2, 2)
	var step: int = max(1, int(w / 320))
	var count: int = 0
	var fg: int = 0
	var sum: float = 0.0
	var sumsq: float = 0.0
	var y: int = 0
	while y < h:
		var x: int = 0
		while x < w:
			var c: Color = img.get_pixel(x, y)
			var lum: float = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			sum += lum
			sumsq += lum * lum
			count += 1
			var d: float = abs(c.r - bgc.r) + abs(c.g - bgc.g) + abs(c.b - bgc.b)
			if d > 0.08:
				fg += 1
			x += step
		y += step
	var mean: float = sum / float(count)
	var variance: float = max(0.0, sumsq / float(count) - mean * mean)
	return {"mean": mean, "std": sqrt(variance), "fg_frac": float(fg) / float(count), "bg": [bgc.r, bgc.g, bgc.b]}

func _process(_delta: float) -> bool:
	if phase == "next":
		if shot_index >= shots.size():
			if current_gun != null:
				stage.remove_child(current_gun)
				current_gun.queue_free()
				current_gun = null
			for lod_name in lod_extras:
				var ex := lod_extras[lod_name] as Node3D
				stage.remove_child(ex)
				ex.queue_free()
			lod_extras.clear()
			_start_weapon(weapons.find(current_id) + 1)
			return false
		var shot: Dictionary = shots[shot_index]
		_apply_shot(shot)
		wait_frames = 6
		phase = "capture"
		return false
	if phase == "capture":
		wait_frames -= 1
		if wait_frames <= 0:
			var img := root.get_texture().get_image()
			var shot: Dictionary = shots[shot_index]
			var fname := out_dir + "/" + current_id + "/" + str(shot["name"]) + ".png"
			img.save_png(fname)
			var st := _image_stats(img)
			print("STAT|" + current_id + "|" + str(shot["name"]) + "|" + str(img.get_width()) + "|" + str(img.get_height()) + "|" + str(st["mean"]) + "|" + str(st["std"]) + "|" + str(st["fg_frac"]) + "|" + str(st["bg"][0]) + "," + str(st["bg"][1]) + "," + str(st["bg"][2]))
			if str(shot["name"]) == "ads" and current_id != "mills_no5":
				var sl := _sightline_check()
				print("SIGHTLINE|" + current_id + "|" + ("1" if sl["clear"] else "0") + "|" + str(sl["hits"]) + "|" + str(sl["hit_nodes"]) + "|" + str(sl["clearance_mm"]) + "|" + str(sl["tris_tested"]) + "|" + str(sl["rear_px"]) + "|" + str(sl["front_px"]) + "|" + str(sl["align_px"]) + "|" + str(sl["blade_px"]) + "|" + str(sl["behind_m"]) + "|" + str(sl["ray_len_m"]) + "|" + str(sl["eye"]) + "|" + str(sl["rear"]) + "|" + str(sl["front"]) + "|" + str(sl["target"]))
			shot_index += 1
			phase = "next"
	return false
'''


SHEETS_GD = r'''extends SceneTree

class SheetCanvas extends Control:
	var sheet_data: Dictionary = {}
	var textures: Dictionary = {}
	var font: Font

	func _draw() -> void:
		var full := Rect2(0, 0, 2560, 1440)
		draw_rect(full, Color("#121417"))
		draw_rect(Rect2(0, 0, 2560, 6), Color("#8c7a4e"))
		draw_string(font, Vector2(160, 58), str(sheet_data.get("title", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color("#f1f3f5"))
		draw_string(font, Vector2(160, 86), str(sheet_data.get("subtitle", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color("#a9b0b8"))
		var cols: int = int(sheet_data.get("cols", 3))
		var rows: int = int(sheet_data.get("rows", 3))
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
			var kind: String = str(cell.get("kind", "image"))
			if kind == "info":
				draw_rect(Rect2(cx, cy, cell_w, img_h + label_h), Color("#1c2127"))
				draw_rect(Rect2(cx, cy, 6, img_h + label_h), Color("#8c7a4e"))
				draw_string(font, Vector2(cx + 34, cy + 64), str(cell.get("title", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color("#f1f3f5"))
				var lines: Array = cell.get("lines", [])
				for j in range(lines.size()):
					draw_string(font, Vector2(cx + 34, cy + 108 + j * 34), str(lines[j]), HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Color("#cfd5db"))
			else:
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
		quit()
		return
	var parsed = JSON.parse_string(f.get_as_text())
	jobs = parsed["sheets"]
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
	for cell in cells:
		if cell.get("kind", "image") != "image":
			continue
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
		var img := sub.get_texture().get_image()
		img.save_png(out_path)
		print("SHEET|" + out_path + "|" + str(img.get_width()) + "|" + str(img.get_height()))
		job_index += 1
		if job_index >= jobs.size():
			print("SHEETS_DONE")
			quit()
			return true
		_prepare_job(job_index)
	return false
'''


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def png_size(path: Path) -> tuple[int, int]:
    data = path.read_bytes()[:24]
    if data[:8] != b"\x89PNG\r\n\x1a\n" or data[12:16] != b"IHDR":
        raise ValueError(f"{path} is not a PNG")
    return struct.unpack(">II", data[16:24])


def write_project_files(project_dir: Path, res: str) -> None:
    w, h = res.split("x")
    (project_dir / "project.godot").write_text(PROJECT_GODOT.replace("{W}", w).replace("{H}", h), encoding="utf-8")
    (project_dir / "probe.gd").write_text(GD_SCRIPT, encoding="utf-8")
    (project_dir / "sheets.gd").write_text(SHEETS_GD, encoding="utf-8")


def build_probe_project(project_dir: Path, assets_dir: Path, only: list[str], res: str) -> None:
    if project_dir.exists():
        shutil.rmtree(project_dir)
    project_dir.mkdir(parents=True)
    write_project_files(project_dir, res)
    for wid in only:
        src = assets_dir / wid
        if not src.is_dir():
            raise FileNotFoundError(f"missing asset dir {src}")
        dst = project_dir / "assets" / wid
        dst.mkdir(parents=True)
        for glb in src.glob("*.glb"):
            shutil.copy2(glb, dst / glb.name)
        tex_src = src / "textures"
        if tex_src.is_dir():
            (dst / "textures").mkdir()
            for png in tex_src.glob("*.png"):
                shutil.copy2(png, dst / "textures" / png.name)


def _run_godot(godot: str, project_dir: Path, script: str, extra_args: list[str], res: str, timeout: int, echo: bool = False) -> list[str]:
    cmd = [
        godot,
        "--path", str(project_dir),
        "--rendering-method", "forward_plus",
        "--resolution", res,
        "--windowed",
        "--position", "20,20",
        "-s", script,
        "--",
    ] + extra_args
    print("RUN", " ".join(cmd), flush=True)
    proc = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    lines = [ln for ln in (proc.stdout + "\n" + proc.stderr).splitlines() if ln.strip()]
    if echo:
        for ln in lines[-100:]:
            print("  " + ln)
    if proc.returncode != 0:
        for ln in lines[-40:]:
            print("  " + ln)
        raise RuntimeError(f"Godot failed with exit code {proc.returncode}")
    return lines


def render_probe(godot: str, project_dir: Path, only: list[str], out_dir: Path, res: str, timeout: int) -> dict:
    write_project_files(project_dir, res)
    if out_dir.exists():
        shutil.rmtree(out_dir)
    out_dir.mkdir(parents=True)
    for wid in only:
        (out_dir / wid).mkdir(parents=True)
    lines = _run_godot(
        godot, project_dir, "res://probe.gd",
        [f"--out={out_dir.as_posix()}", f"--weapons={','.join(only)}"], res, timeout,
    )
    stats: dict[str, dict[str, dict]] = {}
    for line in lines:
        if line.startswith("STAT|"):
            parts = line.split("|")
            _, wid, shot, w, h, mean, std, fg, bg = parts[:9]
            stats.setdefault(wid, {})[shot] = {
                "width": int(w), "height": int(h), "mean": float(mean), "std": float(std),
                "fg_frac": float(fg), "bg": [float(v) for v in bg.split(",")],
            }
    sightlines: dict[str, dict] = {}
    for line in lines:
        if line.startswith("SIGHTLINE|"):
            parts = line.split("|")
            if len(parts) >= 17:
                sightlines[parts[1]] = {
                    "clear": parts[2] == "1", "hits": int(parts[3]), "hit_nodes": parts[4],
                    "clearance_mm": round(float(parts[5]), 3), "tris_tested": int(parts[6]),
                    "rear_px": parts[7], "front_px": parts[8],
                    "align_px": round(float(parts[9]), 3), "blade_px": round(float(parts[10]), 2),
                    "behind_m": round(float(parts[11]), 4), "ray_len_m": round(float(parts[12]), 4),
                    "eye": parts[13], "rear": parts[14], "front": parts[15], "target": parts[16],
                }
    width, height = (int(v) for v in res.split("x"))
    errors: list[str] = []
    report = {
        "resolution": res, "width": width, "height": height,
        "shot_order": {wid: list(SHOT_ORDER[wid]) for wid in only},
        "weapons": {}, "sightline": {}, "errors": [], "ok": False,
    }
    for wid in only:
        if wid == "mills_no5":
            continue
        sl = sightlines.get(wid)
        if sl is None:
            errors.append(f"{wid}: missing ADS sight-line check output")
            continue
        report["sightline"][wid] = sl
        if not sl["clear"] or sl["hits"] != 0:
            errors.append(f"{wid}: ADS sight line blocked (hits={sl['hits']} by {sl['hit_nodes']})")
        if sl["align_px"] > 2.0:
            errors.append(f"{wid}: ADS socket projection misaligned ({sl['align_px']} px from screen centre)")
        if sl["behind_m"] < 0.10:
            errors.append(f"{wid}: ADS eye not behind rear sight (behind={sl['behind_m']} m)")
        if sl["clearance_mm"] < 0.25:
            errors.append(f"{wid}: ADS sight-line clearance too tight ({sl['clearance_mm']} mm)")
    for wid in only:
        expected = list(SHOT_ORDER[wid])
        actual_files = sorted(p.stem for p in (out_dir / wid).glob("*.png"))
        if sorted(expected) != actual_files:
            errors.append(f"{wid}: rendered files {actual_files} != expected {sorted(expected)}")
        shots_report = {}
        for shot in expected:
            path = out_dir / wid / f"{shot}.png"
            if not path.is_file():
                errors.append(f"{wid}/{shot}: missing file")
                continue
            st = stats.get(wid, {}).get(shot)
            if st is None:
                errors.append(f"{wid}/{shot}: missing STAT line")
                continue
            size = path.stat().st_size
            try:
                pw, ph = png_size(path)
            except ValueError as exc:
                errors.append(f"{wid}/{shot}: {exc}")
                continue
            entry = {
                "file": path.name,
                "bytes": size,
                "sha256": sha256_file(path),
                "png_width": pw,
                "png_height": ph,
                **st,
            }
            if pw != width or ph != height or st["width"] != width or st["height"] != height:
                errors.append(f"{wid}/{shot}: resolution mismatch png={pw}x{ph} probe={st['width']}x{st['height']} expected={width}x{height}")
            if size < MIN_BYTES:
                errors.append(f"{wid}/{shot}: suspiciously small PNG ({size} bytes)")
            if st["std"] < MIN_STD:
                errors.append(f"{wid}/{shot}: near-uniform image (std={st['std']:.4f} < {MIN_STD})")
            if st["fg_frac"] < MIN_FG_FRAC:
                errors.append(f"{wid}/{shot}: almost no foreground content (fg_frac={st['fg_frac']:.4f} < {MIN_FG_FRAC})")
            shots_report[shot] = entry
        report["weapons"][wid] = {"expected_shots": expected, "shot_count": len(shots_report), "shots": shots_report}
    report["totals"] = {"expected": sum(len(SHOT_ORDER[w]) for w in only), "rendered": sum(len(v["shots"]) for v in report["weapons"].values())}
    report["errors"] = errors
    report["ok"] = not errors
    (out_dir / "probe_report.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    for wid in only:
        parts = []
        for shot in SHOT_ORDER[wid]:
            st = report["weapons"][wid]["shots"].get(shot)
            if st:
                parts.append(f"{shot}:{st['std']:.3f}/{st['fg_frac']:.2f}")
        print(f"{wid}: {len(report['weapons'][wid]['shots'])}/{len(SHOT_ORDER[wid])} shots  " + " ".join(parts))
    for wid, sl in report["sightline"].items():
        print(f"SIGHTLINE {wid}: clear={sl['clear']} hits={sl['hits']} clearance={sl['clearance_mm']}mm align={sl['align_px']}px blade={sl['blade_px']}px behind={sl['behind_m']}m tris_tested={sl['tris_tested']}")
    print(f"PROBE {res}: expected={report['totals']['expected']} rendered={report['totals']['rendered']} ok={report['ok']}")
    if errors:
        for err in errors:
            print("  FAIL " + err)
        raise RuntimeError(f"probe validation failed for {res}")
    return report


def _weapon_manifest(assets_dir: Path, wid: str) -> dict:
    return json.loads((assets_dir / wid / "manifest.json").read_text(encoding="utf-8"))


def _wrap_items(prefix: str, items: list[str], width: int = 50) -> list[str]:
    lines: list[str] = []
    current = prefix
    for item in items:
        joiner = "" if current.endswith(" ") or current == prefix else ", "
        if len(current) + len(joiner) + len(item) > width and current.strip() and current != prefix:
            lines.append(current.rstrip())
            current = "    " + item
        else:
            current = current + joiner + item
    if current.strip():
        lines.append(current.rstrip())
    return lines


def _weapon_sheet_job(assets_dir: Path, renders_dir: Path, wid: str, sheets_dir: Path) -> dict:
    m = _weapon_manifest(assets_dir, wid)
    l0, l1, lw = m["lods"]["lod0"], m["lods"]["lod1"], m["lods"]["world"]
    names = SHOT_ORDER[wid]
    cells = []
    for shot in names:
        label = f"{shot} — {SHOT_LABELS[shot]}"
        if shot == "side_lod1":
            label = f"{shot} — LOD1 profile ({l1['tris']:,} tris, {l1['textures_px']} px maps)"
        elif shot == "side_world":
            label = f"{shot} — world profile ({lw['tris']:,} tris, {lw['textures_px']} px maps)"
        cells.append({"kind": "image", "path": (renders_dir / wid / f"{shot}.png").resolve().as_posix(), "label": label})
    title = f"{m['display_name']} — Gate 1 weapon look-dev"
    subtitle = (
        f"Godot 4.8 Forward+ · overcast studio · LOD0 {l0['tris']:,} tris · 1 material slot · "
        f"{l0['textures_px']} px PBR (albedo / normal / ORM) · 1920x1080 probes · {m['faction'].replace('_', ' ').title()}"
    )
    return {"output": (sheets_dir / f"sheet_{wid}.png").resolve().as_posix(), "title": title, "subtitle": subtitle, "cols": 3, "rows": 3, "cells": cells}


def _overview_job(renders_dir: Path, sheets_dir: Path) -> dict:
    names = {"smle_no1_mk3": "SMLE No.1 MkIII", "gewehr_98": "Gewehr 98", "mills_no5": "Mills No.5"}
    rows = [("side_right", "side_right"), ("three_quarter", "three_quarter"), ("reload_bolt_open", "reload_bolt_open")]
    cells = []
    for shot_r, _ in rows:
        for wid in WEAPONS:
            shot = shot_r if not (wid == "mills_no5" and shot_r == "reload_bolt_open") else "pin_pulled"
            cells.append({
                "kind": "image",
                "path": (renders_dir / wid / f"{shot}.png").resolve().as_posix(),
                "label": f"{names[wid]} — {shot}",
            })
    return {
        "output": (sheets_dir / "overview_all_weapons.png").resolve().as_posix(),
        "title": "WW1 Gate 1 weapon look-dev — overview",
        "subtitle": "SMLE No.1 MkIII · Gewehr 98 · Mills No.5 — side profile / three-quarter / action pose, 1920x1080 Forward+ studio probes",
        "cols": 3, "rows": 3, "cells": cells,
    }


def _lod_job(assets_dir: Path, renders_dir: Path, sheets_dir: Path) -> dict:
    names = {"smle_no1_mk3": "SMLE No.1 MkIII", "gewehr_98": "Gewehr 98", "mills_no5": "Mills No.5"}
    cells = []
    for wid in WEAPONS:
        cells.append({"kind": "image", "path": (renders_dir / wid / "side_lod1.png").resolve().as_posix(), "label": f"{names[wid]} — side_lod1"})
    for wid in WEAPONS:
        cells.append({"kind": "image", "path": (renders_dir / wid / "side_world.png").resolve().as_posix(), "label": f"{names[wid]} — side_world"})
    for wid in WEAPONS:
        m = _weapon_manifest(assets_dir, wid)
        l0, l1, lw = m["lods"]["lod0"], m["lods"]["lod1"], m["lods"]["world"]
        pkg = sum(p.stat().st_size for p in (assets_dir / wid).rglob("*") if p.is_file()) / 1e6
        lines = [
            f"LOD0: {l0['tris']:,} tris · 1 material slot · {l0['textures_px']} px maps",
            f"LOD1: {l1['tris']:,} tris · 1 material slot · {l1['textures_px']} px maps",
            f"World: {lw['tris']:,} tris · 1 material slot · {lw['textures_px']} px maps",
            f"Package: {pkg:.2f} MB (GLBs + PNGs + manifest + provenance)",
        ]
        lines += _wrap_items("Nodes: ", list(m["part_nodes"].keys()))
        lines += _wrap_items("Sockets: ", list(m["sockets"].keys()))
        cells.append({
            "kind": "info",
            "title": f"{m['display_name']} — budget check",
            "lines": lines,
        })
    return {
        "output": (sheets_dir / "lod_compare.png").resolve().as_posix(),
        "title": "LOD chain comparison and budget check",
        "subtitle": "Rows 1-2: LOD1 and world GLBs rendered from their own downsampled texture sets · Row 3: measured asset budgets",
        "cols": 3, "rows": 3, "cells": cells,
    }


def make_sheets(godot: str, project_dir: Path, assets_dir: Path, renders_dir: Path, sheets_dir: Path, timeout: int) -> dict:
    sheets_dir.mkdir(parents=True, exist_ok=True)
    jobs = [_weapon_sheet_job(assets_dir, renders_dir, wid, sheets_dir) for wid in WEAPONS]
    jobs.append(_overview_job(renders_dir, sheets_dir))
    jobs.append(_lod_job(assets_dir, renders_dir, sheets_dir))
    (project_dir / "sheets_job.json").write_text(json.dumps({"sheets": jobs}, indent=2) + "\n", encoding="utf-8")
    (project_dir / "sheets.gd").write_text(SHEETS_GD, encoding="utf-8")
    lines = _run_godot(godot, project_dir, "res://sheets.gd", [], "1280x720", timeout)
    report = {"sheets": [], "errors": [], "ok": False}
    for job in jobs:
        path = Path(job["output"])
        if not path.is_file():
            report["errors"].append(f"missing sheet {path}")
            continue
        w, h = png_size(path)
        entry = {
            "file": path.name, "path": str(path), "width": w, "height": h, "bytes": path.stat().st_size,
            "sha256": sha256_file(path), "title": job["title"], "cells": len(job["cells"]),
        }
        if (w, h) != (2560, 1440):
            report["errors"].append(f"{path.name}: size {w}x{h} != 2560x1440")
        if path.stat().st_size < 100000:
            report["errors"].append(f"{path.name}: suspiciously small ({path.stat().st_size} bytes)")
        report["sheets"].append(entry)
    report["ok"] = not report["errors"]
    (sheets_dir / "sheets_report.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    for entry in report["sheets"]:
        print(f"SHEET {entry['file']} {entry['width']}x{entry['height']} {entry['bytes']/1e6:.2f} MB cells={entry['cells']}")
    if report["errors"]:
        for err in report["errors"]:
            print("  FAIL " + err)
        raise RuntimeError("contact sheet validation failed")
    return report


def verify_all(cache_root: Path) -> int:
    errors: list[str] = []
    reports: dict[str, dict] = {}
    for res in RESOLUTIONS:
        rdir = cache_root / "renders" / res
        rep_path = rdir / "probe_report.json"
        if not rep_path.is_file():
            errors.append(f"missing {rep_path}")
            continue
        rep = json.loads(rep_path.read_text(encoding="utf-8"))
        reports[res] = rep
        if not rep.get("ok"):
            errors.append(f"{res}: probe_report ok=false: {rep.get('errors')}")
        w, h = (int(v) for v in res.split("x"))
        total = 0
        for wid in WEAPONS:
            wrep = rep["weapons"].get(wid)
            if not wrep:
                errors.append(f"{res}: missing weapon {wid} in report")
                continue
            expected = list(SHOT_ORDER[wid])
            if wrep.get("expected_shots") != expected:
                errors.append(f"{res}/{wid}: expected shot list mismatch {wrep.get('expected_shots')}")
            if sorted(wrep["shots"].keys()) != sorted(expected):
                errors.append(f"{res}/{wid}: report shots {sorted(wrep['shots'].keys())} != {sorted(expected)}")
            actual_files = sorted(p.stem for p in (rdir / wid).glob("*.png"))
            if actual_files != sorted(expected):
                errors.append(f"{res}/{wid}: files on disk {actual_files} != {sorted(expected)}")
            for shot, st in wrep["shots"].items():
                path = rdir / wid / f"{shot}.png"
                if not path.is_file():
                    errors.append(f"{res}/{wid}/{shot}: missing png")
                    continue
                total += 1
                pw, ph = png_size(path)
                if (pw, ph) != (w, h):
                    errors.append(f"{res}/{wid}/{shot}: png {pw}x{ph} != {w}x{h}")
                if path.stat().st_size != st["bytes"] or path.stat().st_size < MIN_BYTES:
                    errors.append(f"{res}/{wid}/{shot}: bytes {path.stat().st_size} mismatch/invalid (report {st['bytes']})")
                if sha256_file(path) != st["sha256"]:
                    errors.append(f"{res}/{wid}/{shot}: sha256 mismatch")
                if st["std"] < MIN_STD or st["fg_frac"] < MIN_FG_FRAC:
                    errors.append(f"{res}/{wid}/{shot}: low content std={st['std']:.4f} fg={st['fg_frac']:.4f}")
        for wid in RIFLES:
            sl = rep.get("sightline", {}).get(wid)
            if not sl:
                errors.append(f"{res}/{wid}: missing ADS sight-line check in report")
                continue
            if not sl.get("clear") or sl.get("hits", 1) != 0:
                errors.append(f"{res}/{wid}: ADS sight-line check blocked ({sl})")
            if sl.get("align_px", 99) > 2.0 or sl.get("behind_m", 0) < 0.10 or sl.get("clearance_mm", 0) < 0.25:
                errors.append(f"{res}/{wid}: ADS sight-line check thresholds failed ({sl})")
            print(f"VERIFY {res}/{wid} ADS sightline: clear={sl['clear']} hits={sl['hits']} clearance={sl['clearance_mm']}mm align={sl['align_px']}px blade={sl['blade_px']}px behind={sl['behind_m']}m")
        print(f"VERIFY {res}: {total} pngs across {len(WEAPONS)} weapons")
    if len(reports) == len(RESOLUTIONS):
        sets = {res: {wid: tuple(r["weapons"][wid]["shots"].keys()) for wid in WEAPONS} for res, r in reports.items()}
        if sets[RESOLUTIONS[0]] != sets[RESOLUTIONS[1]]:
            errors.append(f"resolution parity mismatch: {sets}")
        else:
            print("VERIFY parity: 1600x900 and 1920x1080 shot sets identical (9 shots x 3 weapons each = 27 per resolution, 54 PNGs)")
    sheets_dir = cache_root / "sheets"
    sheets_rep = sheets_dir / "sheets_report.json"
    if not sheets_rep.is_file():
        errors.append(f"missing {sheets_rep}")
    else:
        srep = json.loads(sheets_rep.read_text(encoding="utf-8"))
        if not srep.get("ok"):
            errors.append(f"sheets report not ok: {srep.get('errors')}")
        for entry in srep["sheets"]:
            path = Path(entry["path"])
            if not path.is_file():
                errors.append(f"missing sheet {path}")
                continue
            w, h = png_size(path)
            if (w, h) != (2560, 1440):
                errors.append(f"{path.name}: {w}x{h} != 2560x1440")
            if sha256_file(path) != entry["sha256"]:
                errors.append(f"{path.name}: sha256 mismatch")
        print(f"VERIFY sheets: {len(srep['sheets'])} contact sheets at 2560x1440")
    if errors:
        print(f"VERIFY FAILED ({len(errors)} errors)")
        for err in errors:
            print("  - " + err)
        return 1
    print("VERIFY PASS")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN", DEFAULT_GODOT))
    parser.add_argument("--assets", type=Path, default=DEFAULT_ASSETS)
    parser.add_argument("--cache-root", type=Path, default=Path(tempfile.gettempdir()) / "opencode" / "lookdev-shots" / "weapons")
    parser.add_argument("--res", default="1920x1080")
    parser.add_argument("--only", nargs="*", default=list(WEAPONS))
    parser.add_argument("--sheets", action="store_true", help="generate contact sheets from 1920x1080 renders")
    parser.add_argument("--verify", action="store_true", help="verify both resolutions, reports, PNG parity and contact sheets")
    parser.add_argument("--timeout", type=int, default=420)
    args = parser.parse_args()
    project_dir = args.cache_root / "probe"
    if args.verify and args.res == "1920x1080" and not args.only and not args.sheets:
        return verify_all(args.cache_root)
    if args.verify:
        return verify_all(args.cache_root)
    out_dir = args.cache_root / "renders" / args.res
    if args.sheets:
        report = make_sheets(args.godot, project_dir, args.assets, args.cache_root / "renders" / "1920x1080", args.cache_root / "sheets", args.timeout)
        print("SHEETS", args.cache_root / "sheets")
        return 0
    build_probe_project(project_dir, args.assets, args.only, args.res)
    render_probe(args.godot, project_dir, args.only, out_dir, args.res, args.timeout)
    print("RENDERS", out_dir)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
