extends Node3D

## Pooled, allocation-free-tick WW1 trench combat FX: tracers, muzzle flashes,
## impact dust, smoke puffs and explosion/artillery plumes. All meshes and
## materials are created once during setup; spawn_* only re-arms pooled nodes.

const TRACER_POOL := 24
const PUFF_POOL := 128
const FLASH_POOL := 8
const PROJECTILE_TRAIL_POOL := 128
const TRACER_LIFE_S := 0.11
const FLASH_LIFE_S := 0.07

var _tracers: Array = []
var _puffs: Array = []
var _flashes: Array = []
var _proj_mmi: MultiMeshInstance3D
var _proj_mm: MultiMesh
var _proj_trail_mat: StandardMaterial3D
var _tracer_cursor: int = 0
var _puff_cursor: int = 0
var _flash_cursor: int = 0
var _tracer_mat: StandardMaterial3D
var _tracer_enemy_mat: StandardMaterial3D
var _flash_mat: StandardMaterial3D
var _tracer_mesh: CylinderMesh
var _puff_mesh: QuadMesh
var _puff_tex: ImageTexture
var _flash_mesh: SphereMesh
var spawned_total: int = 0


func setup() -> void:
	_tracer_mat = StandardMaterial3D.new()
	_tracer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tracer_mat.albedo_color = Color(1.0, 0.92, 0.66, 1.0)
	_tracer_mat.emission_enabled = true
	_tracer_mat.emission = Color(1.0, 0.82, 0.45)
	_tracer_mat.emission_energy_multiplier = 2.1
	_tracer_mat.disable_receive_shadows = true
	_tracer_enemy_mat = StandardMaterial3D.new()
	_tracer_enemy_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tracer_enemy_mat.albedo_color = Color(1.0, 0.62, 0.38, 1.0)
	_tracer_enemy_mat.emission_enabled = true
	_tracer_enemy_mat.emission = Color(1.0, 0.46, 0.24)
	_tracer_enemy_mat.emission_energy_multiplier = 1.7
	_tracer_enemy_mat.disable_receive_shadows = true
	_tracer_mesh = CylinderMesh.new()
	_tracer_mesh.top_radius = 0.006
	_tracer_mesh.bottom_radius = 0.013
	_tracer_mesh.height = 1.0
	_tracer_mesh.radial_segments = 5
	_tracer_mesh.rings = 0
	for i in range(TRACER_POOL):
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = "Tracer_%d" % i
		mi.mesh = _tracer_mesh
		mi.material_override = _tracer_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_tracers.append({"node": mi, "active": false, "t": 0.0, "life": TRACER_LIFE_S, "base_scale": Vector3.ONE})

	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash_mat.albedo_color = Color(1.0, 0.78, 0.44, 0.72)
	_flash_mat.disable_receive_shadows = true
	_flash_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_flash_mesh = SphereMesh.new()
	_flash_mesh.radius = 0.10
	_flash_mesh.height = 0.20
	_flash_mesh.radial_segments = 6
	_flash_mesh.rings = 3
	for i in range(FLASH_POOL):
		var fm: MeshInstance3D = MeshInstance3D.new()
		fm.name = "FlashMesh_%d" % i
		fm.mesh = _flash_mesh
		fm.material_override = _flash_mat
		fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fm.visible = false
		add_child(fm)
		var light: OmniLight3D = OmniLight3D.new()
		light.name = "FlashLight_%d" % i
		light.light_color = Color(1.0, 0.78, 0.48)
		light.light_energy = 0.0
		light.omni_range = 7.0
		light.omni_attenuation = 1.8
		light.shadow_enabled = false
		light.visible = false
		add_child(light)
		_flashes.append({"mesh": fm, "light": light, "active": false, "t": 0.0, "life": FLASH_LIFE_S, "base_energy": 1.2, "base_scale": 0.45})

	_proj_trail_mat = StandardMaterial3D.new()
	_proj_trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_proj_trail_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	_proj_trail_mat.vertex_color_use_as_albedo = true
	_proj_trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_proj_trail_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_proj_trail_mat.disable_receive_shadows = true
	_proj_trail_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_proj_trail_mat.emission_enabled = true
	_proj_trail_mat.emission = Color(1.0, 1.0, 1.0, 1.0)
	_proj_trail_mat.emission_energy_multiplier = 0.35
	_proj_mm = MultiMesh.new()
	_proj_mm.transform_format = MultiMesh.TRANSFORM_3D
	_proj_mm.use_colors = true
	_proj_mm.instance_count = PROJECTILE_TRAIL_POOL
	_proj_mm.mesh = _tracer_mesh
	_proj_mm.visible_instance_count = 0
	_proj_mmi = MultiMeshInstance3D.new()
	_proj_mmi.name = "ProjectileTrails"
	_proj_mmi.multimesh = _proj_mm
	_proj_mmi.material_override = _proj_trail_mat
	_proj_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_proj_mmi.visible = false
	add_child(_proj_mmi)

	_puff_tex = _build_puff_texture()
	_puff_mesh = QuadMesh.new()
	_puff_mesh.size = Vector2(1.0, 1.0)
	for i in range(PUFF_POOL):
		var pm: MeshInstance3D = MeshInstance3D.new()
		pm.name = "Puff_%d" % i
		pm.mesh = _puff_mesh
		pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pm.visible = false
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_texture = _puff_tex
		mat.albedo_color = Color(0.42, 0.38, 0.32, 0.0)
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.billboard_keep_scale = true
		mat.disable_receive_shadows = true
		pm.material_override = mat
		add_child(pm)
		_puffs.append({
			"node": pm, "mat": mat, "active": false, "t": 0.0, "life": 1.0,
			"pos": Vector3.ZERO, "vel": Vector3.ZERO, "s0": 0.2, "s1": 1.0,
			"color": Color(0.42, 0.38, 0.32), "alpha": 0.55,
		})


func _build_puff_texture() -> ImageTexture:
	var size: int = 64
	var img: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half: float = float(size - 1) * 0.5
	for y in range(size):
		for x in range(size):
			var px: float = (float(x) - half) / half
			var py: float = (float(y) - half) / half
			var r: float = sqrt(px * px + py * py)
			if r >= 1.0:
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, 0.0))
				continue
			var fade: float = pow(clampf(1.0 - r, 0.0, 1.0), 0.65)
			var grain: float = 0.82 + 0.12 * sin(float(x) * 0.55 + float(y) * 0.21) + 0.06 * sin(float(x) * 0.19 - float(y) * 0.47)
			var a: float = clampf(fade * grain, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _orient_tracer(node: MeshInstance3D, from: Vector3, to: Vector3) -> void:
	var delta: Vector3 = to - from
	var length: float = delta.length()
	if length < 0.05:
		length = 0.05
	var dir: Vector3 = delta / maxf(length, 0.00001)
	var basis: Basis = Basis.IDENTITY
	if absf(dir.y) < 0.999:
		basis = Basis(Quaternion(Vector3.UP, dir))
	node.transform = Transform3D(basis.scaled(Vector3(1.0, length, 1.0)), (from + to) * 0.5)


func spawn_tracer(from: Vector3, to: Vector3, color: Color = Color(1.0, 0.86, 0.55, 1.0)) -> void:
	if _tracers.is_empty():
		return
	var entry: Dictionary = _tracers[_tracer_cursor] as Dictionary
	_tracer_cursor = (_tracer_cursor + 1) % _tracers.size()
	entry["active"] = true
	entry["t"] = 0.0
	entry["life"] = TRACER_LIFE_S
	var node: MeshInstance3D = entry["node"] as MeshInstance3D
	var enemy_like: bool = color.r > color.g + 0.08 and color.g < 0.72
	node.material_override = _tracer_enemy_mat if enemy_like else _tracer_mat
	_orient_tracer(node, from, to)
	entry["base_scale"] = node.scale
	node.visible = true
	spawned_total += 1


func spawn_muzzle(pos: Vector3, scale_factor: float = 1.0) -> void:
	if _flashes.is_empty():
		return
	var entry: Dictionary = _flashes[_flash_cursor] as Dictionary
	_flash_cursor = (_flash_cursor + 1) % _flashes.size()
	entry["active"] = true
	entry["t"] = 0.0
	entry["life"] = FLASH_LIFE_S
	var mesh: MeshInstance3D = entry["mesh"] as MeshInstance3D
	var light: OmniLight3D = entry["light"] as OmniLight3D
	var s: float = maxf(0.35, scale_factor)
	var base_scale: float = 0.56 * s
	mesh.position = pos
	mesh.scale = Vector3.ONE * base_scale
	mesh.visible = true
	light.position = pos + Vector3(0.0, 0.05, 0.0)
	var base_energy: float = clampf(1.15 * s, 0.35, 2.6)
	entry["base_energy"] = base_energy
	entry["base_scale"] = base_scale
	light.light_energy = base_energy
	light.omni_range = clampf(4.8 * s, 2.5, 10.0)
	light.visible = true
	spawned_total += 1


func spawn_gun_smoke(pos: Vector3, dir: Vector3, strength: float = 1.0) -> void:
	var d: Vector3 = dir.normalized() if dir.length() > 0.001 else Vector3(0.0, 0.0, -1.0)
	var base: Vector3 = pos + d * 0.08
	var s: float = clampf(strength, 0.25, 2.0)
	# Quick muzzle wisp (reads as propellant) then a slower grey linger.
	spawn_puff(
		base, Color(0.62, 0.59, 0.53), 0.018 * s, 0.10 * s, 0.30,
		d * 0.95 + Vector3(0.0, 0.18, 0.0), 0.18
	)
	spawn_puff(
		base + d * 0.05 + Vector3(0.0, 0.01, 0.0), Color(0.44, 0.42, 0.38),
		0.028 * s, 0.20 * s, 0.82, d * 0.45 + Vector3(0.0, 0.32, 0.0), 0.16
	)


func spawn_puff(
	pos: Vector3,
	color: Color,
	s0: float,
	s1: float,
	life_s: float,
	vel: Vector3 = Vector3.ZERO,
	alpha: float = 0.55
) -> void:
	if _puffs.is_empty():
		return
	var entry: Dictionary = _puffs[_puff_cursor] as Dictionary
	_puff_cursor = (_puff_cursor + 1) % _puffs.size()
	entry["active"] = true
	entry["t"] = 0.0
	entry["life"] = maxf(0.05, life_s)
	entry["pos"] = pos
	entry["vel"] = vel
	entry["s0"] = maxf(0.02, s0)
	entry["s1"] = maxf(0.02, s1)
	entry["color"] = color
	entry["alpha"] = clampf(alpha, 0.0, 1.0)
	var node: MeshInstance3D = entry["node"] as MeshInstance3D
	node.position = pos
	node.scale = Vector3.ONE * maxf(0.02, s0)
	node.visible = true
	spawned_total += 1


func spawn_impact(pos: Vector3, kind: String = "mud") -> void:
	var color: Color = Color(0.40, 0.34, 0.27)
	if kind == "stone" or kind == "rubble":
		color = Color(0.58, 0.56, 0.51)
	elif kind == "wood":
		color = Color(0.50, 0.40, 0.28)
	elif kind == "water":
		color = Color(0.70, 0.74, 0.76)
	elif kind == "metal":
		color = Color(0.52, 0.52, 0.50)

	if kind == "water":
		spawn_puff(pos + Vector3(0.0, 0.05, 0.0), Color(0.74, 0.80, 0.84), 0.07, 0.30, 0.34, Vector3(0.0, 0.85, 0.0), 0.28)
		spawn_puff(pos + Vector3(0.0, 0.10, 0.0), Color(0.82, 0.86, 0.88), 0.04, 0.18, 0.24, Vector3(0.0, 1.05, 0.0), 0.18)
		return

	# Core dirt/debris kick.
	spawn_puff(pos + Vector3(0.0, 0.06, 0.0), color.darkened(0.08), 0.10, 0.44, 0.52, Vector3(0.0, 0.90, 0.0), 0.46)
	# Lighter dust veil that lingers just long enough to read.
	spawn_puff(pos + Vector3(0.04, 0.14, -0.02), color.lightened(0.18), 0.07, 0.34, 0.62, Vector3(0.12, 0.55, 0.06), 0.24)
	if kind in ["stone", "rubble", "wood", "metal"]:
		# Brief spark/chip flash (kept small so it doesn't spam).
		spawn_puff(pos + Vector3(0.0, 0.05, 0.0), Color(1.0, 0.86, 0.58), 0.04, 0.10, 0.09, Vector3(0.0, 0.28, 0.0), 0.42)
		spawn_puff(pos + Vector3(0.0, 0.10, 0.0), Color(0.74, 0.72, 0.66), 0.04, 0.22, 0.32, Vector3(0.0, 0.42, 0.0), 0.16)
	else:
		# Soft mud mist.
		spawn_puff(pos + Vector3(-0.03, 0.10, 0.02), color.lightened(0.10), 0.05, 0.24, 0.42, Vector3(-0.08, 0.48, 0.04), 0.18)


func spawn_explosion(pos: Vector3, scale_factor: float = 1.0) -> void:
	var s: float = maxf(0.5, scale_factor)
	# Brief flash core (capped) then darker smoke/dirt body.
	spawn_muzzle(pos + Vector3(0.0, 0.45 * s, 0.0), minf(2.8 * s, 4.5))
	# Dirt burst skirt.
	for i in range(3):
		var ang: float = float(i) * TAU / 3.0 + 0.35
		var off: Vector3 = Vector3(cos(ang), 0.0, sin(ang)) * (0.35 * s)
		spawn_puff(
			pos + Vector3(0.0, 0.28 * s, 0.0) + off,
			Color(0.36, 0.31, 0.24),
			0.28 * s,
			1.55 * s,
			0.95 + 0.12 * float(i),
			Vector3(off.x * 0.75, 1.05 * s, off.z * 0.75),
			0.52
		)
	# Main smoke column.
	spawn_puff(pos + Vector3(0.0, 0.25 * s, 0.0), Color(0.24, 0.22, 0.20), 0.34 * s, 1.8 * s, 1.35, Vector3(0.0, 1.25 * s, 0.0), 0.62)
	spawn_puff(pos + Vector3(0.0, 0.75 * s, 0.0), Color(0.40, 0.37, 0.32), 0.24 * s, 1.35 * s, 1.85, Vector3(0.05, 0.85 * s, -0.03), 0.34)
	# Lingering dust veil.
	spawn_puff(pos + Vector3(0.0, 0.55 * s, 0.0), Color(0.52, 0.48, 0.42), 0.18 * s, 1.15 * s, 2.2, Vector3(0.0, 0.35 * s, 0.0), 0.18)


func spawn_artillery_impact(pos: Vector3) -> void:
	# Big flash, but capped so distant shell spam doesn't blow out exposure.
	spawn_muzzle(pos + Vector3(0.0, 0.8, 0.0), 3.8)
	# Heavy dark earth column.
	spawn_puff(pos + Vector3(0.0, 0.35, 0.0), Color(0.27, 0.25, 0.22), 0.55, 2.8, 1.9, Vector3(0.0, 2.2, 0.0), 0.66)
	for i in range(3):
		var off: Vector3 = Vector3(float(i - 1) * 0.75, 0.0, float((i + 1) % 2) * 0.5)
		spawn_puff(
			pos + off + Vector3(0.0, 0.45, 0.0),
			Color(0.34, 0.31, 0.27).lightened(0.05 * float(i)),
			0.42,
			2.6 + 0.45 * float(i),
			2.1 + 0.35 * float(i),
			Vector3(off.x * 0.28, 2.3 + 0.45 * float(i), off.z * 0.28),
			0.58
		)
	# High lingering dust cap.
	spawn_puff(pos + Vector3(0.0, 1.2, 0.0), Color(0.50, 0.46, 0.40), 0.35, 2.2, 3.0, Vector3(0.12, 0.95, -0.08), 0.22)


func advance(dt: float) -> void:
	for entry_v in _tracers:
		var entry: Dictionary = entry_v as Dictionary
		if not bool(entry["active"]):
			continue
		entry["t"] = float(entry["t"]) + dt
		var life_t: float = float(entry["life"])
		var t_norm: float = float(entry["t"]) / maxf(0.001, life_t)
		var node_t: MeshInstance3D = entry["node"] as MeshInstance3D
		if t_norm >= 1.0:
			entry["active"] = false
			node_t.visible = false
			continue
		# Fade by thinning the streak so it reads as a passing round, not a stuck line.
		var fade: float = clampf(1.0 - t_norm, 0.0, 1.0)
		var base_scale: Vector3 = entry.get("base_scale", node_t.scale) as Vector3
		node_t.scale = Vector3(base_scale.x * (0.35 + 0.65 * fade), base_scale.y, base_scale.z * (0.35 + 0.65 * fade))
	for entry_v in _flashes:
		var flash: Dictionary = entry_v as Dictionary
		if not bool(flash["active"]):
			continue
		var t: float = float(flash["t"]) + dt
		flash["t"] = t
		var life_f: float = maxf(0.001, float(flash["life"]))
		var k: float = clampf(1.0 - t / life_f, 0.0, 1.0)
		var mesh_f: MeshInstance3D = flash["mesh"] as MeshInstance3D
		var light_f: OmniLight3D = flash["light"] as OmniLight3D
		light_f.light_energy = float(flash.get("base_energy", 1.2)) * k * k
		mesh_f.scale = Vector3.ONE * float(flash.get("base_scale", 0.45)) * (0.55 + 0.45 * k)
		if t >= life_f:
			flash["active"] = false
			mesh_f.visible = false
			light_f.visible = false
			light_f.light_energy = 0.0
	for entry_v in _puffs:
		var puff: Dictionary = entry_v as Dictionary
		if not bool(puff["active"]):
			continue
		var t2: float = float(puff["t"]) + dt
		puff["t"] = t2
		var life: float = float(puff["life"])
		if t2 >= life:
			puff["active"] = false
			(puff["node"] as MeshInstance3D).visible = false
			continue
		var f: float = t2 / life
		var ease_f: float = 1.0 - (1.0 - f) * (1.0 - f)
		var vel: Vector3 = puff["vel"] as Vector3
		# Mild buoyancy + drag keeps smoke readable and avoids straight-up spam columns.
		var rise: float = 0.18 * f
		var drag: float = 1.0 - 0.45 * f
		var pos: Vector3 = (puff["pos"] as Vector3) + Vector3(vel.x * drag, vel.y * (1.0 - 0.25 * f) + rise, vel.z * drag) * t2
		var s: float = lerpf(float(puff["s0"]), float(puff["s1"]), ease_f)
		var node: MeshInstance3D = puff["node"] as MeshInstance3D
		node.position = pos
		node.scale = Vector3.ONE * s
		var base: Color = puff["color"] as Color
		var fade_in: float = smoothstep(0.0, 0.18, f)
		var fade_out: float = 1.0 - smoothstep(0.35, 1.0, f)
		var alpha: float = float(puff["alpha"]) * fade_in * fade_out
		(puff["mat"] as StandardMaterial3D).albedo_color = Color(base.r, base.g, base.b, clampf(alpha, 0.0, 1.0))


## Update the single MultiMesh projectile-trail pool from the runtime
## projectile array. Each entry needs active/pos/vel/kind ("player"/"enemy").
## No scene node is created per projectile; trails beyond max_distance are
## skipped to keep far off-screen shots cheap.
func update_projectile_trails(projectiles: Array, camera_pos: Vector3, max_distance: float = 220.0) -> void:
	if _proj_mm == null:
		return
	var count: int = 0
	var limit: int = mini(PROJECTILE_TRAIL_POOL, projectiles.size())
	for i in range(limit):
		if count >= PROJECTILE_TRAIL_POOL:
			break
		var p: Dictionary = projectiles[i] as Dictionary
		if not bool(p.get("active", false)):
			continue
		var pos: Vector3 = p.get("pos", Vector3.ZERO) as Vector3
		if pos.distance_squared_to(camera_pos) > max_distance * max_distance:
			continue
		var vel: Vector3 = p.get("vel", Vector3.ZERO) as Vector3
		var speed: float = vel.length()
		if speed < 0.5:
			continue
		var dir: Vector3 = vel / speed
		var streak_len: float = clampf(speed * 0.006, 1.6, 4.2)
		var mid: Vector3 = pos - dir * (streak_len * 0.5)
		var basis: Basis = Basis.IDENTITY
		if absf(dir.y) < 0.999:
			basis = Basis(Quaternion(Vector3.UP, dir))
		var is_player: bool = str(p.get("kind", "player")) == "player"
		# Player tracers read as bright brass; enemy as hotter orange-red. Keep both
		# translucent so overlapping trails don't bloom into white blobs.
		var thickness: float = 0.50 if is_player else 0.72
		_proj_mm.set_instance_transform(count, Transform3D(basis.scaled(Vector3(thickness, streak_len, thickness)), mid))
		if is_player:
			_proj_mm.set_instance_color(count, Color(1.0, 0.90, 0.58, 0.78))
		else:
			_proj_mm.set_instance_color(count, Color(1.0, 0.52, 0.28, 0.72))
		count += 1
	_proj_mm.visible_instance_count = count
	_proj_mmi.visible = count > 0


func clear_projectile_trails() -> void:
	if _proj_mm != null:
		_proj_mm.visible_instance_count = 0
	if _proj_mmi != null:
		_proj_mmi.visible = false


func clear_all() -> void:
	clear_projectile_trails()
	for entry_v in _tracers:
		var entry: Dictionary = entry_v as Dictionary
		entry["active"] = false
		(entry["node"] as MeshInstance3D).visible = false
	for entry_v in _flashes:
		var flash: Dictionary = entry_v as Dictionary
		flash["active"] = false
		(flash["mesh"] as MeshInstance3D).visible = false
		(flash["light"] as OmniLight3D).visible = false
		(flash["light"] as OmniLight3D).light_energy = 0.0
	for entry_v in _puffs:
		var puff: Dictionary = entry_v as Dictionary
		puff["active"] = false
		(puff["node"] as MeshInstance3D).visible = false


func active_counts() -> Dictionary:
	var out := {"tracers": 0, "flashes": 0, "puffs": 0}
	for entry_v in _tracers:
		if bool((entry_v as Dictionary)["active"]):
			out["tracers"] = int(out["tracers"]) + 1
	for entry_v in _flashes:
		if bool((entry_v as Dictionary)["active"]):
			out["flashes"] = int(out["flashes"]) + 1
	for entry_v in _puffs:
		if bool((entry_v as Dictionary)["active"]):
			out["puffs"] = int(out["puffs"]) + 1
	return out
