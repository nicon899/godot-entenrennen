class_name TrackBuilder
extends RefCounted

const SoapBubbleScript = preload("res://scripts/gameplay/soap_bubble.gd")
const ObstacleScript = preload("res://scripts/gameplay/obstacle.gd")


static func build_track(parent: Node3D, track_data) -> Dictionary:
	var track_root := Node3D.new()
	track_root.name = "GeneratedTrack"
	parent.add_child(track_root)

	var curve := _build_closed_curve(track_data.waypoints)
	var track_len := curve.get_baked_length()

	_build_environment(track_root, track_data)
	_build_water_surface(track_root, track_data)
	_build_track_lane_and_buoys(track_root, curve, track_len, track_data.track_width)
	_build_start_finish_arch(track_root, curve, track_data.track_width)
	_build_soap_bubbles(track_root, curve, track_len, track_data)
	_build_obstacles(track_root, curve, track_len, track_data)
	_build_scenery_islands(track_root, curve, track_len, track_data.track_width)

	return {
		"root": track_root,
		"curve": curve,
		"length": track_len,
	}


static func _build_closed_curve(waypoints: Array[Vector3]) -> Curve3D:
	var curve := Curve3D.new()
	curve.bake_interval = 1.0
	var count := waypoints.size()
	if count < 3:
		return curve

	for i in range(count):
		var prev_p: Vector3 = waypoints[(i - 1 + count) % count]
		var curr_p: Vector3 = waypoints[i]
		var next_p: Vector3 = waypoints[(i + 1) % count]
		var tangent := (next_p - prev_p) * 0.24
		curve.add_point(curr_p, -tangent, tangent)

	# Close loop seamlessly back to waypoint 0
	var p0: Vector3 = waypoints[0]
	var prev0: Vector3 = waypoints[count - 1]
	var next0: Vector3 = waypoints[1]
	var tan0 := (next0 - prev0) * 0.24
	curve.add_point(p0, -tan0, tan0)
	return curve


static func _build_environment(parent: Node3D, track_data) -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-48, 35, 0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	parent.add_child(sun)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = track_data.sky_top_color
	sky_mat.sky_horizon_color = track_data.sky_horizon_color
	sky_mat.ground_bottom_color = track_data.deep_water_color
	sky_mat.ground_horizon_color = track_data.water_color

	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.6
	env.fog_enabled = true
	env.fog_light_color = track_data.sky_horizon_color
	env.fog_density = 0.0018

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	parent.add_child(world_env)


static func _build_water_surface(parent: Node3D, track_data) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(900, 900)
	plane.subdivide_width = 64
	plane.subdivide_depth = 64

	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode specular_schlick_ggx;

uniform vec4 shallow_color : source_color = vec4(0.14, 0.62, 0.82, 1.0);
uniform vec4 deep_color : source_color = vec4(0.06, 0.34, 0.56, 1.0);

void vertex() {
	float w1 = sin(VERTEX.x * 0.16 + TIME * 1.8) * 0.12;
	float w2 = cos(VERTEX.z * 0.14 + TIME * 1.4) * 0.12;
	VERTEX.y += w1 + w2;
}

void fragment() {
	float ripple = sin(UV.x * 95.0 + TIME * 1.6) * cos(UV.y * 95.0 - TIME * 1.3);
	float foam = smoothstep(0.65, 0.95, ripple);
	vec3 col = mix(deep_color.rgb, shallow_color.rgb, 0.55 + ripple * 0.25);
	col = mix(col, vec3(0.92, 0.98, 1.0), foam * 0.22);
	ALBEDO = col;
	ROUGHNESS = 0.18;
	METALLIC = 0.08;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("shallow_color", track_data.water_color)
	mat.set_shader_parameter("deep_color", track_data.deep_water_color)

	var mi := MeshInstance3D.new()
	mi.name = "WaterSurface"
	mi.mesh = plane
	mi.material_override = mat
	mi.position = Vector3(60, -0.08, -40)
	parent.add_child(mi)


static func _build_track_lane_and_buoys(parent: Node3D, curve: Curve3D, track_len: float, width: float) -> void:
	var buoys_root := Node3D.new()
	buoys_root.name = "TrackBuoys"
	parent.add_child(buoys_root)

	var mat_a := StandardMaterial3D.new()
	mat_a.albedo_color = Color(0.98, 0.32, 0.14)
	mat_a.roughness = 0.35

	var mat_b := StandardMaterial3D.new()
	mat_b.albedo_color = Color(1.0, 0.95, 0.85)
	mat_b.roughness = 0.35

	var buoy_mesh := SphereMesh.new()
	buoy_mesh.radius = 0.65
	buoy_mesh.height = 1.3

	var spacing := 9.5
	var count := int(track_len / spacing)
	var half_w := width * 0.5

	for i in range(count):
		var d := float(i) * spacing
		var p := curve.sample_baked(d)
		var p_next := curve.sample_baked(fmod(d + 1.5, track_len))
		var tangent := (p_next - p).normalized()
		var right := tangent.cross(Vector3.UP).normalized()
		var mat := mat_a if (i % 2 == 0) else mat_b

		for side in [-1.0, 1.0]:
			var mi := MeshInstance3D.new()
			mi.mesh = buoy_mesh
			mi.material_override = mat
			mi.position = p + right * (side * half_w) + Vector3(0, 0.25, 0)
			buoys_root.add_child(mi)


static func _build_start_finish_arch(parent: Node3D, curve: Curve3D, width: float) -> void:
	var arch := Node3D.new()
	arch.name = "StartFinishArch"
	var p0 := curve.sample_baked(0.0)
	var p1 := curve.sample_baked(2.0)
	var forward := (p1 - p0).normalized()

	parent.add_child(arch)
	# Orient arch so -Z faces forward along track
	arch.look_at_from_position(p0, p0 + forward, Vector3.UP)

	var pillar_mat := StandardMaterial3D.new()
	pillar_mat.albedo_color = Color(0.96, 0.78, 0.12)
	pillar_mat.roughness = 0.35

	var banner_mat := StandardMaterial3D.new()
	banner_mat.albedo_color = Color(0.12, 0.14, 0.18)
	banner_mat.roughness = 0.4

	var stripe_mat := StandardMaterial3D.new()
	stripe_mat.albedo_color = Color(1.0, 1.0, 1.0)
	stripe_mat.emission_enabled = true
	stripe_mat.emission = Color(1.0, 1.0, 1.0)
	stripe_mat.emission_energy_multiplier = 0.4

	var half_w := width * 0.5 + 0.6
	var pillar := CylinderMesh.new()
	pillar.top_radius = 0.55
	pillar.bottom_radius = 0.75
	pillar.height = 8.5

	for side in [-1.0, 1.0]:
		var mi := MeshInstance3D.new()
		mi.mesh = pillar
		mi.material_override = pillar_mat
		mi.position = Vector3(side * half_w, 4.0, 0.0)
		arch.add_child(mi)

	var banner := BoxMesh.new()
	banner.size = Vector3(width + 2.2, 1.6, 0.7)
	var bmi := MeshInstance3D.new()
	bmi.mesh = banner
	bmi.material_override = banner_mat
	bmi.position = Vector3(0, 7.6, 0)
	arch.add_child(bmi)

	# Checkered blocks along banner
	var check_box := BoxMesh.new()
	check_box.size = Vector3(1.1, 0.7, 0.78)
	var cols := int(width / 1.2)
	for c in range(cols):
		if c % 2 == 0:
			var x_pos := -width * 0.5 + 0.6 + float(c) * 1.2
			var c1 := MeshInstance3D.new()
			c1.mesh = check_box
			c1.material_override = stripe_mat
			c1.position = Vector3(x_pos, 7.95, 0)
			arch.add_child(c1)
		else:
			var x_pos := -width * 0.5 + 0.6 + float(c) * 1.2
			var c2 := MeshInstance3D.new()
			c2.mesh = check_box
			c2.material_override = stripe_mat
			c2.position = Vector3(x_pos, 7.25, 0)
			arch.add_child(c2)

	# Floating start/finish line stripe on water
	var line_mesh := BoxMesh.new()
	line_mesh.size = Vector3(width, 0.08, 1.2)
	var lmi := MeshInstance3D.new()
	lmi.mesh = line_mesh
	lmi.material_override = stripe_mat
	lmi.position = Vector3(0, 0.04, 0)
	arch.add_child(lmi)


static func _build_soap_bubbles(parent: Node3D, curve: Curve3D, track_len: float, track_data) -> void:
	var group := Node3D.new()
	group.name = "SoapBubbles"
	parent.add_child(group)

	for t in track_data.bubble_rows:
		var d := clampf(t, 0.02, 0.98) * track_len
		var p := curve.sample_baked(d)
		var p_next := curve.sample_baked(fmod(d + 1.5, track_len))
		var tangent := (p_next - p).normalized()
		var right := tangent.cross(Vector3.UP).normalized()

		for lat in [-0.34, 0.0, 0.34]:
			var bubble := SoapBubbleScript.new()
			bubble.position = p + right * (lat * track_data.track_width * 0.5) + Vector3(0, 1.15, 0)
			group.add_child(bubble)


static func _build_obstacles(parent: Node3D, curve: Curve3D, track_len: float, track_data) -> void:
	var group := Node3D.new()
	group.name = "Obstacles"
	parent.add_child(group)

	for spec in track_data.obstacles:
		var d := clampf(float(spec.get("t", 0.5)), 0.05, 0.96) * track_len
		var lat := float(spec.get("lateral", 0.0))
		var kind := String(spec.get("kind", "rock"))

		var p := curve.sample_baked(d)
		var p_next := curve.sample_baked(fmod(d + 1.5, track_len))
		var tangent := (p_next - p).normalized()
		var right := tangent.cross(Vector3.UP).normalized()

		var obs := ObstacleScript.new()
		obs.obstacle_kind = kind
		obs.position = p + right * (lat * track_data.track_width * 0.5)
		obs.rotation.y = randf() * TAU
		group.add_child(obs)


static func _build_scenery_islands(parent: Node3D, curve: Curve3D, track_len: float, width: float) -> void:
	var scenery := Node3D.new()
	scenery.name = "Scenery"
	parent.add_child(scenery)

	var grass_mat := StandardMaterial3D.new()
	grass_mat.albedo_color = Color(0.24, 0.66, 0.28)
	grass_mat.roughness = 0.85

	var sand_mat := StandardMaterial3D.new()
	sand_mat.albedo_color = Color(0.92, 0.84, 0.58)
	sand_mat.roughness = 0.9

	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.45, 0.28, 0.14)

	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.albedo_color = Color(0.14, 0.52, 0.20)

	var island_count := 10
	for i in range(island_count):
		var d := (float(i) / float(island_count)) * track_len
		var p := curve.sample_baked(d)
		var p_next := curve.sample_baked(fmod(d + 2.0, track_len))
		var tangent := (p_next - p).normalized()
		var right := tangent.cross(Vector3.UP).normalized()
		var side := 1.0 if (i % 2 == 0) else -1.0
		var pos := p + right * (side * (width * 0.5 + 18.0 + float((i * 7) % 12)))

		# Ensure island does not overlap another part of the track
		var closest := curve.sample_baked(curve.get_closest_offset(pos))
		if pos.distance_to(closest) < width * 0.5 + 10.0:
			continue

		var island := Node3D.new()
		island.position = pos
		scenery.add_child(island)

		var base := CylinderMesh.new()
		base.top_radius = 6.5
		base.bottom_radius = 9.0
		base.height = 1.6
		var bmi := MeshInstance3D.new()
		bmi.mesh = base
		bmi.material_override = sand_mat
		bmi.position = Vector3(0, 0.4, 0)
		island.add_child(bmi)

		var mound := SphereMesh.new()
		mound.radius = 5.5
		mound.height = 4.2
		var mmi := MeshInstance3D.new()
		mmi.mesh = mound
		mmi.material_override = grass_mat
		mmi.position = Vector3(0, 0.8, 0)
		mmi.scale = Vector3(1.0, 0.45, 1.0)
		island.add_child(mmi)

		# Simple decorative tree
		var trunk := CylinderMesh.new()
		trunk.top_radius = 0.35
		trunk.bottom_radius = 0.55
		trunk.height = 4.5
		var tmi := MeshInstance3D.new()
		tmi.mesh = trunk
		tmi.material_override = trunk_mat
		tmi.position = Vector3(0.5, 3.2, 0.0)
		island.add_child(tmi)

		var crown := SphereMesh.new()
		crown.radius = 2.4
		crown.height = 4.2
		var cmi := MeshInstance3D.new()
		cmi.mesh = crown
		cmi.material_override = leaf_mat
		cmi.position = Vector3(0.5, 6.2, 0.0)
		island.add_child(cmi)
