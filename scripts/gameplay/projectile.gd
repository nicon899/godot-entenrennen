class_name BubbleProjectile
extends Area3D

const SIMPLE_SPEED: float = 52.0
const SIMPLE_LIFETIME: float = 1.15 # Limited straight range (~60m)

const HOMING_SPEED: float = 60.0
const HOMING_LIFETIME: float = 3.5
const HOMING_TURN_RATE: float = 8.2
const HOMING_RANGE: float = 58.0

var shooter: Node3D = null
var direction: Vector3 = Vector3.FORWARD
var racers_ref: Array = []
var is_homing: bool = false
var custom_lifetime: float = 0.0
var is_visual_only: bool = false

var _locked_target: Node3D = null
var _age: float = 0.0
var _mesh: MeshInstance3D
var _ring: MeshInstance3D


func set_locked_target(target: Node3D) -> void:
	_locked_target = target
	is_homing = true
	custom_lifetime = 6.0


func _ready() -> void:
	collision_layer = 8
	collision_mask = 1 | 2 # Racers and obstacles
	_build_visual()
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)


func _build_visual() -> void:
	var shape := SphereShape3D.new()
	shape.radius = 0.85 if is_homing else 0.65
	var col := CollisionShape3D.new()
	col.shape = shape
	add_child(col)

	var mat := StandardMaterial3D.new()
	if is_homing:
		mat.albedo_color = Color(1.0, 0.25, 0.72, 0.94)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.18, 0.62)
		mat.emission_energy_multiplier = 2.8
	else:
		mat.albedo_color = Color(0.32, 0.88, 1.0, 0.90)
		mat.emission_enabled = true
		mat.emission = Color(0.25, 0.84, 1.0)
		mat.emission_energy_multiplier = 2.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var sphere := SphereMesh.new()
	var rad := 0.58 if is_homing else 0.42
	sphere.radius = rad
	sphere.height = rad * 2.0
	_mesh = MeshInstance3D.new()
	_mesh.mesh = sphere
	_mesh.material_override = mat
	add_child(_mesh)

	if is_homing:
		var ring_mat := StandardMaterial3D.new()
		ring_mat.albedo_color = Color(1.0, 0.88, 0.22, 0.9)
		ring_mat.emission_enabled = true
		ring_mat.emission = Color(1.0, 0.82, 0.16)
		ring_mat.emission_energy_multiplier = 2.4
		ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var torus := TorusMesh.new()
		torus.inner_radius = 0.68
		torus.outer_radius = 0.82
		_ring = MeshInstance3D.new()
		_ring.mesh = torus
		_ring.material_override = ring_mat
		add_child(_ring)


func _physics_process(delta: float) -> void:
	_age += delta
	var max_life := custom_lifetime if custom_lifetime > 0.0 else (HOMING_LIFETIME if is_homing else SIMPLE_LIFETIME)
	if _age >= max_life:
		queue_free()
		return

	if is_homing:
		if _locked_target == null or not is_instance_valid(_locked_target):
			_locked_target = _find_homing_target()
		if _locked_target != null:
			var to_target := _locked_target.global_position - global_position
			to_target.y = 0.0
			if to_target.length() > 0.1:
				var desired := to_target.normalized()
				direction = direction.slerp(desired, minf(1.0, delta * HOMING_TURN_RATE)).normalized()

	var spd := HOMING_SPEED if is_homing else SIMPLE_SPEED
	global_position += direction * spd * delta
	if is_homing and _locked_target != null and is_instance_valid(_locked_target):
		global_position.y = lerpf(global_position.y, _locked_target.global_position.y + 0.95, minf(1.0, delta * 8.0))

	if _mesh:
		_mesh.rotate_x(delta * 10.0)
	if _ring:
		_ring.rotate_y(delta * 8.0)
		_ring.rotate_x(delta * 6.0)


func _find_homing_target() -> Node3D:
	var best: Node3D = null
	var best_score: float = INF
	for r in racers_ref:
		if r == null or not is_instance_valid(r) or r == shooter:
			continue
		var diff: Vector3 = r.global_position - global_position
		diff.y = 0.0
		var dist := diff.length()
		if dist < 1.2 or dist > HOMING_RANGE:
			continue
		var dot := direction.dot(diff.normalized())
		if dot > 0.35:
			# Prefer targets closest and most directly ahead
			var score := dist * (1.45 - dot)
			if score < best_score:
				best_score = score
				best = r
	return best


func _on_body_entered(body: Node3D) -> void:
	if body == shooter:
		return
	if body.has_method("trigger_stun"):
		if not is_visual_only:
			body.trigger_stun("Plattsch!")
		queue_free()


func _on_area_entered(area: Area3D) -> void:
	if area.is_in_group("obstacles"):
		queue_free()
