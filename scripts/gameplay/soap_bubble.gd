class_name SoapBubble
extends Area3D

signal collected(bubble_index: int)

const RESPAWN_TIME: float = 5.0

var bubble_index: int = -1

var _mesh_instance: MeshInstance3D
var _highlight_instance: MeshInstance3D
var _collision: CollisionShape3D
var _active: bool = true
var _respawn_timer: float = 0.0
var _bob_phase: float = 0.0
var _spawn_position: Vector3 = Vector3.ZERO


func _ready() -> void:
	add_to_group("soap_bubbles")
	collision_layer = 4
	collision_mask = 1
	_bob_phase = randf() * TAU
	_spawn_position = position

	_build_visual()
	body_entered.connect(_on_body_entered)


func is_active() -> bool:
	return _active


func collect_by(body: Node3D) -> void:
	if not _active:
		return
	if not NetworkManager.is_host():
		return
	if body.has_method("collect_soap_bubble"):
		body.collect_soap_bubble(GameData.BUBBLE_ENERGY_GAIN)
		_set_active(false)
		_respawn_timer = RESPAWN_TIME
		if bubble_index >= 0:
			emit_signal("collected", bubble_index)


func force_collect_visual() -> void:
	_set_active(false)
	_respawn_timer = RESPAWN_TIME


func _build_visual() -> void:
	var shape := SphereShape3D.new()
	shape.radius = 1.05
	_collision = CollisionShape3D.new()
	_collision.shape = shape
	add_child(_collision)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.68, 0.92, 1.0, 0.48)
	mat.emission_enabled = true
	mat.emission = Color(0.55, 0.85, 1.0)
	mat.emission_energy_multiplier = 0.85
	mat.roughness = 0.05
	mat.metallic = 0.35
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.rim_enabled = true
	mat.rim = 0.9
	mat.rim_tint = 0.8

	var sphere := SphereMesh.new()
	sphere.radius = 0.85
	sphere.height = 1.7
	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.mesh = sphere
	_mesh_instance.material_override = mat
	add_child(_mesh_instance)

	# Glossy specular dot on the bubble
	var shine_mat := StandardMaterial3D.new()
	shine_mat.albedo_color = Color(1.0, 0.95, 1.0, 0.85)
	shine_mat.emission_enabled = true
	shine_mat.emission = Color(1.0, 0.9, 1.0)
	shine_mat.emission_energy_multiplier = 1.6
	shine_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shine_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var dot := SphereMesh.new()
	dot.radius = 0.20
	dot.height = 0.40
	_highlight_instance = MeshInstance3D.new()
	_highlight_instance.mesh = dot
	_highlight_instance.material_override = shine_mat
	_highlight_instance.position = Vector3(0.32, 0.38, 0.32)
	add_child(_highlight_instance)


func _process(delta: float) -> void:
	if not _active:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			position = _spawn_position
			_set_active(true)
		return

	_bob_phase += delta * 2.8
	position.y = _spawn_position.y + sin(_bob_phase) * 0.25
	var pulse := 1.0 + sin(_bob_phase * 1.5) * 0.06
	_mesh_instance.scale = Vector3(pulse, 1.0 / pulse, pulse)
	rotate_y(delta * 1.1)


func _on_body_entered(body: Node3D) -> void:
	collect_by(body)


func _set_active(value: bool) -> void:
	_active = value
	visible = value
	if _collision:
		_collision.set_deferred("disabled", not value)
