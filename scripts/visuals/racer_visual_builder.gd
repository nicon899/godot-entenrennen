class_name RacerVisualBuilder
extends RefCounted


static func build_racer_visual(duck_data, boat_data) -> Dictionary:
	var root := Node3D.new()
	root.name = "VisualRoot"

	var boat_root := Node3D.new()
	boat_root.name = "BoatRoot"
	root.add_child(boat_root)

	_build_boat(boat_root, boat_data)

	var duck_root := Node3D.new()
	duck_root.name = "DuckRoot"
	duck_root.position = Vector3(0.0, 0.58, 0.08)
	root.add_child(duck_root)

	_build_duck(duck_root, duck_data)

	# Nitro boost flame behind stern (+Z)
	var nitro_flame := _build_nitro_flame()
	nitro_flame.visible = false
	root.add_child(nitro_flame)

	# Special power golden aura
	var special_aura := _build_special_aura()
	special_aura.visible = false
	root.add_child(special_aura)

	return {
		"root": root,
		"boat_root": boat_root,
		"duck_root": duck_root,
		"nitro_flame": nitro_flame,
		"special_aura": special_aura,
	}


static func _make_mat(color: Color, roughness: float = 0.45, metallic: float = 0.05) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m


static func _add_mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO, rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scl
	parent.add_child(mi)
	return mi


static func _build_boat(parent: Node3D, boat_data) -> void:
	var hull_mat := _make_mat(boat_data.hull_color, 0.35, 0.12)
	var accent_mat := _make_mat(boat_data.accent_color, 0.35, 0.1)
	var dark_mat := _make_mat(Color(0.18, 0.2, 0.24), 0.5, 0.3)

	match boat_data.style:
		"speedboat":
			# Sleek hull
			var body := BoxMesh.new()
			body.size = Vector3(1.55, 0.52, 2.7)
			_add_mesh(parent, body, hull_mat, Vector3(0, 0.24, 0.15))
			# Pointed bow (-Z)
			var bow := PrismMesh.new()
			bow.size = Vector3(1.55, 1.35, 0.52)
			_add_mesh(parent, bow, hull_mat, Vector3(0, 0.24, -1.85), Vector3(-90, 0, 0))
			# Racing stripe
			var stripe := BoxMesh.new()
			stripe.size = Vector3(0.32, 0.06, 2.8)
			_add_mesh(parent, stripe, accent_mat, Vector3(0, 0.52, -0.25))
			# Sport windshield
			var glass_mat := _make_mat(Color(0.3, 0.8, 1.0, 0.65), 0.1, 0.2)
			glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			var shield := BoxMesh.new()
			shield.size = Vector3(1.25, 0.35, 0.12)
			_add_mesh(parent, shield, glass_mat, Vector3(0, 0.68, -0.78), Vector3(-28, 0, 0))
			# Twin thrusters
			var pipe := CylinderMesh.new()
			pipe.top_radius = 0.14
			pipe.bottom_radius = 0.16
			pipe.height = 0.45
			_add_mesh(parent, pipe, dark_mat, Vector3(-0.38, 0.34, 1.62), Vector3(90, 0, 0))
			_add_mesh(parent, pipe, dark_mat, Vector3(0.38, 0.34, 1.62), Vector3(90, 0, 0))

		"rubber":
			# Inflatable rubber dinghy ring
			var ring := TorusMesh.new()
			ring.inner_radius = 0.68
			ring.outer_radius = 1.18
			_add_mesh(parent, ring, hull_mat, Vector3(0, 0.32, 0.0), Vector3(0, 0, 0), Vector3(0.95, 1.0, 1.35))
			# Floor inside ring
			var floor_m := CylinderMesh.new()
			floor_m.top_radius = 0.82
			floor_m.bottom_radius = 0.82
			floor_m.height = 0.18
			_add_mesh(parent, floor_m, accent_mat, Vector3(0, 0.18, 0.0), Vector3.ZERO, Vector3(0.95, 1.0, 1.32))
			# Cute outboard motor
			var motor := BoxMesh.new()
			motor.size = Vector3(0.45, 0.5, 0.42)
			_add_mesh(parent, motor, dark_mat, Vector3(0, 0.4, 1.48))

		"catamaran":
			# Twin pontoons
			var pontoon := CapsuleMesh.new()
			pontoon.radius = 0.30
			pontoon.height = 3.2
			_add_mesh(parent, pontoon, hull_mat, Vector3(-0.78, 0.25, -0.05), Vector3(90, 0, 0))
			_add_mesh(parent, pontoon, hull_mat, Vector3(0.78, 0.25, -0.05), Vector3(90, 0, 0))
			# Center deck
			var deck := BoxMesh.new()
			deck.size = Vector3(1.55, 0.22, 2.05)
			_add_mesh(parent, deck, accent_mat, Vector3(0, 0.42, 0.05))
			# Rear spoiler wing
			var wing := BoxMesh.new()
			wing.size = Vector3(1.7, 0.1, 0.35)
			_add_mesh(parent, wing, hull_mat, Vector3(0, 0.92, 1.12), Vector3(10, 0, 0))
			var strut := BoxMesh.new()
			strut.size = Vector3(0.1, 0.48, 0.14)
			_add_mesh(parent, strut, dark_mat, Vector3(-0.62, 0.66, 1.12))
			_add_mesh(parent, strut, dark_mat, Vector3(0.62, 0.66, 1.12))

		_:
			# Classic cozy duck boat
			var hull := BoxMesh.new()
			hull.size = Vector3(1.65, 0.56, 2.45)
			_add_mesh(parent, hull, hull_mat, Vector3(0, 0.26, 0.12))
			var bow := PrismMesh.new()
			bow.size = Vector3(1.65, 1.05, 0.56)
			_add_mesh(parent, bow, hull_mat, Vector3(0, 0.26, -1.62), Vector3(-90, 0, 0))
			# Trim rim
			var rim := BoxMesh.new()
			rim.size = Vector3(1.75, 0.12, 2.52)
			_add_mesh(parent, rim, accent_mat, Vector3(0, 0.56, 0.12))
			# Rear motor
			var motor := BoxMesh.new()
			motor.size = Vector3(0.42, 0.52, 0.38)
			_add_mesh(parent, motor, dark_mat, Vector3(0, 0.42, 1.48))


static func _build_duck(parent: Node3D, duck_data) -> void:
	var body_mat := _make_mat(duck_data.body_color, 0.4, 0.02)
	var beak_mat := _make_mat(duck_data.beak_color, 0.35, 0.05)
	var eye_mat := _make_mat(Color(0.05, 0.05, 0.07), 0.1, 0.2)
	var shine_mat := _make_mat(Color(1.0, 1.0, 1.0), 0.1, 0.0)

	# Duck body
	var body := SphereMesh.new()
	body.radius = 0.52
	body.height = 1.04
	_add_mesh(parent, body, body_mat, Vector3(0, 0.36, 0.10), Vector3.ZERO, Vector3(0.95, 0.85, 1.2))

	# Tail tuft (+Z)
	var tail := PrismMesh.new()
	tail.size = Vector3(0.32, 0.36, 0.25)
	_add_mesh(parent, tail, body_mat, Vector3(0, 0.58, 0.68), Vector3(38, 0, 0))

	# Wings
	var wing := SphereMesh.new()
	wing.radius = 0.28
	wing.height = 0.56
	_add_mesh(parent, wing, body_mat, Vector3(-0.48, 0.38, 0.12), Vector3(0, 0, 18), Vector3(0.45, 0.72, 1.25))
	_add_mesh(parent, wing, body_mat, Vector3(0.48, 0.38, 0.12), Vector3(0, 0, -18), Vector3(0.45, 0.72, 1.25))

	# Head (-Z slightly forward)
	var head := SphereMesh.new()
	head.radius = 0.38
	head.height = 0.76
	_add_mesh(parent, head, body_mat, Vector3(0, 0.92, -0.22))

	# Beak facing -Z
	var beak := SphereMesh.new()
	beak.radius = 0.22
	beak.height = 0.44
	_add_mesh(parent, beak, beak_mat, Vector3(0, 0.86, -0.60), Vector3.ZERO, Vector3(1.1, 0.45, 1.15))

	# Eyes
	var eye := SphereMesh.new()
	eye.radius = 0.068
	eye.height = 0.136
	_add_mesh(parent, eye, eye_mat, Vector3(-0.17, 1.00, -0.52))
	_add_mesh(parent, eye, eye_mat, Vector3(0.17, 1.00, -0.52))

	var shine := SphereMesh.new()
	shine.radius = 0.025
	shine.height = 0.05
	_add_mesh(parent, shine, shine_mat, Vector3(-0.15, 1.03, -0.57))
	_add_mesh(parent, shine, shine_mat, Vector3(0.19, 1.03, -0.57))

	# Unique accessory per duck
	match duck_data.accessory:
		"crown":
			var gold := _make_mat(Color(1.0, 0.82, 0.12), 0.2, 0.75)
			var base := CylinderMesh.new()
			base.top_radius = 0.20
			base.bottom_radius = 0.17
			base.height = 0.18
			_add_mesh(parent, base, gold, Vector3(0, 1.32, -0.22))
			var gem := SphereMesh.new()
			gem.radius = 0.055
			gem.height = 0.11
			_add_mesh(parent, gem, _make_mat(Color(0.95, 0.12, 0.2), 0.15, 0.2), Vector3(0, 1.35, -0.40))
		"sunglasses":
			var shades := _make_mat(Color(0.06, 0.08, 0.12), 0.1, 0.6)
			var lens := BoxMesh.new()
			lens.size = Vector3(0.22, 0.14, 0.06)
			_add_mesh(parent, lens, shades, Vector3(-0.16, 1.00, -0.57))
			_add_mesh(parent, lens, shades, Vector3(0.16, 1.00, -0.57))
			var bridge := BoxMesh.new()
			bridge.size = Vector3(0.14, 0.04, 0.05)
			_add_mesh(parent, bridge, shades, Vector3(0, 1.02, -0.57))
		"cap":
			var cap_mat := _make_mat(Color(0.92, 0.18, 0.28), 0.45, 0.05)
			var dome := SphereMesh.new()
			dome.radius = 0.34
			dome.height = 0.68
			_add_mesh(parent, dome, cap_mat, Vector3(0, 1.14, -0.20), Vector3.ZERO, Vector3(1.0, 0.55, 1.05))
			var brim := BoxMesh.new()
			brim.size = Vector3(0.46, 0.05, 0.34)
			_add_mesh(parent, brim, cap_mat, Vector3(0, 1.15, -0.52), Vector3(10, 0, 0))
		"bow":
			var bow_mat := _make_mat(Color(0.88, 0.15, 0.32), 0.35, 0.05)
			var knot := SphereMesh.new()
			knot.radius = 0.08
			knot.height = 0.16
			_add_mesh(parent, knot, bow_mat, Vector3(0, 0.64, -0.44))
			var ear := PrismMesh.new()
			ear.size = Vector3(0.16, 0.22, 0.08)
			_add_mesh(parent, ear, bow_mat, Vector3(-0.14, 0.64, -0.44), Vector3(0, 0, 90))
			_add_mesh(parent, ear, bow_mat, Vector3(0.14, 0.64, -0.44), Vector3(0, 0, -90))


static func _build_nitro_flame() -> Node3D:
	var holder := Node3D.new()
	holder.name = "NitroFlame"
	holder.position = Vector3(0, 0.34, 1.75)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.15, 0.85, 1.0, 0.85)
	mat.emission_enabled = true
	mat.emission = Color(0.25, 0.9, 1.0)
	mat.emission_energy_multiplier = 2.6
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var cone := CylinderMesh.new()
	cone.top_radius = 0.32
	cone.bottom_radius = 0.02
	cone.height = 1.65
	_add_mesh(holder, cone, mat, Vector3(0, 0, 0.8), Vector3(90, 0, 0))
	return holder


static func _build_special_aura() -> Node3D:
	var holder := Node3D.new()
	holder.name = "SpecialAura"

	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(1.0, 0.86, 0.15, 0.75)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(1.0, 0.78, 0.08)
	ring_mat.emission_energy_multiplier = 2.5
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var ring := TorusMesh.new()
	ring.inner_radius = 1.45
	ring.outer_radius = 1.70
	_add_mesh(holder, ring, ring_mat, Vector3(0, 0.45, 0), Vector3.ZERO, Vector3(1.0, 0.7, 1.35))
	return holder
