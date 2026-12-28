class_name TrackObstacle
extends Area3D

var obstacle_kind: String = "rock"
var _bob_phase: float = 0.0
var _visual_root: Node3D

static var _shared: Dictionary = {}


func _ready() -> void:
	add_to_group("obstacles")
	collision_layer = 2
	collision_mask = 1 | 8
	if NetworkManager.is_multiplayer and not NetworkManager.is_host():
		monitoring = false
	_bob_phase = randf() * TAU
	_build_visual()
	if monitoring:
		body_entered.connect(_on_body_entered)


static func _ensure_shared() -> void:
	if not _shared.is_empty():
		return
	var log_mat := StandardMaterial3D.new()
	log_mat.albedo_color = Color(0.42, 0.26, 0.14)
	log_mat.roughness = 0.85
	var log_mesh := CylinderMesh.new()
	log_mesh.top_radius = 0.55
	log_mesh.bottom_radius = 0.62
	log_mesh.height = 3.2
	log_mesh.radial_segments = 10
	log_mesh.rings = 1

	var red_mat := StandardMaterial3D.new()
	red_mat.albedo_color = Color(0.95, 0.20, 0.15)
	red_mat.roughness = 0.35
	var white_mat := StandardMaterial3D.new()
	white_mat.albedo_color = Color(0.98, 0.98, 0.98)
	white_mat.roughness = 0.35
	var buoy_base := CylinderMesh.new()
	buoy_base.top_radius = 0.85
	buoy_base.bottom_radius = 1.05
	buoy_base.height = 1.4
	buoy_base.radial_segments = 12
	buoy_base.rings = 1
	var buoy_stripe := CylinderMesh.new()
	buoy_stripe.top_radius = 0.92
	buoy_stripe.bottom_radius = 0.96
	buoy_stripe.height = 0.42
	buoy_stripe.radial_segments = 12
	buoy_stripe.rings = 1

	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.46, 0.49, 0.52)
	rock_mat.roughness = 0.92
	var rock_mesh := SphereMesh.new()
	rock_mesh.radius = 1.35
	rock_mesh.height = 2.1
	rock_mesh.radial_segments = 12
	rock_mesh.rings = 7

	_shared = {
		"log_mat": log_mat,
		"log_mesh": log_mesh,
		"red_mat": red_mat,
		"white_mat": white_mat,
		"buoy_base": buoy_base,
		"buoy_stripe": buoy_stripe,
		"rock_mat": rock_mat,
		"rock_mesh": rock_mesh,
	}


func _build_visual() -> void:
	_ensure_shared()
	_visual_root = Node3D.new()
	add_child(_visual_root)

	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()

	match obstacle_kind:
		"log":
			shape.radius = 1.55
			var mi := MeshInstance3D.new()
			mi.mesh = _shared["log_mesh"]
			mi.material_override = _shared["log_mat"]
			mi.rotation_degrees = Vector3(0, 0, 90)
			mi.position = Vector3(0, 0.32, 0)
			_visual_root.add_child(mi)

		"buoy":
			shape.radius = 1.35
			var mi1 := MeshInstance3D.new()
			mi1.mesh = _shared["buoy_base"]
			mi1.material_override = _shared["red_mat"]
			mi1.position = Vector3(0, 0.65, 0)
			_visual_root.add_child(mi1)

			var mi2 := MeshInstance3D.new()
			mi2.mesh = _shared["buoy_stripe"]
			mi2.material_override = _shared["white_mat"]
			mi2.position = Vector3(0, 0.72, 0)
			_visual_root.add_child(mi2)

		_:
			shape.radius = 1.55
			var mi := MeshInstance3D.new()
			mi.mesh = _shared["rock_mesh"]
			mi.material_override = _shared["rock_mat"]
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
