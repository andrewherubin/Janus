"""Render Godot 4.8 Forward+ look-dev probes for the WW1 weapon GLBs.

A throw-away Godot project is created outside the repository (default
%TEMP%/opencode/lookdev-shots/weapons/probe) with the weapon asset folders
copied in; screenshots are written outside the repository. No Godot project or
import cache is ever created inside the repo.

Usage:
    python tools/ww1_art/render_probe.py --only smle_no1_mk3 --res 1920x1080
    python tools/ww1_art/render_probe.py --res 1600x900 --sizes 1600x900
"""

from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_GODOT = r"C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe"
DEFAULT_ASSETS = REPO_ROOT / "game" / "assets" / "ww1" / "weapons"
WEAPONS = ("smle_no1_mk3", "gewehr_98", "mills_no5")

PROJECT_GODOT = """config_version=5

[application]
config/name="ww1-weapon-probe"
run/max_fps=0

[display]
window/size/viewport_width=1920
window/size/viewport_height=1080
window/stretch/mode="disabled"

[rendering]
renderer/rendering_method="forward_plus"
anti_aliasing/quality/msaa_3d=2
anti_aliasing/quality/screen_space_aa=1
textures/default_filters/anisotropic_filtering_level=4
lights_and_shadows/directional_shadow/size=4096
lights_and_shadows/directional_shadow/soft_shadow_filter_quality=3
environment/defaults/default_clear_color=Color(0.11, 0.12, 0.13, 1)
"""

GD_SCRIPT = r'''extends SceneTree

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
	env.background_color = Color(0.20, 0.21, 0.23)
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
	var list: Array = []
	list.append({"name": "side_right", "kind": "side", "side": 1.0})
	list.append({"name": "side_left", "kind": "side", "side": -1.0})
	list.append({"name": "three_quarter", "kind": "tq"})
	list.append({"name": "closeup_action", "kind": "close"})
	list.append({"name": "hip", "kind": "hip"})
	list.append({"name": "ads", "kind": "ads"})
	list.append({"name": "reload_bolt_open", "kind": "reload"})
	list.append({"name": "side_lod1", "kind": "lod_side", "lod": "lod1"})
	list.append({"name": "side_world", "kind": "lod_side", "lod": "world"})
	return list

func _record_xforms(node: Node) -> void:
	if node is Node3D:
		initial_xforms[node] = (node as Node3D).transform
	for child in node.get_children():
		_record_xforms(child)

func _socket_pos(name: String) -> Vector3:
	if current_gun == null:
		return Vector3.ZERO
	var n := current_gun.find_child(name, true, false)
	if n == null:
		return Vector3.ZERO
	return (n as Node3D).global_position

func _apply_shot(shot: Dictionary) -> void:
	if current_gun != null:
		current_gun.transform = Transform3D.IDENTITY
		current_gun.visible = true
		for node in initial_xforms:
			(node as Node3D).transform = initial_xforms[node]
	for lod_name in lod_extras:
		(lod_extras[lod_name] as Node3D).visible = false
	var kind: String = shot["kind"]
	if kind == "lod_side":
		current_gun.visible = false
		(lod_extras[shot["lod"]] as Node3D).visible = true
		var is_short2: bool = current_id == "mills_no5"
		camera.fov = 22.0 if not is_short2 else 24.0
		camera.position = Vector3(1.95, 0.0, -0.28) if not is_short2 else Vector3(0.47, 0.0, 0.0)
		camera.look_at(Vector3(0.0, -0.038, -0.28) if not is_short2 else Vector3(0.0, -0.005, 0.0), Vector3.UP)
	elif kind == "side":
		var s: float = shot["side"]
		var is_short := current_id == "mills_no5"
		camera.fov = 22.0 if not is_short else 24.0
		camera.position = Vector3(1.95 * s, 0.0, -0.28 if not is_short else 0.0)
		var target := Vector3(0.0, -0.038 if not is_short else -0.005, -0.28 if not is_short else 0.0)
		if is_short:
			camera.position = Vector3(0.47 * s, 0.0, 0.0)
		camera.look_at(target, Vector3.UP)
	elif kind == "tq":
		if current_id == "mills_no5":
			camera.fov = 27.0
			camera.position = Vector3(0.25, 0.16, 0.23)
			camera.look_at(Vector3(0.0, -0.002, 0.0), Vector3.UP)
		else:
			camera.fov = 30.0
			camera.position = Vector3(0.95, 0.42, 0.52)
			camera.look_at(Vector3(0.0, -0.03, -0.24), Vector3.UP)
	elif kind == "close":
		if current_id == "mills_no5":
			camera.fov = 26.0
			camera.position = Vector3(0.155, 0.115, 0.165)
			camera.look_at(Vector3(0.0, 0.018, 0.006), Vector3.UP)
		else:
			camera.fov = 28.0
			camera.position = Vector3(0.52, 0.20, 0.38 if current_id == "gewehr_98" else 0.34)
			camera.look_at(Vector3(0.0, -0.01, -0.10), Vector3.UP)
	elif kind == "hip":
		camera.fov = 74.0
		camera.position = Vector3.ZERO
		camera.look_at(Vector3(0.0, 0.0, -1.0), Vector3.UP)
		var grip := _socket_pos("right_hand_grip")
		var root_node := current_gun.get_child(0) as Node3D
		if current_id == "mills_no5":
			root_node.position = Vector3(0.11, -0.10, -0.34)
			root_node.rotation_degrees = Vector3(8.0, -25.0, 6.0)
		else:
			var local_grip: Vector3 = root_node.to_local(grip)
			root_node.position = Vector3(0.145, -0.108, -0.300) - local_grip
			root_node.rotation_degrees = Vector3(-2.0, 4.0, -6.0)
	elif kind == "ads":
		if current_id == "mills_no5":
			camera.fov = 55.0
			camera.position = Vector3(0.0, 0.09, 0.62)
			camera.look_at(Vector3(0.0, 0.0, 0.0), Vector3.UP)
		else:
			camera.fov = 50.0
			var rear := _socket_pos("sight_rear")
			var front := _socket_pos("sight_front")
			var dir := (front - rear).normalized()
			camera.position = rear - dir * 0.20
			camera.look_at(front, Vector3.UP)
	elif kind == "reload":
		if current_id == "mills_no5":
			var pin := current_gun.find_child("SafetyPin", true, false) as Node3D
			if pin != null:
				pin.position.x -= 0.03
				pin.rotation_degrees = Vector3(0.0, 0.0, 18.0)
			camera.fov = 26.0
			camera.position = Vector3(0.21, 0.13, 0.22)
			camera.look_at(Vector3(0.0, 0.01, 0.0), Vector3.UP)
		else:
			var bolt := current_gun.find_child("Bolt", true, false) as Node3D
			if bolt != null:
				bolt.rotation_degrees.z = 62.0
				bolt.position.z += 0.085
			camera.fov = 28.0
			camera.position = Vector3(0.42, 0.12, 0.28)
			camera.look_at(Vector3(0.0, -0.02, -0.15), Vector3.UP)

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
			print("SHOT " + fname + " " + str(img.get_width()) + "x" + str(img.get_height()))
			shot_index += 1
			phase = "next"
	return false
'''


def build_probe_project(project_dir: Path, assets_dir: Path, only: list[str]) -> None:
    if project_dir.exists():
        shutil.rmtree(project_dir)
    project_dir.mkdir(parents=True)
    (project_dir / "project.godot").write_text(PROJECT_GODOT.replace("1920", "{W}").replace("1080", "{H}"), encoding="utf-8")
    (project_dir / "probe.gd").write_text(GD_SCRIPT, encoding="utf-8")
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


def run(project_dir: Path, godot: str, only: list[str], out_dir: Path, res: str, timeout: int = 300) -> None:
    w, h = res.split("x")
    project_text = (project_dir / "project.godot").read_text(encoding="utf-8").replace("{W}", w).replace("{H}", h)
    (project_dir / "project.godot").write_text(project_text, encoding="utf-8")
    for wid in only:
        (out_dir / wid).mkdir(parents=True, exist_ok=True)
    cmd = [
        godot,
        "--path", str(project_dir),
        "--rendering-method", "forward_plus",
        "--resolution", res,
        "--windowed",
        "--position", "20,20",
        "-s", "res://probe.gd",
        "--",
        f"--out={out_dir.as_posix()}",
        f"--weapons={','.join(only)}",
    ]
    print("RUN", " ".join(cmd), flush=True)
    proc = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    lines = [ln for ln in (proc.stdout + "\n" + proc.stderr).splitlines() if ln.strip()]
    for ln in lines[-80:]:
        print("  " + ln)
    if proc.returncode != 0:
        raise RuntimeError(f"Godot probe failed with exit code {proc.returncode}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN", DEFAULT_GODOT))
    parser.add_argument("--assets", type=Path, default=DEFAULT_ASSETS)
    parser.add_argument("--cache-root", type=Path, default=Path(tempfile.gettempdir()) / "opencode" / "lookdev-shots" / "weapons")
    parser.add_argument("--res", default="1920x1080")
    parser.add_argument("--only", nargs="*", default=list(WEAPONS))
    args = parser.parse_args()
    project_dir = args.cache_root / "probe"
    out_dir = args.cache_root / "renders" / args.res
    build_probe_project(project_dir, args.assets, args.only)
    run(project_dir, args.godot, args.only, out_dir, args.res)
    print("RENDERS", out_dir)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
