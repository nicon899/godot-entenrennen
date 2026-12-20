class_name BubbleProjectile
extends Area3D

const SPEED: float = 54.0
const LIFETIME: float = 3.2
const HOMING_TURN_RATE: float = 2.8
const HOMING_RANGE: float = 36.0

var shooter: Node3D = null
var direction: Vector3 = Vector3.FORWARD
var racers_ref: Array = []
var _age: float = 0.0
var _mesh: MeshInstance3D


func _ready() -> void:
	collision_layer = 8
	collision_mask = 1 | 2 # Racers and obstacles
	_build_visual()
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)


func _build_visual() -> void:
	var shape := SphereShape3D.new()
	shape.radius = 0.72
	var col := CollisionShape3D.new()
	col.shape = shape
	add_child(col)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.35, 0.75, 0.9)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.25, 0.65)
	mat.emission_energy_multiplier = 2.4
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var sphere := SphereMesh.new()
	sphere.radius = 0.52
	sphere.height = 1.04
	_mesh = MeshInstance3D.new()
	_mesh.mesh = sphere
	_mesh.material_override = mat
	add_child(_mesh)


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= LIFETIME:
		queue_free()
		return

	# Gentle homing toward nearest rival ahead in a forward cone
	var best_target: Node3D = _find_homing_target()
	if best_target != null:
		var to_target := best_target.global_position - global_position
		to_target.y = 0.0
		if to_target.length() > 0.1:
			var desired := to_target.normalized()
			direction = direction.slerp(desired, minf(1.0, delta * HOMING_TURN_RATE)).normalized()

	global_position += direction * SPEED * delta
	global_position.y = 0.95
	if _mesh:
		_mesh.rotate_x(delta * 10.0)


func _find_homing_target() -> Node3D:
	var best: Node3D = null
	var best_dist: float = HOMING_RANGE
	for r in racers_ref:
		if r == null or not is_instance_valid(r) or r == shooter:
			continue
		var diff: Vector3 = r.global_position - global_position
		diff.y = 0.0
		var dist := diff.length()
		if dist < 1.0 or dist > best_dist:
			continue
		var dot := direction.dot(diff.normalized())
		if dot > 0.62:
			best_dist = dist
			best = r
	return best


func _on_body_entered(body: Node3D) -> void:
	if body == shooter:
		return
	if body.has_method("trigger_stun"):
		body.trigger_stun("Abgeschossen!")
		queue_free()


func _on_area_entered(area: Area3D) -> void:
	if area.is_in_group("obstacles"):
		queue_free()
