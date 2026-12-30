extends Node3D

## Pooled, allocation-free-tick WW1 trench combat FX: tracers, muzzle flashes,
## impact dust, smoke puffs and explosion/artillery plumes. All meshes and
## materials are created once during setup; spawn_* only re-arms pooled nodes.

const TRACER_POOL := 24
const PUFF_POOL := 128
const FLASH_POOL := 8
const PROJECTILE_TRAIL_POOL := 128
const TRACER_LIFE_S := 0.095
const FLASH_LIFE_S := 0.075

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
var _flash_mat: StandardMaterial3D
var _tracer_mesh: CylinderMesh
var _puff_mesh: QuadMesh
var _puff_tex: ImageTexture
var _flash_mesh: SphereMesh
var spawned_total: int = 0


func setup() -> void:
	_tracer_mat = StandardMaterial3D.new()
	_tracer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tracer_mat.albedo_color = Color(1.0, 0.90, 0.62, 1.0)
	_tracer_mat.emission_enabled = true
	_tracer_mat.emission = Color(1.0, 0.78, 0.40)
	_tracer_mat.emission_energy_multiplier = 1.8
	_tracer_mat.disable_receive_shadows = true
	_tracer_mesh = CylinderMesh.new()
	_tracer_mesh.top_radius = 0.007
	_tracer_mesh.bottom_radius = 0.011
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
		_tracers.append({"node": mi, "active": false, "t": 0.0, "life": TRACER_LIFE_S})

	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash_mat.albedo_color = Color(1.0, 0.80, 0.46, 0.80)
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
		light.light_color = Color(1.0, 0.80, 0.52)
		light.light_energy = 0.0
		light.omni_range = 7.0
		light.omni_attenuation = 1.6
		light.shadow_enabled = false
		light.visible = false
		add_child(light)
		_flashes.append({"mesh": fm, "light": light, "active": false, "t": 0.0, "life": FLASH_LIFE_S})

	_proj_trail_mat = StandardMaterial3D.new()
	_proj_trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_proj_trail_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	_proj_trail_mat.vertex_color_use_as_albedo = true
	_proj_trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_proj_trail_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_proj_trail_mat.disable_receive_shadows = true
	_proj_trail_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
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
	_orient_tracer(node, from, to)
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
	mesh.position = pos
	mesh.scale = Vector3.ONE * maxf(0.35, scale_factor) * 0.62
	mesh.visible = true
	light.position = pos + Vector3(0.0, 0.05, 0.0)
	light.light_energy = 1.5 * maxf(0.4, scale_factor)
	light.omni_range = 5.5 * maxf(0.6, scale_factor)
	light.visible = true
	spawned_total += 1


func spawn_gun_smoke(pos: Vector3, dir: Vector3, strength: float = 1.0) -> void:
	var d: Vector3 = dir.normalized() if dir.length() > 0.001 else Vector3(0.0, 0.0, -1.0)
	var base: Vector3 = pos + d * 0.07
	spawn_puff(
		base, Color(0.56, 0.54, 0.49), 0.022 * strength, 0.13 * strength, 0.46,
		d * 0.85 + Vector3(0.0, 0.24, 0.0), 0.26
	)
	spawn_puff(
		base + d * 0.06 + Vector3(0.0, 0.012, 0.0), Color(0.46, 0.44, 0.39),
		0.030 * strength, 0.19 * strength, 0.66, d * 0.65 + Vector3(0.0, 0.38, 0.0), 0.19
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
	var color: Color = Color(0.44, 0.39, 0.31)
	if kind == "stone" or kind == "rubble":
		color = Color(0.56, 0.54, 0.49)
	elif kind == "wood":
		color = Color(0.46, 0.36, 0.25)
	elif kind == "water":
		color = Color(0.68, 0.72, 0.72)
	spawn_puff(pos + Vector3(0.0, 0.08, 0.0), color, 0.12, 0.58, 0.60, Vector3(0.0, 0.75, 0.0), 0.54)
	spawn_puff(pos + Vector3(0.05, 0.15, -0.03), color.lightened(0.12), 0.08, 0.38, 0.45, Vector3(0.1, 0.55, 0.08), 0.36)
	if kind in ["stone", "rubble", "wood", "metal"]:
		spawn_puff(pos + Vector3(0.0, 0.04, 0.0), Color(1.0, 0.84, 0.55), 0.05, 0.12, 0.10, Vector3(0.0, 0.35, 0.0), 0.55)
		spawn_puff(pos + Vector3(0.0, 0.10, 0.0), Color(0.72, 0.70, 0.64), 0.05, 0.24, 0.35, Vector3(0.0, 0.45, 0.0), 0.22)
	elif kind == "water":
		spawn_puff(pos + Vector3(0.0, 0.06, 0.0), Color(0.78, 0.82, 0.84), 0.08, 0.32, 0.40, Vector3(0.0, 0.6, 0.0), 0.30)


func spawn_explosion(pos: Vector3, scale_factor: float = 1.0) -> void:
	var s: float = maxf(0.5, scale_factor)
	spawn_muzzle(pos + Vector3(0.0, 0.5 * s, 0.0), 3.2 * s)
	for i in range(4):
		var ang: float = float(i) * TAU / 4.0 + 0.4
		var off: Vector3 = Vector3(cos(ang), 0.0, sin(ang)) * (0.45 * s + 0.15 * float(i % 2))
		spawn_puff(
			pos + Vector3(0.0, 0.35 * s, 0.0) + off,
			Color(0.34, 0.32, 0.28) if i % 2 == 0 else Color(0.45, 0.40, 0.33),
			0.35 * s,
			2.2 * s + 0.55 * float(i % 2),
			1.45 + 0.28 * float(i),
			Vector3(off.x * 0.55, 1.45 * s + 0.30 * float(i), off.z * 0.55),
			0.68
		)
	spawn_puff(pos + Vector3(0.0, 0.2, 0.0), Color(0.29, 0.27, 0.24), 0.3 * s, 1.6 * s, 1.1, Vector3(0.0, 0.85, 0.0), 0.56)
	spawn_puff(pos + Vector3(0.0, 0.6 * s, 0.0), Color(0.52, 0.48, 0.42), 0.18 * s, 1.0 * s, 1.8, Vector3(0.0, 0.45, 0.0), 0.24)


func spawn_artillery_impact(pos: Vector3) -> void:
	spawn_muzzle(pos + Vector3(0.0, 0.7, 0.0), 4.6)
	for i in range(3):
		var off: Vector3 = Vector3(float(i - 1) * 0.7, 0.0, float((i + 1) % 2) * 0.45)
		spawn_puff(
			pos + off + Vector3(0.0, 0.4, 0.0),
			Color(0.34, 0.32, 0.28).lightened(0.06 * float(i)),
			0.5,
			3.1 + 0.6 * float(i),
			2.2 + 0.4 * float(i),
			Vector3(off.x * 0.35, 3.0 + 0.5 * float(i), off.z * 0.3),
			0.72
		)


func advance(dt: float) -> void:
	for entry_v in _tracers:
		var entry: Dictionary = entry_v as Dictionary
		if not bool(entry["active"]):
			continue
		entry["t"] = float(entry["t"]) + dt
		if float(entry["t"]) >= float(entry["life"]):
			entry["active"] = false
			(entry["node"] as MeshInstance3D).visible = false
	for entry_v in _flashes:
		var flash: Dictionary = entry_v as Dictionary
		if not bool(flash["active"]):
			continue
		var t: float = float(flash["t"]) + dt
		flash["t"] = t
		var k: float = clampf(1.0 - t / float(flash["life"]), 0.0, 1.0)
		(flash["light"] as OmniLight3D).light_energy = 1.5 * k * k
		if t >= float(flash["life"]):
			flash["active"] = false
			(flash["mesh"] as MeshInstance3D).visible = false
			(flash["light"] as OmniLight3D).visible = false
			(flash["light"] as OmniLight3D).light_energy = 0.0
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
		var pos: Vector3 = (puff["pos"] as Vector3) + (puff["vel"] as Vector3) * t2 * (1.0 - 0.35 * f)
		var s: float = lerpf(float(puff["s0"]), float(puff["s1"]), ease_f)
		var node: MeshInstance3D = puff["node"] as MeshInstance3D
		node.position = pos
		node.scale = Vector3.ONE * s
		var base: Color = puff["color"] as Color
		var alpha: float = float(puff["alpha"]) * (1.0 - f) * (1.0 - f)
		(puff["mat"] as StandardMaterial3D).albedo_color = Color(base.r, base.g, base.b, alpha)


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
		var thickness: float = 0.55 if str(p.get("kind", "player")) == "player" else 0.8
		_proj_mm.set_instance_transform(count, Transform3D(basis.scaled(Vector3(thickness, streak_len, thickness)), mid))
		if str(p.get("kind", "player")) == "player":
			_proj_mm.set_instance_color(count, Color(1.0, 0.86, 0.52, 0.92))
		else:
			_proj_mm.set_instance_color(count, Color(1.0, 0.55, 0.34, 0.88))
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
