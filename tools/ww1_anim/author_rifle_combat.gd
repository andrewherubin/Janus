extends SceneTree

## Author the project-owned WW1 third-person rifle combat clip poses.
##
## Runs the validated SoldierPoser + grip_poses.json weapon_fit solves on the
## committed British/German LOD0 rigs, overlays right-hand bolt/magazine/clip
## manipulation onto the actual SMLE / Gewehr 98 sockets and part pivots, samples
## at 30 fps and writes an intermediate JSON consumed by
## build_rifle_combat_library.gd and build_rifle_combat_manifest.py.
##
## Usage:
##   godot --headless --path . --script res://tools/ww1_anim/author_rifle_combat.gd -- \
##       --out C:/Users/Andrew/AppData/Local/Temp/opencode/anim_authoring/rifle_combat_authored.json

const PoserScript = preload("res://lookdev/integrated_bay/soldier_poser.gd")
const TimelineScript = preload("res://game/src/rules/ww1_action_timeline.gd")

const CHAR_DIR := "res://game/assets/eras/ww1/characters/"
const WEAPON_DIR := "res://game/assets/eras/ww1/weapons/"
const GRIP_PATH := "res://game/assets/eras/ww1/characters/grip_poses.json"
const BASE_LIB_PATH := "res://game/assets/eras/ww1/animations/ww1_animation_library.res"
const TRACK_PREFIX := "Armature/Skeleton3D:"

const RIGHT_FINGER_BONES: Array[String] = [
	"thumb_01_r", "thumb_02_r", "thumb_03_r",
	"index_01_r", "index_02_r", "index_03_r",
	"middle_01_r", "middle_02_r", "middle_03_r",
	"ring_01_r", "ring_02_r", "ring_03_r",
	"pinky_01_r", "pinky_02_r", "pinky_03_r",
]

const BOLT_LIFT_DEG := 62.0
const BOLT_TRAVEL_M := 0.085
const TRIGGER_PULL_DEG := 16.0
const MAG_GRAB_LOCAL := Vector3(0.020, -0.030, 0.004)
const G98_CLIP_LOCAL := Vector3(0.0, 0.040, -0.082)
const CLIP_GRAB_TOP_M := 0.018
const HANDLE_PALM_FWD_M := 0.046
const HANDLE_PALM_IN_M := 0.012
const MAG_PALM_FWD_M := 0.042
const MAG_PALM_IN_M := 0.014
const CLIP_PALM_FWD_M := 0.040
const CLIP_PALM_IN_M := 0.012

const SMLE_CFG := {
	"weapon_id": "smle_no1_mk3",
	"faction": "british",
	"eye_rest": Vector3(-0.030, 1.558, 0.121),
	"sight_y": 0.044,
	"z_eye": 0.16,
	"aim": Vector3(0.0, 0.018, 1.0),
	"drop": 0.075, "lean": 7.0, "twist": -30.0, "pelvis_yaw": -10.0,
	"head_nod": 5.0, "head_roll": 13.0, "protract_l": -16.0,
	"left_ankle": Vector3(0.17, 0.07, 0.15), "right_ankle": Vector3(-0.17, 0.07, -0.13),
	"left_yaw": 8.0, "right_yaw": -32.0,
	"pole_r": Vector3(-0.62, -0.78, -0.55), "pole_l": Vector3(0.45, -0.95, -0.20),
}

const G98_CFG := {
	"weapon_id": "gewehr_98",
	"faction": "german",
	"eye_rest": Vector3(-0.029, 1.537, 0.112),
	"sight_y": 0.041,
	"z_eye": 0.16,
	"aim": Vector3(0.0, 0.010, 1.0),
	"drop": 0.09, "lean": 8.0, "twist": -30.0, "pelvis_yaw": -10.0,
	"head_nod": 5.0, "head_roll": 12.0, "protract_l": -16.0,
	"left_ankle": Vector3(0.17, 0.07, 0.15), "right_ankle": Vector3(-0.17, 0.07, -0.12),
	"left_yaw": 8.0, "right_yaw": -30.0,
	"pole_r": Vector3(-0.62, -0.78, -0.55), "pole_l": Vector3(0.45, -0.95, -0.20),
}

const CROUCH_OVERRIDE := {
	"drop": 0.33, "lean": 12.0, "twist": -28.0, "pelvis_yaw": -12.0,
	"head_nod": 3.0, "head_roll": 11.0, "protract_l": -16.0,
	"left_ankle": Vector3(0.19, 0.07, 0.22), "right_ankle": Vector3(-0.20, 0.07, -0.18),
	"left_yaw": 10.0, "right_yaw": -36.0,
}

const LOCO_OVERRIDE := {
	"lean": 4.0, "twist": -28.0, "head_nod": 3.0, "head_roll": 11.0, "protract_l": -16.0,
}


class RigCtx:
	var faction: String = "british"
	var weapon_id: String = "smle_no1_mk3"
	var skel: Skeleton3D
	var poser: RefCounted
	var bone_names: Array[String] = []
	var n_bones: int = 0
	var parent: PackedInt32Array = PackedInt32Array()
	var grip_doc: Dictionary = {}
	var cfg: Dictionary = {}
	var wp: Dictionary = {}
	var right_finger_table: Dictionary = {}
	var right_blend_cache: Dictionary = {}
	var hand_local: Dictionary = {}
	var base_clips: Dictionary = {}
	var scene_keep: Node3D

var _grip_doc: Dictionary = {}
var _base_lib: AnimationLibrary
var _clips: Dictionary = {}
var _clip_order: Array[String] = []
var _ctxs: Dictionary = {}
var _weapon_infos: Dictionary = {}


func _initialize() -> void:
	var args := _parse_args(OS.get_cmdline_user_args())
	if not bool(args.get("ok", false)):
		push_error(str(args.get("error", "bad arguments")))
		quit(2)
		return
	var out_path := str(args.get("out", ""))
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(GRIP_PATH))
	if not (parsed is Dictionary):
		push_error("failed to parse grip_poses.json")
		quit(1)
		return
	_grip_doc = parsed as Dictionary
	_base_lib = ResourceLoader.load(BASE_LIB_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) as AnimationLibrary
	if _base_lib == null:
		push_error("failed to load base animation library")
		quit(1)
		return
	_load_weapon_infos()
	_ctxs["british"] = _make_ctx("british", "smle_no1_mk3", SMLE_CFG)
	_ctxs["german"] = _make_ctx("german", "gewehr_98", G98_CFG)
	if _ctxs["british"] == null or _ctxs["german"] == null:
		quit(1)
		return
	_author_all()
	var doc := {
		"schema": "janus-ww1-rifle-combat-authored-v1",
		"fps": 30,
		"generated_local_date": "2026-12-28",
		"rigs": {
			"british": _rig_doc(_ctxs["british"] as RigCtx),
			"german": _rig_doc(_ctxs["german"] as RigCtx),
		},
		"weapons": _weapon_infos,
		"clip_order": _clip_order,
		"clips": _clips,
	}
	DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f == null:
		push_error("cannot write %s" % out_path)
		quit(1)
		return
	f.store_string(JSON.stringify(doc))
	f.close()
	print("RIFLE_AUTHORED clips=%d bytes=%d out=%s" % [_clips.size(), FileAccess.get_file_as_bytes(out_path).size(), out_path])
	quit(0)


func _parse_args(raw: PackedStringArray) -> Dictionary:
	var out := ""
	var i := 0
	while i < raw.size():
		var a: String = raw[i]
		if a == "--out" and i + 1 < raw.size():
			out = raw[i + 1]
			i += 1
		else:
			return {"ok": false, "error": "unknown argument: %s" % a}
		i += 1
	if out.is_empty():
		return {"ok": false, "error": "--out is required"}
	return {"ok": true, "out": out}


func _rig_doc(ctx: RigCtx) -> Dictionary:
	return {
		"faction": ctx.faction,
		"weapon_id": ctx.weapon_id,
		"bone_names": ctx.bone_names,
		"bone_count": ctx.n_bones,
	}


func _load_glb(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_file(ProjectSettings.globalize_path(path), st)
	if err != OK:
		push_error("GLB load failed %s (%d)" % [path, err])
		return null
	return doc.generate_scene(st) as Node3D


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for c in node.get_children():
		var r := _find_skeleton(c)
		if r != null:
			return r
	return null


func _local_xf(node: Node3D, ancestor: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


func _load_weapon_infos() -> void:
	for wid in ["smle_no1_mk3", "gewehr_98"]:
		var path := "%s%s/%s_lod0.glb" % [WEAPON_DIR, wid, wid]
		var scene := _load_glb(path)
		if scene == null:
			push_error("weapon GLB missing %s" % path)
			continue
		var info := {
			"weapon_id": wid,
			"glb": "res://game/assets/eras/ww1/weapons/%s/%s_lod0.glb" % [wid, wid],
			"glb_lod1": "res://game/assets/eras/ww1/weapons/%s/%s_lod1.glb" % [wid, wid],
			"parts": {},
			"sockets": {},
			"part_rest": {},
			"socket_transform": {},
			"glb_sha256": FileAccess.get_sha256(path),
		}
		var parts: Dictionary = info["parts"] as Dictionary
		var sockets: Dictionary = info["sockets"] as Dictionary
		var part_rest: Dictionary = info["part_rest"] as Dictionary
		var sock_xf: Dictionary = info["socket_transform"] as Dictionary
		for pname in ["Body", "Bolt", "Trigger", "Magazine", "RearSight", "FrontSight", "Sling"]:
			var n := scene.find_child(pname, true, false)
			if n is Node3D:
				var xf := _local_xf(n as Node3D, scene)
				part_rest[pname] = _xf_doc(xf)
				parts[pname] = true
		for sname in [
			"muzzle", "ejection", "right_hand_grip", "left_hand_grip", "sight_rear", "sight_front",
			"bolt_handle", "magazine_well", "sling_front", "sling_rear",
		]:
			var sn := scene.find_child(sname, true, false)
			if sn is Node3D:
				var xf2 := _local_xf(sn as Node3D, scene)
				sock_xf[sname] = _xf_doc(xf2)
				sockets[sname] = [snappedf(xf2.origin.x, 0.00001), snappedf(xf2.origin.y, 0.00001), snappedf(xf2.origin.z, 0.00001)]
		sock_xf["right_hand_grip"] = sock_xf["right_hand_grip"]
		_weapon_infos[wid] = info
		scene.free()


func _xf_doc(xf: Transform3D) -> Dictionary:
	var q := xf.basis.get_rotation_quaternion().normalized()
	return {
		"pos": [snappedf(xf.origin.x, 0.000001), snappedf(xf.origin.y, 0.000001), snappedf(xf.origin.z, 0.000001)],
		"quat": [snappedf(q.x, 0.000001), snappedf(q.y, 0.000001), snappedf(q.z, 0.000001), snappedf(q.w, 0.000001)],
	}


func _xf_from_doc(d: Dictionary) -> Transform3D:
	var p: Array = d["pos"] as Array
	var q: Array = d["quat"] as Array
	return Transform3D(Basis(Quaternion(float(q[0]), float(q[1]), float(q[2]), float(q[3])).normalized()), Vector3(float(p[0]), float(p[1]), float(p[2])))


func _make_ctx(faction: String, wid: String, cfg: Dictionary) -> RigCtx:
	var path := "%s%s/%s_rifleman_lod0.glb" % [CHAR_DIR, faction, faction]
	var scene := _load_glb(path)
	if scene == null:
		return null
	var skel := _find_skeleton(scene)
	if skel == null:
		push_error("missing skeleton %s" % path)
		return null
	var ctx := RigCtx.new()
	ctx.faction = faction
	ctx.weapon_id = wid
	ctx.skel = skel
	ctx.scene_keep = scene
	ctx.grip_doc = _grip_doc
	ctx.cfg = cfg
	ctx.wp = _weapon_infos[wid] as Dictionary
	ctx.n_bones = skel.get_bone_count()
	ctx.parent.resize(ctx.n_bones)
	for i in range(ctx.n_bones):
		ctx.bone_names.append(skel.get_bone_name(i))
		ctx.parent[i] = skel.get_bone_parent(i)
	ctx.poser = PoserScript.new()
	ctx.poser.verbose = false
	ctx.poser.tag = "AUTHOR_%s" % wid
	ctx.poser.setup(skel)
	_build_right_pose_tables(ctx)
	_build_hand_local(ctx)
	return ctx


func _frame_from_contact(contact: Vector3, fr: Vector3, nr: Vector3, palm_y: float, palm_z: float) -> Dictionary:
	var y_axis: Vector3 = fr.normalized()
	if y_axis.length_squared() < 0.5:
		y_axis = Vector3(0.0, 0.0, -1.0)
	var z_axis: Vector3 = nr - y_axis * nr.dot(y_axis)
	if z_axis.length_squared() < 0.000001:
		z_axis = y_axis.cross(Vector3.RIGHT)
	z_axis = z_axis.normalized()
	var x_axis: Vector3 = y_axis.cross(z_axis).normalized()
	var basis := Basis(x_axis, y_axis, z_axis)
	return {"wrist": contact - y_axis * palm_y - z_axis * palm_z, "q": basis.get_rotation_quaternion().normalized()}


func _build_hand_local(ctx: RigCtx) -> void:
	var nr: Vector3 = Vector3(-0.88, 0.42, 0.10).normalized()
	var fr: Vector3 = Vector3(-0.33, 0.12, -0.94).normalized()
	fr = (fr - nr * fr.dot(nr)).normalized()
	ctx.hand_local = {
		"finger_r": fr,
		"palm_r": nr,
		"fr_mag": Vector3(-0.25, 0.10, -0.96).normalized(),
		"nr_mag": Vector3(0.10, 0.96, 0.15).normalized(),
		"fr_clip": Vector3(-0.20, -0.35, -0.92).normalized(),
		"nr_clip": Vector3(-0.86, 0.35, 0.36).normalized(),
	}


func _build_right_pose_tables(ctx: RigCtx) -> void:
	ctx.right_finger_table.clear()
	ctx.right_blend_cache.clear()
	var poses: Dictionary = _grip_doc.get("poses", {}) as Dictionary
	var wf: Dictionary = _grip_doc.get("weapon_fit", {}) as Dictionary
	var wd: Dictionary = wf.get(ctx.weapon_id, {}) as Dictionary
	var right_entry: Dictionary = wd.get("right", {}) as Dictionary
	var grip_pose_name: String = str(right_entry.get("pose", "rifle_right_grip"))
	for pname in [grip_pose_name, "relaxed"]:
		var pose_dict: Dictionary = poses.get(pname, {}) as Dictionary
		var bones: Dictionary = pose_dict.get("bones", {}) as Dictionary
		var quats: Dictionary = {}
		for bname in RIGHT_FINGER_BONES:
			var q := Quaternion.IDENTITY
			if bones.has(bname):
				q = _grip_delta_quat(bones[bname])
			quats[bname] = q
		ctx.right_finger_table[pname] = quats
	ctx.right_finger_table["_grip_name"] = grip_pose_name
	var bolt_eulers: Dictionary = {
		"index_01_r": [38.0, 0.0, 8.0], "index_02_r": [58.0, 0.0, 0.0], "index_03_r": [44.0, 0.0, 0.0],
		"middle_01_r": [42.0, 0.0, 2.0], "middle_02_r": [62.0, 0.0, 0.0], "middle_03_r": [46.0, 0.0, 0.0],
		"ring_01_r": [46.0, 0.0, 0.0], "ring_02_r": [66.0, 0.0, 0.0], "ring_03_r": [48.0, 0.0, 0.0],
		"pinky_01_r": [50.0, 0.0, -2.0], "pinky_02_r": [68.0, 0.0, 0.0], "pinky_03_r": [48.0, 0.0, 0.0],
		"thumb_01_r": [24.0, -12.0, -4.0], "thumb_02_r": [22.0, 18.0, -8.0], "thumb_03_r": [30.0, -16.0, 8.0],
	}
	var bolt_quats: Dictionary = {}
	for bname in RIGHT_FINGER_BONES:
		var e: Array = bolt_eulers.get(bname, [0.0, 0.0, 0.0]) as Array
		bolt_quats[bname] = _euler_xyz_quat(float(e[0]), float(e[1]), float(e[2]))
	ctx.right_finger_table["bolt"] = bolt_quats


func _grip_delta_quat(entry: Variant) -> Quaternion:
	if entry is Dictionary:
		var d: Dictionary = entry
		if d.has("quat_xyzw"):
			var q: Array = d["quat_xyzw"] as Array
			if q.size() == 4:
				return Quaternion(float(q[0]), float(q[1]), float(q[2]), float(q[3])).normalized()
		if d.has("euler_deg"):
			var e: Array = d["euler_deg"] as Array
			if e.size() == 3:
				return _euler_xyz_quat(float(e[0]), float(e[1]), float(e[2]))
	return Quaternion.IDENTITY


func _euler_xyz_quat(x_deg: float, y_deg: float, z_deg: float) -> Quaternion:
	var qx := Quaternion(Vector3(1.0, 0.0, 0.0), deg_to_rad(x_deg))
	var qy := Quaternion(Vector3(0.0, 1.0, 0.0), deg_to_rad(y_deg))
	var qz := Quaternion(Vector3(0.0, 0.0, 1.0), deg_to_rad(z_deg))
	return (qz * qy * qx).normalized()


func _q_axis(axis: Vector3, deg: float) -> Quaternion:
	return Quaternion(axis.normalized(), deg_to_rad(deg))


func _smooth01(v: float) -> float:
	var x: float = clampf(v, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


func _pulse(t: float, start: float, peak: float, end: float) -> float:
	if t <= start or t >= end:
		return 0.0
	if t < peak:
		return _smooth01((t - start) / maxf(0.00001, peak - start))
	return 1.0 - _smooth01((t - peak) / maxf(0.00001, end - peak))


func _frame_times(duration: float, loop: bool) -> Array:
	var out: Array = []
	if loop:
		var intervals: int = int(round(duration * 30.0))
		for i in range(intervals + 1):
			out.append(float(i) / 30.0)
		return out
	var full: int = int(floor(duration * 30.0 + 0.00001))
	for i in range(full + 1):
		if float(i) / 30.0 < duration - 0.00001:
			out.append(float(i) / 30.0)
	if out.is_empty():
		out.append(0.0)
	if absf(float(out[out.size() - 1]) - duration) > 0.00001:
		out.append(duration)
	return out


func _weapon_basis(aim: Vector3, up_hint: Vector3) -> Basis:
	var a: Vector3 = aim.normalized()
	var x: Vector3 = a.cross(up_hint).normalized()
	var z: Vector3 = -a
	var y: Vector3 = z.cross(x).normalized()
	return Basis(x, y, z)


func _weapon_xf_eye(ctx: RigCtx, aim: Vector3) -> Transform3D:
	var eye_world: Vector3 = ctx.poser.attached_point("head", ctx.cfg["eye_rest"] as Vector3)
	var wb: Basis = _weapon_basis(aim, Vector3.UP)
	return Transform3D(wb, eye_world - wb * Vector3(0.0, float(ctx.cfg["sight_y"]), float(ctx.cfg["z_eye"])))


func _apply_right_pose(ctx: RigCtx, override: Variant, xf: Transform3D) -> void:
	var poser = ctx.poser
	poser.apply_weapon_fit_arm(_grip_doc, ctx.weapon_id, "l", xf, ctx.cfg["pole_l"] as Vector3)
	if override == null:
		poser.apply_weapon_fit_arm(_grip_doc, ctx.weapon_id, "r", xf, ctx.cfg["pole_r"] as Vector3)
	else:
		var ov: Dictionary = override
		var weights: Dictionary = ov.get("weights", {"grip": 1.0, "relaxed": 0.0, "bolt": 0.0}) as Dictionary
		if _right_is_grip(weights):
			poser.apply_weapon_fit_arm(_grip_doc, ctx.weapon_id, "r", xf, ctx.cfg["pole_r"] as Vector3)
		else:
			var wm: Vector3 = xf * (ov["wrist_local"] as Vector3)
			var ql: Quaternion = ov["q_local"] as Quaternion
			var qm: Quaternion = (xf.basis.get_rotation_quaternion() * ql).normalized()
			var pole: Vector3 = ov.get("pole", ctx.cfg["pole_r"]) as Vector3
			poser.ik_arm_transform("r", wm, qm, pole)
			poser.apply_grip_pose(_right_finger_pose(ctx, weights), "r")
	poser.solve_fk()


func _right_is_grip(weights: Dictionary) -> bool:
	return float(weights.get("relaxed", 0.0)) <= 0.00001 and float(weights.get("bolt", 0.0)) <= 0.00001 and float(weights.get("grip", 1.0)) >= 0.99999


func _right_finger_pose(ctx: RigCtx, weights: Dictionary) -> Dictionary:
	var wg: float = clampf(float(weights.get("grip", 1.0)), 0.0, 1.0)
	var wr: float = clampf(float(weights.get("relaxed", 0.0)), 0.0, 1.0)
	var wb: float = clampf(float(weights.get("bolt", 0.0)), 0.0, 1.0)
	var total: float = maxf(0.0001, wg + wr + wb)
	wg /= total
	wr /= total
	wb /= total
	var key := "%d_%d_%d" % [roundi(wg * 24.0), roundi(wr * 24.0), roundi(wb * 24.0)]
	if ctx.right_blend_cache.has(key):
		return ctx.right_blend_cache[key] as Dictionary
	var pg: Dictionary = ctx.right_finger_table[str(ctx.right_finger_table["_grip_name"])] as Dictionary
	var pr: Dictionary = ctx.right_finger_table["relaxed"] as Dictionary
	var pb: Dictionary = ctx.right_finger_table["bolt"] as Dictionary
	var bones: Dictionary = {}
	for bname in RIGHT_FINGER_BONES:
		var qg: Quaternion = pg[bname] as Quaternion
		var qr: Quaternion = pr[bname] as Quaternion
		var qb: Quaternion = pb[bname] as Quaternion
		var q_from_r: Quaternion = qr.slerp(qb, wb / maxf(0.0001, wr + wb))
		var q_acc: Quaternion = qg.slerp(q_from_r, wr + wb)
		bones[bname] = {"quat_xyzw": [q_acc.x, q_acc.y, q_acc.z, q_acc.w]}
	var pose_dict := {"bones": bones}
	if ctx.right_blend_cache.size() < 512:
		ctx.right_blend_cache[key] = pose_dict
	return pose_dict


func _w_grip() -> Dictionary:
	return {"grip": 1.0, "relaxed": 0.0, "bolt": 0.0}


func _w_open() -> Dictionary:
	return {"grip": 0.0, "relaxed": 1.0, "bolt": 0.0}


func _w_closed() -> Dictionary:
	return {"grip": 0.0, "relaxed": 0.0, "bolt": 1.0}


func _w_blend(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var k: float = clampf(t, 0.0, 1.0)
	return {
		"grip": lerpf(float(a.get("grip", 0.0)), float(b.get("grip", 0.0)), k),
		"relaxed": lerpf(float(a.get("relaxed", 0.0)), float(b.get("relaxed", 0.0)), k),
		"bolt": lerpf(float(a.get("bolt", 0.0)), float(b.get("bolt", 0.0)), k),
	}


func _travel_weights(p: float) -> Dictionary:
	var x: float = clampf(p, 0.0, 1.0)
	if x < 0.35:
		return _w_blend(_w_grip(), _w_open(), _smooth01(x / 0.35))
	if x < 0.72:
		return _w_blend(_w_open(), _w_closed(), _smooth01((x - 0.35) / 0.37))
	return _w_closed()


func _return_weights(p: float) -> Dictionary:
	var x: float = clampf(p, 0.0, 1.0)
	if x < 0.35:
		return _w_blend(_w_closed(), _w_open(), _smooth01(x / 0.35))
	if x < 0.80:
		return _w_blend(_w_open(), _w_grip(), _smooth01((x - 0.35) / 0.45))
	return _w_grip()


func _grip_local_frame(ctx: RigCtx) -> Dictionary:
	var wf: Dictionary = _grip_doc.get("weapon_fit", {}) as Dictionary
	var wd: Dictionary = wf.get(ctx.weapon_id, {}) as Dictionary
	var e: Dictionary = wd.get("right", {}) as Dictionary
	var wp: Array = e.get("wrist_pos_m", [0.0, 0.0, 0.0]) as Array
	var hr: Array = e.get("hand_rot_quat_xyzw", [0.0, 0.0, 0.0, 1.0]) as Array
	return {
		"wrist": Vector3(float(wp[0]), float(wp[1]), float(wp[2])),
		"q": Quaternion(float(hr[0]), float(hr[1]), float(hr[2]), float(hr[3])).normalized(),
	}


func _blend_local_frame(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var k: float = clampf(t, 0.0, 1.0)
	var wa: Vector3 = a["wrist"] as Vector3
	var wb: Vector3 = b["wrist"] as Vector3
	var qa: Quaternion = a["q"] as Quaternion
	var qb: Quaternion = b["q"] as Quaternion
	return {"wrist": wa.lerp(wb, k), "q": qa.slerp(qb, k).normalized()}


func _frame_handle(ctx: RigCtx, lift_deg: float, travel_m: float) -> Dictionary:
	var wp: Dictionary = ctx.wp
	var part_rest: Dictionary = wp["part_rest"] as Dictionary
	var bolt_rest: Transform3D = _xf_from_doc(part_rest["Bolt"] as Dictionary)
	var sock_xf: Dictionary = wp["socket_transform"] as Dictionary
	var handle_sock: Transform3D = _xf_from_doc(sock_xf["bolt_handle"] as Dictionary)
	var bolt_offset: Vector3 = bolt_rest.affine_inverse() * handle_sock.origin
	var bolt_basis: Basis = bolt_rest.basis * Basis(Vector3(0.0, 0.0, 1.0), deg_to_rad(lift_deg))
	var bolt_new := Transform3D(bolt_basis, bolt_rest.origin + Vector3(0.0, 0.0, travel_m))
	var handle_local: Vector3 = bolt_new * bolt_offset
	var fr: Vector3 = ctx.hand_local["finger_r"] as Vector3
	var nr: Vector3 = ctx.hand_local["palm_r"] as Vector3
	return _frame_from_contact(handle_local, fr, nr, HANDLE_PALM_FWD_M, HANDLE_PALM_IN_M)


func _frame_mag_at(ctx: RigCtx, contact: Vector3) -> Dictionary:
	var fr: Vector3 = ctx.hand_local["fr_mag"] as Vector3
	var nr: Vector3 = ctx.hand_local["nr_mag"] as Vector3
	return _frame_from_contact(contact, fr, nr, MAG_PALM_FWD_M, MAG_PALM_IN_M)


func _frame_clip_at(ctx: RigCtx, contact: Vector3) -> Dictionary:
	var fr: Vector3 = ctx.hand_local["fr_clip"] as Vector3
	var nr: Vector3 = ctx.hand_local["nr_clip"] as Vector3
	return _frame_from_contact(contact, fr, nr, CLIP_PALM_FWD_M, CLIP_PALM_IN_M)


func _mag_rest_xf(ctx: RigCtx) -> Transform3D:
	var pr: Dictionary = ctx.wp["part_rest"] as Dictionary
	return _xf_from_doc(pr["Magazine"] as Dictionary)


func _frame_mag_dynamic(ctx: RigCtx, mag_drop: float) -> Dictionary:
	var rest: Transform3D = _mag_rest_xf(ctx)
	var mag_xf := Transform3D(rest.basis, rest.origin + Vector3(0.0, -mag_drop, 0.0))
	var contact: Vector3 = mag_xf * MAG_GRAB_LOCAL
	return _frame_mag_at(ctx, contact)


func _fresh_mag_xf(ctx: RigCtx, phase: String, prog: float) -> Dictionary:
	var rest: Transform3D = _mag_rest_xf(ctx)
	var visible := false
	var xf := rest
	if phase == "mag_fetch" and prog >= 0.34:
		visible = true
		var q: float = _smooth01((prog - 0.34) / 0.66)
		var p0: Vector3 = rest.origin + Vector3(0.105, -0.240, 0.045)
		var p1: Vector3 = rest.origin + Vector3(0.0, -0.155, 0.0)
		xf = Transform3D(rest.basis * Basis(Vector3(1.0, 0.0, 0.0), deg_to_rad(-22.0 * (1.0 - q))), p0.lerp(p1, q))
	elif phase == "mag_insert":
		visible = true
		var q2: float = _smooth01(prog)
		xf = Transform3D(rest.basis, (rest.origin + Vector3(0.0, -0.155, 0.0)).lerp(rest.origin, q2))
	elif phase == "mag_seat" and prog < 0.35:
		visible = true
		xf = rest
	return {"visible": visible, "xf": xf, "contact": xf * MAG_GRAB_LOCAL}


func _clip_prop_xf(ctx: RigCtx, stage: String, prog: float) -> Dictionary:
	var pos: Vector3 = G98_CLIP_LOCAL
	var rot := Vector3.ZERO
	var visible := false
	if stage == "clip_guide":
		visible = true
		pos += Vector3(0.0, 0.075 * (1.0 - _smooth01(prog)), -0.022 * (1.0 - _smooth01(prog)))
		rot = Vector3(deg_to_rad(-18.0) * (1.0 - _smooth01(prog)), 0.0, 0.0)
	elif stage == "clip_insert":
		visible = true
		pos += Vector3(0.0, -0.006 * _smooth01(prog), 0.0)
	elif stage == "round_push":
		visible = true
		pos += Vector3(0.0, -0.008 - 0.004 * _smooth01(prog), 0.0)
	elif stage == "clip_eject":
		visible = true
		pos += Vector3(0.0, 0.10 * _smooth01(prog) + 0.012, 0.05 * _smooth01(prog))
		rot = Vector3(deg_to_rad(-42.0) * _smooth01(prog), deg_to_rad(18.0) * _smooth01(prog), 0.0)
	var basis := Basis.from_euler(rot)
	var xf := Transform3D(basis, pos)
	return {"visible": visible, "xf": xf, "pos": pos, "rot_deg": [rad_to_deg(rot.x), rad_to_deg(rot.y), rad_to_deg(rot.z)]}


func _frame_clip_dynamic(ctx: RigCtx, stage: String, prog: float) -> Dictionary:
	var cp := _clip_prop_xf(ctx, stage, prog)
	var xf: Transform3D = cp["xf"] as Transform3D
	var contact: Vector3 = xf * Vector3(0.0, CLIP_GRAB_TOP_M, 0.0)
	return _frame_clip_at(ctx, contact)


func _sample_timeline_action(wid: String, action: String, times: Array, duration: float) -> Dictionary:
	var steps: Array = []
	var events: Array = []
	var tl = TimelineScript.new(wid)
	var t_action := 0.0
	if action == "fire":
		tl.request_fire()
		t_action = 0.0
	elif action == "bolt_cycle":
		tl.request_fire()
		var prep_guard := 0
		while tl.state == "fire" and prep_guard < 200:
			prep_guard += 1
			tl.step(0.005)
		tl.drain_events()
		t_action = tl.clock
		tl.request_bolt_cycle()
	elif action == "reload":
		tl = TimelineScript.new(wid, 0)
		tl.request_reload()
		t_action = 0.0
	elif action == "bayonet":
		tl.request_bayonet()
		t_action = 0.0
	for e in tl.drain_events():
		var ed0: Dictionary = (e as Dictionary).duplicate(true)
		ed0["t"] = float(ed0["t"]) - t_action
		events.append(ed0)
	for i in range(times.size()):
		var rel_t: float = float(times[i])
		var target: float = t_action + rel_t + (0.000001 if i == times.size() - 1 else 0.0)
		var guard := 0
		while tl.clock < target - 0.00000001 and guard < 8000:
			guard += 1
			tl.step(minf(1.0 / 240.0, maxf(0.00000001, target - tl.clock)))
			for e in tl.drain_events():
				var ed: Dictionary = (e as Dictionary).duplicate(true)
				ed["t"] = float(ed["t"]) - t_action
				events.append(ed)
		steps.append(_timeline_snapshot(tl.current_state()))
	if tl.clock < t_action + duration + 0.00001:
		tl.step(maxf(0.0, t_action + duration + 0.0001 - tl.clock))
		for e in tl.drain_events():
			var ed2: Dictionary = (e as Dictionary).duplicate(true)
			ed2["t"] = float(ed2["t"]) - t_action
			events.append(ed2)
	var out_events: Array = []
	var seen: Dictionary = {}
	for e in events:
		var ed3: Dictionary = e as Dictionary
		var raw_t: float = float(ed3["t"])
		if raw_t > duration + 0.0002:
			continue
		var et: float = clampf(snappedf(raw_t, 0.0001), 0.0, duration)
		var key := "%0.4f|%s|%s" % [et, str(ed3["event"]), JSON.stringify(ed3.get("data", {}))]
		if seen.has(key):
			continue
		seen[key] = true
		var ne := ed3.duplicate(true)
		ne["t"] = et
		out_events.append(ne)
	out_events.sort_custom(func(a, b): return float(a["t"]) < float(b["t"]))
	return {"steps": steps, "events": out_events}


func _timeline_snapshot(s: Dictionary) -> Dictionary:
	return {
		"state": str(s.get("state", "")),
		"bolt_lift_deg": float(s.get("bolt_lift_deg", 0.0)),
		"bolt_travel_m": float(s.get("bolt_travel_m", 0.0)),
		"trigger_pull": float(s.get("trigger_pull", 0.0)),
		"mag_drop_m": float(s.get("mag_drop_m", 0.0)),
		"reload_phase": str(s.get("reload_phase", "")),
		"reload_phase_progress": float(s.get("reload_phase_progress", 0.0)),
		"clip_visible": bool(s.get("clip_visible", false)),
		"clip_stage": str(s.get("clip_stage", "")),
		"clip_progress": float(s.get("clip_progress", 0.0)),
		"clip_rounds_pushed": int(s.get("clip_rounds_pushed", 0)),
		"state_t": float(s.get("state_t", 0.0)),
		"state_duration": float(s.get("state_duration", 0.0)),
	}


func _sample_base_clip(clip_name: String, t: float) -> Dictionary:
	if not _ctxs.has("_base_cache"):
		_ctxs["_base_cache"] = {}
	var cache: Dictionary = _ctxs["_base_cache"] as Dictionary
	if not cache.has(clip_name):
		var anim := _base_lib.get_animation(clip_name)
		var info := {"anim": anim, "rot": {}, "pos": -1}
		var rot: Dictionary = info["rot"] as Dictionary
		for ti in range(anim.get_track_count()):
			var p: String = str(anim.track_get_path(ti))
			if not p.begins_with(TRACK_PREFIX):
				continue
			var bname: String = p.substr(TRACK_PREFIX.length())
			if anim.track_get_type(ti) == Animation.TYPE_ROTATION_3D:
				rot[bname] = ti
			elif anim.track_get_type(ti) == Animation.TYPE_POSITION_3D:
				info["pos"] = ti
		cache[clip_name] = info
	var info2: Dictionary = cache[clip_name] as Dictionary
	var anim2: Animation = info2["anim"] as Animation
	var rot2: Dictionary = info2["rot"] as Dictionary
	return {"anim": anim2, "rot": rot2, "pos_idx": int(info2["pos"]), "t": t}


func _base_locals(ctx: RigCtx, src: Dictionary) -> Array:
	var anim: Animation = src["anim"] as Animation
	var rot: Dictionary = src["rot"] as Dictionary
	var t: float = float(src["t"])
	var arr: Array = []
	arr.resize(ctx.n_bones)
	for i in range(ctx.n_bones):
		var bname: String = ctx.bone_names[i]
		if rot.has(bname):
			arr[i] = anim.rotation_track_interpolate(int(rot[bname]), t).normalized()
		else:
			arr[i] = ctx.poser._rest_local_rot[i]
	return arr


func _base_pelvis_local(ctx: RigCtx, src: Dictionary) -> Vector3:
	var anim: Animation = src["anim"] as Animation
	return anim.position_track_interpolate(int(src["pos_idx"]), float(src["t"]))


func _globals_from_locals(ctx: RigCtx, locals: Array) -> Array:
	var globals: Array = []
	globals.resize(ctx.n_bones)
	for i in range(ctx.n_bones):
		var p: int = ctx.parent[i]
		var lq: Quaternion = locals[i] as Quaternion
		if p < 0:
			globals[i] = lq.normalized()
		else:
			globals[i] = ((globals[p] as Quaternion) * lq).normalized()
	return globals


func _set_all_globals(ctx: RigCtx, globals: Array, pelvis_global_pos: Vector3) -> void:
	var poser = ctx.poser
	poser.reset()
	for i in range(ctx.n_bones):
		poser._override_rot[i] = globals[i] as Quaternion
		poser._has_override[i] = 1
	var pel: int = poser.idx("pelvis")
	poser._world_offset[pel] = pelvis_global_pos - (poser._rest_global_pos[pel] as Vector3)
	poser.solve_fk()


func _apply_static_body(ctx: RigCtx, P: Dictionary) -> void:
	var poser = ctx.poser
	poser.reset()
	var p_off: Vector3 = P.get("pelvis_offset", Vector3.ZERO) as Vector3
	poser.add_world_offset("pelvis", p_off)
	var pelvis_yaw: float = float(P.get("pelvis_yaw", -10.0))
	var twist: float = float(P.get("twist", -30.0))
	var lean: float = float(P.get("lean", 7.0))
	poser.rotate_world("pelvis", Vector3.UP, pelvis_yaw)
	poser.rotate_world("spine_01", Vector3.UP, twist * 0.25)
	poser.rotate_world("spine_01", Vector3.RIGHT, lean * 0.35)
	poser.rotate_world("spine_02", Vector3.UP, twist * 0.45)
	poser.rotate_world("spine_02", Vector3.RIGHT, lean * 0.35)
	poser.rotate_world("spine_03", Vector3.UP, twist * 0.30)
	poser.rotate_world("spine_03", Vector3.RIGHT, lean * 0.30)
	var total_yaw: float = pelvis_yaw + twist
	var counter: float = -total_yaw + float(P.get("head_yaw_extra", 0.0))
	poser.rotate_world("neck_01", Vector3.UP, counter * 0.4)
	poser.rotate_world("head", Vector3.UP, counter * 0.6)
	var nod: float = -lean * 0.55 + float(P.get("head_nod", 5.0))
	poser.rotate_world("neck_01", Vector3.RIGHT, nod * 0.4)
	poser.rotate_world("head", Vector3.RIGHT, nod * 0.6)
	var hr: float = float(P.get("head_roll", 13.0))
	if absf(hr) > 0.01:
		poser.rotate_world("neck_01", Vector3(0.0, 0.0, 1.0), hr * 0.42)
		poser.rotate_world("head", Vector3(0.0, 0.0, 1.0), hr * 0.58)
	var protract_l: float = float(P.get("protract_l", -16.0))
	if absf(protract_l) > 0.01:
		poser.rotate_world("clavicle_l", Vector3.UP, protract_l)
	var protract_r: float = float(P.get("protract_r", 0.0))
	if absf(protract_r) > 0.01:
		poser.rotate_world("clavicle_r", Vector3.UP, protract_r)
	var shrug_r: float = float(P.get("shrug_r", 0.0))
	if absf(shrug_r) > 0.01:
		poser.rotate_world("clavicle_r", Vector3(0.0, 0.0, 1.0), -shrug_r)
	var head_tilt: float = float(P.get("head_tilt", 0.0))
	if absf(head_tilt) > 0.01:
		poser.rotate_world("head", Vector3(0.0, 0.0, 1.0), head_tilt)
	poser.solve_fk()
	var lank: Vector3 = P.get("left_ankle", Vector3(0.17, 0.07, 0.15)) as Vector3
	var rank: Vector3 = P.get("right_ankle", Vector3(-0.17, 0.07, -0.13)) as Vector3
	poser.ik_leg("l", lank, Vector3(0.15, 0.35, 1.0), float(P.get("left_yaw", 8.0)))
	poser.ik_leg("r", rank, Vector3(-0.15, 0.35, 1.0), float(P.get("right_yaw", -32.0)))
	poser.solve_fk()


func _extract_frame(ctx: RigCtx, xf: Transform3D) -> Dictionary:
	var poser = ctx.poser
	var glob: Array = poser._global_rot
	var rots: Array = []
	rots.resize(ctx.n_bones)
	for i in range(ctx.n_bones):
		var p: int = ctx.parent[i]
		var lq: Quaternion
		if p < 0:
			lq = glob[i] as Quaternion
		else:
			lq = ((glob[p] as Quaternion).inverse() * (glob[i] as Quaternion)).normalized()
		rots[i] = [snappedf(lq.x, 0.0000001), snappedf(lq.y, 0.0000001), snappedf(lq.z, 0.0000001), snappedf(lq.w, 0.0000001)]
	var pel: int = poser.idx("pelvis")
	var pp: int = ctx.parent[pel]
	var rest_local: Vector3 = poser._rest_local_origin[pel]
	var parent_gr: Quaternion = Quaternion.IDENTITY if pp < 0 else (glob[pp] as Quaternion)
	var local_pos: Vector3 = rest_local + parent_gr.inverse() * (poser._world_offset[pel] as Vector3)
	var pq: Quaternion = xf.basis.get_rotation_quaternion().normalized()
	return {
		"rot": rots,
		"pelvis_pos": [snappedf(local_pos.x, 0.0000001), snappedf(local_pos.y, 0.0000001), snappedf(local_pos.z, 0.0000001)],
		"attach_pos": [snappedf(xf.origin.x, 0.0000001), snappedf(xf.origin.y, 0.0000001), snappedf(xf.origin.z, 0.0000001)],
		"attach_quat": [snappedf(pq.x, 0.0000001), snappedf(pq.y, 0.0000001), snappedf(pq.z, 0.0000001), snappedf(pq.w, 0.0000001)],
	}


func _cfg_with(base: Dictionary, over: Dictionary) -> Dictionary:
	var out: Dictionary = base.duplicate(true)
	for k in (over as Dictionary).keys():
		out[k] = over[k]
	return out


func _solve_static(ctx: RigCtx, P: Dictionary, xf_extra: Transform3D, aim_mod: Vector3, right_override: Variant) -> Dictionary:
	_apply_static_body(ctx, P)
	var poser = ctx.poser
	var aim: Vector3 = (P["aim"] as Vector3) + aim_mod
	poser.solve_fk()
	var eye_world: Vector3 = poser.attached_point("head", P["eye_rest"] as Vector3)
	var wb: Basis = _weapon_basis(aim, Vector3.UP)
	var xf: Transform3D = Transform3D(wb, eye_world - wb * Vector3(0.0, float(P["sight_y"]), float(P["z_eye"]))) * xf_extra
	_apply_right_pose(ctx, right_override, xf)
	return {"frame": _extract_frame(ctx, xf), "xf": xf}


func _solve_loco(ctx: RigCtx, P: Dictionary, base_clip: String, t: float, aim_mod: Vector3) -> Dictionary:
	var poser = ctx.poser
	# Capture the fixed shouldered-aim upper body from the static pose solve.
	_apply_static_body(ctx, P)
	var aim_glob: Array = (poser._global_rot as Array).duplicate()
	var aim_pelvis_pos: Vector3 = poser._pos[poser.idx("pelvis")] as Vector3
	# Source lower body (pelvis rotation/position + legs) from the CC0 locomotion clip.
	var src := _sample_base_clip(base_clip, t)
	var locals := _base_locals(ctx, src)
	var p_local := _base_pelvis_local(ctx, src)
	var src_globals: Array = _globals_from_locals(ctx, locals)
	var root_idx: int = poser.idx("Root")
	var pel_idx: int = poser.idx("pelvis")
	var root_glob_rot: Quaternion = (src_globals[root_idx] as Quaternion).normalized()
	var root_pos: Vector3 = poser._rest_global_pos[root_idx] as Vector3
	var pelvis_global: Vector3 = root_pos + root_glob_rot * p_local
	poser.reset()
	for i in range(ctx.n_bones):
		poser._override_rot[i] = poser._rest_global_rot[i] as Quaternion
		poser._has_override[i] = 1
	for bname in ["pelvis", "thigh_l", "calf_l", "foot_l", "ball_l", "thigh_r", "calf_r", "foot_r", "ball_r"]:
		var bi: int = poser.idx(bname)
		poser._override_rot[bi] = src_globals[bi] as Quaternion
	for bname in ["spine_01", "spine_02", "spine_03", "neck_01", "head", "clavicle_l", "clavicle_r"]:
		var ti: int = poser.idx(bname)
		poser._override_rot[ti] = aim_glob[ti] as Quaternion
	poser._world_offset[pel_idx] = pelvis_global - (poser._rest_global_pos[pel_idx] as Vector3)
	poser.solve_fk()
	var aim: Vector3 = (P["aim"] as Vector3) + aim_mod
	var eye_world: Vector3 = poser.attached_point("head", P["eye_rest"] as Vector3)
	var wb: Basis = _weapon_basis(aim, Vector3.UP)
	var xf: Transform3D = Transform3D(wb, eye_world - wb * Vector3(0.0, float(P["sight_y"]), float(P["z_eye"])))
	_apply_right_pose(ctx, null, xf)
	var _unused_pelvis: Vector3 = aim_pelvis_pos
	return {"frame": _extract_frame(ctx, xf), "xf": xf}


func _begin_clip(clip_name: String, wid: String, fmt: String, duration: float, loop: bool, frames: int, variant_of: String, priority: String, description: String, base_clip: String) -> Dictionary:
	var clip := {
		"clip_name": clip_name,
		"weapon_id": wid,
		"faction": fmt,
		"variant_of": variant_of,
		"priority": priority,
		"duration_s": snappedf(duration, 0.000001),
		"loop": loop,
		"frame_count": frames,
		"fps": 30,
		"description": description,
		"base_lower_body_clip": base_clip,
		"frames": [],
		"events": [],
		"part_tracks": {},
		"stats": {"max_arm_target_error_m": 0.0, "max_left_error_m": 0.0, "max_right_error_m": 0.0, "reach_warnings": []},
	}
	return clip


func _push_frame(ctx: RigCtx, clip: Dictionary, frame: Dictionary, targets: Dictionary) -> void:
	# Track arm reach diagnostics against the frame's wrist targets.
	var pose: Dictionary = frame
	var rots: Array = pose["rot"] as Array
	var _unused: Array = rots
	var stats: Dictionary = clip["stats"] as Dictionary
	if targets.has("right_model") and targets.has("left_model"):
		var poser = ctx.poser
		var er: Vector3 = poser.bone_pos("hand_r") - (targets["right_model"] as Vector3)
		var el: Vector3 = poser.bone_pos("hand_l") - (targets["left_model"] as Vector3)
		var em := maxf(er.length(), el.length())
		if em > float(stats["max_arm_target_error_m"]):
			stats["max_arm_target_error_m"] = em
		if er.length() > float(stats["max_right_error_m"]):
			stats["max_right_error_m"] = er.length()
		if el.length() > float(stats["max_left_error_m"]):
			stats["max_left_error_m"] = el.length()
		if em > 0.012:
			var warns: Array = stats["reach_warnings"] as Array
			if warns.size() < 6:
				warns.append({"frame": (clip["frames"] as Array).size(), "err_mm": snappedf(em * 1000.0, 0.1)})
	(clip["frames"] as Array).append(frame)


func _targets_for(ctx: RigCtx, xf: Transform3D, right_override: Variant) -> Dictionary:
	var wf: Dictionary = _grip_doc.get("weapon_fit", {}) as Dictionary
	var wd: Dictionary = wf.get(ctx.weapon_id, {}) as Dictionary
	var r_entry: Dictionary = wd.get("right", {}) as Dictionary
	var l_entry: Dictionary = wd.get("left", {}) as Dictionary
	var rp: Array = r_entry.get("wrist_pos_m", [0.0, 0.0, 0.0]) as Array
	var lp: Array = l_entry.get("wrist_pos_m", [0.0, 0.0, 0.0]) as Array
	var right_model: Vector3 = xf * Vector3(float(rp[0]), float(rp[1]), float(rp[2]))
	if right_override != null:
		var ov: Dictionary = right_override as Dictionary
		var tw: Dictionary = ov.get("weights", {"grip": 1.0, "relaxed": 0.0, "bolt": 0.0}) as Dictionary
		if not _right_is_grip(tw):
			right_model = xf * (ov["wrist_local"] as Vector3)
	var left_model: Vector3 = xf * Vector3(float(lp[0]), float(lp[1]), float(lp[2]))
	return {"right_model": right_model, "left_model": left_model}


func _finish_clip(ctx: RigCtx, clip: Dictionary) -> void:
	var frames: Array = clip["frames"] as Array
	var frame_count: int = frames.size()
	var rots: Dictionary = {}
	for bname in ctx.bone_names:
		rots[bname] = []
	var pelvis_positions: Array = []
	var attach_pos: Array = []
	var attach_quat: Array = []
	var prev_q: Dictionary = {}
	for fi in range(frame_count):
		var fr: Dictionary = frames[fi] as Dictionary
		var fr_rots: Array = fr["rot"] as Array
		for bi in range(ctx.n_bones):
			var bname: String = ctx.bone_names[bi]
			var qa: Array = fr_rots[bi] as Array
			var q := Quaternion(float(qa[0]), float(qa[1]), float(qa[2]), float(qa[3])).normalized()
			if fi == 0:
				prev_q[bname] = q
			else:
				var pq: Quaternion = prev_q[bname] as Quaternion
				if pq.dot(q) < 0.0:
					q = -q
				prev_q[bname] = q
			(rots[bname] as Array).append([q.x, q.y, q.z, q.w])
		pelvis_positions.append(fr["pelvis_pos"])
		attach_pos.append(fr["attach_pos"])
		attach_quat.append(fr["attach_quat"])
	var prev_aq: Quaternion = Quaternion.IDENTITY
	for fi in range(attach_quat.size()):
		var aq_arr: Array = attach_quat[fi] as Array
		var aq := Quaternion(float(aq_arr[0]), float(aq_arr[1]), float(aq_arr[2]), float(aq_arr[3])).normalized()
		if fi > 0 and prev_aq.dot(aq) < 0.0:
			aq = -aq
		prev_aq = aq
		attach_quat[fi] = [aq.x, aq.y, aq.z, aq.w]
	# Loop seam enforcement: last frame exact copy of first frame.
	if bool(clip["loop"]):
		var last: int = frame_count - 1
		for bname in ctx.bone_names:
			(rots[bname] as Array)[last] = ((rots[bname] as Array)[0] as Array).duplicate()
		pelvis_positions[last] = (pelvis_positions[0] as Array).duplicate()
		attach_pos[last] = (attach_pos[0] as Array).duplicate()
		attach_quat[last] = (attach_quat[0] as Array).duplicate()
	clip["rotations"] = rots
	clip["positions"] = {"pelvis": pelvis_positions}
	clip["weapon_attach"] = {"positions": attach_pos, "quaternions": attach_quat}
	clip.erase("frames")
	_clips[str(clip["clip_name"])] = clip
	_clip_order.append(str(clip["clip_name"]))
	print("AUTHOR_CLIP %s wid=%s frames=%d max_arm_err_mm=%.1f warns=%d" % [str(clip["clip_name"]), str(clip["weapon_id"]), frame_count, float((clip["stats"] as Dictionary)["max_arm_target_error_m"]) * 1000.0, ((clip["stats"] as Dictionary)["reach_warnings"] as Array).size()])


func _author_all() -> void:
	for pair in [["british", "smle_no1_mk3", ""], ["german", "gewehr_98", "_g98"]]:
		var fac: String = str(pair[0])
		var wid: String = str(pair[1])
		var suffix: String = str(pair[2])
		var ctx: RigCtx = _ctxs[fac] as RigCtx
		_author_aim_idle(ctx, wid, fac, suffix)
		_author_aim_crouch(ctx, wid, fac, suffix)
		_author_aim_loco(ctx, wid, fac, suffix, "rifle_aim_walk", "walk_fwd", 4.0 / 3.0, 41, "in place walk with shouldered rifle aim")
		_author_aim_loco(ctx, wid, fac, suffix, "rifle_aim_jog", "jog_fwd", 14.0 / 15.0, 29, "in place jog with shouldered rifle aim")
		_author_fire_recoil(ctx, wid, fac, suffix)
		_author_bolt_cycle(ctx, wid, fac, suffix)
		if wid == "smle_no1_mk3":
			_author_reload_smle(ctx, wid, fac)
		else:
			_author_reload_g98(ctx, wid, fac)
		_author_hit_flinch(ctx, wid, fac, suffix)
		_author_bayonet(ctx, wid, fac, suffix)
		_author_death(ctx, wid, fac, suffix)


func _base_params(ctx: RigCtx, extra: Dictionary = {}) -> Dictionary:
	var out: Dictionary = _cfg_with(ctx.cfg, extra)
	if not out.has("pelvis_offset"):
		out["pelvis_offset"] = Vector3(0.0, -float(out["drop"]), 0.0)
	return out


func _author_aim_idle(ctx: RigCtx, wid: String, fac: String, suffix: String) -> void:
	var dur := 2.0
	var times: Array = _frame_times(dur, true)
	var frames: int = times.size()
	var n: int = frames - 1
	var base: Dictionary = _base_params(ctx)
	var clip := _begin_clip("rifle_aim_idle" + suffix, wid, fac, dur, true, frames, "rifle_aim_idle", "P0", "Two-handed shouldered aim idle with subtle breathing and muzzle sway", "")
	for i in range(frames):
		var ph: float = TAU * float(i) / float(n)
		var br: float = sin(ph)
		var br2: float = sin(2.0 * ph + 0.4)
		var sway: float = sin(ph + 0.9)
		var P: Dictionary = _base_params(ctx, {
			"pelvis_offset": Vector3(0.0025 * sway, -float(base["drop"]) - 0.0035 * br, 0.002 * br2),
		})
		var aim_mod := Vector3(0.004 * sin(ph + 1.3), 0.0025 * br2, 0.0)
		var res: Dictionary = _solve_static(ctx, P, Transform3D.IDENTITY, aim_mod, null)
		_push_frame(ctx, clip, res["frame"] as Dictionary, _targets_for(ctx, res["xf"] as Transform3D, null))
	clip["sample_times"] = times
	_finish_clip(ctx, clip)


func _author_aim_crouch(ctx: RigCtx, wid: String, fac: String, suffix: String) -> void:
	var dur := 2.4
	var times: Array = _frame_times(dur, true)
	var frames: int = times.size()
	var n: int = frames - 1
	var base: Dictionary = _cfg_with(ctx.cfg, CROUCH_OVERRIDE)
	var clip := _begin_clip("rifle_aim_crouch" + suffix, wid, fac, dur, true, frames, "rifle_aim_crouch", "P0", "Crouched two-handed shouldered aim idle with subtle breathing", "")
	for i in range(frames):
		var ph: float = TAU * float(i) / float(n)
		var br: float = sin(ph)
		var br2: float = sin(2.0 * ph + 0.3)
		var sway: float = sin(ph + 1.1)
		var P: Dictionary = _cfg_with(base, {
			"pelvis_offset": Vector3(0.002 * sway, -float(base["drop"]) - 0.003 * br, 0.0015 * br2),
		})
		var aim_mod := Vector3(0.0035 * sin(ph + 1.4), 0.002 * br2, 0.0)
		var res: Dictionary = _solve_static(ctx, P, Transform3D.IDENTITY, aim_mod, null)
		_push_frame(ctx, clip, res["frame"] as Dictionary, _targets_for(ctx, res["xf"] as Transform3D, null))
	clip["sample_times"] = times
	_finish_clip(ctx, clip)


func _author_aim_loco(ctx: RigCtx, wid: String, fac: String, suffix: String, clip_name: String, source_clip: String, dur: float, frames: int, description: String) -> void:
	var base: Dictionary = _cfg_with(ctx.cfg, LOCO_OVERRIDE)
	var times: Array = _frame_times(dur, true)
	var clip := _begin_clip(clip_name + suffix, wid, fac, dur, true, frames, clip_name, "P0", description, source_clip)
	for i in range(frames):
		var t: float = float(times[i])
		var ph: float = TAU * float(i) / float(frames - 1)
		var aim_mod := Vector3(0.0015 * sin(ph), 0.001 * sin(2.0 * ph), 0.0)
		var res: Dictionary = _solve_loco(ctx, base, source_clip, t, aim_mod)
		_push_frame(ctx, clip, res["frame"] as Dictionary, _targets_for(ctx, res["xf"] as Transform3D, null))
	clip["sample_times"] = times
	_finish_clip(ctx, clip)


func _author_fire_recoil(ctx: RigCtx, wid: String, fac: String, suffix: String) -> void:
	var dur := 0.4
	var times: Array = _frame_times(dur, false)
	var frames: int = times.size()
	var tl_res := _sample_timeline_action(wid, "fire", times, dur)
	var clip := _begin_clip("rifle_fire_recoil" + suffix, wid, fac, dur, false, frames, "rifle_fire_recoil", "P0", "Short shoulder-fired recoil kick returning to aim idle", "")
	clip["events"] = _events_from_timeline(tl_res["events"] as Array)
	var base: Dictionary = _base_params(ctx)
	for i in range(frames):
		var t: float = float(times[i])
		var r: float = _pulse(t, 0.035, 0.095, dur)
		var P: Dictionary = _base_params(ctx, {
			"pelvis_offset": Vector3(0.0, -float(base["drop"]) - 0.012 * r, -0.018 * r),
			"lean": float(base["lean"]) - 3.5 * r,
			"twist": float(base["twist"]) + 1.5 * r,
			"head_nod": float(base["head_nod"]) - 2.0 * r,
		})
		var kick_local := Transform3D(
			Basis(Vector3(1.0, 0.0, 0.0), deg_to_rad(4.2 * r)) * Basis(Vector3(0.0, 0.0, 1.0), deg_to_rad(0.8 * r)),
			Vector3(0.0, 0.004 * r, 0.034 * r)
		)
		var res: Dictionary = _solve_static(ctx, P, kick_local, Vector3.ZERO, null)
		_push_frame(ctx, clip, res["frame"] as Dictionary, _targets_for(ctx, res["xf"] as Transform3D, null))
	clip["part_tracks"] = _part_tracks_from_snapshots(wid, tl_res["steps"] as Array, [])
	clip["sample_times"] = times
	_finish_clip(ctx, clip)


func _right_grip_release_weights(t: float, t_reach_end: float) -> Dictionary:
	if t <= 0.00001:
		return _w_grip()
	if t < t_reach_end * 0.45:
		return _w_blend(_w_grip(), _w_open(), _smooth01(t / (t_reach_end * 0.45)))
	if t < t_reach_end:
		return _w_blend(_w_open(), _w_closed(), _smooth01((t - t_reach_end * 0.45) / (t_reach_end * 0.55)))
	return _w_closed()


func _author_bolt_cycle(ctx: RigCtx, wid: String, fac: String, suffix: String) -> void:
	var dur := 0.72
	var times: Array = _frame_times(dur, false)
	var frames: int = times.size()
	var tl_res := _sample_timeline_action(wid, "bolt_cycle", times, dur)
	var steps: Array = tl_res["steps"] as Array
	var clip := _begin_clip("rifle_bolt_cycle" + suffix, wid, fac, dur, false, frames, "rifle_bolt_cycle", "P0", "Shouldered bolt cycle (unlock, pull back, push forward, lock) with right hand on bolt handle", "")
	clip["events"] = _events_from_timeline(tl_res["events"] as Array)
	var base: Dictionary = _base_params(ctx)
	var grip_frame: Dictionary = _grip_local_frame(ctx)
	for i in range(frames):
		var t: float = float(times[i])
		var snap: Dictionary = steps[i] as Dictionary
		var lift: float = float(snap["bolt_lift_deg"])
		var travel: float = float(snap["bolt_travel_m"])
		var handle_frame: Dictionary = _frame_handle(ctx, lift, travel)
		var reach: float = _smooth01(clampf(t / 0.09, 0.0, 1.0))
		var ret: float = _smooth01(clampf((t - 0.635) / 0.085, 0.0, 1.0))
		var frame: Dictionary = _blend_local_frame(grip_frame, handle_frame, reach)
		frame = _blend_local_frame(frame, grip_frame, ret)
		var weights: Dictionary
		if t <= 0.00001:
			weights = _w_grip()
		elif t < 0.635:
			weights = _right_grip_release_weights(t, 0.095)
		elif t < 0.72:
			var pwb: float = clampf((t - 0.635) / 0.085, 0.0, 1.0)
			if pwb < 0.35:
				weights = _w_blend(_w_closed(), _w_open(), _smooth01(pwb / 0.35))
			else:
				weights = _w_blend(_w_open(), _w_grip(), _smooth01((pwb - 0.35) / 0.65))
		else:
			weights = _w_grip()
		if i == frames - 1:
			frame = grip_frame
			weights = _w_grip()
		var ov: Dictionary = {"wrist_local": frame["wrist"], "q_local": frame["q"], "weights": weights}
		var P: Dictionary = _base_params(ctx, {
			"twist": float(base["twist"]) + 2.5 * reach * (1.0 - ret),
			"head_roll": float(base["head_roll"]) + 1.0 * reach * (1.0 - ret),
		})
		var res: Dictionary = _solve_static(ctx, P, Transform3D.IDENTITY, Vector3.ZERO, ov)
		_push_frame(ctx, clip, res["frame"] as Dictionary, _targets_for(ctx, res["xf"] as Transform3D, ov))
	clip["part_tracks"] = _part_tracks_from_snapshots(wid, steps, [])
	clip["sample_times"] = times
	_finish_clip(ctx, clip)


func _author_reload_smle(ctx: RigCtx, wid: String, fac: String) -> void:
	var dur := 2.45
	var times: Array = _frame_times(dur, false)
	var frames: int = times.size()
	var tl_res := _sample_timeline_action(wid, "reload", times, dur)
	var steps: Array = tl_res["steps"] as Array
	var clip := _begin_clip("rifle_reload_smle", wid, fac, dur, false, frames, "rifle_reload", "P0", "Shouldered SMLE detachable magazine reload: bolt open, magazine drop, fetch/insert/seat, bolt close", "")
	clip["events"] = _events_from_timeline(tl_res["events"] as Array)
	var base: Dictionary = _base_params(ctx)
	var grip_frame: Dictionary = _grip_local_frame(ctx)
	for i in range(frames):
		var t: float = float(times[i])
		var snap: Dictionary = steps[i] as Dictionary
		var phase: String = str(snap["reload_phase"])
		var prog: float = float(snap["reload_phase_progress"])
		var lift: float = float(snap["bolt_lift_deg"])
		var travel: float = float(snap["bolt_travel_m"])
		var mag_drop: float = float(snap["mag_drop_m"])
		var handle_frame: Dictionary = _frame_handle(ctx, lift, travel)
		var frame: Dictionary = grip_frame
		var weights: Dictionary = _w_grip()
		var body_twist := 0.0
		var body_drop := 0.0
		match phase:
			"bolt_open":
				var reach: float = _smooth01(clampf(t / 0.095, 0.0, 1.0))
				frame = _blend_local_frame(grip_frame, handle_frame, reach)
				weights = _right_grip_release_weights(t, 0.11)
				body_twist = 2.0 * reach
			"mag_release":
				var mag_frame: Dictionary = _frame_mag_dynamic(ctx, mag_drop)
				frame = _blend_local_frame(handle_frame, mag_frame, _smooth01(prog))
				if prog < 0.35:
					weights = _w_blend(_w_closed(), _w_open(), _smooth01(prog / 0.35))
				else:
					weights = _w_blend(_w_open(), _w_closed(), _smooth01((prog - 0.35) / 0.45))
				body_twist = 2.0
				body_drop = 1.5 * _smooth01(prog)
			"mag_drop":
				frame = _frame_mag_dynamic(ctx, mag_drop)
				weights = _w_closed()
				if prog >= 0.78:
					weights = _w_blend(_w_closed(), _w_open(), _smooth01((prog - 0.78) / 0.22))
				body_twist = 2.0
				body_drop = 1.5
			"mag_fetch":
				var rest: Transform3D = _mag_rest_xf(ctx)
				var old_contact: Vector3 = Transform3D(rest.basis, rest.origin + Vector3(0.0, -mag_drop, 0.0)) * MAG_GRAB_LOCAL
				var old_frame: Dictionary = _frame_mag_at(ctx, old_contact)
				var pouch: Vector3 = rest.origin + Vector3(0.105, -0.240, 0.045)
				var pouch_frame: Dictionary = _frame_mag_at(ctx, pouch)
				var fresh := _fresh_mag_xf(ctx, "mag_fetch", prog)
				var fresh_frame: Dictionary = _frame_mag_at(ctx, fresh["contact"] as Vector3)
				if prog < 0.45:
					var t3: float = _smooth01(prog / 0.45)
					frame = _blend_local_frame(old_frame, pouch_frame, t3)
					weights = _w_blend(_w_closed(), _w_open(), _smooth01(prog / 0.25))
				else:
					var t3b: float = _smooth01(clampf((prog - 0.45) / 0.35, 0.0, 1.0))
					frame = _blend_local_frame(pouch_frame, fresh_frame, t3b)
					weights = _w_blend(_w_open(), _w_closed(), _smooth01((prog - 0.45) / 0.30))
				body_twist = 5.0
				body_drop = 2.5
			"mag_insert":
				var fresh2 := _fresh_mag_xf(ctx, "mag_insert", prog)
				frame = _frame_mag_at(ctx, fresh2["contact"] as Vector3)
				weights = _w_closed()
				body_twist = 5.0
				body_drop = 2.5 - 1.5 * _smooth01(prog)
			"mag_seat":
				var mag_frame2: Dictionary = _frame_mag_dynamic(ctx, 0.0)
				if prog < 0.35:
					frame = mag_frame2
					weights = _w_closed()
				else:
					var t4: float = _smooth01((prog - 0.35) / 0.65)
					frame = _blend_local_frame(mag_frame2, handle_frame, t4)
					if t4 < 0.35:
						weights = _w_blend(_w_closed(), _w_open(), _smooth01(t4 / 0.35))
					else:
						weights = _w_blend(_w_open(), _w_closed(), _smooth01((t4 - 0.35) / 0.45))
				body_twist = 5.0
				body_drop = 1.0
			"bolt_close":
				if prog < 0.35:
					var mag_frame3: Dictionary = _frame_mag_dynamic(ctx, 0.0)
					frame = _blend_local_frame(mag_frame3, handle_frame, _smooth01(prog / 0.35))
					if prog < 0.12:
						weights = _w_blend(_w_closed(), _w_open(), _smooth01(prog / 0.12))
					else:
						weights = _w_blend(_w_open(), _w_closed(), _smooth01((prog - 0.12) / 0.23))
				else:
					frame = handle_frame
					weights = _w_closed()
				body_twist = 3.5 * (1.0 - 0.5 * _smooth01(prog))
				body_drop = 1.0 * (1.0 - _smooth01(prog))
			"ready":
				if prog < 0.60:
					var r: float = _smooth01(prog / 0.60)
					frame = _blend_local_frame(handle_frame, grip_frame, r)
					weights = _return_weights(r)
					body_twist = 1.75 * (1.0 - r)
				else:
					frame = grip_frame
					weights = _w_grip()
			_:
				frame = grip_frame
				weights = _w_grip()
		if i == 0 or i == frames - 1:
			frame = grip_frame
			weights = _w_grip()
			body_twist = 0.0
			body_drop = 0.0
		var ov: Dictionary = {"wrist_local": frame["wrist"], "q_local": frame["q"], "weights": weights}
		var P: Dictionary = _base_params(ctx, {
			"twist": float(base["twist"]) + body_twist,
			"pelvis_offset": Vector3(0.0, -float(base["drop"]) - 0.0015 * body_drop, 0.0),
			"head_nod": float(base["head_nod"]) - 0.25 * body_drop,
		})
		var res: Dictionary = _solve_static(ctx, P, Transform3D.IDENTITY, Vector3.ZERO, ov)
		_push_frame(ctx, clip, res["frame"] as Dictionary, _targets_for(ctx, res["xf"] as Transform3D, ov))
	clip["part_tracks"] = _part_tracks_from_snapshots(wid, steps, [])
	clip["sample_times"] = times
	_finish_clip(ctx, clip)


func _author_reload_g98(ctx: RigCtx, wid: String, fac: String) -> void:
	var dur := 2.62
	var times: Array = _frame_times(dur, false)
	var frames: int = times.size()
	var tl_res := _sample_timeline_action(wid, "reload", times, dur)
	var steps: Array = tl_res["steps"] as Array
	var clip := _begin_clip("rifle_reload_g98", wid, fac, dur, false, frames, "rifle_reload", "P0", "Shouldered Gewehr 98 stripper-clip reload: bolt open, clip guide/insert, five round pushes, clip eject, bolt close", "")
	clip["events"] = _events_from_timeline(tl_res["events"] as Array)
	var base: Dictionary = _base_params(ctx)
	var grip_frame: Dictionary = _grip_local_frame(ctx)
	for i in range(frames):
		var t: float = float(times[i])
		var snap: Dictionary = steps[i] as Dictionary
		var phase: String = str(snap["reload_phase"])
		var prog: float = float(snap["reload_phase_progress"])
		var lift: float = float(snap["bolt_lift_deg"])
		var travel: float = float(snap["bolt_travel_m"])
		var handle_frame: Dictionary = _frame_handle(ctx, lift, travel)
		var frame: Dictionary = grip_frame
		var weights: Dictionary = _w_grip()
		var body_twist := 0.0
		var body_drop := 0.0
		match phase:
			"bolt_open":
				var reach: float = _smooth01(clampf(t / 0.095, 0.0, 1.0))
				frame = _blend_local_frame(grip_frame, handle_frame, reach)
				weights = _right_grip_release_weights(t, 0.11)
				body_twist = 2.0 * reach
			"clip_guide":
				var clip_frame: Dictionary = _frame_clip_dynamic(ctx, "clip_guide", prog)
				if prog < 0.35:
					var t1: float = _smooth01(prog / 0.35)
					frame = _blend_local_frame(handle_frame, clip_frame, t1)
					if prog < 0.18:
						weights = _w_blend(_w_closed(), _w_open(), _smooth01(prog / 0.18))
					else:
						weights = _w_blend(_w_open(), _w_closed(), _smooth01((prog - 0.18) / 0.17))
				else:
					frame = clip_frame
					weights = _w_closed()
				body_twist = 2.5
				body_drop = 1.0
			"clip_insert":
				frame = _frame_clip_dynamic(ctx, "clip_insert", prog)
				weights = _w_closed()
				body_twist = 2.5
				body_drop = 1.0
			"round_push":
				var cyc: float = prog * 5.0
				var frac: float = cyc - floor(cyc)
				var push_off: float = -0.009 * _smooth01(clampf(frac / 0.72, 0.0, 1.0))
				var cp := _clip_prop_xf(ctx, "round_push", prog)
				var xf_clip: Transform3D = cp["xf"] as Transform3D
				var contact: Vector3 = xf_clip * Vector3(0.0, CLIP_GRAB_TOP_M + push_off, 0.0)
				frame = _frame_clip_at(ctx, contact)
				weights = _w_closed()
				body_twist = 2.5
				body_drop = 1.0 + 0.6 * _pulse(frac, 0.0, 0.36, 0.9)
			"clip_eject":
				var clip_frame2: Dictionary = _frame_clip_dynamic(ctx, "clip_eject", prog)
				if prog < 0.35:
					frame = clip_frame2
					weights = _w_closed()
				else:
					var t2: float = _smooth01((prog - 0.35) / 0.65)
					frame = _blend_local_frame(clip_frame2, handle_frame, t2)
					if prog < 0.55:
						weights = _w_blend(_w_closed(), _w_open(), _smooth01((prog - 0.35) / 0.20))
					else:
						weights = _w_blend(_w_open(), _w_closed(), _smooth01((prog - 0.55) / 0.30))
				body_twist = 2.5
				body_drop = 1.0
			"bolt_close":
				frame = handle_frame
				weights = _w_closed()
				body_twist = 2.0 * (1.0 - 0.5 * _smooth01(prog))
				body_drop = 1.0 * (1.0 - _smooth01(prog))
			"ready":
				if prog < 0.60:
					var r: float = _smooth01(prog / 0.60)
					frame = _blend_local_frame(handle_frame, grip_frame, r)
					weights = _return_weights(r)
					body_twist = 1.0 * (1.0 - r)
				else:
					frame = grip_frame
					weights = _w_grip()
			_:
				frame = grip_frame
				weights = _w_grip()
		if i == 0 or i == frames - 1:
			frame = grip_frame
			weights = _w_grip()
			body_twist = 0.0
			body_drop = 0.0
		var ov: Dictionary = {"wrist_local": frame["wrist"], "q_local": frame["q"], "weights": weights}
		var P: Dictionary = _base_params(ctx, {
			"twist": float(base["twist"]) + body_twist,
			"pelvis_offset": Vector3(0.0, -float(base["drop"]) - 0.0015 * body_drop, 0.0),
			"head_nod": float(base["head_nod"]) - 0.25 * body_drop,
		})
		var res: Dictionary = _solve_static(ctx, P, Transform3D.IDENTITY, Vector3.ZERO, ov)
		_push_frame(ctx, clip, res["frame"] as Dictionary, _targets_for(ctx, res["xf"] as Transform3D, ov))
	clip["part_tracks"] = _part_tracks_from_snapshots(wid, steps, ["clip"])
	clip["sample_times"] = times
	_finish_clip(ctx, clip)


func _author_hit_flinch(ctx: RigCtx, wid: String, fac: String, suffix: String) -> void:
	var dur := 0.4
	var times: Array = _frame_times(dur, false)
	var frames: int = times.size()
	var clip := _begin_clip("rifle_hit_flinch" + suffix, wid, fac, dur, false, frames, "rifle_hit_flinch", "P0", "Upper-body hit flinch while maintaining two-handed shouldered rifle grip", "")
	clip["events"] = [
		{"t": 0.0, "event": "hit", "part": "body", "fx": "", "audio": "", "data": {}},
		{"t": 0.07, "event": "flinch_peak", "part": "body", "fx": "", "audio": "", "data": {}},
		{"t": dur, "event": "flinch_recover", "part": "body", "fx": "", "audio": "", "data": {}},
	]
	var base: Dictionary = _base_params(ctx)
	for i in range(frames):
		var t: float = float(times[i])
		var p: float = _pulse(t, 0.0, 0.07, dur)
		var P: Dictionary = _base_params(ctx, {
			"pelvis_offset": Vector3(0.022 * p, -float(base["drop"]) - 0.018 * p, -0.020 * p),
			"lean": float(base["lean"]) - 4.5 * p,
			"twist": float(base["twist"]) + 5.0 * p,
			"head_nod": float(base["head_nod"]) - 4.0 * p,
			"head_roll": float(base["head_roll"]) + 3.5 * p,
		})
		var kick_local := Transform3D(
			Basis(Vector3(1.0, 0.0, 0.0), deg_to_rad(2.4 * p)) * Basis(Vector3(0.0, 0.0, 1.0), deg_to_rad(1.8 * p)),
			Vector3(0.006 * p, -0.004 * p, 0.018 * p)
		)
		var res: Dictionary = _solve_static(ctx, P, kick_local, Vector3.ZERO, null)
		_push_frame(ctx, clip, res["frame"] as Dictionary, _targets_for(ctx, res["xf"] as Transform3D, null))
	clip["sample_times"] = times
	_finish_clip(ctx, clip)


func _author_bayonet(ctx: RigCtx, wid: String, fac: String, suffix: String) -> void:
	var dur := 0.45
	var times: Array = _frame_times(dur, false)
	var frames: int = times.size()
	var tl_res := _sample_timeline_action(wid, "bayonet", times, dur)
	var clip := _begin_clip("rifle_bayonet_thrust" + suffix, wid, fac, dur, false, frames, "rifle_bayonet_thrust", "P1", "Rifle bayonet thrust lunge from shouldered two-handed grip", "")
	clip["events"] = _events_from_timeline(tl_res["events"] as Array)
	var base: Dictionary = _base_params(ctx)
	for i in range(frames):
		var t: float = float(times[i])
		var p: float = _pulse(t, 0.02, 0.20, dur)
		var P: Dictionary = _base_params(ctx, {
			"pelvis_offset": Vector3(0.0, -float(base["drop"]) - 0.022 * p, 0.090 * p),
			"lean": float(base["lean"]) + 8.0 * p,
			"twist": float(base["twist"]) - 6.0 * p,
			"head_nod": float(base["head_nod"]) + 2.5 * p,
		})
		var lunge_local := Transform3D(Basis(Vector3(1.0, 0.0, 0.0), deg_to_rad(-2.5 * p)), Vector3(0.0, 0.010 * p, -0.055 * p))
		var res: Dictionary = _solve_static(ctx, P, lunge_local, Vector3.ZERO, null)
		_push_frame(ctx, clip, res["frame"] as Dictionary, _targets_for(ctx, res["xf"] as Transform3D, null))
	clip["sample_times"] = times
	_finish_clip(ctx, clip)


func _author_death(ctx: RigCtx, wid: String, fac: String, suffix: String) -> void:
	var dur := 2.4
	var times: Array = _frame_times(dur, false)
	var frames: int = times.size()
	var clip := _begin_clip("rifle_death_fall" + suffix, wid, fac, dur, false, frames, "rifle_death_fall", "P1", "Aimed soldier collapse to ground while retaining two-handed rifle", "death_front")
	clip["events"] = [
		{"t": 0.0, "event": "death_start", "part": "body", "fx": "", "audio": "", "data": {}},
		{"t": 0.55, "event": "knee_buckle", "part": "body", "fx": "", "audio": "", "data": {}},
		{"t": 1.25, "event": "body_impact", "part": "body", "fx": "", "audio": "", "data": {}},
		{"t": dur, "event": "death_end", "part": "body", "fx": "", "audio": "", "data": {}},
	]
	var poser = ctx.poser
	var P: Dictionary = _base_params(ctx)
	_apply_static_body(ctx, P)
	var aim_glob: Array = (poser._global_rot as Array).duplicate()
	var aim_pos: PackedVector3Array = poser._pos.duplicate()
	var aim_pelvis_global: Vector3 = aim_pos[poser.idx("pelvis")] as Vector3
	# Aim-stance chest and weapon reference.
	var chest: int = poser.idx("spine_03")
	var q_chest_aim: Quaternion = (aim_glob[chest] as Quaternion).normalized()
	var pos_chest_aim: Vector3 = aim_pos[chest] as Vector3
	var aim_xf: Transform3D = _solve_static(ctx, P, Transform3D.IDENTITY, Vector3.ZERO, null)["xf"] as Transform3D
	var aim_clav_l: Quaternion = (aim_glob[poser.idx("clavicle_l")] as Quaternion).normalized()
	var aim_clav_r: Quaternion = (aim_glob[poser.idx("clavicle_r")] as Quaternion).normalized()
	for i in range(frames):
		var t: float = float(times[i])
		var blend: float = _smooth01(clampf(t / 0.34, 0.0, 1.0))
		var src := _sample_base_clip("death_front", t)
		var locals := _base_locals(ctx, src)
		var p_local := _base_pelvis_local(ctx, src)
		var src_globals: Array = _globals_from_locals(ctx, locals)
		var root_idx: int = poser.idx("Root")
		var root_glob_rot: Quaternion = (src_globals[root_idx] as Quaternion).normalized()
		var root_pos: Vector3 = poser._rest_global_pos[root_idx] as Vector3
		var src_pelvis_global: Vector3 = root_pos + root_glob_rot * p_local
		var pelvis_global: Vector3 = aim_pelvis_global.lerp(src_pelvis_global, blend)
		# Compute current chest position after posing the body.
		poser.reset()
		for j in range(ctx.n_bones):
			poser._override_rot[j] = ((aim_glob[j] as Quaternion).slerp((src_globals[j] as Quaternion).normalized(), blend)).normalized()
			poser._has_override[j] = 1
		poser._world_offset[poser.idx("pelvis")] = pelvis_global - (poser._rest_global_pos[poser.idx("pelvis")] as Vector3)
		poser.solve_fk()
		var chest_pos: Vector3 = poser._pos[chest] as Vector3
		var chest_local_rot: Quaternion = (poser._global_rot[chest] as Quaternion).normalized()
		var delta_q2: Quaternion = (chest_local_rot * q_chest_aim.inverse()).normalized()
		var delta_xf := Transform3D(Basis(delta_q2), chest_pos - delta_q2 * pos_chest_aim)
		# Keep shoulders rigidly in the aim-stance relationship to the carried rifle.
		for side in [["clavicle_l", aim_clav_l], ["clavicle_r", aim_clav_r]]:
			var arr: Array = side as Array
			var bi: int = poser.idx(str(arr[0]))
			poser._override_rot[bi] = (delta_q2 * (arr[1] as Quaternion)).normalized()
		var droop: float = _smooth01(clampf((t - 0.35) / 1.5, 0.0, 1.0))
		var local_drop := Transform3D(
			Basis(Vector3(1.0, 0.0, 0.0), deg_to_rad(-72.0 * droop)) * Basis(Vector3(0.0, 0.0, 1.0), deg_to_rad(16.0 * droop)),
			Vector3(0.0, -0.025 * droop, 0.03 * droop)
		)
		var xf: Transform3D = delta_xf * aim_xf * local_drop
		poser.solve_fk()
		_apply_right_pose(ctx, null, xf)
		var fr := _extract_frame(ctx, xf)
		_push_frame(ctx, clip, fr, _targets_for(ctx, xf, null))
	clip["sample_times"] = times
	_finish_clip(ctx, clip)


func _neutral_weapon_xf(ctx: RigCtx) -> Transform3D:
	var P: Dictionary = _base_params(ctx)
	_apply_static_body(ctx, P)
	ctx.poser.solve_fk()
	var eye_world: Vector3 = ctx.poser.attached_point("head", P["eye_rest"] as Vector3)
	var wb: Basis = _weapon_basis(P["aim"] as Vector3, Vector3.UP)
	return Transform3D(wb, eye_world - wb * Vector3(0.0, float(P["sight_y"]), float(P["z_eye"])))


func _events_from_timeline(events: Array) -> Array:
	var out: Array = []
	for e in events:
		var ed: Dictionary = e as Dictionary
		var name: String = str(ed.get("event", ""))
		out.append({
			"t": snappedf(float(ed.get("t", 0.0)), 0.0001),
			"event": name,
			"part": _event_part(name),
			"fx": str(ed.get("fx", "")),
			"audio": str(ed.get("audio", "")),
			"data": ed.get("data", {}),
		})
	return out


func _event_part(name: String) -> String:
	if name.begins_with("bolt") or name == "bolt_open" or name == "bolt_cycle_start":
		return "bolt"
	if name == "trigger_pull":
		return "trigger"
	if name == "shot_fired":
		return "muzzle"
	if name == "casing_eject" or name == "eject":
		return "ejection"
	if name.begins_with("mag"):
		return "magazine"
	if name.begins_with("clip") or name == "round_push":
		return "clip"
	if name.begins_with("bayonet"):
		return "bayonet"
	return "body"


func _part_tracks_from_snapshots(wid: String, steps: Array, _extra: Array) -> Dictionary:
	var lift: Array = []
	var travel: Array = []
	var trigger: Array = []
	var mag_drop: Array = []
	var mag_visible: Array = []
	var fresh_visible: Array = []
	var fresh_pos: Array = []
	var fresh_rot: Array = []
	var clip_visible: Array = []
	var clip_pos: Array = []
	var clip_rot: Array = []
	var clip_rounds: Array = []
	for i in range(steps.size()):
		var s: Dictionary = steps[i] as Dictionary
		lift.append(snappedf(float(s["bolt_lift_deg"]), 0.0001))
		travel.append(snappedf(float(s["bolt_travel_m"]), 0.0001))
		trigger.append(snappedf(float(s["trigger_pull"]), 0.0001))
		mag_drop.append(snappedf(float(s["mag_drop_m"]), 0.0001))
		var phase: String = str(s["reload_phase"])
		var prog: float = float(s["reload_phase_progress"])
		var mag_vis := true
		if phase == "mag_fetch" or phase == "mag_insert":
			mag_vis = false
		elif phase == "mag_seat" and prog < 0.35:
			mag_vis = false
		mag_visible.append(mag_vis)
		var fresh_vis := false
		var fp: Array = [0.0, 0.0, 0.0]
		var fr: Array = [0.0, 0.0, 0.0]
		if wid == "smle_no1_mk3":
			var f := _fresh_mag_xf_for_tracks(wid, phase, prog)
			fresh_vis = bool(f["visible"])
			var fxf: Transform3D = f["xf"] as Transform3D
			fp = [snappedf(fxf.origin.x, 0.00001), snappedf(fxf.origin.y, 0.00001), snappedf(fxf.origin.z, 0.00001)]
			var fe := fxf.basis.get_euler()
			fr = [snappedf(rad_to_deg(fe.x), 0.001), snappedf(rad_to_deg(fe.y), 0.001), snappedf(rad_to_deg(fe.z), 0.001)]
		fresh_visible.append(fresh_vis)
		fresh_pos.append(fp)
		fresh_rot.append(fr)
		var stage: String = str(s["clip_stage"])
		var cvis: bool = bool(s["clip_visible"]) and wid == "gewehr_98"
		clip_visible.append(cvis)
		var cp: Array = [0.0, 0.0, 0.0]
		var cr: Array = [0.0, 0.0, 0.0]
		if wid == "gewehr_98" and cvis:
			var c := _clip_prop_xf_for_tracks(stage, float(s["clip_progress"]))
			var cxf: Transform3D = c["xf"] as Transform3D
			cp = [snappedf(cxf.origin.x, 0.00001), snappedf(cxf.origin.y, 0.00001), snappedf(cxf.origin.z, 0.00001)]
			cr = c["rot_deg"] as Array
		clip_pos.append(cp)
		clip_rot.append(cr)
		clip_rounds.append(int(s["clip_rounds_pushed"]))
	return {
		"fps": 30,
		"frame_count": steps.size(),
		"bolt_lift_deg": lift,
		"bolt_travel_m": travel,
		"trigger_pull": trigger,
		"mag_drop_m": mag_drop,
		"magazine_visible": mag_visible,
		"fresh_magazine_visible": fresh_visible,
		"fresh_magazine_pos": fresh_pos,
		"fresh_magazine_rot_deg": fresh_rot,
		"clip_visible": clip_visible,
		"clip_pos": clip_pos,
		"clip_rot_deg": clip_rot,
		"clip_rounds_pushed": clip_rounds,
	}


func _fresh_mag_xf_for_tracks(wid: String, phase: String, prog: float) -> Dictionary:
	var pr: Dictionary = ((_weapon_infos[wid] as Dictionary)["part_rest"] as Dictionary)
	var rest: Transform3D = _xf_from_doc(pr["Magazine"] as Dictionary)
	var visible := false
	var xf := rest
	if phase == "mag_fetch" and prog >= 0.34:
		visible = true
		var q: float = _smooth01((prog - 0.34) / 0.66)
		var p0: Vector3 = rest.origin + Vector3(0.105, -0.240, 0.045)
		var p1: Vector3 = rest.origin + Vector3(0.0, -0.155, 0.0)
		xf = Transform3D(rest.basis * Basis(Vector3(1.0, 0.0, 0.0), deg_to_rad(-22.0 * (1.0 - q))), p0.lerp(p1, q))
	elif phase == "mag_insert":
		visible = true
		var q2: float = _smooth01(prog)
		xf = Transform3D(rest.basis, (rest.origin + Vector3(0.0, -0.155, 0.0)).lerp(rest.origin, q2))
	elif phase == "mag_seat" and prog < 0.35:
		visible = true
		xf = rest
	return {"visible": visible, "xf": xf}


func _clip_prop_xf_for_tracks(stage: String, prog: float) -> Dictionary:
	var pos: Vector3 = G98_CLIP_LOCAL
	var rot := Vector3.ZERO
	if stage == "clip_guide":
		pos += Vector3(0.0, 0.075 * (1.0 - _smooth01(prog)), -0.022 * (1.0 - _smooth01(prog)))
		rot = Vector3(deg_to_rad(-18.0) * (1.0 - _smooth01(prog)), 0.0, 0.0)
	elif stage == "clip_insert":
		pos += Vector3(0.0, -0.006 * _smooth01(prog), 0.0)
	elif stage == "round_push":
		pos += Vector3(0.0, -0.008 - 0.004 * _smooth01(prog), 0.0)
	elif stage == "clip_eject":
		pos += Vector3(0.0, 0.10 * _smooth01(prog) + 0.012, 0.05 * _smooth01(prog))
		rot = Vector3(deg_to_rad(-42.0) * _smooth01(prog), deg_to_rad(18.0) * _smooth01(prog), 0.0)
	var basis := Basis.from_euler(rot)
	var xf := Transform3D(basis, pos)
	return {"xf": xf, "rot_deg": [rad_to_deg(rot.x), rad_to_deg(rot.y), rad_to_deg(rot.z)]}
