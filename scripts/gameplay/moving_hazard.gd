class_name MovingHazard
extends Area3D

## Moving & periodic track hazards:
## - "nessie": Loch Ness Monster swimming across the track with bobbing humps
## - "lava_geyser": Volcanic vent that bubbles as warning, then erupts a tall lava column
## - "whirlpool": Spinning, patrolling vortex drifting across the lane

const Props = preload("res://scripts/race/world_props_builder.gd")

var hazard_kind: String = "nessie"
var patrol_span: float = 8.0 # Half-width of lateral movement
var move_speed: float = 1.0 # Radians/sec or cycle speed
var phase_offset: float = 0.0

var _base_pos: Vector3 = Vector3.ZERO
var _move_axis: Vector3 = Vector3.RIGHT
var _time: float = 0.0
var _use_synced_time: bool = false
var _visual_root: Node3D
var _collision: CollisionShape3D

# Nessie animation parts
var _nessie_humps: Array[Node3D] = []
var _nessie_head: Node3D = null
var _nessie_tail: Node3D = null

# Geyser animation parts
var _geyser_plume: Node3D = null
var _geyser_warn_ring: Node3D = null
var _geyser_active: bool = false

# Whirlpool parts
var _whirl_rings: Array[Node3D] = []


func setup_motion(base_pos: Vector3, right_axis: Vector3, kind: String, span: float, speed: float, phase: float) -> void:
	_base_pos = base_pos
	_move_axis = right_axis.normalized()
	hazard_kind = kind
	patrol_span = span
	move_speed = speed
	phase_offset = phase
	position = base_pos


func _ready() -> void:
	add_to_group("obstacles")
	add_to_group("moving_hazards")
	collision_layer = 2
	collision_mask = 1 | 8
	if NetworkManager.is_multiplayer and not NetworkManager.is_host():
		monitoring = false
	_time = phase_offset

	_visual_root = Node3D.new()
	add_child(_visual_root)

	match hazard_kind:
		"nessie":
			_build_nessie()
		"lava_geyser":
			_build_lava_geyser()
		_:
			_build_whirlpool()

	if monitoring:
		body_entered.connect(_on_body_entered)


func set_synced_time(race_t: float) -> void:
	_use_synced_time = true
	_time = phase_offset + race_t


func _build_nessie() -> void:
	var shape := CapsuleShape3D.new()
	shape.radius = 1.35
	shape.height = 6.2
	_collision = CollisionShape3D.new()
	_collision.shape = shape
	_collision.rotation_degrees = Vector3(90, 0, 0)
	_collision.position = Vector3(0, 1.0, 0)
	add_child(_collision)

	var skin_mat := Props.make_mat(Color(0.10, 0.54, 0.36), 0.38)
	var belly_mat := Props.make_mat(Color(0.56, 0.86, 0.54), 0.48)
	var spine_mat := Props.make_mat(Color(0.95, 0.72, 0.16), 0.35)
	var eye_mat := Props.make_emissive(Color(1.0, 0.90, 0.22), 1.4)
	var pupil_mat := Props.make_mat(Color(0.05, 0.08, 0.10), 0.2)

	# Head & gracefully curved neck (at front -Z)
	_nessie_head = Node3D.new()
	_nessie_head.position = Vector3(0, 0.0, -2.55)
	_visual_root.add_child(_nessie_head)

	var neck_low := CylinderMesh.new()
	neck_low.top_radius = 0.42
	neck_low.bottom_radius = 0.58
	neck_low.height = 2.0
	Props.add_m(_nessie_head, neck_low, skin_mat, Vector3(0, 0.95, 0.15), Vector3(12, 0, 0))

	var neck_top := CylinderMesh.new()
	neck_top.top_radius = 0.34
	neck_top.bottom_radius = 0.44
	neck_top.height = 1.6
	Props.add_m(_nessie_head, neck_top, skin_mat, Vector3(0, 2.45, -0.18), Vector3(-14, 0, 0))

	# Cute cartoon dragon/plesiosaur head
	var skull := SphereMesh.new()
	skull.radius = 0.56
	skull.height = 1.12
	Props.add_m(_nessie_head, skull, skin_mat, Vector3(0, 3.35, -0.45), Vector3.ZERO, Vector3(0.95, 0.82, 1.35))

	var snout := SphereMesh.new()
	snout.radius = 0.40
	snout.height = 0.80
	Props.add_m(_nessie_head, snout, belly_mat, Vector3(0, 3.22, -1.05), Vector3.ZERO, Vector3(0.95, 0.65, 1.15))

	# Glowing yellow eyes + pupils
	var eye := SphereMesh.new()
	eye.radius = 0.16
	eye.height = 0.32
	var pupil := SphereMesh.new()
	pupil.radius = 0.08
	pupil.height = 0.16
	for side: float in [-1.0, 1.0]:
		Props.add_m(_nessie_head, eye, eye_mat, Vector3(side * 0.36, 3.55, -0.78))
		Props.add_m(_nessie_head, pupil, pupil_mat, Vector3(side * 0.38, 3.55, -0.90))

	# Playful crest spikes down the neck
	var spike := PrismMesh.new()
	spike.size = Vector3(0.20, 0.45, 0.32)
	for i in range(4):
		Props.add_m(_nessie_head, spike, spine_mat, Vector3(0, 1.3 + float(i) * 0.58, 0.35 - float(i) * 0.12), Vector3(-35, 0, 0))

	# 3 undulating green humps emerging from the water
	_nessie_humps.clear()
	var hump_z := [-0.85, 0.75, 2.25]
	var hump_r := [0.95, 0.82, 0.62]
	for i in range(3):
		var h_node := Node3D.new()
		h_node.position = Vector3(0, 0.0, hump_z[i])
		_visual_root.add_child(h_node)

		var dome := SphereMesh.new()
		dome.radius = hump_r[i]
		dome.height = hump_r[i] * 2.0
		Props.add_m(h_node, dome, skin_mat, Vector3(0, 0.20, 0), Vector3.ZERO, Vector3(0.85, 0.92, 1.25))
		Props.add_m(h_node, spike, spine_mat, Vector3(0, hump_r[i] + 0.15, 0))
		_nessie_humps.append(h_node)

	# Swishing tail at back (+Z)
	_nessie_tail = Node3D.new()
	_nessie_tail.position = Vector3(0, 0.35, 3.25)
	_visual_root.add_child(_nessie_tail)
	var tail_cone := CylinderMesh.new()
	tail_cone.top_radius = 0.06
	tail_cone.bottom_radius = 0.36
	tail_cone.height = 1.65
	Props.add_m(_nessie_tail, tail_cone, skin_mat, Vector3(0, 0.55, 0.55), Vector3(52, 0, 0))


func _build_lava_geyser() -> void:
	var shape := CylinderShape3D.new()
	shape.radius = 2.15
	shape.height = 9.0
	_collision = CollisionShape3D.new()
	_collision.shape = shape
	_collision.position = Vector3(0, 4.2, 0)
	add_child(_collision)

	var basalt_mat := Props.make_mat(Color(0.18, 0.15, 0.18), 0.92)
	var core_mat := Props.make_emissive(Color(1.0, 0.36, 0.06), 2.4)
	var warn_mat := Props.make_emissive(Color(1.0, 0.78, 0.14), 2.2, 0.72)
	var plume_mat := Props.make_emissive(Color(1.0, 0.42, 0.08), 3.0, 0.92)
	var plume_core_mat := Props.make_emissive(Color(1.0, 0.92, 0.34), 3.4, 0.95)

	# Basalt volcanic vent ring sitting in water
	var crater := CylinderMesh.new()
	crater.top_radius = 1.85
	crater.bottom_radius = 2.55
	crater.height = 0.85
	Props.add_m(_visual_root, crater, basalt_mat, Vector3(0, 0.25, 0))

	var magma_pool := CylinderMesh.new()
	magma_pool.top_radius = 1.45
	magma_pool.bottom_radius = 1.45
	magma_pool.height = 0.20
	Props.add_m(_visual_root, magma_pool, core_mat, Vector3(0, 0.62, 0))

	# Warning pulsing ring
	_geyser_warn_ring = Node3D.new()
	_visual_root.add_child(_geyser_warn_ring)
	var torus := TorusMesh.new()
	torus.inner_radius = 1.65
	torus.outer_radius = 2.15
	Props.add_m(_geyser_warn_ring, torus, warn_mat, Vector3(0, 0.72, 0))

	# Tall erupting lava column
	_geyser_plume = Node3D.new()
	_geyser_plume.visible = false
	_visual_root.add_child(_geyser_plume)

	var col_outer := CylinderMesh.new()
	col_outer.top_radius = 1.35
	col_outer.bottom_radius = 1.75
	col_outer.height = 8.6
	Props.add_m(_geyser_plume, col_outer, plume_mat, Vector3(0, 4.4, 0))

	var col_inner := CylinderMesh.new()
	col_inner.top_radius = 0.75
	col_inner.bottom_radius = 0.95
	col_inner.height = 9.2
	Props.add_m(_geyser_plume, col_inner, plume_core_mat, Vector3(0, 4.7, 0))

	var cap := SphereMesh.new()
	cap.radius = 1.75
	cap.height = 3.2
	Props.add_m(_geyser_plume, cap, plume_core_mat, Vector3(0, 8.7, 0))


func _build_whirlpool() -> void:
	var shape := CylinderShape3D.new()
	shape.radius = 2.25
	shape.height = 2.4
	_collision = CollisionShape3D.new()
	_collision.shape = shape
	_collision.position = Vector3(0, 0.8, 0)
	add_child(_collision)

	var ring_a := Props.make_emissive(Color(0.24, 0.92, 1.0), 1.4, 0.78)
	var ring_b := Props.make_emissive(Color(0.95, 0.99, 1.0), 1.6, 0.82)
	var core_mat := Props.make_mat(Color(0.03, 0.14, 0.28), 0.25)

	var disc := CylinderMesh.new()
	disc.top_radius = 2.1
	disc.bottom_radius = 1.2
	disc.height = 0.22
	Props.add_m(_visual_root, disc, core_mat, Vector3(0, 0.12, 0))

	_whirl_rings.clear()
	for i in range(3):
		var holder := Node3D.new()
		_visual_root.add_child(holder)
		var r := 0.85 + float(i) * 0.62
		var t := TorusMesh.new()
		t.inner_radius = r - 0.14
		t.outer_radius = r + 0.14
		Props.add_m(holder, t, ring_a if (i % 2 == 0) else ring_b, Vector3(0, 0.22 + float(i) * 0.14, 0))
		# Foam chunks riding the vortex
		var foam := SphereMesh.new()
		foam.radius = 0.26
		foam.height = 0.52
		for k in range(3):
			var a := float(k) * (TAU / 3.0)
			Props.add_m(holder, foam, ring_b, Vector3(cos(a) * r, 0.36 + float(i) * 0.14, sin(a) * r))
		_whirl_rings.append(holder)


func _physics_process(delta: float) -> void:
	if not _use_synced_time:
		_time += delta

	match hazard_kind:
		"nessie":
			_update_nessie(delta)
		"lava_geyser":
			_update_lava_geyser()
		_:
			_update_whirlpool(delta)


func _update_nessie(delta: float) -> void:
	var t_val := _time * move_speed
	var offset := sin(t_val) * patrol_span
	var vel_sign := cos(t_val)
	position = _base_pos + _move_axis * offset

	# Face swim direction smoothly along the lateral axis
	var swim_dir := _move_axis * (1.0 if vel_sign >= 0.0 else -1.0)
	var target_yaw := atan2(-swim_dir.x, -swim_dir.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, minf(1.0, delta * 8.0))

	if _nessie_head:
		_nessie_head.position.y = sin(_time * 3.4) * 0.28
		_nessie_head.rotation.x = sin(_time * 2.6) * 0.14
	for i in range(_nessie_humps.size()):
		_nessie_humps[i].position.y = sin(_time * 3.8 - float(i) * 1.1) * 0.34
	if _nessie_tail:
		_nessie_tail.rotation.y = sin(_time * 6.5) * 0.45


func _update_lava_geyser() -> void:
	var cycle := fposmod(_time * move_speed, 1.0)
	if cycle < 0.48:
		# Dormant & safe to cross
		_geyser_active = false
		_geyser_plume.visible = false
		_geyser_warn_ring.visible = false
	elif cycle < 0.68:
		# Warning: bubbling & glowing bright!
		_geyser_active = false
		_geyser_plume.visible = false
		_geyser_warn_ring.visible = true
		var p := (cycle - 0.48) / 0.20
		var s := 0.85 + p * 0.45 + sin(_time * 28.0) * 0.08
		_geyser_warn_ring.scale = Vector3(s, 1.0, s)
	else:
		# Erupting lava column!
		_geyser_active = true
		_geyser_warn_ring.visible = true
		_geyser_plume.visible = true
		var erupt_p := (cycle - 0.68) / 0.32
		var h_scale := sin(erupt_p * PI) * 1.15
		h_scale = clampf(h_scale, 0.15, 1.05)
		var wobble := 1.0 + sin(_time * 32.0) * 0.08
		_geyser_plume.scale = Vector3(wobble, h_scale, wobble)

	if _collision:
		_collision.disabled = not _geyser_active


func _update_whirlpool(delta: float) -> void:
	var offset := sin(_time * move_speed) * patrol_span
	position = _base_pos + _move_axis * offset
	for i in range(_whirl_rings.size()):
		var dir := 1.0 if (i % 2 == 0) else -1.0
		_whirl_rings[i].rotate_y(delta * (4.5 + float(i) * 2.2) * dir)


func _on_body_entered(body: Node3D) -> void:
	if not NetworkManager.is_host():
		return
	if hazard_kind == "lava_geyser" and not _geyser_active:
		return
	if body.has_method("is_ignoring_obstacles") and body.is_ignoring_obstacles():
		return
	if body.has_method("trigger_stun"):
		var push_dir := body.global_position - global_position
		push_dir.y = 0.0
		if push_dir.length() > 0.01:
			body.global_position += push_dir.normalized() * 1.25
		var msg := "Nessie!" if hazard_kind == "nessie" else ("Verbrannt!" if hazard_kind == "lava_geyser" else "Strudel!")
		body.trigger_stun(msg, "obstacle")
