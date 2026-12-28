class_name JumpRamp
extends Area3D

var ramp_width: float = 6.5
var jump_impulse: float = 13.5
var speed_boost: float = 6.0

static var _shared_boost_mat: ShaderMaterial = null
static var _shared_mats: Dictionary = {}


func _ready() -> void:
	add_to_group("ramps")
	collision_layer = 16
	collision_mask = 1
	monitorable = false
	if NetworkManager.is_multiplayer and not NetworkManager.is_host():
		monitoring = false
	_build_visual()
	if monitoring:
		body_entered.connect(_on_body_entered)


func _add_m(mesh: Mesh, mat: Material, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


static func _ensure_shared_mats() -> void:
	if not _shared_mats.is_empty():
		return
	var wood_light := StandardMaterial3D.new()
	wood_light.albedo_color = Color(0.76, 0.50, 0.24)
	wood_light.roughness = 0.68
	_shared_mats["wood_light"] = wood_light

	var wood_dark := StandardMaterial3D.new()
	wood_dark.albedo_color = Color(0.46, 0.26, 0.12)
	wood_dark.roughness = 0.78
	_shared_mats["wood_dark"] = wood_dark

	var trim_white := StandardMaterial3D.new()
	trim_white.albedo_color = Color(0.98, 0.96, 0.90)
	trim_white.roughness = 0.35
	_shared_mats["trim_white"] = trim_white

	var trim_coral := StandardMaterial3D.new()
	trim_coral.albedo_color = Color(0.96, 0.30, 0.20)
	trim_coral.roughness = 0.35
	_shared_mats["trim_coral"] = trim_coral

	var foam_mat := StandardMaterial3D.new()
	foam_mat.albedo_color = Color(0.94, 0.99, 1.0, 0.55)
	foam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shared_mats["foam"] = foam_mat

	var flag_mat := StandardMaterial3D.new()
	flag_mat.albedo_color = Color(1.0, 0.80, 0.14)
	flag_mat.emission_enabled = true
	flag_mat.emission = Color(1.0, 0.76, 0.10)
	flag_mat.emission_energy_multiplier = 0.6
	_shared_mats["flag"] = flag_mat

	var boost_shader := Shader.new()
	boost_shader.code = """
shader_type spatial;
render_mode blend_mix, unshaded;

void fragment() {
	float v = UV.y * 4.5 + TIME * 4.2;
	float chev = abs(UV.x - 0.5) * 2.2;
	float stripe = smoothstep(0.35, 0.72, sin((v + chev) * 6.283));
	float side_fade = smoothstep(0.0, 0.14, UV.x) * smoothstep(1.0, 0.86, UV.x);
	vec3 gold = vec3(1.0, 0.86, 0.12);
	vec3 bright = vec3(1.0, 0.98, 0.75);
	ALBEDO = mix(gold, bright, stripe);
	ALPHA = side_fade * (0.25 + stripe * 0.72);
}
"""
	_shared_boost_mat = ShaderMaterial.new()
	_shared_boost_mat.shader = boost_shader


func _build_visual() -> void:
	_ensure_shared_mats()
	if monitoring:
		var shape := BoxShape3D.new()
		shape.size = Vector3(ramp_width, 2.4, 8.2)
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position = Vector3(0, 1.0, 0)
		add_child(col)

	var wood_light: StandardMaterial3D = _shared_mats["wood_light"]
	var wood_dark: StandardMaterial3D = _shared_mats["wood_dark"]
	var trim_white: StandardMaterial3D = _shared_mats["trim_white"]
	var trim_coral: StandardMaterial3D = _shared_mats["trim_coral"]
	var foam_mat: StandardMaterial3D = _shared_mats["foam"]
	var flag_mat: StandardMaterial3D = _shared_mats["flag"]

	# Sloped wooden plank deck
	var slope_deg := 16.5
	var slope_rad := deg_to_rad(slope_deg)
	var deck_len := 8.6
	var plank_count := 6
	var plank_z := (deck_len / float(plank_count)) - 0.08
	var plank_mesh := BoxMesh.new()
	plank_mesh.size = Vector3(ramp_width - 0.2, 0.22, plank_z)

	for i in range(plank_count):
		var frac := (float(i) + 0.5) / float(plank_count) - 0.5
		var local_z := frac * deck_len
		var local_y := 1.15 - local_z * tan(slope_rad)
		var mat := wood_light if (i % 2 == 0) else wood_dark
		_add_m(plank_mesh, mat, Vector3(0, local_y, local_z), Vector3(slope_deg, 0, 0))

	# Sturdy dark-wood side frame beams along ramp edges
	var rail := BoxMesh.new()
	rail.size = Vector3(0.34, 0.44, deck_len + 0.2)
	for side: float in [-1.0, 1.0]:
		_add_m(rail, wood_dark, Vector3(side * (ramp_width * 0.5), 1.24, 0.0), Vector3(slope_deg, 0, 0))

	# Shared animated glowing boost chevron strip down the center of the ramp
	var boost_plane := PlaneMesh.new()
	boost_plane.size = Vector2(ramp_width * 0.58, deck_len - 0.6)
	_add_m(boost_plane, _shared_boost_mat, Vector3(0, 1.32, 0.0), Vector3(slope_deg, 0, 0))

	# Support trusses under the high launch front (-Z)
	var support := CylinderMesh.new()
	support.top_radius = 0.22
	support.bottom_radius = 0.28
	support.height = 2.2
	support.radial_segments = 10
	support.rings = 1
	for side: float in [-1.0, 1.0]:
		_add_m(support, wood_dark, Vector3(side * (ramp_width * 0.44), 1.05, -3.4))
		_add_m(support, wood_dark, Vector3(side * (ramp_width * 0.44), 0.65, -0.5))

	# Striped floating nautical pontoons + water foam collar
	var pontoon := CapsuleMesh.new()
	pontoon.radius = 0.42
	pontoon.height = deck_len + 0.8
	pontoon.radial_segments = 10
	pontoon.rings = 4
	var band := CylinderMesh.new()
	band.top_radius = 0.45
	band.bottom_radius = 0.45
	band.height = 0.75
	band.radial_segments = 10
	band.rings = 1

	for side: float in [-1.0, 1.0]:
		var px := side * (ramp_width * 0.5 + 0.36)
		_add_m(pontoon, trim_white, Vector3(px, 0.18, 0.0), Vector3(90, 0, 0))
		for z_b in [-2.6, 0.0, 2.6]:
			_add_m(band, trim_coral, Vector3(px, 0.18, z_b), Vector3(90, 0, 0))

	# Subtle foam ring at water base
	var foam_ring := PlaneMesh.new()
	foam_ring.size = Vector2(ramp_width + 2.2, deck_len + 1.8)
	_add_m(foam_ring, foam_mat, Vector3(0, 0.06, 0.0))

	# Festive wooden launch-lip corner posts with pennant flags!
	var flag_post := CylinderMesh.new()
	flag_post.top_radius = 0.10
	flag_post.bottom_radius = 0.14
	flag_post.height = 2.2
	flag_post.radial_segments = 8
	flag_post.rings = 1
	var flag_mesh := PrismMesh.new()
	flag_mesh.size = Vector3(0.95, 0.68, 0.08)

	for side: float in [-1.0, 1.0]:
		var fx := side * (ramp_width * 0.5 + 0.05)
		_add_m(flag_post, wood_dark, Vector3(fx, 3.25, -4.05))
		_add_m(flag_mesh, flag_mat, Vector3(fx + side * 0.48, 3.95, -4.05), Vector3(0, 0, -90 * side))


func _on_body_entered(body: Node3D) -> void:
	if not NetworkManager.is_host():
		return
	if body.has_method("trigger_ramp_jump"):
		body.trigger_ramp_jump(jump_impulse, speed_boost)
