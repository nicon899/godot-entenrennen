class_name WorldPropsBuilder
extends RefCounted


static var _mat_cache: Dictionary = {}
static var _emissive_cache: Dictionary = {}


static func make_mat(color: Color, roughness: float = 0.55, metallic: float = 0.04) -> StandardMaterial3D:
	var key := "%d_%d_%d_%d_%d" % [int(color.r * 255), int(color.g * 255), int(color.b * 255), int(roughness * 100), int(metallic * 100)]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	_mat_cache[key] = m
	return m


static func make_emissive(color: Color, energy: float = 1.8, alpha: float = 1.0) -> StandardMaterial3D:
	var key := "%d_%d_%d_%d_%d" % [int(color.r * 255), int(color.g * 255), int(color.b * 255), int(energy * 20), int(alpha * 100)]
	if _emissive_cache.has(key):
		return _emissive_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	if alpha < 0.99:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_emissive_cache[key] = m
	return m


static func add_m(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO, rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	if mesh is SphereMesh:
		var sm := mesh as SphereMesh
		if sm.radial_segments > 14:
			sm.radial_segments = 12
		if sm.rings > 8:
			sm.rings = 7
	elif mesh is CylinderMesh:
		var cm := mesh as CylinderMesh
		if cm.radial_segments > 14:
			cm.radial_segments = 12
		if cm.rings > 2:
			cm.rings = 1
	elif mesh is TorusMesh:
		var tm := mesh as TorusMesh
		if tm.rings > 18:
			tm.rings = 16
		if tm.ring_segments > 10:
			tm.ring_segments = 8
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


# --- Lily Pad with Lotus Flower (Entensee-Lagune) ---
static func build_lily_pad(scale_f: float = 1.0, has_flower: bool = true) -> Node3D:
	var root := Node3D.new()
	var pad_mat := make_mat(Color(0.18, 0.64, 0.24), 0.55)
	var pad := CylinderMesh.new()
	pad.top_radius = 1.65 * scale_f
	pad.bottom_radius = 1.65 * scale_f
	pad.height = 0.10
	add_m(root, pad, pad_mat, Vector3(0, 0.06, 0))

	if has_flower:
		var petal_col := Color(1.0, 0.56, 0.76) if randf() < 0.65 else Color(1.0, 0.96, 0.98)
		var petal_mat := make_mat(petal_col, 0.35)
		var center_mat := make_emissive(Color(1.0, 0.86, 0.18), 0.7)
		var petal := SphereMesh.new()
		petal.radius = 0.26 * scale_f
		petal.height = 0.52 * scale_f
		for i in range(6):
			var a := float(i) * (TAU / 6.0)
			add_m(root, petal, petal_mat, Vector3(cos(a) * 0.36 * scale_f, 0.24 * scale_f, sin(a) * 0.36 * scale_f), Vector3(0, -rad_to_deg(a), 32), Vector3(0.65, 1.0, 0.45))
		var core := SphereMesh.new()
		core.radius = 0.22 * scale_f
		core.height = 0.36 * scale_f
		add_m(root, core, center_mat, Vector3(0, 0.24 * scale_f, 0))
	return root


# --- Palm Tree (Schaum-Schlucht & Main Menu) ---
static func build_palm_tree(height_scale: float = 1.0) -> Node3D:
	var root := Node3D.new()
	var trunk_mat := make_mat(Color(0.54, 0.36, 0.18), 0.85)
	var leaf_mat := make_mat(Color(0.20, 0.68, 0.24), 0.65)
	var coco_mat := make_mat(Color(0.32, 0.18, 0.08), 0.75)

	# Curved 4-segment trunk
	var seg_h := 1.85 * height_scale
	var cur_pos := Vector3.ZERO
	var lean_x := 0.0
	for i in range(4):
		var seg := CylinderMesh.new()
		seg.top_radius = (0.42 - float(i) * 0.06) * height_scale
		seg.bottom_radius = (0.52 - float(i) * 0.06) * height_scale
		seg.height = seg_h
		var tilt := float(i) * 7.5
		add_m(root, seg, trunk_mat, cur_pos + Vector3(lean_x, seg_h * 0.5, 0), Vector3(0, 0, -tilt))
		cur_pos.y += seg_h * 0.92
		lean_x += 0.28 * float(i) * height_scale

	var crown_pos := cur_pos + Vector3(lean_x, 0.15, 0)
	# Coconuts
	var coco := SphereMesh.new()
	coco.radius = 0.28 * height_scale
	coco.height = 0.56 * height_scale
	for c in range(3):
		var ca := float(c) * (TAU / 3.0)
		add_m(root, coco, coco_mat, crown_pos + Vector3(cos(ca) * 0.38 * height_scale, -0.25 * height_scale, sin(ca) * 0.38 * height_scale))

	# 6 arching palm fronds
	var frond := BoxMesh.new()
	frond.size = Vector3(0.85 * height_scale, 0.10, 3.8 * height_scale)
	for f in range(6):
		var a := float(f) * (TAU / 6.0)
		var f_holder := Node3D.new()
		f_holder.position = crown_pos
		f_holder.rotation.y = a
		root.add_child(f_holder)
		add_m(f_holder, frond, leaf_mat, Vector3(0, 0.35 * height_scale, -1.75 * height_scale), Vector3(22, 0, 0))
		add_m(f_holder, frond, leaf_mat, Vector3(0, -0.35 * height_scale, -3.55 * height_scale), Vector3(48, 0, 0), Vector3(0.75, 1.0, 0.65))
	return root


# --- Fluffy Layered Park Tree (Entensee-Lagune) ---
static func build_fluffy_tree(scale_f: float = 1.0) -> Node3D:
	var root := Node3D.new()
	var trunk_mat := make_mat(Color(0.46, 0.28, 0.14), 0.85)
	var leaf_a := make_mat(Color(0.16, 0.58, 0.22), 0.72)
	var leaf_b := make_mat(Color(0.24, 0.68, 0.26), 0.70)

	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.42 * scale_f
	trunk.bottom_radius = 0.68 * scale_f
	trunk.height = 4.6 * scale_f
	add_m(root, trunk, trunk_mat, Vector3(0, 2.3 * scale_f, 0))

	var puff := SphereMesh.new()
	puff.radius = 2.2 * scale_f
	puff.height = 4.0 * scale_f
	add_m(root, puff, leaf_a, Vector3(0, 5.4 * scale_f, 0))
	add_m(root, puff, leaf_b, Vector3(-1.3 * scale_f, 4.6 * scale_f, 0.7 * scale_f), Vector3.ZERO, Vector3.ONE * 0.78)
	add_m(root, puff, leaf_b, Vector3(1.25 * scale_f, 4.7 * scale_f, -0.6 * scale_f), Vector3.ZERO, Vector3.ONE * 0.82)
	add_m(root, puff, leaf_a, Vector3(0.2 * scale_f, 6.7 * scale_f, 0.2 * scale_f), Vector3.ZERO, Vector3.ONE * 0.68)
	return root


# --- Red-and-White Striped Lighthouse Landmark ---
static func build_lighthouse(scale_f: float = 1.0) -> Dictionary:
	var root := Node3D.new()
	var red_mat := make_mat(Color(0.90, 0.18, 0.16), 0.42)
	var white_mat := make_mat(Color(0.98, 0.97, 0.94), 0.40)
	var dark_mat := make_mat(Color(0.16, 0.20, 0.26), 0.5)
	var glow_mat := make_emissive(Color(1.0, 0.92, 0.55), 3.2)

	# 5 alternating red/white tower rings
	for i in range(5):
		var seg := CylinderMesh.new()
		seg.bottom_radius = (3.4 - float(i) * 0.34) * scale_f
		seg.top_radius = (3.4 - float(i + 1) * 0.34) * scale_f
		seg.height = 3.2 * scale_f
		add_m(root, seg, white_mat if (i % 2 == 0) else red_mat, Vector3(0, (1.6 + float(i) * 3.2) * scale_f, 0))

	# Balcony & Lantern room
	var balc := CylinderMesh.new()
	balc.top_radius = 2.35 * scale_f
	balc.bottom_radius = 2.2 * scale_f
	balc.height = 0.55 * scale_f
	add_m(root, balc, dark_mat, Vector3(0, 16.2 * scale_f, 0))

	var lantern := CylinderMesh.new()
	lantern.top_radius = 1.55 * scale_f
	lantern.bottom_radius = 1.55 * scale_f
	lantern.height = 2.4 * scale_f
	add_m(root, lantern, glow_mat, Vector3(0, 17.6 * scale_f, 0))

	# Conical red roof
	var roof := CylinderMesh.new()
	roof.top_radius = 0.12 * scale_f
	roof.bottom_radius = 2.1 * scale_f
	roof.height = 2.5 * scale_f
	add_m(root, roof, red_mat, Vector3(0, 20.0 * scale_f, 0))

	# Rotating light beam
	var beam_pivot := Node3D.new()
	beam_pivot.position = Vector3(0, 17.6 * scale_f, 0)
	root.add_child(beam_pivot)
	var beam_mat := make_emissive(Color(1.0, 0.95, 0.65), 1.8, 0.22)
	var beam := CylinderMesh.new()
	beam.top_radius = 0.6 * scale_f
	beam.bottom_radius = 4.5 * scale_f
	beam.height = 24.0 * scale_f
	add_m(beam_pivot, beam, beam_mat, Vector3(0, 0, -12.5 * scale_f), Vector3(90, 0, 0))

	return {"root": root, "beam": beam_pivot}


# --- Beach Umbrella (Schaum-Schlucht) ---
static func build_beach_umbrella(color_a: Color = Color(0.96, 0.24, 0.22)) -> Node3D:
	var root := Node3D.new()
	var pole_mat := make_mat(Color(0.92, 0.88, 0.80), 0.45)
	var mat_a := make_mat(color_a, 0.55)
	var mat_b := make_mat(Color(0.98, 0.98, 0.96), 0.55)

	var pole := CylinderMesh.new()
	pole.top_radius = 0.08
	pole.bottom_radius = 0.09
	pole.height = 3.2
	add_m(root, pole, pole_mat, Vector3(0, 1.6, 0))

	var top := CylinderMesh.new()
	top.top_radius = 0.15
	top.bottom_radius = 2.1
	top.height = 0.75
	add_m(root, top, mat_a, Vector3(0, 3.15, 0))

	var stripe := BoxMesh.new()
	stripe.size = Vector3(0.52, 0.78, 4.1)
	add_m(root, stripe, mat_b, Vector3(0, 3.16, 0), Vector3(0, 45, 0))
	add_m(root, stripe, mat_b, Vector3(0, 3.16, 0), Vector3(0, -45, 0))
	return root


# --- Volcano Peak with Glowing Lava Crater (Wildwasser-Riff) ---
static func build_volcano(scale_f: float = 1.0) -> Node3D:
	var root := Node3D.new()
	var rock_mat := make_mat(Color(0.22, 0.20, 0.24), 0.92)
	var lava_mat := make_emissive(Color(1.0, 0.36, 0.06), 3.0)

	var cone := CylinderMesh.new()
	cone.top_radius = 5.5 * scale_f
	cone.bottom_radius = 22.0 * scale_f
	cone.height = 26.0 * scale_f
	add_m(root, cone, rock_mat, Vector3(0, 12.0 * scale_f, 0))

	var crater := CylinderMesh.new()
	crater.top_radius = 4.6 * scale_f
	crater.bottom_radius = 4.2 * scale_f
	crater.height = 0.6 * scale_f
	add_m(root, crater, lava_mat, Vector3(0, 24.9 * scale_f, 0))

	# Glowing lava rivulets down the sides
	var stream := BoxMesh.new()
	stream.size = Vector3(1.4 * scale_f, 22.0 * scale_f, 0.8 * scale_f)
	for i in range(3):
		var a := float(i) * (TAU / 3.0) + 0.4
		var holder := Node3D.new()
		holder.rotation.y = a
		root.add_child(holder)
		add_m(holder, stream, lava_mat, Vector3(0, 13.0 * scale_f, 11.2 * scale_f), Vector3(-31, 0, 0))
	return root


# --- Wooden Spectator Pier with Cheering Ducks! ---
static func build_spectator_dock(duck_count: int = 4) -> Dictionary:
	var root := Node3D.new()
	var wood_mat := make_mat(Color(0.54, 0.34, 0.16), 0.8)
	var post_mat := make_mat(Color(0.38, 0.22, 0.10), 0.85)

	var deck := BoxMesh.new()
	deck.size = Vector3(11.0, 0.45, 4.4)
	add_m(root, deck, wood_mat, Vector3(0, 0.95, 0))

	var post := CylinderMesh.new()
	post.top_radius = 0.24
	post.bottom_radius = 0.28
	post.height = 3.2
	for x_p in [-5.0, -1.7, 1.7, 5.0]:
		for z_p in [-1.8, 1.8]:
			add_m(root, post, post_mat, Vector3(x_p, 0.8, z_p))

	# Colorful pennant bunting strung between front posts
	var flag_cols := [Color(1.0, 0.25, 0.25), Color(1.0, 0.82, 0.14), Color(0.22, 0.78, 1.0), Color(0.30, 0.88, 0.40)]
	var flag_mesh := PrismMesh.new()
	flag_mesh.size = Vector3(0.65, 0.75, 0.08)
	for f in range(9):
		var fx := -4.4 + float(f) * 1.1
		var sag := -absf(fx) * 0.04 + 0.2
		add_m(root, flag_mesh, make_mat(flag_cols[f % flag_cols.size()], 0.45), Vector3(fx, 2.25 - sag, -1.8), Vector3(180, 0, 0))

	# Cute little cheering spectator ducks on the dock!
	var spectators: Array[Node3D] = []
	var duck_cols := [Color(1.0, 0.86, 0.14), Color(0.98, 0.98, 0.98), Color(1.0, 0.56, 0.74), Color(0.35, 0.85, 0.98), Color(0.40, 0.90, 0.48)]
	var beak_mat := make_mat(Color(1.0, 0.48, 0.08), 0.35)
	for i in range(duck_count):
		var d := Node3D.new()
		var dx := -3.8 + float(i) * (7.6 / maxf(1.0, float(duck_count - 1)))
		d.position = Vector3(dx, 1.18, randf_range(-0.6, 0.6))
		root.add_child(d)

		var dm := make_mat(duck_cols[i % duck_cols.size()], 0.4)
		var b := SphereMesh.new()
		b.radius = 0.42
		b.height = 0.84
		add_m(d, b, dm, Vector3(0, 0.35, 0), Vector3.ZERO, Vector3(0.95, 0.85, 1.15))
		var h := SphereMesh.new()
		h.radius = 0.30
		h.height = 0.60
		add_m(d, h, dm, Vector3(0, 0.82, -0.14))
		var bk := SphereMesh.new()
		bk.radius = 0.16
		bk.height = 0.32
		add_m(d, bk, beak_mat, Vector3(0, 0.78, -0.42), Vector3.ZERO, Vector3(1.1, 0.45, 1.1))
		spectators.append(d)

	return {"root": root, "spectators": spectators}


# --- Decorative Track Archway (Tiki / Wooden / Stone depending on biome) ---
static func build_scenic_arch(width: float, biome: String) -> Node3D:
	var root := Node3D.new()
	var half_w := width * 0.5 + 1.4

	if biome == "wildwasser_riff":
		# Dramatic natural stone arch with glowing torches
		var rock_mat := make_mat(Color(0.28, 0.26, 0.30), 0.92)
		var flame_mat := make_emissive(Color(1.0, 0.48, 0.10), 2.8)
		var pillar := CylinderMesh.new()
		pillar.top_radius = 1.6
		pillar.bottom_radius = 2.6
		pillar.height = 11.5
		for side in [-1.0, 1.0]:
			add_m(root, pillar, rock_mat, Vector3(side * half_w, 5.2, 0))
			var flame := SphereMesh.new()
			flame.radius = 0.65
			flame.height = 1.3
			add_m(root, flame, flame_mat, Vector3(side * (half_w - 1.5), 7.2, 0))
		var span := BoxMesh.new()
		span.size = Vector3(width + 5.2, 2.4, 2.8)
		add_m(root, span, rock_mat, Vector3(0, 11.2, 0))
	else:
		# Festive wooden harbor/tiki arch with pennant flags!
		var wood_mat := make_mat(Color(0.52, 0.32, 0.15), 0.78)
		var pillar := CylinderMesh.new()
		pillar.top_radius = 0.52
		pillar.bottom_radius = 0.72
		pillar.height = 10.2
		for side in [-1.0, 1.0]:
			add_m(root, pillar, wood_mat, Vector3(side * half_w, 4.8, 0))
		var beam := BoxMesh.new()
		beam.size = Vector3(width + 3.8, 0.72, 0.72)
		add_m(root, beam, wood_mat, Vector3(0, 9.5, 0))

		var flag_cols := [Color(1.0, 0.30, 0.25), Color(1.0, 0.84, 0.14), Color(0.20, 0.80, 1.0), Color(0.32, 0.88, 0.42)]
		var flag_m := PrismMesh.new()
		flag_m.size = Vector3(1.1, 1.25, 0.12)
		var n_flags := int(width / 1.8)
		for f in range(n_flags):
			var fx := -width * 0.45 + float(f) * (width * 0.9 / maxf(1.0, float(n_flags - 1)))
			add_m(root, flag_m, make_mat(flag_cols[f % flag_cols.size()], 0.4), Vector3(fx, 8.65, 0), Vector3(180, 0, 0))
	return root


# --- Fluffy Multi-Puff Cloud ---
static func build_cloud(scale_f: float = 1.0) -> Node3D:
	var root := Node3D.new()
	var mat := make_mat(Color(0.99, 0.99, 1.0), 0.95)
	var puff := SphereMesh.new()
	puff.radius = 5.5 * scale_f
	puff.height = 7.5 * scale_f
	add_m(root, puff, mat, Vector3.ZERO, Vector3.ZERO, Vector3(1.4, 0.8, 1.0))
	add_m(root, puff, mat, Vector3(-5.2 * scale_f, -0.8 * scale_f, 1.0 * scale_f), Vector3.ZERO, Vector3(1.0, 0.7, 0.9))
	add_m(root, puff, mat, Vector3(5.4 * scale_f, -0.6 * scale_f, -0.8 * scale_f), Vector3.ZERO, Vector3(1.1, 0.72, 0.92))
	add_m(root, puff, mat, Vector3(1.2 * scale_f, 2.2 * scale_f, 0.4 * scale_f), Vector3.ZERO, Vector3(0.95, 0.75, 0.85))
	return root


# --- Gliding Seagull ---
static func build_seagull() -> Node3D:
	var root := Node3D.new()
	var white_mat := make_mat(Color(0.98, 0.98, 1.0), 0.4)
	var wing := BoxMesh.new()
	wing.size = Vector3(2.2, 0.12, 0.55)
	add_m(root, wing, white_mat, Vector3(-1.0, 0.2, 0), Vector3(0, 0, 14))
	add_m(root, wing, white_mat, Vector3(1.0, 0.2, 0), Vector3(0, 0, -14))
	return root
