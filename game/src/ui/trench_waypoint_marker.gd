extends Node3D

## Atmospheric 3D objective beacon: ground ring, soft brass light shaft
## (depth-test disabled so it reads over trenches/walls), a distance-scaled
## octahedron chevron and a billboard label. Used primary/secondary/lane.

const COL_BRASS := Color(0.95, 0.82, 0.52)
const COL_CREAM := Color(0.98, 0.92, 0.76)
const COL_DANGER := Color(0.93, 0.44, 0.30)
const COL_LANE := Color(0.86, 0.83, 0.72)

const SHAFT_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(0.96, 0.80, 0.44, 1.0);
uniform float alpha = 0.46;
uniform float shaft_height = 7.0;
varying float v_h;
void vertex() {
	v_h = clamp(VERTEX.y / shaft_height + 0.5, 0.0, 1.0);
}
void fragment() {
	float fade = smoothstep(0.0, 0.10, v_h) * (1.0 - smoothstep(0.25, 1.0, v_h));
	ALBEDO = tint.rgb;
	ALPHA = clamp(alpha * (0.22 + 0.78 * fade), 0.0, 1.0);
}
"""

var kind: String = "primary"
var _height: float = 7.0
var _ring_radius: float = 1.0
var _glyph_radius: float = 0.22
var _shaft: MeshInstance3D
var _ring: MeshInstance3D
var _ring_inner: MeshInstance3D
var _glyph: Node3D
var _glyph_mats: Array[StandardMaterial3D] = []
var _shaft_mat: ShaderMaterial
var _ring_mat: StandardMaterial3D
var _label: Label3D
var _label_text: String = ""
var _pulse: float = 0.0
var _danger: bool = false
var _primary: bool = true
var _shaft_height_scale: float = 1.0
var _perimeter: MeshInstance3D
var _perimeter_mat: StandardMaterial3D
var _zone_radius: float = 0.0
var _inside_zone: bool = false


func setup(p_kind: String) -> void:
	kind = p_kind
	if kind == "secondary":
		_height = 2.7
		_ring_radius = 0.55
		_glyph_radius = 0.11
		_shaft_height_scale = 1.0
	elif kind == "lane":
		_height = 2.2
		_ring_radius = 0.46
		_glyph_radius = 0.095
	else:
		_height = 4.0
		_ring_radius = 0.82
		_glyph_radius = 0.15
	_build()


func _build() -> void:
	_shaft_mat = ShaderMaterial.new()
	var sh: Shader = Shader.new()
	sh.code = SHAFT_SHADER
	_shaft_mat.shader = sh
	_shaft_mat.set_shader_parameter("shaft_height", _height)
	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.top_radius = 0.012
	cyl.bottom_radius = 0.050 if kind == "primary" else 0.032
	cyl.height = _height
	cyl.radial_segments = 8
	cyl.rings = 1
	_shaft = MeshInstance3D.new()
	_shaft.name = "Shaft"
	_shaft.mesh = cyl
	_shaft.material_override = _shaft_mat
	_shaft.position = Vector3(0.0, _height * 0.5, 0.0)
	_shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shaft)

	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.no_depth_test = true
	_ring_mat.disable_receive_shadows = true
	_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ring_mat.albedo_color = Color(COL_BRASS.r, COL_BRASS.g, COL_BRASS.b, 0.62)
	_ring = MeshInstance3D.new()
	_ring.name = "GroundRing"
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = _ring_radius * 0.90
	torus.outer_radius = _ring_radius
	torus.rings = 32
	torus.ring_segments = 6
	_ring.mesh = torus
	_ring.material_override = _ring_mat
	_ring.position = Vector3(0.0, 0.10, 0.0)
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	_ring_inner = MeshInstance3D.new()
	_ring_inner.name = "GroundRingInner"
	var torus2: TorusMesh = TorusMesh.new()
	torus2.inner_radius = _ring_radius * 0.28
	torus2.outer_radius = _ring_radius * 0.32
	torus2.rings = 24
	torus2.ring_segments = 5
	_ring_inner.mesh = torus2
	_ring_inner.material_override = _ring_mat
	_ring_inner.position = Vector3(0.0, 0.10, 0.0)
	_ring_inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring_inner)

	_glyph = Node3D.new()
	_glyph.name = "Chevron"
	_glyph.position = Vector3(0.0, _height + 0.32, 0.0)
	add_child(_glyph)
	var cone_t: CylinderMesh = CylinderMesh.new()
	cone_t.top_radius = 0.0
	cone_t.bottom_radius = _glyph_radius
	cone_t.height = _glyph_radius * 1.65
	cone_t.radial_segments = 4
	cone_t.rings = 1
	var cone_b: CylinderMesh = CylinderMesh.new()
	cone_b.top_radius = _glyph_radius
	cone_b.bottom_radius = 0.0
	cone_b.height = _glyph_radius * 1.65
	cone_b.radial_segments = 4
	cone_b.rings = 1
	for cfg in [[cone_t, _glyph_radius * 0.825], [cone_b, -_glyph_radius * 0.825]]:
		var gm: StandardMaterial3D = StandardMaterial3D.new()
		gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gm.albedo_color = COL_CREAM
		gm.no_depth_test = true
		gm.disable_receive_shadows = true
		gm.cull_mode = BaseMaterial3D.CULL_DISABLED
		gm.render_priority = 2
		_glyph_mats.append(gm)
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = "ConeTop" if float(cfg[1]) > 0.0 else "ConeBottom"
		mi.mesh = cfg[0] as Mesh
		mi.material_override = gm
		mi.position = Vector3(0.0, float(cfg[1]), 0.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_glyph.add_child(mi)

	_label = Label3D.new()
	_label.name = "Label"
	_label.font_size = 36
	_label.outline_size = 12
	_label.outline_modulate = Color(0.02, 0.022, 0.018, 0.95)
	_label.modulate = COL_CREAM
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.shaded = false
	_label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_label.alpha_cut = Label3D.ALPHA_CUT_DISABLED
	_label.position = Vector3(0.0, _height + 0.52, 0.0)
	_label.text = ""
	add_child(_label)
	_perimeter_mat = StandardMaterial3D.new()
	_perimeter_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_perimeter_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_perimeter_mat.no_depth_test = false
	_perimeter_mat.disable_receive_shadows = true
	_perimeter_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_perimeter_mat.albedo_color = Color(COL_BRASS.r, COL_BRASS.g, COL_BRASS.b, 0.28)
	_perimeter = MeshInstance3D.new()
	_perimeter.name = "ObjectiveSpacePerimeter"
	var zone_torus: TorusMesh = TorusMesh.new()
	zone_torus.inner_radius = 0.982
	zone_torus.outer_radius = 1.0
	zone_torus.rings = 64
	zone_torus.ring_segments = 4
	_perimeter.mesh = zone_torus
	_perimeter.material_override = _perimeter_mat
	_perimeter.position = Vector3(0.0, 0.12, 0.0)
	_perimeter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_perimeter.visible = false
	add_child(_perimeter)


func set_primary(value: bool) -> void:
	_primary = value


func set_objective(
	ground_pos: Vector3, text: String, primary: bool, danger: bool,
	zone_radius: float = 0.0, inside_zone: bool = false
) -> void:
	visible = true
	position = ground_pos
	_primary = primary
	_danger = danger
	_zone_radius = maxf(0.0, zone_radius)
	_inside_zone = inside_zone
	_apply_color()
	# "Go here" vs "in objective zone": outside shows a clear beacon; inside shows
	# the objective perimeter/hold state without a noisy overhead beacon.
	var display_text: String = text
	if _inside_zone:
		display_text = "HOLD HERE" if not _danger else "HOLD - UNDER ATTACK"
	if _label_text != display_text:
		_label_text = display_text
		_label.text = display_text
	var beacon_on: bool = not _inside_zone
	_shaft.visible = beacon_on
	_ring.visible = beacon_on
	_ring_inner.visible = beacon_on
	_glyph.visible = beacon_on
	_label.visible = true
	_label.position = Vector3(0.0, (_height + 0.52) if beacon_on else 1.6, 0.0)
	if _perimeter != null:
		_perimeter.visible = _zone_radius > 0.5
		if _perimeter.visible:
			_perimeter.scale = Vector3(_zone_radius, 1.0, _zone_radius)


func hide_marker() -> void:
	visible = false


func _apply_color() -> void:
	var base: Color = COL_LANE if kind == "lane" else COL_BRASS
	if _danger:
		base = COL_DANGER
	var tint := base if kind != "lane" else COL_LANE
	if not _primary:
		tint = tint.lerp(Color(0.84, 0.82, 0.74), 0.45)
	_shaft_mat.set_shader_parameter("tint", tint)
	_shaft_mat.set_shader_parameter("alpha", 0.24 if _primary else 0.14)
	_ring_mat.albedo_color = Color(tint.r, tint.g, tint.b, 0.38 if _primary else 0.24)
	for gm in _glyph_mats:
		gm.albedo_color = tint.lerp(COL_CREAM, 0.35) if not _danger else COL_DANGER
	_label.modulate = COL_CREAM if not _danger else Color(1.0, 0.78, 0.62, 1.0)


func advance(dt: float, cam_pos: Vector3) -> void:
	if not visible:
		return
	_pulse += maxf(0.0, dt)
	var dist: float = cam_pos.distance_to(global_position + Vector3(0.0, _height * 0.6, 0.0))
	var tint: Color = COL_DANGER if _danger else (COL_LANE if kind == "lane" else COL_BRASS)
	if not _primary:
		tint = tint.lerp(Color(0.84, 0.82, 0.74), 0.45)
	if _perimeter != null:
		var show_zone: bool = _zone_radius > 0.5 and (dist < 42.0 or _inside_zone)
		_perimeter.visible = show_zone
		if show_zone:
			# "In objective zone": perimeter is the main cue; keep it calm but clearly visible.
			var p_a: float = 0.88 + 0.12 * sin(_pulse * (2.2 if _inside_zone else 2.6))
			var p_alpha: float = (0.52 if _inside_zone else 0.22) * p_a
			_perimeter_mat.albedo_color = Color(tint.r, tint.g, tint.b, p_alpha)
			var p_scale: float = _zone_radius * (1.0 + (0.008 * sin(_pulse * 2.2) if _inside_zone else 0.0))
			_perimeter.scale = Vector3(p_scale, 1.0, p_scale)
	if _inside_zone:
		# Hold-state label sits low over the objective area so it reads as "you are here / hold".
		_label.pixel_size = clampf(dist * 0.00034, 0.0018, 0.030)
		_label.modulate = COL_DANGER.lerp(COL_CREAM, 0.25) if _danger else Color(0.86, 0.93, 0.74, 0.96)
		return
	# "Go here" beacon: bob/pulse to draw the eye without adding extra UI noise.
	var pulse: float = 1.0 + 0.08 * sin(_pulse * 3.4)
	var scale_factor: float = clampf(dist * 0.075, 0.55, 9.0)
	if kind == "secondary":
		scale_factor *= 0.78
	elif kind == "lane":
		scale_factor *= 0.82
	if not _primary:
		scale_factor *= 0.82
	_glyph.scale = Vector3.ONE * scale_factor * pulse
	_glyph.rotation.y = _pulse * 0.55
	_glyph.position = Vector3(0.0, _height + 0.32 + sin(_pulse * 2.2) * 0.05, 0.0)
	_label.position = Vector3(0.0, _glyph.position.y + 0.24, 0.0)
	_label.pixel_size = clampf(dist * 0.00042, 0.0020, 0.076)
	var a: float = 0.86 + 0.14 * sin(_pulse * 3.4)
	_shaft_mat.set_shader_parameter("alpha", (0.30 if _primary else 0.17) * a)
	_ring_mat.albedo_color = Color(tint.r, tint.g, tint.b, (0.48 if _primary else 0.28) * a)
	_ring.scale = Vector3.ONE * (1.0 + 0.04 * sin(_pulse * 3.4))
	_ring_inner.scale = Vector3.ONE * (1.0 - 0.06 * sin(_pulse * 3.4))
