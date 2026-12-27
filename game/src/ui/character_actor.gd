class_name CharacterActor
extends Node3D

## Mission- and showroom-ready adapter for a rigged PBR character GLB.
## Wraps a normalized character model (Y-up, feet at local origin, 1.8 m
## default height) and exposes deterministic clip seeking instead of relying
## on wall-clock AnimationPlayer playback, so headless tests and networked
## missions stay reproducible.

const WALK_CLIP: String = "walk"
const RUN_CLIP: String = "run"
const IDLE_HOLD_TIME: float = 0.0
const MOVE_SPEED_THRESHOLD: float = 0.15
const RUN_SPEED_THRESHOLD: float = 2.8
const WALK_NOMINAL_SPEED: float = 1.7
const RUN_NOMINAL_SPEED: float = 3.6

var asset_id: String = ""
var animation_player: AnimationPlayer = null
var skeleton: Skeleton3D = null
var mesh_instance: MeshInstance3D = null
var source_height_m: float = 0.0
var applied_scale: float = 1.0
var model_root: Node3D = null
var current_clip: String = ""
var material_tint: Color = Color(1.0, 1.0, 1.0, 1.0)
var wetness: float = 0.0

var _time: float = 0.0


func setup(
	p_asset_id: String,
	target_height: float = CharacterAssetLibrary.DEFAULT_HEIGHT_M,
	initial_clip: String = WALK_CLIP
) -> bool:
	clear()
	var rig := CharacterAssetLibrary.spawn_character(p_asset_id, target_height, initial_clip, IDLE_HOLD_TIME)
	if rig.is_empty():
		return false
	asset_id = p_asset_id
	model_root = rig.get("root") as Node3D
	skeleton = rig.get("skeleton") as Skeleton3D
	animation_player = rig.get("animation_player") as AnimationPlayer
	mesh_instance = rig.get("mesh") as MeshInstance3D
	source_height_m = float(rig.get("source_height_m", target_height))
	applied_scale = float(rig.get("scale", 1.0))
	if model_root == null or skeleton == null or animation_player == null or mesh_instance == null:
		clear()
		return false
	current_clip = str(rig.get("clip", ""))
	add_child(model_root)
	return true


func clear() -> void:
	if model_root != null:
		if model_root.get_parent() != null:
			model_root.get_parent().remove_child(model_root)
		model_root.free()
	model_root = null
	skeleton = null
	animation_player = null
	mesh_instance = null
	asset_id = ""
	current_clip = ""
	_time = 0.0
	source_height_m = 0.0
	applied_scale = 1.0
	material_tint = Color(1.0, 1.0, 1.0, 1.0)
	wetness = 0.0


func is_valid_actor() -> bool:
	return animation_player != null and skeleton != null and mesh_instance != null


func get_clip_names() -> Array[String]:
	var names: Array[String] = []
	if animation_player == null:
		return names
	for name in animation_player.get_animation_list():
		names.append(str(name))
	return names


func has_clip(clip_name: String) -> bool:
	return animation_player != null and animation_player.has_animation(clip_name)


func set_tint(tint: Color, p_wetness: float = 0.0) -> int:
	material_tint = tint
	wetness = p_wetness
	return CharacterAssetLibrary.apply_material(mesh_instance, tint, p_wetness)


func show_animation(clip_name: String, time: float = 0.0) -> void:
	if animation_player == null:
		return
	var resolved := clip_name
	var seek_time := time
	if resolved == "idle":
		resolved = WALK_CLIP
		seek_time = IDLE_HOLD_TIME
	if not animation_player.has_animation(resolved):
		resolved = WALK_CLIP if animation_player.has_animation(WALK_CLIP) else ""
	if resolved == "":
		return
	var anim := animation_player.get_animation(resolved)
	if anim == null:
		return
	if current_clip != resolved:
		animation_player.play(resolved)
		current_clip = resolved
	var length := anim.length
	var wrapped := fposmod(seek_time, length) if length > 0.0 else 0.0
	animation_player.seek(wrapped, true)
	if animation_player.is_playing():
		animation_player.pause()
	_time = wrapped


func advance_showcase(delta: float, clip_name: String = WALK_CLIP) -> void:
	if clip_name == "idle":
		show_animation("idle", 0.0)
		return
	if not has_clip(clip_name):
		clip_name = WALK_CLIP
	var anim := animation_player.get_animation(clip_name) if animation_player != null else null
	var length := anim.length if anim != null else 0.0
	if length <= 0.0:
		show_animation(clip_name, 0.0)
		return
	_time = fposmod(_time + delta, length)
	show_animation(clip_name, _time)


func pose_locomotion(anim_t: float, speed: float) -> void:
	if animation_player == null:
		return
	if speed > MOVE_SPEED_THRESHOLD:
		var clip := RUN_CLIP if speed >= RUN_SPEED_THRESHOLD else WALK_CLIP
		if not has_clip(clip):
			clip = WALK_CLIP
		var nominal := RUN_NOMINAL_SPEED if clip == RUN_CLIP else WALK_NOMINAL_SPEED
		var rate := clampf(speed / nominal, 0.6, 1.45)
		show_animation(clip, anim_t * rate)
	else:
		show_animation("idle", 0.0)


func get_current_time() -> float:
	return _time
