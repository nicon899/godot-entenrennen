class_name TrackBuilder
extends RefCounted

const SoapBubbleScript = preload("res://scripts/gameplay/soap_bubble.gd")
const ObstacleScript = preload("res://scripts/gameplay/obstacle.gd")
const MovingHazardScript = preload("res://scripts/gameplay/moving_hazard.gd")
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
	if track_data.has_elevation:
		_build_elevated_river_channel(track_root, curve, track_len, track_data)
		_build_waterfalls(track_root, curve, track_len, track_data)
	_build_track_lane_and_buoys(track_root, curve, track_len, track_data)
	_build_split_dividers(track_root, curve, track_len, track_data)
	_build_start_finish_harbor(track_root, curve, track_len, track_data)
	_build_scenic_arches(track_root, curve, track_len, track_data)
	_build_surface_zones(track_root, curve, track_len, track_data)
	_build_ramps(track_root, curve, track_len, track_data)
	_build_soap_bubbles(track_root, curve, track_len, track_data)
	_build_obstacles(track_root, curve, track_len, track_data)
	_build_moving_hazards(track_root, curve, track_len, track_data)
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


static func _sample_track_pos(curve: Curve3D, track_len: float, track_data, d: float) -> Vector3:
	var dc := fposmod(d, track_len)
	var p := curve.sample_baked(dc)
	if track_data.has_elevation:
		p.y = track_data.sample_elevation(dc / track_len)
	return p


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
	var is_volcanic: bool = (track_data.id == "wildwasser_riff" or track_data.id == "nessie_vulkansee")
	sun.rotation_degrees = Vector3(-24, 52, 0) if is_volcanic else Vector3(-44, 38, 0)
	sun.light_energy = 1.22
	if is_volcanic:
		sun.light_color = Color(1.0, 0.80, 0.58)
	# Shadows are expensive in WebGL2 Compatibility mode; keep them off on Web and fast on Desktop
	if not OS.has_feature("web"):
		sun.shadow_enabled = true
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		sun.directional_shadow_max_distance = 75.0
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
	var is_web := OS.has_feature("web")
	var plane := PlaneMesh.new()
	plane.size = Vector2(1800, 1800)
	plane.subdivide_width = 28 if is_web else 56
	plane.subdivide_depth = 28 if is_web else 56

	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode specular_schlick_ggx;

uniform vec4 shallow_color : source_color = vec4(0.14, 0.62, 0.82, 1.0);
uniform vec4 deep_color : source_color = vec4(0.05, 0.30, 0.54, 1.0);
uniform vec4 sky_tint : source_color = vec4(0.78, 0.92, 1.0, 1.0);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w1 = sin(world_pos.x * 0.09 + world_pos.z * 0.05 + TIME * 1.4) * 0.14;
	float w2 = cos(world_pos.z * 0.11 - world_pos.x * 0.06 + TIME * 1.1) * 0.12;
	VERTEX.y += w1 + w2;
}

void fragment() {
	vec2 p = world_pos.xz;
	float s1 = sin(p.x * 0.24 + TIME * 0.9 + sin(p.y * 0.17 - TIME * 0.6)) * 0.5 + 0.5;
	float s2 = cos(p.y * 0.29 - TIME * 0.8 + sin(p.x * 0.21 + TIME * 0.5)) * 0.5 + 0.5;
	float waves = (s1 + s2) * 0.5;

	float caustic = smoothstep(0.68, 0.94, s1 * s2 * 1.35);
	float ndv = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = ndv * ndv * ndv;

	vec3 base_col = mix(deep_color.rgb, shallow_color.rgb, smoothstep(0.22, 0.80, waves));
	base_col = mix(base_col, sky_tint.rgb, fresnel * 0.42);
	base_col = mix(base_col, vec3(0.95, 0.99, 1.0), caustic * 0.30);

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
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(190, -0.08, -70)
	parent.add_child(mi)


static func _build_elevated_river_channel(parent: Node3D, curve: Curve3D, track_len: float, track_data) -> void:
	var river_root := Node3D.new()
	river_root.name = "ElevatedRiver"
	parent.add_child(river_root)

	var step_len := 3.5
	var segs := maxi(60, int(track_len / step_len))

	# 1. Flowing 3D River & Waterfall Water Ribbon (automatically foams white on steep drops!)
	var st_water := SurfaceTool.new()
	st_water.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 2. Rock embankments & cliffs supporting the elevated river
	var st_rock := SurfaceTool.new()
	st_rock.begin(Mesh.PRIMITIVE_TRIANGLES)

	var pts: Array[Vector3] = []
	var rights: Array[Vector3] = []
	var half_ws: Array[float] = []
	var slopes: Array[float] = []

	for i in range(segs + 1):
		var frac := float(i) / float(segs)
		var d := fmod(frac * track_len, track_len)
		var p := _sample_track_pos(curve, track_len, track_data, d)
		var p_next := _sample_track_pos(curve, track_len, track_data, d + 3.0)
		var fwd := (p_next - p)
		var horiz_fwd := Vector3(fwd.x, 0.0, fwd.z).normalized()
		var right := horiz_fwd.cross(Vector3.UP).normalized()
		var hw := _get_half_width_at(track_data, frac) + 1.8
		var drop_rate := clampf((p.y - p_next.y) / 3.0, 0.0, 1.0)

		pts.append(p)
		rights.append(right)
		half_ws.append(hw)
		slopes.append(drop_rate)

	var mist_mat := Props.make_emissive(Color(0.92, 0.98, 1.0), 0.8, 0.62)
	var mist_sphere := SphereMesh.new()
	mist_sphere.radius = 2.6
	mist_sphere.height = 3.8
	var mist_cooldown := 0

	for i in range(segs):
		var p0 := pts[i]
		var p1 := pts[i + 1]
		var r0 := rights[i]
		var r1 := rights[i + 1]
		var w0 := half_ws[i]
		var w1 := half_ws[i + 1]
		var s0 := slopes[i]
		var s1 := slopes[i + 1]

		var v0 := float(i) * 0.35
		var v1 := float(i + 1) * 0.35

		# Water surface quad (slightly below y=0 when in valley lake so lake blends cleanly)
		var y0 := p0.y - 0.04
		var y1 := p1.y - 0.04
		var l0 := Vector3(p0.x, y0, p0.z) - r0 * w0
		var rt0 := Vector3(p0.x, y0, p0.z) + r0 * w0
		var l1 := Vector3(p1.x, y1, p1.z) - r1 * w1
		var rt1 := Vector3(p1.x, y1, p1.z) + r1 * w1

		var c0 := Color(s0, 0.0, 0.0, 1.0)
		var c1 := Color(s1, 0.0, 0.0, 1.0)

		_add_quad(st_water, l0, rt0, rt1, l1, Vector2(0, v0), Vector2(1, v0), Vector2(1, v1), Vector2(0, v1), c0, c1)

		# Supporting rock banks & cliffs whenever elevated above valley lake
		if p0.y > 0.6 or p1.y > 0.6:
			var bank_h := 1.4
			var base_y0 := minf(-1.5, p0.y - 18.0)
			var base_y1 := minf(-1.5, p1.y - 18.0)

			# Left cliff wall
			var lt0 := Vector3(p0.x, p0.y + bank_h, p0.z) - r0 * (w0 + 0.6)
			var lt1 := Vector3(p1.x, p1.y + bank_h, p1.z) - r1 * (w1 + 0.6)
			var lb0 := Vector3(p0.x, base_y0, p0.z) - r0 * (w0 + 7.5)
			var lb1 := Vector3(p1.x, base_y1, p1.z) - r1 * (w1 + 7.5)
			_add_quad(st_rock, lb0, lt0, lt1, lb1, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Color.WHITE, Color.WHITE)
			# Left top rim
			var li0 := Vector3(p0.x, y0 - 0.2, p0.z) - r0 * (w0 - 0.5)
			var li1 := Vector3(p1.x, y1 - 0.2, p1.z) - r1 * (w1 - 0.5)
			_add_quad(st_rock, lt0, li0, li1, lt1, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Color.WHITE, Color.WHITE)

			# Right cliff wall
			var rt_top0 := Vector3(p0.x, p0.y + bank_h, p0.z) + r0 * (w0 + 0.6)
			var rt_top1 := Vector3(p1.x, p1.y + bank_h, p1.z) + r1 * (w1 + 0.6)
			var rb0 := Vector3(p0.x, base_y0, p0.z) + r0 * (w0 + 7.5)
			var rb1 := Vector3(p1.x, base_y1, p1.z) + r1 * (w1 + 7.5)
			_add_quad(st_rock, rt_top0, rb0, rb1, rt_top1, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Color.WHITE, Color.WHITE)
			# Right top rim
			var ri0 := Vector3(p0.x, y0 - 0.2, p0.z) + r0 * (w0 - 0.5)
			var ri1 := Vector3(p1.x, y1 - 0.2, p1.z) + r1 * (w1 - 0.5)
			_add_quad(st_rock, ri0, rt_top0, rt_top1, ri1, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Color.WHITE, Color.WHITE)

			# Solid riverbed underside so there are never visual gaps under waterfalls
			var ub0 := Vector3(p0.x, p0.y - 1.8, p0.z) - r0 * (w0 + 1.0)
			var ub1 := Vector3(p1.x, p1.y - 1.8, p1.z) - r1 * (w1 + 1.0)
			var ur0 := Vector3(p0.x, p0.y - 1.8, p0.z) + r0 * (w0 + 1.0)
			var ur1 := Vector3(p1.x, p1.y - 1.8, p1.z) + r1 * (w1 + 1.0)
			_add_quad(st_rock, ur0, ub0, ub1, ur1, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Color.WHITE, Color.WHITE)

		# Spawn foaming splash mist clouds at the bottom of steep waterfall drops!
		if mist_cooldown > 0:
			mist_cooldown -= 1
		elif s0 > 0.18 and s1 < 0.14:
			mist_cooldown = 4
			for m_i in range(-2, 3):
				var m_pos := p1 + r1 * (float(m_i) * (w1 * 0.32)) + Vector3(0, 1.1, 0)
				Props.add_m(river_root, mist_sphere, mist_mat, m_pos, Vector3.ZERO, Vector3(1.1, 0.75, 1.1))

	st_water.generate_normals()
	var water_mesh := st_water.commit()
	var river_shader := Shader.new()
	river_shader.code = """
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;

varying float foam_slope;
varying vec2 v_uv;

void vertex() {
	foam_slope = COLOR.r;
	v_uv = UV;
}

void fragment() {
	float speed = mix(2.2, 7.5, smoothstep(0.08, 0.35, foam_slope));
	float flow = v_uv.y * 4.5 - TIME * speed;
	float streak = sin(v_uv.x * 24.0 + sin(flow * 2.5)) * 0.5 + 0.5;
	float cascade = smoothstep(0.25, 0.85, sin(flow * 6.283 + streak * 2.0) * 0.5 + 0.5);
	float is_fall = smoothstep(0.08, 0.28, foam_slope);

	vec3 river_col = mix(vec3(0.06, 0.48, 0.74), vec3(0.16, 0.78, 0.94), streak * 0.65);
	vec3 foam_col = vec3(0.94, 0.99, 1.0);
	float edge_foam = smoothstep(0.82, 0.98, abs(v_uv.x - 0.5) * 2.0);
	float total_foam = clamp(is_fall * (0.45 + cascade * 0.52) + edge_foam * 0.55, 0.0, 1.0);

	ALBEDO = mix(river_col, foam_col, total_foam);
	ROUGHNESS = mix(0.12, 0.35, total_foam);
	SPECULAR = 0.7;
}
"""
	var river_mat := ShaderMaterial.new()
	river_mat.shader = river_shader
	var w_mi := MeshInstance3D.new()
	w_mi.name = "RiverRibbon"
	w_mi.mesh = water_mesh
	w_mi.material_override = river_mat
	river_root.add_child(w_mi)

	st_rock.generate_normals()
	var rock_mesh := st_rock.commit()
	var rock_mat := Props.make_mat(Color(0.36, 0.40, 0.38), 0.90)
	var r_mi := MeshInstance3D.new()
	r_mi.name = "RiverBanks"
	r_mi.mesh = rock_mesh
	r_mi.material_override = rock_mat
	river_root.add_child(r_mi)


static func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, uv_a: Vector2, uv_b: Vector2, uv_c: Vector2, uv_d: Vector2, col0: Color, col1: Color) -> void:
	st.set_color(col0); st.set_uv(uv_a); st.add_vertex(a)
	st.set_color(col0); st.set_uv(uv_b); st.add_vertex(b)
	st.set_color(col1); st.set_uv(uv_c); st.add_vertex(c)

	st.set_color(col0); st.set_uv(uv_a); st.add_vertex(a)
	st.set_color(col1); st.set_uv(uv_c); st.add_vertex(c)
	st.set_color(col1); st.set_uv(uv_d); st.add_vertex(d)


static func _build_waterfalls(parent: Node3D, curve: Curve3D, track_len: float, track_data) -> void:
	if track_data.waterfalls.is_empty():
		return
	var group := Node3D.new()
	group.name = "Waterfalls"
	parent.add_child(group)

	var fall_shader := Shader.new()
	fall_shader.code = """
shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled;

void fragment() {
	float v = UV.y * 5.0 - TIME * 4.8;
	float streaks = sin(UV.x * 32.0 + sin(v * 2.2) * 1.4) * 0.5 + 0.5;
	float rush = sin(v * 6.283 + streaks * 3.0) * 0.5 + 0.5;
	float top_lip = smoothstep(0.18, 0.0, UV.y);
	float bot_foam = smoothstep(0.76, 1.0, UV.y);
	float side_fade = smoothstep(0.0, 0.08, UV.x) * smoothstep(1.0, 0.92, UV.x);

	vec3 aqua = vec3(0.24, 0.84, 1.0);
	vec3 white = vec3(0.96, 0.99, 1.0);
	float foam = clamp(streaks * 0.55 + rush * 0.45 + top_lip * 0.85 + bot_foam * 0.95, 0.0, 1.0);
	ALBEDO = mix(aqua, white, foam);
	ALPHA = side_fade * (0.76 + foam * 0.22);
}
"""
	var fall_mat := ShaderMaterial.new()
	fall_mat.shader = fall_shader
	var cliff_mat := Props.make_mat(Color(0.30, 0.34, 0.36), 0.92)
	var moss_mat := Props.make_mat(Color(0.20, 0.58, 0.26), 0.85)
	var mist_mat := Props.make_emissive(Color(0.95, 0.99, 1.0), 0.85, 0.65)

	for wf in track_data.waterfalls:
		var t := float(wf["t"])
		var top_y := float(wf["top_y"])
		var bot_y := float(wf["bottom_y"])
		var drop_h := maxf(4.0, top_y - bot_y)

		var d := t * track_len
		var p := curve.sample_baked(d)
		var p_next := curve.sample_baked(fmod(d + 3.0, track_len))
		var fwd := Vector3(p_next.x - p.x, 0.0, p_next.z - p.z).normalized()
		var w := _get_half_width_at(track_data, t) * 2.0 + 2.4

		var wf_node := Node3D.new()
		group.add_child(wf_node)
		var base_pos := Vector3(p.x, bot_y, p.z)
		wf_node.look_at_from_position(base_pos, base_pos + fwd, Vector3.UP)

		# Steep vertical rushing waterfall curtain (tilted slightly forward so boats plunge through/over it)
		var curtain := PlaneMesh.new()
		curtain.size = Vector2(w, drop_h + 1.2)
		Props.add_m(wf_node, curtain, fall_mat, Vector3(0, drop_h * 0.5, 0.0), Vector3(76, 0, 0))

		# Rocky cliff boulders framing left & right of the waterfall drop
		var boulder := CylinderMesh.new()
		boulder.top_radius = 3.2
		boulder.bottom_radius = 5.4
		boulder.height = drop_h + 4.5
		var moss_cap := SphereMesh.new()
		moss_cap.radius = 3.8
		moss_cap.height = 2.6
		for side: float in [-1.0, 1.0]:
			var bx := side * (w * 0.5 + 2.2)
			Props.add_m(wf_node, boulder, cliff_mat, Vector3(bx, drop_h * 0.5, 0.0))
			Props.add_m(wf_node, moss_cap, moss_mat, Vector3(bx, drop_h + 1.8, 0.0), Vector3.ZERO, Vector3(1.0, 0.55, 1.0))

		# Thick billowing splash mist clouds at the bottom of the waterfall!
		var cloud := SphereMesh.new()
		cloud.radius = 2.8
		cloud.height = 4.0
		for k in range(-3, 4):
			var mx := float(k) * (w * 0.16)
			var mz := -3.5 + sin(float(k) * 1.7) * 1.4
			Props.add_m(wf_node, cloud, mist_mat, Vector3(mx, 1.2, mz), Vector3.ZERO, Vector3(1.15, 0.72, 1.15))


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
	elif track_data.id == "wildwasser_riff" or track_data.id == "nessie_vulkansee":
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
	body_mesh.radial_segments = 10
	body_mesh.rings = 1

	var cap_mesh := SphereMesh.new()
	cap_mesh.radius = 0.28
	cap_mesh.height = 0.56
	cap_mesh.radial_segments = 8
	cap_mesh.rings = 5

	var spacing := 15.0 if OS.has_feature("web") else 13.5
	var count := int(track_len / spacing)

	var transforms_a: Array[Transform3D] = []
	var transforms_b: Array[Transform3D] = []
	var transforms_cap: Array[Transform3D] = []

	for i in range(count):
		var d := float(i) * spacing
		var t := d / track_len
		var half_w := _get_half_width_at(track_data, t)
		var p := _sample_track_pos(curve, track_len, track_data, d)
		var p_next := _sample_track_pos(curve, track_len, track_data, d + 2.0)
		var tangent := Vector3(p_next.x - p.x, 0.0, p_next.z - p.z).normalized()
		var right := tangent.cross(Vector3.UP).normalized()
		var is_even := (i % 2 == 0)

		for side: float in [-1.0, 1.0]:
			var pos: Vector3 = p + right * (side * half_w)
			var xf := Transform3D(Basis.IDENTITY, pos + Vector3(0, 0.45, 0))
			if is_even:
				transforms_a.append(xf)
				transforms_cap.append(Transform3D(Basis.IDENTITY, pos + Vector3(0, 1.25, 0)))
			else:
				transforms_b.append(xf)

	_add_multimesh(buoys_root, body_mesh, mat_a, transforms_a)
	_add_multimesh(buoys_root, body_mesh, mat_b, transforms_b)
	_add_multimesh(buoys_root, cap_mesh, cap_mat, transforms_cap)


static func _add_multimesh(parent: Node3D, mesh: Mesh, mat: Material, transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)


static func _build_split_dividers(parent: Node3D, curve: Curve3D, track_len: float, track_data) -> void:
	var div_root := Node3D.new()
	div_root.name = "SplitDividers"
	parent.add_child(div_root)

	var sand_mat := Props.make_mat(Color(0.90, 0.80, 0.52), 0.85)
	var grass_mat := Props.make_mat(Color(0.24, 0.68, 0.28), 0.78)
	if track_data.id == "wildwasser_riff" or track_data.id == "nessie_vulkansee":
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
			var p := _sample_track_pos(curve, track_len, track_data, d)
			var p_next := _sample_track_pos(curve, track_len, track_data, d + 2.0)
			var forward := Vector3(p_next.x - p.x, 0.0, p_next.z - p.z).normalized()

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
				if track_data.id != "wildwasser_riff" and track_data.id != "nessie_vulkansee":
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
		var p := _sample_track_pos(curve, track_len, track_data, d)
		var p_next := _sample_track_pos(curve, track_len, track_data, d + 2.5)
		var forward := Vector3(p_next.x - p.x, 0.0, p_next.z - p.z).normalized()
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
			var p := _sample_track_pos(curve, track_len, track_data, d)
			var p_next := _sample_track_pos(curve, track_len, track_data, d + 2.5)
			var forward := (p_next - p).normalized()
			var right := Vector3(forward.x, 0.0, forward.z).normalized().cross(Vector3.UP).normalized()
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
		var p := _sample_track_pos(curve, track_len, track_data, d)
		var p_next := _sample_track_pos(curve, track_len, track_data, d + 2.5)
		var forward := Vector3(p_next.x - p.x, 0.0, p_next.z - p.z).normalized()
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
		var p := _sample_track_pos(curve, track_len, track_data, d)
		var p_next := _sample_track_pos(curve, track_len, track_data, d + 2.0)
		var tangent := Vector3(p_next.x - p.x, 0.0, p_next.z - p.z).normalized()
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

		var p := _sample_track_pos(curve, track_len, track_data, d)
		var p_next := _sample_track_pos(curve, track_len, track_data, d + 2.0)
		var tangent := Vector3(p_next.x - p.x, 0.0, p_next.z - p.z).normalized()
		var right := tangent.cross(Vector3.UP).normalized()
		var half_w := _get_half_width_at(track_data, t)

		var obs := ObstacleScript.new()
		obs.obstacle_kind = kind
		obs.position = p + right * (lat * half_w)
		obs.rotation.y = randf() * TAU
		group.add_child(obs)


static func _build_moving_hazards(parent: Node3D, curve: Curve3D, track_len: float, track_data) -> void:
	if track_data.moving_hazards.is_empty():
		return
	var group := Node3D.new()
	group.name = "MovingHazards"
	parent.add_child(group)

	for spec in track_data.moving_hazards:
		var t := clampf(float(spec.get("t", 0.5)), 0.04, 0.96)
		var d := t * track_len
		var lat := float(spec.get("lateral", 0.0))
		var kind := String(spec.get("kind", "nessie"))
		var span := float(spec.get("span", 7.0))
		var speed := float(spec.get("speed", 1.0))
		var phase := float(spec.get("phase", 0.0))

		var p := _sample_track_pos(curve, track_len, track_data, d)
		var p_next := _sample_track_pos(curve, track_len, track_data, d + 2.0)
		var tangent := Vector3(p_next.x - p.x, 0.0, p_next.z - p.z).normalized()
		var right := tangent.cross(Vector3.UP).normalized()
		var half_w := _get_half_width_at(track_data, t)

		var base_pos := p + right * (lat * half_w)
		base_pos.y = p.y

		var hazard := MovingHazardScript.new()
		hazard.setup_motion(base_pos, right, kind, span, speed, phase)
		group.add_child(hazard)


static func _build_biome_scenery(parent: WorldAnimator, curve: Curve3D, track_len: float, track_data) -> void:
	var scenery := Node3D.new()
	scenery.name = "Scenery"
	parent.add_child(scenery)

	var biome: String = track_data.id
	if biome == "wasserfall_gipfel":
		_build_central_mountain(scenery)

	var grass_mat := Props.make_mat(Color(0.24, 0.68, 0.28), 0.82)
	var sand_mat := Props.make_mat(Color(0.95, 0.86, 0.58), 0.88)
	if biome == "wildwasser_riff" or biome == "nessie_vulkansee":
		grass_mat = Props.make_mat(Color(0.20, 0.34, 0.28) if biome == "nessie_vulkansee" else Color(0.28, 0.24, 0.30), 0.90)
		sand_mat = Props.make_mat(Color(0.20, 0.18, 0.22), 0.92)

	var lighthouse_placed := false
	var island_count := 20 if OS.has_feature("web") else 32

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

		# Scenic Islands outside track (on elevated tracks, keep islands at valley level)
		var pos := p + right * (side * (half_w + 22.0 + float((i * 11) % 20)))
		if track_data.has_elevation and p.y > 4.0:
			continue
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
		if biome == "entensee_lagune" or biome == "wasserfall_gipfel":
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

		elif biome == "nessie_vulkansee":
			# Mystical Scottish Highland ruins + glowing volcanoes!
			if i % 4 == 1:
				var volc := Props.build_volcano(randf_range(0.95, 1.35))
				volc.position = Vector3(0, 1.0, 0)
				island.add_child(volc)
			elif i % 4 == 3:
				# Ancient stone castle tower overlooking Loch Ness
				var stone_mat := Props.make_mat(Color(0.42, 0.44, 0.46), 0.92)
				var glow_win := Props.make_emissive(Color(1.0, 0.72, 0.22), 1.8)
				var tower := CylinderMesh.new()
				tower.top_radius = 2.6
				tower.bottom_radius = 3.1
				tower.height = 10.5
				Props.add_m(island, tower, stone_mat, Vector3(0, 5.8, 0))
				var battlement := CylinderMesh.new()
				battlement.top_radius = 3.0
				battlement.bottom_radius = 2.8
				battlement.height = 1.4
				Props.add_m(island, battlement, stone_mat, Vector3(0, 11.4, 0))
				var win := BoxMesh.new()
				win.size = Vector3(0.9, 1.6, 0.4)
				Props.add_m(island, win, glow_win, Vector3(0, 7.6, 2.7))
			else:
				var spire_mat := Props.make_mat(Color(0.22, 0.20, 0.25), 0.9)
				var lava_vein := Props.make_emissive(Color(1.0, 0.38, 0.06), 2.2)
				var spire := CylinderMesh.new()
				spire.top_radius = 0.7 * scale_f
				spire.bottom_radius = 3.2 * scale_f
				spire.height = 11.5 * scale_f
				Props.add_m(island, spire, spire_mat, Vector3(-1.8, 5.2 * scale_f, 0.8), Vector3(5, 0, -7))
				var magma_orb := SphereMesh.new()
				magma_orb.radius = 1.2 * scale_f
				magma_orb.height = 1.8 * scale_f
				Props.add_m(island, magma_orb, lava_vein, Vector3(2.4, 1.6, -1.2))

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


static func _build_central_mountain(parent: Node3D) -> void:
	var mtn := Node3D.new()
	mtn.name = "CentralMountain"
	mtn.position = Vector3(220.0, 0.0, -100.0)
	parent.add_child(mtn)

	var rock_dark := Props.make_mat(Color(0.32, 0.36, 0.38), 0.92)
	var rock_mid := Props.make_mat(Color(0.42, 0.45, 0.46), 0.88)
	var grass_mat := Props.make_mat(Color(0.20, 0.58, 0.26), 0.82)
	var snow_mat := Props.make_mat(Color(0.96, 0.98, 1.0), 0.55)

	# Massive layered alpine peak right inside the non-overlapping track loop!
	var base := CylinderMesh.new()
	base.top_radius = 105.0
	base.bottom_radius = 158.0
	base.height = 46.0
	Props.add_m(mtn, base, grass_mat, Vector3(0, 21.0, 0))

	var mid := CylinderMesh.new()
	mid.top_radius = 58.0
	mid.bottom_radius = 108.0
	mid.height = 38.0
	Props.add_m(mtn, mid, rock_dark, Vector3(0, 60.0, 0))

	var peak := CylinderMesh.new()
	peak.top_radius = 6.0
	peak.bottom_radius = 60.0
	peak.height = 42.0
	Props.add_m(mtn, peak, rock_mid, Vector3(0, 96.0, 0))

	var snow_cap := CylinderMesh.new()
	snow_cap.top_radius = 3.0
	snow_cap.bottom_radius = 36.0
	snow_cap.height = 26.0
	Props.add_m(mtn, snow_cap, snow_mat, Vector3(0, 108.0, 0))

	# Lush alpine trees perched around the lower mountain slopes
	for k in range(18):
		var a := float(k) * (TAU / 18.0)
		var r := 112.0 + float(k % 3) * 14.0
		var tr := Props.build_fluffy_tree(1.5 + float(k % 2) * 0.45)
		tr.position = Vector3(cos(a) * r, 38.0 - float(k % 3) * 6.0, sin(a) * r)
		mtn.add_child(tr)


static func _build_sky_life(parent: WorldAnimator, curve: Curve3D, track_len: float) -> void:
	var sky_group := Node3D.new()
	sky_group.name = "SkyLife"
	parent.add_child(sky_group)

	# Fluffy clouds drifting overhead
	var cloud_count := 10 if OS.has_feature("web") else 16
	for i in range(cloud_count):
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
