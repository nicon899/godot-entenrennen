class_name SoapBubble
extends Area3D

signal collected(bubble_index: int)

const RESPAWN_TIME: float = 5.0

static var _shared_bubble_mesh: SphereMesh = null
static var _shared_bubble_mat: StandardMaterial3D = null
static var _shared_dot_mesh: SphereMesh = null
static var _shared_dot_mat: StandardMaterial3D = null
static var _shared_col_shape: SphereShape3D = null

var bubble_index: int = -1

var _visual_root: Node3D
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
	monitorable = false
	if NetworkManager.is_multiplayer and not NetworkManager.is_host():
		monitoring = false
	_bob_phase = randf() * TAU
	_spawn_position = position

	_build_visual()
	if monitoring:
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


static func _ensure_shared_resources() -> void:
	if _shared_bubble_mesh != null:
		return
	_shared_col_shape = SphereShape3D.new()
	_shared_col_shape.radius = 1.05

	_shared_bubble_mat = StandardMaterial3D.new()
	_shared_bubble_mat.albedo_color = Color(0.68, 0.92, 1.0, 0.48)
	_shared_bubble_mat.emission_enabled = true
	_shared_bubble_mat.emission = Color(0.55, 0.85, 1.0)
	_shared_bubble_mat.emission_energy_multiplier = 0.85
	_shared_bubble_mat.roughness = 0.05
	_shared_bubble_mat.metallic = 0.35
	_shared_bubble_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shared_bubble_mat.rim_enabled = true
	_shared_bubble_mat.rim = 0.9
	_shared_bubble_mat.rim_tint = 0.8

	_shared_bubble_mesh = SphereMesh.new()
	_shared_bubble_mesh.radius = 0.85
	_shared_bubble_mesh.height = 1.7
	_shared_bubble_mesh.radial_segments = 14
	_shared_bubble_mesh.rings = 8

	_shared_dot_mat = StandardMaterial3D.new()
	_shared_dot_mat.albedo_color = Color(1.0, 0.95, 1.0, 0.85)
	_shared_dot_mat.emission_enabled = true
	_shared_dot_mat.emission = Color(1.0, 0.9, 1.0)
	_shared_dot_mat.emission_energy_multiplier = 1.6
	_shared_dot_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shared_dot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_shared_dot_mesh = SphereMesh.new()
	_shared_dot_mesh.radius = 0.20
	_shared_dot_mesh.height = 0.40
	_shared_dot_mesh.radial_segments = 8
	_shared_dot_mesh.rings = 5


func _build_visual() -> void:
	_ensure_shared_resources()

	if monitoring:
		_collision = CollisionShape3D.new()
		_collision.shape = _shared_col_shape
		add_child(_collision)

	_visual_root = Node3D.new()
	add_child(_visual_root)

	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.mesh = _shared_bubble_mesh
	_mesh_instance.material_override = _shared_bubble_mat
	_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual_root.add_child(_mesh_instance)

	_highlight_instance = MeshInstance3D.new()
	_highlight_instance.mesh = _shared_dot_mesh
	_highlight_instance.material_override = _shared_dot_mat
	_highlight_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_highlight_instance.position = Vector3(0.32, 0.38, 0.32)
	_visual_root.add_child(_highlight_instance)


func _process(delta: float) -> void:
	if not _active:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			position = _spawn_position
			_set_active(true)
		return

	_bob_phase += delta * 2.8
	# Animate child visual only so the Area3D physics broadphase does not rebuild every frame!
	_visual_root.position.y = sin(_bob_phase) * 0.25
	var pulse := 1.0 + sin(_bob_phase * 1.5) * 0.06
	_mesh_instance.scale = Vector3(pulse, 1.0 / pulse, pulse)
	_visual_root.rotate_y(delta * 1.1)


func _on_body_entered(body: Node3D) -> void:
	collect_by(body)


func _set_active(value: bool) -> void:
	_active = value
	visible = value
	if _collision:
		_collision.set_deferred("disabled", not value)
