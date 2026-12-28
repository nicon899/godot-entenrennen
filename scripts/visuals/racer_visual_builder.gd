class_name RacerVisualBuilder
extends RefCounted


static func build_racer_visual(duck_data, boat_data) -> Dictionary:
	var root := Node3D.new()
	root.name = "VisualRoot"

	var boat_root := Node3D.new()
	boat_root.name = "BoatRoot"
	root.add_child(boat_root)

	var boat_parts := _build_boat(boat_root, boat_data)

	var duck_root := Node3D.new()
	duck_root.name = "DuckRoot"
	duck_root.position = Vector3(0.0, 0.56, 0.08)
	root.add_child(duck_root)

	var duck_parts := _build_duck(duck_root, duck_data)

	# Water wake foam behind boat
	var wake_root := _build_wake_foam()
	root.add_child(wake_root)

	# Nitro boost dual-core flame behind stern (+Z)
	var nitro_flame := _build_nitro_flame()
	nitro_flame.visible = false
	root.add_child(nitro_flame)

	# Special power golden aura
	var special_aura := _build_special_aura()
	special_aura.visible = false
	root.add_child(special_aura)

	# Aqua shield bubble (for Panzer-Pia)
	var shield_bubble := _build_shield_bubble()
	shield_bubble.visible = false
	root.add_child(shield_bubble)

	# Dizzy stars above duck head during 1.5s stun
	var dizzy_stars := _build_dizzy_stars()
	dizzy_stars.visible = false
	duck_root.add_child(dizzy_stars)

	return {
		"root": root,
		"boat_root": boat_root,
		"duck_root": duck_root,
		"body_pivot": duck_parts["body_pivot"],
		"head_pivot": duck_parts["head_pivot"],
		"beak_lower": duck_parts["beak_lower"],
		"wing_left": duck_parts["wing_left"],
		"wing_right": duck_parts["wing_right"],
		"tail_pivot": duck_parts["tail_pivot"],
		"eyes_pivot": duck_parts["eyes_pivot"],
		"steering_wheel": boat_parts["steering_wheel"],
		"propeller": boat_parts["propeller"],
		"wake_root": wake_root,
		"nitro_flame": nitro_flame,
		"special_aura": special_aura,
		"shield_bubble": shield_bubble,
		"dizzy_stars": dizzy_stars,
	}


static func _make_mat(color: Color, roughness: float = 0.42, metallic: float = 0.05) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m


static func _make_emissive_mat(color: Color, energy: float = 1.8, alpha: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	if alpha < 0.99:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


static func _add_mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO, rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	if mesh is SphereMesh:
		var sm := mesh as SphereMesh
		if sm.radial_segments > 16:
			sm.radial_segments = 14
		if sm.rings > 10:
			sm.rings = 8
	elif mesh is CylinderMesh:
		var cm := mesh as CylinderMesh
		if cm.radial_segments > 16:
			cm.radial_segments = 14
		if cm.rings > 2:
			cm.rings = 1
	elif mesh is TorusMesh:
		var tm := mesh as TorusMesh
		if tm.rings > 20:
			tm.rings = 18
		if tm.ring_segments > 10:
			tm.ring_segments = 8
	elif mesh is CapsuleMesh:
		var cap := mesh as CapsuleMesh
		if cap.radial_segments > 16:
			cap.radial_segments = 14
		if cap.rings > 6:
			cap.rings = 5
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scl
	parent.add_child(mi)
	return mi


static func _build_boat(parent: Node3D, boat_data) -> Dictionary:
	var hull_mat := _make_mat(boat_data.hull_color, 0.30, 0.14)
	var hull_dark_mat := _make_mat(boat_data.hull_color.darkened(0.28), 0.38, 0.12)
	var accent_mat := _make_mat(boat_data.accent_color, 0.30, 0.12)
	var wood_mat := _make_mat(Color(0.58, 0.36, 0.18), 0.65, 0.02)
	var chrome_mat := _make_mat(Color(0.86, 0.90, 0.95), 0.16, 0.85)
	var dark_mat := _make_mat(Color(0.14, 0.16, 0.20), 0.48, 0.30)
	var light_mat := _make_emissive_mat(Color(1.0, 0.96, 0.72), 2.2)

	# Steering wheel pivot in cockpit
	var steering_pivot := Node3D.new()
	steering_pivot.name = "SteeringWheel"
	steering_pivot.position = Vector3(0.0, 0.82, -0.68)
	steering_pivot.rotation_degrees = Vector3(-24.0, 0.0, 0.0)
	parent.add_child(steering_pivot)

	var wheel_ring := TorusMesh.new()
	wheel_ring.inner_radius = 0.17
	wheel_ring.outer_radius = 0.22
	_add_mesh(steering_pivot, wheel_ring, dark_mat, Vector3.ZERO, Vector3(90, 0, 0))
	var spoke := CylinderMesh.new()
	spoke.top_radius = 0.025
	spoke.bottom_radius = 0.025
	spoke.height = 0.36
	_add_mesh(steering_pivot, spoke, chrome_mat, Vector3.ZERO, Vector3(0, 0, 90))
	_add_mesh(steering_pivot, spoke, chrome_mat, Vector3.ZERO, Vector3.ZERO)
	var hub := SphereMesh.new()
	hub.radius = 0.06
	hub.height = 0.12
	_add_mesh(steering_pivot, hub, accent_mat)

	# Steering column
	var col_mesh := CylinderMesh.new()
	col_mesh.top_radius = 0.05
	col_mesh.bottom_radius = 0.07
	col_mesh.height = 0.42
	_add_mesh(parent, col_mesh, dark_mat, Vector3(0, 0.64, -0.78), Vector3(28, 0, 0))

	# Spinning brass propeller at stern
	var prop_pivot := Node3D.new()
	prop_pivot.name = "Propeller"
	prop_pivot.position = Vector3(0.0, 0.16, 1.72)
	parent.add_child(prop_pivot)

	var brass_mat := _make_mat(Color(0.92, 0.74, 0.22), 0.22, 0.75)
	var prop_hub := CylinderMesh.new()
	prop_hub.top_radius = 0.07
	prop_hub.bottom_radius = 0.09
	prop_hub.height = 0.18
	_add_mesh(prop_pivot, prop_hub, brass_mat, Vector3.ZERO, Vector3(90, 0, 0))
	var blade := BoxMesh.new()
	blade.size = Vector3(0.11, 0.36, 0.03)
	for b_i in range(3):
		var ang := float(b_i) * 120.0
		var b_holder := Node3D.new()
		b_holder.rotation_degrees = Vector3(0, 0, ang)
		prop_pivot.add_child(b_holder)
		_add_mesh(b_holder, blade, brass_mat, Vector3(0, 0.20, 0), Vector3(0, 22, 0))

	match boat_data.style:
		"speedboat":
			# Lower sleek V-hull
			var lower := BoxMesh.new()
			lower.size = Vector3(1.50, 0.34, 2.75)
			_add_mesh(parent, lower, hull_dark_mat, Vector3(0, 0.15, 0.12))
			# Upper deck
			var upper := BoxMesh.new()
			upper.size = Vector3(1.66, 0.32, 2.80)
			_add_mesh(parent, upper, hull_mat, Vector3(0, 0.42, 0.10))
			# Pointed racing bow (-Z)
			var bow := PrismMesh.new()
			bow.size = Vector3(1.64, 1.55, 0.54)
			_add_mesh(parent, bow, hull_mat, Vector3(0, 0.32, -2.02), Vector3(-90, 0, 0))
			# Twin racing stripes
			var stripe := BoxMesh.new()
			stripe.size = Vector3(0.16, 0.05, 3.15)
			_add_mesh(parent, stripe, accent_mat, Vector3(-0.18, 0.59, -0.35))
			_add_mesh(parent, stripe, accent_mat, Vector3(0.18, 0.59, -0.35))
			# Side air intakes
			var intake := BoxMesh.new()
			intake.size = Vector3(0.16, 0.20, 0.95)
			_add_mesh(parent, intake, dark_mat, Vector3(-0.88, 0.42, 0.25))
			_add_mesh(parent, intake, dark_mat, Vector3(0.88, 0.42, 0.25))
			# Wrap-around tinted windshield
			var glass_mat := _make_mat(Color(0.22, 0.80, 1.0, 0.58), 0.08, 0.25)
			glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			var shield := BoxMesh.new()
			shield.size = Vector3(1.38, 0.38, 0.10)
			_add_mesh(parent, shield, glass_mat, Vector3(0, 0.74, -0.92), Vector3(-34, 0, 0))
			var frame := BoxMesh.new()
			frame.size = Vector3(1.42, 0.06, 0.12)
			_add_mesh(parent, frame, chrome_mat, Vector3(0, 0.90, -0.82), Vector3(-34, 0, 0))
			# Headlights
			var hl := SphereMesh.new()
			hl.radius = 0.10
			hl.height = 0.20
			_add_mesh(parent, hl, light_mat, Vector3(-0.56, 0.46, -1.48))
			_add_mesh(parent, hl, light_mat, Vector3(0.56, 0.46, -1.48))
			# Rear sporty fin + twin chrome exhausts
			var fin := PrismMesh.new()
			fin.size = Vector3(0.12, 0.55, 0.72)
			_add_mesh(parent, fin, accent_mat, Vector3(0, 0.80, 1.18))
			var pipe := CylinderMesh.new()
			pipe.top_radius = 0.13
			pipe.bottom_radius = 0.15
			pipe.height = 0.52
			_add_mesh(parent, pipe, chrome_mat, Vector3(-0.42, 0.38, 1.66), Vector3(90, 0, 0))
			_add_mesh(parent, pipe, chrome_mat, Vector3(0.42, 0.38, 1.66), Vector3(90, 0, 0))

		"rubber":
			# Main inflatable ring
			var ring := TorusMesh.new()
			ring.inner_radius = 0.68
			ring.outer_radius = 1.24
			_add_mesh(parent, ring, hull_mat, Vector3(0, 0.34, 0.0), Vector3.ZERO, Vector3(0.98, 1.0, 1.38))
			# Accent bumper band segments
			var patch := CylinderMesh.new()
			patch.top_radius = 0.31
			patch.bottom_radius = 0.31
			patch.height = 0.18
			for z_p in [-0.75, 0.0, 0.75]:
				_add_mesh(parent, patch, accent_mat, Vector3(-0.96, 0.38, z_p), Vector3(90, 0, 0))
				_add_mesh(parent, patch, accent_mat, Vector3(0.96, 0.38, z_p), Vector3(90, 0, 0))
			# Grab rope handles along sides
			var rope := CylinderMesh.new()
			rope.top_radius = 0.035
			rope.bottom_radius = 0.035
			rope.height = 1.45
			_add_mesh(parent, rope, dark_mat, Vector3(-1.16, 0.52, 0.0), Vector3(90, 0, 0))
			_add_mesh(parent, rope, dark_mat, Vector3(1.16, 0.52, 0.0), Vector3(90, 0, 0))
			# Ribbed floor deck + seat bench
			var floor_m := CylinderMesh.new()
			floor_m.top_radius = 0.84
			floor_m.bottom_radius = 0.84
			floor_m.height = 0.18
			_add_mesh(parent, floor_m, accent_mat, Vector3(0, 0.18, 0.0), Vector3.ZERO, Vector3(0.95, 1.0, 1.34))
			var bench := BoxMesh.new()
			bench.size = Vector3(1.25, 0.10, 0.42)
			_add_mesh(parent, bench, wood_mat, Vector3(0, 0.48, 0.15))
			# Outboard engine with colorful top hood
			var motor := BoxMesh.new()
			motor.size = Vector3(0.46, 0.54, 0.44)
			_add_mesh(parent, motor, dark_mat, Vector3(0, 0.42, 1.54))
			var hood := BoxMesh.new()
			hood.size = Vector3(0.48, 0.16, 0.46)
			_add_mesh(parent, hood, accent_mat, Vector3(0, 0.72, 1.54))

		"catamaran":
			# Twin sleek hydro-pontoons with accent stripes
			var pontoon := CapsuleMesh.new()
			pontoon.radius = 0.32
			pontoon.height = 3.45
			_add_mesh(parent, pontoon, hull_mat, Vector3(-0.84, 0.26, -0.05), Vector3(90, 0, 0))
			_add_mesh(parent, pontoon, hull_mat, Vector3(0.84, 0.26, -0.05), Vector3(90, 0, 0))
			var p_stripe := BoxMesh.new()
			p_stripe.size = Vector3(0.10, 0.12, 2.4)
			_add_mesh(parent, p_stripe, accent_mat, Vector3(-0.84, 0.54, -0.10))
			_add_mesh(parent, p_stripe, accent_mat, Vector3(0.84, 0.54, -0.10))
			# Cross-beams & deck
			var deck := BoxMesh.new()
			deck.size = Vector3(1.62, 0.22, 2.15)
			_add_mesh(parent, deck, accent_mat, Vector3(0, 0.42, 0.05))
			var deck_inlay := BoxMesh.new()
			deck_inlay.size = Vector3(1.24, 0.05, 1.75)
			_add_mesh(parent, deck_inlay, dark_mat, Vector3(0, 0.54, 0.05))
			# Nose headlights on pontoons
			var hl := SphereMesh.new()
			hl.radius = 0.11
			hl.height = 0.22
			_add_mesh(parent, hl, light_mat, Vector3(-0.84, 0.34, -1.78))
			_add_mesh(parent, hl, light_mat, Vector3(0.84, 0.34, -1.78))
			# High wing spoiler with endplates
			var wing := BoxMesh.new()
			wing.size = Vector3(1.92, 0.10, 0.42)
			_add_mesh(parent, wing, hull_mat, Vector3(0, 1.02, 1.18), Vector3(12, 0, 0))
			var endplate := BoxMesh.new()
			endplate.size = Vector3(0.08, 0.36, 0.52)
			_add_mesh(parent, endplate, accent_mat, Vector3(-0.96, 1.02, 1.18))
			_add_mesh(parent, endplate, accent_mat, Vector3(0.96, 1.02, 1.18))
			var strut := BoxMesh.new()
			strut.size = Vector3(0.10, 0.58, 0.16)
			_add_mesh(parent, strut, dark_mat, Vector3(-0.68, 0.72, 1.18))
			_add_mesh(parent, strut, dark_mat, Vector3(0.68, 0.72, 1.18))

		_:
			# Classic cozy duck boat with wooden trim & lifebuoy
			var keel := BoxMesh.new()
			keel.size = Vector3(1.48, 0.28, 2.42)
			_add_mesh(parent, keel, hull_dark_mat, Vector3(0, 0.14, 0.12))
			var hull := BoxMesh.new()
			hull.size = Vector3(1.72, 0.38, 2.52)
			_add_mesh(parent, hull, hull_mat, Vector3(0, 0.38, 0.12))
			var bow := PrismMesh.new()
			bow.size = Vector3(1.70, 1.18, 0.56)
			_add_mesh(parent, bow, hull_mat, Vector3(0, 0.30, -1.72), Vector3(-90, 0, 0))
			# Wooden top gunwale rim & seat
			var rim := BoxMesh.new()
			rim.size = Vector3(1.82, 0.12, 2.58)
			_add_mesh(parent, rim, accent_mat, Vector3(0, 0.58, 0.12))
			var deck := BoxMesh.new()
			deck.size = Vector3(1.46, 0.08, 2.18)
			_add_mesh(parent, deck, wood_mat, Vector3(0, 0.52, 0.12))
			# Cute bow lantern
			var lantern := SphereMesh.new()
			lantern.radius = 0.12
			lantern.height = 0.24
			_add_mesh(parent, lantern, light_mat, Vector3(0, 0.68, -1.62))
			# Side miniature lifebuoy
			var buoy := TorusMesh.new()
			buoy.inner_radius = 0.12
			buoy.outer_radius = 0.22
			var buoy_mat := _make_mat(Color(0.96, 0.24, 0.14), 0.35, 0.0)
			_add_mesh(parent, buoy, buoy_mat, Vector3(0.90, 0.42, 0.25), Vector3(0, 0, 90))
			_add_mesh(parent, buoy, buoy_mat, Vector3(-0.90, 0.42, 0.25), Vector3(0, 0, 90))
			# Retro outboard motor
			var motor := BoxMesh.new()
			motor.size = Vector3(0.44, 0.56, 0.42)
			_add_mesh(parent, motor, dark_mat, Vector3(0, 0.44, 1.52))
			var cap := BoxMesh.new()
			cap.size = Vector3(0.46, 0.16, 0.44)
			_add_mesh(parent, cap, chrome_mat, Vector3(0, 0.74, 1.52))

	return {
		"steering_wheel": steering_pivot,
		"propeller": prop_pivot,
	}


static func _build_duck(parent: Node3D, duck_data) -> Dictionary:
	var body_mat := _make_mat(duck_data.body_color, 0.38, 0.02)
	var belly_mat := _make_mat(duck_data.body_color.lightened(0.28), 0.42, 0.0)
	var wing_tip_mat := _make_mat(duck_data.body_color.darkened(0.10), 0.38, 0.02)
	var beak_mat := _make_mat(duck_data.beak_color, 0.30, 0.05)
	var cheek_mat := _make_mat(Color(1.0, 0.48, 0.56, 0.75), 0.45, 0.0)
	cheek_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var sclera_mat := _make_mat(Color(0.98, 0.99, 1.0), 0.15, 0.0)
	var eye_mat := _make_mat(Color(0.05, 0.05, 0.08), 0.08, 0.25)
	var shine_mat := _make_emissive_mat(Color(1.0, 1.0, 1.0), 0.8)

	# Body pivot (leans forward on speed, bounces on waves)
	var body_pivot := Node3D.new()
	body_pivot.name = "BodyPivot"
	parent.add_child(body_pivot)

	# Plump body + lighter chest belly
	var body := SphereMesh.new()
	body.radius = 0.52
	body.height = 1.04
	_add_mesh(body_pivot, body, body_mat, Vector3(0, 0.36, 0.10), Vector3.ZERO, Vector3(0.96, 0.86, 1.22))

	var belly := SphereMesh.new()
	belly.radius = 0.40
	belly.height = 0.80
	_add_mesh(body_pivot, belly, belly_mat, Vector3(0, 0.34, -0.22), Vector3.ZERO, Vector3(0.88, 0.80, 0.78))

	# Articulated wagging tail feather fan (+Z, super visible from chase cam!)
	var tail_pivot := Node3D.new()
	tail_pivot.name = "TailPivot"
	tail_pivot.position = Vector3(0, 0.56, 0.66)
	body_pivot.add_child(tail_pivot)

	var tail := PrismMesh.new()
	tail.size = Vector3(0.28, 0.44, 0.18)
	_add_mesh(tail_pivot, tail, body_mat, Vector3(0, 0.12, 0.08), Vector3(42, 0, 0))
	_add_mesh(tail_pivot, tail, wing_tip_mat, Vector3(-0.18, 0.06, 0.04), Vector3(36, -24, 18))
	_add_mesh(tail_pivot, tail, wing_tip_mat, Vector3(0.18, 0.06, 0.04), Vector3(36, 24, -18))

	# Articulated Left & Right Wings (hinged at shoulders, larger & super readable!)
	var wing_left := Node3D.new()
	wing_left.name = "WingLeft"
	wing_left.position = Vector3(-0.46, 0.48, 0.08)
	body_pivot.add_child(wing_left)

	var wing_right := Node3D.new()
	wing_right.name = "WingRight"
	wing_right.position = Vector3(0.46, 0.48, 0.08)
	body_pivot.add_child(wing_right)

	var wing_main := SphereMesh.new()
	wing_main.radius = 0.32
	wing_main.height = 0.64
	var feather := PrismMesh.new()
	feather.size = Vector3(0.16, 0.38, 0.24)

	_add_mesh(wing_left, wing_main, body_mat, Vector3(-0.18, -0.04, 0.06), Vector3(0, 0, 16), Vector3(0.55, 0.78, 1.38))
	_add_mesh(wing_left, feather, wing_tip_mat, Vector3(-0.28, -0.06, 0.38), Vector3(72, -16, 18))
	_add_mesh(wing_left, feather, body_mat, Vector3(-0.24, 0.04, 0.24), Vector3(68, -10, 12))

	_add_mesh(wing_right, wing_main, body_mat, Vector3(0.18, -0.04, 0.06), Vector3(0, 0, -16), Vector3(0.55, 0.78, 1.38))
	_add_mesh(wing_right, feather, wing_tip_mat, Vector3(0.28, -0.06, 0.38), Vector3(72, 16, -18))
	_add_mesh(wing_right, feather, body_mat, Vector3(0.24, 0.04, 0.24), Vector3(68, 10, -12))

	# Articulated Head pivot (turns into curves, nods, quacks!)
	var head_pivot := Node3D.new()
	head_pivot.name = "HeadPivot"
	head_pivot.position = Vector3(0.0, 0.72, -0.18)
	body_pivot.add_child(head_pivot)

	# Neck connector
	var neck := CylinderMesh.new()
	neck.top_radius = 0.22
	neck.bottom_radius = 0.28
	neck.height = 0.28
	_add_mesh(head_pivot, neck, body_mat, Vector3(0, 0.04, 0.02))

	# Head sphere
	var head := SphereMesh.new()
	head.radius = 0.39
	head.height = 0.78
	_add_mesh(head_pivot, head, body_mat, Vector3(0, 0.24, -0.04))

	# Cute rosy cheeks
	var cheek := SphereMesh.new()
	cheek.radius = 0.09
	cheek.height = 0.18
	_add_mesh(head_pivot, cheek, cheek_mat, Vector3(-0.26, 0.16, -0.32), Vector3.ZERO, Vector3(1.0, 0.7, 0.5))
	_add_mesh(head_pivot, cheek, cheek_mat, Vector3(0.26, 0.16, -0.32), Vector3.ZERO, Vector3(1.0, 0.7, 0.5))

	# Two-part articulated beak (upper fixed + lower opens to quack!)
	var beak_upper := SphereMesh.new()
	beak_upper.radius = 0.22
	beak_upper.height = 0.44
	_add_mesh(head_pivot, beak_upper, beak_mat, Vector3(0, 0.19, -0.44), Vector3.ZERO, Vector3(1.12, 0.36, 1.18))

	var beak_lower_pivot := Node3D.new()
	beak_lower_pivot.name = "BeakLower"
	beak_lower_pivot.position = Vector3(0, 0.15, -0.28)
	head_pivot.add_child(beak_lower_pivot)

	var beak_lower_mesh := SphereMesh.new()
	beak_lower_mesh.radius = 0.18
	beak_lower_mesh.height = 0.36
	_add_mesh(beak_lower_pivot, beak_lower_mesh, beak_mat, Vector3(0, -0.02, -0.14), Vector3.ZERO, Vector3(1.02, 0.28, 1.05))

	# Expressive blinking eyes pivot (white sclera + pupil + specular catchlight)
	var eyes_pivot := Node3D.new()
	eyes_pivot.name = "EyesPivot"
	eyes_pivot.position = Vector3(0, 0.32, -0.34)
	head_pivot.add_child(eyes_pivot)

	var sclera := SphereMesh.new()
	sclera.radius = 0.095
	sclera.height = 0.19
	_add_mesh(eyes_pivot, sclera, sclera_mat, Vector3(-0.18, 0.0, 0.0), Vector3.ZERO, Vector3(0.95, 1.1, 0.65))
	_add_mesh(eyes_pivot, sclera, sclera_mat, Vector3(0.18, 0.0, 0.0), Vector3.ZERO, Vector3(0.95, 1.1, 0.65))

	var pupil := SphereMesh.new()
	pupil.radius = 0.062
	pupil.height = 0.124
	_add_mesh(eyes_pivot, pupil, eye_mat, Vector3(-0.18, 0.0, -0.05))
	_add_mesh(eyes_pivot, pupil, eye_mat, Vector3(0.18, 0.0, -0.05))

	var shine := SphereMesh.new()
	shine.radius = 0.024
	shine.height = 0.048
	_add_mesh(eyes_pivot, shine, shine_mat, Vector3(-0.16, 0.03, -0.10))
	_add_mesh(eyes_pivot, shine, shine_mat, Vector3(0.20, 0.03, -0.10))

	var brow := BoxMesh.new()
	brow.size = Vector3(0.13, 0.032, 0.04)
	_add_mesh(head_pivot, brow, wing_tip_mat, Vector3(-0.18, 0.44, -0.36), Vector3(0, 0, -10))
	_add_mesh(head_pivot, brow, wing_tip_mat, Vector3(0.18, 0.44, -0.36), Vector3(0, 0, 10))

	# Little head feather tuft (for ducks without full hat)
	if duck_data.accessory in ["sunglasses", "bow", "goggles", "none"]:
		var tuft := PrismMesh.new()
		tuft.size = Vector3(0.10, 0.22, 0.12)
		_add_mesh(head_pivot, tuft, body_mat, Vector3(0, 0.66, -0.02), Vector3(-16, 0, 0))
		_add_mesh(head_pivot, tuft, body_mat, Vector3(0.05, 0.63, 0.05), Vector3(-28, 0, -14))

	# Detailed accessory per duck (attached to head_pivot or body_pivot)
	match duck_data.accessory:
		"crown":
			var gold := _make_mat(Color(1.0, 0.82, 0.12), 0.18, 0.82)
			var base := CylinderMesh.new()
			base.top_radius = 0.21
			base.bottom_radius = 0.17
			base.height = 0.16
			_add_mesh(head_pivot, base, gold, Vector3(0, 0.64, -0.04))
			var spike := PrismMesh.new()
			spike.size = Vector3(0.09, 0.14, 0.07)
			for k in range(5):
				var a := float(k) * (TAU / 5.0)
				_add_mesh(head_pivot, spike, gold, Vector3(sin(a) * 0.17, 0.76, -0.04 + cos(a) * 0.17))
			var gem := SphereMesh.new()
			gem.radius = 0.055
			gem.height = 0.11
			_add_mesh(head_pivot, gem, _make_emissive_mat(Color(1.0, 0.15, 0.22), 1.4), Vector3(0, 0.66, -0.23))
		"sunglasses":
			var shades := _make_mat(Color(0.04, 0.06, 0.10), 0.06, 0.72)
			var rim_m := _make_mat(Color(0.95, 0.80, 0.15), 0.2, 0.6)
			var lens := BoxMesh.new()
			lens.size = Vector3(0.24, 0.15, 0.06)
			_add_mesh(head_pivot, lens, shades, Vector3(-0.17, 0.32, -0.43))
			_add_mesh(head_pivot, lens, shades, Vector3(0.17, 0.32, -0.43))
			var bridge := BoxMesh.new()
			bridge.size = Vector3(0.16, 0.045, 0.05)
			_add_mesh(head_pivot, bridge, rim_m, Vector3(0, 0.35, -0.43))
			var arm := BoxMesh.new()
			arm.size = Vector3(0.04, 0.04, 0.36)
			_add_mesh(head_pivot, arm, shades, Vector3(-0.30, 0.34, -0.26))
			_add_mesh(head_pivot, arm, shades, Vector3(0.30, 0.34, -0.26))
		"cap":
			var cap_mat := _make_mat(Color(0.92, 0.16, 0.28), 0.42, 0.05)
			var white_m := _make_mat(Color(0.98, 0.98, 1.0), 0.35, 0.0)
			var dome := SphereMesh.new()
			dome.radius = 0.36
			dome.height = 0.72
			_add_mesh(head_pivot, dome, cap_mat, Vector3(0, 0.46, -0.02), Vector3.ZERO, Vector3(1.02, 0.56, 1.08))
			var brim := BoxMesh.new()
			brim.size = Vector3(0.48, 0.05, 0.38)
			_add_mesh(head_pivot, brim, cap_mat, Vector3(0, 0.47, -0.38), Vector3(10, 0, 0))
			var badge := SphereMesh.new()
			badge.radius = 0.08
			badge.height = 0.16
			_add_mesh(head_pivot, badge, white_m, Vector3(0, 0.54, -0.35), Vector3.ZERO, Vector3(1.1, 0.9, 0.4))
		"bow":
			var bow_mat := _make_mat(Color(0.88, 0.14, 0.30), 0.35, 0.05)
			var knot := SphereMesh.new()
			knot.radius = 0.08
			knot.height = 0.16
			_add_mesh(body_pivot, knot, bow_mat, Vector3(0, 0.64, -0.44))
			var ear := PrismMesh.new()
			ear.size = Vector3(0.18, 0.24, 0.08)
			_add_mesh(body_pivot, ear, bow_mat, Vector3(-0.15, 0.64, -0.44), Vector3(0, 0, 90))
			_add_mesh(body_pivot, ear, bow_mat, Vector3(0.15, 0.64, -0.44), Vector3(0, 0, -90))
		"helmet":
			var helm_mat := _make_mat(Color(0.96, 0.96, 0.99), 0.16, 0.28)
			var stripe_mat := _make_mat(Color(0.95, 0.16, 0.14), 0.22, 0.1)
			var visor_mat := _make_mat(Color(0.12, 0.72, 1.0, 0.62), 0.08, 0.4)
			visor_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			var helm := SphereMesh.new()
			helm.radius = 0.43
			helm.height = 0.86
			_add_mesh(head_pivot, helm, helm_mat, Vector3(0, 0.32, -0.02), Vector3.ZERO, Vector3(1.02, 0.76, 1.04))
			var h_stripe := BoxMesh.new()
			h_stripe.size = Vector3(0.11, 0.28, 0.80)
			_add_mesh(head_pivot, h_stripe, stripe_mat, Vector3(0, 0.50, -0.02))
			var visor := BoxMesh.new()
			visor.size = Vector3(0.56, 0.18, 0.12)
			_add_mesh(head_pivot, visor, visor_mat, Vector3(0, 0.33, -0.42))
		"goggles":
			var strap_mat := _make_mat(Color(0.24, 0.16, 0.10), 0.6, 0.0)
			var brass := _make_mat(Color(0.92, 0.74, 0.24), 0.22, 0.72)
			var lens_mat := _make_mat(Color(0.32, 0.92, 1.0), 0.08, 0.45)
			var band := TorusMesh.new()
			band.inner_radius = 0.35
			band.outer_radius = 0.41
			_add_mesh(head_pivot, band, strap_mat, Vector3(0, 0.44, -0.04))
			var rim_g := CylinderMesh.new()
			rim_g.top_radius = 0.14
			rim_g.bottom_radius = 0.14
			rim_g.height = 0.08
			var gog := CylinderMesh.new()
			gog.top_radius = 0.11
			gog.bottom_radius = 0.11
			gog.height = 0.09
			for sx in [-0.15, 0.15]:
				_add_mesh(head_pivot, rim_g, brass, Vector3(sx, 0.46, -0.39), Vector3(90, 0, 0))
				_add_mesh(head_pivot, gog, lens_mat, Vector3(sx, 0.46, -0.40), Vector3(90, 0, 0))
		"bandana":
			var band_mat := _make_mat(Color(0.92, 0.14, 0.24), 0.48, 0.0)
			var torus := TorusMesh.new()
			torus.inner_radius = 0.33
			torus.outer_radius = 0.41
			_add_mesh(head_pivot, torus, band_mat, Vector3(0, 0.46, -0.04))
			var knot_b := SphereMesh.new()
			knot_b.radius = 0.09
			knot_b.height = 0.18
			_add_mesh(head_pivot, knot_b, band_mat, Vector3(0, 0.44, 0.36))
			var tail_b := BoxMesh.new()
			tail_b.size = Vector3(0.10, 0.28, 0.05)
			_add_mesh(head_pivot, tail_b, band_mat, Vector3(-0.07, 0.34, 0.44), Vector3(32, 0, -12))
			_add_mesh(head_pivot, tail_b, band_mat, Vector3(0.07, 0.34, 0.44), Vector3(32, 0, 12))
		"mohawk":
			var punk_mat := _make_mat(Color(0.98, 0.16, 0.56), 0.32, 0.05)
			var spike := PrismMesh.new()
			spike.size = Vector3(0.12, 0.34, 0.16)
			for z_i in [-0.26, -0.10, 0.06, 0.20]:
				_add_mesh(head_pivot, spike, punk_mat, Vector3(0, 0.64, z_i), Vector3(-12, 0, 0))

	return {
		"body_pivot": body_pivot,
		"head_pivot": head_pivot,
		"beak_lower": beak_lower_pivot,
		"wing_left": wing_left,
		"wing_right": wing_right,
		"tail_pivot": tail_pivot,
		"eyes_pivot": eyes_pivot,
	}


static func _build_wake_foam() -> Node3D:
	var holder := Node3D.new()
	holder.name = "WakeFoam"
	holder.position = Vector3(0, 0.08, 1.55)

	var foam_mat := _make_emissive_mat(Color(0.90, 0.98, 1.0), 0.45, 0.62)
	var strip := BoxMesh.new()
	strip.size = Vector3(0.42, 0.06, 2.2)

	_add_mesh(holder, strip, foam_mat, Vector3(-0.62, 0.0, 1.0), Vector3(0, -16, 0))
	_add_mesh(holder, strip, foam_mat, Vector3(0.62, 0.0, 1.0), Vector3(0, 16, 0))
	var center_foam := SphereMesh.new()
	center_foam.radius = 0.42
	center_foam.height = 0.14
	_add_mesh(holder, center_foam, foam_mat, Vector3(0, 0.02, 0.45), Vector3.ZERO, Vector3(1.1, 0.4, 1.6))
	return holder


static func _build_nitro_flame() -> Node3D:
	var holder := Node3D.new()
	holder.name = "NitroFlame"
	holder.position = Vector3(0, 0.34, 1.82)

	var outer_mat := _make_emissive_mat(Color(0.15, 0.85, 1.0), 2.8, 0.82)
	var inner_mat := _make_emissive_mat(Color(0.92, 0.98, 1.0), 3.4, 0.92)

	var outer_cone := CylinderMesh.new()
	outer_cone.top_radius = 0.36
	outer_cone.bottom_radius = 0.02
	outer_cone.height = 1.9
	_add_mesh(holder, outer_cone, outer_mat, Vector3(0, 0, 0.92), Vector3(90, 0, 0))

	var inner_cone := CylinderMesh.new()
	inner_cone.top_radius = 0.18
	inner_cone.bottom_radius = 0.02
	inner_cone.height = 1.25
	_add_mesh(holder, inner_cone, inner_mat, Vector3(0, 0, 0.62), Vector3(90, 0, 0))
	return holder


static func _build_special_aura() -> Node3D:
	var holder := Node3D.new()
	holder.name = "SpecialAura"

	var ring_mat := _make_emissive_mat(Color(1.0, 0.84, 0.12), 2.5, 0.78)
	var ring := TorusMesh.new()
	ring.inner_radius = 1.48
	ring.outer_radius = 1.72
	_add_mesh(holder, ring, ring_mat, Vector3(0, 0.45, 0), Vector3.ZERO, Vector3(1.0, 0.7, 1.35))

	var spark := SphereMesh.new()
	spark.radius = 0.14
	spark.height = 0.28
	for i in range(4):
		var a := float(i) * (TAU / 4.0)
		_add_mesh(holder, spark, ring_mat, Vector3(cos(a) * 1.6, 0.95, sin(a) * 1.9))
	return holder


static func _build_shield_bubble() -> Node3D:
	var holder := Node3D.new()
	holder.name = "ShieldBubble"

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.30, 0.85, 1.0, 0.32)
	mat.emission_enabled = true
	mat.emission = Color(0.25, 0.78, 1.0)
	mat.emission_energy_multiplier = 1.5
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.05

	var sphere := SphereMesh.new()
	sphere.radius = 1.98
	sphere.height = 3.7
	_add_mesh(holder, sphere, mat, Vector3(0, 0.88, 0), Vector3.ZERO, Vector3(1.0, 0.85, 1.25))
	return holder


static func _build_dizzy_stars() -> Node3D:
	var holder := Node3D.new()
	holder.name = "DizzyStars"
	holder.position = Vector3(0, 1.55, -0.18)

	var star_mat := _make_emissive_mat(Color(1.0, 0.90, 0.15), 2.4)
	var star := PrismMesh.new()
	star.size = Vector3(0.22, 0.22, 0.08)

	for i in range(3):
		var a := float(i) * (TAU / 3.0)
		var pos := Vector3(cos(a) * 0.58, 0.0, sin(a) * 0.58)
		_add_mesh(holder, star, star_mat, pos, Vector3(0, rad_to_deg(a), 0))
	return holder
