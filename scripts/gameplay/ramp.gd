class_name JumpRamp
extends Area3D

var ramp_width: float = 6.5
var jump_impulse: float = 13.5
var speed_boost: float = 6.0


func _ready() -> void:
	add_to_group("ramps")
	collision_layer = 16
	collision_mask = 1
	_build_visual()
	body_entered.connect(_on_body_entered)


func _build_visual() -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(ramp_width, 2.2, 7.5)
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(0, 1.0, 0)
	add_child(col)

	# Sloped wooden/neon ramp deck
	var deck_mat := StandardMaterial3D.new()
	deck_mat.albedo_color = Color(1.0, 0.56, 0.10)
	deck_mat.roughness = 0.35

	var stripe_mat := StandardMaterial3D.new()
	stripe_mat.albedo_color = Color(1.0, 0.94, 0.22)
	stripe_mat.emission_enabled = true
	stripe_mat.emission = Color(1.0, 0.85, 0.15)
	stripe_mat.emission_energy_multiplier = 1.4

	var deck := BoxMesh.new()
	deck.size = Vector3(ramp_width, 0.32, 8.2)
	var mi := MeshInstance3D.new()
	mi.mesh = deck
	mi.material_override = deck_mat
	mi.position = Vector3(0, 0.85, 0)
	mi.rotation_degrees = Vector3(16.0, 0, 0) # rises toward -Z (forward)
	add_child(mi)

	# Glowing chevron stripes on ramp
	for z_off in [-2.2, 0.0, 2.2]:
		var s_mesh := BoxMesh.new()
		s_mesh.size = Vector3(ramp_width * 0.72, 0.08, 0.55)
		var smi := MeshInstance3D.new()
		smi.mesh = s_mesh
		smi.material_override = stripe_mat
		smi.position = Vector3(0, 1.05 - z_off * 0.28, z_off)
		smi.rotation_degrees = Vector3(16.0, 0, 0)
		add_child(smi)

	# Side pontoon floats
	var float_mat := StandardMaterial3D.new()
	float_mat.albedo_color = Color(0.95, 0.22, 0.18)
	var pontoon := CylinderMesh.new()
	pontoon.top_radius = 0.36
	pontoon.bottom_radius = 0.36
	pontoon.height = 8.4
	for side in [-1.0, 1.0]:
		var pmi := MeshInstance3D.new()
		pmi.mesh = pontoon
		pmi.material_override = float_mat
		pmi.position = Vector3(side * (ramp_width * 0.5 + 0.2), 0.2, 0)
		pmi.rotation_degrees = Vector3(90, 0, 0)
		add_child(pmi)


func _on_body_entered(body: Node3D) -> void:
	if body.has_method("trigger_ramp_jump"):
		body.trigger_ramp_jump(jump_impulse, speed_boost)
