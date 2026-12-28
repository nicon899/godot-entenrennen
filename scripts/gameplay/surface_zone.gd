class_name WaterSurfaceZone
extends Area3D

# "fast" = fließendes Wasser (Strömung, schneller)
# "slow" = flacher Wasserstand (türkis-klares Flachwasser über Sandbank, langsamer)
# "lava" = glühender Lavastrom (stunnt bei Berührung, außer man springt drüber!)
var zone_kind: String = "fast"
var zone_width: float = 9.5
var zone_length: float = 28.0
var _lava_bodies: Array[Node3D] = []

static var _shared_fast_mat: ShaderMaterial = null
static var _shared_slow_mat: ShaderMaterial = null
static var _shared_lava_mat: ShaderMaterial = null
static var _shared_decor: Dictionary = {}


func _ready() -> void:
	add_to_group("surface_zones")
	collision_layer = 32
	collision_mask = 1
	monitorable = false
	if NetworkManager.is_multiplayer and not NetworkManager.is_host():
		monitoring = false
	_build_visual()
	if monitoring:
		body_entered.connect(_on_body_entered)
		body_exited.connect(_on_body_exited)


static func _ensure_shared_resources() -> void:
	if _shared_fast_mat != null:
		return

	var lava_shader := Shader.new()
	lava_shader.code = """
shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 centered = (UV - vec2(0.5)) * 2.0;
	float wobble = sin(wp.x * 0.25 + TIME * 0.8) * cos(wp.z * 0.25 - TIME * 0.6) * 0.12;
	float dist = length(centered * vec2(1.02, 0.96)) + wobble;
	float mask = 1.0 - smoothstep(0.55, 0.98, dist);

	float n1 = sin(wp.x * 0.45 + TIME * 1.1) * cos(wp.z * 0.40 - TIME * 0.9) * 0.5 + 0.5;
	float n2 = sin((wp.x - wp.z) * 0.65 - TIME * 1.3) * 0.5 + 0.5;
	float heat = clamp(n1 * 0.55 + n2 * 0.55, 0.0, 1.0);

	vec3 crust = vec3(0.16, 0.06, 0.05);
	vec3 red_hot = vec3(0.95, 0.22, 0.04);
	vec3 yellow_core = vec3(1.0, 0.86, 0.18);
	vec3 col = mix(crust, red_hot, smoothstep(0.28, 0.62, heat));
	col = mix(col, yellow_core, smoothstep(0.66, 0.92, heat));

	float rim = smoothstep(0.55, 0.88, dist) * mask;
	col = mix(col, vec3(1.0, 0.55, 0.10), rim * 0.6);

	ALBEDO = col;
	ALPHA = mask * 0.94;
}
"""
	_shared_lava_mat = ShaderMaterial.new()
	_shared_lava_mat.shader = lava_shader

	var fast_shader := Shader.new()
	fast_shader.code = """
shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled;

void fragment() {
	float edge_x = smoothstep(0.0, 0.22, UV.x) * smoothstep(1.0, 0.78, UV.x);
	float edge_y = smoothstep(0.0, 0.16, UV.y) * smoothstep(1.0, 0.84, UV.y);
	float mask = edge_x * edge_y;

	float streak = sin(UV.x * 26.0 + sin(UV.y * 12.0 + TIME * 5.0)) * 0.5 + 0.5;
	float flow = UV.y * 5.5 + TIME * 3.8;
	float chev = abs(UV.x - 0.5) * 1.9;
	float arrow = smoothstep(0.60, 0.90, sin((flow + chev) * 6.283));

	vec3 aqua = vec3(0.16, 0.88, 1.0);
	vec3 foam = vec3(0.95, 1.0, 1.0);
	ALBEDO = mix(aqua, foam, clamp(arrow * 0.72 + streak * 0.25, 0.0, 1.0));
	ALPHA = mask * (0.34 + arrow * 0.42 + streak * 0.10);
}
"""
	_shared_fast_mat = ShaderMaterial.new()
	_shared_fast_mat.shader = fast_shader

	var shallow_shader := Shader.new()
	shallow_shader.code = """
shader_type spatial;
render_mode blend_mix, unshaded;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 centered = (UV - vec2(0.5)) * 2.0;
	float wobble = sin(wp.x * 0.22) * cos(wp.z * 0.22) * 0.14;
	float dist = length(centered * vec2(1.05, 0.95)) + wobble;
	float shoal_mask = 1.0 - smoothstep(0.45, 0.98, dist);
	float core_sand = 1.0 - smoothstep(0.15, 0.72, dist);

	float c1 = sin(wp.x * 0.7 + TIME * 1.4) * cos(wp.z * 0.7 + TIME * 1.1) * 0.5 + 0.5;
	float c2 = sin((wp.x + wp.z) * 0.55 - TIME * 1.2) * 0.5 + 0.5;
	float caustic = smoothstep(0.58, 0.85, c1 * c2 * 1.9);
	float ripple = smoothstep(0.75, 0.96, sin(dist * 14.0 - TIME * 2.6) * 0.5 + 0.5) * (1.0 - core_sand);

	vec3 turquoise = vec3(0.24, 0.80, 0.76);
	vec3 wet_sand = vec3(0.68, 0.74, 0.56);
	vec3 col = mix(turquoise, wet_sand, core_sand * 0.65);
	col = mix(col, vec3(0.92, 0.99, 0.98), caustic * 0.42 + ripple * 0.25);

	ALBEDO = col;
	ALPHA = shoal_mask * 0.78;
}
"""
	_shared_slow_mat = ShaderMaterial.new()
	_shared_slow_mat.shader = shallow_shader

	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color(0.52, 0.56, 0.54)
	stone_mat.roughness = 0.35
	var reed_mat := StandardMaterial3D.new()
	reed_mat.albedo_color = Color(0.24, 0.58, 0.22)
	var tip_mat := StandardMaterial3D.new()
	tip_mat.albedo_color = Color(0.44, 0.24, 0.10)

	var stone_mesh := SphereMesh.new()
	stone_mesh.radius = 0.55
	stone_mesh.height = 0.48
	stone_mesh.radial_segments = 8
	stone_mesh.rings = 5
	var reed_mesh := CylinderMesh.new()
	reed_mesh.top_radius = 0.04
	reed_mesh.bottom_radius = 0.08
	reed_mesh.height = 1.7
	reed_mesh.radial_segments = 6
	reed_mesh.rings = 1
	var cattail := CapsuleMesh.new()
	cattail.radius = 0.08
	cattail.height = 0.36
	cattail.radial_segments = 6
	cattail.rings = 3

	_shared_decor = {
		"stone_mat": stone_mat,
		"reed_mat": reed_mat,
		"tip_mat": tip_mat,
		"stone_mesh": stone_mesh,
		"reed_mesh": reed_mesh,
		"cattail": cattail,
	}


func _build_visual() -> void:
	_ensure_shared_resources()

	if monitoring:
		var shape := BoxShape3D.new()
		shape.size = Vector3(zone_width, 3.0, zone_length)
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position = Vector3(0, 0.8, 0)
		add_child(col)

	var plane := PlaneMesh.new()
	plane.size = Vector2(zone_width, zone_length)

	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.position = Vector3(0, 0.14, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if zone_kind == "lava":
		mi.material_override = _shared_lava_mat
		mi.position = Vector3(0, 0.18, 0)
		add_child(mi)
	elif zone_kind == "fast":
		mi.material_override = _shared_fast_mat
		add_child(mi)
	else:
		mi.material_override = _shared_slow_mat
		add_child(mi)

		var stone_mat: StandardMaterial3D = _shared_decor["stone_mat"]
		var reed_mat: StandardMaterial3D = _shared_decor["reed_mat"]
		var tip_mat: StandardMaterial3D = _shared_decor["tip_mat"]
		var stone_mesh: SphereMesh = _shared_decor["stone_mesh"]
		var reed_mesh: CylinderMesh = _shared_decor["reed_mesh"]
		var cattail: CapsuleMesh = _shared_decor["cattail"]

		var count := maxi(2, int(zone_length / 12.0))
		for i in range(count):
			var z_pos := -zone_length * 0.38 + float(i) * (zone_length * 0.76 / maxf(1.0, float(count - 1)))
			for side: float in [-1.0, 1.0]:
				var edge_x := side * (zone_width * 0.42)
				var sm := MeshInstance3D.new()
				sm.mesh = stone_mesh
				sm.material_override = stone_mat
				sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				sm.position = Vector3(edge_x, 0.06, z_pos + 1.2)
				sm.scale = Vector3(1.2, 0.6, 0.9)
				add_child(sm)

				var rm := MeshInstance3D.new()
				rm.mesh = reed_mesh
				rm.material_override = reed_mat
				rm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				rm.position = Vector3(edge_x, 0.72, z_pos)
				rm.rotation_degrees = Vector3(4.0, 0, side * -10.0)
				add_child(rm)

				var cm := MeshInstance3D.new()
				cm.mesh = cattail
				cm.material_override = tip_mat
				cm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				cm.position = Vector3(edge_x + side * 0.14, 1.38, z_pos)
				add_child(cm)


func _physics_process(_delta: float) -> void:
	if zone_kind != "lava" or not NetworkManager.is_host():
		return
	for body in _lava_bodies:
		if not is_instance_valid(body):
			continue
		if body.has_method("is_ignoring_obstacles") and body.is_ignoring_obstacles():
			continue
		if body.has_method("trigger_stun"):
			body.trigger_stun("Heiß!!", "obstacle")


func _on_body_entered(body: Node3D) -> void:
	if not NetworkManager.is_host():
		return
	if zone_kind == "lava":
		if not _lava_bodies.has(body):
			_lava_bodies.append(body)
		if body.has_method("is_ignoring_obstacles") and body.is_ignoring_obstacles():
			return
		if body.has_method("trigger_stun"):
			body.trigger_stun("Heiß!!", "obstacle")
		return
	if body.has_method("enter_surface_zone"):
		body.enter_surface_zone(zone_kind)


func _on_body_exited(body: Node3D) -> void:
	if not NetworkManager.is_host():
		return
	if zone_kind == "lava":
		_lava_bodies.erase(body)
		return
	if body.has_method("exit_surface_zone"):
		body.exit_surface_zone(zone_kind)
