class_name WaterSurfaceZone
extends Area3D

# "fast" = fliessendes Wasser (Strömung, schneller)
# "slow" = flacher Wasserstand (Sandbank, langsamer)
var zone_kind: String = "fast"
var zone_width: float = 9.5
var zone_length: float = 28.0


func _ready() -> void:
	add_to_group("surface_zones")
	collision_layer = 32
	collision_mask = 1
	_build_visual()
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _build_visual() -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(zone_width, 3.0, zone_length)
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(0, 0.8, 0)
	add_child(col)

	var plane := PlaneMesh.new()
	plane.size = Vector2(zone_width, zone_length)

	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.position = Vector3(0, 0.08, 0)

	if zone_kind == "fast":
		# Animated bright flowing rapid current with forward chevron stripes
		var shader := Shader.new()
		shader.code = """
shader_type spatial;
render_mode blend_mix, unshaded;

void fragment() {
	float v = UV.y * 8.0 + TIME * 4.5;
	float chev = abs(UV.x - 0.5) * 2.5;
	float stripe = smoothstep(0.45, 0.78, sin((v + chev) * 6.283));
	vec3 base_c = vec3(0.12, 0.86, 1.0);
	vec3 foam_c = vec3(0.92, 1.0, 1.0);
	ALBEDO = mix(base_c, foam_c, stripe * 0.75);
	ALPHA = 0.52 + stripe * 0.30;
}
"""
		var smat := ShaderMaterial.new()
		smat.shader = shader
		mi.material_override = smat
	else:
		# Shallow sandy water (flacher Wasserstand) with pebbles/reeds on edges
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.84, 0.74, 0.44, 0.72)
		mat.roughness = 0.85
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mi.material_override = mat

		# Decorative shallow sand mounds & reed tufts along the sides
		var reed_mat := StandardMaterial3D.new()
		reed_mat.albedo_color = Color(0.28, 0.58, 0.22)
		var reed_mesh := CylinderMesh.new()
		reed_mesh.top_radius = 0.06
		reed_mesh.bottom_radius = 0.14
		reed_mesh.height = 1.6
		var count := int(zone_length / 8.0)
		for i in range(count):
			var z_pos := -zone_length * 0.45 + float(i) * 8.0
			for side in [-1.0, 1.0]:
				var rmi := MeshInstance3D.new()
				rmi.mesh = reed_mesh
				rmi.material_override = reed_mat
				rmi.position = Vector3(side * (zone_width * 0.46), 0.65, z_pos)
				add_child(rmi)

	add_child(mi)


func _on_body_entered(body: Node3D) -> void:
	if body.has_method("enter_surface_zone"):
		body.enter_surface_zone(zone_kind)


func _on_body_exited(body: Node3D) -> void:
	if body.has_method("exit_surface_zone"):
		body.exit_surface_zone(zone_kind)
