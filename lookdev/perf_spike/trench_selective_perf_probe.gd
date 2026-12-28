extends SceneTree

## Selective-rendering performance spike probe for the WW1 trench mission.
## Uses the real mission scene, real assets and real Forward+ runtime; all
## selective-rendering prototypes are applied and reverted inside this probe
## and never edit production scripts. Modes:
##   --mode=baseline       fixed stations baseline + system inventory
##   --mode=ablations      render-only toggles on NML + strongpoint stations
##   --mode=cpu            live advance timing and subsystem attribution
##   --mode=scaling        extra ambient NPC load scaling + selective tiers/LODs
##   --mode=chunking       kit spatial chunk prototype (render-only)
##   --mode=fx             tracer/puff pooling prototypes (render-only + CPU)
##   --mode=ui_backdrop    world-plate capture cost (first menu backdrop)
##   --mode=all            all of the above
## Usage:
##   godot --path . --script res://lookdev/perf_spike/trench_selective_perf_probe.gd -- --mode=baseline --out=<json>

const SCENE_PATH := "res://game/src/ui/trench_mission.tscn"
const FRAME_DT := 1.0 / 60.0
const STEP_DT := 0.1
const SETTLE_MS := 1200
const PROBE_SCHEMA := "janus-ww1-selective-perf-spike-v1"
const ERA_PROFILES_PATH := "res://game/data/era_profiles.json"

var _args: Dictionary = {}
var _out_path: String = ""
var _width: int = 1920
var _height: int = 1080
var _frames: int = 120
var _warmup: int = 24
var _station_filter: PackedStringArray = PackedStringArray()
var _report: Dictionary = {
	"schema": PROBE_SCHEMA,
	"ok": true,
	"errors": [],
	"size": "1920x1080",
	"gpu": "",
	"renderer": "",
	"results": {},
}


func _initialize() -> void:
	_args = _parse_args()
	_width = int(str(_args.get("width", "1920")))
	_height = int(str(_args.get("height", "1080")))
	_frames = int(str(_args.get("frames", "120")))
	_warmup = int(str(_args.get("warmup", "24")))
	_out_path = str(_args.get("out", ""))
	if _args.has("stations"):
		_station_filter = str(_args.get("stations")).split(",", false)
	_run.call_deferred()


func _parse_args() -> Dictionary:
	var out: Dictionary = {}
	for raw in OS.get_cmdline_user_args():
		var s: String = String(raw)
		if not s.begins_with("--"):
			continue
		var t: String = s.substr(2)
		var idx: int = t.find("=")
		if idx >= 0:
			out[t.substr(0, idx)] = t.substr(idx + 1)
		else:
			out[t] = "1"
	return out


func _err(msg: String) -> void:
	_report["ok"] = false
	(_report["errors"] as Array).append(msg)
	print("PERF_SPIKE_ERROR %s" % msg)


func _configure_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var window: Window = get_root()
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	window.content_scale_factor = 1.0
	window.size = Vector2i(_width, _height)
	DisplayServer.window_set_size(Vector2i(_width, _height))
	var screen: Vector2i = DisplayServer.screen_get_size()
	if screen.x > _width + 60 and screen.y > _height + 80:
		DisplayServer.window_set_position(Vector2i(20, 40))
	Engine.max_fps = 0


func _spawn_mission(mission_id: String, side: String) -> Node:
	var packed: PackedScene = load(SCENE_PATH) as PackedScene
	var m: Node = packed.instantiate() as Node
	m.override_mission_id = mission_id
	m.override_side = side
	m.force_probe_mode = true
	m.force_no_briefing = true
	m.auto_advance = false
	m.set("seed_value", 1916)
	get_root().add_child(m)
	if not bool(m.get("ready_done")):
		var sig: Signal = m.mission_ready
		await sig
	if bool(m.get("load_failed")):
		_err("mission load failed %s/%s: %s" % [mission_id, side, str(m.get("load_error"))])
	await m.preload_all_enemy_templates()
	var player: Node = m.get("player") as Node
	if player != null:
		player.debug_invulnerable = true
	return m


func _free_mission(m: Node) -> void:
	if m != null and is_instance_valid(m):
		m.queue_free()
	for i in range(4):
		await process_frame


func _step(m: Node, seconds: float, input: Dictionary = {}) -> void:
	if input.is_empty():
		m.set_virtual_input({})
	else:
		m.set_virtual_input(input)
	var n: int = maxi(1, int(round(seconds / FRAME_DT)))
	for i in range(n):
		if bool(m.get("mission_finished")):
			break
		m.advance(FRAME_DT)


func _step_fast(m: Node, seconds: float, input: Dictionary = {}) -> void:
	if input.is_empty():
		m.set_virtual_input({})
	else:
		m.set_virtual_input(input)
	var n: int = maxi(1, int(round(seconds / STEP_DT)))
	for i in range(n):
		if bool(m.get("mission_finished")):
			break
		m.advance(STEP_DT)


func _step_clearing_probes(m: Node, seconds: float, input: Dictionary = {}) -> void:
	if input.is_empty():
		m.set_virtual_input({})
	else:
		m.set_virtual_input(input)
	var n: int = maxi(1, int(round(seconds / STEP_DT)))
	for i in range(n):
		if bool(m.get("mission_finished")):
			break
		m.advance(STEP_DT)
		for rec_v in (m.get("enemies") as Array).duplicate():
			var rec: Dictionary = rec_v as Dictionary
			if bool(rec.get("alive", false)) and str(rec.get("group", "")) == "probe":
				var actor: Node3D = rec.get("actor", null) as Node3D
				var hp: Vector3 = actor.position + Vector3(0.0, 1.0, 0.0) if actor != null and is_instance_valid(actor) else Vector3.ZERO
				m.call("_damage_enemy", rec, 999.0, "torso", hp)


func _teleport(m: Node, x: float, z: float, look_point: Vector3 = Vector3.INF, yaw_deg: float = 0.0, pitch_deg: float = 0.0) -> void:
	var field: WW1TerrainField = m.get("field") as WW1TerrainField
	var feet: Vector3 = Vector3(x, field.ground_height(x, z), z)
	var player: Node = m.get("player") as Node
	player.teleport_to(feet, yaw_deg)
	player.set_aim_yaw_pitch(yaw_deg, pitch_deg)
	if look_point != Vector3.INF:
		player.look_at_world_point(look_point)
	player.step(0.0, {})


func _aim_ads(m: Node, max_seconds: float = 0.7) -> void:
	m.set_virtual_input({"ads": true})
	var n: int = int(ceil(max_seconds / FRAME_DT))
	for i in range(n):
		m.advance(FRAME_DT)
		var player: Node = m.get("player") as Node
		if float(player.last_snapshot.get("aim_blend", 0.0)) >= 0.999:
			return


func _station_definitions() -> Array:
	return [
		{"name": "assault_spawn_trench", "mission": "ww1_over_the_top", "side": "british_commonwealth"},
		{"name": "nml_ambient_bench", "mission": "ww1_over_the_top", "side": "british_commonwealth"},
		{"name": "assault_barrage_nml", "mission": "ww1_over_the_top", "side": "british_commonwealth"},
		{"name": "assault_strongpoint_combat", "mission": "ww1_over_the_top", "side": "british_commonwealth"},
		{"name": "assault_ruin_overview", "mission": "ww1_over_the_top", "side": "british_commonwealth"},
		{"name": "defense_wave_front", "mission": "ww1_stand_to", "side": "british_commonwealth"},
		{"name": "defense_german_front", "mission": "ww1_stand_to", "side": "german_empire"},
	]


func _setup_station(m: Node, station_name: String) -> void:
	match station_name:
		"assault_spawn_trench":
			_step(m, 1.0, {"ads": false})
		"nml_ambient_bench":
			_teleport(m, 4.0, 30.0, Vector3.INF, 0.0, 2.0)
			_step(m, 2.5, {"ads": true})
		"assault_barrage_nml":
			_step_fast(m, 51.5, {"ads": false})
			_teleport(m, 8.09, 87.65, Vector3(52.0, 4.0, 24.0))
			_step(m, 1.0, {"ads": false})
		"assault_strongpoint_combat":
			_step_fast(m, 2.0, {"ads": false})
			_teleport(m, -53.06, -96.88, Vector3(-59.4, 5.2, -99.5))
			_step(m, 1.4, {"ads": true})
		"assault_ruin_overview":
			_step(m, 1.0, {"ads": false})
			_teleport(m, 96.0, 18.0, Vector3(88.0, 5.5, -4.0))
			_step(m, 0.5, {"ads": false})
		"defense_wave_front":
			_step_clearing_probes(m, 60.0, {"ads": false})
			_teleport(m, 8.09, 87.65, Vector3(28.0, 4.4, 24.0))
			_step_clearing_probes(m, 180.0 + 90.0 + 15.0 + 26.0, {"ads": false})
			_step(m, 0.5, {"ads": true})
		"defense_german_front":
			_step_clearing_probes(m, 60.0, {"ads": false})
			_teleport(m, -8.09, -87.65, Vector3(-28.0, 4.4, -24.0))
			_step_clearing_probes(m, 180.0 + 90.0 + 15.0 + 26.0, {"ads": false})
			_step(m, 0.5, {"ads": true})


func _drive_station(m: Node, station_name: String, frame_idx: int) -> void:
	var input: Dictionary = {"ads": true}
	if (station_name == "assault_strongpoint_combat" or station_name == "defense_wave_front") and frame_idx % 70 == 30:
		input["fire"] = true
	if station_name == "assault_spawn_trench" or station_name == "assault_barrage_nml" or station_name == "assault_ruin_overview" or station_name == "nml_ambient_bench":
		input["ads"] = false
	if station_name == "nml_ambient_bench" and not input.has("fire"):
		input = {}
	m.set_virtual_input(input)


func _mean(values: Array) -> float:
	if values.is_empty():
		return 0.0
	var s: float = 0.0
	for v in values:
		s += float(v)
	return s / float(values.size())


func _max(values: Array) -> float:
	var out: float = 0.0
	for v in values:
		if float(v) > out:
			out = float(v)
	return out


func _percentile(sorted_values: Array, frac: float) -> float:
	if sorted_values.is_empty():
		return 0.0
	var idx: int = clampi(int(float(sorted_values.size() - 1) * frac), 0, sorted_values.size() - 1)
	return float(sorted_values[idx])


func _frame_stats(times: Array) -> Dictionary:
	var sorted: Array = times.duplicate()
	sorted.sort()
	var avg: float = _mean(times)
	var worst_n: int = maxi(1, int(ceil(float(sorted.size()) * 0.01)))
	var worst_sum: float = 0.0
	for i in range(sorted.size() - worst_n, sorted.size()):
		worst_sum += float(sorted[i])
	var low1: float = worst_sum / float(worst_n)
	return {
		"avg_ms": snappedf(avg, 0.001),
		"median_ms": snappedf(_percentile(sorted, 0.50), 0.001),
		"p95_ms": snappedf(_percentile(sorted, 0.95), 0.001),
		"p99_ms": snappedf(_percentile(sorted, 0.99), 0.001),
		"max_ms": snappedf(_max(sorted), 0.001),
		"one_percent_low_ms": snappedf(low1, 0.001),
		"one_percent_low_fps": snappedf(1000.0 / maxf(low1, 0.001), 0.01),
		"avg_fps": snappedf(1000.0 / maxf(avg, 0.001), 0.01),
	}


func _classify_nodes(root: Node, mission: Node) -> Dictionary:
	var counts: Dictionary = {}
	var geo_total: int = 0
	var geo_visible: int = 0
	var shadow_casters: int = 0
	var shadow_casters_visible: int = 0
	var mesh_instances: int = 0
	var multimesh_instances: int = 0
	var multimesh_layers: int = 0
	var multimesh_tris: int = 0
	var mesh_tris: int = 0
	var mesh_surfaces: int = 0
	var skinned_meshes: int = 0
	var skeletons: int = 0
	var anim_trees: int = 0
	var anim_trees_active: int = 0
	var anim_players: int = 0
	var lights: int = 0
	var lights_shadowed: int = 0
	var lights_visible: int = 0
	var omni_lights: int = 0
	var audio_players: int = 0
	var audio_players_playing: int = 0
	var labels: int = 0
	var controls: int = 0
	var static_bodies: int = 0
	var rigid_bodies: int = 0
	var areas: int = 0
	var collision_shapes: int = 0
	var meshes: Dictionary = {}
	var materials: Dictionary = {}
	var mesh_stats: Dictionary = {}
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back() as Node
		if node == null:
			continue
		var cls: String = node.get_class()
		counts[cls] = int(counts.get(cls, 0)) + 1
		if node is GeometryInstance3D:
			geo_total += 1
			var gi: GeometryInstance3D = node as GeometryInstance3D
			var is_vis: bool = gi.is_visible_in_tree()
			if is_vis:
				geo_visible += 1
			if gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				shadow_casters += 1
				if is_vis:
					shadow_casters_visible += 1
			if gi is MeshInstance3D:
				mesh_instances += 1
				var mi: MeshInstance3D = gi as MeshInstance3D
				var mesh: Mesh = mi.mesh
				if mesh != null:
					var mid: int = mesh.get_instance_id()
					if not meshes.has(mid):
						meshes[mid] = true
						var surf: int = mesh.get_surface_count()
						mesh_surfaces += surf
						var tris: int = 0
						var is_skinned: bool = false
						for s in range(surf):
							if mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_format(s) & Mesh.ARRAY_FORMAT_BONES:
								is_skinned = true
							var idx_len: int = 0
							if mesh is ArrayMesh:
								idx_len = (mesh as ArrayMesh).surface_get_array_index_len(s)
							if idx_len > 0:
								tris += idx_len / 3
							else:
								tris += (mesh as ArrayMesh).surface_get_array_len(s) / 3 if mesh is ArrayMesh else 0
							var mat: Material = mesh.surface_get_material(s) if s < surf else null
							if mat != null:
								materials[mat.get_instance_id()] = true
						if is_skinned:
							skinned_meshes += 1
						mesh_stats[mid] = {"tris": tris, "surfaces": surf, "skinned": is_skinned}
					if mi.material_override != null:
						materials[mi.material_override.get_instance_id()] = true
					mesh_tris += int((mesh_stats[mid] as Dictionary)["tris"])
			elif gi is MultiMeshInstance3D:
				multimesh_layers += 1
				var mmi: MultiMeshInstance3D = gi as MultiMeshInstance3D
				var mm: MultiMesh = mmi.multimesh
				if mm != null and mm.mesh != null:
					var mm_mesh: Mesh = mm.mesh
					var mmid: int = mm_mesh.get_instance_id()
					if not meshes.has(mmid):
						meshes[mmid] = true
						var msurf: int = mm_mesh.get_surface_count()
						mesh_surfaces += msurf
						var mtris: int = 0
						for s in range(msurf):
							var sidx: int = 0
							if mm_mesh is ArrayMesh:
								sidx = (mm_mesh as ArrayMesh).surface_get_array_index_len(s)
							if sidx > 0:
								mtris += sidx / 3
							elif mm_mesh is ArrayMesh:
								mtris += (mm_mesh as ArrayMesh).surface_get_array_len(s) / 3
							var mmat: Material = mm_mesh.surface_get_material(s) if s < msurf else null
							if mmat != null:
								materials[mmat.get_instance_id()] = true
						mesh_stats[mmid] = {"tris": mtris, "surfaces": msurf, "skinned": false}
					multimesh_instances += mm.instance_count
					multimesh_tris += int((mesh_stats[mmid] as Dictionary)["tris"]) * mm.instance_count
		if node is Skeleton3D:
			skeletons += 1
		if node is AnimationTree:
			anim_trees += 1
			if (node as AnimationTree).active:
				anim_trees_active += 1
		if node is AnimationPlayer:
			anim_players += 1
		if node is Light3D:
			lights += 1
			if node is OmniLight3D:
				omni_lights += 1
			if (node as Light3D).shadow_enabled:
				lights_shadowed += 1
			if (node as Light3D).is_visible_in_tree():
				lights_visible += 1
		if node is AudioStreamPlayer:
			audio_players += 1
			if (node as AudioStreamPlayer).playing:
				audio_players_playing += 1
		elif node is AudioStreamPlayer3D:
			audio_players += 1
			if (node as AudioStreamPlayer3D).playing:
				audio_players_playing += 1
		elif node is AudioStreamPlayer2D:
			audio_players += 1
			if (node as AudioStreamPlayer2D).playing:
				audio_players_playing += 1
		if node is Label:
			labels += 1
		if node is Control:
			controls += 1
		if node is StaticBody3D:
			static_bodies += 1
		if node is RigidBody3D:
			rigid_bodies += 1
		if node is Area3D:
			areas += 1
		if node is CollisionShape3D:
			collision_shapes += 1
		for c in node.get_children():
			stack.append(c)
	var world: Node = mission.get("world") as Node
	var terrain_chunks: int = 0
	var kit_modules: int = 0
	var kit_instances: int = 0
	var kit_triangles: int = 0
	if world != null:
		var tcs: Variant = world.get("terrain_chunks")
		if tcs is Array:
			terrain_chunks = (tcs as Array).size()
		var km: Variant = world.get("kit_multimeshes")
		if km is Array:
			kit_modules = (km as Array).size()
		kit_instances = int(world.get("kit_instance_count"))
		kit_triangles = int(world.get("kit_triangle_total"))
	var enemies: Array = mission.get("enemies") as Array
	var enemy_lod: Dictionary = {"0": 0, "1": 0, "2": 0}
	var enemy_total: int = enemies.size()
	for rec_v in enemies:
		var rec: Dictionary = rec_v as Dictionary
		var actor_v: Variant = rec.get("actor", null)
		if actor_v is Node and is_instance_valid(actor_v as Node):
			var lod_v: Variant = (actor_v as Node).get("lod")
			if lod_v != null:
				var key: String = str(int(lod_v))
				enemy_lod[key] = int(enemy_lod.get(key, 0)) + 1
	var ambient: Node = mission.get("ambient") as Node
	var ambient_actors: int = 0
	var ambient_visible: int = 0
	var ambient_lod: Dictionary = {"0": 0, "1": 0, "2": 0}
	if ambient != null and is_instance_valid(ambient):
		var arecs: Array = ambient.get("_actors") as Array
		ambient_actors = arecs.size()
		for rec_v in arecs:
			var rec: Dictionary = rec_v as Dictionary
			var actor_v: Variant = rec.get("actor", null)
			if actor_v is Node and is_instance_valid(actor_v as Node):
				var actor: Node3D = actor_v as Node3D
				if actor.visible:
					ambient_visible += 1
				var lod_key: String = str(int(rec.get("lod", 2)))
				ambient_lod[lod_key] = int(ambient_lod.get(lod_key, 0)) + 1
	var fx_counts: Dictionary = {}
	var fx: Node = mission.get("fx") as Node
	if fx != null:
		fx_counts = fx.call("active_counts") as Dictionary
	var audio_stats: Dictionary = {}
	var audio_total: int = 0
	var rt: Variant = mission.call("_audio_runtime")
	if rt is Node and is_instance_valid(rt as Node):
		audio_stats = (rt as Node).call("stats") as Dictionary
		audio_total = int((rt as Node).call("active_total"))
	var colliders: int = 0
	var kc: Variant = mission.get("kit_colliders")
	if kc != null and kc is Object:
		colliders = int((kc as Object).get("collider_count"))
	var player: Node = mission.get("player") as Node
	var player_rig_nodes: int = 0
	if player != null:
		var vm: Node = player.get("viewmodel_root") as Node
		if vm != null:
			var pstack: Array = [vm]
			while not pstack.is_empty():
				var pn: Node = pstack.pop_back() as Node
				player_rig_nodes += 1
				for pc in pn.get_children():
					pstack.append(pc)
	return {
		"nodes_total": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"mission_nodes": int(counts.values().reduce(func(acc, v): return int(acc) + int(v), 0)),
		"node_classes": counts,
		"geometry_instances": geo_total,
		"geometry_instances_visible_in_tree": geo_visible,
		"shadow_casters": shadow_casters,
		"shadow_casters_visible_in_tree": shadow_casters_visible,
		"mesh_instances": mesh_instances,
		"unique_meshes": meshes.size(),
		"unique_materials": materials.size(),
		"mesh_surfaces_unique": mesh_surfaces,
		"mesh_triangles": mesh_tris,
		"multimesh_layers": multimesh_layers,
		"multimesh_instances": multimesh_instances,
		"multimesh_triangles": multimesh_tris,
		"skinned_meshes": skinned_meshes,
		"skeletons": skeletons,
		"animation_trees": anim_trees,
		"animation_trees_active": anim_trees_active,
		"animation_players": anim_players,
		"lights": lights,
		"lights_visible": lights_visible,
		"lights_shadowed": lights_shadowed,
		"omni_lights": omni_lights,
		"audio_players": audio_players,
		"audio_players_playing": audio_players_playing,
		"audio_runtime_active_total": audio_total,
		"audio_runtime_stats": audio_stats,
		"labels": labels,
		"controls": controls,
		"static_bodies": static_bodies,
		"rigid_bodies": rigid_bodies,
		"areas": areas,
		"collision_shapes": collision_shapes,
		"kit_collider_proxies": colliders,
		"terrain_chunks": terrain_chunks,
		"kit_modules": kit_modules,
		"kit_instances": kit_instances,
		"kit_triangles": kit_triangles,
		"enemies_total": enemy_total,
		"enemy_lod_counts": enemy_lod,
		"ambient_actors": ambient_actors,
		"ambient_visible": ambient_visible,
		"ambient_lod_counts": ambient_lod,
		"fx_active": fx_counts,
		"player_rig_nodes": player_rig_nodes,
	}


func _measure_live(m: Node, station_name: String, frames: int, warmup: int, settle_ms: int = SETTLE_MS) -> Dictionary:
	for i in range(warmup):
		_drive_station(m, station_name, i)
		m.advance(FRAME_DT)
		await RenderingServer.frame_post_draw
	var settle_start: int = Time.get_ticks_msec()
	var settle_i: int = warmup
	while Time.get_ticks_msec() - settle_start < settle_ms:
		_drive_station(m, station_name, settle_i)
		m.advance(FRAME_DT)
		settle_i += 1
		await RenderingServer.frame_post_draw
	var times: Array = []
	var advances: Array = []
	var draws: Array = []
	var prims: Array = []
	var objs: Array = []
	var proc_ms: Array = []
	var phys_ms: Array = []
	var last_usec: int = Time.get_ticks_usec()
	for i in range(frames):
		_drive_station(m, station_name, settle_i + i)
		var a0: int = Time.get_ticks_usec()
		m.advance(FRAME_DT)
		advances.append(float(Time.get_ticks_usec() - a0) / 1000.0)
		await RenderingServer.frame_post_draw
		var now: int = Time.get_ticks_usec()
		times.append(float(now - last_usec) / 1000.0)
		last_usec = now
		draws.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
		prims.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)))
		objs.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)))
		proc_ms.append(float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0)
		phys_ms.append(float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0)
	var stats: Dictionary = _frame_stats(times)
	stats["advance_ms_avg"] = snappedf(_mean(advances), 0.001)
	var sa: Array = advances.duplicate()
	sa.sort()
	stats["advance_ms_p95"] = snappedf(_percentile(sa, 0.95), 0.001)
	stats["advance_ms_max"] = snappedf(_max(advances), 0.001)
	stats["draw_calls_avg"] = snappedf(_mean(draws), 0.1)
	stats["draw_calls_max"] = int(_max(draws))
	stats["primitives_avg"] = int(round(_mean(prims)))
	stats["primitives_max"] = int(_max(prims))
	stats["objects_avg"] = snappedf(_mean(objs), 0.1)
	stats["process_ms_avg"] = snappedf(_mean(proc_ms), 0.001)
	stats["physics_ms_avg"] = snappedf(_mean(phys_ms), 0.001)
	stats["active_nodes"] = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	stats["video_mem_mb"] = snappedf(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / 1048576.0, 0.1)
	stats["texture_mem_mb"] = snappedf(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) / 1048576.0, 0.1)
	stats["buffer_mem_mb"] = snappedf(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED)) / 1048576.0, 0.1)
	stats["static_mem_mb"] = snappedf(float(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1048576.0, 0.1)
	var fx_counts: Dictionary = {}
	var fx: Node = m.get("fx") as Node
	if fx != null:
		fx_counts = fx.call("active_counts") as Dictionary
	stats["fx_active"] = fx_counts
	stats["enemies_active"] = int(m.call("_active_enemy_count"))
	stats["phase"] = str((m.get("state") as RefCounted).call("phase"))
	var amb: Node = m.get("ambient") as Node
	if amb != null:
		var ast: Dictionary = amb.call("get_state") as Dictionary
		stats["ambient_visible_actors"] = int(ast.get("visible_actors", 0))
		stats["ambient_shots_friend"] = int(ast.get("shots_friend", 0))
		stats["ambient_shots_enemy"] = int(ast.get("shots_enemy", 0))
	var rt: Variant = m.call("_audio_runtime")
	if rt is Node and is_instance_valid(rt as Node):
		stats["audio_active_total"] = int((rt as Node).call("active_total"))
	return stats


func _measure_render_only(m: Node, frames: int, warmup: int = 15) -> Dictionary:
	for i in range(warmup):
		await RenderingServer.frame_post_draw
	var times: Array = []
	var draws: Array = []
	var prims: Array = []
	var objs: Array = []
	var last_usec: int = Time.get_ticks_usec()
	for i in range(frames):
		await RenderingServer.frame_post_draw
		var now: int = Time.get_ticks_usec()
		times.append(float(now - last_usec) / 1000.0)
		last_usec = now
		draws.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
		prims.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)))
		objs.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)))
	var stats: Dictionary = _frame_stats(times)
	stats["draw_calls_avg"] = snappedf(_mean(draws), 0.1)
	stats["draw_calls_max"] = int(_max(draws))
	stats["primitives_avg"] = int(round(_mean(prims)))
	stats["primitives_max"] = int(_max(prims))
	stats["objects_avg"] = snappedf(_mean(objs), 0.1)
	return stats


func _run_baseline() -> void:
	var out: Dictionary = {}
	var defs: Array = _station_definitions()
	for st_v in defs:
		var st: Dictionary = st_v as Dictionary
		var sname: String = str(st["name"])
		if not _station_filter.is_empty() and not _station_filter.has(sname):
			continue
		var m: Node = await _spawn_mission(str(st["mission"]), str(st["side"]))
		if m == null or bool(m.get("load_failed")):
			continue
		await _setup_station(m, sname)
		# Capture system inventory at the station before measuring.
		var inventory: Dictionary = _classify_nodes(m, m)
		var live: Dictionary = await _measure_live(m, sname, _frames, _warmup)
		var rec: Dictionary = {
			"station": sname,
			"mission": str(st["mission"]),
			"side": str(st["side"]),
			"inventory": inventory,
			"live": live,
			"load_ready_ms": int(m.get("_ready_ms")),
		}
		# Render-only frozen view (same station state; isolates GPU/present cost).
		rec["render_only"] = await _measure_render_only(m, _frames, _warmup)
		out[sname] = rec
		print("PERF_SPIKE_BASELINE %s avg=%.3f p95=%.3f adv=%.3f draws=%.1f prims=%d nodes=%d" % [
			sname, float(live["avg_ms"]), float(live["p95_ms"]), float(live["advance_ms_avg"]),
			float(live["draw_calls_avg"]), int(live["primitives_avg"]), int(live["active_nodes"]),
		])
		await _free_mission(m)
	_report["results"]["baseline"] = out


func _apply_render_toggle(m: Node, toggle_name: String) -> Callable:
	# Returns a restore Callable. Each toggle is isolated from the base state.
	var world: Node = m.get("world") as Node
	var player: Node = m.get("player") as Node
	var ambient: Node = m.get("ambient") as Node
	var enemy_root: Node = m.get("enemy_root") as Node
	var fx: Node = m.get("fx") as Node
	var hud: Node = m.get("hud") as Node
	var sun: DirectionalLight3D = world.get("sun") as DirectionalLight3D
	var env_node: WorldEnvironment = world.get("environment_node") as WorldEnvironment
	var env: Environment = env_node.environment if env_node != null else null
	match toggle_name:
		"ambient_off":
			if ambient == null:
				return Callable()
			ambient.visible = false
			return func() -> void:
				if is_instance_valid(ambient):
					ambient.visible = true
		"ambient_actors_hidden":
			if ambient == null:
				return Callable()
			var states: Array = []
			for rec_v in (ambient.get("_actors") as Array):
				var actor: Node3D = (rec_v as Dictionary).get("actor", null) as Node3D
				if actor != null and is_instance_valid(actor):
					states.append([actor, actor.visible])
					actor.visible = false
			var prev_init: bool = bool(ambient.get("_initialized"))
			ambient.set("_initialized", false)
			return func() -> void:
				for pair_v in states:
					var pair: Array = pair_v as Array
					if is_instance_valid(pair[0]):
						(pair[0] as Node3D).visible = bool(pair[1])
				if is_instance_valid(ambient):
					ambient.set("_initialized", prev_init)
		"ambient_pools_hidden":
			if ambient == null:
				return Callable()
			var tracers: Array = ambient.get("_tracers") as Array
			var flashes: Array = ambient.get("_flashes") as Array
			var tstate: Array = []
			var fstate: Array = []
			for e_v in tracers:
				var en: Node3D = (e_v as Dictionary)["node"] as Node3D
				if is_instance_valid(en):
					tstate.append([en, en.visible])
					en.visible = false
			for e_v in flashes:
				var en2: Node3D = (e_v as Dictionary)["node"] as Node3D
				if is_instance_valid(en2):
					fstate.append([en2, en2.visible])
					en2.visible = false
			var prev_init2: bool = bool(ambient.get("_initialized"))
			ambient.set("_initialized", false)
			return func() -> void:
				for pair_v in tstate:
					var pair: Array = pair_v as Array
					if is_instance_valid(pair[0]):
						(pair[0] as Node3D).visible = bool(pair[1])
				for pair_v in fstate:
					var pair: Array = pair_v as Array
					if is_instance_valid(pair[0]):
						(pair[0] as Node3D).visible = bool(pair[1])
				if is_instance_valid(ambient):
					ambient.set("_initialized", prev_init2)
		"enemies_hidden":
			if enemy_root == null:
				return Callable()
			enemy_root.visible = false
			return func() -> void:
				if is_instance_valid(enemy_root):
					enemy_root.visible = true
		"enemy_shadows_off":
			var changed: Array = []
			for rec_v in (m.get("enemies") as Array):
				var actor: Node3D = (rec_v as Dictionary).get("actor", null) as Node3D
				if actor != null and is_instance_valid(actor):
					_set_shadow_mode(actor, false, changed)
			return func() -> void:
				for pair_v in changed:
					var pair: Array = pair_v as Array
					if is_instance_valid(pair[0]):
						(pair[0] as GeometryInstance3D).cast_shadow = int(pair[1]) as GeometryInstance3D.ShadowCastingSetting
		"player_viewmodel_hidden":
			if player == null:
				return Callable()
			var vm: Node3D = player.get("viewmodel_root") as Node3D
			if vm == null:
				return Callable()
			vm.visible = false
			return func() -> void:
				if is_instance_valid(vm):
					vm.visible = true
		"hud_hidden":
			if hud == null:
				return Callable()
			hud.visible = false
			return func() -> void:
				if is_instance_valid(hud):
					hud.visible = true
		"fx_hidden":
			if fx == null:
				return Callable()
			fx.visible = false
			return func() -> void:
				if is_instance_valid(fx):
					fx.visible = true
		"water_hidden":
			var water: Node3D = world.get("water_root") as Node3D
			if water == null:
				return Callable()
			water.visible = false
			return func() -> void:
				if is_instance_valid(water):
					water.visible = true
		"terrain_chunks_hidden":
			var tcs: Array = world.get("terrain_chunks") as Array
			for c_v in tcs:
				if c_v is Node3D:
					(c_v as Node3D).visible = false
			return func() -> void:
				for c_v in tcs:
					if c_v is Node3D and is_instance_valid(c_v as Node3D):
						(c_v as Node3D).visible = true
		"terrain_root_hidden":
			var troot: Node3D = world.get("terrain_root") as Node3D
			if troot == null:
				return Callable()
			troot.visible = false
			return func() -> void:
				if is_instance_valid(troot):
					troot.visible = true
		"strip_hidden":
			var strip: Node3D = world.get("strip_instance") as Node3D
			if strip == null:
				return Callable()
			strip.visible = false
			return func() -> void:
				if is_instance_valid(strip):
					strip.visible = true
		"apron_hidden":
			var apron: Node3D = world.get("apron_instance") as Node3D
			if apron == null:
				return Callable()
			apron.visible = false
			return func() -> void:
				if is_instance_valid(apron):
					apron.visible = true
		"shadow_proxy_hidden":
			var shadowp: Node3D = world.get("shadow_instance") as Node3D
			if shadowp == null:
				return Callable()
			shadowp.visible = false
			return func() -> void:
				if is_instance_valid(shadowp):
					shadowp.visible = true
		"kit_hidden":
			var kit_root: Node3D = world.get("kit_root") as Node3D
			if kit_root == null:
				return Callable()
			kit_root.visible = false
			return func() -> void:
				if is_instance_valid(kit_root):
					kit_root.visible = true
		"kit_shadows_off":
			var km: Array = world.get("kit_multimeshes") as Array
			var prev: Array = []
			for mmi_v in km:
				if mmi_v is GeometryInstance3D:
					var gi: GeometryInstance3D = mmi_v as GeometryInstance3D
					prev.append([gi, int(gi.cast_shadow)])
					gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			return func() -> void:
				for pair_v in prev:
					var pair: Array = pair_v as Array
					if is_instance_valid(pair[0]):
						(pair[0] as GeometryInstance3D).cast_shadow = int(pair[1]) as GeometryInstance3D.ShadowCastingSetting
		"sun_shadows_off":
			if sun == null:
				return Callable()
			sun.shadow_enabled = false
			return func() -> void:
				if is_instance_valid(sun):
					sun.shadow_enabled = true
		"volumetric_fog_off":
			if env == null:
				return Callable()
			env.volumetric_fog_enabled = false
			return func() -> void:
				if env != null:
					env.volumetric_fog_enabled = true
		"fog_off":
			if env == null:
				return Callable()
			env.fog_enabled = false
			env.volumetric_fog_enabled = false
			return func() -> void:
				if env != null:
					env.fog_enabled = true
					env.volumetric_fog_enabled = true
		"glow_off":
			if env == null:
				return Callable()
			env.glow_enabled = false
			return func() -> void:
				if env != null:
					env.glow_enabled = true
		"render_scale_0.85":
			var root: Window = get_root()
			root.set("scaling_3d_mode", Viewport.SCALING_3D_MODE_BILINEAR)
			root.set("scaling_3d_scale", 0.85)
			return func() -> void:
				root.set("scaling_3d_scale", 1.0)
				root.set("scaling_3d_mode", Viewport.SCALING_3D_MODE_BILINEAR)
		"render_scale_0.75":
			var root2: Window = get_root()
			root2.set("scaling_3d_mode", Viewport.SCALING_3D_MODE_BILINEAR)
			root2.set("scaling_3d_scale", 0.75)
			return func() -> void:
				root2.set("scaling_3d_scale", 1.0)
				root2.set("scaling_3d_mode", Viewport.SCALING_3D_MODE_BILINEAR)
		"render_scale_0.67":
			var root3: Window = get_root()
			root3.set("scaling_3d_mode", Viewport.SCALING_3D_MODE_BILINEAR)
			root3.set("scaling_3d_scale", 0.67)
			return func() -> void:
				root3.set("scaling_3d_scale", 1.0)
				root3.set("scaling_3d_mode", Viewport.SCALING_3D_MODE_BILINEAR)
		"render_scale_0.50":
			var root4: Window = get_root()
			root4.set("scaling_3d_mode", Viewport.SCALING_3D_MODE_BILINEAR)
			root4.set("scaling_3d_scale", 0.50)
			return func() -> void:
				root4.set("scaling_3d_scale", 1.0)
				root4.set("scaling_3d_mode", Viewport.SCALING_3D_MODE_BILINEAR)
		"shadow_2048_q2":
			RenderingServer.directional_shadow_atlas_set_size(2048, true)
			RenderingServer.directional_soft_shadow_filter_set_quality(2)
			return func() -> void:
				RenderingServer.directional_shadow_atlas_set_size(4096, true)
				RenderingServer.directional_soft_shadow_filter_set_quality(3)
		"shadow_2048_q2_dist70":
			RenderingServer.directional_shadow_atlas_set_size(2048, true)
			RenderingServer.directional_soft_shadow_filter_set_quality(2)
			var prev_dist: float = sun.directional_shadow_max_distance if sun != null else 90.0
			if sun != null:
				sun.directional_shadow_max_distance = 70.0
			return func() -> void:
				RenderingServer.directional_shadow_atlas_set_size(4096, true)
				RenderingServer.directional_soft_shadow_filter_set_quality(3)
				if sun != null and is_instance_valid(sun):
					sun.directional_shadow_max_distance = prev_dist
		"shadow_1024_q1":
			RenderingServer.directional_shadow_atlas_set_size(1024, true)
			RenderingServer.directional_soft_shadow_filter_set_quality(1)
			return func() -> void:
				RenderingServer.directional_shadow_atlas_set_size(4096, true)
				RenderingServer.directional_soft_shadow_filter_set_quality(3)
		"fxaa_off":
			var root5: Window = get_root()
			root5.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			return func() -> void:
				root5.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		"msaa_2x_on":
			var root6: Window = get_root()
			root6.msaa_3d = Viewport.MSAA_2X
			return func() -> void:
				root6.msaa_3d = Viewport.MSAA_DISABLED
		"all_world_hidden":
			for node_v in [world]:
				if node_v is Node3D:
					(node_v as Node3D).visible = false
			return func() -> void:
				if is_instance_valid(world) and world is Node3D:
					(world as Node3D).visible = true
		_:
			return Callable()


func _set_shadow_mode(node: Node, enabled: bool, changed: Array = []) -> void:
	if node is GeometryInstance3D:
		var gi: GeometryInstance3D = node as GeometryInstance3D
		changed.append([gi, int(gi.cast_shadow)])
		gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in node.get_children():
		_set_shadow_mode(c, enabled, changed)


func _run_ablations() -> void:
	var out: Dictionary = {}
	var station_names: Array = ["nml_ambient_bench", "assault_strongpoint_combat", "assault_spawn_trench"]
	var all_toggles: Array = [
		"ambient_off", "ambient_actors_hidden", "ambient_pools_hidden",
		"enemies_hidden", "enemy_shadows_off",
		"player_viewmodel_hidden", "hud_hidden", "fx_hidden",
		"water_hidden", "terrain_chunks_hidden", "terrain_root_hidden",
		"strip_hidden", "apron_hidden", "shadow_proxy_hidden",
		"kit_hidden", "kit_shadows_off",
		"sun_shadows_off", "volumetric_fog_off", "fog_off", "glow_off",
		"shadow_2048_q2", "shadow_2048_q2_dist70", "shadow_1024_q1",
		"render_scale_0.85", "render_scale_0.75", "render_scale_0.67", "render_scale_0.50",
		"fxaa_off", "msaa_2x_on", "all_world_hidden",
	]
	var defs: Dictionary = {}
	for st_v in _station_definitions():
		var st: Dictionary = st_v as Dictionary
		defs[str(st["name"])] = st
	for sname_v in station_names:
		var sname: String = str(sname_v)
		if not _station_filter.is_empty() and not _station_filter.has(sname):
			continue
		var st2: Dictionary = defs[sname] as Dictionary
		var m: Node = await _spawn_mission(str(st2["mission"]), str(st2["side"]))
		if m == null or bool(m.get("load_failed")):
			continue
		await _setup_station(m, sname)
		var rec: Dictionary = {"station": sname, "toggles": {}, "base_render": {}}
		rec["base_render"] = await _measure_render_only(m, _frames, _warmup)
		rec["inventory"] = _classify_nodes(m, m)
		for toggle_v in all_toggles:
			var toggle: String = str(toggle_v)
			var restore: Callable = _apply_render_toggle(m, toggle)
			if not restore.is_valid():
				continue
			var stats: Dictionary = await _measure_render_only(m, 75, 12)
			restore.call()
			rec["toggles"][toggle] = stats
			var base_avg: float = float((rec["base_render"] as Dictionary)["avg_ms"])
			print("PERF_SPIKE_ABLATION %s %s avg=%.3f delta=%+.3f draws=%.1f prims=%d" % [
				sname, toggle, float(stats["avg_ms"]), float(stats["avg_ms"]) - base_avg,
				float(stats["draw_calls_avg"]), int(stats["primitives_avg"]),
			])
		rec["base_render_end"] = await _measure_render_only(m, _frames, _warmup)
		out[sname] = rec
		await _free_mission(m)
	_report["results"]["ablations"] = out


func _time_direct(n: int, fn: Callable) -> Dictionary:
	var samples: Array = []
	for i in range(n):
		var t0: int = Time.get_ticks_usec()
		fn.call()
		samples.append(float(Time.get_ticks_usec() - t0) / 1000.0)
	var sorted: Array = samples.duplicate()
	sorted.sort()
	return {
		"avg_ms": snappedf(_mean(samples), 0.004),
		"p95_ms": snappedf(_percentile(sorted, 0.95), 0.004),
		"max_ms": snappedf(_max(samples), 0.004),
	}


func _run_cpu() -> void:
	var m: Node = await _spawn_mission("ww1_over_the_top", "british_commonwealth")
	if m == null or bool(m.get("load_failed")):
		return
	await _setup_station(m, "nml_ambient_bench")
	var out: Dictionary = {}
	# Aggregate live advance (no rendering wait) for 240 frames.
	var agg: Array = []
	for i in range(240):
		_drive_station(m, "nml_ambient_bench", i)
		var t0: int = Time.get_ticks_usec()
		m.advance(FRAME_DT)
		agg.append(float(Time.get_ticks_usec() - t0) / 1000.0)
	var agg_sorted: Array = agg.duplicate()
	agg_sorted.sort()
	out["advance_total_240f"] = {
		"avg_ms": snappedf(_mean(agg), 0.004),
		"p50_ms": snappedf(_percentile(agg_sorted, 0.50), 0.004),
		"p95_ms": snappedf(_percentile(agg_sorted, 0.95), 0.004),
		"max_ms": snappedf(_max(agg), 0.004),
	}
	# Direct subsystem timing on the same live mission state.
	var player: Node = m.get("player") as Node
	var ambient: Node = m.get("ambient") as Node
	var fx: Node = m.get("fx") as Node
	var hud: Node = m.get("hud") as Node
	var state: RefCounted = m.get("state") as RefCounted
	var enemies: Array = m.get("enemies") as Array
	out["subsystems"] = {
		"player_step": _time_direct(120, func() -> void: player.step(FRAME_DT, {"ads": true})),
		"ambient_advance": _time_direct(120, func() -> void: ambient.call("advance", FRAME_DT, 0.0, 0.0)),
		"enemy_update_all": _time_direct(90, func() -> void: m.call("_update_enemies", FRAME_DT)),
		"fx_advance": _time_direct(120, func() -> void: fx.call("advance", FRAME_DT)),
		"hud_advance": _time_direct(120, func() -> void: hud.call("advance", FRAME_DT)),
		"hud_refresh": _time_direct(120, func() -> void: m.call("_refresh_hud")),
		"update_waypoints": _time_direct(120, func() -> void: m.call("_update_waypoints", FRAME_DT)),
		"update_interaction": _time_direct(120, func() -> void: m.call("_update_interaction", FRAME_DT)),
		"update_barrage": _time_direct(120, func() -> void: m.call("_update_barrage", FRAME_DT)),
		"update_atmosphere": _time_direct(120, func() -> void: m.call("_update_atmosphere", FRAME_DT)),
		"state_step": _time_direct(120, func() -> void: state.step(FRAME_DT)),
		"sector_events": _time_direct(120, func() -> void: m.call("_handle_sector_events", [])),
	}
	# Per-actor animation presentation cost.
	var enemy_advance_no_overlay: Array = []
	var enemy_advance_overlay: Array = []
	for rec_v in enemies:
		var rec: Dictionary = rec_v as Dictionary
		if not bool(rec.get("alive", false)):
			continue
		var actor: Node3D = rec.get("actor", null) as Node3D
		if actor == null or not is_instance_valid(actor):
			continue
		var t0: int = Time.get_ticks_usec()
		for i in range(30):
			actor.call("advance", FRAME_DT, false)
		enemy_advance_no_overlay.append(float(Time.get_ticks_usec() - t0) / 1000.0 / 30.0)
		var t1: int = Time.get_ticks_usec()
		for i in range(30):
			actor.call("advance", FRAME_DT, true)
		enemy_advance_overlay.append(float(Time.get_ticks_usec() - t1) / 1000.0 / 30.0)
	out["enemy_actor_advance"] = {
		"count": enemy_advance_no_overlay.size(),
		"no_overlay_avg_ms_per_actor": snappedf(_mean(enemy_advance_no_overlay), 0.004),
		"no_overlay_total_all_ms": snappedf(_mean(enemy_advance_no_overlay) * float(enemy_advance_no_overlay.size()), 0.004),
		"overlay_avg_ms_per_actor": snappedf(_mean(enemy_advance_overlay), 0.004),
		"overlay_total_8_ms": snappedf(_mean(enemy_advance_overlay) * 8.0, 0.004),
	}
	var amb_adv: Array = []
	if ambient != null:
		for rec_v in (ambient.get("_actors") as Array):
			var rec2: Dictionary = rec_v as Dictionary
			var actor2: Node3D = rec2.get("actor", null) as Node3D
			if actor2 == null or not is_instance_valid(actor2):
				continue
			var t2: int = Time.get_ticks_usec()
			for i in range(30):
				actor2.call("advance", FRAME_DT, false)
			amb_adv.append(float(Time.get_ticks_usec() - t2) / 1000.0 / 30.0)
	out["ambient_actor_advance"] = {
		"count": amb_adv.size(),
		"avg_ms_per_actor_at_full_rate": snappedf(_mean(amb_adv), 0.004),
		"total_all_at_full_rate_ms": snappedf(_mean(amb_adv) * float(amb_adv.size()), 0.004),
		"total_all_at_20hz_ms": snappedf(_mean(amb_adv) * float(amb_adv.size()) / 3.0, 0.004),
	}
	# Node transform update micro-cost: 128 node transforms vs 128 MultiMesh transforms.
	out["transform_update_micro"] = _transform_update_micro()
	_report["results"]["cpu"] = out
	print("PERF_SPIKE_CPU total=%.3f player=%.3f enemy_update=%.3f ambient=%.3f fx=%.3f hud_adv=%.3f hud_refresh=%.3f" % [
		float(out["advance_total_240f"]["avg_ms"]),
		float(out["subsystems"]["player_step"]["avg_ms"]),
		float(out["subsystems"]["enemy_update_all"]["avg_ms"]),
		float(out["subsystems"]["ambient_advance"]["avg_ms"]),
		float(out["subsystems"]["fx_advance"]["avg_ms"]),
		float(out["subsystems"]["hud_advance"]["avg_ms"]),
		float(out["subsystems"]["hud_refresh"]["avg_ms"]),
	])
	await _free_mission(m)


func _transform_update_micro() -> Dictionary:
	var n: int = 128
	var holder: Node3D = Node3D.new()
	get_root().add_child(holder)
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = 0.01
	mesh.bottom_radius = 0.01
	mesh.height = 1.0
	mesh.radial_segments = 4
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var nodes: Array = []
	for i in range(n):
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		holder.add_child(mi)
		nodes.append(mi)
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = n
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mmi)
	var dummy: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -10.0))
	var t0: int = Time.get_ticks_usec()
	for frame in range(120):
		for i in range(n):
			var pos: Vector3 = Vector3(float(i % 16), 0.0, -float(i) * 0.5)
			dummy.origin = pos
			(nodes[i] as MeshInstance3D).global_transform = dummy
	var node_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0 / 120.0
	var t1: int = Time.get_ticks_usec()
	for frame2 in range(120):
		for i in range(n):
			var pos2: Vector3 = Vector3(float(i % 16), 0.0, -float(i) * 0.5)
			dummy.origin = pos2
			mm.set_instance_transform(i, dummy)
	var mm_ms: float = float(Time.get_ticks_usec() - t1) / 1000.0 / 120.0
	# Pure rules/array projectile integration loop (256 active projectiles).
	var pos_arr: PackedVector3Array = PackedVector3Array()
	var vel_arr: PackedVector3Array = PackedVector3Array()
	pos_arr.resize(256)
	vel_arr.resize(256)
	for i in range(256):
		pos_arr[i] = Vector3(float(i % 16), 1.0, -float(i) * 2.0)
		vel_arr[i] = Vector3(0.2, 0.1, -80.0)
	var t2: int = Time.get_ticks_usec()
	for frame3 in range(120):
		for i in range(256):
			pos_arr[i] = pos_arr[i] + vel_arr[i] * FRAME_DT
	var sim_ms: float = float(Time.get_ticks_usec() - t2) / 1000.0 / 120.0
	holder.queue_free()
	return {
		"128_node_transform_update_ms": snappedf(node_ms, 0.004),
		"128_multimesh_set_transform_ms": snappedf(mm_ms, 0.004),
		"256_projectile_integrate_ms": snappedf(sim_ms, 0.004),
	}

func _camera_for(m: Node) -> Camera3D:
	var player: Node = m.get("player") as Node
	if player == null:
		return null
	return player.get("camera") as Camera3D


func _in_frustum(cam: Camera3D, pos: Vector3) -> bool:
	if cam == null:
		return true
	if cam.is_position_behind(pos):
		return false
	return cam.is_position_in_frustum(pos)


func _extra_spot(m: Node, idx: int, total: int) -> Dictionary:
	var player: Node = m.get("player") as Node
	var field: WW1TerrainField = m.get("field") as WW1TerrainField
	var ppos: Vector3 = player.position
	var radii: Array = [11.0, 19.0, 27.0, 40.0, 54.0, 67.0, 82.0, 99.0, 118.0, 142.0]
	var radius: float = float(radii[idx % radii.size()])
	var ang: float = deg_to_rad(fposmod(float(idx) * 137.508 + float(total) * 0.7, 360.0))
	var x: float = clampf(ppos.x + cos(ang) * radius, -124.0, 124.0)
	var z: float = clampf(ppos.z + sin(ang) * radius, -156.0, 156.0)
	var feet: Vector3 = Vector3(x, field.ground_height(x, z), z)
	var is_friend: bool = idx % 2 == 0
	var side: String = str(m.get("player_side")) if is_friend else str(m.get("enemy_side"))
	var folder: String = "british" if side == "british_commonwealth" else "german"
	var weapon: String = "smle_no1_mk3" if side == "british_commonwealth" else "gewehr_98"
	var lod: int = 1 if radius <= 35.0 else 2
	var to_center: Vector2 = Vector2(0.0 - x, 0.0 - z)
	var yaw: float = rad_to_deg(atan2(-to_center.x, -to_center.y)) if to_center.length() > 0.1 else 0.0
	return {
		"side": side, "folder": folder, "weapon": weapon,
		"pos": feet, "yaw": yaw, "lod": lod,
	}


func _spawn_ambient_extras(m: Node, total_target: int, added: Array) -> void:
	var ambient: Node = m.get("ambient") as Node
	if ambient == null:
		return
	var actors: Array = ambient.get("_actors") as Array
	var guard: int = 0
	while actors.size() < total_target and guard < 256:
		guard += 1
		var idx: int = actors.size()
		var sp: Dictionary = _extra_spot(m, idx, total_target)
		var rec_v: Variant = ambient.call(
			"_spawn_actor", str(sp["side"]), str(sp["folder"]), str(sp["weapon"]),
			sp["pos"] as Vector3, float(sp["yaw"]), int(sp["lod"])
		)
		if rec_v is Dictionary and not (rec_v as Dictionary).is_empty():
			added.append(rec_v)


func _apply_actor_policy(m: Node, mode: String, delta: float, state: Dictionary) -> Dictionary:
	var ambient: Node = m.get("ambient") as Node
	if ambient == null:
		return state
	var player: Node = m.get("player") as Node
	var ppos: Vector3 = player.position
	var cam: Camera3D = _camera_for(m)
	var actors: Array = ambient.get("_actors") as Array
	var visible_count: int = 0
	var tiers: Dictionary = {"near": 0, "mid": 0, "hidden": 0}
	for rec_v in actors:
		var rec: Dictionary = rec_v as Dictionary
		var actor: Node3D = rec.get("actor", null) as Node3D
		if actor == null or not is_instance_valid(actor):
			continue
		var pos: Vector3 = actuator_pos(rec, actor)
		var dist: float = pos.distance_to(ppos)
		var in_view: bool = _in_frustum(cam, pos + Vector3(0.0, 1.1, 0.0))
		if mode == "frustum_only":
			actor.visible = in_view
			if in_view:
				visible_count += 1
			continue
		if mode == "frustum_95":
			var vis: bool = in_view and dist <= 95.0
			actor.visible = vis
			if vis:
				visible_count += 1
			continue
		# tiered presentation manager: near full rate, mid reduced rate + LOD2,
		# far/off-screen hidden. Ambient state machine is frozen by caller.
		var aid: int = actor.get_instance_id()
		var entry: Dictionary = state.get(aid, {}) as Dictionary
		if entry.is_empty():
			entry = {"acc": 0.0, "tier": "", "lod": int(rec.get("lod", 2)), "shown": false}
			state[aid] = entry
		if not in_view or dist > 95.0:
			if bool(entry.get("shown", false)):
				actor.visible = false
				entry["shown"] = false
			entry["tier"] = "hidden"
			tiers["hidden"] = int(tiers["hidden"]) + 1
			continue
		var tier: String = "near" if dist <= 28.0 else "mid"
		tiers[tier] = int(tiers[tier]) + 1
		if not bool(entry.get("shown", false)):
			actor.visible = true
			entry["shown"] = true
		var want_lod: int = 1 if tier == "near" else 2
		if int(entry.get("lod", -1)) != want_lod:
			actor.call("set_lod", want_lod)
			entry["lod"] = want_lod
		entry["tier"] = tier
		var interval: float = 0.05 if tier == "near" else 0.10
		entry["acc"] = float(entry.get("acc", 0.0)) + delta
		if float(entry["acc"]) >= interval:
			actor.call("advance", float(entry["acc"]), false)
			entry["acc"] = 0.0
		visible_count += 1
	return {"visible": visible_count, "tiers": tiers}


func actuator_pos(rec: Dictionary, actor: Node3D) -> Vector3:
	var p_v: Variant = rec.get("pos", null)
	if p_v is Vector3:
		return p_v as Vector3
	return actor.position


func _measure_scaling_variant(m: Node, station: String, frames: int, warmup: int, policy: String) -> Dictionary:
	var ambient: Node = m.get("ambient") as Node
	if ambient == null:
		return {}
	ambient.set("_initialized", policy != "tiered")
	var state: Dictionary = {}
	var times: Array = []
	var advances: Array = []
	var draws: Array = []
	var prims: Array = []
	var last_usec: int = 0
	var tier_sample: Dictionary = {}
	var visible_sample: int = 0
	for i in range(warmup + frames):
		_drive_station(m, station, i)
		var a0: int = Time.get_ticks_usec()
		m.advance(FRAME_DT)
		if policy == "tiered":
			var res: Dictionary = _apply_actor_policy(m, policy, FRAME_DT, state)
			tier_sample = res.get("tiers", {}) as Dictionary
			visible_sample = int(res.get("visible", 0))
		elif policy != "production":
			var res2: Dictionary = _apply_actor_policy(m, policy, FRAME_DT, state)
			visible_sample = int(res2.get("visible", 0))
		if policy == "production":
			visible_sample = 0
			for rec_v in (ambient.get("_actors") as Array):
				var a_v: Variant = (rec_v as Dictionary).get("actor", null)
				if a_v is Node3D and is_instance_valid(a_v as Node) and (a_v as Node3D).visible:
					visible_sample += 1
		advances.append(float(Time.get_ticks_usec() - a0) / 1000.0)
		await RenderingServer.frame_post_draw
		var now: int = Time.get_ticks_usec()
		if i >= warmup:
			times.append(float(now - last_usec) / 1000.0)
			draws.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
			prims.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)))
		last_usec = now
	var live_adv: Array = advances.slice(warmup)
	var stats: Dictionary = _frame_stats(times)
	stats["advance_ms_avg"] = snappedf(_mean(live_adv), 0.001)
	stats["draw_calls_avg"] = snappedf(_mean(draws), 0.1)
	stats["draw_calls_max"] = int(_max(draws))
	stats["primitives_avg"] = int(round(_mean(prims)))
	stats["primitives_max"] = int(_max(prims))
	stats["visible_actors"] = visible_sample
	stats["tiers"] = tier_sample
	stats["actors_total"] = (ambient.get("_actors") as Array).size()
	stats["active_nodes"] = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	stats["render_only"] = await _measure_render_only(m, 60, 12)
	return stats


func _run_scaling() -> void:
	var m: Node = await _spawn_mission("ww1_over_the_top", "british_commonwealth")
	if m == null or bool(m.get("load_failed")):
		return
	await _setup_station(m, "nml_ambient_bench")
	var out: Dictionary = {"curve": {}, "lod_forced": {}, "impostor": {}}
	var added: Array = []
	var targets: Array = [12, 24, 36, 48, 60]
	for target_v in targets:
		var target: int = int(target_v)
		_spawn_ambient_extras(m, target, added)
		var key: String = "actors_%d" % (m.get("ambient") as Node).get("_actors").size()
		var entry: Dictionary = {}
		entry["production"] = await _measure_scaling_variant(m, "nml_ambient_bench", 90, 20, "production")
		entry["frustum_only"] = await _measure_scaling_variant(m, "nml_ambient_bench", 90, 15, "frustum_only")
		entry["frustum_95"] = await _measure_scaling_variant(m, "nml_ambient_bench", 90, 15, "frustum_95")
		entry["tiered"] = await _measure_scaling_variant(m, "nml_ambient_bench", 90, 20, "tiered")
		out["curve"][key] = entry
		print("PERF_SPIKE_SCALING %s prod=%.3f cull95=%.3f tiered=%.3f adv_prod=%.3f adv_tiered=%.3f draws_prod=%.0f draws_tiered=%.0f" % [
			key, float((entry["production"] as Dictionary)["avg_ms"]),
			float((entry["frustum_95"] as Dictionary)["avg_ms"]),
			float((entry["tiered"] as Dictionary)["avg_ms"]),
			float((entry["production"] as Dictionary)["advance_ms_avg"]),
			float((entry["tiered"] as Dictionary)["advance_ms_avg"]),
			float((entry["production"] as Dictionary)["draw_calls_avg"]),
			float((entry["tiered"] as Dictionary)["draw_calls_avg"]),
		])
	# Restore production ambient state for frozen render-only experiments.
	var ambient: Node = m.get("ambient") as Node
	ambient.set("_initialized", true)
	var all_recs: Array = ambient.get("_actors") as Array
	# 1) Force all ambient actors visible (no culling) vs hidden vs 60 impostors.
	for rec_v in all_recs:
		var actor: Node3D = (rec_v as Dictionary).get("actor", null) as Node3D
		if actor != null and is_instance_valid(actor):
			actor.visible = true
	out["impostor"]["all_visible_60"] = await _measure_render_only(m, 60, 15)
	var imp_root: Node3D = Node3D.new()
	imp_root.name = "ImpostorBench"
	m.add_child(imp_root)
	var imp_mesh: QuadMesh = QuadMesh.new()
	imp_mesh.size = Vector2(0.72, 1.72)
	var imp_mat: StandardMaterial3D = StandardMaterial3D.new()
	imp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	imp_mat.albedo_color = Color(0.20, 0.19, 0.16, 1.0)
	imp_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	imp_mat.billboard_keep_scale = true
	imp_mat.disable_receive_shadows = true
	imp_mesh.material = imp_mat
	var imp_mm: MultiMesh = MultiMesh.new()
	imp_mm.transform_format = MultiMesh.TRANSFORM_3D
	imp_mm.mesh = imp_mesh
	imp_mm.instance_count = all_recs.size()
	var ppos: Vector3 = (m.get("player") as Node).position
	for i in range(all_recs.size()):
		var rec: Dictionary = all_recs[i] as Dictionary
		var actor2: Node3D = rec.get("actor", null) as Node3D
		var base_pos: Vector3 = actor2.position if actor2 != null and is_instance_valid(actor2) else ppos
		imp_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, base_pos + Vector3(0.0, 0.9, 0.0)))
		rec["_bench_visible"] = actor2.visible if actor2 != null and is_instance_valid(actor2) else false
		if actor2 != null and is_instance_valid(actor2):
			actor2.visible = false
	var imp_mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	imp_mmi.multimesh = imp_mm
	imp_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	imp_root.add_child(imp_mmi)
	out["impostor"]["impostors_60"] = await _measure_render_only(m, 60, 15)
	out["impostor"]["impostors_60_inventory"] = _classify_nodes(m, m)
	imp_mmi.visible = false
	out["impostor"]["all_hidden_60"] = await _measure_render_only(m, 60, 15)
	imp_root.queue_free()
	for rec_v in all_recs:
		var rec2: Dictionary = rec_v as Dictionary
		var actor3: Node3D = rec2.get("actor", null) as Node3D
		if actor3 != null and is_instance_valid(actor3) and rec2.has("_bench_visible"):
			actor3.visible = bool(rec2["_bench_visible"])
	# 2) LOD cost for a fixed in-view lineup of 8 actors at ~18-27 m in front.
	var lidx: int = 0
	while (ambient.get("_actors") as Array).size() < 12 + targets[-1] + 8 and lidx < 32:
		lidx += 1
		var index: int = (ambient.get("_actors") as Array).size()
		var spot_radius: float = 16.0 + float(index % 4) * 3.2
		var side_x: float = -1.0 if (index % 2) == 0 else 1.0
		var cam_base: Vector3 = ppos
		var fx: float = cam_base.x + side_x * (0.8 + float(index % 3) * 0.5)
		var fz: float = cam_base.z - spot_radius
		var field: WW1TerrainField = m.get("field") as WW1TerrainField
		var feet: Vector3 = Vector3(fx, field.ground_height(fx, fz), fz)
		var folder: String = "british" if (index % 2) == 0 else "german"
		var side: String = "british_commonwealth" if folder == "british" else "german_empire"
		var weapon: String = "smle_no1_mk3" if folder == "british" else "gewehr_98"
		ambient.call("_spawn_actor", side, folder, weapon, feet, 180.0, 2)
	var all2: Array = ambient.get("_actors") as Array
	var line_recs: Array = []
	for i in range(all2.size() - 8, all2.size()):
		if i >= 0:
			line_recs.append(all2[i])
	for rec_v in all2:
		var a: Node3D = (rec_v as Dictionary).get("actor", null) as Node3D
		if a != null and is_instance_valid(a):
			a.visible = false
	for rec_v in line_recs:
		var a2: Node3D = (rec_v as Dictionary).get("actor", null) as Node3D
		if a2 != null and is_instance_valid(a2):
			a2.visible = true
	out["lod_forced"]["line_count"] = line_recs.size()
	out["lod_forced"]["lod0"] = {}
	out["lod_forced"]["lod1"] = {}
	out["lod_forced"]["lod2"] = {}
	out["lod_forced"]["hidden"] = {}
	for lod_v in [0, 1, 2]:
		var lod: int = int(lod_v)
		for rec_v in line_recs:
			var a3: Node3D = (rec_v as Dictionary).get("actor", null) as Node3D
			if a3 != null and is_instance_valid(a3):
				a3.call("set_lod", lod)
		await process_frame
		out["lod_forced"]["lod%d" % lod] = await _measure_render_only(m, 75, 12)
	for rec_v in line_recs:
		var a4: Node3D = (rec_v as Dictionary).get("actor", null) as Node3D
		if a4 != null and is_instance_valid(a4):
			a4.visible = false
	out["lod_forced"]["hidden"] = await _measure_render_only(m, 75, 12)
	_report["results"]["scaling"] = out
	await _free_mission(m)


func _build_chunked_kit(world: Node, cell_x: float, cell_z: float) -> Node3D:
	var kit_root: Node3D = world.get("kit_root") as Node3D
	var kit_layout: Dictionary = world.get("kit_layout") as Dictionary
	var instances: Array = kit_layout.get("instances", []) as Array
	var grouped_idx: Dictionary = {}
	for i in range(instances.size()):
		var inst: Dictionary = instances[i] as Dictionary
		var mid: String = str(inst["m"])
		if not grouped_idx.has(mid):
			grouped_idx[mid] = []
		(grouped_idx[mid] as Array).append(i)
	var module_ids: Array = grouped_idx.keys()
	module_ids.sort()
	var mm_by_name: Dictionary = {}
	for child in kit_root.get_children():
		if child is MultiMeshInstance3D:
			mm_by_name[str(child.name)] = child
	var chunk_root: Node3D = Node3D.new()
	chunk_root.name = "KitChunkedBench"
	world.add_child(chunk_root)
	for mid_v in module_ids:
		var mid: String = str(mid_v)
		var orig_v: Variant = mm_by_name.get("Kit_" + mid, null)
		if not (orig_v is MultiMeshInstance3D):
			continue
		var orig: MultiMeshInstance3D = orig_v as MultiMeshInstance3D
		var orig_mm: MultiMesh = orig.multimesh
		var cells: Dictionary = {}
		var idxs: Array = grouped_idx[mid] as Array
		for j in range(idxs.size()):
			var xf: Transform3D = orig_mm.get_instance_transform(j)
			var ox: float = xf.origin.x
			var oz: float = xf.origin.z
			var ci: int = int(floor((ox + 128.0) / cell_x))
			var cj: int = int(floor((oz + 160.0) / cell_z))
			var key: String = "%d_%d" % [ci, cj]
			if not cells.has(key):
				cells[key] = []
			(cells[key] as Array).append(xf)
		for key_v in cells.keys():
			var xfs: Array = cells[key_v] as Array
			var mm: MultiMesh = MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = orig_mm.mesh
			mm.instance_count = xfs.size()
			var min_p: Vector3 = Vector3(1e9, 1e9, 1e9)
			var max_p: Vector3 = Vector3(-1e9, -1e9, -1e9)
			for k in range(xfs.size()):
				var xf2: Transform3D = xfs[k] as Transform3D
				mm.set_instance_transform(k, xf2)
				min_p = min_p.min(xf2.origin)
				max_p = max_p.max(xf2.origin)
			var ext: Vector3 = Vector3(3.5, 2.5, 3.5)
			mm.custom_aabb = AABB(min_p - ext, (max_p - min_p) + ext * 2.0)
			var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
			mmi.name = "Chunk_%s_%s" % [mid, str(key_v)]
			mmi.multimesh = mm
			mmi.cast_shadow = orig.cast_shadow
			mmi.set_meta("cell_center", (min_p + max_p) * 0.5)
			chunk_root.add_child(mmi)
	return chunk_root


func _set_chunk_shadow_radius(root: Node3D, cam_pos: Vector3, radius: float) -> void:
	for child in root.get_children():
		if child is MultiMeshInstance3D:
			var mmi: MultiMeshInstance3D = child as MultiMeshInstance3D
			var cc: Vector3 = mmi.get_meta("cell_center", Vector3.ZERO) as Vector3
			if cc.distance_to(cam_pos) > radius:
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _run_chunking() -> void:
	var m: Node = await _spawn_mission("ww1_over_the_top", "british_commonwealth")
	if m == null or bool(m.get("load_failed")):
		return
	await _setup_station(m, "nml_ambient_bench")
	var world: Node = m.get("world") as Node
	var kit_root: Node3D = world.get("kit_root") as Node3D
	var out: Dictionary = {"views": {}}
	var cam: Camera3D = _camera_for(m)
	var views: Array = [
		{"name": "nml_ambient", "x": 4.0, "z": 30.0, "yaw": 0.0, "pitch": 2.0},
		{"name": "spawn_trench", "x": -18.0583, "z": 89.18, "yaw": 90.0, "pitch": 0.0},
		{"name": "strongpoint", "x": -53.06, "z": -96.88, "yaw": 0.0, "pitch": 0.0},
	]
	for view_v in views:
		var view: Dictionary = view_v as Dictionary
		var vname: String = str(view["name"])
		_teleport(m, float(view["x"]), float(view["z"]), Vector3.INF, float(view["yaw"]), float(view["pitch"]))
		var vrec: Dictionary = {}
		vrec["base"] = await _measure_render_only(m, 90, 15)
		vrec["base_inventory"] = _classify_nodes(m, m)
		# Automatic engine frustum culling evidence for terrain chunks.
		var tcs: Array = world.get("terrain_chunks") as Array
		var tfrustum: int = 0
		for tc_v in tcs:
			var mi: MeshInstance3D = tc_v as MeshInstance3D
			if mi != null and is_instance_valid(mi):
				var aabb: AABB = mi.get_aabb()
				var center: Vector3 = mi.global_transform * (aabb.position + aabb.size * 0.5)
				if _in_frustum(_camera_for(m), center):
					tfrustum += 1
		vrec["terrain_chunks_in_frustum_approx"] = tfrustum
		vrec["terrain_chunks_total"] = tcs.size()
		kit_root.visible = false
		vrec["kit_hidden"] = await _measure_render_only(m, 75, 12)
		kit_root.visible = true
		var sizes: Array = [[128.0, 160.0, "chunk_128x160"], [64.0, 64.0, "chunk_64x64"]]
		for size_v in sizes:
			var size: Array = size_v as Array
			var croot: Node3D = _build_chunked_kit(world, float(size[0]), float(size[1]))
			kit_root.visible = false
			var crec: Dictionary = await _measure_render_only(m, 90, 15)
			crec["inventory"] = _classify_nodes(m, m)
			crec["chunk_layers"] = croot.get_child_count()
			vrec[str(size[2])] = crec
			# Shadow-radius variant on 64 m chunks.
			if str(size[2]) == "chunk_64x64":
				var cam_pos: Vector3 = (_camera_for(m)).global_position
				_set_chunk_shadow_radius(croot, cam_pos, 60.0)
				vrec["chunk_64_shadow60"] = await _measure_render_only(m, 75, 12)
			croot.queue_free()
			for i in range(3):
				await process_frame
			kit_root.visible = true
		out["views"][vname] = vrec
		print("PERF_SPIKE_CHUNK %s base=%.3f kit_hidden=%.3f c128=%.3f c64=%.3f base_draws=%.0f c64_draws=%.0f" % [
			vname, float((vrec["base"] as Dictionary)["avg_ms"]),
			float((vrec["kit_hidden"] as Dictionary)["avg_ms"]),
			float((vrec["chunk_128x160"] as Dictionary)["avg_ms"]),
			float((vrec["chunk_64x64"] as Dictionary)["avg_ms"]),
			float((vrec["base"] as Dictionary)["draw_calls_avg"]),
			float((vrec["chunk_64x64"] as Dictionary)["draw_calls_avg"]),
		])
	_report["results"]["chunking"] = out
	await _free_mission(m)


func _run_fx() -> void:
	var m: Node = await _spawn_mission("ww1_over_the_top", "british_commonwealth")
	if m == null or bool(m.get("load_failed")):
		return
	await _setup_station(m, "assault_barrage_nml")
	var fx: Node = m.get("fx") as Node
	var out: Dictionary = {}
	fx.call("clear_all")
	var player: Node = m.get("player") as Node
	var cam: Camera3D = _camera_for(m)
	var eye: Vector3 = cam.global_position
	var basis: Basis = cam.global_transform.basis
	var fwd: Vector3 = -basis.z
	var right: Vector3 = basis.x
	var up: Vector3 = basis.y
	for i in range(128):
		var col_idx: int = i % 16
		var row: int = i / 16
		var pos: Vector3 = eye + fwd * (6.0 + float(col_idx) * 1.15) + right * (float(row - 4) * 1.6) + up * (0.2 + float((i * 7) % 5) * 0.35)
		fx.call("spawn_puff", pos, Color(0.42, 0.38, 0.32), 0.35, 1.4 + 0.12 * float(i % 6), 3.5, Vector3(0.0, 0.5, 0.0), 0.55)
	for i in range(24):
		var a: Vector3 = eye + fwd * (12.0 + float(i) * 1.3) + right * (float(i % 7 - 3) * 1.8) + up * (0.4 + float(i % 5) * 0.45)
		var b: Vector3 = a + fwd * 3.0 + right * (float(i % 3 - 1) * 0.3)
		fx.call("spawn_tracer", a, b)
	for i in range(8):
		var fp: Vector3 = eye + fwd * (9.0 + float(i) * 2.1) + right * (float(i % 4 - 2) * 1.4) + up * 0.4
		fx.call("spawn_muzzle", fp, 1.0 + float(i % 3) * 0.5)
	fx.call("advance", 0.02)
	out["pools_active"] = fx.call("active_counts")
	out["baseline_128p_24t_8f"] = await _measure_render_only(m, 90, 15)
	# Isolate each FX category.
	var puffs: Array = fx.get("_puffs") as Array
	var tracers: Array = fx.get("_tracers") as Array
	var flashes: Array = fx.get("_flashes") as Array
	for e_v in puffs:
		var n: Node3D = (e_v as Dictionary)["node"] as Node3D
		if n != null and bool((e_v as Dictionary)["active"]):
			n.visible = false
	out["no_puffs"] = await _measure_render_only(m, 75, 12)
	for e_v in puffs:
		var e: Dictionary = e_v as Dictionary
		var n2: Node3D = e["node"] as Node3D
		if n2 != null:
			n2.visible = bool(e["active"])
	for e_v in tracers:
		var e2: Dictionary = e_v as Dictionary
		var n3: Node3D = e2["node"] as Node3D
		if n3 != null and bool(e2["active"]):
			n3.visible = false
	out["no_tracers"] = await _measure_render_only(m, 75, 12)
	for e_v in tracers:
		var e3: Dictionary = e_v as Dictionary
		var n4: Node3D = e3["node"] as Node3D
		if n4 != null:
			n4.visible = bool(e3["active"])
	for e_v in flashes:
		var e4: Dictionary = e_v as Dictionary
		var fm: Node3D = e4["mesh"] as Node3D
		var fl: Node3D = e4["light"] as Node3D
		if fm != null:
			fm.visible = false
		if fl != null:
			fl.visible = false
	out["no_flashes_lights"] = await _measure_render_only(m, 75, 12)
	for e_v in flashes:
		var e5: Dictionary = e_v as Dictionary
		var fm2: Node3D = e5["mesh"] as Node3D
		var fl2: Node3D = e5["light"] as Node3D
		if fm2 != null:
			fm2.visible = bool(e5["active"])
		if fl2 != null:
			fl2.visible = bool(e5["active"])
	fx.visible = false
	out["all_fx_hidden"] = await _measure_render_only(m, 75, 12)
	fx.visible = true
	for e_v in flashes:
		var e10: Dictionary = e_v as Dictionary
		var fl10: Node3D = e10["light"] as Node3D
		if fl10 != null:
			fl10.visible = false
	out["no_flash_lights"] = await _measure_render_only(m, 75, 12)
	for e_v in flashes:
		var e11: Dictionary = e_v as Dictionary
		var fl11: Node3D = e11["light"] as Node3D
		if fl11 != null:
			fl11.visible = bool(e11["active"])
	for e_v in flashes:
		var e12: Dictionary = e_v as Dictionary
		var fm12: Node3D = e12["mesh"] as Node3D
		if fm12 != null:
			fm12.visible = false
	out["no_flash_meshes"] = await _measure_render_only(m, 75, 12)
	for e_v in flashes:
		var e13: Dictionary = e_v as Dictionary
		var fm13: Node3D = e13["mesh"] as Node3D
		if fm13 != null:
			fm13.visible = bool(e13["active"])
	# Shared-material puffs (same 128 nodes, one material resource).
	var saved_mats: Array = []
	var shared_mat: StandardMaterial3D = StandardMaterial3D.new()
	shared_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shared_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shared_mat.albedo_texture = fx.get("_puff_tex") as Texture2D
	shared_mat.albedo_color = Color(0.42, 0.38, 0.32, 0.32)
	shared_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	shared_mat.billboard_keep_scale = true
	shared_mat.disable_receive_shadows = true
	for e_v in puffs:
		var e6: Dictionary = e_v as Dictionary
		var n5: MeshInstance3D = e6["node"] as MeshInstance3D
		if n5 != null:
			saved_mats.append([n5, n5.material_override])
			n5.material_override = shared_mat
	out["puffs_shared_material"] = await _measure_render_only(m, 75, 12)
	for pair_v in saved_mats:
		var pair: Array = pair_v as Array
		if is_instance_valid(pair[0]):
			(pair[0] as MeshInstance3D).material_override = pair[1] as Material
	# MultiMesh puffs (128 instances, 1 draw; fixed alpha, no per-instance anim).
	var puff_root: Node3D = Node3D.new()
	puff_root.name = "FxBench"
	m.add_child(puff_root)
	var puff_mm: MultiMesh = MultiMesh.new()
	puff_mm.transform_format = MultiMesh.TRANSFORM_3D
	var qm: QuadMesh = QuadMesh.new()
	qm.size = Vector2(1.0, 1.0)
	qm.material = shared_mat
	puff_mm.mesh = qm
	puff_mm.instance_count = puffs.size()
	var pidx: int = 0
	for e_v in puffs:
		var e7: Dictionary = e_v as Dictionary
		var n6: MeshInstance3D = e7["node"] as MeshInstance3D
		if n6 == null or not is_instance_valid(n6) or not bool(e7["active"]):
			continue
		if pidx >= puffs.size():
			break
		var sc: Vector3 = n6.scale
		puff_mm.set_instance_transform(pidx, Transform3D(Basis.IDENTITY.scaled(sc), n6.position))
		n6.visible = false
		pidx += 1
	puff_mm.instance_count = pidx
	var puff_mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	puff_mmi.multimesh = puff_mm
	puff_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	puff_root.add_child(puff_mmi)
	out["puffs_multimesh_shared"] = await _measure_render_only(m, 75, 12)
	out["puffs_multimesh_shared_inventory"] = _classify_nodes(m, m)
	puff_mmi.visible = false
	for e_v in puffs:
		var e8: Dictionary = e_v as Dictionary
		var n7: Node3D = e8["node"] as Node3D
		if n7 != null:
			n7.visible = bool(e8["active"])
	# Tracer pooling: N individual MeshInstance3D vs one MultiMesh, shared mesh/material.
	for e_v in tracers:
		var e9: Dictionary = e_v as Dictionary
		var n8: Node3D = e9["node"] as Node3D
		if n8 != null:
			n8.visible = false
	var tracer_mesh: CylinderMesh = fx.get("_tracer_mesh") as CylinderMesh
	var tracer_mat: StandardMaterial3D = fx.get("_tracer_mat") as StandardMaterial3D
	var tracer_root: Node3D = Node3D.new()
	tracer_root.name = "TracerBench"
	m.add_child(tracer_root)
	for count_v in [24, 64, 128]:
		var count: int = int(count_v)
		var created: Array = []
		for i in range(count):
			var mi: MeshInstance3D = MeshInstance3D.new()
			mi.mesh = tracer_mesh
			mi.material_override = tracer_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var a2: Vector3 = eye + fwd * (8.0 + float(i % 16) * 1.3) + right * (float((i * 3) % 9 - 4) * 1.0) + up * (0.3 + float(i % 7) * 0.25)
			var dir: Vector3 = (fwd + right * 0.1 * float(i % 3 - 1)).normalized()
			var xf: Transform3D = Transform3D(Basis(Quaternion(Vector3.UP, dir)).scaled(Vector3(0.02, 2.4, 0.02)), a2 + dir * 1.2)
			mi.transform = xf
			tracer_root.add_child(mi)
			created.append(mi)
		out["tracers_%d_individual" % count] = await _measure_render_only(m, 60, 12)
		for c_v in created:
			(c_v as Node3D).queue_free()
		for i in range(2):
			await process_frame
	# MultiMesh 128 tracer instances.
	var tmm: MultiMesh = MultiMesh.new()
	tmm.transform_format = MultiMesh.TRANSFORM_3D
	tmm.mesh = tracer_mesh
	tmm.instance_count = 128
	for i in range(128):
		var a3: Vector3 = eye + fwd * (8.0 + float(i % 16) * 1.3) + right * (float((i * 3) % 9 - 4) * 1.0) + up * (0.3 + float(i % 7) * 0.25)
		var dir2: Vector3 = (fwd + right * 0.1 * float(i % 3 - 1)).normalized()
		tmm.set_instance_transform(i, Transform3D(Basis(Quaternion(Vector3.UP, dir2)).scaled(Vector3(0.02, 2.4, 0.02)), a3 + dir2 * 1.2))
	var tmmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	tmmi.multimesh = tmm
	tmmi.material_override = tracer_mat
	tmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tmm_host: Node3D = Node3D.new()
	tmm_host.name = "TracerMmBench"
	m.add_child(tmm_host)
	tmm_host.add_child(tmmi)
	out["tracers_128_multimesh"] = await _measure_render_only(m, 60, 12)
	out["tracers_128_multimesh_inventory"] = _classify_nodes(m, m)
	# Spawn call CPU costs.
	out["spawn_cpu_us"] = {
		"spawn_puff": snappedf(float(_time_direct(200, func() -> void: fx.call("spawn_puff", eye + fwd * 5.0, Color(0.4, 0.38, 0.32), 0.2, 1.0, 1.0, Vector3.ZERO, 0.5))["avg_ms"]) * 1000.0, 0.1),
		"spawn_tracer": snappedf(float(_time_direct(200, func() -> void: fx.call("spawn_tracer", eye + fwd * 5.0, eye + fwd * 8.0))["avg_ms"]) * 1000.0, 0.1),
		"spawn_muzzle": snappedf(float(_time_direct(200, func() -> void: fx.call("spawn_muzzle", eye + fwd * 5.0, 1.0))["avg_ms"]) * 1000.0, 0.1),
	}
	_report["results"]["fx"] = out
	tracer_root.queue_free()
	tmm_host.queue_free()
	puff_root.queue_free()
	await _free_mission(m)


func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _run_ui_backdrop() -> void:
	var profiles_v: Variant = _read_json(ERA_PROFILES_PATH)
	if not (profiles_v is Dictionary):
		_err("era_profiles.json unreadable")
		return
	var profiles: Dictionary = (profiles_v as Dictionary).get("profiles", {}) as Dictionary
	var ww1: Dictionary = profiles.get("ww1", {}) as Dictionary
	var cfg_v: Variant = (ww1.get("map", {}) as Dictionary).get("backdrop", null)
	if not (cfg_v is Dictionary):
		_err("ww1 backdrop config missing")
		return
	var cfg: Dictionary = cfg_v as Dictionary
	var cap_script: Script = load("res://game/src/ui/world_backdrop_capture.gd") as Script
	cap_script.call("clear_cache_for_tests")
	var node_before: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var tex_before: float = float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) / 1048576.0
	var video_before: float = float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / 1048576.0
	var idle_base: Dictionary = await _measure_render_only(null, 45, 8)
	var t_start: int = Time.get_ticks_msec()
	cap_script.call("request_plate", self, "ww1", cfg, "boot")
	var frames: int = 0
	var frame_times: Array = []
	var last_usec: int = Time.get_ticks_usec()
	var done: bool = false
	while Time.get_ticks_msec() - t_start < 30000:
		await RenderingServer.frame_post_draw
		var now: int = Time.get_ticks_usec()
		frame_times.append(float(now - last_usec) / 1000.0)
		last_usec = now
		frames += 1
		if bool(cap_script.call("has_plate", "ww1", "boot")) and not bool(cap_script.call("is_capturing", "ww1")):
			done = true
			break
	var wall_ms: int = Time.get_ticks_msec() - t_start
	for i in range(10):
		await RenderingServer.frame_post_draw
	var plate_count: int = 0
	var view_names: Array = []
	for key_v in (cfg.get("views", {}) as Dictionary).keys():
		view_names.append(str(key_v))
		if bool(cap_script.call("has_plate", "ww1", str(key_v))):
			plate_count += 1
	var idle_after: Dictionary = await _measure_render_only(null, 60, 10)
	var tex_after: float = float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) / 1048576.0
	var video_after: float = float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / 1048576.0
	var node_after: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var ft: Dictionary = _frame_stats(frame_times)
	var out: Dictionary = {
		"ok": done,
		"capture_size": cfg.get("capture_size", [1280, 720]),
		"wall_ms": wall_ms,
		"frames": frames,
		"frame_ms_during_capture": ft,
		"plates_captured": plate_count,
		"views": view_names,
		"retained_texture_mem_mb": snappedf(tex_after - tex_before, 0.01),
		"retained_video_mem_mb": snappedf(video_after - video_before, 0.01),
		"nodes_before": node_before,
		"nodes_after": node_after,
		"retained_nodes": node_after - node_before,
		"idle_base": idle_base,
		"idle_after": idle_after,
	}
	_report["results"]["ui_backdrop"] = out
	print("PERF_SPIKE_UI_BACKDROP ok=%s wall_ms=%d frames=%d plates=%d retained_tex_mb=%.2f" % [
		str(done), wall_ms, frames, plate_count, float(out["retained_texture_mem_mb"]),
	])


func _finish() -> void:
	_report["size"] = "%dx%d" % [_width, _height]
	_report["gpu"] = RenderingServer.get_video_adapter_name()
	_report["renderer"] = RenderingServer.get_current_rendering_method()
	_report["godot"] = Engine.get_version_info().get("string", "")
	if _out_path != "":
		var abs_dir: String = _out_path.get_base_dir()
		if abs_dir != "":
			DirAccess.make_dir_recursive_absolute(abs_dir)
		var f: FileAccess = FileAccess.open(_out_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(_report, "  ") + "\n")
			f.close()
	print("PERF_SPIKE_DONE ok=%s errors=%d out=%s" % [str(_report["ok"]), (_report["errors"] as Array).size(), _out_path])
	quit(0 if bool(_report["ok"]) else 1)


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		_err("this probe requires a Forward+ GPU/window; do not run headless")
		_finish()
		return
	_configure_window()
	var mode: String = str(_args.get("mode", "baseline"))
	if mode == "baseline" or mode == "all":
		await _run_baseline()
	if mode == "ablations" or mode == "all":
		await _run_ablations()
	if mode == "cpu" or mode == "all":
		await _run_cpu()
	if mode == "scaling" or mode == "all":
		await _run_scaling()
	if mode == "chunking" or mode == "all":
		await _run_chunking()
	if mode == "fx" or mode == "all":
		await _run_fx()
	if mode == "ui_backdrop" or mode == "all":
		await _run_ui_backdrop()
	if mode == "occlusion" or mode == "all":
		await _run_occlusion()
	_finish()


func _run_occlusion() -> void:
	var m: Node = await _spawn_mission("ww1_over_the_top", "british_commonwealth")
	if m == null or bool(m.get("load_failed")):
		return
	await _setup_station(m, "nml_ambient_bench")
	var out: Dictionary = {}
	out["project_occlusion_culling"] = bool(ProjectSettings.get_setting("rendering/occlusion_culling/use_occlusion_culling", false))
	out["bvh_build_quality"] = str(ProjectSettings.get_setting("rendering/occlusion_culling/bvh_build_quality", "?"))
	out["baseline"] = await _measure_render_only(m, 75, 12)
	# 32 runtime-created occluder boxes behind the camera: measure occluder overhead.
	var occ_root: Node3D = Node3D.new()
	occ_root.name = "OccluderBench"
	m.add_child(occ_root)
	var cam: Camera3D = _camera_for(m)
	var eye: Vector3 = cam.global_position
	var fwd: Vector3 = -cam.global_transform.basis.z
	var right: Vector3 = cam.global_transform.basis.x
	var behind: Array = []
	for i in range(32):
		var oi: OccluderInstance3D = OccluderInstance3D.new()
		var box: BoxOccluder3D = BoxOccluder3D.new()
		box.size = Vector3(3.0, 2.5, 0.5)
		oi.occluder = box
		oi.position = eye - fwd * 9.0 + right * (float(i % 8 - 4) * 3.0) + Vector3(0.0, 1.5 * float(i / 8), 0.0)
		occ_root.add_child(oi)
		behind.append(oi)
	out["occluders_32_behind_overhead"] = await _measure_render_only(m, 75, 12)
	# 1 large wall occluder 9 m in front of the camera covering NML view.
	var wall: OccluderInstance3D = OccluderInstance3D.new()
	var wall_box: BoxOccluder3D = BoxOccluder3D.new()
	wall_box.size = Vector3(36.0, 14.0, 0.5)
	wall.occluder = wall_box
	wall.position = eye + fwd * 9.0
	wall.basis = Basis(right.normalized(), Vector3.UP, fwd.normalized())
	occ_root.add_child(wall)
	out["fullscreen_wall_occluder"] = await _measure_render_only(m, 75, 12)
	wall.queue_free()
	# A partial wall at the enemy trench line: blocks behind the enemy parapet.
	var parapet: OccluderInstance3D = OccluderInstance3D.new()
	var pbox: BoxOccluder3D = BoxOccluder3D.new()
	pbox.size = Vector3(60.0, 3.0, 1.0)
	parapet.occluder = pbox
	parapet.position = Vector3(0.0, m.get("field").call("ground_height", 0.0, 80.0) + 1.5, 80.0)
	occ_root.add_child(parapet)
	out["near_parapet_occluder"] = await _measure_render_only(m, 75, 12)
	# Move the wall occluder to actual trench camera view: wall across the bay.
	parapet.queue_free()
	wall = OccluderInstance3D.new()
	var wall_box2: BoxOccluder3D = BoxOccluder3D.new()
	wall_box2.size = Vector3(12.0, 4.0, 0.6)
	wall.occluder = wall_box2
	_teleport(m, -18.0583, 89.18, Vector3.INF, 90.0, 0.0)
	var cam2: Camera3D = _camera_for(m)
	var eye2: Vector3 = cam2.global_position
	var fwd2: Vector3 = -cam2.global_transform.basis.z
	out["trench_base_render_only"] = await _measure_render_only(m, 75, 12)
	wall.position = eye2 + fwd2 * 6.0 + Vector3(0.0, -0.2, 0.0)
	wall.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	occ_root.add_child(wall)
	out["trench_wall_occluder"] = await _measure_render_only(m, 75, 12)
	_report["results"]["occlusion"] = out
	print("PERF_SPIKE_OCCLUSION setting=%s base=%.3f overhead=%.3f fullwall=%.3f parapet=%.3f trench_base=%.3f trench_wall=%.3f" % [
		str(out["project_occlusion_culling"]), float((out["baseline"] as Dictionary)["avg_ms"]),
		float((out["occluders_32_behind_overhead"] as Dictionary)["avg_ms"]),
		float((out["fullscreen_wall_occluder"] as Dictionary)["avg_ms"]),
		float((out["near_parapet_occluder"] as Dictionary)["avg_ms"]),
		float((out["trench_base_render_only"] as Dictionary)["avg_ms"]),
		float((out["trench_wall_occluder"] as Dictionary)["avg_ms"]),
	])
	await _free_mission(m)
