extends Node3D

## Pooled, allocation-free-tick WW1 trench combat FX: tracers, muzzle flashes,
## impact dust, smoke puffs and explosion/artillery plumes. All meshes and
## materials are created once during setup; spawn_* only re-arms pooled nodes.

const TRACER_POOL := 24
const PUFF_POOL := 36
const FLASH_POOL := 8
const TRACER_LIFE_S := 0.075
const FLASH_LIFE_S := 0.065

var _tracers: Array = []
var _puffs: Array = []
var _flashes: Array = []
var _tracer_cursor: int = 0
var _puff_cursor: int = 0
var _flash_cursor: int = 0
var _tracer_mat: StandardMaterial3D
var _flash_mat: StandardMaterial3D
var _tracer_mesh: CylinderMesh
var _puff_mesh: SphereMesh
var _flash_mesh: SphereMesh
var spawned_total: int = 0


func setup() -> void:
	_tracer_mat = StandardMaterial3D.new()
	_tracer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tracer_mat.albedo_color = Color(1.0, 0.86, 0.55, 1.0)
	_tracer_mat.disable_receive_shadows = true
	_tracer_mesh = CylinderMesh.new()
	_tracer_mesh.top_radius = 0.014
	_tracer_mesh.bottom_radius = 0.018
	_tracer_mesh.height = 1.0
	_tracer_mesh.radial_segments = 4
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
	_flash_mat.albedo_color = Color(1.0, 0.82, 0.50, 1.0)
	_flash_mat.disable_receive_shadows = true
	_flash_mesh = SphereMesh.new()
	_flash_mesh.radius = 0.18
	_flash_mesh.height = 0.36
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

	_puff_mesh = SphereMesh.new()
	_puff_mesh.radius = 0.5
	_puff_mesh.height = 1.0
	_puff_mesh.radial_segments = 8
	_puff_mesh.rings = 4
	for i in range(PUFF_POOL):
		var pm: MeshInstance3D = MeshInstance3D.new()
		pm.name = "Puff_%d" % i
		pm.mesh = _puff_mesh
		pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pm.visible = false
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.42, 0.38, 0.32, 0.0)
		mat.roughness = 1.0
		mat.metallic = 0.0
		mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		mat.disable_receive_shadows = true
		pm.material_override = mat
		add_child(pm)
		_puffs.append({
			"node": pm, "mat": mat, "active": false, "t": 0.0, "life": 1.0,
			"pos": Vector3.ZERO, "vel": Vector3.ZERO, "s0": 0.2, "s1": 1.0,
			"color": Color(0.42, 0.38, 0.32), "alpha": 0.55,
		})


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
	mesh.scale = Vector3.ONE * maxf(0.35, scale_factor)
	mesh.visible = true
	light.position = pos + Vector3(0.0, 0.05, 0.0)
	light.light_energy = 2.8 * maxf(0.4, scale_factor)
	light.omni_range = 7.0 * maxf(0.6, scale_factor)
	light.visible = true
	spawned_total += 1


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
	var color: Color = Color(0.36, 0.31, 0.24)
	if kind == "stone" or kind == "rubble":
		color = Color(0.48, 0.46, 0.42)
	elif kind == "wood":
		color = Color(0.38, 0.29, 0.19)
	elif kind == "water":
		color = Color(0.62, 0.66, 0.66)
	spawn_puff(pos + Vector3(0.0, 0.08, 0.0), color, 0.12, 0.55, 0.55, Vector3(0.0, 0.75, 0.0), 0.52)
	spawn_puff(pos + Vector3(0.05, 0.15, -0.03), color.lightened(0.12), 0.08, 0.36, 0.42, Vector3(0.1, 0.55, 0.08), 0.34)


func spawn_explosion(pos: Vector3, scale_factor: float = 1.0) -> void:
	var s: float = maxf(0.5, scale_factor)
	spawn_muzzle(pos + Vector3(0.0, 0.5 * s, 0.0), 3.2 * s)
	for i in range(4):
		var ang: float = float(i) * TAU / 4.0 + 0.4
		var off: Vector3 = Vector3(cos(ang), 0.0, sin(ang)) * (0.45 * s + 0.15 * float(i % 2))
		spawn_puff(
			pos + Vector3(0.0, 0.35 * s, 0.0) + off,
			Color(0.30, 0.27, 0.23) if i % 2 == 0 else Color(0.42, 0.36, 0.28),
			0.35 * s,
			2.1 * s + 0.5 * float(i % 2),
			1.25 + 0.25 * float(i),
			Vector3(off.x * 0.6, 1.5 * s + 0.35 * float(i), off.z * 0.6),
			0.62
		)
	spawn_puff(pos + Vector3(0.0, 0.2, 0.0), Color(0.24, 0.21, 0.18), 0.3 * s, 1.5 * s, 0.9, Vector3(0.0, 0.9, 0.0), 0.5)


func spawn_artillery_impact(pos: Vector3) -> void:
	spawn_muzzle(pos + Vector3(0.0, 0.7, 0.0), 4.6)
	for i in range(3):
		var off: Vector3 = Vector3(float(i - 1) * 0.7, 0.0, float((i + 1) % 2) * 0.45)
		spawn_puff(
			pos + off + Vector3(0.0, 0.4, 0.0),
			Color(0.27, 0.25, 0.22).lightened(0.06 * float(i)),
			0.5,
			2.8 + 0.6 * float(i),
			2.2 + 0.4 * float(i),
			Vector3(off.x * 0.35, 3.0 + 0.5 * float(i), off.z * 0.3),
			0.58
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
		(flash["light"] as OmniLight3D).light_energy = 2.8 * k * k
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


func clear_all() -> void:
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
