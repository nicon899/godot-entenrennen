class_name TrackBuilder
extends RefCounted

const SoapBubbleScript = preload("res://scripts/gameplay/soap_bubble.gd")
const ObstacleScript = preload("res://scripts/gameplay/obstacle.gd")
const RampScript = preload("res://scripts/gameplay/ramp.gd")
const SurfaceZoneScript = preload("res://scripts/gameplay/surface_zone.gd")
const Props = preload("res://scripts/race/world_props_builder.gd")
const WorldAnimatorScript = preload("res://scripts/race/world_animator.gd")


static func build_track(parent: Node3D, track_data) -> Dictionary:
	var track_root := WorldAnimatorScript.new()
	track_root.name = "GeneratedTrack"
	parent.add_child(track_root)

	var curve := _build_closed_curve(track_data.waypoints)
	var track_len := curve.get_baked_length()

	_build_environment(track_root, track_data)
	_build_water_surface(track_root, track_data)
	_build_track_lane_and_buoys(track_root, curve, track_len, track_data)
	_build_split_dividers(track_root, curve, track_len, track_data)
	_build_start_finish_harbor(track_root, curve, track_len, track_data)
	_build_scenic_arches(track_root, curve, track_len, track_data)
	_build_surface_zones(track_root, curve, track_len, track_data)
	_build_ramps(track_root, curve, track_len, track_data)
	_build_soap_bubbles(track_root, curve, track_len, track_data)
	_build_obstacles(track_root, curve, track_len, track_data)
	_build_biome_scenery(track_root, curve, track_len, track_data)
	_build_sky_life(track_root, curve, track_len)

	return {
		"root": track_root,
		"curve": curve,
		"length": track_len,
	}


static func _build_closed_curve(waypoints: Array[Vector3]) -> Curve3D:
	var curve := Curve3D.new()
	curve.bake_interval = 1.5
	var count := waypoints.size()
	if count < 3:
		return curve

	for i in range(count):
		var prev_p: Vector3 = waypoints[(i - 1 + count) % count]
		var curr_p: Vector3 = waypoints[i]
		var next_p: Vector3 = waypoints[(i + 1) % count]
		var tangent := (next_p - prev_p) * 0.24
		curve.add_point(curr_p, -tangent, tangent)

	var p0: Vector3 = waypoints[0]
	var prev0: Vector3 = waypoints[count - 1]
	var next0: Vector3 = waypoints[1]
	var tan0 := (next0 - prev0) * 0.24
	curve.add_point(p0, -tan0, tan0)
	return curve


static func _get_half_width_at(track_data, t: float) -> float:
	var half_w: float = track_data.track_width * 0.5
	for split in track_data.split_sections:
		var ts := float(split["t_start"])
		var te := float(split["t_end"])
		if t >= ts and t <= te:
			var edge := minf((t - ts) / 0.025, (te - t) / 0.025)
			var blend := clampf(edge, 0.0, 1.0)
			half_w += float(split.get("extra_width", 14.0)) * 0.5 * blend
			break
	return half_w


static func _build_environment(parent: Node3D, track_data) -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-44, 38, 0) if track_data.id != "wildwasser_riff" else Vector3(-24, 52, 0)
	sun.light_energy = 1.22
	if track_data.id == "wildwasser_riff":
		sun.light_color = Color(1.0, 0.82, 0.62)
	sun.shadow_enabled = true
	parent.add_child(sun)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = track_data.sky_top_color
	sky_mat.sky_horizon_color = track_data.sky_horizon_color
	sky_mat.ground_bottom_color = track_data.deep_water_color
	sky_mat.ground_horizon_color = track_data.sky_horizon_color

	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.68
	env.fog_enabled = true
	env.fog_light_color = track_data.sky_horizon_color
	env.fog_density = 0.00075

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	parent.add_child(world_env)


static func _build_water_surface(parent: Node3D, track_data) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(1800, 1800)
	plane.subdivide_width = 96
	plane.subdivide_depth = 96

	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode specular_schlick_ggx;

uniform vec4 shallow_color : source_color = vec4(0.14, 0.62, 0.82, 1.0);
uniform vec4 deep_color : source_color = vec4(0.05, 0.30, 0.54, 1.0);
uniform vec4 sky_tint : source_color = vec4(0.78, 0.92, 1.0, 1.0);

varying vec3 world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p = rot * p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w1 = sin(world_pos.x * 0.09 + world_pos.z * 0.05 + TIME * 1.4) * 0.14;
	float w2 = cos(world_pos.z * 0.11 - world_pos.x * 0.06 + TIME * 1.1) * 0.12;
	float w3 = sin((world_pos.x - world_pos.z) * 0.05 + TIME * 0.8) * 0.10;
	VERTEX.y += w1 + w2 + w3;
}

void fragment() {
	vec2 p1 = world_pos.xz * 0.075 + vec2(TIME * 0.18, TIME * 0.12);
	vec2 p2 = world_pos.xz * 0.13 - vec2(TIME * 0.14, -TIME * 0.16);
	float n1 = fbm(p1);
	float n2 = fbm(p2);
	float waves = (n1 + n2) * 0.5;

	// Subtle organic caustic sparkle
	float caustic = smoothstep(0.62, 0.84, n1 * n2 * 1.75);
	// Soft Fresnel reflection of the sky at grazing angles
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);

	vec3 base_col = mix(deep_color.rgb, shallow_color.rgb, smoothstep(0.25, 0.78, waves));
	base_col = mix(base_col, sky_tint.rgb, fresnel * 0.42);
	base_col = mix(base_col, vec3(0.95, 0.99, 1.0), caustic * 0.34);

	ALBEDO = base_col;
	ROUGHNESS = mix(0.22, 0.06, fresnel);
	METALLIC = 0.06;
	SPECULAR = 0.65;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("shallow_color", track_data.water_color)
	mat.set_shader_parameter("deep_color", track_data.deep_water_color)
	mat.set_shader_parameter("sky_tint", track_data.sky_horizon_color)

	var mi := MeshInstance3D.new()
	mi.name = "WaterSurface"
	mi.mesh = plane
	mi.material_override = mat
	mi.position = Vector3(190, -0.08, -70)
	parent.add_child(mi)


static func _build_track_lane_and_buoys(parent: Node3D, curve: Curve3D, track_len: float, track_data) -> void:
	var buoys_root := Node3D.new()
	buoys_root.name = "TrackBuoys"
	parent.add_child(buoys_root)

	var col_a := Color(0.96, 0.28, 0.16)
	var col_b := Color(0.98, 0.96, 0.90)
	var cap_col := Color(1.0, 0.88, 0.25)
	if track_data.id == "schaum_schlucht":
		col_a = Color(1.0, 0.78, 0.12)
		col_b = Color(0.18, 0.84, 0.92)
	elif track_data.id == "wildwasser_riff":
		col_a = Color(0.95, 0.42, 0.12)
		col_b = Color(0.28, 0.26, 0.32)
		cap_col = Color(1.0, 0.60, 0.15)

	var mat_a := Props.make_mat(col_a, 0.35)
	var mat_b := Props.make_mat(col_b, 0.35)
	var cap_mat := Props.make_emissive(cap_col, 1.5)

	var body_mesh := CylinderMesh.new()
	body_mesh.top_radius = 0.50
	body_mesh.bottom_radius = 0.78
	body_mesh.height = 1.25

	var cap_mesh := SphereMesh.new()
	cap_mesh.radius = 0.28
	cap_mesh.height = 0.56

	var spacing := 13.5
	var count := int(track_len / spacing)

	for i in range(count):
		var d := float(i) * spacing
		var t := d / track_len
		var half_w := _get_half_width_at(track_data, t)
		var p := curve.sample_baked(d)
		var p_next := curve.sample_baked(fmod(d + 2.0, track_len))
		var tangent := (p_next - p).normalized()
		var right := tangent.cross(Vector3.UP).normalized()
		var mat := mat_a if (i % 2 == 0) else mat_b

		for side: float in [-1.0, 1.0]:
			var pos: Vector3 = p + right * (side * half_w)
			Props.add_m(buoys_root, body_mesh, mat, pos + Vector3(0, 0.45, 0))
			if i % 2 == 0:
				Props.add_m(buoys_root, cap_mesh, cap_mat, pos + Vector3(0, 1.25, 0))


static func _build_split_dividers(parent: Node3D, curve: Curve3D, track_len: float, track_data) -> void:
	var div_root := Node3D.new()
	div_root.name = "SplitDividers"
	parent.add_child(div_root)

	var sand_mat := Props.make_mat(Color(0.90, 0.80, 0.52), 0.85)
	var grass_mat := Props.make_mat(Color(0.24, 0.68, 0.28), 0.78)
	if track_data.id == "wildwasser_riff":
		sand_mat = Props.make_mat(Color(0.26, 0.24, 0.28), 0.9)
		grass_mat = Props.make_mat(Color(0.36, 0.30, 0.34), 0.88)

	var post_mat := Props.make_mat(Color(0.48, 0.28, 0.14), 0.8)
	var arrow_mat := Props.make_emissive(Color(1.0, 0.84, 0.14), 1.4)

	for split in track_data.split_sections:
		var ts := float(split["t_start"]) + 0.018
		var te := float(split["t_end"]) - 0.018
		var div_w := float(split.get("divider_width", 6.0))
		var seg_len := (te - ts) * track_len
		var steps := maxi(3, int(seg_len / 10.5))

		for i in range(steps + 1):
			var frac := float(i) / float(steps)
			var d := (ts + frac * (te - ts)) * track_len
			var p := curve.sample_baked(d)
			var p_next := curve.sample_baked(fmod(d + 2.0, track_len))
			var forward := (p_next - p).normalized()

			var mound := CylinderMesh.new()
			mound.top_radius = div_w * 0.44
			mound.bottom_radius = div_w * 0.58
			mound.height = 2.0
			Props.add_m(div_root, mound, sand_mat, p + Vector3(0, 0.7, 0))

			var cap := SphereMesh.new()
			cap.radius = div_w * 0.42
			cap.height = 1.6
			Props.add_m(div_root, cap, grass_mat, p + Vector3(0, 1.65, 0), Vector3.ZERO, Vector3(1.0, 0.55, 1.0))

			# Festive wooden double-arrow signpost at entrance of split
			if i == 0:
				var sign_node := Node3D.new()
				div_root.add_child(sign_node)
				sign_node.look_at_from_position(p, p + forward, Vector3.UP)
				var post := CylinderMesh.new()
				post.top_radius = 0.28
				post.bottom_radius = 0.34
				post.height = 5.4
				Props.add_m(sign_node, post, post_mat, Vector3(0, 3.2, 0))
				var board := BoxMesh.new()
				board.size = Vector3(4.2, 0.9, 0.25)
				Props.add_m(sign_node, board, arrow_mat, Vector3(0, 5.2, 0))
			elif i == steps / 2:
				# Decorative tree on middle of divider island
				var tree := Props.build_palm_tree(0.85) if track_data.id == "schaum_schlucht" else Props.build_fluffy_tree(0.75)
				if track_data.id != "wildwasser_riff":
					tree.position = p + Vector3(0, 1.5, 0)
					div_root.add_child(tree)


static func _build_start_finish_harbor(parent: WorldAnimator, curve: Curve3D, track_len: float, track_data) -> void:
	var width: float = track_data.track_width
	var arch := Node3D.new()
	arch.name = "StartFinishArch"
	var p0 := curve.sample_baked(0.0)
	var p1 := curve.sample_baked(2.0)
	var forward := (p1 - p0).normalized()
	var right := forward.cross(Vector3.UP).normalized()

	parent.add_child(arch)
	arch.look_at_from_position(p0, p0 + forward, Vector3.UP)

	var pillar_mat := Props.make_mat(Color(0.96, 0.78, 0.12), 0.32)
	var banner_mat := Props.make_mat(Color(0.10, 0.16, 0.28), 0.4)
	var stripe_mat := Props.make_emissive(Color(1.0, 1.0, 1.0), 0.45)

	var half_w := width * 0.5 + 1.0
	var pillar := CylinderMesh.new()
	pillar.top_radius = 0.65
	pillar.bottom_radius = 0.85
	pillar.height = 9.8

	for side in [-1.0, 1.0]:
		Props.add_m(arch, pillar, pillar_mat, Vector3(side * half_w, 4.6, 0.0))

	var banner := BoxMesh.new()
	banner.size = Vector3(width + 3.0, 1.9, 0.85)
	Props.add_m(arch, banner, banner_mat, Vector3(0, 8.8, 0))

	var check_box := BoxMesh.new()
	check_box.size = Vector3(1.1, 0.78, 0.92)
	var cols := int(width / 1.2)
	for c in range(cols):
		var x_pos := -width * 0.5 + 0.6 + float(c) * 1.2
		Props.add_m(arch, check_box, stripe_mat, Vector3(x_pos, 9.2 if (c % 2 == 0) else 8.4, 0))

	var line_mesh := BoxMesh.new()
	line_mesh.size = Vector3(width, 0.08, 1.5)
	Props.add_m(arch, line_mesh, stripe_mat, Vector3(0, 0.04, 0))

	# Flanking spectator piers with cheering ducks right beside the starting grid!
	var dock_d := fmod(track_len - 10.0, track_len)
	var dp := curve.sample_baked(dock_d)
	for side: float in [-1.0, 1.0]:
		var dock_info := Props.build_spectator_dock(5)
		var dock: Node3D = dock_info["root"]
		parent.add_child(dock)
		var dock_pos: Vector3 = dp + right * (side * (half_w + 4.8))
		dock.look_at_from_position(dock_pos, dp, Vector3.UP)
		for spec in dock_info["spectators"]:
			parent.spectators.append({"node": spec, "base_y": spec.position.y, "phase": randf() * TAU})


static func _build_scenic_arches(parent: Node3D, curve: Curve3D, track_len: float, track_data) -> void:
	var group := Node3D.new()
	group.name = "ScenicArches"
	parent.add_child(group)

	for t: float in [0.27, 0.54, 0.81]:
		var d := float(t) * track_len
		var p := curve.sample_baked(d)
		var p_next := curve.sample_baked(fmod(d + 2.5, track_len))
		var forward := (p_next - p).normalized()
		var w := _get_half_width_at(track_data, t) * 2.0
		var arch := Props.build_scenic_arch(w, track_data.id)
		group.add_child(arch)
		arch.look_at_from_position(p, p + forward, Vector3.UP)


static func _build_surface_zones(parent: Node3D, curve: Curve3D, track_len: float, track_data) -> void:
	var group := Node3D.new()
	group.name = "SurfaceZones"
	parent.add_child(group)

	for spec in track_data.surface_zones:
		var ts := float(spec["t_start"])
		var te := float(spec["t_end"])
		var lat := float(spec.get("lateral", 0.0))
		var w := float(spec.get("width", 9.5))
		var kind := String(spec.get("kind", "fast"))

		var total_len := (te - ts) * track_len
		var seg_count := maxi(1, int(ceil(total_len / 28.0)))
		var seg_len := total_len / float(seg_count)

		for s in range(seg_count):
			var frac := (float(s) + 0.5) / float(seg_count)
			var t_mid := ts + frac * (te - ts)
			var d := t_mid * track_len
			var p := curve.sample_baked(d)
			var p_next := curve.sample_baked(fmod(d + 2.5, track_len))
			var forward := (p_next - p).normalized()
			var right := forward.cross(Vector3.UP).normalized()
			var half_w := _get_half_width_at(track_data, t_mid)

			var zone := SurfaceZoneScript.new()
			zone.zone_kind = kind
			zone.zone_width = w
			zone.zone_length = seg_len + 2.0
			group.add_child(zone)
			var pos := p + right * (lat * half_w)
			zone.look_at_from_position(pos, pos + forward, Vector3.UP)


static func _build_ramps(parent: Node3D, curve: Curve3D, track_len: float, track_data) -> void:
	var group := Node3D.new()
	group.name = "JumpRamps"
	parent.add_child(group)

	for spec in track_data.ramps:
		var t := clampf(float(spec["t"]), 0.03, 0.97)
		var lat := float(spec.get("lateral", 0.0))
		var w := float(spec.get("width", 6.5))
		var d := t * track_len
		var p := curve.sample_baked(d)
		var p_next := curve.sample_baked(fmod(d + 2.5, track_len))
		var forward := (p_next - p).normalized()
		var right := forward.cross(Vector3.UP).normalized()
		var half_w := _get_half_width_at(track_data, t)

		var ramp := RampScript.new()
		ramp.ramp_width = w
		group.add_child(ramp)
		var pos := p + right * (lat * half_w)
		ramp.look_at_from_position(pos, pos + forward, Vector3.UP)

		var air_bubble := SoapBubbleScript.new()
		air_bubble.position = pos + forward * 11.0 + Vector3(0, 3.8, 0)
		group.add_child(air_bubble)


static func _build_soap_bubbles(parent: Node3D, curve: Curve3D, track_len: float, track_data) -> void:
	var group := Node3D.new()
	group.name = "SoapBubbles"
	parent.add_child(group)

	for t in track_data.bubble_rows:
		var tc := clampf(t, 0.02, 0.98)
		var d := tc * track_len
		var p := curve.sample_baked(d)
		var p_next := curve.sample_baked(fmod(d + 2.0, track_len))
		var tangent := (p_next - p).normalized()
		var right := tangent.cross(Vector3.UP).normalized()
		var half_w := _get_half_width_at(track_data, tc)

		var in_split := false
		for split in track_data.split_sections:
			if tc >= float(split["t_start"]) and tc <= float(split["t_end"]):
				in_split = true
				break

		var lats: Array = [-0.72, -0.54, -0.36, 0.36, 0.54, 0.72] if in_split else [-0.60, -0.30, 0.0, 0.30, 0.60]
		for lat in lats:
			var bubble := SoapBubbleScript.new()
			bubble.position = p + right * (float(lat) * half_w) + Vector3(0, 1.15, 0)
			group.add_child(bubble)


static func _build_obstacles(parent: Node3D, curve: Curve3D, track_len: float, track_data) -> void:
	var group := Node3D.new()
	group.name = "Obstacles"
	parent.add_child(group)

	for spec in track_data.obstacles:
		var t := clampf(float(spec.get("t", 0.5)), 0.04, 0.97)
		var d := t * track_len
		var lat := float(spec.get("lateral", 0.0))
		var kind := String(spec.get("kind", "rock"))

		var p := curve.sample_baked(d)
		var p_next := curve.sample_baked(fmod(d + 2.0, track_len))
		var tangent := (p_next - p).normalized()
		var right := tangent.cross(Vector3.UP).normalized()
		var half_w := _get_half_width_at(track_data, t)

		var obs := ObstacleScript.new()
		obs.obstacle_kind = kind
		obs.position = p + right * (lat * half_w)
		obs.rotation.y = randf() * TAU
		group.add_child(obs)


static func _build_biome_scenery(parent: WorldAnimator, curve: Curve3D, track_len: float, track_data) -> void:
	var scenery := Node3D.new()
	scenery.name = "Scenery"
	parent.add_child(scenery)

	var biome: String = track_data.id
	var grass_mat := Props.make_mat(Color(0.24, 0.68, 0.28), 0.82)
	var sand_mat := Props.make_mat(Color(0.95, 0.86, 0.58), 0.88)
	if biome == "wildwasser_riff":
		grass_mat = Props.make_mat(Color(0.28, 0.24, 0.30), 0.90)
		sand_mat = Props.make_mat(Color(0.20, 0.18, 0.22), 0.92)

	var lighthouse_placed := false
	var island_count := 32

	for i in range(island_count):
		var t := float(i) / float(island_count)
		var d := t * track_len
		var p := curve.sample_baked(d)
		var p_next := curve.sample_baked(fmod(d + 2.0, track_len))
		var tangent := (p_next - p).normalized()
		var right := tangent.cross(Vector3.UP).normalized()
		var half_w := _get_half_width_at(track_data, t)
		var side := 1.0 if (i % 2 == 0) else -1.0

		# Floating lily pads (Entensee) or rubber swim rings (Schaum-Schlucht) near track edge!
		if biome == "entensee_lagune":
			var lp := Props.build_lily_pad(randf_range(0.9, 1.45), i % 2 == 0)
			lp.position = p + right * (side * (half_w + randf_range(3.5, 9.5)))
			lp.rotation.y = randf() * TAU
			scenery.add_child(lp)
		elif biome == "schaum_schlucht" and i % 2 == 0:
			var ring := TorusMesh.new()
			ring.inner_radius = 0.85
			ring.outer_radius = 1.55
			var r_col := Color(1.0, 0.38, 0.68) if (i % 4 == 0) else Color(1.0, 0.84, 0.16)
			Props.add_m(scenery, ring, Props.make_mat(r_col, 0.28), p + right * (side * (half_w + 5.5)) + Vector3(0, 0.25, 0))

		# Scenic Islands outside track
		var pos := p + right * (side * (half_w + 22.0 + float((i * 11) % 20)))
		var closest := curve.sample_baked(curve.get_closest_offset(pos))
		if pos.distance_to(closest) < half_w + 14.0:
			continue

		var island := Node3D.new()
		island.position = pos
		scenery.add_child(island)

		var scale_f := 1.0 + float(i % 3) * 0.38
		var base := CylinderMesh.new()
		base.top_radius = 9.0 * scale_f
		base.bottom_radius = 13.0 * scale_f
		base.height = 2.2
		Props.add_m(island, base, sand_mat, Vector3(0, 0.5, 0))

		var mound := SphereMesh.new()
		mound.radius = 7.6 * scale_f
		mound.height = 5.4 * scale_f
		Props.add_m(island, mound, grass_mat, Vector3(0, 1.1, 0), Vector3.ZERO, Vector3(1.0, 0.42, 1.0))

		# Place signature biome landmarks & props on the island
		if biome == "entensee_lagune":
			if not lighthouse_placed and i >= 4:
				lighthouse_placed = true
				var lh := Props.build_lighthouse(1.05)
				lh["root"].position = Vector3(0, 1.4, 0)
				island.add_child(lh["root"])
				parent.lighthouse_beams.append(lh["beam"])
			else:
				for k in range(2):
					var tr := Props.build_fluffy_tree(randf_range(0.85, 1.25))
					tr.position = Vector3((float(k) - 0.5) * 5.2, 1.4, float((i + k) % 3 - 1) * 3.0)
					island.add_child(tr)
				# Extra cheering dock on every 8th island
				if i % 8 == 3:
					var dock_info := Props.build_spectator_dock(4)
					var dock: Node3D = dock_info["root"]
					parent.add_child(dock)
					var d_pos := p + right * (side * (half_w + 6.0))
					dock.look_at_from_position(d_pos, p, Vector3.UP)
					for spec in dock_info["spectators"]:
						parent.spectators.append({"node": spec, "base_y": spec.position.y, "phase": randf() * TAU})

		elif biome == "schaum_schlucht":
			for k in range(2):
				var palm := Props.build_palm_tree(randf_range(0.95, 1.35))
				palm.position = Vector3((float(k) - 0.5) * 5.0, 1.4, float((i + k) % 3 - 1) * 2.8)
				palm.rotation.y = randf() * TAU
				island.add_child(palm)
			if i % 2 == 0:
				var u_col := Color(0.96, 0.24, 0.24) if (i % 4 == 0) else Color(0.16, 0.72, 0.96)
				var umb := Props.build_beach_umbrella(u_col)
				umb.position = Vector3(2.8, 1.4, 2.5)
				umb.rotation_degrees = Vector3(8, randf() * 360.0, 0)
				island.add_child(umb)

		else:
			# Wildwasser-Riff: dramatic volcanoes & jagged basalt spires!
			if i % 5 == 2:
				var volc := Props.build_volcano(randf_range(0.85, 1.25))
				volc.position = Vector3(0, 1.0, 0)
				island.add_child(volc)
			else:
				var spire_mat := Props.make_mat(Color(0.24, 0.22, 0.28), 0.9)
				var spire := CylinderMesh.new()
				spire.top_radius = 0.6 * scale_f
				spire.bottom_radius = 3.2 * scale_f
				spire.height = 12.0 * scale_f
				Props.add_m(island, spire, spire_mat, Vector3(-2.0, 5.5 * scale_f, 1.0), Vector3(6, 0, -8))
				Props.add_m(island, spire, spire_mat, Vector3(2.5, 4.2 * scale_f, -1.5), Vector3(-5, 0, 10), Vector3(0.8, 0.75, 0.8))


static func _build_sky_life(parent: WorldAnimator, curve: Curve3D, track_len: float) -> void:
	var sky_group := Node3D.new()
	sky_group.name = "SkyLife"
	parent.add_child(sky_group)

	# 16 fluffy clouds drifting overhead
	for i in range(16):
		var cloud := Props.build_cloud(randf_range(1.2, 2.3))
		cloud.position = Vector3(
			randf_range(-280.0, 620.0),
			randf_range(58.0, 95.0),
			randf_range(-420.0, 320.0)
		)
		sky_group.add_child(cloud)
		parent.clouds.append(cloud)

	# 7 circling seagulls gliding high over the track
	for j in range(7):
		var d := (float(j) / 7.0) * track_len
		var center := curve.sample_baked(d) + Vector3(0, randf_range(26.0, 42.0), 0)
		var gull := Props.build_seagull()
		sky_group.add_child(gull)
		parent.seagulls.append({
			"node": gull,
			"center": center,
			"radius": randf_range(22.0, 40.0),
			"speed": randf_range(0.35, 0.62),
			"angle": randf() * TAU,
		})
