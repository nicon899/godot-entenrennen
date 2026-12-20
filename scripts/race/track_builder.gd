class_name TrackBuilder
extends RefCounted

const SoapBubbleScript = preload("res://scripts/gameplay/soap_bubble.gd")
const ObstacleScript = preload("res://scripts/gameplay/obstacle.gd")
const RampScript = preload("res://scripts/gameplay/ramp.gd")
const SurfaceZoneScript = preload("res://scripts/gameplay/surface_zone.gd")


static func build_track(parent: Node3D, track_data) -> Dictionary:
	var track_root := Node3D.new()
	track_root.name = "GeneratedTrack"
	parent.add_child(track_root)

	var curve := _build_closed_curve(track_data.waypoints)
	var track_len := curve.get_baked_length()

	_build_environment(track_root, track_data)
	_build_water_surface(track_root, track_data)
	_build_track_lane_and_buoys(track_root, curve, track_len, track_data)
	_build_split_dividers(track_root, curve, track_len, track_data)
	_build_start_finish_arch(track_root, curve, track_data.track_width)
	_build_surface_zones(track_root, curve, track_len, track_data)
	_build_ramps(track_root, curve, track_len, track_data)
	_build_soap_bubbles(track_root, curve, track_len, track_data)
	_build_obstacles(track_root, curve, track_len, track_data)
	_build_scenery_islands(track_root, curve, track_len, track_data)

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
	env.ambient_light_energy = 0.62
	env.fog_enabled = true
	env.fog_light_color = track_data.sky_horizon_color
	env.fog_density = 0.0009

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	parent.add_child(world_env)


static func _build_water_surface(parent: Node3D, track_data) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(1800, 1800)
	plane.subdivide_width = 80
	plane.subdivide_depth = 80

	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode specular_schlick_ggx;

uniform vec4 shallow_color : source_color = vec4(0.14, 0.62, 0.82, 1.0);
uniform vec4 deep_color : source_color = vec4(0.06, 0.34, 0.56, 1.0);

void vertex() {
	float w1 = sin(VERTEX.x * 0.14 + TIME * 1.8) * 0.12;
	float w2 = cos(VERTEX.z * 0.12 + TIME * 1.4) * 0.12;
	VERTEX.y += w1 + w2;
}

void fragment() {
	float ripple = sin(UV.x * 180.0 + TIME * 1.6) * cos(UV.y * 180.0 - TIME * 1.3);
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
	mi.position = Vector3(190, -0.08, -70)
	parent.add_child(mi)


static func _build_track_lane_and_buoys(parent: Node3D, curve: Curve3D, track_len: float, track_data) -> void:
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
	buoy_mesh.radius = 0.72
	buoy_mesh.height = 1.44

	var spacing := 12.5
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

		for side in [-1.0, 1.0]:
			var mi := MeshInstance3D.new()
			mi.mesh = buoy_mesh
			mi.material_override = mat
			mi.position = p + right * (side * half_w) + Vector3(0, 0.3, 0)
			buoys_root.add_child(mi)


static func _build_split_dividers(parent: Node3D, curve: Curve3D, track_len: float, track_data) -> void:
	var div_root := Node3D.new()
	div_root.name = "SplitDividers"
	parent.add_child(div_root)

	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.76, 0.68, 0.44)
	rock_mat.roughness = 0.85

	var grass_mat := StandardMaterial3D.new()
	grass_mat.albedo_color = Color(0.24, 0.68, 0.28)
	grass_mat.roughness = 0.8

	var sign_mat := StandardMaterial3D.new()
	sign_mat.albedo_color = Color(1.0, 0.84, 0.14)
	sign_mat.emission_enabled = true
	sign_mat.emission = Color(1.0, 0.78, 0.1)
	sign_mat.emission_energy_multiplier = 0.9

	for split in track_data.split_sections:
		var ts := float(split["t_start"]) + 0.018
		var te := float(split["t_end"]) - 0.018
		var div_w := float(split.get("divider_width", 6.0))
		var seg_len := (te - ts) * track_len
		var steps := maxi(3, int(seg_len / 9.5))

		for i in range(steps + 1):
			var frac := float(i) / float(steps)
			var d := (ts + frac * (te - ts)) * track_len
			var p := curve.sample_baked(d)

			var mound := CylinderMesh.new()
			mound.top_radius = div_w * 0.44
			mound.bottom_radius = div_w * 0.56
			mound.height = 2.0
			var mmi := MeshInstance3D.new()
			mmi.mesh = mound
			mmi.material_override = rock_mat
			mmi.position = p + Vector3(0, 0.7, 0)
			div_root.add_child(mmi)

			var cap := SphereMesh.new()
			cap.radius = div_w * 0.40
			cap.height = 1.6
			var cmi := MeshInstance3D.new()
			cmi.mesh = cap
			cmi.material_override = grass_mat
			cmi.position = p + Vector3(0, 1.65, 0)
			cmi.scale = Vector3(1.0, 0.55, 1.0)
			div_root.add_child(cmi)

			# Bright yellow split-marker beacon at entrance of divider
			if i == 0:
				var beacon := CylinderMesh.new()
				beacon.top_radius = 0.5
				beacon.bottom_radius = 0.5
				beacon.height = 4.5
				var bmi := MeshInstance3D.new()
				bmi.mesh = beacon
				bmi.material_override = sign_mat
				bmi.position = p + Vector3(0, 3.4, 0)
				div_root.add_child(bmi)


static func _build_start_finish_arch(parent: Node3D, curve: Curve3D, width: float) -> void:
	var arch := Node3D.new()
	arch.name = "StartFinishArch"
	var p0 := curve.sample_baked(0.0)
	var p1 := curve.sample_baked(2.0)
	var forward := (p1 - p0).normalized()

	parent.add_child(arch)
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

	var half_w := width * 0.5 + 0.8
	var pillar := CylinderMesh.new()
	pillar.top_radius = 0.6
	pillar.bottom_radius = 0.8
	pillar.height = 9.5

	for side in [-1.0, 1.0]:
		var mi := MeshInstance3D.new()
		mi.mesh = pillar
		mi.material_override = pillar_mat
		mi.position = Vector3(side * half_w, 4.5, 0.0)
		arch.add_child(mi)

	var banner := BoxMesh.new()
	banner.size = Vector3(width + 2.6, 1.8, 0.8)
	var bmi := MeshInstance3D.new()
	bmi.mesh = banner
	bmi.material_override = banner_mat
	bmi.position = Vector3(0, 8.6, 0)
	arch.add_child(bmi)

	var check_box := BoxMesh.new()
	check_box.size = Vector3(1.1, 0.75, 0.88)
	var cols := int(width / 1.2)
	for c in range(cols):
		var x_pos := -width * 0.5 + 0.6 + float(c) * 1.2
		var cm := MeshInstance3D.new()
		cm.mesh = check_box
		cm.material_override = stripe_mat
		cm.position = Vector3(x_pos, 9.0 if (c % 2 == 0) else 8.2, 0)
		arch.add_child(cm)

	var line_mesh := BoxMesh.new()
	line_mesh.size = Vector3(width, 0.08, 1.4)
	var lmi := MeshInstance3D.new()
	lmi.mesh = line_mesh
	lmi.material_override = stripe_mat
	lmi.position = Vector3(0, 0.04, 0)
	arch.add_child(lmi)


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

		# Bonus mid-air soap bubble floating right above the jump arc!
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

		var lats: Array = [-0.66, -0.44, 0.44, 0.66] if in_split else [-0.52, -0.18, 0.18, 0.52]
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


static func _build_scenery_islands(parent: Node3D, curve: Curve3D, track_len: float, track_data) -> void:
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

	var island_count := 26
	for i in range(island_count):
		var t := float(i) / float(island_count)
		var d := t * track_len
		var p := curve.sample_baked(d)
		var p_next := curve.sample_baked(fmod(d + 2.0, track_len))
		var tangent := (p_next - p).normalized()
		var right := tangent.cross(Vector3.UP).normalized()
		var half_w := _get_half_width_at(track_data, t)
		var side := 1.0 if (i % 2 == 0) else -1.0
		var pos := p + right * (side * (half_w + 22.0 + float((i * 11) % 18)))

		var closest := curve.sample_baked(curve.get_closest_offset(pos))
		if pos.distance_to(closest) < half_w + 13.0:
			continue

		var island := Node3D.new()
		island.position = pos
		scenery.add_child(island)

		var scale_f := 1.0 + float(i % 3) * 0.35
		var base := CylinderMesh.new()
		base.top_radius = 8.5 * scale_f
		base.bottom_radius = 12.0 * scale_f
		base.height = 2.0
		var bmi := MeshInstance3D.new()
		bmi.mesh = base
		bmi.material_override = sand_mat
		bmi.position = Vector3(0, 0.5, 0)
		island.add_child(bmi)

		var mound := SphereMesh.new()
		mound.radius = 7.2 * scale_f
		mound.height = 5.4 * scale_f
		var mmi := MeshInstance3D.new()
		mmi.mesh = mound
		mmi.material_override = grass_mat
		mmi.position = Vector3(0, 1.0, 0)
		mmi.scale = Vector3(1.0, 0.45, 1.0)
		island.add_child(mmi)

		# Trees on island
		for tree_i in range(2):
			var tx := (float(tree_i) - 0.5) * 4.5
			var tz := float((i + tree_i) % 3 - 1) * 2.5
			var trunk := CylinderMesh.new()
			trunk.top_radius = 0.4
			trunk.bottom_radius = 0.65
			trunk.height = 5.5
			var tmi := MeshInstance3D.new()
			tmi.mesh = trunk
			tmi.material_override = trunk_mat
			tmi.position = Vector3(tx, 3.8, tz)
			island.add_child(tmi)

			var crown := SphereMesh.new()
			crown.radius = 2.9
			crown.height = 5.0
			var cmi := MeshInstance3D.new()
			cmi.mesh = crown
			cmi.material_override = leaf_mat
			cmi.position = Vector3(tx, 7.2, tz)
			island.add_child(cmi)
