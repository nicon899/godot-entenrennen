class_name TrackObstacle
extends Area3D

var obstacle_kind: String = "rock"
var _bob_phase: float = 0.0
var _visual_root: Node3D


func _ready() -> void:
	add_to_group("obstacles")
	collision_layer = 2
	collision_mask = 1 | 8
	_bob_phase = randf() * TAU
	_build_visual()
	body_entered.connect(_on_body_entered)


func _build_visual() -> void:
	_visual_root = Node3D.new()
	add_child(_visual_root)

	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()

	match obstacle_kind:
		"log":
			shape.radius = 1.55
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(0.42, 0.26, 0.14)
			mat.roughness = 0.85
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.55
			cyl.bottom_radius = 0.62
			cyl.height = 3.2
			var mi := MeshInstance3D.new()
			mi.mesh = cyl
			mi.material_override = mat
			mi.rotation_degrees = Vector3(0, 0, 90)
			mi.position = Vector3(0, 0.32, 0)
			_visual_root.add_child(mi)

		"buoy":
			shape.radius = 1.35
			var red_mat := StandardMaterial3D.new()
			red_mat.albedo_color = Color(0.95, 0.20, 0.15)
			red_mat.roughness = 0.35
			var white_mat := StandardMaterial3D.new()
			white_mat.albedo_color = Color(0.98, 0.98, 0.98)
			white_mat.roughness = 0.35

			var base := CylinderMesh.new()
			base.top_radius = 0.85
			base.bottom_radius = 1.05
			base.height = 1.4
			var mi1 := MeshInstance3D.new()
			mi1.mesh = base
			mi1.material_override = red_mat
			mi1.position = Vector3(0, 0.65, 0)
			_visual_root.add_child(mi1)

			var stripe := CylinderMesh.new()
			stripe.top_radius = 0.92
			stripe.bottom_radius = 0.96
			stripe.height = 0.42
			var mi2 := MeshInstance3D.new()
			mi2.mesh = stripe
			mi2.material_override = white_mat
			mi2.position = Vector3(0, 0.72, 0)
			_visual_root.add_child(mi2)

		_:
			# Rock
			shape.radius = 1.55
			var rock_mat := StandardMaterial3D.new()
			rock_mat.albedo_color = Color(0.46, 0.49, 0.52)
			rock_mat.roughness = 0.92
			var rock := SphereMesh.new()
			rock.radius = 1.35
			rock.height = 2.1
			var mi := MeshInstance3D.new()
			mi.mesh = rock
			mi.material_override = rock_mat
			mi.scale = Vector3(1.15, 0.85, 1.0)
			mi.position = Vector3(0, 0.42, 0)
			_visual_root.add_child(mi)

	col.shape = shape
	col.position = Vector3(0, 0.65, 0)
	add_child(col)


func _process(delta: float) -> void:
	if obstacle_kind == "rock":
		return
	_bob_phase += delta * 2.2
	_visual_root.position.y = sin(_bob_phase) * 0.12
	_visual_root.rotation.z = sin(_bob_phase * 0.8) * 0.08


func _on_body_entered(body: Node3D) -> void:
	if not NetworkManager.is_host():
		return
	if body.has_method("is_ignoring_obstacles") and body.is_ignoring_obstacles():
		return
	if body.has_method("trigger_stun"):
		# Slight push away so boat does not sit inside obstacle
		var push_dir := body.global_position - global_position
		push_dir.y = 0.0
		if push_dir.length() > 0.01:
			body.global_position += push_dir.normalized() * 0.9
		body.trigger_stun("Autsch!", "obstacle")
